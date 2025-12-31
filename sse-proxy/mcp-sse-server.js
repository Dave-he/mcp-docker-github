const express = require('express');
const { spawn } = require('child_process');
const { v4: uuidv4 } = require('uuid');

const app = express();
const PORT = process.env.PORT || 8080;

// 存储活动的 MCP 会话
const sessions = new Map();

// CORS 中间件
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', '*');
  res.header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS, DELETE');
  res.header('Access-Control-Allow-Headers', 'Content-Type, Authorization');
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
    transport: 'sse',
    sessions: sessions.size,
    endpoint: '/sse'
  });
});

// 欢迎页面
app.get('/', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html>
    <head>
      <title>GitHub MCP Server - SSE Transport</title>
      <style>
        body {
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Arial, sans-serif;
          max-width: 900px;
          margin: 50px auto;
          padding: 20px;
          background: #f5f5f5;
        }
        .container {
          background: white;
          padding: 40px;
          border-radius: 12px;
          box-shadow: 0 4px 20px rgba(0,0,0,0.08);
        }
        h1 { 
          color: #333;
          border-bottom: 3px solid #0366d6;
          padding-bottom: 10px;
        }
        h2 {
          color: #0366d6;
          margin-top: 30px;
        }
        code {
          background: #f6f8fa;
          padding: 3px 8px;
          border-radius: 4px;
          font-family: 'Monaco', 'Courier New', monospace;
          font-size: 0.9em;
        }
        pre {
          background: #f6f8fa;
          padding: 20px;
          border-radius: 6px;
          overflow-x: auto;
          border-left: 4px solid #0366d6;
        }
        .endpoint {
          background: #e8f4f8;
          padding: 20px;
          margin: 15px 0;
          border-radius: 6px;
          border-left: 4px solid #0366d6;
        }
        .status {
          display: inline-block;
          padding: 5px 12px;
          background: #28a745;
          color: white;
          border-radius: 20px;
          font-size: 0.9em;
          margin-left: 10px;
        }
        .warning {
          background: #fff3cd;
          border-left-color: #ffc107;
          padding: 15px;
          margin: 15px 0;
          border-radius: 6px;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <h1>🚀 GitHub MCP Server - SSE Transport <span class="status">运行中</span></h1>
        <p>MCP (Model Context Protocol) SSE 传输服务器已启动并运行。</p>
        
        <h2>📡 连接信息</h2>
        <div class="endpoint">
          <strong>SSE Endpoint (用于 Claude Desktop):</strong><br>
          <code>http://${req.headers.host}/sse</code>
        </div>
        
        <div class="endpoint">
          <strong>健康检查:</strong><br>
          <code>http://${req.headers.host}/health</code>
        </div>
        
        <div class="endpoint">
          <strong>活动会话数:</strong> ${sessions.size}
        </div>
        
        <h2>⚙️ Claude Desktop 配置</h2>
        <p>在 Claude Desktop 配置文件中添加以下内容：</p>
        
        <p><strong>配置文件位置:</strong></p>
        <ul>
          <li>macOS: <code>~/Library/Application Support/Claude/claude_desktop_config.json</code></li>
          <li>Windows: <code>%APPDATA%\\Claude\\claude_desktop_config.json</code></li>
        </ul>
        
        <p><strong>配置内容:</strong></p>
        <pre><code>{
  "mcpServers": {
    "github": {
      "url": "http://${req.headers.host}/sse"
    }
  }
}</code></pre>

        <div class="warning">
          <strong>⚠️ 重要提示:</strong><br>
          • 配置完成后需要重启 Claude Desktop<br>
          • 确保 GitHub Token 已正确配置<br>
          • 如果使用远程 Docker，请使用服务器的 IP 地址而不是 localhost
        </div>
        
        <h2>🔧 故障排查</h2>
        <p>如果连接失败，请检查：</p>
        <ol>
          <li>Docker 容器是否正常运行: <code>docker ps | grep mcp-sse-proxy</code></li>
          <li>查看容器日志: <code>docker logs -f mcp-sse-proxy</code></li>
          <li>测试健康检查: <code>curl http://${req.headers.host}/health</code></li>
          <li>检查 GitHub Token 是否有效</li>
        </ol>
        
        <h2>📊 当前状态</h2>
        <p>服务器时间: ${new Date().toLocaleString()}</p>
        <p>Node.js 版本: ${process.version}</p>
      </div>
    </body>
    </html>
  `);
});

// MCP SSE 端点 - 标准 MCP 传输
app.get('/sse', (req, res) => {
  const sessionId = uuidv4();
  console.log(`📡 [${sessionId}] New SSE connection from ${req.ip}`);

  // 设置 SSE 响应头
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  res.flushHeaders();
  
  // 发送初始端点信息
  res.write(`event: endpoint\n`);
  res.write(`data: /message\n\n`);

  // 启动 GitHub MCP Server 进程
  console.log(`🐳 [${sessionId}] Starting MCP Server process...`);
  const mcpProcess = spawn('docker', [
    'run',
    '-i',
    '--rm',
    '--network', 'host',
    '-e', `GITHUB_PERSONAL_ACCESS_TOKEN=${process.env.GITHUB_PERSONAL_ACCESS_TOKEN}`,
    'ghcr.io/github/github-mcp-server'
  ], {
    stdio: ['pipe', 'pipe', 'pipe']
  });

  // 存储会话信息
  sessions.set(sessionId, {
    process: mcpProcess,
    res: res,
    createdAt: new Date(),
    lastActivity: new Date()
  });

  console.log(`✅ [${sessionId}] MCP Server process started (PID: ${mcpProcess.pid})`);

  // 处理 MCP Server 的输出
  let buffer = '';
  mcpProcess.stdout.on('data', (data) => {
    const session = sessions.get(sessionId);
    if (!session) return;
    
    session.lastActivity = new Date();
    buffer += data.toString();
    const lines = buffer.split('\n');
    buffer = lines.pop() || '';

    lines.forEach(line => {
      if (line.trim()) {
        try {
          // 验证 JSON
          const parsed = JSON.parse(line);
          // 发送到客户端
          res.write(`data: ${line}\n\n`);
          console.log(`📤 [${sessionId}] →`, JSON.stringify(parsed).substring(0, 100) + '...');
        } catch (e) {
          console.warn(`⚠️  [${sessionId}] Invalid JSON:`, line.substring(0, 100));
        }
      }
    });
  });

  // 处理错误输出（仅记录，不发送给客户端）
  mcpProcess.stderr.on('data', (data) => {
    const error = data.toString();
    // 只记录到服务器日志，不发送给客户端
    // 因为 MCP Server 会把 INFO 日志也输出到 stderr
    if (error.includes('level=ERROR') || error.includes('level=FATAL')) {
      console.error(`❌ [${sessionId}] ERROR:`, error.trim());
    } else {
      console.log(`ℹ️  [${sessionId}] INFO:`, error.trim());
    }
  });

  // 处理进程退出
  mcpProcess.on('close', (code) => {
    console.log(`🛑 [${sessionId}] MCP Server exited with code ${code}`);
    sessions.delete(sessionId);
    if (!res.writableEnded) {
      res.end();
    }
  });

  mcpProcess.on('error', (err) => {
    console.error(`❌ [${sessionId}] Process error:`, err.message);
    sessions.delete(sessionId);
    if (!res.writableEnded) {
      res.end();
    }
  });

  // 处理客户端断开
  req.on('close', () => {
    console.log(`🔌 [${sessionId}] Client disconnected`);
    if (mcpProcess && !mcpProcess.killed) {
      mcpProcess.kill('SIGTERM');
    }
    sessions.delete(sessionId);
  });

  // 发送心跳保持连接
  const heartbeat = setInterval(() => {
    if (res.writableEnded) {
      clearInterval(heartbeat);
      return;
    }
    res.write(`:heartbeat\n\n`);
  }, 30000); // 每30秒发送一次心跳

  req.on('close', () => {
    clearInterval(heartbeat);
  });
});

// 接收客户端消息的端点
app.post('/message', (req, res) => {
  const message = req.body;
  console.log(`📨 Received message:`, JSON.stringify(message).substring(0, 150));

  // 查找最近活动的会话
  let targetSession = null;
  let targetSessionId = null;
  
  for (const [sessionId, session] of sessions.entries()) {
    if (!targetSession || session.lastActivity > targetSession.lastActivity) {
      targetSession = session;
      targetSessionId = sessionId;
    }
  }

  if (!targetSession) {
    console.error('❌ No active sessions');
    return res.status(404).json({ 
      jsonrpc: '2.0',
      error: {
        code: -32001,
        message: 'No active MCP session'
      }
    });
  }

  try {
    // 发送消息到 MCP Server
    const messageStr = JSON.stringify(message) + '\n';
    targetSession.process.stdin.write(messageStr);
    targetSession.lastActivity = new Date();
    console.log(`📬 [${targetSessionId}] ← Forwarded:`, JSON.stringify(message).substring(0, 100));
    res.json({ success: true });
  } catch (error) {
    console.error(`❌ [${targetSessionId}] Failed to send:`, error.message);
    res.status(500).json({ 
      jsonrpc: '2.0',
      error: {
        code: -32002,
        message: error.message
      }
    });
  }
});

// 列出所有会话
app.get('/sessions', (req, res) => {
  const sessionList = Array.from(sessions.entries()).map(([id, session]) => ({
    sessionId: id,
    createdAt: session.createdAt,
    lastActivity: session.lastActivity,
    pid: session.process.pid
  }));
  res.json({ 
    count: sessions.size,
    sessions: sessionList 
  });
});

// 启动服务器
const server = app.listen(PORT, '0.0.0.0', () => {
  console.log(`
╔════════════════════════════════════════════════════════════╗
║  🚀 MCP SSE Proxy Server Started                          ║
╟────────────────────────────────────────────────────────────╢
║  Port:        ${PORT}                                      ║
║  SSE URL:     http://0.0.0.0:${PORT}/sse                  ║
║  Message URL: http://0.0.0.0:${PORT}/message              ║
║  Health:      http://0.0.0.0:${PORT}/health               ║
║  Transport:   Server-Sent Events (SSE)                    ║
╚════════════════════════════════════════════════════════════╝

📋 Claude Desktop Configuration:
{
  "mcpServers": {
    "github": {
      "url": "http://localhost:${PORT}/sse"
    }
  }
}

✅ Server is ready to accept connections!
  `);
});

// 优雅关闭
const shutdown = () => {
  console.log('\n📴 Shutting down gracefully...');
  
  // 关闭所有 MCP 进程
  sessions.forEach((session, sessionId) => {
    console.log(`🛑 Closing session ${sessionId}`);
    if (session.process && !session.process.killed) {
      session.process.kill('SIGTERM');
    }
  });
  sessions.clear();
  
  server.close(() => {
    console.log('✅ Server closed');
    process.exit(0);
  });
  
  // 强制退出（如果10秒后还没关闭）
  setTimeout(() => {
    console.log('⚠️  Forcing shutdown...');
    process.exit(1);
  }, 10000);
};

process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
