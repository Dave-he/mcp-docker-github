#!/bin/bash

# GitHub MCP Server Docker 部署脚本
# 作者: heyongxian
# 用途: 快速部署 GitHub MCP Server 并提供 HTTP/SSE 远程访问

set -e

echo "=========================================="
echo "GitHub MCP Server Docker 部署脚本"
echo "=========================================="
echo ""

# 检查 Docker 是否安装
if ! command -v docker &> /dev/null; then
    echo "❌ 错误: Docker 未安装，请先安装 Docker"
    echo "访问 https://docs.docker.com/get-docker/ 获取安装指南"
    exit 1
fi

# 检查 Docker Compose 是否安装
if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
    echo "❌ 错误: Docker Compose 未安装，请先安装 Docker Compose"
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
    echo ""
    echo "获取 GitHub Token 的步骤:"
    echo "1. 访问 https://github.com/settings/tokens"
    echo "2. 点击 'Generate new token' -> 'Generate new token (classic)'"
    echo "3. 设置 token 名称和过期时间"
    echo "4. 选择所需的权限范围 (scopes)"
    echo "5. 点击 'Generate token' 并复制 token"
    echo "6. 将 token 粘贴到 .env 文件中"
    exit 1
fi

# 加载环境变量
source .env

# 检查 GITHUB_PERSONAL_ACCESS_TOKEN 是否设置
if [ -z "$GITHUB_PERSONAL_ACCESS_TOKEN" ] || [ "$GITHUB_PERSONAL_ACCESS_TOKEN" = "your_github_token_here" ]; then
    echo "❌ 错误: GITHUB_PERSONAL_ACCESS_TOKEN 未设置"
    echo "请编辑 .env 文件并设置有效的 GitHub Personal Access Token"
    exit 1
fi

echo "✅ 环境变量配置检查通过"
echo ""

# 安装 SSE Proxy 依赖
echo "📦 安装 SSE Proxy 依赖..."
cd sse-proxy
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

# 拉取最新镜像
echo "🐳 拉取 GitHub MCP Server 镜像..."
docker pull ghcr.io/github/github-mcp-server:latest

echo "✅ 镜像拉取完成"
echo ""

# 启动服务
echo "🚀 启动服务..."
if command -v docker-compose &> /dev/null; then
    docker-compose -f docker-compose-sse.yml up -d
else
    docker compose -f docker-compose-sse.yml up -d
fi

echo ""
echo "=========================================="
echo "✅ 部署完成！"
echo "=========================================="
echo ""
echo "服务访问信息:"
echo "- SSE Endpoint: http://localhost:${SSE_PORT:-8080}/sse"
echo "- 健康检查: http://localhost:${SSE_PORT:-8080}/health"
echo "- 欢迎页面: http://localhost:${SSE_PORT:-8080}"
echo ""
echo "Claude Desktop 配置:"
echo '{'
echo '  "mcpServers": {'
echo '    "github": {'
echo "      \"url\": \"http://localhost:${SSE_PORT:-8080}/sse\""
echo '    }'
echo '  }'
echo '}'
echo ""
echo "配置文件位置:"
echo "- macOS: ~/Library/Application Support/Claude/claude_desktop_config.json"
echo "- Windows: %APPDATA%\\Claude\\claude_desktop_config.json"
echo ""
echo "查看日志:"
if command -v docker-compose &> /dev/null; then
    echo "  docker-compose logs -f"
else
    echo "  docker compose logs -f"
fi
echo ""
echo "停止服务:"
if command -v docker-compose &> /dev/null; then
    echo "  docker-compose down"
else
    echo "  docker compose down"
fi
echo ""
