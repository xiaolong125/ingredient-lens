package main

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

type AlertConfig struct {
	FeishuWebhookURL string
	FeishuSecret     string
	RPMThreshold     int
	RateLimit5mMax   int
	MemPctThreshold  float64
	LoadThreshold    float64
	DBMBThreshold    float64
	Cooldown         time.Duration
}

func loadAlertConfigFromEnv() AlertConfig {
	return AlertConfig{
		FeishuWebhookURL: strings.TrimSpace(envOrDefault("FEISHU_WEBHOOK_URL", "")),
		FeishuSecret:     strings.TrimSpace(envOrDefault("FEISHU_SECRET", "")),
		RPMThreshold:     parseIntParam(envOrDefault("ALERT_RPM_THRESHOLD", "120"), 120, 10, 100000),
		RateLimit5mMax:   parseIntParam(envOrDefault("ALERT_RATELIMIT_THRESHOLD", "30"), 30, 5, 100000),
		MemPctThreshold:  parseFloatEnv("ALERT_MEM_PCT_THRESHOLD", 85.0),
		LoadThreshold:    parseFloatEnv("ALERT_LOAD_THRESHOLD", 2.0),
		DBMBThreshold:    parseFloatEnv("ALERT_DB_MB_THRESHOLD", 200.0),
		Cooldown:         time.Duration(parseIntParam(envOrDefault("ALERT_COOLDOWN_MIN", "15"), 15, 1, 1440)) * time.Minute,
	}
}

func parseFloatEnv(key string, fallback float64) float64 {
	raw := strings.TrimSpace(envOrDefault(key, ""))
	if raw == "" {
		return fallback
	}
	v, err := strconv.ParseFloat(raw, 64)
	if err != nil || v <= 0 {
		return fallback
	}
	return v
}

type FeishuAlerter struct {
	cfg    AlertConfig
	client *http.Client

	mu       sync.Mutex
	lastSent map[string]time.Time
}

func newFeishuAlerter(cfg AlertConfig) *FeishuAlerter {
	return &FeishuAlerter{
		cfg:      cfg,
		client:   &http.Client{Timeout: 10 * time.Second},
		lastSent: make(map[string]time.Time),
	}
}

func (a *FeishuAlerter) Enabled() bool {
	return a.cfg.FeishuWebhookURL != ""
}

func (a *FeishuAlerter) CheckAndAlert(ctx context.Context, snap StatsSnapshot) {
	if !a.Enabled() {
		return
	}

	var triggers []string
	var keys []string

	if snap.RPM >= a.cfg.RPMThreshold {
		keys = append(keys, "rpm")
		triggers = append(triggers, fmt.Sprintf("• 每分钟请求数飙升：%d req/min（阈值 %d）", snap.RPM, a.cfg.RPMThreshold))
	}
	if snap.RateLimited5m >= a.cfg.RateLimit5mMax {
		keys = append(keys, "ratelimit")
		triggers = append(triggers, fmt.Sprintf("• 近 5 分钟限流拦截：%d 次（阈值 %d，疑似刷接口）", snap.RateLimited5m, a.cfg.RateLimit5mMax))
	}
	if snap.SysMemUsedPct >= a.cfg.MemPctThreshold {
		keys = append(keys, "mem")
		triggers = append(triggers, fmt.Sprintf("• VPS 内存使用率过高：%.1f%%（阈值 %.0f%%）", snap.SysMemUsedPct, a.cfg.MemPctThreshold))
	}
	if snap.SysLoad1m >= a.cfg.LoadThreshold {
		keys = append(keys, "load")
		triggers = append(triggers, fmt.Sprintf("• VPS 1 分钟负载过高：%.2f（阈值 %.1f）", snap.SysLoad1m, a.cfg.LoadThreshold))
	}
	if snap.DBSizeMB >= a.cfg.DBMBThreshold {
		keys = append(keys, "dbsize")
		triggers = append(triggers, fmt.Sprintf("• SQLite 数据库体积偏大：%.1f MB（阈值 %.0f MB）", snap.DBSizeMB, a.cfg.DBMBThreshold))
	}

	if len(triggers) == 0 {
		return
	}

	// Only send if at least one triggered key is outside its cooldown window.
	now := time.Now()
	shouldSend := false
	a.mu.Lock()
	for _, k := range keys {
		if last, ok := a.lastSent[k]; !ok || now.Sub(last) >= a.cfg.Cooldown {
			shouldSend = true
		}
	}
	if shouldSend {
		for _, k := range keys {
			a.lastSent[k] = now
		}
	}
	a.mu.Unlock()

	if !shouldSend {
		return
	}

	text := fmt.Sprintf(
		"🚨【配料镜 VPS 告警】\n%s\n\n📊 当前实时状态：\n• 今日活跃设备(DAU)：%d（累计 %d）\n• 今日请求：%d | 当前 RPM：%d | 并发：%d/%d\n• 榜单总数：%d | 数据库：%.2f MB\n• Go 内存：%.1f MB | VPS 内存：%.1f%% | 负载：%.2f\n• 时间：%s",
		strings.Join(triggers, "\n"),
		snap.DAUToday,
		snap.TotalDevices,
		snap.RequestsToday,
		snap.RPM,
		snap.InFlight,
		snap.MaxConcurrent,
		snap.TotalReports,
		snap.DBSizeMB,
		snap.GoMemAllocMB,
		snap.SysMemUsedPct,
		snap.SysLoad1m,
		time.Now().Format("2006-01-02 15:04:05"),
	)

	if err := a.SendText(ctx, text); err != nil {
		log.Printf("feishu alert send failed: %v", err)
	}
}

func (a *FeishuAlerter) SendText(ctx context.Context, text string) error {
	if !a.Enabled() {
		return fmt.Errorf("FEISHU_WEBHOOK_URL 未配置")
	}

	payload := map[string]any{
		"msg_type": "text",
		"content": map[string]string{
			"text": text,
		},
	}

	if a.cfg.FeishuSecret != "" {
		ts := strconv.FormatInt(time.Now().Unix(), 10)
		payload["timestamp"] = ts
		payload["sign"] = computeFeishuSign(ts, a.cfg.FeishuSecret)
	}

	body, err := json.Marshal(payload)
	if err != nil {
		return err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, a.cfg.FeishuWebhookURL, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json; charset=utf-8")

	resp, err := a.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	respBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("feishu HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(respBytes)))
	}

	var feishuResp struct {
		Code int    `json:"code"`
		Msg  string `json:"msg"`
	}
	if err := json.Unmarshal(respBytes, &feishuResp); err == nil && feishuResp.Code != 0 {
		return fmt.Errorf("feishu error code %d: %s", feishuResp.Code, feishuResp.Msg)
	}
	return nil
}

// computeFeishuSign implements Feishu custom bot HMAC-SHA256 signing:
// key = timestamp + "\n" + secret, message = "".
func computeFeishuSign(timestamp, secret string) string {
	stringToSign := timestamp + "\n" + secret
	mac := hmac.New(sha256.New, []byte(stringToSign))
	return base64.StdEncoding.EncodeToString(mac.Sum(nil))
}
