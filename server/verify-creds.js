/**
 * 凭据自检：用你填好的 config.json 去问一次苹果
 * 用一个假的设备 token 发推送，看苹果怎么回答：
 *   BadDeviceToken      → 凭据完全正确（苹果认了你的 Key，只是嫌 token 是假的）
 *   InvalidProviderToken→ Key ID / Team ID / .p8 三者对不上
 *   BadTopic            → bundleId 写错，或该 App ID 没开 Push Notifications
 * 用法：node verify-creds.js
 */

const http2 = require('http2');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = __dirname;
const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, 'config.json'), 'utf8'));

const now = Math.floor(Date.now() / 1000);
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const signingInput = `${b64({ alg: 'ES256', kid: cfg.keyId })}.${b64({ iss: cfg.teamId, iat: now })}`;

const keyPath = path.isAbsolute(cfg.keyFile) ? cfg.keyFile : path.join(ROOT, cfg.keyFile);
if (!fs.existsSync(keyPath)) {
  console.log(`✗ 找不到密钥文件：${keyPath}`);
  process.exit(1);
}

let jwt;
try {
  const sig = crypto.createSign('SHA256').update(signingInput)
    .sign({ key: fs.readFileSync(keyPath), dsaEncoding: 'ieee-p1363' });
  jwt = `${signingInput}.${sig.toString('base64url')}`;
} catch (e) {
  console.log('✗ .p8 文件读不了，可能不是苹果给你的 AuthKey，或者下载时损坏了');
  console.log('  ' + e.message);
  process.exit(1);
}

const FAKE_TOKEN = '0'.repeat(64);
const HOST = (cfg.env === 'production') ? 'api.push.apple.com' : 'api.sandbox.push.apple.com';

const client = http2.connect(`https://${HOST}:443`);
client.on('error', e => {
  console.log('✗ 连不上苹果推送服务器：' + e.message);
  process.exit(1);
});

const req = client.request({
  ':method': 'POST',
  ':path': `/3/device/${FAKE_TOKEN}`,
  'authorization': `bearer ${jwt}`,
  'apns-topic': `${cfg.bundleId}.voip`,
  'apns-push-type': 'voip',
  'apns-priority': '10',
  'content-type': 'application/json'
});

let status = 0, body = '';
req.on('response', h => { status = h[':status']; });
req.on('data', c => { body += c; });
req.on('end', () => {
  client.close();
  let reason = '';
  try { reason = JSON.parse(body).reason || ''; } catch (e) { reason = body; }

  console.log(`验证通道：${HOST}`);
  console.log(`苹果回复：HTTP ${status}  ${reason}`);
  console.log('');

  if (reason === 'BadDeviceToken') {
    console.log('✓ 凭据全部正确，可以开始做真机测试了');
  } else if (reason === 'InvalidProviderToken') {
    console.log('✗ 凭据对不上，按顺序检查：');
    console.log('   1. keyId 是否等于 .p8 文件名里 AuthKey_ 后面那 10 位');
    console.log('   2. teamId 是否 10 位、和下载 Key 时那个团队一致');
    console.log('   3. .p8 是不是这个 Key ID 对应的文件（每个 Key 只能下一次）');
  } else if (reason === 'BadTopic') {
    console.log('✗ bundleId 不对，或者这个 App ID 没勾 Push Notifications');
    console.log(`   当前填的是：${cfg.bundleId}   实际请求的 topic：${cfg.bundleId}.voip`);
  } else if (reason === 'BadEnvironmentKeyInToken') {
    console.log('✗ 这把 Key 不支持当前通道。改 config.json 里的 "env"：');
    console.log('   侧载/开发版 App → "sandbox"    上架 App Store 版 → "production"');
  } else if (status === 200) {
    console.log('（意外成功，说明苹果接受了这个 token，不影响后续）');
  } else {
    console.log('没见过的返回，把上面这行发我');
  }
});

const payload = JSON.stringify({ title: '自检', body: 'self test' });
req.setEncoding('utf8');
req.end(payload);
