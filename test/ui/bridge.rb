# encoding: UTF-8
# Cầu nối thử giao diện: chạy plugin thật trên mô phỏng SketchUp, nhận lệnh
# của trang hộp cài đặt (một dòng JSON {"name":…, "args":[…]}) và trả lại các
# lệnh JavaScript plugin gửi về trang (một dòng JSON danh sách chuỗi).
# Dùng: ruby -Itest/mock test/ui/bridge.rb   (test/ui/drive.js khởi động nó)
$stdout.sync = true
require 'sketchup.rb'
require 'tmpdir'
require_relative '../../hp_parametric_cabinet.rb'
require_relative '../../hp_parametric_cabinet/main'
PC = HP::ParametricCabinet
dir = Dir.mktmpdir
PC::GrooveUI.instance_variable_set(:@store, PC::GrooveTemplates.new(File.join(dir, 'ranh_mau.json')))

# A small cabinet with one groove, selected, so the marks list has something.
def cuboid(ents, lo, hi)
  c = ->(i, j, k) { Geom::Point3d.new([lo, hi][i][0].mm, [lo, hi][j][1].mm, [lo, hi][k][2].mm) }
  [[[0, 0, 0], [0, 1, 0], [1, 1, 0], [1, 0, 0]], [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]],
   [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], [[0, 1, 0], [0, 1, 1], [1, 1, 1], [1, 1, 0]],
   [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]], [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]]].each { |q| ents.add_face(q.map { |i, j, k| c.call(i, j, k) }) }
end
model = Sketchup.active_model
frame = model.entities.add_group.tap { |f| f.set_attribute('fuji_dict', 'comp_type', 'FujiFrame'); f.name = 'Tủ bếp 1' }
[['[1]Tấm nóc', 'TOP', 'idTop', [0, -500, 782.5], [700, -27, 800]], ['[2]Hồi trái', 'ENDL', 'idL', [0, -500, 117.5], [17.5, 0, 782.5]],
 ['[7]Đợt', 'SHELF', 'idShelf', [17.5, -480, 400], [682.5, -27, 418]]].each do |name, sheet, id, lo, hi|
  g = frame.entities.add_group
  g.name = name
  g.set_attribute('fuji_dict', 'sheet_type', sheet)
  g.set_attribute('fuji_dict', 'sheet_id', id)
  cuboid(g.entities, lo, hi)
end
led = PC::GrooveUI.store.all.find { |t| t['name'] == 'RÃNH LED' }
PC::OcMarks.add(frame, PC::Marks.from_template(led, 'g0', 'oc:idTop', 'high', { edge: [1, false], offset: 30 }).merge('panel' => { 'sheet_id' => 'idTop' }))
model.selection.add(frame)

PC::GrooveUI.show(ARGV[0] || 'groove')
dialog = PC::GrooveUI.instance_variable_get(:@dialog)
sent = 0
flush = lambda do
  out = dialog.scripts[sent..] || []
  sent = dialog.scripts.size
  # Timers (refresh_soon…) run at once here.
  while (t = UI.timers.shift)
    t[2].call
  end
  out += dialog.scripts[sent..] || []
  sent = dialog.scripts.size
  puts JSON.generate(out)
end
$stdin.each_line do |line|
  msg = JSON.parse(line)
  if msg['name'] == '__select'
    model.selection.clear
    model.selection.add(frame) if msg['args'].first
    PC::GrooveUI.refresh
  elsif msg['name'] == '__store'
    # Tests: what the plugin has saved (templates, marks on the cabinet, direction).
    overlay = PC::OcMarks.overlay_for(frame)
    puts JSON.generate([JSON.generate(templates: PC::GrooveUI.store.all, marks: overlay ? PC::OcMarks.marks(overlay) : [],
                                      direction: PC::GrooveTool.direction, last: dialog.scripts.last.to_s.bytesize,
                                      drag: PC::GrooveTool.respond_to?(:drag?) ? PC::GrooveTool.drag? : nil)])
    next
  else
    cb = dialog.callbacks[msg['name']]
    t0 = Time.now
    cb ? cb.call(nil, *msg['args']) : warn("không có lệnh #{msg['name']}")
    warn format('%-12s %.1f ms', msg['name'], (Time.now - t0) * 1000) if ENV['HP_TIME']
  end
  flush.call
end
