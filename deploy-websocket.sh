#!/bin/bash

# GitHub MCP Server WebSocket 部署脚本
# 简化版 - 使用 WebSocket 在局域网访问

set -e

echo "=========================================="
echo "GitHub MCP Server WebSocket 部署"
echo "=========================================="
echo ""

# 检查 Docker
if ! command -v docker &> /dev/null; then
    echo "❌ 错误: Docker 未安装"
    exit 1
fi

if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
    echo "❌ 错误: Docker Compose 未安装"
    exit 1
fi

echo "✅ Docker 环境检查通过"
echo ""

# 检查 .env 文件
if [ ! -f .env ]; then
    echo "⚠️  未找到 .env 文件，正在创建..."
    cp .env.example .env
    echo ""
    echo "请编辑 .env 文件并设置您的 GITHUB_PERSONAL_ACCESS_TOKEN"
    echo "然后重新运行此脚本"
    exit 1
fi

# 加载环境变量
source .env

# 检查 Token
if [ -z "$GITHUB_PERSONAL_ACCESS_TOKEN" ] || [ "$GITHUB_PERSONAL_ACCESS_TOKEN" = "your_github_token_here" ]; then
    echo "❌ 错误: GITHUB_PERSONAL_ACCESS_TOKEN 未设置"
    exit 1
fi

echo "✅ 环境变量配置检查通过"
echo ""

# 安装依赖
echo "📦 安装 WebSocket Bridge 依赖..."
cd websocket-bridge
if [ ! -d "node_modules" ]; then
    if command -v npm &> /dev/null; then
        npm install
    else
        echo "⚠️  npm 未安装，将在 Docker 容器中安装依赖"
    fi
fi
cd ..

echo "✅ 依赖安装完成"
echo ""

# 拉取镜像
echo "🐳 拉取 GitHub MCP Server 镜像..."
docker pull ghcr.io/github/github-mcp-server:latest

echo "✅ 镜像拉取完成"
echo ""

# 启动服务
echo "🚀 启动服务..."
if command -v docker-compose &> /dev/null; then
    docker-compose -f docker-compose-websocket.yml up -d
else
    docker compose -f docker-compose-websocket.yml up -d
fi

# 获取本机 IP
LOCAL_IP=$(hostname -I | awk '{print $1}')
if [ -z "$LOCAL_IP" ]; then
    LOCAL_IP="localhost"
fi

echo ""
echo "=========================================="
echo "✅ 部署完成！"
echo "=========================================="
echo ""
echo "服务访问信息:"
echo "- 本机访问: http://localhost:${WEBSOCKET_PORT:-3000}"
echo "- 局域网访问: http://${LOCAL_IP}:${WEBSOCKET_PORT:-3000}"
echo "- WebSocket URL: ws://${LOCAL_IP}:${WEBSOCKET_PORT:-3000}/ws"
echo "- 健康检查: http://${LOCAL_IP}:${WEBSOCKET_PORT:-3000}/health"
echo ""
echo "使用方法:"
echo "1. 在浏览器中打开 http://${LOCAL_IP}:${WEBSOCKET_PORT:-3000} 查看使用说明"
echo "2. 使用 WebSocket 客户端连接到 ws://${LOCAL_IP}:${WEBSOCKET_PORT:-3000}/ws"
echo "3. 发送 JSON-RPC 格式的消息与 GitHub MCP Server 交互"
echo ""
echo "查看日志:"
if command -v docker-compose &> /dev/null; then
    echo "  docker-compose -f docker-compose-websocket.yml logs -f"
else
    echo "  docker compose -f docker-compose-websocket.yml logs -f"
fi
echo ""
echo "停止服务:"
if command -v docker-compose &> /dev/null; then
    echo "  docker-compose -f docker-compose-websocket.yml down"
else
    echo "  docker compose -f docker-compose-websocket.yml down"
fi
echo ""
