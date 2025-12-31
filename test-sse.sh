#!/bin/bash

# 测试 SSE 服务的脚本

echo "=========================================="
echo "🧪 测试 MCP SSE Server"
echo "=========================================="
echo ""

# 设置 Docker 主机
export DOCKER_HOST=tcp://192.168.55.1:2375

# 从 .env 读取端口
source .env

SSE_PORT=${SSE_PORT:-8080}
SERVER_IP="192.168.55.1"

echo "📋 测试配置:"
echo "  服务器 IP: $SERVER_IP"
echo "  SSE 端口: $SSE_PORT"
echo ""

# 1. 测试健康检查
echo "1️⃣ 测试健康检查端点..."
echo "URL: http://$SERVER_IP:$SSE_PORT/health"
HEALTH_RESPONSE=$(curl -s -w "\nHTTP_CODE:%{http_code}" "http://$SERVER_IP:$SSE_PORT/health" 2>&1)
HTTP_CODE=$(echo "$HEALTH_RESPONSE" | grep "HTTP_CODE" | cut -d: -f2)
RESPONSE_BODY=$(echo "$HEALTH_RESPONSE" | grep -v "HTTP_CODE")

if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ 健康检查成功"
    echo "响应: $RESPONSE_BODY"
else
    echo "❌ 健康检查失败 (HTTP $HTTP_CODE)"
    echo "响应: $RESPONSE_BODY"
fi
echo ""

# 2. 测试欢迎页面
echo "2️⃣ 测试欢迎页面..."
echo "URL: http://$SERVER_IP:$SSE_PORT/"
WELCOME_CODE=$(curl -s -o /dev/null -w "%{http_code}" "http://$SERVER_IP:$SSE_PORT/")
if [ "$WELCOME_CODE" = "200" ]; then
    echo "✅ 欢迎页面可访问"
    echo "浏览器访问: http://$SERVER_IP:$SSE_PORT/"
else
    echo "❌ 欢迎页面不可访问 (HTTP $WELCOME_CODE)"
fi
echo ""

# 3. 测试 SSE 端点连接
echo "3️⃣ 测试 SSE 端点连接..."
echo "URL: http://$SERVER_IP:$SSE_PORT/sse"
echo "尝试连接 SSE 端点 (5秒超时)..."

# 使用 timeout 和 curl 测试 SSE 连接
SSE_OUTPUT=$(timeout 5 curl -N -s "http://$SERVER_IP:$SSE_PORT/sse" 2>&1 | head -n 10)
SSE_EXIT_CODE=$?

if [ $SSE_EXIT_CODE -eq 124 ]; then
    echo "✅ SSE 端点正常响应 (超时是正常的，因为 SSE 是长连接)"
    echo "收到的数据:"
    echo "$SSE_OUTPUT"
elif [ $SSE_EXIT_CODE -eq 0 ]; then
    echo "⚠️  SSE 端点有响应但连接已关闭"
    echo "收到的数据:"
    echo "$SSE_OUTPUT"
else
    echo "❌ SSE 端点无响应 (退出码: $SSE_EXIT_CODE)"
    echo "输出:"
    echo "$SSE_OUTPUT"
fi
echo ""

# 4. 检查容器日志
echo "4️⃣ 检查容器日志 (最后 10 行)..."
echo "----------------------------------------"
docker logs --tail 10 mcp-sse-proxy 2>&1
echo "----------------------------------------"
echo ""

# 5. 检查容器内部端口
echo "5️⃣ 检查容器内部端口监听..."
docker exec mcp-sse-proxy netstat -tlnp 2>/dev/null | grep 8080 || \
docker exec mcp-sse-proxy ss -tlnp 2>/dev/null | grep 8080 || \
echo "⚠️  无法检查端口监听状态 (netstat/ss 未安装)"
echo ""

# 6. 测试容器内部连接
echo "6️⃣ 测试容器内部连接..."
INTERNAL_TEST=$(docker exec mcp-sse-proxy wget -q -O- http://localhost:8080/health 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ 容器内部可以访问服务"
    echo "响应: $INTERNAL_TEST"
else
    echo "❌ 容器内部无法访问服务"
    echo "错误: $INTERNAL_TEST"
fi
echo ""

# 7. Claude Desktop 配置建议
echo "=========================================="
echo "📋 Claude Desktop 配置"
echo "=========================================="
echo ""
echo "配置文件位置:"
echo "  macOS: ~/Library/Application Support/Claude/claude_desktop_config.json"
echo "  Windows: %APPDATA%\\Claude\\claude_desktop_config.json"
echo ""
echo "配置内容:"
cat << EOF
{
  "mcpServers": {
    "github": {
      "url": "http://$SERVER_IP:$SSE_PORT/sse"
    }
  }
}
EOF
echo ""
echo "⚠️  配置后需要重启 Claude Desktop"
echo ""

# 8. 故障排查建议
echo "=========================================="
echo "💡 故障排查建议"
echo "=========================================="
echo ""

if [ "$HTTP_CODE" != "200" ]; then
    echo "❌ 健康检查失败，可能的原因:"
    echo "  1. 容器内服务未正常启动"
    echo "  2. 端口映射配置错误"
    echo "  3. 防火墙阻止了连接"
    echo ""
    echo "建议操作:"
    echo "  1. 查看完整日志: docker logs -f mcp-sse-proxy"
    echo "  2. 重启容器: docker restart mcp-sse-proxy"
    echo "  3. 重新部署: ./redeploy-sse.sh"
    echo ""
else
    echo "✅ 服务运行正常！"
    echo ""
    echo "下一步:"
    echo "  1. 在 Claude Desktop 中配置 MCP Server"
    echo "  2. 重启 Claude Desktop"
    echo "  3. 在聊天中测试 GitHub 工具"
    echo ""
fi

echo "=========================================="
echo "测试完成！"
echo "=========================================="
