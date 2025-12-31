const express = require('express');
const { WebSocketServer } = require('ws');
const { spawn } = require('child_process');
const http = require('http');

const app = express();
const PORT = process.env.PORT || 3000;

// 创建 HTTP 服务器
const server = http.createServer(app);

// 创建 WebSocket 服务器
const wss = new WebSocketServer({ server });

// CORS 中间件
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', '*');
  res.header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.header('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') {
    return res.sendStatus(200);
  }
  next();
});

app.use(express.json());

// 健康检查端点
app.get('/health', (req, res) => {
  res.json({ 
    status: 'ok', 
    connections: wss.clients.size,
    transport: 'websocket'
  });
});

// 欢迎页面
app.get('/', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html>
    <head>
      <title>GitHub MCP Server - WebSocket Bridge</title>
      <style>
        body {
          font-family: Arial, sans-serif;
          max-width: 800px;
          margin: 50px auto;
          padding: 20px;
          background: #f5f5f5;
        }
        .container {
          background: white;
          padding: 30px;
          border-radius: 8px;
          box-shadow: 0 2px 10px rgba(0,0,0,0.1);
        }
        h1 { color: #333; }
        code {
          background: #f4f4f4;
          padding: 2px 6px;
          border-radius: 3px;
          font-family: monospace;
        }
        .endpoint {
          background: #e8f4f8;
          padding: 15px;
          margin: 10px 0;
          border-radius: 5px;
          border-left: 4px solid #0366d6;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <h1>🚀 GitHub MCP Server - WebSocket Bridge</h1>
        <p>服务器正在运行！</p>
        
        <h2>连接信息</h2>
        <div class="endpoint">
          <strong>WebSocket URL:</strong><br>
          <code>ws://${req.headers.host}/ws</code>
        </div>
        
        <div class="endpoint">
          <strong>健康检查:</strong><br>
          <code>http://${req.headers.host}/health</code>
        </div>
        
        <h2>使用方法</h2>
        <p>1. 使用 WebSocket 客户端连接到 <code>ws://${req.headers.host}/ws</code></p>
        <p>2. 发送 JSON-RPC 格式的消息</p>
        <p>3. 接收来自 GitHub MCP Server 的响应</p>
        
        <h2>示例消息</h2>
        <pre><code>{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/list",
  "params": {}
}</code></pre>
        
        <p><strong>当前连接数:</strong> ${wss.clients.size}</p>
      </div>
    </body>
    </html>
  `);
});

// WebSocket 连接处理
wss.on('connection', (ws, req) => {
  const clientIp = req.socket.remoteAddress;
  console.log(`[WebSocket] 新连接来自: ${clientIp}`);

  // 为每个 WebSocket 连接启动一个 MCP 服务器进程
  const mcpProcess = spawn('docker', [
    'run',
    '-i',
    '--rm',
    '--network', 'mcp-docker-github-websocket_mcp-network',
    '-e', `GITHUB_PERSONAL_ACCESS_TOKEN=${process.env.GITHUB_PERSONAL_ACCESS_TOKEN}`,
    'ghcr.io/github/github-mcp-server'
  ]);

  console.log(`[MCP] 为客户端 ${clientIp} 启动 MCP 进程`);

  // 处理来自 MCP 服务器的输出
  mcpProcess.stdout.on('data', (data) => {
    const message = data.toString();
    console.log(`[MCP -> Client] ${message.substring(0, 100)}...`);
    
    if (ws.readyState === ws.OPEN) {
      ws.send(message);
    }
  });

  // 处理 MCP 服务器的错误输出
  mcpProcess.stderr.on('data', (data) => {
    const error = data.toString();
    console.error(`[MCP Error] ${error}`);
    
    if (ws.readyState === ws.OPEN) {
      ws.send(JSON.stringify({
        jsonrpc: "2.0",
        error: {
          code: -32000,
          message: error
        }
      }));
    }
  });

  // 处理 MCP 进程退出
  mcpProcess.on('close', (code) => {
    console.log(`[MCP] 进程退出，代码: ${code}`);
    if (ws.readyState === ws.OPEN) {
      ws.close(1000, 'MCP process terminated');
    }
  });

  // 处理来自客户端的消息
  ws.on('message', (message) => {
    try {
      const data = message.toString();
      console.log(`[Client -> MCP] ${data.substring(0, 100)}...`);
      
      // 将消息发送到 MCP 服务器
      mcpProcess.stdin.write(data + '\n');
    } catch (error) {
      console.error(`[Error] 处理消息失败: ${error.message}`);
      ws.send(JSON.stringify({
        jsonrpc: "2.0",
        error: {
          code: -32700,
          message: `Parse error: ${error.message}`
        }
      }));
    }
  });

  // 处理 WebSocket 关闭
  ws.on('close', () => {
    console.log(`[WebSocket] 客户端断开连接: ${clientIp}`);
    mcpProcess.kill();
  });

  // 处理 WebSocket 错误
  ws.on('error', (error) => {
    console.error(`[WebSocket Error] ${error.message}`);
    mcpProcess.kill();
  });

  // 发送欢迎消息
  ws.send(JSON.stringify({
    type: 'welcome',
    message: 'Connected to GitHub MCP Server',
    timestamp: new Date().toISOString()
  }));
});

// 启动服务器
server.listen(PORT, '0.0.0.0', () => {
  console.log(`========================================`);
  console.log(`GitHub MCP Server - WebSocket Bridge`);
  console.log(`========================================`);
  console.log(`Server running on port ${PORT}`);
  console.log(`WebSocket: ws://localhost:${PORT}/ws`);
  console.log(`Health check: http://localhost:${PORT}/health`);
  console.log(`Web UI: http://localhost:${PORT}/`);
  console.log(`========================================`);
});

// 优雅关闭
process.on('SIGTERM', () => {
  console.log('SIGTERM received, closing server...');
  wss.clients.forEach((client) => {
    client.close(1000, 'Server shutting down');
  });
  server.close(() => {
    console.log('Server closed');
    process.exit(0);
  });
});
