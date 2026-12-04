# encoding: UTF-8
# Bản đang sửa có làm hỏng phần đang ổn định không? Chạy cùng các thao tác
# trên bản cũ (một commit git) và bản hiện tại rồi so kết quả:
#   ruby test/so_sanh/so_sanh.rb <commit cũ>        (vd 8d5374a = 1.6.5)
# 1. thao_tac.rb: mọi lệnh của hộp Cài đặt (chọn / lưu / dùng / thêm / xóa mẫu,
#    áp cánh, khôi phục cánh, sửa / xóa rãnh…) — so kho mẫu, mô hình (mặt,
#    cạnh, layer, dữ liệu), mẫu đang chọn, lời báo cuối cùng.
# 2. hop_cai_dat.js (cần Node + Playwright): bấm từng mẫu trong hộp, Lưu và
#    Dùng mẫu này — so dữ liệu trang gửi về plugin và kho mẫu sau đó.
# Chỉ in ra chỗ khác nhau; khác nhau mà không phải chỗ cố ý sửa là lỗi.
# Dữ liệu bản mới cố ý thêm thì bỏ qua: HP_BO_QUA="shapes,drag,_ends" ruby …
require 'json'
require 'tmpdir'
require 'fileutils'

ROOT = File.expand_path('../..', __dir__)
RUBY = ENV['HP_RUBY'] || RbConfig.ruby
ref = ARGV[0] or abort 'Dùng: ruby test/so_sanh/so_sanh.rb <commit cũ>'
here = File.join(ROOT, 'test/so_sanh')

def strip_ids(o)
  case o
  when Hash then o.reject { |k, _| k == 'id' }.transform_values { |v| strip_ids(v) }
  when Array then o.map { |v| strip_ids(v) }
  else o
  end
end

Dir.mktmpdir do |tmp|
  old = File.join(tmp, 'cu')
  system('git', '-C', ROOT, 'worktree', 'add', '-q', '--detach', old, ref, exception: true)
  begin
    # The old commit may not have the test bridge: use today's.
    FileUtils.mkdir_p(File.join(old, 'test/ui'))
    %w[bridge.rb drive.js].each { |f| FileUtils.cp(File.join(ROOT, 'test/ui', f), File.join(old, 'test/ui', f)) }
    bad = 0

    run = ->(root) { JSON.parse(IO.popen([RUBY, "-I#{root}/test/mock", File.join(here, 'thao_tac.rb'), root], err: File::NULL, &:read)) }
    a = run.call(old)
    b = run.call(ROOT)
    abort 'Hai bản chạy khác số bước.' unless a.map { |s| s['step'] } == b.map { |s| s['step'] }
    a.zip(b).each do |x, y|
      diff = %w[store model defaults tool].reject { |k| x[k] == y[k] }
      diff += (x['last'].keys | y['last'].keys).reject { |k| x['last'][k] == y['last'][k] }.map { |k| "báo:#{k}" }
      next if diff.empty?
      bad += 1
      puts "KHÁC  #{x['step']}: #{diff.join(', ')}"
      puts "      cũ: #{x['last']['message']}  |  mới: #{y['last']['message']}" if diff.any? { |d| d.start_with?('báo') }
    end
    puts "Thao tác: #{a.size} bước, số lần làm mới hộp cũ / mới: #{a.sum { |s| s['loads'] }} / #{b.sum { |s| s['loads'] }}"

    if system('node', '-e', "require('/opt/node22/lib/node_modules/playwright')", err: File::NULL)
      ui = ->(root) { strip_ids(JSON.parse(IO.popen(['node', File.join(here, 'hop_cai_dat.js'), root], err: File::NULL, &:read))) }
      a = ui.call(old)
      b = ui.call(ROOT)
      a.zip(b).each do |x, y|
        next if x == y
        bad += 1
        puts "KHÁC  hộp Cài đặt, #{x['kind']} #{x['name'] || '(kho mẫu / lỗi trang)'}"
      end
      puts "Hộp Cài đặt: #{a.count { |x| x['name'] }} mẫu đã bấm Lưu + Dùng."
    else
      puts '(Không có Playwright: bỏ qua phần so hộp Cài đặt.)'
    end
    puts bad.zero? ? 'GIỐNG HỆT BẢN CŨ' : "#{bad} chỗ khác bản cũ — xem có đúng là chỗ cố ý sửa không."
  ensure
    system('git', '-C', ROOT, 'worktree', 'remove', '--force', old)
  end
end
