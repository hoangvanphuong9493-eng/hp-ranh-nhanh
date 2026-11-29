// Thử hộp cài đặt thật: trang groove_dialog.html trong Chromium, nối với
// plugin Ruby (test/ui/bridge.rb) — mỗi window.sketchup.<lệnh>(…) của trang
// chạy đúng lệnh Ruby đó, rồi các lệnh JS plugin gửi về được chạy trong trang.
// Dùng như thư viện: const ui = await open({ kind, width, height }) …
const { chromium } = require('/opt/node22/lib/node_modules/playwright');
const { spawn } = require('child_process');
const path = require('path');
const readline = require('readline');

const ROOT = path.resolve(__dirname, '../..');
const RUBY = process.env.HP_RUBY || '/opt/rbenv/versions/3.2.6/bin/ruby';

function startBridge(kind) {
  const ruby = spawn(RUBY, ['-Itest/mock', 'test/ui/bridge.rb', kind], { cwd: ROOT, stdio: ['pipe', 'pipe', 'inherit'] });
  const lines = readline.createInterface({ input: ruby.stdout });
  const waiting = [];
  lines.on('line', l => { const w = waiting.shift(); if (w) w(JSON.parse(l)); });
  const send = (name, args) => new Promise(res => { waiting.push(res); ruby.stdin.write(JSON.stringify({ name, args }) + '\n'); });
  return { send, stop: () => ruby.kill() };
}

async function open({ kind = 'groove', width = 1000, height = 700 } = {}) {
  const bridge = startBridge(kind);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width, height } });
  const errors = [];
  const calls = [];
  // Size of what the plugin sends back for each call (bytes).
  const payloads = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.exposeFunction('__hpBridge', async (name, args) => {
    calls.push([name, ...args]);
    const scripts = await bridge.send(name, args);
    payloads.push([name, scripts.reduce((n, s) => n + Buffer.byteLength(s), 0)]);
    return scripts;
  });
  await page.addInitScript(() => {
    window.sketchup = new Proxy({}, {
      get: (_, name) => (...args) => {
        window.__hpBusy = (window.__hpBusy || 0) + 1;
        window.__hpBridge(name, args).then(scripts => {
          scripts.forEach(s => { try { (0, eval)(s); } catch (e) { console.error(e.message); } });
          window.__hpBusy -= 1;
        });
      }
    });
  });
  await page.goto('file://' + path.join(ROOT, 'hp_parametric_cabinet/groove_dialog.html'));
  const ui = {
    page, errors, calls, payloads, browser,
    // What the plugin has saved: { templates, marks, direction }.
    store: async () => JSON.parse((await bridge.send('__store', []))[0]),
    // Wait until every call sent to Ruby has come back.
    idle: async () => { await page.waitForFunction(() => !window.__hpBusy, null, { timeout: 15000 }); await page.waitForTimeout(30); },
    select: async on => { await bridge.send('__select', [on]).then(s => page.evaluate(ss => ss.forEach(x => (0, eval)(x)), s)); await ui.idle(); },
    close: async () => { await browser.close(); bridge.stop(); }
  };
  await ui.idle();
  return ui;
}

module.exports = { open };

// node test/ui/drive.js shots <thư mục> [rộng] [cao]: chụp 4 thẻ.
if (require.main === module) {
  (async () => {
    const [, , cmd, out = '.', w = '1000', h = '700'] = process.argv;
    if (cmd !== 'shots') return;
    for (const kind of ['groove', 'hole', 'shape', 'door']) {
      const ui = await open({ kind, width: +w, height: +h });
      await ui.page.screenshot({ path: path.join(out, `${kind}.png`) });
      await ui.page.screenshot({ path: path.join(out, `${kind}_full.png`), fullPage: true });
      const tall = await ui.page.evaluate(() => { const p = document.querySelector('.panel'); return [p.scrollHeight, p.clientHeight]; });
      console.log(kind, 'cao nội dung / khung:', tall.join(' / '), 'lỗi:', ui.errors.length ? ui.errors : 'không');
      await ui.close();
    }
  })();
}
