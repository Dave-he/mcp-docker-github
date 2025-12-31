const express = require('express');
const { spawn } = require('child_process');
const { EventEmitter } = require('events');

const app = express();
const PORT = process.env.PORT || 8080;

// 存储活动的 MCP 会话
const sessions = new Map();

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
  res.json({ status: 'ok', sessions: sessions.size });
});

// 创建新的 MCP 会话
app.post('/session', (req, res) => {
  const sessionId = `session-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
  
  // 启动 MCP 服务器进程
  const mcpProcess = spawn('docker', [
    'run',
    '-i',
    '--rm',
    '--network', 'mcp-docker-github_mcp-network',
    '-e', `GITHUB_PERSONAL_ACCESS_TOKEN=${process.env.GITHUB_PERSONAL_ACCESS_TOKEN}`,
    'ghcr.io/github/github-mcp-server'
  ]);

  const emitter = new EventEmitter();
  const messageBuffer = [];

  sessions.set(sessionId, {
    process: mcpProcess,
    emitter,
    messageBuffer
  });

  // 处理 stdout
  mcpProcess.stdout.on('data', (data) => {
    const message = data.toString();
    messageBuffer.push({
      type: 'stdout',
      data: message,
      timestamp: Date.now()
    });
    emitter.emit('message', message);
  });

  // 处理 stderr
  mcpProcess.stderr.on('data', (data) => {
    const message = data.toString();
    messageBuffer.push({
      type: 'stderr',
      data: message,
      timestamp: Date.now()
    });
    emitter.emit('error', message);
  });

  // 处理进程退出
  mcpProcess.on('close', (code) => {
    emitter.emit('close', code);
    sessions.delete(sessionId);
  });

  res.json({ sessionId, message: 'Session created successfully' });
});

// SSE 端点 - 接收来自 MCP 服务器的消息
app.get('/session/:sessionId/stream', (req, res) => {
  const { sessionId } = req.params;
  const session = sessions.get(sessionId);

  if (!session) {
    return res.status(404).json({ error: 'Session not found' });
  }

  // 设置 SSE 头
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');

  // 发送历史消息
  session.messageBuffer.forEach(msg => {
    res.write(`event: message\n`);
    res.write(`data: ${JSON.stringify(msg)}\n\n`);
  });

  // 监听新消息
  const onMessage = (data) => {
    res.write(`event: message\n`);
    res.write(`data: ${JSON.stringify({ type: 'stdout', data, timestamp: Date.now() })}\n\n`);
  };

  const onError = (data) => {
    res.write(`event: error\n`);
    res.write(`data: ${JSON.stringify({ type: 'stderr', data, timestamp: Date.now() })}\n\n`);
  };

  const onClose = (code) => {
    res.write(`event: close\n`);
    res.write(`data: ${JSON.stringify({ code, timestamp: Date.now() })}\n\n`);
    res.end();
  };

  session.emitter.on('message', onMessage);
  session.emitter.on('error', onError);
  session.emitter.on('close', onClose);

  // 客户端断开连接时清理
  req.on('close', () => {
    session.emitter.off('message', onMessage);
    session.emitter.off('error', onError);
    session.emitter.off('close', onClose);
  });
});

// 发送消息到 MCP 服务器
app.post('/session/:sessionId/send', (req, res) => {
  const { sessionId } = req.params;
  const { message } = req.body;

  const session = sessions.get(sessionId);

  if (!session) {
    return res.status(404).json({ error: 'Session not found' });
  }

  if (!message) {
    return res.status(400).json({ error: 'Message is required' });
  }

  try {
    session.process.stdin.write(JSON.stringify(message) + '\n');
    res.json({ success: true, message: 'Message sent' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// 关闭会话
app.delete('/session/:sessionId', (req, res) => {
  const { sessionId } = req.params;
  const session = sessions.get(sessionId);

  if (!session) {
    return res.status(404).json({ error: 'Session not found' });
  }

  session.process.kill();
  sessions.delete(sessionId);
  res.json({ success: true, message: 'Session closed' });
});

// 列出所有会话
app.get('/sessions', (req, res) => {
  const sessionList = Array.from(sessions.keys()).map(id => ({
    sessionId: id,
    messageCount: sessions.get(id).messageBuffer.length
  }));
  res.json({ sessions: sessionList });
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`MCP SSE Proxy server running on port ${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/health`);
});

// 优雅关闭
process.on('SIGTERM', () => {
  console.log('SIGTERM received, closing all sessions...');
  sessions.forEach((session, sessionId) => {
    session.process.kill();
    sessions.delete(sessionId);
  });
  process.exit(0);
});
