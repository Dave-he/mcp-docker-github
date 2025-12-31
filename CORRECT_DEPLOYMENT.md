# GitHub MCP Server - 正确的部署方案

## 🎯 推荐方案：使用 stdio 传输（本地）

GitHub MCP Server 官方推荐使用 **stdio** 传输方式，这是最稳定和兼容性最好的方案。

### Claude Desktop 配置

编辑配置文件：
- **macOS**: `~/Library/Application Support/Claude/claude_desktop_config.json`
- **Windows**: `%APPDATA%\Claude\claude_desktop_config.json`

添加以下配置：

```json
{
  "mcpServers": {
    "github": {
      "command": "docker",
      "args": [
        "run",
        "-i",
        "--rm",
        "-e",
        "GITHUB_PERSONAL_ACCESS_TOKEN",
        "ghcr.io/github/github-mcp-server"
      ],
      "env": {
        "GITHUB_PERSONAL_ACCESS_TOKEN": "ghp_your_token_here"
      }
    }
  }
}
```

**重要提示**：
- 将 `ghp_your_token_here` 替换为您的实际 GitHub Token
- 确保本地 Docker 正在运行
- 不要使用 `-d` (detach) 参数

### 为什么 SSE 方案不工作？

1. **GitHub MCP Server 设计为 stdio**
   - 官方文档中所有示例都使用 stdio
   - SSE 只是 VS Code 的遗留支持，不是主要传输方式

2. **Claude Desktop 的 MCP 实现**
   - Claude Desktop 期望直接与 MCP Server 进程通信
   - 通过中间代理（SSE Proxy）会导致协议不匹配

3. **初始化握手问题**
   - MCP 协议需要双向通信
   - SSE 是单向的（服务器到客户端）
   - 需要额外的 POST 端点处理客户端消息，增加了复杂性

## 🌐 远程访问方案

如果您需要从远程访问 GitHub MCP Server，有以下选择：

### 方案 1：使用 GitHub 官方远程服务器（推荐）

```json
{
  "mcpServers": {
    "github": {
      "type": "http",
      "url": "https://api.githubcopilot.com/mcp",
      "headers": {
        "Authorization": "Bearer YOUR_GITHUB_TOKEN"
      }
    }
  }
}
```

**优点**：
- ✅ 官方支持，稳定可靠
- ✅ 无需自己部署
- ✅ 自动更新

### 方案 2：SSH 隧道 + 本地 Docker

如果必须使用远程 Docker：

1. **在远程服务器上运行 Docker**：
   ```bash
   # 在 192.168.55.1 上
   docker run -i --rm \
     -e GITHUB_PERSONAL_ACCESS_TOKEN=your_token \
     ghcr.io/github/github-mcp-server
   ```

2. **在本地创建 SSH 隧道**：
   ```bash
   ssh -L 2375:localhost:2375 user@192.168.55.1
   ```

3. **Claude Desktop 配置**：
   ```json
   {
     "mcpServers": {
       "github": {
         "command": "docker",
         "args": [
           "run",
           "-i",
           "--rm",
           "-e",
           "GITHUB_PERSONAL_ACCESS_TOKEN",
           "ghcr.io/github/github-mcp-server"
         ],
         "env": {
           "GITHUB_PERSONAL_ACCESS_TOKEN": "your_token",
           "DOCKER_HOST": "tcp://localhost:2375"
         }
       }
     }
   }
   ```

### 方案 3：WebSocket 桥接（实验性）

如果您确实需要网络访问，WebSocket 是比 SSE 更好的选择，因为它支持双向通信。

我们已经有 WebSocket 方案的实现，请使用：

```bash
./deploy-websocket.sh
```

然后在 Claude Desktop 中配置（如果支持 WebSocket）：

```json
{
  "mcpServers": {
    "github": {
      "type": "ws",
      "url": "ws://192.168.55.1:11402/ws"
    }
  }
}
```

**注意**：Claude Desktop 可能不支持 WebSocket 传输，需要验证。

## 📊 方案对比

| 方案 | 优点 | 缺点 | 推荐度 |
|------|------|------|--------|
| **stdio (本地)** | 官方支持、稳定、简单 | 仅本地访问 | ⭐⭐⭐⭐⭐ |
| **GitHub 远程服务器** | 官方托管、无需部署 | 需要网络连接 | ⭐⭐⭐⭐⭐ |
| **SSH 隧道** | 安全、兼容 stdio | 需要 SSH 访问 | ⭐⭐⭐⭐ |
| **WebSocket** | 双向通信 | 可能不被支持 | ⭐⭐⭐ |
| **SSE** | - | 单向通信、不兼容 | ❌ 不推荐 |

## 🎯 立即行动

### 如果您在本地使用 Claude Desktop：

1. 确保本地 Docker 运行
2. 使用上面的 stdio 配置
3. 重启 Claude Desktop

### 如果您需要远程访问：

1. **首选**：使用 GitHub 官方远程服务器
2. **备选**：使用 SSH 隧道连接远程 Docker

## 🔧 故障排查

如果 stdio 方案仍然显示"准备中"：

1. **检查 Docker**：
   ```bash
   docker run -i --rm \
     -e GITHUB_PERSONAL_ACCESS_TOKEN=your_token \
     ghcr.io/github/github-mcp-server
   ```
   应该看到 "GitHub MCP Server running on stdio"

2. **检查 Claude Desktop 日志**：
   - macOS: `~/Library/Logs/Claude/`
   - Windows: `%APPDATA%\Claude\logs\`

3. **验证 Token**：
   ```bash
   curl -H "Authorization: token your_token" https://api.github.com/user
   ```

## 📚 参考文档

- [GitHub MCP Server 官方文档](https://github.com/github/github-mcp-server)
- [MCP 协议规范](https://modelcontextprotocol.io/)
- [VS Code MCP 配置](https://code.visualstudio.com/docs/copilot/customization/mcp-servers)
