# encoding: UTF-8
# So sánh hai phiên bản: cùng một chuỗi thao tác trên hộp Cài đặt (gọi thẳng
# các lệnh Ruby của hộp), ghi lại sau mỗi bước: kho mẫu, mô hình, lần làm mới
# cuối cùng gửi lên hộp. test/so_sanh/so_sanh.rb chạy nó trên cả hai bản.
ROOT = ARGV[0]
$stdout.sync = true
require 'sketchup.rb'
require 'tmpdir'
require 'securerandom'
module SecureRandom
  @n = 0
  def self.uuid
    @n += 1
    format('00000000-0000-0000-0000-%012x', @n)
  end
end
require File.join(ROOT, 'hp_parametric_cabinet.rb')
require File.join(ROOT, 'hp_parametric_cabinet/main')
PC = HP::ParametricCabinet
PC::GrooveUI.instance_variable_set(:@store, PC::GrooveTemplates.new(File.join(Dir.mktmpdir, 'ranh_mau.json')))

def cuboid(ents, lo, hi)
  c = ->(i, j, k) { Geom::Point3d.new([lo, hi][i][0].mm, [lo, hi][j][1].mm, [lo, hi][k][2].mm) }
  [[[0, 0, 0], [0, 1, 0], [1, 1, 0], [1, 0, 0]], [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]],
   [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], [[0, 1, 0], [0, 1, 1], [1, 1, 1], [1, 1, 0]],
   [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]], [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]]].each { |q| ents.add_face(q.map { |i, j, k| c.call(i, j, k) }) }
end
model = Sketchup.active_model
frame = model.entities.add_group.tap { |f| f.set_attribute('fuji_dict', 'comp_type', 'FujiFrame'); f.name = 'Tủ bếp 1' }
[['[1]Tấm nóc', 'TOP', 'idTop', [0, -500, 782.5], [700, -27, 800]], ['[2]Hồi trái', 'ENDL', 'idL', [0, -500, 117.5], [17.5, 0, 782.5]],
 ['[7]Đợt', 'SHELF', 'idShelf', [17.5, -480, 400], [682.5, -27, 418]], ['[20]Cánh trái', 'DOOR', 'idDoor', [0, -520, 100], [700, -502, 800]]].each do |name, sheet, id, lo, hi|
  g = frame.entities.add_group
  g.name = name
  g.set_attribute('fuji_dict', 'sheet_type', sheet)
  g.set_attribute('fuji_dict', 'sheet_id', id)
  cuboid(g.entities, lo, hi)
end
led = PC::GrooveUI.store.all.find { |t| t['name'] == 'RÃNH LED' }
PC::OcMarks.add(frame, PC::Marks.from_template(led, 'g0', 'oc:idTop', 'high', { edge: [1, false], offset: 30 }).merge('panel' => { 'sheet_id' => 'idTop' }))
model.selection.add(frame)

PC::GrooveUI.show('groove')
dialog = PC::GrooveUI.instance_variable_get(:@dialog)
STATIC = %w[cuts hole_cuts profile_types element_types samples art].freeze
# HP_BO_QUA="shapes,drag,_ends": data a newer version adds on purpose (model
# attributes, keys of the box's data, keys of the marks) — left out of both sides.
SKIP = ENV.fetch('HP_BO_QUA', '').split(',').map(&:strip).reject(&:empty?)
def skip_keys(o)
  case o
  when Hash then o.reject { |k, _| SKIP.include?(k.to_s) }.transform_values { |v| skip_keys(v) }
  when Array then o.map { |v| skip_keys(v) }
  else o
  end
end

# Everything in the model: groups / faces / edges / layers / plugin data.
def walk(ents, path, out)
  ents.each do |e|
    case e
    when Sketchup::Group, Sketchup::ComponentInstance
      d = e.respond_to?(:definition) ? e.definition : nil
      kids = e.respond_to?(:entities) ? e.entities : d.entities
      name = "#{path}/#{e.name}"
      attrs = (e.attribute_dictionaries || []).map { |dict| [dict.name, dict.to_a.reject { |k, _| SKIP.include?(k.to_s) }.sort_by { |k, _| k.to_s }] } rescue []
      out << [name, e.layer && e.layer.name, e.hidden?, attrs.sort_by(&:first)]
      walk(kids, name, out)
    when Sketchup::Face
      out << [path, 'face', (e.area * 645.16).round(1), e.loops.size, e.layer && e.layer.name]
    when Sketchup::Edge
      out << [path, 'edge', (e.length.to_f * 25.4).round(2), e.layer && e.layer.name]
    end
  end
  out
end

steps = []
log = lambda do |label, before|
  loads = dialog.scripts[before..].select { |s| s.start_with?('window.HPGroove.load(') }
  last = loads.last && JSON.parse(loads.last[/\Awindow\.HPGroove\.load\((.*)\);\z/m, 1])
  last&.reject! { |k, _| STATIC.include?(k) }
  last = skip_keys(last)
  steps << { 'step' => label, 'loads' => loads.size, 'last' => last, 'store' => PC::GrooveUI.store.all,
             'defaults' => %w[groove hole shape door].map { |k| Sketchup.read_default('HP_ParametricCabinet', "#{k}_template") } +
                           [PC::GrooveTool.direction],
             'tool' => model.tools.respond_to?(:active_tool) ? model.tools.active_tool.class.name : nil,
             'model' => walk(model.entities, '', []).sort_by(&:to_s) }
end
run = lambda do |label, name, *args|
  before = dialog.scripts.size
  dialog.callbacks[name].call(nil, *args)
  while (t = UI.timers.shift)
    t[2].call
  end
  log.call(label, before)
end

run.call('ready', 'ready')
%w[groove hole shape door].each do |kind|
  run.call("tab #{kind}", 'tab', kind)
  PC::GrooveUI.store.all.select { |t| t['kind'] == kind }.each do |t|
    run.call("select #{t['name']}", 'select', t['id'])
    run.call("save same #{t['name']}", 'save', JSON.generate(t))
    changed = t.merge('depth' => [t['depth'].to_f + 1, 100].min)
    run.call("save changed #{t['name']}", 'save', JSON.generate(changed))
    run.call("use_now #{t['name']}", 'use_now', JSON.generate(changed))
    run.call("save bad #{t['name']}", 'save', JSON.generate(t.merge('depth' => 200)))
    run.call("use_now bad #{t['name']}", 'use_now', JSON.generate(t.merge('depth' => 200)))
  end
  run.call("use_tool #{kind}", 'use_tool')
  cur = PC::GrooveUI.current(kind)
  run.call("add #{kind}", 'add', JSON.generate(cur.merge('name' => 'MẪU MỚI')))
  added = PC::GrooveUI.current(kind)
  run.call("duplicate #{kind}", 'duplicate', added['id'])
  run.call("delete #{kind}", 'delete', PC::GrooveUI.current(kind)['id'])
  run.call("delete2 #{kind}", 'delete', added['id'])
end
run.call('reset_doors', 'reset_doors')
run.call('reset_doors again', 'reset_doors')
%w[ngang doc bogus].push('').each { |d| run.call("direction #{d}", 'set_direction', d) }
marks = PC::OcMarks.marks(PC::OcMarks.overlay_for(frame))
run.call('save_marks', 'save_marks', JSON.generate(marks.map { |m| m.merge('offset' => 40) }))
run.call('save_marks bad', 'save_marks', JSON.generate(marks.map { |m| m.merge('offset' => 'x') }))
run.call('save_marks delete', 'save_marks', JSON.generate([]))
model.selection.clear
run.call('no selection reset_doors', 'reset_doors')
run.call('no selection select door', 'select', PC::GrooveUI.current('door')['id'])
run.call('no selection save_marks', 'save_marks', '[]')
puts JSON.generate(steps)
