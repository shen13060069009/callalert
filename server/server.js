/**
 * 客服来电 · 本地推送服务
 * 作用：接收安卓手机发来的消息 → 通过 APNs VoIP 推送 → 让 iPhone 全屏来电
 *
 * 只用 Node 自带的模块，不需要 npm install
 * 启动：node server.js
 */

const http = require('http');
const http2 = require('http2');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = __dirname;
const CONFIG_PATH = path.join(ROOT, 'config.json');

if (!fs.existsSync(CONFIG_PATH)) {
  console.error('缺少 config.json，先复制 config.example.json 改名为 config.json 并填好 4 个参数');
  process.exit(1);
}

const cfg = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));

const PORT = cfg.port || 8686;
const TOKEN_FILE = path.join(ROOT, 'tokens.json');

// 侧载安装的开发版 App 走沙盒推送通道；只有上架 App Store 的版本才走 production
const APNS_HOST = (cfg.env === 'production')
  ? 'api.push.apple.com'
  : 'api.sandbox.push.apple.com';

// ---------- VoIP token 存储 ----------
const tokens = new Set();
if (fs.existsSync(TOKEN_FILE)) {
  try {
    JSON.parse(fs.readFileSync(TOKEN_FILE, 'utf8')).forEach(t => tokens.add(t));
  } catch (e) {}
}
function saveTokens() {
  fs.writeFileSync(TOKEN_FILE, JSON.stringify([...tokens], null, 2));
}

// ---------- APNs JWT（ES256） ----------
let cachedJwt = null;
let jwtIssuedAt = 0;

function buildJwt() {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJwt && now - jwtIssuedAt < 3000) return cachedJwt; // 40 分钟内复用

  const header = { alg: 'ES256', kid: cfg.keyId };
  const claims = { iss: cfg.teamId, iat: now };
  const b64 = obj => Buffer.from(JSON.stringify(obj)).toString('base64url');
  const signingInput = `${b64(header)}.${b64(claims)}`;

  const keyPath = path.isAbsolute(cfg.keyFile) ? cfg.keyFile : path.join(ROOT, cfg.keyFile);
  const privateKey = fs.readFileSync(keyPath);

  const signature = crypto
    .createSign('SHA256')
    .update(signingInput)
    .sign({ key: privateKey, dsaEncoding: 'ieee-p1363' });

  cachedJwt = `${signingInput}.${signature.toString('base64url')}`;
  jwtIssuedAt = now;
  return cachedJwt;
}

// ---------- 发送 VoIP 推送 ----------
function sendVoip(deviceToken, title, body) {
  return new Promise(resolve => {
    const client = http2.connect(`https://${APNS_HOST}:443`);
    let settled = false;
    const done = result => {
      if (settled) return;
      settled = true;
      try { client.close(); } catch (e) {}
      resolve(result);
    };

    client.on('error', err => done({ ok: false, error: err.message }));

    // VoIP 推送只放自定义字段，不要带 aps.alert
    const payload = JSON.stringify({ title, body });

    const req = client.request({
      ':method': 'POST',
      ':path': `/3/device/${deviceToken}`,
      'authorization': `bearer ${buildJwt()}`,
      'apns-topic': `${cfg.bundleId}.voip`,
      'apns-push-type': 'voip',
      'apns-priority': '10',
      'apns-expiration': '0',
      'content-type': 'application/json',
      'content-length': Buffer.byteLength(payload)
    });

    let status = 0;
    let reason = '';
    req.on('response', headers => { status = headers[':status']; });
    req.on('data', chunk => { reason += chunk; });
    req.on('end', () => done({ ok: status === 200, status, reason }));
    req.on('error', err => done({ ok: false, error: err.message }));
    req.end(payload);
  });
}

// ---------- HTTP 接口 ----------
const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://localhost:${PORT}`);
  const reply = (code, obj) => {
    const data = JSON.stringify(obj);
    res.writeHead(code, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': Buffer.byteLength(data)
    });
    res.end(data);
  };

  const readBody = async () => {
    let raw = '';
    for await (const chunk of req) raw += chunk;
    try { return JSON.parse(raw || '{}'); } catch (e) { return {}; }
  };

  // 1. iPhone 注册 token
  if (req.method === 'POST' && url.pathname === '/register') {
    const body = await readBody();
    if (!body.token) return reply(400, { ok: false, error: 'token 不能为空' });
    tokens.add(body.token);
    saveTokens();
    console.log(`[注册] ${body.name || 'iPhone'} → ${body.token.slice(0, 12)}… 共 ${tokens.size} 台`);
    return reply(200, { ok: true, count: tokens.size });
  }

  // 2. 触发来电（GET 或 POST 都行，方便 SmsForwarder 直接配 URL）
  if (url.pathname === '/notify') {
    const body = req.method === 'POST' ? await readBody() : {};
    const title = body.title || url.searchParams.get('title') || '客服有新消息';
    const text = body.body || url.searchParams.get('body') || '';

    if (tokens.size === 0) return reply(400, { ok: false, error: '还没有 iPhone 注册' });

    const results = [];
    for (const t of tokens) {
      results.push(await sendVoip(t, title, text));
    }
    const okCount = results.filter(r => r.ok).length;
    console.log(`[来电] ${title} → ${okCount}/${results.length} 成功`);
    return reply(okCount > 0 ? 200 : 500, { ok: okCount > 0, sent: results.length, okCount, results });
  }

  // 3. 健康检查
  if (url.pathname === '/') {
    return reply(200, { ok: true, service: 'call-alert', devices: tokens.size });
  }

  reply(404, { ok: false, error: 'not found' });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log('');
  console.log('客服来电服务已启动');
  console.log(`监听：http://0.0.0.0:${PORT}`);
  console.log(`推送通道：${APNS_HOST}${cfg.env === 'production' ? '（生产）' : '（沙盒，侧载版用这个）'}`);
  console.log(`已注册设备：${tokens.size} 台`);
  console.log('');
  console.log('本机内网地址（填到 iPhone 的 App 里）：');
  const nets = require('os').networkInterfaces();
  for (const name of Object.keys(nets)) {
    for (const net of nets[name] || []) {
      if (net.family === 'IPv4' && !net.internal) {
        console.log(`  http://${net.address}:${PORT}`);
      }
    }
  }
  console.log('');
});
