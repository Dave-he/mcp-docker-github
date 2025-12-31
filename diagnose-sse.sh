#!/bin/bash

# SSE MCP Server 诊断脚本
# 用于排查 Claude Desktop 连接问题

echo "=========================================="
echo "🔍 MCP SSE Server 诊断工具"
echo "=========================================="
echo ""

# 设置 Docker 主机
export DOCKER_HOST=tcp://192.168.55.1:2375

# 颜色定义
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 检查函数
check_step() {
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✅ $1${NC}"
    else
        echo -e "${RED}❌ $1${NC}"
        return 1
    fi
}

# 1. 检查 Docker 连接
echo "1️⃣ 检查 Docker 连接..."
docker info > /dev/null 2>&1
check_step "Docker 连接正常"
echo ""

# 2. 检查容器状态
echo "2️⃣ 检查容器状态..."
CONTAINER_STATUS=$(docker ps --filter "name=mcp-sse-proxy" --format "{{.Status}}")
if [ -n "$CONTAINER_STATUS" ]; then
    echo -e "${GREEN}✅ 容器运行中: $CONTAINER_STATUS${NC}"
else
    echo -e "${RED}❌ 容器未运行${NC}"
    echo "尝试查看所有容器:"
    docker ps -a --filter "name=mcp-sse-proxy"
fi
echo ""

# 3. 检查容器日志
echo "3️⃣ 检查容器日志 (最近 20 行)..."
echo "----------------------------------------"
docker logs --tail 20 mcp-sse-proxy 2>&1
echo "----------------------------------------"
echo ""

# 4. 检查端口映射
echo "4️⃣ 检查端口映射..."
PORT_MAPPING=$(docker port mcp-sse-proxy 2>/dev/null)
if [ -n "$PORT_MAPPING" ]; then
    echo -e "${GREEN}✅ 端口映射: $PORT_MAPPING${NC}"
else
    echo -e "${RED}❌ 无端口映射${NC}"
fi
echo ""

# 5. 测试健康检查端点
echo "5️⃣ 测试健康检查端点..."
HEALTH_RESPONSE=$(curl -s -w "\nHTTP_CODE:%{http_code}" http://192.168.55.1:11401/health 2>&1)
HTTP_CODE=$(echo "$HEALTH_RESPONSE" | grep "HTTP_CODE" | cut -d: -f2)
RESPONSE_BODY=$(echo "$HEALTH_RESPONSE" | grep -v "HTTP_CODE")

if [ "$HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✅ 健康检查通过${NC}"
    echo "响应: $RESPONSE_BODY"
else
    echo -e "${RED}❌ 健康检查失败 (HTTP $HTTP_CODE)${NC}"
    echo "响应: $RESPONSE_BODY"
fi
echo ""

# 6. 测试 SSE 端点
echo "6️⃣ 测试 SSE 端点..."
echo "发送测试请求到 /sse 端点 (5秒超时)..."
timeout 5 curl -N -s http://192.168.55.1:11401/sse 2>&1 | head -n 5
if [ $? -eq 124 ]; then
    echo -e "${GREEN}✅ SSE 端点响应 (超时是正常的，因为 SSE 是长连接)${NC}"
elif [ $? -eq 0 ]; then
    echo -e "${YELLOW}⚠️  SSE 端点有响应但可能不正常${NC}"
else
    echo -e "${RED}❌ SSE 端点无响应${NC}"
fi
echo ""

# 7. 检查环境变量
echo "7️⃣ 检查容器环境变量..."
docker exec mcp-sse-proxy env | grep -E "GITHUB_PERSONAL_ACCESS_TOKEN|NODE_ENV|PORT" 2>&1
check_step "环境变量检查"
echo ""

# 8. 测试 GitHub Token
echo "8️⃣ 测试 GitHub Token..."
source .env 2>/dev/null
if [ -n "$GITHUB_PERSONAL_ACCESS_TOKEN" ]; then
    TOKEN_TEST=$(curl -s -H "Authorization: token $GITHUB_PERSONAL_ACCESS_TOKEN" https://api.github.com/user | jq -r '.login' 2>/dev/null)
    if [ -n "$TOKEN_TEST" ] && [ "$TOKEN_TEST" != "null" ]; then
        echo -e "${GREEN}✅ GitHub Token 有效 (用户: $TOKEN_TEST)${NC}"
    else
        echo -e "${RED}❌ GitHub Token 无效或已过期${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  未找到 .env 文件或 Token 未设置${NC}"
fi
echo ""

# 9. 检查网络连接
echo "9️⃣ 检查容器网络..."
docker network inspect mcp-docker-github_mcp-network 2>/dev/null | jq -r '.[] | .Containers | to_entries[] | "\(.value.Name): \(.value.IPv4Address)"' 2>&1
check_step "网络配置检查"
echo ""

# 10. 测试 MCP Server 镜像
echo "🔟 测试 GitHub MCP Server 镜像..."
echo "尝试直接运行 MCP Server (3秒测试)..."
timeout 3 docker run -i --rm \
  -e GITHUB_PERSONAL_ACCESS_TOKEN=$GITHUB_PERSONAL_ACCESS_TOKEN \
  ghcr.io/github/github-mcp-server 2>&1 | head -n 5
if [ $? -eq 124 ]; then
    echo -e "${GREEN}✅ MCP Server 镜像可以正常启动${NC}"
else
    echo -e "${YELLOW}⚠️  MCP Server 启动可能有问题${NC}"
fi
echo ""

# 11. Claude Desktop 配置建议
echo "=========================================="
echo "📋 Claude Desktop 配置建议"
echo "=========================================="
echo ""
echo "配置文件位置:"
echo "  macOS: ~/Library/Application Support/Claude/claude_desktop_config.json"
echo "  Windows: %APPDATA%\\Claude\\claude_desktop_config.json"
echo ""
echo "推荐配置:"
echo '{'
echo '  "mcpServers": {'
echo '    "github": {'
echo '      "url": "http://192.168.55.1:11401/sse"'
echo '    }'
echo '  }'
echo '}'
echo ""

# 12. 实时日志监控建议
echo "=========================================="
echo "💡 故障排查建议"
echo "=========================================="
echo ""
echo "1. 实时查看日志:"
echo "   docker logs -f mcp-sse-proxy"
echo ""
echo "2. 重启容器:"
echo "   docker compose -f docker-compose-sse.yml restart"
echo ""
echo "3. 完全重新部署:"
echo "   docker compose -f docker-compose-sse.yml down"
echo "   docker compose -f docker-compose-sse.yml up -d"
echo ""
echo "4. 手动测试 SSE 连接:"
echo "   curl -N http://192.168.55.1:11401/sse"
echo ""
echo "5. 检查 Claude Desktop 日志:"
echo "   macOS: ~/Library/Logs/Claude/"
echo "   Windows: %APPDATA%\\Claude\\logs\\"
echo ""

echo "=========================================="
echo "诊断完成！"
echo "=========================================="
