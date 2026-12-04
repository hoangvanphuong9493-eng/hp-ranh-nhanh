# HP Rãnh Nhanh — tóm tắt quá trình làm việc

Tài liệu này tóm tắt cuộc trao đổi phát triển plugin (từ bản 1.0 đến 1.6.7), để lần sau có thể tiếp tục từ đây mà không cần đọc lại toàn bộ cuộc trò chuyện. Chi tiết từng bản nằm trong `hp_parametric_cabinet/README.md`.

## Plugin làm gì

Plugin SketchUp chạy trên tủ OneClick (và từ 1.6.2 trên cả tấm vẽ tay):

- **Rãnh nhanh** (rãnh LED…), tùy chọn kèm **đường soi dây**; Tab / ← → / gõ n-d-t đổi Ngang / Dọc / Tự động.
- **Lỗ nhanh**: một lỗ một lần bấm, hoặc một hàng lỗ chia đều giữa 2 điểm; bắt điểm đường gióng.
- **Rãnh tùy chỉnh**: nhiều biên dạng, có hình mẫu (con vật, ngôi sao…).
- **Cánh biên dạng**: khung, vòm, vai vòm, nan chớp, đường soi; **ô kính đục thủng thật** kèm **hèm kính** (theo hình hoặc góc vuông); vòm xoay 4 hướng; nút **Khôi phục cánh**.
- Mỗi rãnh / lỗ có layer "HP …" và liên kết sang **HP Gcode** (`gcode_type`, `config_data`).
- Rãnh tự đi theo khi tủ OneClick đổi kích thước hoặc dựng lại.

## Nguyên tắc đã thống nhất

- Không ghi dữ liệu vào `fuji_dict` của đối tượng OneClick; dữ liệu của plugin nằm trong nhóm "HP Rãnh tự do" (ẩn) và trong từng nhóm rãnh.
- Chạy được trên SketchUp 2021–2026: cú pháp Ruby 2.7, chạy thật trên Ruby 3.2 (SketchUp 2026).
- Phần đang ổn định thì không sửa; mỗi lỗi sửa kèm bài kiểm tra tái hiện đúng lỗi đó.
- Trước khi gửi bản mới: chạy `ruby test/so_sanh/so_sanh.rb <commit bản trước>`; mọi chỗ khác bản trước phải đúng là chỗ cố ý sửa (1.6.6 so với 1.6.5: chỉ khác lời báo khi lưu số ngoài khoảng; 1.6.7 so với 1.6.6: giống hệt khi bỏ qua dữ liệu mới `HP_BO_QUA="shapes,drag,_ends"`). Chạy thêm bộ kiểm tra của bản trước trên mã mới.
- Trả lời người dùng bằng tiếng Việt.

## Các lỗi lớn đã gặp và cách sửa

| Bản | Vấn đề | Cách sửa |
|---|---|---|
| 1.5.6 | Rãnh LED + soi dây không làm được rãnh ngang | Xem trước tính soi dây trên đúng tấm (hồi) |
| 1.5.7 | Soi dây không theo khi đổi cỡ tủ | Soi dây nhớ rãnh LED, tính lại mỗi lần vẽ |
| 1.5.8 | Thay đổi tủ (OneClick đổi mã tấm / tạo lại tủ) mất hết rãnh | Nhận lại tấm theo loại, tên, vị trí; không bao giờ tự xóa rãnh |
| 1.5.9 | Tấm chéo (tủ cầu thang) không đánh rãnh được | Đo tấm theo trục riêng của nó |
| 1.6.0 | SketchUp 2026 báo lỗi với biến đổi thu về 0 | Bỏ qua phần bị thu về 0 |
| 1.6.1 | Không khôi phục được cánh kính | Giữ bản lưu cánh gốc; nhận khung cánh; dựng lại cánh liền khi mất bản lưu |
| 1.6.2 | Group vẽ tay không đánh rãnh được | Nhận group vẽ tay là tấm |
| 1.6.3 | Điểm chấm làm sai khung bao | Điểm giữ nhóm đặt ở giữa và ẩn |
| 1.6.4 | Đổi kích thước tủ vẽ tay mất rãnh | Nhóm dữ liệu ra gốc mô hình; tìm lại tấm theo tên + vị trí |
| 1.6.5 | Explode làm mất / không nhận rãnh | Tự nhận lại rãnh từ chính các nhóm rãnh; nhận tấm OneClick sau explode; ẩn nhóm dữ liệu |
| 1.6.6 | Hộp Cài đặt khó dùng, phải lăn nhiều; số ngoài khoảng vẫn báo "Đã lưu" | Xếp ô theo nhóm, Enter / ↑↓ / phép tính, tóm tắt + tìm mẫu; gửi dữ liệu tĩnh một lần, làm mới một lần; báo lỗi đúng ô |
| 1.6.7 | Co kéo / dời rãnh bằng tay bị plugin vẽ lại như cũ; muốn kéo rãnh khi tạo | Đo hình chữ nhật nhóm rãnh, so với chính rãnh lúc vẽ (lưu trong nhóm), chỉ lấy phần sửa tay; dấu hình nhóm rãnh (`shapes`) để nhận ra sửa tay; chế độ Kéo rãnh (2 điểm / nhấn-giữ-thả / gõ chiều dài) |

## Việc còn để ngỏ

- Lỗi "rãnh LED + soi dây bị mất phần rãnh LED": người dùng dặn tạm để yên (chưa tái hiện được).
- Chưa kiểm chứng HP Gcode có xuất được rãnh trên tấm vẽ tay / tấm chéo hay không.
- Mọi kiểm tra chạy trên mô phỏng SketchUp (`test/mock`), chưa chạy trong SketchUp thật.

## Chạy kiểm tra

```
ruby -Itest/mock test/plugin_test.rb   # các bài kiểm tra
ruby -Itest/mock test/smoke.rb         # rà soát diện rộng mọi mẫu
node test/ui/ui_test.js                # hộp Cài đặt trong Chromium (19 bài)
ruby test/so_sanh/so_sanh.rb 8d5374a  # so với bản 1.6.5: chỉ in chỗ khác nhau
```

Đóng gói `.rbz`: nén `hp_parametric_cabinet.rb` và thư mục `hp_parametric_cabinet/` (không kèm `test/`).
