#!/bin/bash

# 测试 MCP 初始化流程

echo "=========================================="
echo "🧪 测试 MCP 初始化流程"
echo "=========================================="
echo ""

export DOCKER_HOST=tcp://192.168.55.1:2375
source .env

SSE_PORT=${SSE_PORT:-8080}
SERVER_IP="192.168.55.1"

echo "📋 配置:"
echo "  服务器: $SERVER_IP:$SSE_PORT"
echo ""

# 1. 建立 SSE 连接并在后台监听
echo "1️⃣ 建立 SSE 连接..."
echo "URL: http://$SERVER_IP:$SSE_PORT/sse"

# 启动 SSE 监听（后台）
curl -N -s "http://$SERVER_IP:$SSE_PORT/sse" > /tmp/sse-output.txt 2>&1 &
SSE_PID=$!

echo "✅ SSE 连接已建立 (PID: $SSE_PID)"
echo "⏳ 等待 3 秒接收初始消息..."
sleep 3

echo ""
echo "2️⃣ 收到的初始消息:"
echo "----------------------------------------"
head -n 20 /tmp/sse-output.txt
echo "----------------------------------------"
echo ""

# 2. 发送 initialize 请求
echo "3️⃣ 发送 initialize 请求..."

INIT_MESSAGE='{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "initialize",
  "params": {
    "protocolVersion": "2024-11-05",
    "capabilities": {
      "roots": {
        "listChanged": true
      }
    },
    "clientInfo": {
      "name": "test-client",
      "version": "1.0.0"
    }
  }
}'

echo "发送消息:"
echo "$INIT_MESSAGE" | jq .

RESPONSE=$(curl -s -X POST "http://$SERVER_IP:$SSE_PORT/message" \
  -H "Content-Type: application/json" \
  -d "$INIT_MESSAGE")

echo ""
echo "服务器响应:"
echo "$RESPONSE" | jq . 2>/dev/null || echo "$RESPONSE"

echo ""
echo "⏳ 等待 5 秒接收 initialize 响应..."
sleep 5

echo ""
echo "4️⃣ SSE 流中的新消息:"
echo "----------------------------------------"
tail -n 30 /tmp/sse-output.txt
echo "----------------------------------------"
echo ""

# 3. 发送 tools/list 请求
echo "5️⃣ 发送 tools/list 请求..."

TOOLS_MESSAGE='{
  "jsonrpc": "2.0",
  "id": 2,
  "method": "tools/list",
  "params": {}
}'

echo "发送消息:"
echo "$TOOLS_MESSAGE" | jq .

RESPONSE=$(curl -s -X POST "http://$SERVER_IP:$SSE_PORT/message" \
  -H "Content-Type: application/json" \
  -d "$TOOLS_MESSAGE")

echo ""
echo "服务器响应:"
echo "$RESPONSE" | jq . 2>/dev/null || echo "$RESPONSE"

echo ""
echo "⏳ 等待 3 秒接收工具列表..."
sleep 3

echo ""
echo "6️⃣ 完整的 SSE 输出:"
echo "----------------------------------------"
cat /tmp/sse-output.txt
echo "----------------------------------------"
echo ""

# 清理
echo "🧹 清理..."
kill $SSE_PID 2>/dev/null
rm -f /tmp/sse-output.txt

echo ""
echo "=========================================="
echo "测试完成！"
echo "=========================================="
echo ""
echo "💡 分析建议:"
echo "1. 检查是否收到 initialize 响应"
echo "2. 检查是否收到 tools/list 响应"
echo "3. 如果没有响应，说明消息路由有问题"
echo ""
