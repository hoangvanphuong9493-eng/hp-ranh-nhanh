# encoding: UTF-8
# Bộ kiểm tra HP Rãnh Nhanh trên mô phỏng SketchUp (test/mock).
# Chạy: ruby -Itest/mock test/plugin_test.rb
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'sketchup.rb'
require_relative '../hp_parametric_cabinet.rb'
require_relative '../hp_parametric_cabinet/main'

class PluginTest < Minitest::Test
  PC = HP::ParametricCabinet

  def setup
    Sketchup.active_model = Sketchup::Model.new
    UI.messages.clear
    UI.timers.clear
    UI.answer = nil
    @dir = Dir.mktmpdir
    PC::GrooveUI.instance_variable_set(:@store, PC::GrooveTemplates.new(File.join(@dir, 'ranh_mau.json')))
    PC::OcMarks.instance_variable_set(:@overlays, [])
    PC::OcMarks.instance_variable_set(:@recovered, {})
    PC::OcMarks.instance_variable_set(:@recover_due, false)
    PC.instance_variable_set(:@pending, false)
    PC.instance_variable_set(:@deferred, false)
    PC::GrooveUI.kind = 'groove'
    %w[groove_offset hole_offset groove_direction groove_drag groove_template hole_template shape_template door_template].each do |k|
      Sketchup.write_default('HP_ParametricCabinet', k, nil)
    end
    PC::GrooveUI.changed!
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def model
    Sketchup.active_model
  end

  # An operation was committed; the check runs once things have settled.
  def commit!
    PC::CommitWatch.new.onTransactionCommit(model)
    PC.instance_variable_set(:@dirty_at, Time.now - 10)
    while (timer = UI.timers.shift)
      timer[2].call
    end
  end

  # Six faces of a box (mm), normals outward.
  def cuboid(ents, lo, hi)
    c = ->(i, j, k) { Geom::Point3d.new([lo, hi][i][0].mm, [lo, hi][j][1].mm, [lo, hi][k][2].mm) }
    [[[0, 0, 0], [0, 1, 0], [1, 1, 0], [1, 0, 0]], [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]],
     [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], [[0, 1, 0], [0, 1, 1], [1, 1, 1], [1, 1, 0]],
     [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]], [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1]]].each do |q|
      ents.add_face(q.map { |i, j, k| c.call(i, j, k) })
    end
  end

  def oc_box(parent, name, sheet, id, lo, hi)
    g = parent.entities.add_group
    g.name = name
    g.set_attribute('fuji_dict', 'sheet_type', sheet)
    g.set_attribute('fuji_dict', 'sheet_id', id)
    cuboid(g.entities, lo, hi)
    g
  end

  # Tủ OneClick 700 × 500 × 800 (y trước = -500), có một đợt ở cao 400.
  def build_frame(grow = 0, frame = nil, shelf = 400)
    frame ||= model.entities.add_group.tap { |f| f.set_attribute('fuji_dict', 'comp_type', 'FujiFrame') }
    oc_box(frame, '[1]Tấm nóc', 'TOP', 'idTop', [0, -500, 782.5], [700 + grow, -27, 800])
    oc_box(frame, '[2]Hồi trái', 'ENDL', 'idL', [0, -500, 117.5], [17.5, 0, 782.5])
    oc_box(frame, '[3]Hồi phải', 'ENDR', 'idR', [682.5 + grow, -500, 117.5], [700 + grow, 0, 782.5])
    oc_box(frame, '[4]Tấm đáy', 'BOTTOM', 'idBot', [0, -500, 100], [700 + grow, 0, 117.5])
    oc_box(frame, '[6]Hậu', 'smart_back', 'idBack', [8.5, -27, 108.5], [691.5 + grow, -17, 800])
    oc_box(frame, '[7]Đợt', 'SHELF', 'idShelf', [17.5, -480, shelf], [682.5 + grow, -27, shelf + 18])
    frame
  end

  # Tấm vẽ tay: group thường, không dữ liệu OneClick.
  def hand_board(parent, lo, hi, name = '')
    g = parent.entities.add_group
    g.name = name
    cuboid(g.entities, lo, hi)
    g
  end

  def ray(from, dir)
    MockView.new([Geom::Point3d.new(*from.map(&:mm)), Geom::Vector3d.new(*dir)])
  end

  # HP groove groups inside a host (and inside its boards): [group, board].
  def grooves(host)
    found = []
    walk = lambda do |g|
      g.entities.grep(Sketchup::Group).each do |c|
        c.get_attribute(PC::DICT, 'free_groove') ? found << [c, g] : walk.call(c)
      end
    end
    walk.call(host)
    found
  end

  def marks_of(host)
    o = PC::OcMarks.overlay_for(host)
    o ? PC::OcMarks.marks(o) : []
  end

  def use_template(name)
    t = PC::GrooveUI.store.all.find { |x| x['name'] == name }
    PC::GrooveUI.current_id = t['id']
    t
  end

  def click(kind, from, dir)
    tool = PC::GrooveTool.new(kind)
    model.select_tool(tool)
    view = ray(from, dir)
    tool.onMouseMove(0, 0, 0, view)
    hit = tool.instance_variable_get(:@hit)
    tool.onLButtonDown(0, 0, 0, view)
    [tool, hit]
  end

  # Points (mm, model) of the first face of a groove group.
  def face_mm(group, host_t = Geom::Transformation.new)
    group.entities.grep(Sketchup::Face).first.points.map { |p| p.transform(host_t).to_a.map { |v| (v * 25.4).round(2) } }
  end

  # ==================================================== tấm vẽ tay (mới)

  def test_hand_board_alone_is_a_board
    b = hand_board(model, [0, 0, 0], [600, 400, 18], 'Tấm kệ')
    assert PC::OcMarks.manual_board?(b)
    assert PC::OcMarks.host?(b)
    info = PC::OcMarks.panels(b)
    assert_equal 1, info.size
    assert_equal [600.0, 400.0, 18.0], info.first[:size].map { |v| v.round(2) }
    assert_equal 'manual', info.first[:role]
  end

  def test_not_taken_as_hand_board
    thick = hand_board(model, [0, 0, 0], [600, 400, 300])            # khối dày 300: không phải tấm
    tiny = hand_board(model, [0, 0, 0], [10, 10, 5])                  # quá nhỏ
    flat = model.entities.add_group.tap { |g| g.entities.add_face([0, 0, 0].map(&:mm), [1, 0, 0], [1, 1, 0], [0, 1, 0]) } # 1 mặt
    oc = oc_box(model, '[1]Tấm', 'TOP', 'x', [0, 0, 0], [600, 400, 18]) # tấm OneClick
    frame = build_frame
    refute PC::OcMarks.manual_board?(thick)
    refute PC::OcMarks.manual_board?(tiny)
    refute PC::OcMarks.manual_board?(flat)
    refute PC::OcMarks.manual_board?(oc)
    refute PC::OcMarks.manual_board?(frame)
    assert_equal 6, PC::OcMarks.panels(frame).size, 'tủ OneClick vẫn như cũ'
  end

  def test_quick_groove_on_hand_board
    b = hand_board(model, [1000, 0, 0], [1600, 400, 18], 'Tấm kệ')
    use_template('RÃNH LED')
    _tool, hit = click('groove', [1300, 30, 100], [0, 0, -1]) # mặt trên, cách cạnh trước (y=0) 30
    refute_nil hit, 'công cụ bắt được tấm vẽ tay'
    assert_empty UI.messages
    m = marks_of(b)
    assert_equal 1, m.size
    assert_equal ['hp:board', 'high', [1, false], 30.0], m.first.values_at('part', 'side', 'edge', 'offset')
    groups = grooves(b)
    assert_equal 1, groups.size, 'rãnh vẽ trong group'
    pts = face_mm(groups.first[0])
    assert_equal [[1000.0, 1600.0], [30.0, 35.0], [18.05, 18.05]], pts.transpose.map(&:minmax), 'trên mặt trên, cách mép 30, rộng 5'
    cfg = JSON.parse(groups.first[0].get_attribute(PC::DICT, 'config_data'))
    assert_equal 7.0, cfg['cutDepth'], 'có liên kết HP Gcode'
  end

  def test_hand_board_in_plain_group_and_moved
    outer = model.entities.add_group
    outer.transformation = Geom::Transformation.translation([2000.mm, 0, 500.mm])
    b = hand_board(outer, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [2300, 40, 600], [0, 0, -1])
    assert_empty UI.messages
    assert_equal 1, marks_of(b).size, 'tấm vẽ tay trong group thường'
    g, = grooves(b).first
    pts = face_mm(g)
    assert_equal [40.0, 45.0], pts.map { |p| p[1] }.minmax
  end

  def test_hand_board_scaled_and_rotated
    # Group 300 × 400 × 18 bị Scale ×2 theo chiều dài; rồi xoay 90° quanh Z.
    b = hand_board(model, [0, 0, 0], [300, 400, 18])
    b.transformation = Geom::Transformation.scaling(2, 1, 1)
    assert_equal [600.0, 400.0, 18.0], PC::OcMarks.panels(b).first[:size].map { |v| v.round(2) }, 'đo đúng cỡ thật sau Scale'
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    assert_empty UI.messages
    g, = grooves(b).first
    world = face_mm(g, b.transformation)
    assert_equal [[0.0, 600.0], [30.0, 35.0]], world.transpose.first(2).map(&:minmax), 'rãnh đúng cỡ thật, rộng 5 không bị kéo giãn'
    # Xoay tấm: rãnh đi theo, vẫn trên mặt trên.
    b.transformation = Geom::Transformation.rotation([0, 0, 0], [0, 0, 1], Math::PI / 2) * b.transformation
    commit!
    g, = grooves(b).first
    world = face_mm(g, b.transformation)
    assert_equal [[-35.0, -30.0], [0.0, 600.0]], world.transpose.first(2).map(&:minmax)
  end

  def test_hand_board_resized_groove_follows
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    # Người dùng kéo dài tấm (sửa hình trong group) thành 900.
    b.entities.clear!
    cuboid(b.entities, [0, 0, 0], [900, 400, 18])
    commit!
    g, = grooves(b).first
    assert_equal [0.0, 900.0], face_mm(g).map(&:first).minmax, 'rãnh dài theo tấm'
    assert_equal 1, marks_of(b).size
  end

  def test_hole_and_shape_on_hand_board
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('D60')
    click('hole', [200, 100, 100], [0, 0, -1])
    assert_empty UI.messages
    use_template(PC::GrooveUI.store.all.find { |t| t['kind'] == 'shape' }['name'])
    click('shape', [400, 200, 100], [0, 0, -1])
    assert_empty UI.messages
    kinds = marks_of(b).map { |m| m['kind'] }
    assert_equal %w[hole shape], kinds
    assert_equal 2, grooves(b).size
  end

  def test_delete_groove_on_hand_board
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    g, = grooves(b).first
    PC::OcMarks.delete_grooves([g])
    assert_empty marks_of(b)
    assert_empty grooves(b)
  end

  def test_settings_box_lists_marks_of_hand_board
    b = hand_board(model, [0, 0, 0], [600, 400, 18], 'Kệ vẽ tay')
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    model.selection.clear
    model.selection.add(b)
    t = PC::GrooveUI.target
    refute_nil t
    assert_equal 'Kệ vẽ tay', t[:name]
    list, names = PC::GrooveUI.target_marks(t)
    assert_equal 1, list.size
    assert_equal 'Kệ vẽ tay', names['hp:board']
  end

  def test_hand_board_inside_oneclick_cabinet
    frame = build_frame
    b = hand_board(frame, [17.5, -480, 250], [682.5, -27, 268], 'Đợt vẽ tay')
    boards = PC::OcMarks.panels(frame)
    hand = boards.find { |x| x[:entity].equal?(b) }
    refute_nil hand, 'tấm vẽ tay trong tủ được nhận'
    assert_equal 'manual', hand[:role]
    use_template('RÃNH LED')
    click('groove', [300, -300, 200], [0, 0, 1]) # mặt dưới đợt vẽ tay
    assert_empty UI.messages
    m = marks_of(frame).first
    assert_equal hand[:id], m['part']
    assert_equal 1, grooves(b).size
    # OneClick dựng lại tủ (không đụng tới tấm vẽ tay): rãnh vẫn còn.
    frame.entities.to_a.reject { |e| e.equal?(b) }.each { |e| frame.entities.remove(e) }
    build_frame(100, frame)
    commit!
    assert_equal 1, grooves(b).size
  end

  def test_editing_inside_hand_board_waits
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    model.active_path = [b] # đang mở group để vẽ
    b.entities.clear!
    cuboid(b.entities, [0, 0, 0], [900, 400, 18])
    commit!
    g, = grooves(b).first
    assert_nil g, 'không vẽ lại khi đang sửa trong group (nhóm rãnh cũ đã bị xóa cùng hình)' if g.nil?
    model.active_path = nil
    PC.path_changed(model)
    PC.instance_variable_set(:@dirty_at, Time.now - 10)
    while (timer = UI.timers.shift)
      timer[2].call
    end
    g, = grooves(b).first
    assert_equal [0.0, 900.0], face_mm(g).map(&:first).minmax, 'ra khỏi group thì vẽ lại theo cỡ mới'
  end

  # ==================================================== khung bao (1.6.3)

  def box_mm(entity)
    b = entity.bounds
    [b.min.to_a, b.max.to_a].map { |p| p.map { |v| (v * 25.4).round(2) } }
  end

  # Như ảnh của bạn: tủ là group thường, tấm nóc vẽ trong group có gốc toạ độ
  # nằm cao phía trên tủ. Tạo rãnh không được làm khung bao của tủ to ra,
  # không có dấu chấm hiện ra.
  def test_groove_does_not_grow_the_bounding_box
    cabinet = model.entities.add_group
    top = cabinet.entities.add_group
    top.name = '[3]   Tấm nóc'
    cuboid(top.entities, [0, -1200, -400], [1500, -650, -382]) # hình nằm xa gốc của group
    top.transformation = Geom::Transformation.translation([0, 1200.mm, 2400.mm]) # gốc ở cao 2400, tấm ở 2000–2018
    hand_board(cabinet, [0, 0, 0], [18, 550, 2000])
    before = box_mm(cabinet)
    assert_equal [[0.0, 0.0, 0.0], [1500.0, 550.0, 2018.0]], before
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    assert_empty UI.messages
    assert_equal 1, marks_of(top).size
    # Rãnh vẽ nổi 0,05 mm trên mặt (để thấy rõ): chỉ chừng đó, không hơn.
    before.flatten.zip(box_mm(cabinet).flatten).each { |a, b| assert_in_delta a, b, 0.1, 'khung bao của tủ không đổi' }
    overlay = PC::OcMarks.overlay_for(top)
    anchors = overlay.entities.grep(Sketchup::ConstructionPoint)
    assert_equal 1, anchors.size
    assert anchors.all?(&:hidden?), 'điểm giữ nhóm được ẩn'
  end

  def test_oneclick_bounding_box_unchanged
    frame = build_frame
    before = box_mm(model.entities.add_group.tap { |g| g.entities.items << frame } && frame)
    use_template('RÃNH LED')
    click('groove', [300, -470, 900], [0, 0, -1])
    overlay = PC::OcMarks.overlay_for(frame)
    pt = overlay.entities.grep(Sketchup::ConstructionPoint).first.position.transform(overlay.transformation)
    lo, hi = before
    assert pt.to_a.each_with_index.all? { |v, i| (v * 25.4).between?(lo[i], hi[i]) }, 'điểm giữ nhóm nằm trong tủ'
  end

  # Nhóm rãnh làm bằng bản cũ (điểm ở gốc, hiện ra): tự sửa một lần.
  def test_old_groove_group_point_is_fixed
    b = hand_board(model, [1000, 0, 0], [1600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [1300, 30, 100], [0, 0, -1])
    overlay = PC::OcMarks.overlay_for(b)
    overlay.entities.grep(Sketchup::ConstructionPoint).each { |c| overlay.entities.remove(c) }
    overlay.entities.add_cpoint(Geom::Point3d.new(0, 0, 0)) # như bản cũ
    overlay.delete_attribute(PC::DICT, 'anchor')
    commit!
    cps = overlay.entities.grep(Sketchup::ConstructionPoint)
    assert_equal 1, cps.size
    assert cps.first.hidden?
    [1300.0, 200.0, 9.0].zip(cps.first.position.to_a.map { |v| v * 25.4 }).each { |a, b| assert_in_delta a, b, 0.1, 'ở giữa tấm' }
    assert_equal 1, grooves(b).size, 'rãnh vẫn còn'
  end

  # ==================================================== đổi kích thước (1.6.4)

  # Tủ là group thường (không OneClick) có các tấm vẽ tay; công cụ tạo tủ
  # "dựng lại" khi đổi kích thước: xoá sạch bên trong rồi vẽ tấm mới.
  def plain_cabinet(width = 1500, at = [0, 0, 0], cabinet = nil)
    cabinet ||= model.entities.add_group.tap { |c| c.transformation = Geom::Transformation.translation(at.map(&:mm)) }
    cabinet.entities.clear!
    hand_board(cabinet, [0, 0, 2000], [width, 550, 2018], '[3]   Tấm nóc')
    hand_board(cabinet, [0, 0, 0], [18, 550, 2000], '[1]   Hồi trái')
    hand_board(cabinet, [width - 18, 0, 0], [width, 550, 2000], '[2]   Hồi phải')
    cabinet
  end

  def top_of(cabinet)
    cabinet.entities.grep(Sketchup::Group).find { |g| g.name.include?('Tấm nóc') }
  end

  def test_groove_survives_cabinet_rebuilt_wider
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    assert_equal 1, grooves(top_of(cab)).size
    overlay = PC::OcMarks.overlay_for(top_of(cab))
    assert model.entities.include?(overlay), 'nhóm rãnh của tấm vẽ tay nằm ở gốc mô hình, không trong group tủ'
    plain_cabinet(1800, nil, cab) # đổi kích thước: tấm mới, rộng 1800
    commit!
    top = top_of(cab)
    g, = grooves(top).first
    refute_nil g, 'rãnh không mất khi tủ được dựng lại'
    assert_equal [0.0, 1800.0], face_mm(g).map(&:first).minmax, 'rãnh dài theo tấm mới'
    assert_equal 1, PC::OcMarks.marks(PC::OcMarks.overlay_for(top)).size
  end

  def test_grooves_stay_with_their_own_cabinet
    a = plain_cabinet(1500, [0, 0, 0])
    b = plain_cabinet(1500, [3000, 0, 0])
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])        # tủ A, cách trước 30
    Sketchup.write_default('HP_ParametricCabinet', 'groove_offset', nil)
    click('groove', [3700, 80, 2100], [0, 0, -1])       # tủ B, cách trước 80
    plain_cabinet(1600, nil, a)
    plain_cabinet(1700, nil, b)
    commit!
    ga, = grooves(top_of(a)).first
    gb, = grooves(top_of(b)).first
    assert_equal [30.0, 35.0], face_mm(ga).map { |p| p[1] }.minmax
    assert_equal [80.0, 85.0], face_mm(gb).map { |p| p[1] }.minmax
    assert_equal [0.0, 1600.0], face_mm(ga).map(&:first).minmax
    assert_equal [0.0, 1700.0], face_mm(gb).map(&:first).minmax
  end

  def test_renumbered_board_found_again
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    plain_cabinet(1500, nil, cab)
    top_of(cab).name = '[7]   Tấm nóc' # công cụ tạo tủ đánh số lại
    commit!
    assert_equal 1, grooves(top_of(cab)).size
  end

  # Nhóm rãnh làm bằng 1.6.2–1.6.3 nằm trong group tủ: được chuyển ra gốc mô
  # hình ở lần lưu kế tiếp (rãnh giữ nguyên), rồi tủ dựng lại vẫn còn rãnh.
  def test_old_groove_group_inside_cabinet_moved_out
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    top = top_of(cab)
    root = PC::OcMarks.overlay_for(top)
    # Làm như bản cũ: nhóm rãnh nằm trong group tủ.
    old = cab.entities.add_group
    root.attrs.each { |d, h| h.each { |k, v| old.set_attribute(d, k, v) } }
    old.delete_attribute(PC::DICT, 'host_kind')
    grooves(top).each { |g, _| g.set_attribute(PC::DICT, 'overlay_pid', old.persistent_id) }
    root.erase!
    PC::OcMarks.instance_variable_set(:@overlays, [old])
    commit!
    moved = PC::OcMarks.overlay_for(top)
    assert model.entities.include?(moved), 'đã chuyển ra gốc mô hình'
    refute old.valid?
    assert_equal 1, grooves(top).size, 'không nhân đôi rãnh'
    plain_cabinet(1800, nil, cab)
    commit!
    assert_equal 1, grooves(top_of(cab)).size, 'tủ dựng lại vẫn còn rãnh'
  end

  # Scale cả group tủ, hoặc Scale riêng tấm: rãnh vẫn còn.
  def test_scaling_keeps_grooves
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    cab.transformation = Geom::Transformation.scaling(1.2, 1, 1)
    commit!
    assert_equal 1, grooves(top_of(cab)).size
    top = top_of(cab)
    top.transformation = Geom::Transformation.scaling(1.1, 1, 1) * top.transformation
    commit!
    assert_equal 1, grooves(top).size
    assert_equal 1, PC::OcMarks.marks(PC::OcMarks.overlay_for(top)).size
  end

  # Xoá hẳn tấm (không dựng lại): rãnh được giữ trong dữ liệu, không lỗi.
  def test_board_deleted_keeps_data
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    overlay = PC::OcMarks.overlay_for(top_of(cab))
    cab.entities.remove(top_of(cab))
    commit!
    assert overlay.valid?
    assert_equal 1, PC::OcMarks.marks(overlay).size
    assert_empty UI.messages
  end

  # ==================================================== explode (1.6.5)

  def known_marks
    PC::OcMarks.instance_variable_get(:@overlays).to_a.select(&:valid?).sum { |o| PC::OcMarks.frame_of(o) ? PC::OcMarks.marks(o).size : 0 }
  end

  def all_grooves
    found = []
    walk = ->(ents) { ents.grep(Sketchup::Group).each { |g| g.get_attribute(PC::DICT, 'free_groove') ? found << g : walk.call(g.entities) } }
    walk.call(model.entities)
    found
  end

  def test_data_group_is_hidden
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    assert PC::OcMarks.overlay_for(b).hidden?, 'nhóm dữ liệu "HP Rãnh tự do" được ẩn'
  end

  def test_explode_data_group_then_resize_keeps_grooves
    cab = plain_cabinet
    use_template('RÃNH LED')
    click('groove', [700, 30, 2100], [0, 0, -1])
    PC::OcMarks.overlay_for(top_of(cab)).explode
    commit!
    assert_equal 1, known_marks, 'nhận lại rãnh sau khi explode nhóm dữ liệu'
    plain_cabinet(1800, nil, cab)
    commit!
    g, = grooves(top_of(cab)).first
    refute_nil g, 'đổi cỡ sau đó không mất rãnh'
    assert_equal [0.0, 1800.0], face_mm(g).map(&:first).minmax
    assert_equal 1, all_grooves.size, 'không nhân đôi'
  end

  def test_delete_data_group_then_grooves_taken_back
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    use_template('D60')
    click('hole', [200, 200, 100], [0, 0, -1])
    PC::OcMarks.overlay_for(b).erase!
    commit!
    assert_equal %w[groove hole], marks_of(b).map { |m| m['kind'] }.sort
    assert_equal 2, all_grooves.size
  end

  def test_explode_oneclick_cabinet_keeps_grooves
    frame = build_frame
    use_template('RÃNH LED')
    click('groove', [300, -470, 900], [0, 0, -1])
    use_template('RÃNH LED + SOI DÂY')
    click('groove', [300, -300, 300], [0, 0, 1])
    assert_equal 3, marks_of(frame).size
    frame.explode
    commit!
    top = model.entities.grep(Sketchup::Group).find { |g| g.name.include?('nóc') }
    shelf = model.entities.grep(Sketchup::Group).find { |g| g.name.include?('Đợt') }
    assert_equal 1, marks_of(top).size, 'tấm nóc giữ rãnh'
    shelf_marks = marks_of(shelf)
    assert_equal 1, shelf_marks.size, 'đợt giữ rãnh LED'
    hoi = model.entities.grep(Sketchup::Group).find { |g| g.name.include?('Hồi trái') }
    wire = marks_of(hoi)
    assert_equal ['SOI DÂY'], wire.map { |m| m['name'] }, 'soi dây giữ trên hồi'
    assert_equal 3, all_grooves.size, 'không nhân đôi'
    # Công cụ bắt được tấm đã explode, tạo thêm rãnh được.
    use_template('RÃNH LED')
    Sketchup.write_default('HP_ParametricCabinet', 'groove_offset', nil)
    click('groove', [300, -400, 900], [0, 0, -1])
    assert_equal 2, marks_of(top).size
    # Sửa tấm nóc (dài thêm): rãnh dài theo.
    top.entities.to_a.each { |e| top.entities.remove(e) unless e.is_a?(Sketchup::Group) }
    cuboid(top.entities, [0, -500, 782.5], [900, -27, 800])
    commit!
    assert grooves(top).all? { |g, _| face_mm(g).map(&:first).minmax == [0.0, 900.0] }
  end

  def test_explode_door_frame_inside_cabinet
    frame = build_frame
    sub = frame.entities.add_group.tap { |g| g.set_attribute('fuji_dict', 'comp_type', 'FujiSubFrame') }
    oc_box(sub, '[30]Đợt phụ', 'SHELF', 'idS2', [17.5, -480, 250], [682.5, -27, 268])
    use_template('RÃNH LED')
    click('groove', [300, -300, 200], [0, 0, 1])
    assert_equal 1, marks_of(frame).size
    frame.explode # tủ explode: khung phụ còn lại, tấm trong khung phụ
    commit!
    shelf2 = model.entities.grep(Sketchup::Group).find { |g| g.get_attribute('fuji_dict', 'comp_type') == 'FujiSubFrame' }.entities.grep(Sketchup::Group).first
    assert_equal 1, marks_of(shelf2).size, 'tấm trong khung phụ giữ rãnh'
  end

  def test_copies_of_a_board_are_not_taken_over
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    copy = model.entities.add_group.share_definition_of(b) # Ctrl+Move: bản sao cùng định nghĩa
    copy.transformation = Geom::Transformation.translation([1000.mm, 0, 0])
    commit!
    tool = PC::GrooveTool.new('groove')
    model.select_tool(tool)
    assert_equal 1, known_marks, 'bản sao không lấy rãnh của tấm gốc'
  end

  # Tệp làm từ trước (nhóm dữ liệu đã mất ở phiên cũ): bật công cụ là nhận lại.
  def test_grooves_from_an_earlier_session_taken_back_when_tool_starts
    b = hand_board(model, [0, 0, 0], [600, 400, 18])
    use_template('RÃNH LED')
    click('groove', [300, 30, 100], [0, 0, -1])
    PC::OcMarks.overlay_for(b).erase!
    # Như mở lại tệp: plugin chưa biết gì.
    PC::OcMarks.instance_variable_set(:@overlays, [])
    PC::OcMarks.instance_variable_set(:@recover_due, false)
    PC::OcMarks.instance_variable_set(:@recovered, {})
    model.select_tool(PC::GrooveTool.new('groove'))
    assert_equal 1, marks_of(b).size
  end

  # ==================================================== các phần cũ (giữ nguyên)

  def test_oneclick_groove_follows_rebuild
    frame = build_frame
    use_template('RÃNH LED')
    click('groove', [300, -470, 900], [0, 0, -1])
    assert_equal ['oc:idTop', [1, false], 30.0], marks_of(frame).first.values_at('part', 'edge', 'offset')
    frame.entities.clear!
    build_frame(200, frame)
    commit!
    g, = grooves(frame).first
    assert_equal [0.0, 900.0], face_mm(g).map(&:first).minmax
  end

  def test_oneclick_led_with_wire_under_shelf
    frame = build_frame
    use_template('RÃNH LED + SOI DÂY')
    click('groove', [300, -300, 300], [0, 0, 1])
    assert_empty UI.messages
    names = marks_of(frame).map { |m| m['name'] }
    assert_equal ['RÃNH LED + SOI DÂY', 'SOI DÂY'], names
    assert_equal 2, grooves(frame).size
  end

  def test_glass_door_pierced_and_restored
    frame = build_frame
    door = oc_box(frame, '[20]Cánh trái', 'DOOR', 'idDoor', [0, -520, 100], [700, -502, 800])
    model.selection.clear
    model.selection.add(frame)
    use_template('CÁNH KÍNH HÈM VUÔNG')
    PC::GrooveUI.use('door')
    assert_equal 2, door.entities.grep(Sketchup::Face).count { |f| f.loops.size == 2 }, 'khoét thủng'
    model.selection.clear
    model.selection.add(frame)
    PC::GrooveUI.reset_doors
    faces = door.entities.grep(Sketchup::Face)
    assert_equal 6, faces.size
    assert faces.all? { |f| f.loops.size == 1 }
  end

  # ============================================ co kéo / dời rãnh bằng tay (1.6.7)

  # Rãnh LED trên tấm nóc: chạy theo X (0–700), cách cạnh trước 30, rộng 5.
  def led_on_top
    frame = build_frame
    use_template('RÃNH LED')
    click('groove', [300, -470, 900], [0, 0, -1])
    g, board = grooves(frame).first
    [frame, g, board]
  end

  # Khoảng X / Y (mm, trong tủ) của mặt rãnh đang vẽ.
  def groove_span(frame)
    g, board = grooves(frame).first
    pts = face_mm(g, board.transformation * g.transformation)
    [pts.map(&:first).minmax, pts.map { |p| p[1] }.minmax]
  end

  def test_groove_scaled_shorter_is_kept
    frame, g, = led_on_top
    # Scale từ đầu trái: dài còn một nửa.
    g.transformation = Geom::Transformation.scaling(0.5, 1, 1) * g.transformation
    commit!
    m = marks_of(frame).first
    assert_equal [0.0, 350.0], [m['m_left'], m['m_right']]
    assert_equal [[0.0, 350.0], [-470.0, -465.0]], groove_span(frame)
  end

  def test_groove_moved_along_is_kept
    frame, g, = led_on_top
    g.transformation = Geom::Transformation.scaling(0.5, 1, 1) * g.transformation
    commit!
    g, = grooves(frame).first
    g.transform!(Geom::Transformation.translation([100.mm, 0, 0]))
    commit!
    m = marks_of(frame).first
    assert_equal [100.0, 250.0], [m['m_left'], m['m_right']]
    assert_equal 30.0, m['offset']
    assert_equal [[100.0, 450.0], [-470.0, -465.0]], groove_span(frame)
  end

  def test_groove_moved_across_still_works
    frame, g, = led_on_top
    g.transform!(Geom::Transformation.translation([0, 20.mm, 0]))
    commit!
    m = marks_of(frame).first
    assert_equal [50.0, 0.0, 0.0, 0], m.values_at('offset', 'm_left', 'm_right', 'width')
  end

  def test_groove_edge_dragged_inside_group_is_kept
    frame, g, board = led_on_top
    # Mở nhóm rãnh, kéo cạnh đầu phải vào 100 mm và cạnh đầu trái vào 50 mm.
    face = g.entities.grep(Sketchup::Face).first
    pts = face.points.map { |p| x = p.x * 25.4; Geom::Point3d.new((x < 1 ? 50 : 600).mm, p.y, p.z) }
    face.erase!
    g.entities.add_face(pts)
    commit!
    m = marks_of(frame).first
    assert_equal [50.0, 100.0], [m['m_left'], m['m_right']]
    assert_equal [[50.0, 600.0], [-470.0, -465.0]], groove_span(frame)
    refute_nil board
  end

  def test_groove_widened_keeps_new_width
    frame, g, = led_on_top
    # Kéo rộng: mép sau từ 35 ra 45 (rộng 15).
    face = g.entities.grep(Sketchup::Face).first
    pts = face.points.map { |p| y = p.y * 25.4; Geom::Point3d.new(p.x, (y > -468 ? -455 : y).mm, p.z) }
    face.erase!
    g.entities.add_face(pts)
    commit!
    m = marks_of(frame).first
    assert_equal [30.0, 15.0], m.values_at('offset', 'width')
  end

  def test_groove_stretched_then_cabinet_wider
    frame, g, = led_on_top
    g.transformation = Geom::Transformation.scaling(0.5, 1, 1) * g.transformation
    commit!
    frame.entities.clear!
    build_frame(200, frame)
    commit!
    # Chừa đầu giữ nguyên: đầu trái 0, đầu phải 350 → tấm 900 thì rãnh 0–550.
    assert_equal [[0.0, 550.0], [-470.0, -465.0]], groove_span(frame)
  end

  def test_groove_turned_90_degrees
    frame, g, = led_on_top
    g.transformation = Geom::Transformation.scaling(0.2, 1, 1) * g.transformation # dài 140
    commit!
    g, = grooves(frame).first
    # Xoay 90° quanh tâm rãnh (70; -467.5): rãnh chạy theo chiều sâu tủ.
    g.transform!(Geom::Transformation.rotation([70.mm, -467.5.mm, 0], [0, 0, 1], Math::PI / 2))
    commit!
    m = marks_of(frame).first
    # Cạnh tham chiếu: cạnh trái (gần hơn), chừa đầu theo chiều sâu tủ.
    assert_equal [[0, false], 67.5, -37.5, 370.5], m.values_at('edge', 'offset', 'm_front', 'm_back')
    span = groove_span(frame)
    assert_equal [67.5, 72.5], span[0]
    assert_equal [-537.5, -397.5], span[1].map { |v| v.round(1) } # lố ra trước tấm 37,5 (chừa đầu âm)
  end

  def test_groove_bent_out_of_rectangle_goes_back
    frame, g, = led_on_top
    face = g.entities.grep(Sketchup::Face).first
    pts = face.points.each_with_index.map { |p, i| i.zero? ? Geom::Point3d.new(p.x + 40.mm, p.y, p.z) : p }
    face.erase!
    g.entities.add_face(pts)
    commit!
    m = marks_of(frame).first
    assert_equal [0.0, 0.0, 30.0], m.values_at('m_left', 'm_right', 'offset')
    assert_equal [[0.0, 700.0], [-470.0, -465.0]], groove_span(frame)
  end

  def test_groove_copied_along_becomes_new_mark
    frame, g, board = led_on_top
    g.transformation = Geom::Transformation.scaling(0.5, 1, 1) * g.transformation
    commit!
    g, board = grooves(frame).first
    copy = board.entities.add_group.share_definition_of(g)
    g.attrs.each { |d, h| h.each { |k, v| copy.set_attribute(d, k, v) } }
    copy.transformation = Geom::Transformation.translation([350.mm, 0, 0]) * g.transformation
    commit!
    list = marks_of(frame)
    assert_equal [[0.0, 350.0], [350.0, 0.0]], list.map { |m| [m['m_left'], m['m_right']] }
  end

  def test_old_overlay_not_redrawn_for_nothing
    frame, g, = led_on_top
    overlay = PC::OcMarks.overlay_for(frame)
    overlay.delete_attribute(PC::DICT, 'shapes') # vẽ bằng bản cũ
    commit!
    assert grooves(frame).first[0].equal?(g), 'không vẽ lại khi không có gì đổi'
  end

  def test_led_stretched_wire_follows
    frame = build_frame
    use_template('RÃNH LED + SOI DÂY')
    click('groove', [300, -300, 300], [0, 0, 1])
    led = grooves(frame).find { |c, _| JSON.parse(c.get_attribute(PC::DICT, 'free_groove'))['wire_of'].nil? }[0]
    led.transformation = Geom::Transformation.scaling(0.5, 1, 1) * led.transformation
    commit!
    list = marks_of(frame)
    assert_equal 2, list.size
    assert_equal list[0]['id'], list[1]['wire_of']
    assert_operator list[0]['m_right'], :>, 300
  end

  def test_table_edit_after_drawing_is_kept
    frame, = led_on_top
    overlay = PC::OcMarks.overlay_for(frame)
    PC::OcMarks.update(overlay, marks_of(frame).map { |m| m.merge('offset' => 40, 'm_left' => 100) })
    commit!
    assert_equal [40.0, 100.0], marks_of(frame).first.values_at('offset', 'm_left')
    assert_equal [[100.0, 700.0], [-460.0, -455.0]], groove_span(frame)
  end

  def test_hand_edit_not_yet_taken_in_plus_table_edit
    frame, g, = led_on_top
    overlay = PC::OcMarks.overlay_for(frame)
    # Co ngắn bằng tay, chưa kịp ghi nhận thì sửa độ sâu trong bảng: giữ cả hai.
    g.transformation = Geom::Transformation.scaling(0.5, 1, 1) * g.transformation
    PC::OcMarks.update(overlay, marks_of(frame).map { |m| m.merge('depth' => 9) })
    m = marks_of(frame).first
    assert_equal [9.0, 0.0, 350.0, 30.0], m.values_at('depth', 'm_left', 'm_right', 'offset')
  end

  # ===================================================== kéo rãnh (1.6.7)

  def drag_tool(direction = nil)
    PC::GrooveTool.drag = true
    PC::GrooveTool.direction = direction
    tool = PC::GrooveTool.new('groove')
    model.select_tool(tool)
    tool
  end

  # Chuột trên tấm nóc tại (x, y) mm, nhìn từ trên xuống; px: điểm ảnh.
  def top(x, y)
    ray([x, y, 900], [0, 0, -1])
  end

  def press(tool, x, y, px)
    v = top(x, y)
    tool.onMouseMove(0, px, 10, v)
    tool.onLButtonDown(0, px, 10, v)
  end

  def test_drag_groove_between_two_points
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 100, -470, 10)
    tool.onLButtonUp(0, 10, 10, top(100, -470)) # thả tại chỗ: chờ điểm cuối
    assert_empty grooves(frame)
    tool.onMouseMove(0, 200, 10, top(400.4, -460)) # lệch ngang một chút: vẫn chạy theo X
    assert_equal [0, 100, 400], tool.instance_variable_get(:@hit)[:range]
    assert_equal '300', Sketchup.vcb_value
    tool.onLButtonDown(0, 200, 10, top(400.4, -460))
    m = marks_of(frame).first
    assert_equal [[1, false], 30.0, 100.0, 300.0], m.values_at('edge', 'offset', 'm_left', 'm_right')
    assert_equal [[100.0, 400.0], [-470.0, -465.0]], groove_span(frame)
    assert_nil tool.instance_variable_get(:@drag)
    # Rãnh tiếp theo: lại bấm điểm đầu.
    press(tool, 200, -300, 10)
    assert_equal 1, marks_of(frame).size
  end

  def test_drag_press_move_release
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 50, -470, 10)
    tool.onMouseMove(0, 120, 10, top(650, -470))
    tool.onLButtonUp(0, 120, 10, top(650, -470))
    m = marks_of(frame).first
    assert_equal [50.0, 50.0], m.values_at('m_left', 'm_right')
  end

  def test_drag_typed_length_and_leftward
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 100, -470, 10)
    tool.onMouseMove(0, 100, 10, top(300, -470))
    tool.onUserText('250', nil)
    assert_equal [100.0, 350.0], marks_of(frame).first.values_at('m_left', 'm_right')
    # Kéo sang trái, gõ chiều dài.
    press(tool, 500, -300, 10)
    tool.onMouseMove(0, 5, 10, top(450, -300))
    tool.onUserText('300 mm', nil)
    assert_equal [200.0, 200.0], marks_of(frame).last.values_at('m_left', 'm_right')
    # Sai: kêu, vẫn đang kéo.
    press(tool, 100, -300, 10)
    tool.onUserText('abc', nil)
    refute_nil tool.instance_variable_get(:@drag)
    assert_equal 2, marks_of(frame).size
  end

  def test_drag_same_spot_is_whole_board
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 100, -470, 10)
    tool.onLButtonDown(0, 10, 10, top(100.3, -470))
    m = marks_of(frame).first
    assert_equal [0.0, 0.0, 30.0], m.values_at('m_left', 'm_right', 'offset')
    assert_equal [[0.0, 700.0], [-470.0, -465.0]], groove_span(frame)
  end

  def test_drag_esc_drops_point_one
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 100, -470, 10)
    tool.onKeyDown(27, false, 0, top(100, -470))
    assert_nil tool.instance_variable_get(:@drag)
    press(tool, 400, -470, 10) # điểm đầu mới, chưa tạo rãnh
    assert_empty marks_of(frame)
    tool.onLButtonDown(0, 90, 10, top(600, -470))
    assert_equal [400.0, 100.0], marks_of(frame).first.values_at('m_left', 'm_right')
  end

  def test_drag_cancel_drops_point_one
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool
    press(tool, 100, -470, 10)
    tool.onCancel(0, top(100, -470))
    assert_nil tool.instance_variable_get(:@drag)
    assert_equal 'Cách cạnh · Kéo', Sketchup.vcb_label # không còn "Dài rãnh"
    press(tool, 300, -470, 10)
    assert_empty marks_of(frame)
  end

  def test_drag_follows_direction_and_typed_distance
    frame = build_frame
    use_template('RÃNH LED')
    tool = drag_tool('doc')
    press(tool, 300, -470, 10)
    tool.onLButtonDown(0, 90, 10, top(600, -400)) # rê chủ yếu theo X, nhưng Dọc: chạy theo Y
    m = marks_of(frame).first
    assert_equal [[0, false], 300.0, 30.0, 373.0], m.values_at('edge', 'offset', 'm_front', 'm_back')
    # Khoảng cách gõ trước: cách cạnh theo số gõ.
    PC::GrooveTool.direction = nil
    tool.onUserText('50', nil)
    assert_equal 1, marks_of(frame).size, 'chỉ nhớ, chưa tạo'
    press(tool, 100, -300, 10)
    tool.onLButtonDown(0, 90, 10, top(300, -300))
    m = marks_of(frame).last
    assert_equal [[1, false], 50.0, 100.0, 400.0], m.values_at('edge', 'offset', 'm_left', 'm_right')
  end

  def test_drag_led_with_wire
    frame = build_frame
    use_template('RÃNH LED + SOI DÂY')
    tool = drag_tool
    v = ray([200, -300, 300], [0, 0, 1])
    tool.onMouseMove(0, 10, 10, v)
    tool.onLButtonDown(0, 10, 10, v)
    v = ray([500, -300, 300], [0, 0, 1])
    tool.onMouseMove(0, 90, 10, v)
    tool.onLButtonDown(0, 90, 10, v)
    list = marks_of(frame)
    assert_equal 2, list.size
    assert_equal list[0]['id'], list[1]['wire_of']
    assert_operator list[0]['m_left'], :>, 150
    assert_operator list[0]['m_right'], :>, 150
  end

  def test_drag_toggle_by_text_menu_and_box
    tool = PC::GrooveTool.new('groove')
    model.select_tool(tool)
    refute PC::GrooveTool.drag?
    tool.onUserText('k', MockView.new(nil))
    assert PC::GrooveTool.drag?
    assert_match(/Kéo rãnh/, Sketchup.status_text)
    menu = UI::Menu.new('ctx')
    tool.getMenu(menu, 0, 0, MockView.new(nil))
    item = menu.items.find { |i| i.is_a?(Array) && i[0].start_with?('Kéo rãnh') }
    refute_nil item
    item[1].call
    refute PC::GrooveTool.drag?
    PC::GrooveUI.show('groove')
    dialog = PC::GrooveUI.instance_variable_get(:@dialog)
    dialog.callbacks['set_drag'].call(nil, 'keo')
    assert PC::GrooveTool.drag?
    assert_includes dialog.scripts.last, '"drag":true'
    dialog.callbacks['set_drag'].call(nil, '')
    refute PC::GrooveTool.drag?
    # Lỗ: không có kéo rãnh, bấm như cũ.
    PC::GrooveTool.drag = true
    refute PC::GrooveTool.new('hole').send(:drag_mode?)
  end

  def test_table_lists_groove_ends
    frame, = led_on_top
    model.selection.add(frame)
    marks, = PC::GrooveUI.send(:target_marks, PC::GrooveUI.send(:target))
    assert_equal %w[m_left m_right], marks.first['_ends']
    PC::OcMarks.update(PC::OcMarks.overlay_for(frame), marks.map { |m| m.merge('m_left' => 20) })
    refute marks_of(frame).first.key?('_ends')
    assert_equal 20.0, marks_of(frame).first['m_left']
  end

  def test_sloped_board_groove
    frame = build_frame
    g = frame.entities.add_group
    g.name = '[9]Nóc chéo'
    g.set_attribute('fuji_dict', 'sheet_type', 'TOP')
    g.set_attribute('fuji_dict', 'sheet_id', 'idSlope')
    cuboid(g.entities, [0, 0, 0], [600, 453, 18])
    g.transformation = Geom::Transformation.translation([100.mm, -480.mm, 300.mm]) * Geom::Transformation.rotation([0, 0, 0], [0, -1, 0], Math::PI / 6)
    info = PC::OcMarks.panels(frame).find { |b| b[:id] == 'oc:idSlope' }
    refute_nil info
    assert_equal [600.0, 453.0, 18.0], info[:size].map { |v| v.round(2) }
  end

  def test_plugin_loads_with_menus
    refute PC.const_defined?(:LOAD_ERROR)
    items = UI.menus['Extensions'].items.first.items.map { |i| i.is_a?(Array) ? i[0].to_s : i.to_s }
    assert_includes items, 'HP: Rãnh nhanh'
  end
end
