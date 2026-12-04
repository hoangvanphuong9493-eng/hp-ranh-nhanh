# HP Rãnh Nhanh 1.6.7 (SketchUp 2021–2026)

Plugin chỉ còn **một chức năng: tạo rãnh nhanh trên tủ OneClick**. Các chức năng dựng khung tủ, chia đợt/vách, tạo cánh, xóa tấm, kho mẫu, bảng thuộc tính tủ HP đã bỏ.

## Cài đặt
Window › Extension Manager › gỡ **HP Tủ Tham Số** (bản cũ) › Install Extension › chọn `HP_Ranh_Nhanh_1.6.7.rbz` › khởi động lại SketchUp. Thanh công cụ **HP Rãnh Nhanh** có 1 nút; menu Extensions › HP Rãnh Nhanh.

## Lỗ nhanh (1.1.0)
- Nút **HP: Lỗ nhanh** (biểu tượng lỗ tròn) → hộp Cài đặt mở thẻ **Lỗ nhanh**, giống OneClick *Lỗ tùy biến*: Tên, Số lượng, Khoảng cách tâm, Đường kính, Số dao, Độ sâu cắt, Số lần xuống dao, Kiểu đường cắt (Đường cắt trong / Phay hốc / Khoan). Mẫu có sẵn: D60.
- Rê lên mặt tấm: tâm lỗ bám **2 cạnh gần nhất**. Bấm = tạo tại chuột; gõ `a;b` rồi Enter = cách cạnh 1 a mm, cạnh 2 b mm (được nhớ cho các lỗ sau, gõ `c` để quay lại theo chuột; gõ `a;` hay `;b` để chỉ cố định một cạnh). Số lượng > 1: các lỗ xếp hàng theo cạnh thứ hai, cách nhau Khoảng cách tâm.
- Lỗ là đường tròn thật nằm trong tấm, layer riêng "HP + tên mẫu".

## 1.6.7 — Kéo rãnh khi tạo; co kéo / dời rãnh bằng tay được giữ
- **Kéo rãnh (Rãnh nhanh):** hộp Cài đặt › Rãnh › **Cách vẽ** › *Kéo: bấm điểm đầu → điểm cuối* (hoặc khi đang vẽ: gõ `k` + Enter, hay chuột phải › *Kéo rãnh*). Bấm điểm đầu trên mặt tấm, rê theo chiều rãnh, bấm điểm cuối — hoặc nhấn giữ chuột, rê rồi thả. Rãnh chỉ chạy từ điểm đầu đến điểm cuối (lưu thành hai "chừa đầu", nên đổi cỡ tủ vẫn đúng).
  - Đang rê: gõ **chiều dài** (mm) rồi Enter = rãnh dài đúng số đó, theo hướng đang rê. Ô đo hiện "Dài rãnh".
  - Cạnh tham chiếu: cạnh gần điểm đầu hơn (hoặc số đã gõ trước khi bấm, vd `50` + Enter). Tab / ← → (Ngang / Dọc) vẫn dùng được.
  - Bấm lại đúng điểm đầu = rãnh hết chiều dài tấm như trước. Esc = bỏ điểm đầu.
  - Tắt *Kéo rãnh* (mặc định) thì bấm 1 lần = rãnh hết chiều dài tấm, **y như bản trước**.
- **Co kéo / dời rãnh bằng tay không còn bị trả về kích thước cũ:** Scale nhóm rãnh cho ngắn / dài, Move dọc theo tấm, mở nhóm kéo cạnh đầu rãnh, kéo rộng rãnh, xoay rãnh 90°, copy rãnh sang chỗ khác trên cùng tấm — plugin đo lại hình chữ nhật đang vẽ và ghi vào rãnh (chừa đầu, cách cạnh, rộng), sau đó đổi cỡ tủ vẫn giữ đúng. Trước đây chỉ có dời ngang (đổi cách cạnh) được giữ; kéo dài / dời dọc bị vẽ lại như cũ.
  - Sửa méo (không còn là hình chữ nhật) thì rãnh vẽ lại như cũ.
- **Bảng rãnh trên tủ** có thêm cột **Chừa đầu** (hai ô: đầu trái / phải, hoặc trước / sau…) để sửa chính xác điểm đầu, điểm cuối rãnh.
- Phần vẽ rãnh bấm 1 lần, lỗ, cánh, dữ liệu mẫu và liên kết HP Gcode giữ nguyên.

## 1.6.6 — Hộp Cài đặt gọn và nhanh tay hơn
- **Các ô xếp theo nhóm**, việc hay dùng ở trên: Rãnh (Rộng, Sâu, Hướng khi vẽ) · Dao (Tên dao, Đường kính, Kiểu cắt, Số lượt, Tính chi phí) · Chừa đầu rãnh (thu gọn khi đều 0, có dòng tóm tắt) · Soi dây (bật ngay ở tiêu đề, chỉ hiện ô khi bật). Lỗ nhanh: Lỗ / Dao. Ô số có đơn vị **mm**. Tên mẫu và Mặc định cùng một dòng. Rãnh nhanh / Lỗ nhanh vừa một màn hình, ít phải lăn chuột.
- **Gõ số nhanh hơn:**
  - **Enter** = lưu và sang ô kế tiếp (không phải bấm chuột từng ô).
  - **↑ / ↓** tăng / giảm 1 (Shift: 10, Alt: 0,1), tự lưu khi dừng tay.
  - Gõ **phép tính**: `600/2`, `18+5`, `(700-2*18)/3` → ô hiện kết quả. Dấu phẩy `16,8` như dấu chấm.
  - **Ctrl+S** lưu ngay.
- **Danh sách mẫu** có dòng tóm tắt dưới tên (vd `T2 · rộng 5 · sâu 7 · soi dây`, `Ø60 · sâu 17,7`, `Khung + Chéo`) để chọn đúng mẫu ngay. Nhiều mẫu (Cánh biên dạng) có **ô Tìm mẫu**, gõ không dấu được (`kinh vom`), Enter = dùng mẫu đầu tiên, Esc = xoá tìm.
- **Báo lỗi đúng:** trước đây nhập số ngoài khoảng cho phép (vd Độ sâu 200) thì mẫu **không được lưu nhưng hộp lại báo "✓ Đã lưu"**. Nay báo rõ "Chưa lưu: Độ sâu cắt: ngoài khoảng 0,1–100." và ô đó viền đỏ.
- **Mượt hơn:** hộp chỉ nhận danh sách hình mẫu / kiểu cắt một lần khi mở (trước đây ~60 KB mỗi lần lưu hay đổi chọn, nay ~11 KB); mỗi thao tác chỉ làm mới một lần (trước đây hai lần). Chọn tủ khác, lưu một ô: form không bị dựng lại, giữ nguyên chỗ đang cuộn, ô đang gõ và các mục đang mở.
- **Cánh biên dạng:** nút **Thu gọn hết / Mở hết**; thẻ đã thu gọn bấm vào dòng tóm tắt là mở; ô kính / biên dạng mới thêm mở sẵn; "Thông số chung" thành mục gấp gọn. Cỡ cánh xem trước, các thẻ / mục đang mở, ⓘ Hướng dẫn được **nhớ** cho lần mở sau.
- **Rãnh / lỗ trên tủ đang chọn** thành bảng (Loại · Mẫu · Tấm · Cách cạnh · Rộng · Sâu), mở sẵn; sửa số rồi Enter sang ô kế tiếp.
- Các ghi chú dài gói vào **ⓘ Hướng dẫn** (bấm để xem).
- Phần vẽ rãnh / lỗ / cánh, dữ liệu mẫu và liên kết HP Gcode giữ nguyên.

## 1.6.5 — Explode không còn làm mất / không nhận rãnh
- **Explode (hoặc xoá) nhóm "HP Rãnh tự do"** (nhóm giữ dữ liệu rãnh): trước đây plugin mất hết dữ liệu, đổi cỡ tủ sau đó thì rãnh biến mất. Nay mỗi nhóm rãnh vẽ trong tấm vẫn giữ đủ thông số của nó, và plugin **tự nhận lại** rãnh ngay sau đó.
- **Explode tủ OneClick:** các tấm OneClick đứng riêng được nhận như tấm riêng — rãnh / lỗ cũ được nhận lại (soi dây nằm trên hồi khác tấm với rãnh LED được giữ thành rãnh thường đúng chỗ), công cụ rê lên tấm được, tạo thêm rãnh được, sửa cỡ tấm rãnh đi theo. Tấm trong khung phụ (khung cánh…) cũng vậy.
- Nhóm "HP Rãnh tự do" được **ẩn** (không còn hiện như một group lạ dễ bị explode / xoá nhầm).
- Mở tệp cũ đã mất nhóm dữ liệu: bật công cụ rãnh / lỗ là rãnh được nhận lại.
- Bản sao tấm (Ctrl+Move, cùng định nghĩa) không lấy rãnh của tấm gốc.
- Explode chính tấm (tấm không còn là group): không còn tấm để gắn rãnh — nhóm rãnh vẫn nằm đó nhưng không còn đi theo tấm.

## 1.6.4 — Đổi kích thước không mất rãnh trên tấm vẽ tay / tủ không phải OneClick
- **Lỗi:** với tấm vẽ tay (cả tủ không phải OneClick, mỗi tấm được nhận là tấm vẽ tay), nhóm rãnh nằm bên trong group của tủ. Khi công cụ tạo tủ dựng lại tủ lúc đổi kích thước (xoá bên trong rồi vẽ tấm mới), nhóm rãnh bị xoá theo và tấm mới không được nhận lại → mất hết rãnh.
- **Sửa:**
  - Nhóm rãnh của tấm vẽ tay nằm ở gốc mô hình (ngoài mọi group), đặt đúng chỗ tấm; công cụ tạo tủ dựng lại tủ không xoá được.
  - Tấm được dựng lại (kể cả to / nhỏ hơn, đánh số lại [n]) được nhận lại theo tên và vị trí gần nhất; hai tủ có tấm cùng tên không bị lẫn.
  - Nhóm rãnh làm bằng 1.6.2–1.6.3 (đang nằm trong group tủ) tự chuyển ra gốc mô hình ở lần lưu kế tiếp, rãnh giữ nguyên.
  - Tấm bị xoá hẳn: dữ liệu rãnh được giữ, không lỗi.
- Tủ OneClick không thay đổi gì.

## 1.6.3 — Không còn điểm chấm làm sai khung bao
- **Lỗi:** mỗi nhóm rãnh ("HP Rãnh tự do — …") giữ một điểm dựng (construction point) để SketchUp không tự xoá nhóm. Điểm đó nằm ở gốc toạ độ của tủ / tấm — có khi ở ngoài tấm (ví dụ cao phía trên tủ) — nên hiện ra như một dấu chấm và làm khung bao của tủ to ra.
- **Sửa:** điểm dựng được đặt ở giữa tủ / tấm (luôn nằm bên trong) và được ẩn. Các nhóm rãnh làm bằng bản cũ tự sửa một lần ở lần vẽ lại kế tiếp (rãnh giữ nguyên).
- Các phần khác giữ nguyên.

## 1.6.2 — Rãnh / lỗ trên tấm vẽ tay (group tự vẽ)
- Rãnh nhanh, lỗ nhanh, rãnh tùy chỉnh nay dùng được trên **group / component vẽ tay** (không phải tấm OneClick): rê lên mặt tấm và bấm như với tấm OneClick (Tab Ngang / Dọc, gõ khoảng cách… như cũ).
  - Nhận là tấm khi: không có dữ liệu OneClick, có ít nhất 6 mặt, dày 1–60 mm, dài từ 20 mm.
  - Tấm đứng riêng, nằm trong group thường, hoặc đặt trong tủ OneClick đều được; tấm bị Scale được đo đúng cỡ thật (rãnh không bị kéo giãn); tấm xoay / nghiêng được.
  - Sửa cỡ tấm (kéo dài trong group) → rãnh / lỗ đi theo; đang mở group để vẽ thì chờ, ra khỏi group mới vẽ lại.
  - Rãnh có liên kết HP Gcode như trên tấm OneClick.
- Các phần khác giữ nguyên (không sửa).

## 1.6.1 — Khôi phục cánh kính chắc chắn
- **Chọn khung cánh được:** "Khôi phục cánh" / áp mẫu cánh nhận cả khung cánh (nhóm chứa các cánh, chọn khi đang mở tủ), nhóm lớn chứa cả tủ, hoặc nhóm hèm trong cánh — không chỉ "cả tủ" hay "từng cánh". (Trước đây báo "Chọn cánh cần khôi phục…".)
- **Không còn mất bản lưu cánh gốc:** khi cánh tạm không được nhận là tấm (OneClick đang dựng lại…) bản lưu bị xóa → lỗ kính không lấp lại được. Nay bản lưu được giữ đến khi cánh thật sự không còn trong mô hình; OneClick chạm vào cánh mà cỡ không đổi vẫn khôi phục từ bản lưu.
- **Cánh đã mất bản lưu (làm bằng bản cũ):** "Khôi phục cánh" hỏi rồi dựng lại thành tấm liền đúng kích thước cánh, giữ thuộc tính OneClick của các mặt; nhóm hèm cũ bị xóa.
- Cánh đã khoét kính vẫn được nhận là tấm thẳng (thành lỗ bo góc không làm nó bị coi là tấm chéo).
- Tủ OneClick tạo lại ở cùng chỗ: dùng lại nhóm rãnh cũ, không sinh nhóm thứ hai; khi khôi phục, cánh được bỏ khỏi cả nhóm rãnh cũ còn sót (không bị khoét lại).
- Báo lỗi khi khôi phục / áp mẫu không còn ghi "Chưa lưu:" (chỉ dùng khi lưu thông số lỗi).

## 1.6.0 — Chạy được trên SketchUp 2026
- Kiểm tra theo các thay đổi của SketchUp 2026 (Ruby 3.2, trình duyệt hộp thoại CEF 137, tọa độ màn hình logic từ 2025):
  - **Sửa:** SketchUp 2026 báo lỗi khi lấy nghịch đảo (`inverse`) của biến đổi thu một trục về 0. Phần OneClick bị thu về 0 (ẩn) nay không được coi là tấm và không đọc bên trong; tủ bị thu về 0 thì tạm không vẽ lại (không lỗi, không mất rãnh), về lại bình thường thì vẽ lại đủ. Trước đây một lỗi như vậy có thể làm hỏng lần vẽ lại cả tủ.
  - Không dùng hàm nào SketchUp 2026 bỏ hoặc sắp bỏ (`manifold?`, `send_action`…), không dùng hàm Ruby đã bỏ ở 3.2 (`File.exists?`, `taint`…); không sửa chuỗi hằng (sẵn cho Ruby 3.4 của SketchUp 2027).
  - "Kiểm tra tủ OneClick đang chọn" đánh dấu phần bị thu về 0.
- Đã chạy toàn bộ kiểm tra và rà soát (tấm thẳng, tấm chéo, đổi cỡ, tạo lại tủ, mọi mẫu) trên Ruby 3.2.6 (SketchUp 2024–2026), 2.7 (SketchUp 2021–2023) và 3.3: không lỗi.
- Cài trên SketchUp 2026: plugin chưa ký số, nên **Window › Extension Manager › Loading Policy** cần là "Unrestricted" (mặc định) hoặc "Approve Unidentified Extensions" (bấm cho phép HP Rãnh Nhanh khi khởi động).

## 1.5.9 — Đánh rãnh / lỗ trên tấm chéo (tủ cầu thang, tủ góc)
- **Lỗi:** plugin coi mọi tấm là hộp thẳng hàng với trục tủ, độ dày = chiều nhỏ nhất của hộp bao. Tấm nằm chéo (nóc tủ cầu thang…) có hộp bao rất lớn nên không được nhận là tấm → không đánh rãnh / lỗ được.
- **Sửa:** tấm chéo được đo theo trục riêng của nó (dọc tấm, ngang tấm, độ dày). Rãnh nhanh (Tự động / Ngang / Dọc), rãnh LED + soi dây, lỗ nhanh (cả lỗ 2 điểm), rãnh tùy chỉnh đều đặt đúng trên mặt chéo; xem trước khi rê chuột vẽ theo mặt chéo; OneClick kéo dài / dựng lại tấm chéo thì rãnh / lỗ đi theo. Tấm đứng thẳng như cũ không đổi gì.
- Trên tấm chéo, soi dây nằm ngay trên tấm đó (từ rãnh LED ra hết tấm phía sau).
- Rà soát: mọi mẫu rãnh / lỗ / rãnh tùy chỉnh trên tấm nghiêng 15°, 30°, 45°, 60°, -30° và nghiêng quanh cả 3 trục, cả hai mặt, rồi kéo dài tấm — 1056 điểm; cộng toàn bộ rà soát tấm thẳng — không lỗi.

## 1.5.8 — Thay đổi tủ không còn mất rãnh / lỗ
- **Lỗi:** khi thay đổi tủ, OneClick có thể sinh mã tấm mới, đánh lại số [n] hoặc tạo lại cả tủ thành đối tượng mới. Plugin không nhận ra tấm cũ nên coi là "tấm đã bỏ" và **xóa luôn** rãnh / lỗ, hoặc mất dấu cả tủ → mất hết.
- **Sửa:**
  - Nhận lại từng tấm theo mã tấm; không còn mã thì theo loại tấm, tên (bỏ số [n]), hướng tấm và vị trí trong tủ — mỗi tấm cũ ứng với đúng một tấm mới (hai đợt không bị lẫn nhau).
  - Tủ bị OneClick tạo lại thành đối tượng mới: tìm lại tủ đứng ở cùng chỗ.
  - **Không bao giờ tự xóa rãnh / lỗ nữa:** tấm thật sự không còn thì rãnh / lỗ được giữ, không vẽ, hiện trong danh sách là "tấm không còn" (bấm ✕ nếu muốn xóa); tấm quay lại thì rãnh / lỗ hiện lại. Rãnh của tấm đã bỏ không nhảy sang tấm khác ở xa.
  - Tủ đổi bất kỳ tấm nào (kể cả tấm chưa có rãnh) đều được nhận ra để vẽ lại.
- Rà soát: mọi mẫu rãnh / lỗ / rãnh tùy chỉnh trên mọi loại tấm và mọi hướng, mỗi trường hợp: đổi cỡ 2 lần + tạo lại cả tủ với mã / số tấm mới + xóa nhóm; mọi mẫu cánh — 1573 điểm, không lỗi.
- Lưu ý: rãnh / lỗ đã bị bản cũ xóa trước khi cập nhật thì không lấy lại được (trừ khi Undo ngay trong SketchUp).

## 1.5.7 — Soi dây giữ liên kết khi đổi cỡ tủ, rãnh / lỗ không bị lệch
- **Soi dây đi theo rãnh LED:** trước đây soi dây là một rãnh riêng với số đo cố định, đổi cỡ tủ (đợt dời chỗ, tủ rộng / sâu thêm) thì soi dây đứng nguyên chỗ cũ — mất liên kết. Nay soi dây nhớ rãnh LED của nó và được tính lại mỗi lần tủ thay đổi: luôn từ tâm rãnh LED, luôn sát mặt đợt (đợt che kín). Sửa số đo rãnh LED → soi dây theo; xóa rãnh LED → soi dây xóa theo. (Soi dây tạo từ bản cũ vẫn giữ nguyên như trước; vẽ lại để có liên kết.)
- **Lỗi tương tự ở các chức năng khác:** khi OneClick đổi cỡ / dời một tấm và kéo theo nội dung bên trong, plugin có thể hiểu nhầm là bạn kéo rãnh / lỗ đi và đổi số đo của chúng (hoặc sinh bản sao). Nay chỉ khi tấm vẫn y nguyên (cùng tấm, cùng mặt, cùng cỡ) mới coi là bạn kéo rãnh / lỗ; còn lại rãnh, lỗ, rãnh tùy chỉnh luôn đo lại từ cạnh tấm.
- **Rãnh LED + soi dây dễ dùng như rãnh LED:** "Soi dây đi về" mặc định **Tự động** (hồi / mép gần chỗ bấm); chú thích con trỏ báo trước "soi dây → Hồi trái / phải"; soi dây không đặt được hay không vừa tấm thì rãnh LED vẫn được tạo (có báo), không chặn lần bấm.
- Rà soát: mọi mẫu rãnh / lỗ / rãnh tùy chỉnh trên mọi loại tấm, mọi hướng, mỗi trường hợp đổi cỡ tủ 2 lần (rộng ra, hẹp lại, đợt dời chỗ) + xóa nhóm; mọi mẫu cánh với 4 hướng vòm + khôi phục — 1053 điểm, không lỗi.

## 1.5.6 — Sửa lỗi rãnh LED + soi dây không làm được rãnh ngang
- **Lỗi gốc (từ 1.5.2):** với mẫu RÃNH LED + SOI DÂY, rê dưới đợt (Tự động hay Ngang) thì hình xem trước tính soi dây trên đợt thay vì trên hồi, báo "SOI DÂY: cạnh không thuộc mặt tấm" và chỉ còn khung đỏ. Nay mỗi rãnh được xem trước trên đúng tấm của nó (rãnh LED trên đợt, soi dây trên hồi); một phần có vấn đề thì phần còn lại vẫn hiện.
- Rãnh LED **ngang trên hồi** (Tab) với mẫu có soi dây: chỉ tạo rãnh LED (đã chạy ra phía sau), không còn soi dây chạy dọc lên; chú thích báo "không cần soi dây".
- Lỗ / rãnh **không vừa tấm** (vd lỗ D60 sâu 12 trên tấm hậu 10 mm): không lưu nữa (trước đây để lại một mục ẩn không vẽ được), thanh trạng thái báo lý do.
- Rà soát toàn bộ: mọi mẫu rãnh / lỗ / rãnh tùy chỉnh trên mọi loại tấm và mọi hướng, mọi mẫu cánh với 4 hướng vòm, khôi phục cánh, OneClick dựng lại tủ, xóa nhóm — không còn lỗi.

## 1.5.5 — Đổi rãnh ngang / dọc chắc chắn hơn
- Phím Tab có thể không tới được công cụ (hộp cài đặt đang giữ bàn phím, hoặc SketchUp tự dùng phím Tab). Nay có nhiều cách đổi **Hướng rãnh** (Tự động / Ngang / Dọc), cách nào cũng được:
  - Ô **"Hướng rãnh khi vẽ"** trong thẻ Rãnh nhanh (luôn dùng được, công cụ đang vẽ đổi theo ngay).
  - Phím **Tab** hoặc **→** (tiếp), **←** (lùi) khi đang vẽ; cả khi hộp cài đặt đang được chọn (không gõ trong ô).
  - Gõ **n** (ngang), **d** (dọc), **t** (tự động) rồi Enter.
  - **Chuột phải** khi đang vẽ › Hướng rãnh: Ngang / Dọc / Tự động.
- Bấm mẫu trong hộp cài đặt hoặc nút trên thanh công cụ: bàn phím được trả về cửa sổ SketchUp, nên Tab, gõ khoảng cách + Enter đi thẳng vào công cụ.
- Phím mũi tên dùng mã phím của SketchUp (đúng cả trên máy Mac).

## 1.5.4 — Rãnh LED ngang, soi dây giấu sau đợt, ổn định hơn
- **Rãnh LED nằm ngang:** khi vẽ Rãnh nhanh bấm **Tab** để đổi Tự động (theo cạnh gần nhất) → **Ngang** → **Dọc**. Ngang: rãnh chạy theo chiều rộng (đợt / nóc / đáy / hậu) hoặc từ trước ra sau (hồi). Lựa chọn được nhớ cho lần sau.
- **Soi dây nằm trên hồi, mép dưới bằng mặt dưới của đợt** (lắp đợt vào là che kín):
  - Rãnh LED dọc trên hồi → soi dây ở đợt gần điểm bấm nhất, chạy từ tâm rãnh LED ra hết hồi phía sau (không có đợt: tại điểm bấm như cũ).
  - Rãnh LED ngang dưới đợt → soi dây trên hồi trái / phải trong phần đợt che. Nóc / đáy nằm đè lên hồi: soi dây sát ngay dưới / trên tấm như trước.
- **Ổn định hơn:** không đặt được soi dây thì rãnh LED vẫn được tạo (báo ở thanh trạng thái), không chặn cả lần bấm. Menu chuột phải không còn đọc toàn bộ tấm của tủ mỗi lần bấm phải (không giật trên mô hình lớn).

## 1.5.3 — Sửa một cánh chỉ cánh đó đổi, vòm xoay hướng, soi dây đúng bên, đường bo mịn
- **Sửa một cánh, các cánh khác giữ nguyên:** lưu thông số mẫu chỉ cập nhật các cánh **đang chọn** dùng mẫu đó. Sửa lỗi gốc: các cánh cùng cỡ của OneClick dùng chung một definition, khoét lỗ một cánh làm thủng luôn các cánh kia — nay cánh được tách riêng trước khi khoét. Khôi phục cánh cũng chỉ tác động cánh đang chọn.
- **Vòm xoay hướng:** ô kính vòm, khung vòm, khung vai vòm có thêm "Hướng vòm": vòm ở trên / dưới / bên trái / bên phải (khoảng cách Trái/Phải/Trên/Dưới vẫn tính theo cạnh cánh thật).
- **Soi dây đúng bên:** rãnh LED dọc trên tấm hậu → soi dây từ tâm rãnh LED sang mép **trái / phải** tấm hậu (trước đây luôn chạy hết chiều ngang tủ). Rãnh LED trên đợt / nóc / đáy → soi dây trên hồi trái / phải. Rãnh LED trên hồi / vách → từ rãnh LED ra phía sau.
- **Đường bo mịn khi cắt:** góc bo, vòm, lỗ tròn, hình mẫu được chia đủ nhỏ để lệch tối đa 0,02 mm so với cung thật (trước: 8 đoạn / góc 90°); thành lỗ ô kính hiện mịn trong SketchUp.
- **Sửa lỗi:** đang dùng công cụ (rãnh / lỗ / cánh) mà sửa thông số trong hộp → lần bấm sau dùng ngay số mới (trước đây vẫn dùng số cũ đến khi chọn lại công cụ). Cánh áp từ bản cũ (chưa nhớ mẫu) được nhận theo tên mẫu.
- **Giao diện gọn, ít lăn chuột:** danh sách mẫu và phần thông số cuộn riêng, nút Lưu / Áp dụng luôn ở trên; thông số xếp 2 cột; thẻ Cánh biên dạng có hình xem trước cố định bên phải, mỗi biên dạng thu gọn được (▸), bo từng góc hiện thẳng, hèm kính gộp một khối; danh sách rãnh trên tủ thu gọn ở cuối.
- Mẫu "Cửa kính …" còn sót: bị bỏ khi hình giống mẫu "Cánh kính …" (khác layer, dao, độ sâu vẫn coi là trùng).

## 1.5.2 — Soi dây trên hồi, cánh theo đúng thông số, khôi phục cánh
- **Soi dây ở hồi trái / hồi phải:** thêm ô "Soi dây ở" (Hồi bên trái rãnh LED / Hồi bên phải rãnh LED / Ngay trên tấm có rãnh LED). Rãnh LED trên đợt / nóc / đáy → đường soi dây nằm trên mặt trong của hồi, sát mặt tấm có rãnh LED, chạy từ tâm rãnh LED ra hết hồi phía sau. Rãnh LED nằm trên hồi / vách → soi dây vẫn chạy ngay trên tấm đó.
- **Cánh ra đúng như cài đặt:** trước đây cánh đã áp mẫu giữ thông số cũ, sửa mẫu không đổi cánh. Nay mỗi cánh nhớ mẫu của nó: sửa thông số rồi lưu → mọi cánh đang dùng mẫu đó cập nhật ngay (lỗ kính, hèm, layer, dao, độ sâu). Nút "Áp dụng cho cánh đang chọn" luôn lưu thông số đang nhập trước rồi mới áp dụng.
- **↺ Khôi phục cánh:** nút trong thẻ Cánh biên dạng, menu Extensions › HP Rãnh Nhanh và chuột phải: bỏ biên dạng, lấp lỗ kính, cánh trở về như OneClick tạo.
- **Gia công từng biên dạng hiện rõ như Rãnh nhanh:** Tên layer (hiện tên layer sẽ tạo "HP …"), Tên dao (số dao), Kiểu đường cắt, Đường kính dao, Độ sâu cắt, Số lượt cắt, Mặt — cho cả phần đục thủng và hèm kính.
- Bỏ thêm bản trùng "Cửa kính …" còn sót trong danh sách (cùng hình với mẫu "Cánh kính …").

## 1.5.1 — Cánh kính đục thủng thật, hèm tính từ mép lỗ
- **Đục thủng thật:** áp mẫu cánh kính → tấm cánh được khoét thủng thật trong SketchUp (lỗ xuyên). Hình gốc của tấm được lưu lại: đổi mẫu khác / xóa cánh kính → tấm trở về như cũ; OneClick dựng lại tấm → tự khoét lại. HP Gcode đọc lỗ thủng như đường cắt trong của tấm (không sinh thêm đường cắt trùng).
- **Hèm kính tính từ mép lỗ thủng:** "Rộng hèm 10" = dải hèm rộng 10 mm từ mép lỗ ra ngoài (phay hốc dạng vành, không phay lại phần đã thủng).
  - **Theo hình ô kính:** dải đều 10 mm theo đúng hình lỗ (góc bo, vòm đồng tâm).
  - **Góc vuông:** dải 10 mm nhưng các góc ngoài vuông (không bo).
- **Giao diện Cánh biên dạng gọn hơn:** xem trước có kích thước sửa được và chú thích màu (lỗ thủng / hèm / phay hốc / đường); mỗi ô kính chia mục Vị trí – Bo góc – Gia công – Hèm kính; thông số ít dùng gấp lại.
- **Bỏ mẫu trùng:** còn 15 mẫu cánh: Soi khung, Khung bo góc, Khung chéo, Vòm, Vòm vai, Soi ngang, Soi dọc, Huỳnh M1, Huỳnh M3, Nan chớp, Kính, Kính bo góc, Kính vòm, Kính bo 2 góc chéo, Kính hèm vuông. Đã bỏ "Cánh 2 khung" (trùng Huỳnh M1) và "Cửa kính bo góc" (trùng Cánh kính bo góc); các mẫu "Cửa kính …" đổi tên thành "Cánh kính …". Bản cũ chưa sửa trong danh sách của bạn tự được bỏ; mẫu bạn đã sửa thì giữ nguyên.

## 1.5.0 — Ô kính (khoét thủng + hèm kính)
- Biên dạng cánh mới **Ô kính**: khoét thủng (độ sâu tự = độ dày cánh + "cắt sâu thêm" 0,3; layer **HP CẮT KÍNH**, Phay biên trong) theo hình: bo góc chung hoặc **bo từng góc** (trên trái / trên phải / dưới trái / dưới phải), đỉnh **vuông** hoặc **vòm** (độ vồng 0 = nửa tròn).
- **Hèm kính** đi kèm (layer **HP HÈM KÍNH**, mặt trong, Phay hốc): **Theo hình (offset)** — đều ra ngoài ô kính theo đúng hình (góc bo + rộng hèm, vòm đồng tâm) — hoặc **Hình vuông** bao ngoài. Rộng hèm, sâu hèm, layer, mặt, dao, kiểu cắt, đường kính dao, số lượt chỉnh riêng; tắt được.
- Mẫu có sẵn: Cửa kính bo góc, Cửa kính vòm, Cửa kính bo 2 góc chéo, Cửa kính hèm vuông.
- Sửa: khung vòm có bo góc đáy / ô vòm bị vẽ chéo (hình nơ).

## 1.4.0
- **Rãnh không tự dời khi mở sâu:** khi đang mở tủ OneClick / tấm / nhóm rãnh để chọn đường, plugin không đọc lại, không vẽ lại gì; chỉ kiểm tra khi bạn thoát ra.
- **Rãnh nhanh + soi dây:** tick "Tạo đường soi dây" (mẫu có sẵn **RÃNH LED + SOI DÂY**): mỗi lần tạo rãnh LED thêm đường soi dây cao (rộng) 5,3 mm, sâu riêng, tại điểm bấm dọc rãnh LED, chạy từ tâm rãnh LED ra hết tấm phía sau; layer **HP SOI DÂY**.
- **Rãnh tùy chỉnh – Hình mẫu:** ngôi sao, trái tim, mặt trăng, đám mây, gấu, thỏ, sư tử, voi, hà mã, cá voi, rùa, hươu cao cổ (chọn ở cột Hình, Rộng × Cao = khung bao).
- **Cánh biên dạng:** thêm Khung vai vòm, Nan chớp; mẫu mới theo tệp mẫu: Cánh huỳnh M1, Cánh huỳnh M3, Cánh kính, Cánh kính bo góc, Cánh nan chớp, Cánh vòm vai. Mỗi biên dạng có **layer riêng** (HP VBIT ON, HP HUỲNH ỔN, HP CẮT KÍNH, HP HÈM KÍNH, HP NAN CHỚP, HP VBIT IN… — sửa được), **mặt ngoài / mặt trong**, dao, kiểu cắt, đường kính dao, độ sâu, số lượt riêng (để trống = theo thông số chung). Cắt xuyên (cánh kính) được.
- **Lưu mẫu:** sửa lỗi lần sửa thứ hai trở đi không được lưu (khi plugin trả lời trong lúc bạn đang nhập).
- Mẫu có sẵn của bản mới được thêm vào danh sách của bạn một lần; mẫu bạn đã xóa không quay lại.

## 1.3.0 — lưu dễ, chọn là dùng, Rãnh tùy chỉnh, Cánh biên dạng
- **Lưu thông số:** sửa ô nào là tự lưu khi bấm sang ô khác/ra ngoài; thêm nút **💾 Lưu thông số** và dòng báo "✓ Đã lưu … / ● Chưa lưu". Ô số nhận cả dấu phẩy (16,8) và dấu chấm; ô sai hiện viền đỏ, không lưu.
- **Chọn là dùng:** bấm vào một mẫu trong danh sách là dùng ngay (công cụ bật luôn; mẫu cánh áp ngay cho cánh đang chọn).
- **Rãnh tùy chỉnh** (nút mới): một mẫu gồm nhiều biên dạng — Chữ nhật (bo góc), Oval, Tròn, Đa giác (số góc: 3 = tam giác, 6 = lục giác…) — với Rộng, Cao, Bán kính góc, Số góc, Lệch X/Y, Xoay; có **Biên dạng mẫu** (tay nắm âm, lục giác, tam giác, oval, 2 lỗ tay nắm 128…) và hình xem trước. Bấm lên mặt tấm để đặt (bắt điểm đường gióng), **Tab** xoay 90°, gõ `a;b` để đặt chính xác. Thông số dao, kiểu cắt, độ sâu, số lượt như Rãnh nhanh; mỗi biên dạng là một hốc trong HP Gcode.
- **Cánh biên dạng** (nút mới): mẫu soi mặt cánh — Khung (bo góc), Khung vòm, Đường soi ngang/dọc, Chéo; nhiều biên dạng trong một mẫu; khoảng cách đo từ cạnh cánh nên tự theo mọi cỡ cánh. Có sẵn: Soi khung, Khung bo góc, 2 khung, Vòm, Soi ngang, Soi dọc, Khung chéo.
  - Chọn các cánh (mở tủ OneClick, chọn cánh) hoặc chọn cả tủ, rồi bấm mẫu → áp dụng. Chưa chọn gì: bấm mẫu rồi bấm vào từng cánh.
  - Mỗi mặt cánh một mẫu (áp mẫu mới thay mẫu cũ). Mỗi mẫu một layer "HP + tên mẫu" trong thư mục **HP CÁNH BIÊN DẠNG**.
  - Kiểu cắt mặc định "Phay theo đường" (đường dao chạy trên đường soi) → HP Gcode đọc là đường phay theo vector.

## Tâm lỗ tại điểm bắt (1.2.2)
- Trỏ vào điểm đường gióng (điểm cuối, giao điểm, cạnh…): **tâm lỗ đặt đúng tại điểm đó**; khoảng cách gõ nhớ trước đó không áp dụng khi đang bắt điểm (dòng gợi ý ghi "tâm tại điểm bắt").
- Đường gióng / điểm không nằm trên mặt tấm (vd vẽ phía trước tủ) vẫn bắt được: lấy điểm trên mặt tấm nằm ngay dưới con trỏ theo hướng nhìn.

## Bắt điểm, số lượng 1 (1.2.1)
- Chuột của Rãnh nhanh / Lỗ nhanh **bắt điểm như SketchUp**: đường gióng (Tape Measure), cạnh, điểm cuối, điểm giữa, giao điểm; khi rê điểm 2 còn bắt theo **trục đỏ/xanh từ điểm 1** (đường thẳng hàng dễ). Điểm bắt được giữ chính xác 0,1 mm; tên điểm bắt hiện ở dòng gợi ý.
- **Số lượng 1 = bấm một lần, một lỗ** (1.2.0 luôn ra ít nhất 2 lỗ). Số lượng ≥ 2 mới dùng 2 điểm; số gõ trong lúc rê chỉ áp dụng cho lần đó, lần sau lại theo ô Số lượng của mẫu.
- Sửa: điểm 1 nay nằm đúng trên mặt tấm được bấm (1.2.0 lấy mặt dưới của tấm nên điểm 2 lệch khi nhìn nghiêng).

## Lỗ theo 2 điểm, dời/chép lỗ (1.2.0)
- **Bấm điểm 1** trên mặt tấm, **rê đến điểm 2**: hiện trước các lỗ chia đều từ điểm 1 đến điểm 2 (cả 2 đầu). Trong lúc rê **gõ số lỗ rồi Enter** để tạo ngay, hoặc **bấm điểm 2**. Số lỗ được nhớ cho lần sau. **Esc** = bỏ điểm 1.
- Bấm 2 lần tại cùng một chỗ = Số lượng lỗ của mẫu, cách nhau Khoảng cách tâm (như 1.1.0).
- Trước khi bấm điểm 1 vẫn gõ được `a;b` để đặt điểm 1 chính xác.
- **Dời lỗ/rãnh:** mở tấm, dùng **Move** kéo nhóm lỗ (hoặc rãnh) tới chỗ mới → lỗ ở lại đúng chỗ đó (không nhảy về chỗ cũ), bám lại 2 cạnh gần nhất ở vị trí mới. Rãnh dời theo chiều ngang của rãnh.
- **Chép lỗ:** Move + Ctrl (hoặc Copy/Paste vào tấm) → bản sao thành lỗ mới, cũng được HP Gcode đọc.

## Liên kết HP Gcode (1.1.0, cần HP Gcode 0.33.7 beta)
- Mỗi rãnh/lỗ mang sẵn dữ liệu gia công như liên kết OneClick: rãnh = liên kết *chanel*, lỗ = liên kết *khoan_moi*, kèm dao, độ sâu, số lượt, kiểu đường cắt, Ø lỗ lấy từ mẫu. HP Gcode đọc thẳng, không cần khai báo Layer ngoài.
- Độ sâu lớn hơn độ dày tấm (vd 17.7 trên tấm 17.5) = cắt xuyên; HP Gcode cho phép tới độ dày + "cắt sâu thêm" trong cài đặt của nó.

## Dùng
- Bấm nút **HP: Rãnh nhanh** → mở hộp **Cài đặt** (mẫu rãnh như OneClick › Liên kết khác) và bật công cụ.
- Rê lên mặt tấm của tủ OneClick: rãnh bám theo cạnh gần nhất. **Bấm** = tạo tại vị trí chuột; **gõ khoảng cách rồi Enter** = tạo cách cạnh đúng số mm.
- **Nhớ khoảng cách:** gõ 50 rồi Enter một lần, các rãnh sau (kể cả khi tắt/mở lại công cụ) đều cách cạnh 50 — chỉ cần bấm chuột. Gõ số khác để đổi; gõ **c** để quay lại lấy khoảng cách theo chuột.
- **↓ / ↑**: chọn tấm phía sau / phía trước (xuyên qua cánh, nóc, khung để vào đợt, vách bên trong). Tấm đang ẩn không che chuột.
- **Chừa đầu rãnh**: Trái/Phải (rãnh chạy ngang), Dưới/Trên (rãnh chạy đứng), Trước/Sau (rãnh chạy theo chiều sâu). Số âm (vd -3) = dao chạy lố ra ngoài cạnh tấm.
- Mẫu lưu ở `HP_Tu_Tham_So/ranh_mau.json` trong thư mục người dùng.

## Không nhận được đợt/vách?
Chọn cả tủ OneClick › Extensions › HP Rãnh Nhanh › **Kiểm tra tủ OneClick đang chọn**: báo số tấm nhận được và ghi cấu trúc tủ vào `HP_Tu_Tham_So/kiem_tra_oneclick.txt` (gửi tệp này để kiểm tra).

## Nhẹ máy (1.0.4)
- Không làm gì trong lúc OneClick (hay plugin khác) đang thao tác: chỉ kiểm tra **một lần**, 0,4 giây sau thao tác cuối, và chỉ khi trong bản vẽ có rãnh HP.
- Không đi vào các component không phải của OneClick (tay nắm, bản lề, mô hình tải về…).
- Hộp Cài đặt cập nhật một lần sau khi chọn xong; tệp mẫu chỉ đọc lại khi có thay đổi.

## Theo tủ OneClick
- **1.0.3:** mỗi rãnh là **một mặt phẳng tô màu trên layer riêng**, nằm trên mặt tấm và đặt **bên trong nhóm tấm** OneClick (đợt, hồi, vách…), giống các nhóm gia công của HP LINK. Không đục độ sâu vào tấm; độ sâu cắt chỉ lưu trong dữ liệu rãnh (`free_groove`). Plugin chỉ thêm nhóm rãnh vào trong tấm, không sửa mặt, cạnh hay thuộc tính của OneClick.
- Dữ liệu rãnh (tấm theo `sheet_id`, cạnh, khoảng cách) nằm trong nhóm **“HP Rãnh tự do — …”** cạnh tủ — đừng xóa nhóm này.
- **Xóa rãnh (1.0.5):** chọn nhóm rãnh trong tấm rồi bấm **Delete**, hoặc chuột phải › **HP: Xóa rãnh đã chọn**, hoặc bấm ✕ trong danh sách rãnh của hộp Cài đặt. Rãnh đã xóa không quay lại; Undo lấy lại được.
- **Mẫu mới (1.0.5):** bấm **＋ Thêm** → tạo mẫu "MẪU MỚI" chép thông số mẫu đang chọn, mẫu mới được chọn ngay và ô Tên sẵn sàng để gõ → gõ tên, Enter. Sửa các ô khác là tự lưu vào mẫu mới.
- OneClick đổi kích thước/dựng lại tủ hoặc di chuyển tủ → rãnh vẽ lại theo tấm mới, cùng bước Undo. Tấm bị bỏ → rãnh trên tấm đó bị bỏ.
- Mỗi tên rãnh một layer “HP + tên mẫu” trong thư mục layer **HP RÃNH TỰ DO**.
- Rãnh tạo bằng HP Tủ Tham Số 0.9.x vẫn dùng tiếp được.
- Giới hạn: xuất CNC của OneClick không đọc các rãnh này; sao chép tủ OneClick không sao chép nhóm rãnh.
