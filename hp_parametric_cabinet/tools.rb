# encoding: UTF-8
require_relative 'marks'
module HP
  module ParametricCabinet
    # "Rãnh nhanh" / "Lỗ nhanh" on OneClick cabinets. Picking is done against
    # the panels of each OneClick frame read once (ray vs boxes in frame
    # coordinates), so moving the mouse never touches the model. A click (or a
    # distance + Enter) adds the mark; the tool stays active for the next one.
    class GrooveTool
      HINT = 'Rãnh nhanh (tủ OneClick): rê lên mặt tấm, rãnh bám theo cạnh gần nhất. Hướng rãnh: Tab hoặc ← → (đổi Tự động / Ngang / Dọc), hoặc gõ n / d / t rồi Enter, hoặc chuột phải › Hướng rãnh. Gõ khoảng cách (mm) rồi Enter: khoảng cách được nhớ cho các rãnh sau; gõ 0 nếu muốn sát cạnh, gõ "c" để quay lại theo chuột. ↓/↑: chọn tấm phía sau/phía trước (xuyên qua cánh, khung). Gõ k + Enter (hoặc chuột phải / hộp Cài đặt › Cách vẽ): kéo rãnh từ điểm đầu đến điểm cuối.'.freeze
      DRAG_HINT = 'Kéo rãnh: bấm điểm đầu trên mặt tấm, rê theo chiều rãnh, bấm điểm cuối (hoặc nhấn giữ chuột, rê, thả). Đang rê: gõ chiều dài (mm) rồi Enter. Bấm lại đúng điểm đầu = rãnh hết chiều dài tấm. Tab / ← →: Ngang / Dọc. Esc: bỏ điểm đầu. Gõ k + Enter: về rãnh hết chiều dài (bấm 1 lần).'.freeze
      HOLE_HINT = 'Lỗ nhanh (tủ OneClick): bấm điểm 1 trên mặt tấm, rê đến điểm 2 rồi bấm: các lỗ chia đều từ điểm 1 đến điểm 2. Trong lúc rê: gõ số lỗ rồi Enter. Bấm 2 lần tại một chỗ = lỗ theo mẫu. Trước điểm 1: gõ "a;b" (cách cạnh 1; cạnh 2) để đặt chính xác. Esc: bỏ điểm 1. ↓/↑: chọn tấm phía sau/phía trước.'.freeze
      SHAPE_HINT = 'Rãnh tùy chỉnh (tủ OneClick): rê lên mặt tấm, bấm để đặt biên dạng tại điểm đó (bắt điểm đường gióng, cạnh…). Tab: xoay 90°. Gõ "a;b" (cách cạnh 1; cạnh 2) rồi Enter để đặt chính xác. ↓/↑: chọn tấm phía sau/phía trước.'.freeze
      DOOR_HINT = 'Cánh biên dạng: bấm vào mặt cánh (hoặc tấm) để áp dụng mẫu đang chọn; bấm cánh khác để áp tiếp. Mỗi mặt cánh một mẫu (áp mẫu mới thay mẫu cũ). ↓/↑: chọn tấm phía sau/phía trước.'.freeze
      PREF = 'HP_ParametricCabinet'.freeze

      # The distance typed last is kept (also after closing the tool) until
      # another one is typed or "c" (theo chuột) is typed. Holes keep [a, b].
      def self.remembered(kind = 'groove')
        value = Sketchup.read_default(PREF, "#{kind}_offset")
        return nil if value.nil?
        kind == 'hole' ? value.to_s.split(';').map { |v| v.empty? ? nil : Float(v) } : Float(value)
      rescue StandardError
        nil
      end

      def self.remember(value, kind = 'groove')
        text = kind == 'hole' && value ? value.map { |v| v.nil? ? '' : v.to_f.to_s }.join(';') : value&.to_f
        Sketchup.write_default(PREF, "#{kind}_offset", text)
      end

      # Tab (Rãnh nhanh): which way the groove runs. nil = along the nearest
      # edge; ngang = horizontal (across the width on a đợt / nóc / đáy);
      # doc = vertical (front to back on a đợt / nóc / đáy).
      DIRECTIONS = [nil, 'ngang', 'doc'].freeze
      DIRECTION_NAMES = { nil => 'Tự động (theo cạnh gần nhất)', 'ngang' => 'Ngang', 'doc' => 'Dọc' }.freeze

      def initialize(kind = 'groove')
        @kind = %w[hole shape door].include?(kind.to_s) ? kind.to_s : 'groove'
        @rotate = 0
      end

      # Hướng rãnh (Rãnh nhanh): kept in the preferences, so the settings box,
      # the keys, the typed letters and the right-click menu all set the same.
      # The Rãnh nhanh tool in use (to redraw it after a change in the box).
      class << self
        attr_accessor :active
      end

      def self.direction
        value = Sketchup.read_default(PREF, 'groove_direction')
        DIRECTIONS.include?(value) ? value : nil
      end

      def self.direction=(value)
        Sketchup.write_default(PREF, 'groove_direction', DIRECTIONS.include?(value) ? value : nil)
      end

      def groove_direction
        @kind == 'groove' ? self.class.direction : nil
      end

      # Tab / → (next), ← (back), letters n / d / t + Enter, right-click menu,
      # or the box "Hướng rãnh" in the settings. Tab alone is not enough: in
      # SketchUp it may never reach the tool (focus in the settings box…).
      def set_direction(value, view)
        self.class.direction = value
        notice("Hướng rãnh: #{DIRECTION_NAMES[groove_direction]} — Tab / ← → hoặc gõ n (ngang), d (dọc), t (tự động) + Enter để đổi.")
        show_value
        GrooveUI.refresh_soon
        @mouse && view ? onMouseMove(0, @mouse[0], @mouse[1], view) : (view && view.invalidate)
      end

      # Cách vẽ (Rãnh nhanh): kéo rãnh từ điểm đầu đến điểm cuối, or (off,
      # as before) one click = a groove along the whole board. Kept in the
      # preferences like the direction.
      def self.drag?
        Sketchup.read_default(PREF, 'groove_drag') == true
      end

      def self.drag=(on)
        Sketchup.write_default(PREF, 'groove_drag', on ? true : false)
      end

      def drag_mode?
        @kind == 'groove' && self.class.drag?
      end

      def set_drag(on, view)
        self.class.drag = on
        @drag = nil
        notice(on ? DRAG_HINT : 'Rãnh hết chiều dài tấm: bấm 1 lần. Gõ k + Enter để kéo rãnh từ điểm đầu đến điểm cuối.') if @kind == 'groove'
        show_value
        GrooveUI.refresh_soon
        @mouse && view ? onMouseMove(0, @mouse[0], @mouse[1], view) : (view && view.invalidate)
      end

      def step_direction(step, view)
        set_direction(DIRECTIONS[(DIRECTIONS.index(groove_direction) + step) % DIRECTIONS.size], view)
      end

      def getMenu(menu, _flags = nil, _x = nil, _y = nil, view = nil)
        return unless @kind == 'groove'
        view ||= @view || Sketchup.active_model.active_view
        DIRECTIONS.each do |value|
          item = menu.add_item("Hướng rãnh: #{DIRECTION_NAMES[value]}") { set_direction(value, view) }
          menu.set_validation_proc(item) { groove_direction == value ? MF_CHECKED : MF_UNCHECKED } if menu.respond_to?(:set_validation_proc) && item
        end
        item = menu.add_item('Kéo rãnh: điểm đầu → điểm cuối') { set_drag(!self.class.drag?, view) }
        menu.set_validation_proc(item) { self.class.drag? ? MF_CHECKED : MF_UNCHECKED } if menu.respond_to?(:set_validation_proc) && item
        true
      end

      def hole?
        @kind == 'hole'
      end

      def hint
        return DRAG_HINT if drag_mode?
        { 'hole' => HOLE_HINT, 'shape' => SHAPE_HINT, 'door' => DOOR_HINT }.fetch(@kind, HINT)
      end

      # Placed at a point with two edges (like a hole, but one click).
      def pointlike?
        hole? || @kind == 'shape'
      end
      EDGE_NAMES = { [0, false] => 'trái', [0, true] => 'phải', [1, false] => 'trước', [1, true] => 'sau', [2, false] => 'dưới', [2, true] => 'trên' }.freeze
      EPS = 1e-6
      BLUE = Sketchup::Color.new(27, 95, 180)
      RED = Sketchup::Color.new(200, 40, 40)
      GREEN = Sketchup::Color.new(23, 125, 75)


      def activate
        self.class.active = self
        @model = Sketchup.active_model
        @template = nil # pick up the template chosen in the settings box
        @frames = []
        OcMarks.recover_once(@model) # grooves left without their data by an earlier session
        collect(@model.entities, Geom::Transformation.new, 0)
        @panels = {}
        @value = self.class.remembered(@kind)
        @level = 0
        @hit = nil
        @start = nil
        @drag = nil
        @count = nil
        @ip = Sketchup::InputPoint.new
        @ip_start = Sketchup::InputPoint.new
        Sketchup.status_text = hint
        show_value
        notice('Không thấy tủ OneClick nào đang hiện trong mô hình.', true) if @frames.empty?
      end

      def deactivate(view)
        self.class.active = nil if self.class.active.equal?(self)
        view.invalidate
      end

      def resume(view)
        Sketchup.status_text = hint
        view.invalidate
      end

      def enableVCB?
        true
      end

      def onUserText(text, view)
        text = text.to_s.strip
        return count_text(text, view) if @start
        return drag_text(text, view) if @drag
        if @kind == 'groove'
          return set_drag(!self.class.drag?, view) if %w[k keo kéo].include?(text.downcase)
          word = { 'n' => 'ngang', 'ngang' => 'ngang', 'd' => 'doc', 'doc' => 'doc', 'dọc' => 'doc', 't' => nil, 'td' => nil, 'tự động' => nil, 'tu dong' => nil, 'a' => nil }
          return set_direction(word[text.downcase], view) if word.key?(text.downcase)
        end
        if text.empty? || text.casecmp('c').zero? || text.casecmp('chuột').zero?
          # Back to "follow the mouse".
          @value = nil
          self.class.remember(nil, @kind)
          show_value
          return @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
        end
        parse = ->(v) { v.strip.empty? ? nil : (Float(v.strip.sub(/\s*mm\z/i, '').tr(',', '.')) rescue false) }
        numbers = text.split(';', -1).map(&parse)
        bad = numbers.include?(false) || numbers.compact.any?(&:negative?) || numbers.compact.empty?
        return UI.beep if bad || numbers.size > (pointlike? ? 2 : 1)
        @value = pointlike? ? [numbers[0], numbers[1]] : numbers[0]
        self.class.remember(@value, @kind)
        show_value
        # Enter = create the mark on the board under the mouse, at this distance.
        return notice('Đã nhớ khoảng cách. Rê chuột lên mặt tấm rồi bấm để tạo.') unless @hit
        return notice('Đã nhớ khoảng cách. Bấm điểm đầu rồi điểm cuối để kéo rãnh.') if drag_mode?
        @hit[:groove][:offset] = pointlike? ? (@value[0] || @hit[:groove][:offset]) : @value
        @hit[:groove][:offset2] = @value[1] || @hit[:groove][:offset2] if pointlike?
        commit(view)
      end

      # Key codes: SketchUp's own constants where it has them (they differ
      # between Windows and Mac), else the Windows codes.
      KEY_LEFT = defined?(VK_LEFT) ? VK_LEFT : 37
      KEY_RIGHT = defined?(VK_RIGHT) ? VK_RIGHT : 39
      KEY_UP = defined?(VK_UP) ? VK_UP : 38
      KEY_DOWN = defined?(VK_DOWN) ? VK_DOWN : 40
      KEY_TAB = 9

      # Returns true for the keys used here, so SketchUp does not act on them too.
      def onKeyDown(key, _repeat, _flags, view)
        if key == 27 && @drag
          @drag = nil # Esc: drop point 1 of the groove, stay in the tool
          show_value
          @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
        elsif key == 27 && @start
          @start = nil # Esc: drop point 1, stay in the tool
          @count = nil
          show_value
          @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
        elsif key == 27
          @model.select_tool(nil)
        elsif key == KEY_TAB && @kind == 'shape'
          @rotate = (@rotate + 90) % 360 # Tab: turn the outlines
          @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
        elsif @kind == 'groove' && [KEY_TAB, KEY_LEFT, KEY_RIGHT].include?(key)
          @tab_down = true if key == KEY_TAB
          step_direction(key == KEY_LEFT ? -1 : 1, view) # Tab, →: next; ←: back
        elsif key == KEY_UP || key == KEY_DOWN
          @level = [@level + (key == KEY_DOWN ? 1 : -1), 0].max # ↓ board behind, ↑ board in front
          @hit = nil
          @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
        else
          return false
        end
        true
      end

      # Some systems send Tab only as a key-up: handled here when no key-down came.
      def onKeyUp(key, _repeat, _flags, view)
        return false unless key == KEY_TAB && @kind == 'groove'
        step_direction(1, view) unless @tab_down
        @tab_down = false
        true
      end

      def onCancel(_reason, view)
        @hit = nil
        if @drag
          @drag = nil # Esc (Windows sends it here) / undo: drop point 1 of the groove
          show_value
        end
        view.invalidate
      end

      def onMouseMove(_flags, x, y, view)
        @mouse = [x, y]
        @view = view
        ray = view.pickray(x, y)
        if @start
          @ip.pick(view, x, y, @ip_start.valid? ? @ip_start : nil)
          return line_move(ray, view)
        end
        if @drag
          @ip.pick(view, x, y, @ip_start.valid? ? @ip_start : nil)
          return drag_move(ray, view)
        end
        @ip.pick(view, x, y)
        snap = snapped
        best = nil
        @frames.each do |host|
          frame = host[:frame]
          next unless frame.valid?
          inverse = host[:world].inverse
          origin = ray[0].transform(inverse).to_a.map { |v| v.to_f * 25.4 }
          direction = ray[1].transform(inverse).to_a.map(&:to_f)
          hit = probe(panels_of(frame), origin, direction, snap && snap.transform(inverse).to_a.map { |v| v.to_f * 25.4 })
          next unless hit
          world = Geom::Point3d.new(*hit[:point].map(&:mm)).transform(host[:world])
          distance = ray[0].distance(world)
          best = hit.merge(host: host, distance: distance) if best.nil? || distance < best[:distance]
        end
        @hit = best
        @hit[:preview] = preview(@hit) if @hit
        view.tooltip = @hit ? [inference_tip, @hit[:label]].compact.join(' · ') : ''
        view.invalidate
      rescue StandardError => error
        @hit = nil
        notice(error.message, true)
      end

      def onLButtonDown(_flags, x, y, view)
        return drag_click(x, y, view) if drag_mode?
        onMouseMove(0, x, y, view)
        if hole? && @start.nil? && line_count == 1
          return commit(view) # Số lượng 1: one click, one hole
        elsif hole? && @start.nil?
          return UI.beep unless @hit
          # Point 1: the hole centre under the mouse (or at the typed a;b).
          first = Marks.normalize([marks_for(@hit).first.merge('id' => 'g1')]).first
          center = Marks.shape(@hit[:part], first)[:center]
          local = [0.0, 0.0, 0.0]
          center.each { |axis, v| local[axis] = v }
          thick = Marks.thickness_axis(@hit[:part][:size])
          local[thick] = @hit[:groove][:side] == 'high' ? @hit[:part][:size][thick] : 0.0 # on the face clicked
          point = Marks.to_frame(@hit[:part], local)
          @start = { host: @hit[:host], part: @hit[:part], side: @hit[:groove][:side], point: point }
          @ip_start.copy!(@ip) if @ip.valid? # inference from point 1 (axes, đường gióng)
          show_value
          return onMouseMove(0, x, y, view)
        end
        commit(view)
      end

      # Kéo rãnh by holding the button: letting it go away from point 1 makes
      # the groove (let go on point 1: click point 2 as usual).
      def onLButtonUp(_flags, x, y, view)
        return unless @drag && @drag[:press]
        px, py = @drag[:press]
        return if (x - px).abs + (y - py).abs < 8
        drag_click(x, y, view)
      end

      def draw(view)
        @ip.draw(view) if @ip && @ip.valid? && @ip.display?
        return unless @hit && @hit[:preview]
        world = @hit[:host][:world]
        @hit[:preview].each do |color, width, boxes, segment|
          view.drawing_color = color
          view.line_width = width
          lines = segment || boxes.flat_map { |origin, size| box_lines(origin, size) }
          view.draw(GL_LINES, lines.map { |p| Geom::Point3d.new(*p.map(&:mm)).transform(world) }) unless lines.empty?
        end
      end

      def getExtents
        box = Geom::BoundingBox.new
        @frames.each do |host|
          next unless host[:frame].valid?
          bounds = host[:frame].bounds
          8.times { |i| box.add(bounds.corner(i).transform(host[:parent])) }
        end
        box
      end

      private

      def show_value
        if @drag
          Sketchup.vcb_label = 'Dài rãnh (mm)'
          Sketchup.vcb_value = @hit && @hit[:range] ? format('%g', (@hit[:range][2] - @hit[:range][1]).round(1)) : '' if Sketchup.respond_to?(:vcb_value=)
          return
        end
        if @start
          Sketchup.vcb_label = 'Số lỗ'
          Sketchup.vcb_value = line_count.to_s if Sketchup.respond_to?(:vcb_value=)
          return
        end
        text = if pointlike?
                 @value ? @value.map { |v| v.nil? ? '' : format('%g', v) }.join(';') : ''
               else
                 @value ? format('%g', @value) : ''
               end
        label = pointlike? ? 'Cách cạnh 1;2' : 'Cách cạnh'
        label = "#{label} · #{DIRECTION_NAMES[groove_direction].split(' ').first}" if groove_direction
        label = "#{label} · Kéo" if drag_mode?
        Sketchup.vcb_label = @value ? "#{label} (nhớ)" : label
        Sketchup.vcb_value = text if Sketchup.respond_to?(:vcb_value=)
      end

      def notice(message, error = false)
        Sketchup.status_text = message
        UI.beep if error && @model && @frames && !@frames.empty?
      end

      def commit(view)
        return UI.beep unless @hit
        frame = @hit[:host][:frame]
        raise ArgumentError, 'Tủ OneClick đang bị khóa.' if frame.locked?
        marks = marks_for(@hit)
        # A mark that does not fit its board (too deep, off the board…) is
        # not stored: it could never be drawn and would stay as a hidden
        # entry. The reason is shown (as in the tooltip), no dialog.
        wire = marks.find { |m| m['wire_of'] }
        if wire && misfit(frame, [wire])
          @hit[:wire_error] = misfit(frame, [wire])
          marks -= [wire]
        end
        problem = misfit(frame, marks)
        if problem
          notice("Không tạo: #{problem}", true)
          return view.invalidate
        end
        OcMarks.add(frame, marks)
        warning = @hit[:wire_error]
        @panels.delete(frame.persistent_id)
        @hit = nil
        @start = nil
        @drag = nil
        @count = nil
        show_value # the distance stays for the next mark
        GrooveUI.refresh
        notice("Đã tạo rãnh LED, không tạo soi dây: #{warning}", !warning.to_s.include?('không cần')) if warning
        @mouse ? onMouseMove(0, @mouse[0], @mouse[1], view) : view.invalidate
      rescue StandardError => error
        notice(error.message, true)
        UI.messagebox(error.message)
      end

      # The first reason a mark of the list cannot be drawn on its board, or nil.
      def misfit(frame, marks)
        boards = panels_of(frame)
        Marks.normalize(marks.each_with_index.map { |m, i| m.merge('id' => "g#{i + 1}") }).each do |m|
          board = boards.find { |b| b[:id] == m['part'] } || @hit[:part]
          Marks.shape(board, m)
        end
        nil
      rescue ArgumentError => error
        error.message
      end

      # Visible OneClick frames anywhere in the model (also inside plain groups).
      # Definitions already seen to hold no OneClick frame are skipped (a model
      # can have hundreds of copies of the same handle or chair).
      def collect(entities, world, depth)
        @empty_definitions ||= {}
        found = false
        entities.each do |entity|
          next unless entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
          next unless OcMarks.visible?(entity)
          transform = world * entity.transformation
          next unless OcMarks.invertible?(transform) # SketchUp 2026: inverse would raise
          if OcMarks.frame?(entity)
            @frames << { frame: entity, world: transform, parent: world } # read only
            found = true
          elsif OcMarks.board_host?(entity)
            # A board drawn by hand: measured at its real size (Scale tool).
            @frames << { frame: entity, world: transform * OcMarks.unscale(entity).inverse, parent: world }
            found = true
          elsif depth < 6 && OcMarks.walkable?(entity)
            definition = entity.definition
            next if @empty_definitions[definition]
            if collect(definition.entities, transform, depth + 1)
              found = true
            else
              @empty_definitions[definition] = true
            end
          end
        end
        found
      end

      # Visible panels of a frame, read once and kept until a groove is added.
      def panels_of(frame)
        @panels[frame.persistent_id] ||= OcMarks.panels(frame, true)
      end

      def template
        # Read again after any change in the settings box (values edited
        # while the tool is in use count for the next click).
        @template = nil if @revision != GrooveUI.revision
        @revision = GrooveUI.revision
        @template ||= GrooveUI.current(@kind)
      end

      # The marks one click makes: one groove, a row of "Số lượng" holes, or
      # the holes spread from point 1 to point 2.
      def marks_for(hit)
        if hit[:line]
          return hit[:line].map do |place|
            m = Marks.from_template(template, 'g0', hit[:part][:id], hit[:side], place)
            m['panel'] = hit[:part][:panel] if hit[:part][:panel]
            m
          end
        end
        g = hit[:groove]
        place = { edge: g[:edge], offset: g[:offset], edge2: g[:edge2], offset2: g[:offset2] }
        place[:rotate] = @rotate
        list = hole? ? Marks.hole_row(template, hit[:part][:id], g[:side], place) : [Marks.from_template(template, 'g0', hit[:part][:id], g[:side], place)]
        if hit[:range]
          # Kéo rãnh: only from point 1 to point 2 (kept as its two "chừa đầu").
          run, lo, hi = hit[:range]
          low_key, high_key = Marks::END_KEYS[run]
          list.first[low_key] = lo
          list.first[high_key] = (hit[:part][:size][run] - hi).round(1)
        end
        if @kind == 'groove' && template['wire']
          # Rãnh LED + đường soi dây at the point clicked along the groove.
          local = Marks.to_local(hit[:part], hit[:point])
          list.each { |m| m['panel'] = hit[:part][:panel] if hit[:part][:panel] }
          # The LED groove is made even when its wire cannot be (told, not blocked).
          begin
            wire, board = Marks.wire_mark(panels_of(hit[:host][:frame]), hit[:part], list.first, local, template)
          rescue ArgumentError => error
            hit[:wire_error] = error.message
            return list
          end
          hit[:wire_error] = nil
          wire['panel'] = board[:panel] if board[:panel]
          # Linked to the LED groove ('@led' becomes its id when stored): the
          # wire is worked out again from it when the cabinet changes.
          size = hit[:part][:size]
          wire['wire_of'] = '@led'
          wire['wire'] = { 'side' => template['wire_side'] || 'auto', 'width' => template['wire_width'], 'depth' => template['wire_depth'],
                           'name' => template['wire_name'], 'at' => local.each_with_index.map { |v, i| size[i].positive? ? (v / size[i]).clamp(0.0, 1.0).round(4) : 0.5 } }
          return list << wire
        end
        list.each { |m| m['panel'] = hit[:part][:panel] if hit[:part][:panel] }
      end

      # "Số lượng" of the template; a number typed while dragging changes it
      # for this drag only.
      def line_count
        [@count || template['count'].to_i, 1].max
      end

      # While dragging from point 1: a number = how many holes (Enter creates).
      def count_text(text, view)
        number = Integer(text) rescue nil
        return UI.beep unless number && number.between?(1, 200)
        @count = number
        show_value
        return view.invalidate unless @hit
        @hit = line_hit(@hit[:end])
        commit(view)
      end

      # Kéo rãnh: click 1 = point 1 (on the face under the mouse), click 2 —
      # or letting the button go away from point 1 — = point 2, groove made.
      def drag_click(x, y, view)
        if @drag
          @drag[:press] = nil
          onMouseMove(0, x, y, view)
          return commit(view)
        end
        onMouseMove(0, x, y, view)
        return UI.beep unless @hit
        part = @hit[:part]
        local = Marks.to_local(part, @hit[:point])
        thick = Marks.thickness_axis(part[:size])
        local[thick] = @hit[:groove][:side] == 'high' ? part[:size][thick] : 0.0 # on the face clicked
        @drag = { host: @hit[:host], part: part, side: @hit[:groove][:side], local: local, press: [x, y], snap: !snapped.nil? }
        @ip_start.copy!(@ip) if @ip.valid? # inference from point 1 (axes, đường gióng)
        onMouseMove(0, x, y, view)
      end

      # Kéo rãnh: point 2 on the plane of point 1's board face.
      def drag_move(ray, view)
        host = @drag[:host]
        part = @drag[:part]
        inverse = host[:world].inverse
        origin = Marks.to_local(part, ray[0].transform(inverse).to_a.map { |v| v.to_f * 25.4 })
        direction = Marks.vec_local(part, ray[1].transform(inverse).to_a.map(&:to_f))
        thick = Marks.thickness_axis(part[:size])
        start = @drag[:local]
        snap = snapped && snapped.transform(inverse).to_a.map { |v| v.to_f * 25.4 }
        on = snap_on(part, thick, start[thick], snap && Marks.to_local(part, snap), direction)
        point = on
        if point.nil? && direction[thick].abs > 1e-9
          t = (start[thick] - origin[thick]) / direction[thick]
          if t > 0
            point = 3.times.map { |i| origin[i] + direction[i] * t }
            3.times { |i| point[i] = point[i].clamp(0.0, part[:size][i]) unless i == thick }
            point[thick] = start[thick]
          end
        end
        @hit = point && drag_hit(point, !on.nil?)
        show_value
        view.tooltip = @hit ? [inference_tip, @hit[:label]].compact.join(' · ') : 'Rê trên mặt tấm của điểm đầu'
        view.invalidate
      rescue StandardError => error
        @hit = nil
        notice(error.message, true)
      end

      # The groove from point 1 to `point` (board coordinates): it runs the
      # way the mouse went (or Tab Ngang / Dọc), from the edge nearer to
      # point 1 (or at the distance typed). length: typed while dragging.
      def drag_hit(point, on = false, length = nil)
        part = @drag[:part]
        size = part[:size]
        thick = Marks.thickness_axis(size)
        a = @drag[:local]
        u, v = [0, 1, 2] - [thick]
        d = 3.times.map { |i| point[i] - a[i] }
        run = if groove_direction
                ([0, 1, 2] - [thick, directed(part, a)[:edge][0]]).first
              elsif [d[u].abs, d[v].abs].max < 1.0
                ([0, 1, 2] - [thick, Marks.placement(part, a)[:edge][0]]).first
              else
                d[u].abs >= d[v].abs ? u : v
              end
        across = ([0, 1, 2] - [thick, run]).first
        low = a[across]
        high = size[across] - a[across]
        first = @drag[:snap] ? ->(x) { x.round(1) } : ->(x) { x.round }
        offset = @value || first.call([low, high].min.clamp(0, size[across]))
        hit = { host: @drag[:host], part: part, side: @drag[:side], point: Marks.to_frame(part, a), end: point,
                groove: { side: @drag[:side], edge: [across, high < low], offset: offset } }
        b = length ? (a[run] + (d[run].negative? ? -length : length)).clamp(0.0, size[run]) : point[run]
        a_end = first.call(a[run])
        b_end = length || on ? b.round(1) : b.round
        lo, hi = [a_end, b_end].minmax
        where = "#{template['name']} · #{part[:name]}: cách cạnh #{EDGE_NAMES[hit[:groove][:edge]]} #{format('%g', offset)} mm"
        if hi - lo < 1.0
          # Point 2 on point 1: a groove along the whole board (as one click).
          hit[:label] = "#{where} · bấm lại đúng điểm đầu = rãnh hết chiều dài tấm; rê ra để kéo rãnh"
        else
          hit[:range] = [run, lo, hi]
          hit[:label] = "#{where} · kéo dài #{format('%g', (hi - lo).round(1))} mm (từ #{format('%g', lo)} đến #{format('%g', hi)}) — bấm điểm cuối, hoặc gõ chiều dài + Enter"
        end
        hit[:label] += " · #{DIRECTION_NAMES[groove_direction]} (Tab / ← →)" if groove_direction
        hit[:preview] = preview(hit) + [[GREEN, 2, [], [Marks.to_frame(part, a), Marks.to_frame(part, point)]]]
        hit
      end

      # While dragging: a length (mm) + Enter = the groove that long from
      # point 1, the way the mouse went.
      def drag_text(text, view)
        length = (Float(text.sub(/\s*mm\z/i, '').tr(',', '.')) rescue nil)
        return UI.beep unless length && length >= 1
        @hit = drag_hit((@hit && @hit[:end]) || @drag[:local], true, length)
        commit(view)
      end

      # Point 2 on the plane of point 1's board face; holes spread evenly.
      def line_move(ray, view)
        host = @start[:host]
        part = @start[:part]
        inverse = host[:world].inverse
        origin = ray[0].transform(inverse).to_a.map { |v| v.to_f * 25.4 }
        direction = ray[1].transform(inverse).to_a.map(&:to_f)
        thick = Marks.thickness_axis(part[:size])
        @hit = nil
        snap = snapped && snapped.transform(inverse).to_a.map { |v| v.to_f * 25.4 }
        # Worked out in the board's own coordinates (a sloped board too).
        origin = Marks.to_local(part, origin)
        direction = Marks.vec_local(part, direction)
        start = Marks.to_local(part, @start[:point])
        on = snap_on(part, thick, start[thick], snap && Marks.to_local(part, snap), direction)
        if on
          @hit = line_hit(Marks.to_frame(part, on))
        elsif direction[thick].abs > 1e-9
          t = (start[thick] - origin[thick]) / direction[thick]
          if t > 0
            point = 3.times.map { |i| origin[i] + direction[i] * t }
            # Kept on the board face.
            3.times { |i| point[i] = point[i].clamp(0.0, part[:size][i]) unless i == thick }
            point[thick] = start[thick]
            @hit = line_hit(Marks.to_frame(part, point))
          end
        end
        view.tooltip = @hit ? [inference_tip, @hit[:label]].compact.join(' · ') : 'Rê trên mặt tấm của điểm 1'
        view.invalidate
      rescue StandardError => error
        @hit = nil
        notice(error.message, true)
      end

      def line_hit(point)
        part = @start[:part]
        a = @start[:point]
        length = Math.sqrt(3.times.sum { |i| (point[i] - a[i])**2 })
        hit = { host: @start[:host], part: part, side: @start[:side], end: point, point: point,
                groove: { side: @start[:side] } }
        if line_count == 1
          # One hole (typed 1 while dragging): at point 1.
          place = Marks.placement(part, Marks.to_local(part, a))
          hit[:line] = [{ edge: place[:edge], offset: place[:offset].round(1), edge2: place[:edge2], offset2: place[:offset2].round(1) }]
          hit[:label] = "#{template['name']}: 1 lỗ tại điểm 1 — bấm hoặc Enter"
        elsif length < 0.5
          # Same spot clicked twice: the template's row (Số lượng, Khoảng cách tâm).
          place = Marks.placement(part, Marks.to_local(part, a))
          hit[:groove].merge!(edge: place[:edge], offset: place[:offset].round(1), edge2: place[:edge2], offset2: place[:offset2].round(1))
          hit[:label] = "#{template['name']}: bấm lại đúng chỗ = lỗ theo mẫu; rê ra để chia nhiều lỗ"
        else
          n = line_count
          hit[:line] = n.times.map do |k|
            q = Marks.to_local(part, 3.times.map { |i| a[i] + (point[i] - a[i]) * k / (n - 1).to_f })
            place = Marks.placement(part, q)
            { edge: place[:edge], offset: place[:offset].round(1), edge2: place[:edge2], offset2: place[:offset2].round(1) }
          end
          hit[:label] = "#{template['name']} · #{n} lỗ, dài #{length.round(1)} mm, tâm cách nhau #{(length / (n - 1)).round(1)} mm — gõ số lỗ rồi Enter, hoặc bấm điểm 2"
        end
        hit[:preview] = preview(hit) + [[GREEN, 2, [], [a, point]]]
        hit
      end

      # Every panel the ray enters through a broad face, nearest first; ↓/↑
      # steps through them (a divider behind a door, a shelf in a khung cánh…).
      # A point SketchUp infers (endpoint, midpoint, edge, đường gióng / guide,
      # intersection, axis from point 1); nil when the mouse is just on a face.
      def snapped
        return nil unless @ip && @ip.valid? && @ip.degrees_of_freedom < 2
        @ip.position
      end

      def inference_tip
        tip = @ip && @ip.valid? && @ip.degrees_of_freedom < 2 ? @ip.tooltip.to_s : ''
        tip.empty? ? nil : tip
      end

      # The snapped point on this board face. A point off the face (a guide
      # drawn in front of or behind the board) is carried along the view
      # direction onto the face: the spot seen under the cursor.
      # In board coordinates (0..size); see Marks.to_local.
      def snap_on(part, plane_axis, plane, snap, direction = nil)
        return nil unless snap
        if (snap[plane_axis] - plane).abs > 1.0
          return nil unless direction && direction[plane_axis].abs > 1e-9
          t = (plane - snap[plane_axis]) / direction[plane_axis]
          snap = 3.times.map { |i| snap[i] + direction[i] * t }
        end
        inside = 3.times.all? { |i| i == plane_axis || snap[i].between?(-0.5, part[:size][i] + 0.5) }
        return nil unless inside
        point = snap.each_with_index.map { |v, i| i == plane_axis ? plane : v.clamp(0.0, part[:size][i]) }
        point
      end

      def probe(parts, origin, direction, snap = nil)
        picks = parts.filter_map do |part|
          # The ray in the board's own coordinates (a sloped board too).
          o = Marks.to_local(part, origin)
          d = Marks.vec_local(part, direction)
          hit = ray_box(o, d, [0.0, 0.0, 0.0], part[:size])
          next unless hit && hit[1] == Marks.thickness_axis(part[:size])
          { part: part, distance: hit[0], high: hit[2], local: 3.times.map { |i| o[i] + d[i] * hit[0] }, dir: d }
        end.sort_by { |p| p[:distance] }
        return nil if picks.empty?
        index = [@level, picks.size - 1].min
        pick = picks[index]
        part = pick[:part]
        thick = Marks.thickness_axis(part[:size])
        on = snap_on(part, thick, pick[:high] ? part[:size][thick] : 0.0, snap && Marks.to_local(part, snap), pick[:dir])
        local = on || pick[:local]
        point = Marks.to_frame(part, local)
        place = Marks.placement(part, local)
        place = place.merge(directed(part, local)) if groove_direction
        # On a snapped point (đường gióng, cạnh, điểm…) the mark goes exactly
        # there: the hole centre is the snapped point, typed distances are not used.
        typed = on || @kind == 'door' ? [] : (pointlike? ? (@value || []) : [@value])
        # Snapped points keep 0.1 mm; free mouse points are rounded to 1 mm.
        round = ->(v) { on ? v.round(1) : v.round }
        groove = { side: pick[:high] ? 'high' : 'low', edge: place[:edge], offset: typed[0] || round.call(place[:offset]),
                   edge2: place[:edge2], offset2: typed[1] || round.call(place[:offset2]) }
        label = "#{template['name']} · #{part[:name]}: cách cạnh #{EDGE_NAMES[groove[:edge]]} #{format('%g', groove[:offset])} mm"
        label += ", cạnh #{EDGE_NAMES[groove[:edge2]]} #{format('%g', groove[:offset2])} mm" if pointlike?
        label = "#{template['name']} → #{part[:name]} (bấm để áp dụng)" if @kind == 'door'
        label += ' (tâm tại điểm bắt)' if on && pointlike?
        label += " · #{DIRECTION_NAMES[groove_direction]} (Tab / ← →)" if groove_direction
        label += ' (khoảng cách đã nhớ; gõ c = theo chuột)' if @value && !on
        label += " (tấm #{index + 1}/#{picks.size}, ↓/↑ đổi tấm)" if picks.size > 1
        { part: part, point: point, groove: groove, label: label }
      end

      # Tab ngang / dọc: the reference edge across the wanted run, the
      # nearer of its two sides. Ngang runs along X (or Y on a hồi); dọc runs
      # along Z on an upright board, along Y on a lying one.
      def directed(part, local)
        axes = [0, 1, 2] - [Marks.thickness_axis(part[:size])]
        ref = if groove_direction == 'ngang'
                axes.include?(2) ? 2 : 1
              else
                axes.include?(2) ? (axes - [2]).first : 0
              end
        low = local[ref]
        high = part[:size][ref] - local[ref]
        { edge: [ref, high < low], offset: [low, high].min.clamp(0, part[:size][ref]) }
      end

      # Ray (origin, direction, mm) against an axis box: [distance, axis, high].
      def ray_box(origin, dir, lo, hi)
        tmin, tmax, axis, high = -Float::INFINITY, Float::INFINITY, nil, nil
        3.times do |i|
          if dir[i].abs < 1e-12
            return nil if origin[i] < lo[i] - EPS || origin[i] > hi[i] + EPS
            next
          end
          t1 = (lo[i] - origin[i]) / dir[i]
          t2 = (hi[i] - origin[i]) / dir[i]
          enter_high = t1 > t2
          t1, t2 = t2, t1 if enter_high
          tmin, axis, high = t1, i, enter_high if t1 > tmin
          tmax = [tmax, t2].min
          return nil if tmin > tmax
        end
        return nil if tmax < 0 || axis.nil?
        [[tmin, 0].max, axis, high]
      end

      # What a click would make, drawn before it is made. Each mark on its own
      # board: the soi dây of an LED groove lies on the hồi, not on the đợt
      # under the mouse (1.5.2–1.5.5 drew it on the đợt and showed an error).
      def preview(hit)
        part = hit[:part]
        boards = panels_of(hit[:host][:frame])
        list = marks_for(hit).each_with_index.map { |m, i| m.merge('id' => "g#{i + 1}") }
        cuts = []
        lines = []
        wire_on = nil
        frames = []
        # Boxes on a sloped board are drawn as their 12 edges (frame mm).
        frame_edges = []
        cut_edges = []
        box = lambda do |board, lo, size, into|
          if board[:rot]
            (into.equal?(cuts) ? cut_edges : frame_edges).concat(box_lines(lo, size).map { |p| Marks.to_frame(board, p) })
          else
            into << [lo.each_with_index.map { |v, i| v + board[:origin][i] }, size]
          end
        end
        box.call(part, [0.0, 0.0, 0.0], part[:size], frames)
        problems = []
        Marks.normalize(list).each do |mark|
          board = boards.find { |b| b[:id] == mark['part'] } || part
          box.call(board, [0.0, 0.0, 0.0], board[:size], frames) unless board.equal?(part) || board[:id] == part[:id]
          wire_on = board[:name] if mark['wire_of']
          begin
            shape = Marks.shape(board, mark)
          rescue ArgumentError => error
            problems << error.message
            next
          end
          if shape[:paths]
            # Custom grooves and door styles: their real outlines.
            Marks.outlines(shape, 0.3).each do |path|
              points = path[:points].map { |p| Marks.to_frame(board, p) }
              points += [points.first] if path[:closed]
              points.each_cons(2) { |a, b| lines << a << b }
            end
          else
            depth = [mark['depth'], board[:size][Marks.thickness_axis(board[:size])]].min
            origin, size = Marks.cut_box(board, shape, depth)
            box.call(board, origin, size, cuts)
          end
        end
        hit[:label] = "#{hit[:label]} · soi dây → #{wire_on}" if wire_on
        problems << hit[:wire_error] if hit[:wire_error]
        hit[:label] = "#{hit[:label]} · ⚠ #{problems.uniq.join(' · ')}" unless problems.empty?
        hit[:problem] = problems.first
        [[BLUE, 1, frames], [RED, 2, cuts], [RED, 2, [], lines + cut_edges], [BLUE, 1, [], frame_edges]]
      rescue ArgumentError => error
        hit[:label] = error.message
        hit[:problem] = error.message
        part[:rot] ? [[RED, 1, [], box_lines([0.0, 0.0, 0.0], part[:size]).map { |p| Marks.to_frame(part, p) }]] : [[RED, 1, [[part[:origin], part[:size]]]]]
      end

      # The 12 edges of a box as line pairs (mm).
      def box_lines(origin, size)
        corners = [0, 1].product([0, 1], [0, 1]).map { |i, j, k| [origin[0] + i * size[0], origin[1] + j * size[1], origin[2] + k * size[2]] }
        corners.combination(2).select { |a, b| a.zip(b).count { |u, v| (u - v).abs > EPS } == 1 }.flatten(1)
      end
    end
  end
end
