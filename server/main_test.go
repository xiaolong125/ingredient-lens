package main

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestCommunityServerFlow(t *testing.T) {
	srv, err := NewServer(":memory:")
	if err != nil {
		t.Fatalf("NewServer failed: %v", err)
	}
	defer srv.Close()

	handler := srv.Routes()

	// 1. Health check
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/health", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on /health, got %d", rec.Code)
	}

	// 2. Submit two reports (high score & low score), ensuring personalizedAdvice is stripped
	submit := func(name, category string, score int) CommunityReport {
		payload := map[string]any{
			"productName":    name,
			"category":       category,
			"score":          score,
			"oneLineSummary": "测试总结：" + name,
			"deviceId":       "device-abc-123",
			"analysis": map[string]any{
				"productName": name,
				"category":    category,
				"score":       score,
				"personalizedAdvice": map[string]any{
					"verdict":          "敏感个人健康隐私不应入库",
					"matchedAllergens": []string{"花生"},
					"tips":             []string{"私密建议"},
				},
			},
		}
		b, _ := json.Marshal(payload)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/reports", bytes.NewReader(b))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("expected 201 on submit, got %d: %s", w.Code, w.Body.String())
		}
		var out CommunityReport
		if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
			t.Fatalf("decode submit response: %v", err)
		}
		return out
	}

	high := submit("纯配料无糖酸奶", "乳制品", 92)
	low := submit("高糖高钠辣条", "膨化零食", 38)

	// Verify personalizedAdvice privacy stripping
	if bytes.Contains(high.Analysis, []byte("敏感个人健康隐私")) {
		t.Fatalf("expected personalizedAdvice to be sanitized, got: %s", string(high.Analysis))
	}

	// 3. Red leaderboard (score >= 75) should only return high score item
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/v1/reports?tab=red&deviceId=device-abc-123", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 on red list, got %d", rec.Code)
	}
	var listResp struct {
		Items      []CommunityReport `json:"items"`
		Categories []string          `json:"categories"`
		Total      int               `json:"total"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &listResp); err != nil {
		t.Fatalf("decode list response: %v", err)
	}
	if listResp.Total != 1 || len(listResp.Items) != 1 || listResp.Items[0].ID != high.ID {
		t.Fatalf("expected only high item %s in red tab, got total=%d items=%v", high.ID, listResp.Total, listResp.Items)
	}

	// 4. Black leaderboard (score < 68) should only return low score item
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/v1/reports?tab=black", nil))
	_ = json.Unmarshal(rec.Body.Bytes(), &listResp)
	if listResp.Total != 1 || len(listResp.Items) != 1 || listResp.Items[0].ID != low.ID {
		t.Fatalf("expected only low item %s in black tab, got total=%d", low.ID, listResp.Total)
	}

	// 4b. Latest should return all 2 items; Hot (upvotes >= 1) should initially be empty
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/v1/reports?tab=latest", nil))
	_ = json.Unmarshal(rec.Body.Bytes(), &listResp)
	if listResp.Total != 2 {
		t.Fatalf("expected 2 items in latest tab, got %d", listResp.Total)
	}
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/v1/reports?tab=hot", nil))
	_ = json.Unmarshal(rec.Body.Bytes(), &listResp)
	if listResp.Total != 0 {
		t.Fatalf("expected 0 items in hot tab before upvote, got %d", listResp.Total)
	}

	// 5. Upvote toggle
	upvoteReq := func() (int, bool) {
		b := []byte(`{"deviceId":"device-abc-123"}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/reports/"+high.ID+"/upvote", bytes.NewReader(b))
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("expected 200 on upvote, got %d: %s", w.Code, w.Body.String())
		}
		var out struct {
			Upvotes int  `json:"upvotes"`
			Upvoted bool `json:"upvoted"`
		}
		_ = json.Unmarshal(w.Body.Bytes(), &out)
		return out.Upvotes, out.Upvoted
	}

	upvotes, upvoted := upvoteReq()
	if upvotes != 1 || !upvoted {
		t.Fatalf("expected upvotes=1 upvoted=true, got %d %v", upvotes, upvoted)
	}
	upvotes, upvoted = upvoteReq()
	if upvotes != 0 || upvoted {
		t.Fatalf("expected toggle off upvotes=0 upvoted=false, got %d %v", upvotes, upvoted)
	}

	// 6. Admin stats requires valid ADMIN_TOKEN and returns DAU/requests
	srv.adminToken = "secret-admin-token"
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/v1/admin/stats", nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 without token, got %d", rec.Code)
	}
	rec = httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/admin/stats", nil)
	req.Header.Set("Authorization", "Bearer secret-admin-token")
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 with valid token, got %d", rec.Code)
	}
	var snap StatsSnapshot
	if err := json.Unmarshal(rec.Body.Bytes(), &snap); err != nil {
		t.Fatalf("decode stats snapshot: %v", err)
	}
	if snap.DAUToday < 1 || snap.TotalReports != 2 || snap.SubmitsToday != 2 {
		t.Fatalf("unexpected stats snapshot: %+v", snap)
	}

	// 7. Feishu alert delivery & HMAC signature test
	var gotFeishuPayload map[string]any
	mockFeishu := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewDecoder(r.Body).Decode(&gotFeishuPayload)
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"code":0,"msg":"success"}`))
	}))
	defer mockFeishu.Close()

	alerter := newFeishuAlerter(AlertConfig{
		FeishuWebhookURL: mockFeishu.URL,
		FeishuSecret:     "test-secret",
		RPMThreshold:     1,
		Cooldown:         time.Minute,
	})
	alerter.CheckAndAlert(req.Context(), StatsSnapshot{RPM: 5, DAUToday: 3})
	if gotFeishuPayload["msg_type"] != "text" || gotFeishuPayload["sign"] == "" {
		t.Fatalf("expected signed feishu text alert, got: %+v", gotFeishuPayload)
	}
}
