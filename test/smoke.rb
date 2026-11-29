# encoding: UTF-8
# Rà soát diện rộng: mọi mẫu rãnh / lỗ / rãnh tùy chỉnh trên tấm vẽ tay (nhiều
# tư thế) và trên tủ OneClick. Chạy: ruby -Itest/mock test/smoke.rb
require 'minitest'
module Minitest; def self.autorun; end; end
require_relative 'plugin_test'
Minitest::Runnable.runnables.clear
PC = HP::ParametricCabinet

class Smoke < PluginTest
  attr_reader :problems, :count, :refused

  def note(ok, what)
    @count = (@count || 0) + 1
    (@problems ||= []) << what unless ok
  end

  # Tư thế tấm vẽ tay 600 × 400 × 18: [tên, biến đổi, điểm bấm và hướng (mm, mô hình)]
  POSES = {
    'nằm ngang' => [Geom::Transformation.new, [300, 60, 200], [0, 0, -1]],
    'đứng (như hồi)' => [Geom::Transformation.rotation([0, 0, 0], [0, 1, 0], -Math::PI / 2), [200, 60, 300], [-1, 0, 0]],
    'xoay 30° quanh Z' => [Geom::Transformation.rotation([0, 0, 0], [0, 0, 1], Math::PI / 6), [200, 200, 200], [0, 0, -1]],
    'nghiêng 30°' => [Geom::Transformation.rotation([0, 0, 0], [0, -1, 0], Math::PI / 6), nil, nil],
    'Scale ×1,5' => [Geom::Transformation.scaling(1.5, 1, 1), [450, 60, 200], [0, 0, -1]]
  }.freeze

  def hand_case(kind, t, pose, dir)
    setup
    tag = "tấm vẽ tay #{pose} · #{kind} #{t['name']} #{dir.inspect}"
    PC::GrooveUI.current_id = t['id']
    PC::GrooveTool.direction = dir
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    tr, from, to = POSES[pose]
    b.transformation = tr
    unless from
      # Nghiêng: bấm từ trên xuống, theo pháp tuyến mặt trên của tấm.
      n = Geom::Vector3d.new(0, 0, 1).transform(tr)
      p = Geom::Point3d.new(300.mm, 60.mm, 18.mm).transform(tr)
      from = (0..2).map { |i| p.to_a[i] * 25.4 + n.to_a[i] * 200 }
      to = n.to_a.map(&:-@)
    end
    tool, hit = click(kind, from, to)
    tool.onLButtonDown(0, 0, 0, ray(from, to)) if kind == 'hole' && t['count'].to_i > 1
    return note(false, "#{tag}: không bắt được tấm") unless hit
    if hit[:problem] && !hit[:problem].include?('không cần')
      (@refused ||= []) << "#{tag}: #{hit[:problem]}"
      return
    end
    note(UI.messages.empty?, "#{tag}: hộp lỗi #{UI.messages}")
    list = marks_of(b)
    note(!list.empty?, "#{tag}: không tạo gì")
    groups = grooves(b)
    note(groups.size >= list.size, "#{tag}: thiếu nhóm vẽ #{groups.size}/#{list.size}")
    # Mọi điểm vẽ nằm trên mặt tấm và trong tấm (toạ độ của group, mm).
    pts = groups.flat_map { |g, _| g.entities.grep(Sketchup::Face).flat_map(&:points) + g.entities.grep(Sketchup::Edge).map { |e| e.start.position } }
    s = tr.to_a
    sx = Math.sqrt(s[0]**2 + s[1]**2 + s[2]**2)
    loc = pts.map { |p| p.to_a.map { |v| v * 25.4 } }
    on = loc.all? { |q| (q[2] - 18.05).abs < 0.2 || (q[2] + 0.05).abs < 0.2 }
    inside = kind == 'shape' || loc.all? { |q| q[0].between?(-0.2, 600 / 1.0 + 0.2) && q[1].between?(-0.2, 400.2) }
    note(on, "#{tag}: không nằm trên mặt tấm")
    note(inside, "#{tag}: ra ngoài tấm")
    # Bề rộng rãnh thật (mm) không bị Scale kéo giãn.
    if kind == 'groove' && sx != 1.0 && list.first['edge'][0] == 0
      xs = groups.first[0].entities.grep(Sketchup::Face).first.points.map { |p| p.x * 25.4 * sx }
      note(((xs.max - xs.min) - PC::Marks.width(list.first)).abs < 0.05, "#{tag}: bề rộng bị Scale kéo giãn")
    end
    # Người dùng kéo dài tấm 600 → 800.
    b.entities.to_a.each { |e| b.entities.remove(e) unless e.is_a?(Sketchup::Group) }
    cuboid(b.entities, [0, 0, 0], [800, 400, 18])
    commit!
    o = PC::OcMarks.overlay_for(b)
    note(PC::OcMarks.marks(o).size == list.size, "#{tag}: kéo dài mất rãnh")
    note(JSON.parse(o.get_attribute(PC::DICT, 'missing', '[]')).empty?, "#{tag}: kéo dài không vẽ được")
    g = grooves(b).map(&:first).first
    if g
      PC::OcMarks.delete_grooves([g])
      note(PC::OcMarks.marks(PC::OcMarks.overlay_for(b)).size < list.size, "#{tag}: xóa nhóm không bỏ được")
    end
  rescue StandardError => e
    note(false, "#{tag}: #{e.class} #{e.message} #{e.backtrace.first(2).join(' | ')}")
  ensure
    teardown rescue nil
  end

  CLICKS = {
    'hồi trái' => [[300, -400, 300], [-1, 0, 0]], 'hồi phải' => [[300, -400, 600], [1, 0, 0]],
    'nóc (dưới)' => [[300, -300, 700], [0, 0, 1]], 'đợt (dưới)' => [[300, -300, 300], [0, 0, 1]],
    'đợt (trên)' => [[300, -300, 600], [0, 0, -1]], 'đáy (trên)' => [[300, -300, 300], [0, 0, -1]] # (đáy bị đợt che: trúng mặt dưới đợt)
  }.freeze

  def oc_case(kind, t, dir, where)
    setup
    tag = "tủ OneClick #{where} · #{kind} #{t['name']} #{dir.inspect}"
    PC::GrooveUI.current_id = t['id']
    PC::GrooveTool.direction = dir
    frame = build_frame
    from, to = CLICKS[where]
    tool, hit = click(kind, from, to)
    tool.onLButtonDown(0, 0, 0, ray(from, to)) if kind == 'hole' && t['count'].to_i > 1
    return note(false, "#{tag}: không bắt được tấm") unless hit
    if hit[:problem] && !hit[:problem].include?('không cần')
      (@refused ||= []) << "#{tag}: #{hit[:problem]}"
      return
    end
    note(UI.messages.empty?, "#{tag}: hộp lỗi #{UI.messages}")
    list = marks_of(frame)
    note(!list.empty?, "#{tag}: không tạo gì")
    note(grooves(frame).size >= list.size, "#{tag}: thiếu nhóm vẽ")
    frame.entities.clear!
    build_frame(100, frame, 520)
    commit!
    o = PC::OcMarks.overlay_for(frame)
    note(PC::OcMarks.marks(o).size == list.size, "#{tag}: đổi cỡ mất rãnh")
    note(JSON.parse(o.get_attribute(PC::DICT, 'missing', '[]')).empty?, "#{tag}: đổi cỡ không vẽ được")
  rescue StandardError => e
    note(false, "#{tag}: #{e.class} #{e.message} #{e.backtrace.first(2).join(' | ')}")
  ensure
    teardown rescue nil
  end
end

s = Smoke.new('x')
s.setup
all = PC::GrooveUI.store.all
s.teardown
%w[groove hole shape].each do |kind|
  all.select { |t| t['kind'] == kind }.each do |t|
    dirs = kind == 'groove' ? [nil, 'ngang', 'doc'] : [nil]
    dirs.each do |d|
      Smoke::POSES.each_key { |pose| s.hand_case(kind, t, pose, d) }
      Smoke::CLICKS.each_key { |w| s.oc_case(kind, t, d, w) }
    end
  end
end
puts "Đã kiểm tra #{s.count} điểm."
puts "Từ chối đúng (không vừa tấm): #{(s.refused || []).size}#{(s.refused || []).empty? ? '' : "\n  " + s.refused.uniq.first(10).join("\n  ")}"
puts (s.problems || []).empty? ? 'KHÔNG CÓ LỖI' : s.problems.uniq.first(40)
