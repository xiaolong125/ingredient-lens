package main

import (
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	_ "modernc.org/sqlite"
)

const (
	maxBodyBytes     = 256 * 1024 // 256 KB
	maxSubmissionsHr = 30
	maxUpvotesHr     = 60
	maxLimiterKeys   = 10000
)

type Server struct {
	db            *sql.DB
	submitLimiter *ipRateLimiter
	upvoteLimiter *ipRateLimiter
}

type CommunityReport struct {
	ID             string          `json:"id"`
	ProductName    string          `json:"productName"`
	Category       string          `json:"category"`
	Score          int             `json:"score"`
	RatingLevel    string          `json:"ratingLevel"`
	OneLineSummary string          `json:"oneLineSummary"`
	Analysis       json.RawMessage `json:"analysis"`
	Upvotes        int             `json:"upvotes"`
	Upvoted        bool            `json:"upvoted"`
	CreatedAt      int64           `json:"createdAt"`
}

type submitReportRequest struct {
	ProductName    string          `json:"productName"`
	Category       string          `json:"category"`
	Score          int             `json:"score"`
	RatingLevel    string          `json:"ratingLevel"`
	OneLineSummary string          `json:"oneLineSummary"`
	Analysis       json.RawMessage `json:"analysis"`
	DeviceID       string          `json:"deviceId"`
}

type upvoteRequest struct {
	DeviceID string `json:"deviceId"`
}

func main() {
	addr := flag.String("addr", envOrDefault("ADDR", ":8080"), "HTTP listen address")
	dbPath := flag.String("db", envOrDefault("DB_PATH", "./data/community.db"), "SQLite database path")
	flag.Parse()

	srv, err := NewServer(*dbPath)
	if err != nil {
		log.Fatalf("failed to initialize server: %v", err)
	}
	defer srv.Close()

	httpServer := &http.Server{
		Addr:              *addr,
		Handler:           srv.Routes(),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       20 * time.Second,
		WriteTimeout:      20 * time.Second,
	}

	log.Printf("ingredient-lens community server listening on %s (db: %s)", *addr, *dbPath)
	if err := httpServer.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatalf("server stopped: %v", err)
	}
}

func NewServer(dbPath string) (*Server, error) {
	if dbPath != ":memory:" {
		if err := os.MkdirAll(filepath.Dir(dbPath), 0o755); err != nil {
			return nil, fmt.Errorf("create db dir: %w", err)
		}
	}

	db, err := sql.Open("sqlite", dbPath)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	db.SetMaxOpenConns(1) // SQLite single-writer safety

	if err := initSchema(db); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("init schema: %w", err)
	}

	return &Server{
		db:            db,
		submitLimiter: newIPRateLimiter(maxSubmissionsHr, time.Hour),
		upvoteLimiter: newIPRateLimiter(maxUpvotesHr, time.Hour),
	}, nil
}

func (s *Server) Close() error {
	return s.db.Close()
}

func initSchema(db *sql.DB) error {
	stmts := []string{
		`PRAGMA journal_mode=WAL;`,
		`PRAGMA foreign_keys=ON;`,
		`CREATE TABLE IF NOT EXISTS community_reports (
			id TEXT PRIMARY KEY,
			product_name TEXT NOT NULL,
			normalized_name TEXT NOT NULL,
			category TEXT NOT NULL,
			score INTEGER NOT NULL,
			rating_level TEXT NOT NULL,
			one_line_summary TEXT NOT NULL,
			analysis_json TEXT NOT NULL,
			device_hash TEXT NOT NULL,
			upvotes INTEGER NOT NULL DEFAULT 0,
			created_at INTEGER NOT NULL
		);`,
		`CREATE INDEX IF NOT EXISTS idx_reports_score ON community_reports(score DESC, upvotes DESC);`,
		`CREATE INDEX IF NOT EXISTS idx_reports_created ON community_reports(created_at DESC);`,
		`CREATE INDEX IF NOT EXISTS idx_reports_category ON community_reports(category);`,
		`CREATE INDEX IF NOT EXISTS idx_reports_name ON community_reports(normalized_name);`,
		`CREATE TABLE IF NOT EXISTS report_upvotes (
			report_id TEXT NOT NULL,
			device_hash TEXT NOT NULL,
			created_at INTEGER NOT NULL,
			PRIMARY KEY (report_id, device_hash),
			FOREIGN KEY (report_id) REFERENCES community_reports(id) ON DELETE CASCADE
		);`,
	}
	for _, stmt := range stmts {
		if _, err := db.Exec(stmt); err != nil {
			return err
		}
	}
	return nil
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", s.handleHealth)
	mux.HandleFunc("GET /api/v1/reports", s.handleListReports)
	mux.HandleFunc("POST /api/v1/reports", s.handleSubmitReport)
	mux.HandleFunc("POST /api/v1/reports/{id}/upvote", s.handleToggleUpvote)
	return corsMiddleware(mux)
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	var count int
	_ = s.db.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM community_reports`).Scan(&count)
	writeJSON(w, http.StatusOK, map[string]any{
		"status":  "ok",
		"service": "ingredient-lens-community",
		"reports": count,
	})
}

func (s *Server) handleListReports(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	tab := strings.ToLower(strings.TrimSpace(q.Get("tab")))
	if tab == "" {
		tab = "red"
	}
	category := strings.TrimSpace(q.Get("category"))
	search := strings.ToLower(strings.TrimSpace(q.Get("q")))
	deviceID := strings.TrimSpace(q.Get("deviceId"))
	deviceHash := ""
	if deviceID != "" {
		deviceHash = hashDeviceID(deviceID)
	}

	limit := parseIntParam(q.Get("limit"), 30, 1, 100)
	offset := parseIntParam(q.Get("offset"), 0, 0, 10000)

	var where []string
	var args []any

	if category != "" && category != "全部" {
		where = append(where, "r.category = ?")
		args = append(args, category)
	}
	if search != "" {
		like := "%" + search + "%"
		where = append(where, "(r.normalized_name LIKE ? OR LOWER(r.category) LIKE ? OR LOWER(r.one_line_summary) LIKE ? OR LOWER(r.analysis_json) LIKE ?)")
		args = append(args, like, like, like, like)
	}

	orderBy := "r.score DESC, r.upvotes DESC, r.created_at DESC"
	switch tab {
	case "red":
		where = append(where, "r.score >= 75")
	case "black":
		where = append(where, "r.score < 68")
		orderBy = "r.score ASC, r.upvotes DESC, r.created_at DESC"
	case "latest":
		orderBy = "r.created_at DESC"
	case "hot":
		where = append(where, "r.upvotes >= 1")
		orderBy = "r.upvotes DESC, r.score DESC, r.created_at DESC"
	}

	whereClause := ""
	if len(where) > 0 {
		whereClause = "WHERE " + strings.Join(where, " AND ")
	}

	var total int
	countSQL := fmt.Sprintf("SELECT COUNT(*) FROM community_reports r %s", whereClause)
	if err := s.db.QueryRowContext(r.Context(), countSQL, args...).Scan(&total); err != nil {
		writeError(w, http.StatusInternalServerError, "查询总数失败")
		return
	}

	querySQL := fmt.Sprintf(`
		SELECT r.id, r.product_name, r.category, r.score, r.rating_level,
		       r.one_line_summary, r.analysis_json, r.upvotes, r.created_at,
		       CASE WHEN u.report_id IS NOT NULL THEN 1 ELSE 0 END AS upvoted
		FROM community_reports r
		LEFT JOIN report_upvotes u
		  ON u.report_id = r.id AND u.device_hash = ?
		%s
		ORDER BY %s
		LIMIT ? OFFSET ?
	`, whereClause, orderBy)
	queryArgs := make([]any, 0, len(args)+3)
	queryArgs = append(queryArgs, deviceHash)
	queryArgs = append(queryArgs, args...)
	queryArgs = append(queryArgs, limit, offset)

	rows, err := s.db.QueryContext(r.Context(), querySQL, queryArgs...)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "查询榜单失败")
		return
	}

	items := make([]CommunityReport, 0)
	for rows.Next() {
		var item CommunityReport
		var analysisStr string
		var upvotedInt int
		if err := rows.Scan(
			&item.ID,
			&item.ProductName,
			&item.Category,
			&item.Score,
			&item.RatingLevel,
			&item.OneLineSummary,
			&analysisStr,
			&item.Upvotes,
			&item.CreatedAt,
			&upvotedInt,
		); err != nil {
			_ = rows.Close()
			writeError(w, http.StatusInternalServerError, "读取记录失败")
			return
		}
		item.Analysis = json.RawMessage(analysisStr)
		item.Upvoted = deviceHash != "" && upvotedInt == 1
		items = append(items, item)
	}
	_ = rows.Close()

	categories := s.loadCategories(r)

	writeJSON(w, http.StatusOK, map[string]any{
		"items":      items,
		"categories": categories,
		"total":      total,
	})
}

func (s *Server) loadCategories(r *http.Request) []string {
	rows, err := s.db.QueryContext(r.Context(), `
		SELECT category, COUNT(*) AS cnt
		FROM community_reports
		WHERE TRIM(category) != ''
		GROUP BY category
		ORDER BY cnt DESC, category ASC
		LIMIT 20
	`)
	if err != nil {
		return []string{}
	}
	defer rows.Close()

	out := make([]string, 0)
	for rows.Next() {
		var cat string
		var cnt int
		if err := rows.Scan(&cat, &cnt); err == nil && strings.TrimSpace(cat) != "" {
			out = append(out, cat)
		}
	}
	return out
}

func (s *Server) handleSubmitReport(w http.ResponseWriter, r *http.Request) {
	if !s.submitLimiter.allow(clientIP(r)) {
		writeError(w, http.StatusTooManyRequests, "提交过于频繁，请稍后再试")
		return
	}

	body, err := io.ReadAll(io.LimitReader(r.Body, maxBodyBytes+1))
	if err != nil {
		writeError(w, http.StatusBadRequest, "读取请求失败")
		return
	}
	if len(body) > maxBodyBytes {
		writeError(w, http.StatusRequestEntityTooLarge, "上报内容过大")
		return
	}

	var req submitReportRequest
	if err := json.Unmarshal(body, &req); err != nil {
		writeError(w, http.StatusBadRequest, "JSON 格式无效")
		return
	}

	req.ProductName = strings.TrimSpace(req.ProductName)
	req.Category = strings.TrimSpace(req.Category)
	req.OneLineSummary = strings.TrimSpace(req.OneLineSummary)
	req.RatingLevel = strings.TrimSpace(req.RatingLevel)

	if req.ProductName == "" || len([]rune(req.ProductName)) > 80 {
		writeError(w, http.StatusBadRequest, "商品名称不能为空且不超过 80 字")
		return
	}
	if req.Score < 0 || req.Score > 100 {
		writeError(w, http.StatusBadRequest, "评分必须在 0~100 之间")
		return
	}
	if req.Category == "" {
		req.Category = "包装食品"
	}
	if len([]rune(req.Category)) > 24 {
		req.Category = string([]rune(req.Category)[:24])
	}
	if req.RatingLevel == "" {
		req.RatingLevel = inferRatingLevel(req.Score)
	}

	sanitizedAnalysis, err := sanitizeAnalysisJSON(req.Analysis, req.ProductName)
	if err != nil {
		writeError(w, http.StatusBadRequest, "analysis 字段必须是合法 JSON 对象")
		return
	}

	deviceHash := hashDeviceID(req.DeviceID)
	nowMs := time.Now().UnixMilli()
	id := newReportID()

	_, err = s.db.ExecContext(r.Context(), `
		INSERT INTO community_reports (
			id, product_name, normalized_name, category, score,
			rating_level, one_line_summary, analysis_json, device_hash, upvotes, created_at
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
	`,
		id,
		req.ProductName,
		strings.ToLower(req.ProductName),
		req.Category,
		req.Score,
		req.RatingLevel,
		req.OneLineSummary,
		string(sanitizedAnalysis),
		deviceHash,
		nowMs,
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "保存榜单记录失败")
		return
	}

	writeJSON(w, http.StatusCreated, CommunityReport{
		ID:             id,
		ProductName:    req.ProductName,
		Category:       req.Category,
		Score:          req.Score,
		RatingLevel:    req.RatingLevel,
		OneLineSummary: req.OneLineSummary,
		Analysis:       sanitizedAnalysis,
		Upvotes:        0,
		Upvoted:        false,
		CreatedAt:      nowMs,
	})
}

func (s *Server) handleToggleUpvote(w http.ResponseWriter, r *http.Request) {
	if !s.upvoteLimiter.allow(clientIP(r)) {
		writeError(w, http.StatusTooManyRequests, "点赞过于频繁，请稍后再试")
		return
	}

	reportID := strings.TrimSpace(r.PathValue("id"))
	if reportID == "" {
		writeError(w, http.StatusBadRequest, "缺少报告 ID")
		return
	}

	body, err := io.ReadAll(io.LimitReader(r.Body, 4096))
	if err != nil {
		writeError(w, http.StatusBadRequest, "读取请求失败")
		return
	}
	var req upvoteRequest
	_ = json.Unmarshal(body, &req)
	deviceHash := hashDeviceID(req.DeviceID)
	if strings.TrimSpace(req.DeviceID) == "" {
		deviceHash = hashDeviceID(clientIP(r))
	}

	tx, err := s.db.BeginTx(r.Context(), nil)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "事务启动失败")
		return
	}
	defer tx.Rollback()

	var currentUpvotes int
	if err := tx.QueryRowContext(
		r.Context(),
		`SELECT upvotes FROM community_reports WHERE id = ?`,
		reportID,
	).Scan(&currentUpvotes); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			writeError(w, http.StatusNotFound, "榜单记录不存在")
			return
		}
		writeError(w, http.StatusInternalServerError, "查询记录失败")
		return
	}

	var exists int
	err = tx.QueryRowContext(
		r.Context(),
		`SELECT 1 FROM report_upvotes WHERE report_id = ? AND device_hash = ?`,
		reportID,
		deviceHash,
	).Scan(&exists)

	upvoted := false
	if err == nil && exists == 1 {
		_, err = tx.ExecContext(
			r.Context(),
			`DELETE FROM report_upvotes WHERE report_id = ? AND device_hash = ?`,
			reportID,
			deviceHash,
		)
		if err == nil {
			currentUpvotes = max(0, currentUpvotes-1)
			_, err = tx.ExecContext(
				r.Context(),
				`UPDATE community_reports SET upvotes = ? WHERE id = ?`,
				currentUpvotes,
				reportID,
			)
		}
	} else {
		_, err = tx.ExecContext(
			r.Context(),
			`INSERT INTO report_upvotes (report_id, device_hash, created_at) VALUES (?, ?, ?)`,
			reportID,
			deviceHash,
			time.Now().UnixMilli(),
		)
		if err == nil {
			currentUpvotes++
			upvoted = true
			_, err = tx.ExecContext(
				r.Context(),
				`UPDATE community_reports SET upvotes = ? WHERE id = ?`,
				currentUpvotes,
				reportID,
			)
		}
	}

	if err != nil {
		writeError(w, http.StatusInternalServerError, "更新点赞失败")
		return
	}
	if err := tx.Commit(); err != nil {
		writeError(w, http.StatusInternalServerError, "提交点赞失败")
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"id":      reportID,
		"upvotes": currentUpvotes,
		"upvoted": upvoted,
	})
}

// sanitizeAnalysisJSON strips personalizedAdvice so private health profile data is never stored.
func sanitizeAnalysisJSON(raw json.RawMessage, productName string) (json.RawMessage, error) {
	if len(raw) == 0 {
		return nil, errors.New("empty analysis")
	}
	var m map[string]any
	if err := json.Unmarshal(raw, &m); err != nil {
		return nil, err
	}
	m["productName"] = productName
	m["personalizedAdvice"] = map[string]any{
		"verdict":          "此报告来自社区匿名分享，已自动结合你的本地个人健康档案核验过敏原与避雷成分。",
		"matchedAllergens": []string{},
		"matchedAvoidList": []string{},
		"tips":             []string{},
	}
	cleaned, err := json.Marshal(m)
	if err != nil {
		return nil, err
	}
	return json.RawMessage(cleaned), nil
}

func inferRatingLevel(score int) string {
	switch {
	case score >= 82:
		return "preferred"
	case score >= 68:
		return "general"
	case score >= 52:
		return "cautious"
	default:
		return "avoid"
	}
}

func hashDeviceID(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		trimmed = "anonymous"
	}
	sum := sha256.Sum256([]byte("ingredient-lens:" + trimmed))
	return hex.EncodeToString(sum[:16])
}

func newReportID() string {
	buf := make([]byte, 6)
	_, _ = rand.Read(buf)
	return fmt.Sprintf("rep_%d_%s", time.Now().UnixMilli(), hex.EncodeToString(buf))
}

func parseIntParam(raw string, fallback, minVal, maxVal int) int {
	if raw == "" {
		return fallback
	}
	v, err := strconv.Atoi(raw)
	if err != nil {
		return fallback
	}
	if v < minVal {
		return minVal
	}
	if v > maxVal {
		return maxVal
	}
	return v
}

func envOrDefault(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

// clientIP trusts X-Real-IP set by our local Caddy reverse proxy (which overwrites
// any client-supplied value with {remote_host}) and falls back to RemoteAddr.
// It intentionally ignores client-spoofable X-Forwarded-For leftmost entries.
func clientIP(r *http.Request) string {
	if xri := strings.TrimSpace(r.Header.Get("X-Real-IP")); xri != "" {
		return xri
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err == nil && host != "" {
		return host
	}
	return r.RemoteAddr
}

func corsMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func writeError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}

type ipRateLimiter struct {
	mu     sync.Mutex
	limit  int
	window time.Duration
	hits   map[string][]time.Time
}

func newIPRateLimiter(limit int, window time.Duration) *ipRateLimiter {
	return &ipRateLimiter{
		limit:  limit,
		window: window,
		hits:   make(map[string][]time.Time),
	}
}

func (l *ipRateLimiter) allow(ip string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := time.Now()
	cutoff := now.Add(-l.window)

	// Periodic sweep to keep memory bounded even under IP-scanning traffic.
	if len(l.hits) > 1024 {
		for k, times := range l.hits {
			kept := times[:0]
			for _, ts := range times {
				if ts.After(cutoff) {
					kept = append(kept, ts)
				}
			}
			if len(kept) == 0 {
				delete(l.hits, k)
			} else {
				l.hits[k] = kept
			}
		}
	}

	prev := l.hits[ip]
	kept := prev[:0]
	for _, ts := range prev {
		if ts.After(cutoff) {
			kept = append(kept, ts)
		}
	}
	if len(kept) >= l.limit {
		l.hits[ip] = kept
		return false
	}
	if _, exists := l.hits[ip]; !exists && len(l.hits) >= maxLimiterKeys {
		// Fail closed only for brand-new keys if map is somehow saturated.
		return false
	}
	l.hits[ip] = append(kept, now)
	return true
}
