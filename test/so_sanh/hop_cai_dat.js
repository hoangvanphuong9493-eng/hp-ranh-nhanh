// Bấm từng mẫu trong hộp Cài đặt, rồi "Lưu" và "Dùng mẫu này": ghi lại dữ liệu
// trang gửi về plugin và kho mẫu sau đó. Dùng: node hop_cai_dat.js <root>
const path = require('path');
const { open } = require(path.join(process.argv[2], 'test/ui/drive.js'));
(async () => {
  const out = [];
  for (const kind of ['groove', 'hole', 'shape', 'door']) {
    const ui = await open({ kind });
    const n = await ui.page.locator('#list button').count();
    for (let i = 0; i < n; i++) {
      await ui.page.locator('#list button').nth(i).click(); await ui.idle();
      const name = await ui.page.inputValue('#form input[type=text]');
      const from = ui.calls.length;
      await ui.page.click('#save_btn'); await ui.idle();
      await ui.page.click('#use'); await ui.idle();
      const sent = ui.calls.slice(from).map(c => [c[0], c[1] ? JSON.parse(c[1]) : null]);
      out.push({ kind, name, sent });
    }
    out.push({ kind, store: (await ui.store()).templates, errors: ui.errors });
    await ui.close();
  }
  console.log(JSON.stringify(out));
})();
