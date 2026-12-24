/**
 * 客服来电 · 电脑端推送服务 v2
 *
 * 作用：接收安卓手机（SmsForwarder）发来的闲鱼 / 千牛消息 →
 *       通过苹果 APNs VoIP 通道推给 iPhone → iPhone 全屏来电 →
 *       接听后跳到 ToDesk / Moonlight 去电脑上回复。
 *
 * 只用 Node 自带模块，不需要 npm install。
 * 启动：node server.js
 */

const http = require('http');
const http2 = require('http2');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const os = require('os');

const ROOT = __dirname;
const CONFIG_PATH = path.join(ROOT, 'config.json');
const DEVICES_PATH = path.join(ROOT, 'devices.json');
const LEGACY_TOKENS_PATH = path.join(ROOT, 'tokens.json');
const EVENTS_PATH = path.join(ROOT, 'events.json');
const SETTINGS_PATH = path.join(ROOT, 'settings.json');

const VERSION = '2.1.0';
const CHANNELS = ['闲鱼A', '闲鱼B', '千牛A', '千牛B'];
const MAX_EVENTS = 60;

if (!fs.existsSync(CONFIG_PATH)) {
  console.error('缺少 config.json，先复制 config.example.json 改名为 config.json 并填好 4 个参数');
  process.exit(1);
}

const cfg = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
const PORT = Number(process.env.PORT) || cfg.port || 8686;
// 云服务器上由 nginx 反代时用 BIND=127.0.0.1，只让本机回环访问
const BIND = process.env.BIND || '0.0.0.0';

// 侧载安装的开发版 App 走沙盒推送通道；只有 App Store / Ad Hoc 版才走 production
const APNS_HOST = (cfg.env === 'production')
  ? 'api.push.apple.com'
  : 'api.sandbox.push.apple.com';

// ---------- 小工具：读写 JSON ----------

function readJson(file, fallback) {
  try {
    if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (e) {
    console.error(`[警告] 读取 ${path.basename(file)} 失败，已忽略：${e.message}`);
  }
  return fallback;
}

function writeJsonAtomic(file, data) {
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(data, null, 2));
  fs.renameSync(tmp, file);
}

// ---------- 设备（iPhone 的 VoIP token） ----------

let devices = [];
if (fs.existsSync(DEVICES_PATH)) {
  const raw = readJson(DEVICES_PATH, {});
  devices = Array.isArray(raw) ? raw : (Array.isArray(raw.devices) ? raw.devices : []);
}
if (devices.length === 0 && fs.existsSync(LEGACY_TOKENS_PATH)) {
  // 兼容老版本 tokens.json（纯 token 数组）
  const legacy = readJson(LEGACY_TOKENS_PATH, []);
  if (Array.isArray(legacy)) {
    devices = legacy.filter(t => typeof t === 'string' && t.length > 20).map(token => ({
      token,
      name: 'iPhone',
      bundleId: cfg.bundleId,
      updatedAt: Math.floor(Date.now() / 1000)
    }));
  }
}
devices = devices.filter(d => d && typeof d.token === 'string' && d.token.length > 20);

function saveDevices() {
  writeJsonAtomic(DEVICES_PATH, { devices });
}

// ---------- 事件记录（最近来电） ----------

let events = readJson(EVENTS_PATH, []);
if (!Array.isArray(events)) events = [];

function saveEvents() {
  if (events.length > MAX_EVENTS) events = events.slice(-MAX_EVENTS);
  writeJsonAtomic(EVENTS_PATH, events);
}

function addEvent(ev) {
  events.push(ev);
  saveEvents();
}

// ---------- 设置（通道开关） ----------

let settings = readJson(SETTINGS_PATH, { disabled: [] });
if (!settings || typeof settings !== 'object') settings = { disabled: [] };
if (!Array.isArray(settings.disabled)) settings.disabled = [];

function saveSettings() {
  writeJsonAtomic(SETTINGS_PATH, settings);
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

function sendVoip(deviceToken, payload) {
  return new Promise(resolve => {
    let settled = false;
    let client;
    const done = result => {
      if (settled) return;
      settled = true;
      try { if (client) client.close(); } catch (e) {}
      resolve(result);
    };

    try {
      client = http2.connect(`https://${APNS_HOST}:443`);
    } catch (e) {
      return done({ ok: false, status: 0, reason: '连接 APNs 失败：' + e.message });
    }

    client.setTimeout(8000, () => done({ ok: false, status: 0, reason: '连接 APNs 超时（检查电脑能不能上外网）' }));
    client.on('error', err => done({ ok: false, status: 0, reason: '连接 APNs 出错：' + err.message }));

    // VoIP 推送只放自定义字段，不能带 aps.alert
    const json = JSON.stringify(payload);

    let req;
    try {
      req = client.request({
        ':method': 'POST',
        ':path': `/3/device/${deviceToken}`,
        'authorization': `bearer ${buildJwt()}`,
        'apns-topic': `${cfg.bundleId}.voip`,
        'apns-push-type': 'voip',
        'apns-priority': '10',
        'apns-expiration': '0',
        'content-type': 'application/json',
        'content-length': Buffer.byteLength(json)
      });
    } catch (e) {
      return done({ ok: false, status: 0, reason: '构造请求失败：' + e.message });
    }

    let status = 0;
    let raw = '';
    req.on('response', headers => { status = headers[':status']; });
    req.on('data', chunk => { raw += chunk; });
    req.on('end', () => done({ ok: status === 200, status, reason: raw }));
    req.on('error', err => done({ ok: false, status: 0, reason: '请求出错：' + err.message }));
    req.end(json);
  });
}

function explainApns(status, raw) {
  let reason = '';
  try { reason = JSON.parse(raw).reason || ''; } catch (e) { reason = (raw || '').slice(0, 120); }
  if (status === 200) return '';
  const map = {
    BadDeviceToken: '推送凭证无效（重装 App 后凭证会变，让 App 重新注册）',
    DeviceTokenNotForTopic: '推送凭证和 Bundle ID 不匹配',
    Unregistered: '系统已作废这个推送凭证（App 被删过或重装过）',
    TopicDisallowed: '这个 App ID 没有开通 Push Notifications（要去苹果开发者后台勾选）',
    ExpiredProviderToken: 'APNs 密钥过期，重启服务即可',
    InvalidProviderToken: 'APNs 密钥 / Key ID / Team ID 对不上',
    InvalidKeyId: 'Key ID 写错了',
    TooManyRequests: '推送太频繁，被苹果限流',
    PayloadEmpty: '推送内容为空',
    MissingTopic: '缺少 apns-topic'
  };
  const cn = map[reason];
  return cn ? `${cn}（${reason}）` : `APNs 返回 ${status}${reason ? '：' + reason : ''}`;
}

// ---------- 本机内网地址 ----------

function parseAddress() {
  const out = [];
  const nets = os.networkInterfaces();
  for (const name of Object.keys(nets)) {
    for (const net of nets[name] || []) {
      if (net.family === 'IPv4' && !net.internal) out.push(net.address);
    }
  }
  return out;
}

// ---------- HTTP 接口 ----------

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://localhost:${PORT}`);
  if (url.pathname !== '/' && url.pathname !== '/health' && url.pathname !== '/events') {
    const remote = (req.socket.remoteAddress || '').replace('::ffff:', '');
    console.log(`[请求] ${req.method} ${url.pathname} ← ${remote} ${req.headers['user-agent'] ? String(req.headers['user-agent']).slice(0, 40) : ''}`);
  }
  const reply = (code, obj) => {
    const data = JSON.stringify(obj);
    res.writeHead(code, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': Buffer.byteLength(data),
      'Access-Control-Allow-Origin': '*',
      'Cache-Control': 'no-store'
    });
    res.end(data);
  };

  const readBody = async () => {
    let raw = '';
    try {
      for await (const chunk of req) raw += chunk;
    } catch (e) {
      return {};
    }
    if (!raw) return {};
    try {
      const v = JSON.parse(raw);
      return (v && typeof v === 'object') ? v : {};
    } catch (e) {
      // SmsForwarder 有时会发 form 表单
      try {
        const p = new URLSearchParams(raw);
        const o = {};
        for (const [k, v] of p.entries()) o[k] = v;
        return o;
      } catch (e2) {
        return {};
      }
    }
  };

  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type'
    });
    return res.end();
  }

  // 1. 健康检查 / 首页
  if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/health')) {
    return reply(200, {
      ok: true,
      service: 'call-alert',
      version: VERSION,
      time: Math.floor(Date.now() / 1000),
      devices: devices.length,
      ips: parseAddress(),
      port: PORT
    });
  }

  // 2. iPhone 注册 token
  if (req.method === 'POST' && url.pathname === '/register') {
    const body = await readBody();
    const token = String(body.token || '').trim();
    if (!token || token.length < 20) return reply(400, { ok: false, error: 'token 不能为空' });
    const now = Math.floor(Date.now() / 1000);
    const name = String(body.name || 'iPhone').slice(0, 40);
    const exists = devices.find(d => d.token === token);
    if (exists) {
      exists.name = name;
      exists.bundleId = body.bundleId || exists.bundleId;
      exists.updatedAt = now;
    } else {
      devices.push({
        token,
        name,
        bundleId: body.bundleId || cfg.bundleId,
        updatedAt: now
      });
    }
    saveDevices();
    console.log(`[注册] ${name} → ${token.slice(0, 8)}…${token.slice(-6)}  共 ${devices.length} 台`);
    return reply(200, { ok: true, registered: true, devices: devices.length });
  }

  // 3. App 轮询状态
  if (req.method === 'GET' && url.pathname === '/status') {
    const token = url.searchParams.get('token') || '';
    const current = token ? devices.find(d => d.token === token) : null;
    return reply(200, {
      ok: true,
      version: VERSION,
      name: '客服来电服务',
      time: Math.floor(Date.now() / 1000),
      registered: token ? !!current : undefined,
      registeredAt: current ? current.updatedAt : (token ? 0 : undefined),
      devices: devices.map(d => ({
        name: d.name,
        hint: `${d.token.slice(0, 6)}…${d.token.slice(-4)}`,
        updatedAt: d.updatedAt,
        current: token ? d.token === token : false
      })),
      channels: CHANNELS,
      disabled: settings.disabled,
      apns: { env: cfg.env || 'sandbox', bundleId: cfg.bundleId }
    });
  }

  // 4. 触发来电（SmsForwarder webhook / App 测试按钮）
  if (url.pathname === '/notify') {
    const body = req.method === 'POST' ? await readBody() : {};
    const q = k => (url.searchParams.get(k) || '').trim();

    const deviceIn = String(body.device || q('device') || '').trim();
    const titleIn = String(body.title || q('title') || '').trim();
    const bodyIn = String(body.body || body.message || body.content || q('body') || q('message') || '').trim();
    const appIn = String(body.app || q('app') || '').trim();

    // 来电大字：通道名（闲鱼A）；副标题：消息摘要
    let caller = deviceIn;
    let summary = bodyIn;
    if (!caller && titleIn) {
      const m = titleIn.match(/^([^：:]{1,12})[：:]\s*(.*)$/);
      if (m) {
        caller = m[1].trim();
        if (!summary) summary = m[2].trim();
      } else {
        caller = titleIn;
      }
    }
    if (!caller) caller = '客服来电';
    caller = caller.slice(0, 16);
    if (summary.length > 90) summary = summary.slice(0, 90) + '…';

    if (settings.disabled.includes(caller)) {
      console.log(`[跳过] ${caller} 已在通道开关里关闭`);
      return reply(200, { ok: true, skipped: true, message: `「${caller}」通道已关闭` });
    }
    if (devices.length === 0) {
      return reply(400, { ok: false, error: '还没有 iPhone 注册。先在手机上打开「客服来电」App，等它注册成功。' });
    }

    const id = crypto.randomUUID();
    const ts = Math.floor(Date.now() / 1000);
    const payload = { id, device: caller, title: titleIn || caller, body: summary, app: appIn, ts };

    const started = Date.now();
    const results = [];
    for (const d of devices) {
      const r = await sendVoip(d.token, payload);
      results.push({
        ok: r.ok,
        status: r.status,
        reason: r.ok ? '' : explainApns(r.status, r.reason),
        raw: r.ok ? '' : String(r.reason || '').slice(0, 200)
      });
    }
    const okCount = results.filter(r => r.ok).length;
    const firstFail = results.find(r => !r.ok);

    addEvent({
      id,
      ts,
      device: caller,
      detail: summary,
      status: okCount > 0 ? 'sent' : 'failed',
      reason: okCount > 0 ? '' : (firstFail ? firstFail.reason : '')
    });

    console.log(`[来电] ${caller}「${summary.slice(0, 30)}」 → ${okCount}/${results.length} 成功 · ${Date.now() - started}ms`
      + (okCount === 0 && firstFail ? ` · 失败原因：${firstFail.reason}` : ''));

    if (okCount > 0) {
      return reply(200, { ok: true, id, sent: results.length, okCount });
    }
    return reply(502, {
      ok: false,
      id,
      sent: results.length,
      okCount: 0,
      error: firstFail ? firstFail.reason : 'APNs 推送失败',
      results
    });
  }

  // 5. 最近来电记录
  if (req.method === 'GET' && url.pathname === '/events') {
    const limit = Math.max(1, Math.min(60, parseInt(url.searchParams.get('limit') || '30', 10) || 30));
    return reply(200, { ok: true, events: events.slice(-limit).reverse() });
  }

  // 6. App 回报接听 / 挂断
  if (req.method === 'POST' && url.pathname === '/event') {
    const body = await readBody();
    const id = String(body.id || '');
    const action = String(body.action || '');
    const ev = events.find(e => e.id === id);
    if (ev && (action === 'answered' || action === 'declined')) {
      ev.status = action;
      ev.answeredAt = Math.floor(Date.now() / 1000);
      saveEvents();
      console.log(`[回执] ${ev.device} → ${action === 'answered' ? '已接听' : '已挂断'}`);
    }
    return reply(200, { ok: true });
  }

  // 7. 通道开关
  if (req.method === 'POST' && url.pathname === '/settings') {
    const body = await readBody();
    if (Array.isArray(body.disabled)) {
      settings.disabled = [...new Set(body.disabled.map(String).filter(s => s && s.length <= 20))].slice(0, 20);
      saveSettings();
      console.log(`[设置] 已关闭通道：${settings.disabled.length ? settings.disabled.join('、') : '无'}`);
    }
    return reply(200, { ok: true, disabled: settings.disabled });
  }

  reply(404, { ok: false, error: 'not found' });
});

server.on('error', err => {
  if (err.code === 'EADDRINUSE') {
    console.error(`端口 ${PORT} 已被占用：可能已经有一份服务在跑了，先关掉它再启动。`);
  } else {
    console.error('服务启动失败：', err.message);
  }
  process.exit(1);
});

server.listen(PORT, BIND, () => {
  console.log('');
  console.log(`客服来电服务 v${VERSION} 已启动`);
  console.log(`监听：http://${BIND}:${PORT}`);
  console.log(`推送通道：${APNS_HOST}${cfg.env === 'production' ? '（生产）' : '（沙盒，侧载版用这个）'}`);
  console.log(`Bundle ID：${cfg.bundleId}.voip`);
  console.log(`已注册设备：${devices.length} 台` + (devices.length ? `（${devices.map(d => d.name).join('、')}）` : ''));
  if (BIND === '0.0.0.0') {
    console.log('');
    console.log('本机内网地址（iPhone 的 App 里填这个）：');
    for (const ip of parseAddress()) console.log(`  http://${ip}:${PORT}`);
  } else {
    console.log('');
    console.log('当前仅监听回环地址，需通过 nginx / 反向代理从外部访问。');
  }
  console.log('');
});
