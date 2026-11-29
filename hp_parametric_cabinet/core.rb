# encoding: UTF-8
require 'sketchup.rb'
require 'json'

module HP
  module ParametricCabinet
    # Attribute dictionary of the HP groove groups (same name as before 1.0, so
    # grooves made with HP Tủ Tham Số 0.9.x keep working).
    DICT = 'HP_ParametricCabinet'.freeze
  end
end

require_relative 'marks'
require_relative 'groove_templates'
require_relative 'oc_marks'
require_relative 'tools'
require_relative 'groove_ui'

module HP
  module ParametricCabinet
    # One ModelObserver per model. After any committed operation (OneClick's
    # too) it checks, read-only, whether a OneClick cabinet with HP grooves
    # changed; only then are its grooves redrawn, one tick later. Callbacks
    # never raise into SketchUp and never write into OneClick objects.
    class CommitWatch < Sketchup::ModelObserver
      def onTransactionCommit(model, *_)
        ParametricCabinet.committed(model)
      rescue StandardError
        nil
      end

      # Leaving a group / OneClick cabinet that was open for editing.
      def onActivePathChanged(model, *_)
        ParametricCabinet.path_changed(model)
      rescue StandardError
        nil
      end
    end

    class AppWatch < Sketchup::AppObserver
      def onNewModel(model, *_); ParametricCabinet.watch_model(model); rescue StandardError; nil; end
      def onOpenModel(model, *_); ParametricCabinet.watch_model(model); rescue StandardError; nil; end
      def expectsStartupModelNotifications; true; end
    end

    module_function

    def install_observers
      return if @observers_installed
      @observers_installed = true
      Sketchup.add_observer(AppWatch.new)
      watch_model(Sketchup.active_model) if Sketchup.active_model
    end

    def watch_model(model)
      @watched_models ||= []
      return if model.nil? || @watched_models.include?(model)
      @watched_models << model
      model.add_observer(@commit_watch ||= CommitWatch.new)
      OcMarks.scan(model)
    end

    # Wait this long after the last committed operation before looking at the
    # OneClick cabinets: OneClick commits many operations in a row; they are
    # handled as one, after OneClick has finished, never in between.
    SETTLE = 0.4

    # Called for every committed operation in the model (any plugin). Does no
    # work here: it only (re)arms one short timer.
    def committed(model)
      return if @building || model != Sketchup.active_model
      return if (OcMarks.instance_variable_get(:@overlays) || []).empty? # no HP grooves: nothing to follow
      @dirty_at = Time.now
      return if @pending
      @pending = true
      UI.start_timer(SETTLE, false) { settle(model) }
    end

    # The user is working inside a OneClick cabinet, a board or a groove group
    # (opened to pick a line…): nothing is read or redrawn until they leave
    # it, so a groove never moves while it is being picked or edited.
    def editing?(model)
      path = model.respond_to?(:active_path) ? Array(model.active_path) : []
      path.any? { |e| OcMarks.host?(e) || OcMarks.overlay?(e) || OcMarks.groove?(e) }
    end

    def path_changed(model)
      return unless @deferred && model == Sketchup.active_model && !editing?(model)
      @deferred = false
      committed(model)
    end

    def settle(model)
      # More operations came meanwhile (OneClick still working): wait again.
      if Time.now - @dirty_at < SETTLE * 0.9
        UI.start_timer(SETTLE, false) { settle(model) }
        return
      end
      @pending = false
      return if model != Sketchup.active_model
      if editing?(model)
        @deferred = true # checked again when the user leaves the group
        return
      end
      stale = OcMarks.stale(model)
      # A groove group or a cabinet was exploded / deleted: grooves still
      # drawn in the boards are taken back.
      if OcMarks.recovery_due?
        @building = true
        begin
          OcMarks.recover_all(model)
        ensure
          @building = false
        end
        stale = OcMarks.stale(model)
      end
      return if stale.empty?
      begin
        @building = true
        OcMarks.follow(stale.select(&:valid?))
      rescue StandardError => error
        puts "HP Rãnh Nhanh: không vẽ lại được rãnh trên tủ OneClick — #{error.message}"
      ensure
        @building = false
      end
      GrooveUI.refresh
    rescue StandardError => error
      @pending = false
      puts "HP Rãnh Nhanh: #{error.message}"
    end

    # Read-only report of the selected OneClick cabinet: every level, which
    # objects are taken as boards. Written to HP_Tu_Tham_So/kiem_tra_oneclick.txt
    # so it can be sent for support.
    def inspect_selection
      model = Sketchup.active_model
      frame = model.selection.find { |e| OcMarks.frame?(e) }
      return UI.messagebox('Chọn một tủ OneClick (cả khung tủ) rồi chạy lại.') unless frame
      lines = []
      walk = lambda do |entity, depth|
        info = %w[comp_type sheet_type sheet_id].map { |k| (v = OcMarks.fuji(entity, k)) ? "#{k}=#{v}" : nil }.compact
        flat = OcMarks.invertible?(entity.transformation) ? '' : ' [thu về 0 — bỏ qua]'
        lines << "#{'  ' * depth}#{entity.class.name.split('::').last} \"#{entity.name}\" #{info.join(' ')}" \
                 "#{entity.hidden? ? ' [ẩn]' : ''}#{flat} layer=#{entity.layer.name}"
        return if depth > 10
        entity.definition.entities.each { |c| walk.call(c, depth + 1) if OcMarks.instance?(c) }
      end
      walk.call(frame, 0)
      boards = OcMarks.panels(frame)
      lines << '' << "Tấm nhận được: #{boards.size}"
      boards.each { |b| lines << "  #{b[:id]}  #{b[:name]}  #{b[:size].map { |v| v.round(1) }.join(' × ')} mm" }
      path = File.join(Dir.home, 'HP_Tu_Tham_So', 'kiem_tra_oneclick.txt')
      Dir.mkdir(File.dirname(path)) unless Dir.exist?(File.dirname(path))
      File.write(path, lines.join("\n"), encoding: 'UTF-8')
      UI.messagebox("Tủ OneClick: nhận được #{boards.size} tấm.\nĐã ghi chi tiết vào:\n#{path}\n\nNếu thiếu đợt/vách, gửi tệp này để kiểm tra.")
    rescue StandardError => error
      UI.messagebox("Không kiểm tra được: #{error.message}")
    end

    def reset_selected_doors
      message = GrooveUI.reset_doors
      GrooveUI.refresh(message)
      Sketchup.status_text = message
    rescue StandardError => error
      UI.messagebox(error.message)
    end

    def start_tool(kind = 'groove')
      GrooveUI.show(kind) # settings box like OneClick > Liên kết khác / Lỗ tùy biến
      message = GrooveUI.use(kind) # door styles go straight onto the selected doors
      GrooveUI.refresh(message)
    rescue StandardError => error
      UI.messagebox(error.message)
    end

    install_observers

    unless file_loaded?(__FILE__)
      command = UI::Command.new('HP: Rãnh nhanh') { start_tool }
      command.tooltip = 'HP: Rãnh nhanh'
      command.status_bar_text = GrooveTool::HINT
      command.small_icon = File.join(__dir__, 'tool_groove.svg')
      command.large_icon = File.join(__dir__, 'tool_groove.svg')
      hole_command = UI::Command.new('HP: Lỗ nhanh') { start_tool('hole') }
      hole_command.tooltip = 'HP: Lỗ nhanh'
      hole_command.status_bar_text = GrooveTool::HOLE_HINT
      hole_command.small_icon = File.join(__dir__, 'tool_hole.svg')
      hole_command.large_icon = File.join(__dir__, 'tool_hole.svg')
      shape_command = UI::Command.new('HP: Rãnh tùy chỉnh') { start_tool('shape') }
      shape_command.tooltip = 'HP: Rãnh tùy chỉnh'
      shape_command.status_bar_text = GrooveTool::SHAPE_HINT
      shape_command.small_icon = File.join(__dir__, 'tool_shape.svg')
      shape_command.large_icon = File.join(__dir__, 'tool_shape.svg')
      door_command = UI::Command.new('HP: Cánh biên dạng') { start_tool('door') }
      door_command.tooltip = 'HP: Cánh biên dạng'
      door_command.status_bar_text = GrooveTool::DOOR_HINT
      door_command.small_icon = File.join(__dir__, 'tool_door_style.svg')
      door_command.large_icon = File.join(__dir__, 'tool_door_style.svg')
      menu = UI.menu('Extensions').add_submenu('HP Rãnh Nhanh')
      menu.add_item(command)
      menu.add_item(hole_command)
      menu.add_item(shape_command)
      menu.add_item(door_command)
      menu.add_item('Cài đặt mẫu rãnh / lỗ / cánh') { GrooveUI.show }
      menu.add_item('Khôi phục cánh đang chọn về ban đầu') { reset_selected_doors }
      menu.add_item('Kiểm tra tủ OneClick đang chọn') { inspect_selection }
      UI.add_context_menu_handler do |context_menu|
        # Cheap check only (a right-click must stay instant): a cabinet that
        # has door styles, or a board picked inside an open cabinet.
        model = Sketchup.active_model
        doors = begin
          open = Array(model.active_path).any? { |e| OcMarks.frame?(e) }
          model.selection.any? do |e|
            if OcMarks.frame?(e)
              (o = OcMarks.overlay_for(e)) && OcMarks.marks(o).any? { |m| m['kind'] == 'door' }
            else
              open && OcMarks.instance?(e) && OcMarks.fuji(e, 'sheet_type')
            end
          end
        rescue StandardError
          false
        end
        context_menu.add_item('HP: Khôi phục cánh về ban đầu') { reset_selected_doors } if doors
        grooves = Sketchup.active_model.selection.select { |e| OcMarks.groove?(e) }
        unless grooves.empty?
          context_menu.add_item("HP: Xóa rãnh/lỗ đã chọn (#{grooves.size})") do
            begin
              OcMarks.delete_grooves(grooves)
              GrooveUI.refresh
            rescue StandardError => error
              UI.messagebox(error.message)
            end
          end
        end
      end
      toolbar = UI::Toolbar.new('HP Rãnh Nhanh')
      toolbar.add_item(command)
      toolbar.add_item(hole_command)
      toolbar.add_item(shape_command)
      toolbar.add_item(door_command)
      toolbar.restore
      @toolbar = toolbar
      file_loaded(__FILE__)
    end
  end
end
