#!/bin/bash

# 停止并清理 GitHub MCP Server 服务

set -e

echo "🛑 停止 GitHub MCP Server 服务..."

if command -v docker-compose &> /dev/null; then
    docker-compose down
else
    docker compose down
fi

echo "✅ 服务已停止"
