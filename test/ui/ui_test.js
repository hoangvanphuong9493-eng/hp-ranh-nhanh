// Thử hộp cài đặt thật (Chromium + plugin Ruby trên mô phỏng SketchUp):
//   node test/ui/ui_test.js            (HP_RUBY=… để chọn bản Ruby)
// Mỗi bài mở một hộp mới với kho mẫu mới.
const assert = require('assert/strict');
const { open } = require('./drive');

const tests = [];
const test = (name, fn, opts = {}) => tests.push({ name, fn, opts });

// The input / select of a form row by its label.
const field = (ui, label) => ui.page.locator('#form label.row').filter({ has: ui.page.locator(':scope > span', { hasText: new RegExp('^' + label + '$') }) }).locator('input, select').first();
const tplNamed = async (ui, name) => (await ui.store()).templates.find(t => t.name === name);
const typeIn = async (ui, loc, text, key = 'Enter') => { await loc.click(); await loc.fill(text); if (key) await loc.press(key); await ui.idle(); };
const active = ui => ui.page.evaluate(() => { const a = document.activeElement; const r = a && a.closest('label.row'); return r ? r.querySelector('span').textContent : (a && (a.id || a.tagName)); });

test('4 thẻ hiện đủ, không lỗi', async () => {
  const want = { groove: ['Rãnh', 'Dao', 'Chừa đầu rãnh', 'Soi dây'], hole: ['Lỗ', 'Dao'], shape: ['Biên dạng (1)', 'Dao'], door: ['Thông số chung'] };
  for (const kind of Object.keys(want)) {
    const ui = await open({ kind });
    try {
      const titles = await ui.page.$$eval('#form .sec > .sechead > span:first-child, #form .sec > summary > span:first-child', s => s.map(x => x.textContent));
      for (const w of want[kind]) assert.ok(titles.includes(w), `${kind}: thiếu mục ${w} (có ${titles})`);
      assert.equal(await ui.page.locator('#list button').count() > 0, true);
      assert.deepEqual(ui.errors, []);
    } finally { await ui.close(); }
  }
});

test('Enter sang ô kế tiếp, phép tính, dấu phẩy, ô sai', async ui => {
  await typeIn(ui, field(ui, 'Độ sâu cắt'), '18/2');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).depth, 9);
  assert.equal(await field(ui, 'Độ sâu cắt').inputValue(), '9');
  assert.equal(await active(ui), 'Hướng khi vẽ', 'Enter phải sang ô kế tiếp');
  await typeIn(ui, field(ui, 'Rộng rãnh'), '6,5');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).width, 6.5);
  await typeIn(ui, field(ui, 'Rộng rãnh'), '(700-2*18)/4');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).width, 166);
  // Wrong: red, not saved, and the save button says why.
  await typeIn(ui, field(ui, 'Đường kính dao'), '5mm');
  assert.equal(await field(ui, 'Đường kính dao').evaluate(i => i.classList.contains('bad')), true);
  assert.equal((await tplNamed(ui, 'RÃNH LED')).cutter, 5);
  await ui.page.click('#save_btn'); await ui.idle();
  assert.match(await ui.page.textContent('#saved'), /chưa đúng/);
  await typeIn(ui, field(ui, 'Đường kính dao'), '6');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).cutter, 6);
  assert.equal(await field(ui, 'Đường kính dao').evaluate(i => i.classList.contains('bad')), false);
});

test('↑/↓ tăng giảm rồi tự lưu (Shift 10, Alt 0,1)', async ui => {
  const d = field(ui, 'Độ sâu cắt');
  await d.click(); await d.press('ArrowUp'); await d.press('ArrowUp');
  assert.equal(await d.inputValue(), '9');
  await ui.page.waitForTimeout(600); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).depth, 9);
  await d.press('Shift+ArrowUp'); await d.press('Alt+ArrowDown');
  assert.equal(await d.inputValue(), '18.9');
  // Leaving the box saves at once.
  await field(ui, 'Rộng rãnh').click(); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).depth, 18.9);
});

test('Lần sau chỉ gửi phần thay đổi (nhẹ), không dựng lại form', async ui => {
  assert.ok(ui.payloads[0][1] > 40000, 'lần đầu gửi đủ: ' + ui.payloads[0][1]);
  await ui.page.evaluate(() => { document.querySelector('#form .sec').dataset.keep = '1'; });
  await typeIn(ui, field(ui, 'Độ sâu cắt'), '8');
  const after = ui.payloads.filter(p => p[0] === 'save').pop()[1];
  assert.ok(after < 20000, 'sau khi lưu chỉ gửi ' + after + ' byte');
  await ui.select(true);
  assert.equal(await ui.page.evaluate(() => document.querySelector('#form .sec').dataset.keep), '1', 'form bị dựng lại');
  // Another template: built again with its values.
  await ui.page.click('#list button:nth-child(2)'); await ui.idle();
  assert.equal(await ui.page.inputValue('#tpl_name'), 'RÃNH LED + SOI DÂY');
  assert.equal(await field(ui, 'Độ sâu cắt').inputValue(), '7');
  assert.deepEqual(ui.calls.filter(c => c[0] === 'select').length, 1);
});

test('Đang gõ dở thì tủ đổi chọn: giữ nguyên chữ đang gõ', async ui => {
  const w = field(ui, 'Rộng rãnh');
  await w.click(); await w.fill('12');
  await ui.select(false); await ui.select(true);
  assert.equal(await w.inputValue(), '12');
  assert.equal(await active(ui), 'Rộng rãnh');
  await w.press('Enter'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).width, 12);
});

test('Đổi mẫu vẫn giữ chỗ đang cuộn', async ui => {
  await ui.page.evaluate(() => { document.getElementById('panel').scrollTop = 120; });
  const before = await ui.page.evaluate(() => document.getElementById('panel').scrollTop);
  assert.ok(before > 50, 'khung phải cuộn được: ' + before);
  await ui.page.click('#list button:nth-child(2)'); await ui.idle();
  assert.equal(await ui.page.evaluate(() => document.getElementById('panel').scrollTop), before);
}, { height: 480 });

test('Danh sách mẫu có tóm tắt, ô tìm (không dấu)', async () => {
  let ui = await open({ kind: 'groove' });
  try {
    const subs = await ui.page.$$eval('#list small', s => s.map(x => x.textContent));
    assert.equal(subs[0], 'T2 · rộng 5 · sâu 7');
    assert.match(subs[1], /soi dây$/);
    assert.equal(await ui.page.isVisible('#filter'), false, 'ít mẫu thì không cần ô tìm');
  } finally { await ui.close(); }
  ui = await open({ kind: 'door' });
  try {
    const all = await ui.page.locator('#list button').count();
    assert.equal(await ui.page.isVisible('#filter'), true);
    await ui.page.fill('#filter', 'kinh vom');
    const shown = await ui.page.$$eval('#list button b', s => s.map(x => x.firstChild.textContent));
    assert.deepEqual(shown, ['CÁNH KÍNH VÒM']);
    await ui.page.fill('#filter', 'vom');
    const some = await ui.page.locator('#list button').count();
    assert.ok(some > 1 && some < all, `${some}/${all}`);
    await ui.page.press('#filter', 'Escape');
    assert.equal(await ui.page.locator('#list button').count(), all);
    await ui.page.fill('#filter', 'hem vuong'); await ui.page.press('#filter', 'Enter'); await ui.idle();
    assert.equal(await ui.page.inputValue('#tpl_name'), 'CÁNH KÍNH HÈM VUÔNG');
    assert.ok(ui.calls.some(c => c[0] === 'select'));
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
});

test('Ctrl+S lưu ngay', async ui => {
  const n = field(ui, 'Tên dao');
  await n.click(); await n.fill('T9'); await n.press('Control+s'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).tool, 'T9');
  assert.match(await ui.page.textContent('#saved'), /Đã lưu/);
});

test('Soi dây: bật / tắt, chọn phía', async ui => {
  assert.equal(await ui.page.locator('#form label.row:has-text("Soi dây đi về")').count(), 0);
  await ui.page.click('#form .sechead label.inline input'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).wire, true);
  await field(ui, 'Soi dây đi về').selectOption('left'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).wire_side, 'left');
  await typeIn(ui, field(ui, 'Sâu'), '4');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).wire_depth, 4);
  await ui.page.click('#form .sechead label.inline input'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).wire, false);
  assert.equal(await ui.page.locator('#form label.row:has-text("Soi dây đi về")').count(), 0);
});

test('Hướng rãnh: ô chọn và phím Tab', async ui => {
  await field(ui, 'Hướng khi vẽ').selectOption('ngang'); await ui.idle();
  assert.equal((await ui.store()).direction, 'ngang');
  await ui.page.click('.tabs'); await ui.page.keyboard.press('Tab'); await ui.idle();
  assert.equal((await ui.store()).direction, 'doc');
  assert.equal(await field(ui, 'Hướng khi vẽ').inputValue(), 'doc');
});

test('Cách vẽ: bấm 1 lần / kéo rãnh', async ui => {
  assert.equal(await field(ui, 'Cách vẽ').inputValue(), '');
  await field(ui, 'Cách vẽ').selectOption('keo'); await ui.idle();
  assert.equal((await ui.store()).drag, true);
  assert.match(await ui.page.textContent('#status'), /Kéo rãnh/);
  // Other changes in the box keep it.
  await typeIn(ui, field(ui, 'Độ sâu cắt'), '7');
  assert.equal(await field(ui, 'Cách vẽ').inputValue(), 'keo');
  await field(ui, 'Cách vẽ').selectOption(''); await ui.idle();
  assert.equal((await ui.store()).drag, false);
});

test('Chừa đầu rãnh: mở ra, sửa, tóm tắt', async ui => {
  const box = ui.page.locator('#form details.sec');
  assert.equal(await box.evaluate(d => d.open), false);
  await box.locator('summary').click();
  const left = box.locator('.ends input').first();
  await typeIn(ui, left, '-3');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).m_left, -3);
  await ui.page.click('#list button:nth-child(2)'); await ui.idle();
  await ui.page.click('#list button:nth-child(1)'); await ui.idle();
  assert.equal(await box.evaluate(d => d.open), true, 'mở lại như lần trước');
  assert.equal(await box.locator('summary .sum').textContent(), 'Trái -3');
});

test('Thêm, nhân bản, xóa mẫu', async ui => {
  const count = async () => (await ui.store()).templates.filter(t => (t.kind || 'groove') === 'groove').length;
  const n0 = await count();
  await ui.page.click('#add'); await ui.idle();
  assert.equal(await count(), n0 + 1);
  assert.equal(await active(ui), 'Tên mẫu');
  await ui.page.keyboard.type('RÃNH THỬ'); await ui.page.keyboard.press('Enter'); await ui.idle();
  assert.ok(await tplNamed(ui, 'RÃNH THỬ'));
  assert.equal(await ui.page.textContent('#list button.active b'), 'RÃNH THỬ');
  await ui.page.click('#copy'); await ui.idle();
  assert.equal(await count(), n0 + 2);
  assert.ok(await tplNamed(ui, 'RÃNH THỬ (bản sao)'));
  await ui.page.click('#del'); await ui.idle();
  assert.equal(await count(), n0 + 1);
  assert.deepEqual(ui.errors, []);
});

test('Bảng rãnh trên tủ: sửa số, Enter sang ô kế, xóa', async ui => {
  const inputs = ui.page.locator('#marks input');
  assert.equal(await inputs.count(), 5); // cách cạnh, rộng, sâu, chừa đầu trái / phải
  await typeIn(ui, inputs.nth(0), '40');
  assert.equal((await ui.store()).marks[0].offset, 40);
  assert.equal(await ui.page.evaluate(() => [...document.querySelectorAll('#marks input')].indexOf(document.activeElement)), 1, 'Enter sang ô Rộng');
  await ui.page.keyboard.type('8'); await ui.page.keyboard.press('Enter'); await ui.idle();
  assert.equal((await ui.store()).marks[0].width, 8);
  // Chừa đầu (1.6.7): where the groove starts / ends along the board.
  assert.match(await inputs.nth(3).getAttribute('title'), /chừa đầu trái/);
  await typeIn(ui, inputs.nth(3), '100');
  await typeIn(ui, inputs.nth(4), '50+50');
  let m = (await ui.store()).marks[0];
  assert.deepEqual([m.m_left, m.m_right, m.offset, m.width], [100, 100, 40, 8]);
  assert.equal(m._ends, undefined, 'không lưu _ends vào rãnh');
  assert.equal(await inputs.nth(3).inputValue(), '100');
  await typeIn(ui, inputs.nth(3), '6000');
  assert.equal((await ui.store()).marks[0].m_left, 100, 'số ngoài khoảng: không lưu');
  await ui.page.click('#marks button'); await ui.idle();
  assert.equal((await ui.store()).marks.length, 0);
  assert.match(await ui.page.textContent('#marks_title'), /\(0\)/);
});

test('Cánh: thêm ô kính, sửa, thu gọn, xem trước', async () => {
  const ui = await open({ kind: 'door' });
  try {
    const n0 = (await tplNamed(ui, 'CÁNH SOI KHUNG')).elements.length;
    await ui.page.click('text=＋ Thêm ô kính'); await ui.idle();
    const t = await tplNamed(ui, 'CÁNH SOI KHUNG');
    assert.equal(t.elements.length, n0 + 1);
    assert.equal(t.elements[n0].type, 'glass');
    assert.equal(await ui.page.locator('.card').count(), n0 + 1);
    // Position of the first element: typed, saved, the preview follows.
    const left = ui.page.locator('.card').first().locator('label.cell:has-text("Trái") input');
    const before = await ui.page.innerHTML('.doorside svg');
    await typeIn(ui, left, '50+20');
    assert.equal((await tplNamed(ui, 'CÁNH SOI KHUNG')).elements[0].left, 70);
    assert.notEqual(await ui.page.innerHTML('.doorside svg'), before);
    // Rebate width of the glass.
    await typeIn(ui, ui.page.locator('.card').nth(n0).locator('label.cell:has-text("Rộng hèm") input'), '12');
    assert.equal((await tplNamed(ui, 'CÁNH SOI KHUNG')).elements[n0].hem_width, 12);
    await ui.page.click('text=Thu gọn hết');
    assert.equal(await ui.page.locator('.card.closed').count(), n0 + 1);
    assert.match(await ui.page.textContent('.card .sum'), /Trái 70/);
    await ui.select(true);
    assert.equal(await ui.page.locator('.card.closed').count(), n0 + 1, 'vẫn thu gọn sau khi làm mới');
    await ui.page.click('.card .sum');
    assert.equal(await ui.page.locator('.card.closed').count(), n0);
    await ui.page.click('#reset'); await ui.idle();
    assert.ok(ui.calls.some(c => c[0] === 'reset_doors'));
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
});

test('Lỗ nhanh: nhập số, ↑ số lượng', async () => {
  const ui = await open({ kind: 'hole' });
  try {
    await typeIn(ui, field(ui, 'Đường kính'), '35');
    assert.equal((await tplNamed(ui, 'D60')).diameter, 35);
    const c = field(ui, 'Số lượng');
    await c.click(); await c.press('ArrowUp'); await c.press('Enter'); await ui.idle();
    assert.equal((await tplNamed(ui, 'D60')).count, 2);
    assert.equal(await ui.page.textContent('#list small'), 'Ø35 · sâu 17,7 · 2 lỗ · dao 2');
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
});

test('Rãnh tùy chỉnh: thêm / bỏ biên dạng', async () => {
  const ui = await open({ kind: 'shape' });
  try {
    const name = 'TAY NẮM ÂM 160×40';
    assert.equal(await ui.page.locator('table.items button').isDisabled(), true, 'còn 1 biên dạng thì không bỏ được');
    await ui.page.click('text=＋ Thêm biên dạng'); await ui.idle();
    assert.equal((await tplNamed(ui, name)).profiles.length, 2);
    await typeIn(ui, ui.page.locator('table.items tr').nth(2).locator('input').first(), '80');
    assert.equal((await tplNamed(ui, name)).profiles[1].w, 80);
    await ui.page.locator('table.items tr').nth(2).locator('button').click(); await ui.idle();
    assert.equal((await tplNamed(ui, name)).profiles.length, 1);
    await typeIn(ui, field(ui, 'Độ sâu cắt'), '10');
    assert.equal((await tplNamed(ui, name)).depth, 10);
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
});

test('Nút Vẽ / Áp dụng lưu số đang gõ rồi dùng', async ui => {
  const d = field(ui, 'Độ sâu cắt');
  await d.click(); await d.fill('6');
  await ui.page.click('#use'); await ui.idle();
  assert.equal((await tplNamed(ui, 'RÃNH LED')).depth, 6);
  assert.ok(ui.calls.some(c => c[0] === 'use_now'));
});

test('Số ngoài khoảng: báo lỗi rõ, ô đỏ, không bị "Đã lưu" che mất', async ui => {
  await typeIn(ui, field(ui, 'Độ sâu cắt'), '200');
  assert.equal((await tplNamed(ui, 'RÃNH LED')).depth, 7);
  assert.equal(await ui.page.textContent('#saved'), 'Chưa lưu: Độ sâu cắt: ngoài khoảng 0,1–100.');
  assert.equal(await field(ui, 'Độ sâu cắt').evaluate(i => i.classList.contains('bad')), true);
  assert.equal(ui.payloads.filter(p => p[0] === 'save').length, 1);
  // Another box changed meanwhile: not saved while the red one is wrong.
  await typeIn(ui, field(ui, 'Đường kính dao'), '6');
  assert.match(await ui.page.textContent('#saved'), /chưa đúng/);
  await typeIn(ui, field(ui, 'Độ sâu cắt'), '20');
  const t = await tplNamed(ui, 'RÃNH LED');
  assert.equal(t.depth, 20);
  assert.equal(t.cutter, 6);
  assert.match(await ui.page.textContent('#saved'), /Đã lưu/);
});

test('Cánh: đổi loại, tắt hèm kính, biên dạng mẫu, Mặc định, hướng dẫn', async () => {
  let ui = await open({ kind: 'door' });
  try {
    await ui.page.click('#list button:has-text("CÁNH KÍNH HÈM VUÔNG")'); await ui.idle();
    const name = 'CÁNH KÍNH HÈM VUÔNG';
    await ui.page.locator('.card .cardhead input[type=checkbox], .card .checkcell input').first().uncheck(); await ui.idle();
    assert.equal((await tplNamed(ui, name)).elements[0].hem, false);
    assert.equal(await ui.page.locator('.card label.cell:has-text("Rộng hèm")').count(), 0);
    await ui.page.locator('.card .cardhead select').first().selectOption('frame'); await ui.idle();
    assert.equal((await tplNamed(ui, name)).elements[0].type, 'frame');
    assert.equal(await ui.page.locator('.card .subhead').first().textContent(), 'Vị trí — cách cạnh cánh');
    // Mặc định moves to this template.
    await ui.page.check('#form .head input[type=checkbox]'); await ui.idle();
    const doors = (await ui.store()).templates.filter(t => t.kind === 'door');
    assert.deepEqual(doors.filter(t => t.default).map(t => t.name), [name]);
    assert.equal(await ui.page.locator('#list button.active .def').count(), 1);
    // The ⓘ help stays open once opened.
    await ui.page.click('#form details.tip summary');
    await ui.page.click('#list button:nth-child(1)'); await ui.idle();
    assert.equal(await ui.page.locator('#form details.tip').evaluate(d => d.open), true);
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
  ui = await open({ kind: 'shape' });
  try {
    const sample = await ui.page.locator('.itembar select option').nth(1).getAttribute('value');
    await ui.page.locator('.itembar select').selectOption(sample); await ui.idle();
    assert.ok((await tplNamed(ui, 'TAY NẮM ÂM 160×40')).profiles.length > 1);
    assert.ok(await ui.page.locator('.preview svg polygon').count() > 1);
    assert.deepEqual(ui.errors, []);
  } finally { await ui.close(); }
});

(async () => {
  let failed = 0;
  const run = tests.filter(x => !process.env.HP_ONLY || x.name.includes(process.env.HP_ONLY));
  for (const t of run) {
    const t0 = Date.now();
    let ui = null;
    try {
      if (t.fn.length) { ui = await open({ kind: 'groove', ...t.opts }); await t.fn(ui); assert.deepEqual(ui.errors, [], 'lỗi JS'); } else await t.fn();
      console.log(`  ok  ${t.name} (${Date.now() - t0} ms)`);
    } catch (e) {
      failed += 1;
      console.log(`LỖI  ${t.name}\n      ${e.message.split('\n').join('\n      ')}`);
    } finally { if (ui) await ui.close(); }
  }
  console.log(failed ? `${failed}/${run.length} bài LỖI` : `${run.length} bài: KHÔNG CÓ LỖI`);
  process.exit(failed ? 1 : 0);
})();
