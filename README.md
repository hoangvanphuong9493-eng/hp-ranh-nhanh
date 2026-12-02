# HP Rãnh Nhanh

Plugin SketchUp (2021–2026): rãnh nhanh, lỗ nhanh, rãnh tùy chỉnh và cánh biên dạng trên tủ OneClick và tấm vẽ tay, liên kết sang HP Gcode.

- Mã plugin: `hp_parametric_cabinet.rb` và thư mục `hp_parametric_cabinet/`.
- Hướng dẫn và lịch sử từng bản: [`hp_parametric_cabinet/README.md`](hp_parametric_cabinet/README.md).
- Tóm tắt quá trình phát triển: [`docs/LICH_SU_TRAO_DOI.md`](docs/LICH_SU_TRAO_DOI.md).
- Kiểm tra (trên mô phỏng SketchUp): `ruby -Itest/mock test/plugin_test.rb` và `ruby -Itest/mock test/smoke.rb`.
- Kiểm tra hộp Cài đặt trong Chromium (cần Node + Playwright): `node test/ui/ui_test.js`; chụp 4 thẻ: `node test/ui/drive.js shots <thư mục>`.
- So với bản trước (phần ổn định có bị đổi không): `ruby test/so_sanh/so_sanh.rb <commit cũ>` — chạy cùng các thao tác trên hai bản, chỉ in chỗ khác nhau.

## Đóng gói bản cài

```
zip -r HP_Ranh_Nhanh.rbz hp_parametric_cabinet.rb hp_parametric_cabinet
```
