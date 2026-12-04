# encoding: UTF-8
require 'json'
module HP
  module ParametricCabinet
    # Settings box with four tabs — Rãnh nhanh, Lỗ nhanh, Rãnh tùy chỉnh, Cánh
    # biên dạng: templates like OneClick > Liên kết khác / Lỗ tùy biến, plus the
    # marks of the selected OneClick cabinet. Picking a template starts using
    # it at once.
    module GrooveUI
      class SelectionWatch < Sketchup::SelectionObserver
        def onSelectionBulkChange(*_); GrooveUI.refresh_soon; rescue StandardError; nil; end
        def onSelectionCleared(*_); GrooveUI.refresh_soon; rescue StandardError; nil; end
      end

      NEW_TEMPLATE = {
        'groove' => { 'name' => 'MẪU MỚI', 'tool' => 'T2', 'cut' => 'Phay hốc', 'cutter' => 5, 'depth' => 7, 'passes' => 1, 'width' => 0 },
        'hole' => { 'kind' => 'hole', 'name' => 'LỖ MỚI', 'count' => 1, 'pitch' => 32, 'diameter' => 8, 'tool' => '2',
                    'depth' => 12, 'passes' => 1, 'cut' => 'Đường cắt trong' },
        'shape' => { 'kind' => 'shape', 'name' => 'RÃNH TÙY CHỈNH MỚI', 'tool' => 'T2', 'cut' => 'Phay hốc', 'cutter' => 5, 'depth' => 5,
                     'passes' => 1, 'profiles' => [{ 'type' => 'rect', 'w' => 100, 'h' => 40, 'r' => 5 }] },
        'door' => { 'kind' => 'door', 'name' => 'CÁNH MỚI', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3,
                    'passes' => 1, 'elements' => [{ 'type' => 'frame', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60 }] }
      }.freeze
      KINDS = %w[groove hole shape door].freeze
      NAMES = { 'groove' => 'Rãnh nhanh', 'hole' => 'Lỗ nhanh', 'shape' => 'Rãnh tùy chỉnh', 'door' => 'Cánh biên dạng' }.freeze
      module_function

      def store
        @store ||= GrooveTemplates.new(File.join(Dir.home, 'HP_Tu_Tham_So', 'ranh_mau.json'))
      end

      def kind
        @kind || 'groove'
      end

      def kind=(value)
        @kind = KINDS.include?(value.to_s) ? value.to_s : 'groove'
      end

      # Template used by the tool of that kind (chosen in the box, else Mặc định).
      def current(of = kind)
        of = KINDS.include?(of.to_s) ? of.to_s : 'groove'
        id = Sketchup.read_default('HP_ParametricCabinet', "#{of}_template")
        (id && store.all.find { |t| t['id'] == id && t['kind'] == of }) || store.default(of)
      end

      # Bumped whenever a template is saved or chosen.
      def revision
        @revision || 0
      end

      def changed!
        @revision = revision + 1
      end

      def current_id=(id)
        changed!
        template = store.all.find { |t| t['id'] == id }
        return unless template
        self.kind = template['kind']
        Sketchup.write_default('HP_ParametricCabinet', "#{template['kind']}_template", id)
      end

      def send_ui(name, data)
        return unless @dialog && @dialog.visible?
        @dialog.execute_script("window.HPGroove.#{name}(#{JSON.generate(data).gsub("\u2028", '\\u2028').gsub("\u2029", '\\u2029')});")
      end

      # The cabinet whose grooves are listed: a OneClick frame or its groove group.
      def target
        selection = Sketchup.active_model.selection
        return nil unless selection.length == 1
        entity = selection.first
        entity = OcMarks.overlay_of_groove(entity) || entity if OcMarks.groove?(entity) # a groove inside a board
        if OcMarks.overlay?(entity)
          frame = OcMarks.frame_of(entity)
          frame && { kind: :oc, frame: frame, overlay: entity, name: entity.name }
        elsif OcMarks.host?(entity)
          fallback = OcMarks.frame?(entity) ? 'Tủ OneClick' : 'Tấm vẽ tay'
          { kind: :oc, frame: entity, overlay: OcMarks.overlay_for(entity), name: entity.name.to_s.empty? ? fallback : entity.name }
        end
      end

      def target_marks(t)
        return [[], {}] unless t
        boxes = OcMarks.panels(t[:frame])
        sizes = boxes.to_h { |p| [p[:id], p[:size]] }
        list = t[:overlay] ? OcMarks.marks(t[:overlay]) : []
        list = list.map { |m| (ends = groove_ends(m, sizes[m['part']])) ? m.merge('_ends' => ends) : m }
        [list, boxes.to_h { |p| [p[:id], p[:name]] }]
      end

      # A groove's two "chừa đầu" (the margins along the board) for the table;
      # "_ends" is left out again when the list is saved (Marks.normalize).
      def groove_ends(m, size)
        return nil unless size && m.fetch('kind', 'groove') == 'groove' && !m['wire_of'] && m['edge'].is_a?(Array)
        along = [0, 1, 2] - [Marks.thickness_axis(size), m['edge'][0]]
        along.size == 1 ? Marks::END_KEYS[along.first] : nil
      end

      # Selection changes come in bursts: refresh the box once, a moment later.
      def refresh_soon
        return if @refresh_pending || !(@dialog && @dialog.visible?)
        @refresh_pending = true
        UI.start_timer(0.2, false) do
          @refresh_pending = false
          refresh
        end
      end

      def refresh(message = nil, ok = true)
        return unless @dialog && @dialog.visible?
        t = target
        marks, names = target_marks(t)
        data = { templates: store.all, kind: kind, current: current['id'], direction: GrooveTool.direction, drag: GrooveTool.drag?,
                 target: t && { kind: t[:kind], name: t[:name] }, marks: marks, part_names: names, message: message, ok: ok }
        # What never changes (cut types, sample outlines — about 50 KB) goes
        # once per opened box; every later refresh is a few KB.
        unless @static_sent
          data.merge!(cuts: Marks::CUTS, hole_cuts: Marks::HOLE_CUTS, profile_types: Profiles::PROFILE_TYPES,
                      element_types: Profiles::ELEMENT_TYPES, samples: Profiles::SAMPLES, art: Art.names.to_h { |n| [n, Art.outline(n)] })
          @static_sent = true
        end
        send_ui('load', data)
      rescue StandardError => error
        @static_sent = false
        send_ui('load', { templates: [], kind: kind, current: nil, cuts: Marks::CUTS, hole_cuts: Marks::HOLE_CUTS, target: nil, marks: [],
                          part_names: {}, message: error.message, ok: false })
      end

      def save_marks(list)
        t = target
        raise ArgumentError, 'Chọn một tủ OneClick.' unless t
        raise ArgumentError, 'Tủ OneClick này chưa có rãnh.' unless t[:overlay]
        OcMarks.update(t[:overlay], list)
      end

      # Start the chosen template right away: a tool for grooves, holes and
      # custom grooves; a door style goes onto the selected doors, else a tool
      # to click doors with.
      def use(of = kind)
        model = Sketchup.active_model
        template = current(of)
        if of == 'door'
          begin
            n = OcMarks.apply_door(model, template)
            return "Đã áp dụng #{template['name']} cho #{n} cánh."
          rescue ArgumentError
            nil # nothing selected: click the doors with the tool
          end
        end
        model.select_tool(GrooveTool.new(of))
        focus_model
        "Đang dùng #{NAMES[of]}: #{template['name']} — #{of == 'door' ? 'bấm vào các cánh để áp dụng' : 'rê lên mặt tấm và bấm'}."
      end

      # Saves a template; a door template also updates the selected doors
      # styled with it (only those), so they match what the box shows.
      def save_template(data)
        template = store.save(data)
        self.current_id = template['id'] # also marks the change for a tool in use
        return 'Đã lưu mẫu.' unless template['kind'] == 'door'
        n = OcMarks.sync_door_template(Sketchup.active_model, template)
        n.positive? ? "Đã lưu mẫu — đã cập nhật #{n} cánh đang chọn." : 'Đã lưu mẫu.'
      end

      def reset_doors
        n = OcMarks.reset_doors(Sketchup.active_model)
        return 'Các cánh đang chọn đã là cánh liền — không có gì để khôi phục.' if n.zero?
        "Đã khôi phục #{n} cánh về như ban đầu (bỏ biên dạng, lấp lỗ kính)."
      end

      # Keys (Tab, ← →, typed distances) must go to the tool, not to this box:
      # the SketchUp window gets the focus back once the box has shown.
      def focus_model
        return unless Sketchup.respond_to?(:focus)
        UI.start_timer(0.25, false) do
          begin
            Sketchup.focus
          rescue StandardError
            nil
          end
        end
      end

      def guard(message = nil)
        yield
        refresh(message)
      rescue StandardError => error
        refresh(error.message, false)
      end

      # Like guard, the message being what the block returns: the box gets one
      # answer (an error is never followed by "Đã lưu mẫu.").
      def answer
        message = yield
        refresh(message)
      rescue StandardError => error
        refresh(error.message, false)
      end

      def show(of = kind)
        self.kind = of
        if @dialog && @dialog.visible?
          @dialog.bring_to_front
          refresh
          return
        end
        @dialog = UI::HtmlDialog.new(dialog_title: 'HP Rãnh / Lỗ nhanh — Cài đặt', preferences_key: 'HP_GrooveTemplates', scrollable: true,
                                     resizable: true, width: 1000, height: 700, min_width: 620, min_height: 440, style: UI::HtmlDialog::STYLE_DIALOG)
        @dialog.set_file(File.join(__dir__, 'groove_dialog.html'))
        @static_sent = false
        @dialog.add_action_callback('ready') do |_c|
          @static_sent = false # the page was (re)loaded
          refresh
        end
        @dialog.add_action_callback('select') do |_c, id|
          answer do
            self.current_id = id
            use(kind)
          end
        end
        @dialog.add_action_callback('tab') { |_c, value| guard { self.kind = value } }
        # Hướng rãnh khi vẽ (Rãnh nhanh): Tự động / Ngang / Dọc, also for a tool in use.
        @dialog.add_action_callback('set_direction') do |_c, value|
          guard("Hướng rãnh: #{GrooveTool::DIRECTION_NAMES[GrooveTool::DIRECTIONS.include?(value) ? value : nil]}.") do
            GrooveTool.direction = value
            view = Sketchup.active_model.active_view
            tool = GrooveTool.active
            tool ? tool.set_direction(GrooveTool.direction, view) : view.invalidate
          end
        end
        # Cách vẽ (Rãnh nhanh): kéo rãnh từ điểm đầu đến điểm cuối, or one click.
        @dialog.add_action_callback('set_drag') do |_c, value|
          on = value.to_s == 'keo'
          guard(on ? 'Kéo rãnh: bấm điểm đầu rồi điểm cuối trên mặt tấm.' : 'Rãnh hết chiều dài tấm: bấm 1 lần.') do
            tool = GrooveTool.active
            tool ? tool.set_drag(on, Sketchup.active_model.active_view) : GrooveTool.drag = on
          end
        end
        @dialog.add_action_callback('save') { |_c, json| answer { save_template(JSON.parse(json)) } }
        # "Áp dụng" / "Vẽ" with the values on screen: saved first, then used.
        @dialog.add_action_callback('use_now') do |_c, json|
          answer do
            save_template(JSON.parse(json))
            use(kind)
          end
        end
        @dialog.add_action_callback('reset_doors') { |_c| answer { reset_doors } }
        # New template: from the values on screen (or the defaults), with a
        # free name; it becomes the selected one.
        @dialog.add_action_callback('add') do |_c, json|
          guard('Đã tạo mẫu mới — đặt tên rồi bấm Enter.') do
            base = json.to_s.empty? ? NEW_TEMPLATE[kind].dup : JSON.parse(json)
            self.current_id = store.save(base.merge('id' => nil, 'default' => false, 'name' => store.free_name(base['name'])))['id']
          end
        end
        @dialog.add_action_callback('duplicate') { |_c, id| guard { self.current_id = store.duplicate(id)['id'] } }
        @dialog.add_action_callback('delete') do |_c, id|
          guard('Đã xóa mẫu.') do
            store.delete(id) if UI.messagebox('Xóa mẫu này?', MB_YESNO) == IDYES
            changed!
          end
        end
        @dialog.add_action_callback('use_tool') { |_c| answer { use(kind) } }
        @dialog.add_action_callback('save_marks') { |_c, json| guard('Đã cập nhật rãnh.') { save_marks(JSON.parse(json)) } }
        @selection = Sketchup.active_model.selection
        @watch = SelectionWatch.new
        @selection.add_observer(@watch)
        @dialog.set_on_closed do
          @selection.remove_observer(@watch) if @selection && @watch
          @dialog = nil
        end
        @dialog.show
      end
    end
  end
end
