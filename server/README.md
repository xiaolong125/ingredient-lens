# 配料镜 · 社区发现榜单服务端（Go + SQLite）

轻量、纯 Go 零 CGO 的社区榜单后端服务，内存占用低于 30MB，适合直接部署在任意 1C1G Linux VPS 上。

- **隐私安全**：只保存商品结构化成分与营养报告，服务端自动清洗 `personalizedAdvice`，绝不存储用户个人健康档案、API Key 或实拍原图。
- **开箱即用**：内置 SQLite（WAL 模式）、每 IP 限流（30 次/小时）、匿名设备点赞去重与跨域支持。

## 方式一：Docker 一键部署（推荐）

```bash
cd server
docker compose up -d --build
```

验证服务状态：

```bash
curl http://127.0.0.1:8080/health
```

## 方式二：直接编译 Linux 二进制运行

```bash
cd server
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o ingredient-lens-server .
./ingredient-lens-server -addr :8080 -db ./data/community.db
```

## 配置 HTTPS（建议配合 Caddy）

```caddyfile
lens.yourdomain.com {
    reverse_proxy 127.0.0.1:8080
}
```

部署完成后，在「配料镜」App 首页点击 **「发现榜单」→ 右上角服务器图标**，填入 `https://lens.yourdomain.com`（或 `http://你的VPS_IP:8080`）测试连接并保存即可。

## API 概览

| 方法 | 路径 | 说明 |
| :--- | :--- | :--- |
| `GET` | `/health` | 健康检查与榜单总数 |
| `GET` | `/api/v1/reports` | 分页获取榜单（参数：`tab=red\|black\|latest\|hot`、`category`、`q`、`deviceId`） |
| `POST` | `/api/v1/reports` | 匿名提交商品分析报告（自动剔除个人隐私字段） |
| `POST` | `/api/v1/reports/{id}/upvote` | 匿名点赞/取消点赞 |
