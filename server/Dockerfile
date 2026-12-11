FROM golang:1.26-alpine AS builder
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /ingredient-lens-server .

FROM alpine:3.21
RUN apk add --no-cache ca-certificates tzdata
WORKDIR /app
COPY --from=builder /ingredient-lens-server /app/ingredient-lens-server
VOLUME ["/data"]
ENV ADDR=":8080"
ENV DB_PATH="/data/community.db"
EXPOSE 8080
ENTRYPOINT ["/app/ingredient-lens-server"]
