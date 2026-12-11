package main

import (
	"context"
	"database/sql"
	"os"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

type StatsSnapshot struct {
	Timestamp        string  `json:"timestamp"`
	UptimeSec        int64   `json:"uptimeSec"`
	DAUToday         int     `json:"dauToday"`
	TotalDevices     int     `json:"totalDevices"`
	TotalReports     int     `json:"totalReports"`
	RequestsToday    int     `json:"requestsToday"`
	SubmitsToday     int     `json:"submitsToday"`
	RateLimitedToday int     `json:"rateLimitedToday"`
	OverloadedToday  int     `json:"overloadedToday"`
	RPM              int     `json:"rpm"`
	RateLimited5m    int     `json:"rateLimited5m"`
	InFlight         int64   `json:"inFlight"`
	MaxConcurrent    int     `json:"maxConcurrent"`
	DBSizeMB         float64 `json:"dbSizeMB"`
	GoMemAllocMB     float64 `json:"goMemAllocMB"`
	Goroutines       int     `json:"goroutines"`
	SysLoad1m        float64 `json:"sysLoad1m"`
	SysMemUsedPct    float64 `json:"sysMemUsedPct"`
	FeishuConfigured bool    `json:"feishuConfigured"`
}

type StatsCollector struct {
	db        *sql.DB
	dbPath    string
	startedAt time.Time

	inFlight atomic.Int64

	mu             sync.Mutex
	recentReqs     []time.Time // rolling 60s
	recentBlocked  []time.Time // rolling 5m
	seenTodayCache map[string]struct{}
	seenTodayDay   string
}

func newStatsCollector(db *sql.DB, dbPath string) *StatsCollector {
	return &StatsCollector{
		db:             db,
		dbPath:         dbPath,
		startedAt:      time.Now(),
		seenTodayCache: make(map[string]struct{}),
		seenTodayDay:   todayKey(),
	}
}

func initStatsSchema(db *sql.DB) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS daily_stats (
			day TEXT PRIMARY KEY,
			requests INTEGER NOT NULL DEFAULT 0,
			submits INTEGER NOT NULL DEFAULT 0,
			rate_limited INTEGER NOT NULL DEFAULT 0,
			overloaded INTEGER NOT NULL DEFAULT 0
		);`,
		`CREATE TABLE IF NOT EXISTS daily_devices (
			day TEXT NOT NULL,
			device_hash TEXT NOT NULL,
			PRIMARY KEY (day, device_hash)
		);`,
		`CREATE TABLE IF NOT EXISTS known_devices (
			device_hash TEXT PRIMARY KEY,
			first_seen INTEGER NOT NULL,
			last_seen INTEGER NOT NULL
		);`,
	}
	for _, stmt := range stmts {
		if _, err := db.Exec(stmt); err != nil {
			return err
		}
	}
	return nil
}

func todayKey() string {
	return time.Now().Format("2006-01-02")
}

func (c *StatsCollector) RecordRequest(deviceKey string) {
	now := time.Now()
	day := now.Format("2006-01-02")
	cutoff := now.Add(-time.Minute)

	needInsertDevice := false
	c.mu.Lock()
	kept := c.recentReqs[:0]
	for _, ts := range c.recentReqs {
		if ts.After(cutoff) {
			kept = append(kept, ts)
		}
	}
	c.recentReqs = append(kept, now)

	if c.seenTodayDay != day {
		c.seenTodayDay = day
		c.seenTodayCache = make(map[string]struct{})
	}
	if deviceKey != "" {
		if _, ok := c.seenTodayCache[deviceKey]; !ok {
			if len(c.seenTodayCache) < 50000 {
				c.seenTodayCache[deviceKey] = struct{}{}
			}
			needInsertDevice = true
		}
	}
	c.mu.Unlock()

	_, _ = c.db.Exec(`
		INSERT INTO daily_stats (day, requests) VALUES (?, 1)
		ON CONFLICT(day) DO UPDATE SET requests = requests + 1
	`, day)

	if needInsertDevice {
		nowMs := now.UnixMilli()
		_, _ = c.db.Exec(
			`INSERT OR IGNORE INTO daily_devices (day, device_hash) VALUES (?, ?)`,
			day,
			deviceKey,
		)
		_, _ = c.db.Exec(`
			INSERT INTO known_devices (device_hash, first_seen, last_seen) VALUES (?, ?, ?)
			ON CONFLICT(device_hash) DO UPDATE SET last_seen = excluded.last_seen
		`, deviceKey, nowMs, nowMs)
	}
}

func (c *StatsCollector) RecordSubmit() {
	day := todayKey()
	_, _ = c.db.Exec(`
		INSERT INTO daily_stats (day, submits) VALUES (?, 1)
		ON CONFLICT(day) DO UPDATE SET submits = submits + 1
	`, day)
}

func (c *StatsCollector) RecordRateLimited() {
	now := time.Now()
	day := now.Format("2006-01-02")
	cutoff := now.Add(-5 * time.Minute)

	c.mu.Lock()
	kept := c.recentBlocked[:0]
	for _, ts := range c.recentBlocked {
		if ts.After(cutoff) {
			kept = append(kept, ts)
		}
	}
	c.recentBlocked = append(kept, now)
	c.mu.Unlock()

	_, _ = c.db.Exec(`
		INSERT INTO daily_stats (day, rate_limited) VALUES (?, 1)
		ON CONFLICT(day) DO UPDATE SET rate_limited = rate_limited + 1
	`, day)
}

func (c *StatsCollector) RecordOverloaded() {
	day := todayKey()
	_, _ = c.db.Exec(`
		INSERT INTO daily_stats (day, overloaded) VALUES (?, 1)
		ON CONFLICT(day) DO UPDATE SET overloaded = overloaded + 1
	`, day)
}

func (c *StatsCollector) Snapshot(ctx context.Context, maxConcurrent int, feishuConfigured bool) StatsSnapshot {
	now := time.Now()
	day := now.Format("2006-01-02")
	reqCutoff := now.Add(-time.Minute)
	blkCutoff := now.Add(-5 * time.Minute)

	c.mu.Lock()
	keptReqs := c.recentReqs[:0]
	for _, ts := range c.recentReqs {
		if ts.After(reqCutoff) {
			keptReqs = append(keptReqs, ts)
		}
	}
	c.recentReqs = keptReqs
	rpm := len(keptReqs)

	keptBlk := c.recentBlocked[:0]
	for _, ts := range c.recentBlocked {
		if ts.After(blkCutoff) {
			keptBlk = append(keptBlk, ts)
		}
	}
	c.recentBlocked = keptBlk
	rateLimited5m := len(keptBlk)
	c.mu.Unlock()

	var reqsToday, submitsToday, rateLimitedToday, overloadedToday int
	_ = c.db.QueryRowContext(
		ctx,
		`SELECT requests, submits, rate_limited, overloaded FROM daily_stats WHERE day = ?`,
		day,
	).Scan(&reqsToday, &submitsToday, &rateLimitedToday, &overloadedToday)

	var dauToday, totalDevices, totalReports int
	_ = c.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM daily_devices WHERE day = ?`, day).Scan(&dauToday)
	_ = c.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM known_devices`).Scan(&totalDevices)
	_ = c.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM community_reports`).Scan(&totalReports)

	var dbSizeMB float64
	if c.dbPath != "" && c.dbPath != ":memory:" {
		if info, err := os.Stat(c.dbPath); err == nil {
			dbSizeMB = float64(info.Size()) / (1024 * 1024)
		}
	}

	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)

	return StatsSnapshot{
		Timestamp:        now.Format(time.RFC3339),
		UptimeSec:        int64(time.Since(c.startedAt).Seconds()),
		DAUToday:         dauToday,
		TotalDevices:     totalDevices,
		TotalReports:     totalReports,
		RequestsToday:    reqsToday,
		SubmitsToday:     submitsToday,
		RateLimitedToday: rateLimitedToday,
		OverloadedToday:  overloadedToday,
		RPM:              rpm,
		RateLimited5m:    rateLimited5m,
		InFlight:         c.inFlight.Load(),
		MaxConcurrent:    maxConcurrent,
		DBSizeMB:         round2(dbSizeMB),
		GoMemAllocMB:     round2(float64(ms.Alloc) / (1024 * 1024)),
		Goroutines:       runtime.NumGoroutine(),
		SysLoad1m:        round2(readLinuxLoad1m()),
		SysMemUsedPct:    round2(readLinuxMemUsedPct()),
		FeishuConfigured: feishuConfigured,
	}
}

func round2(v float64) float64 {
	return float64(int(v*100+0.5)) / 100
}

func readLinuxLoad1m() float64 {
	b, err := os.ReadFile("/proc/loadavg")
	if err != nil {
		return 0
	}
	fields := strings.Fields(string(b))
	if len(fields) == 0 {
		return 0
	}
	v, _ := strconv.ParseFloat(fields[0], 64)
	return v
}

func readLinuxMemUsedPct() float64 {
	b, err := os.ReadFile("/proc/meminfo")
	if err != nil {
		return 0
	}
	var totalKB, availKB float64
	for _, line := range strings.Split(string(b), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		switch fields[0] {
		case "MemTotal:":
			totalKB, _ = strconv.ParseFloat(fields[1], 64)
		case "MemAvailable:":
			availKB, _ = strconv.ParseFloat(fields[1], 64)
		}
	}
	if totalKB <= 0 {
		return 0
	}
	return ((totalKB - availKB) / totalKB) * 100
}
