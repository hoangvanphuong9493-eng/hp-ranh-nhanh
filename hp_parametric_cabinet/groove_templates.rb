# encoding: UTF-8
require 'json'
require 'fileutils'
require 'securerandom'
require 'digest'
require_relative 'marks'
module HP
  module ParametricCabinet
    # Templates of the "Rãnh nhanh" and "Lỗ nhanh" tools, like OneClick
    # Setting > Liên kết khác ('kind' groove or hole).
    # Kept in the user folder (HP_Tu_Tham_So/ranh_mau.json), outside the plugin,
    # so they survive updates. Written atomically; a damaged file is reported,
    # never silently reset.
    class GrooveTemplates
      MAX = 100
      SEED = [
        { 'name' => 'RÃNH LED', 'default' => true, 'tool' => 'T2', 'cut' => 'Phay hốc',
          'cutter' => 5, 'depth' => 7, 'passes' => 1, 'width' => 0 },
        { 'name' => 'RÃNH LED + SOI DÂY', 'tool' => 'T2', 'cut' => 'Phay hốc', 'cutter' => 5, 'depth' => 7, 'passes' => 1, 'width' => 0,
          'wire' => true, 'wire_name' => 'SOI DÂY', 'wire_width' => 5.3, 'wire_depth' => 5.3 },
        { 'name' => 'RÃNH TÙY CHỈNH', 'tool' => 'T2', 'cut' => 'Phay hốc',
          'cutter' => 5, 'depth' => 8, 'passes' => 1, 'width' => 10 }
      ].freeze
      # Like OneClick "Lỗ tùy biến": Tên, Số lượng, Đường kính, Số dao, Độ sâu
      # cắt, Số lần xuống dao, Kiểu đường cắt.
      HOLE_SEED = [
        { 'kind' => 'hole', 'name' => 'D60', 'default' => true, 'count' => 1, 'pitch' => 32, 'diameter' => 60, 'tool' => '2',
          'depth' => 17.7, 'passes' => 1, 'cut' => 'Đường cắt trong' }
      ].freeze
      # Rãnh tùy chỉnh: outlines (with samples) and the groove machining values.
      SHAPE_SEED = [
        { 'kind' => 'shape', 'name' => 'TAY NẮM ÂM 160×40', 'default' => true, 'tool' => 'T2', 'cut' => 'Phay hốc', 'cutter' => 5,
          'depth' => 12, 'passes' => 2, 'profiles' => Profiles::SAMPLES['Tay nắm âm 160×40'] },
        { 'kind' => 'shape', 'name' => 'LỤC GIÁC + TAM GIÁC + OVAL', 'tool' => 'T2', 'cut' => 'Phay hốc', 'cutter' => 5,
          'depth' => 5, 'passes' => 1, 'profiles' => Profiles::SAMPLES['Lục giác + tam giác + oval (như ảnh)'] }
      ].freeze
      # Cánh biên dạng: door face styles, measured from the door edges.
      DOOR_SEED = [
        { 'kind' => 'door', 'name' => 'CÁNH SOI KHUNG', 'default' => true, 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6,
          'depth' => 3, 'passes' => 1, 'elements' => [{ 'type' => 'frame', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KHUNG BO GÓC', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'frame', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 25 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KHUNG CHÉO', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'frame', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60 },
                         { 'type' => 'cross', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60 }] },
        { 'kind' => 'door', 'name' => 'CÁNH VÒM', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'arch', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'rise' => 80 }] },
        { 'kind' => 'door', 'name' => 'CÁNH VÒM VAI', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'cathedral', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'rise' => 90, 'span' => 0, 'layer' => 'VBIT IN', 'depth' => 5 }] },
        { 'kind' => 'door', 'name' => 'CÁNH SOI NGANG', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'lines', 'dir' => 'h', 'count' => 6, 'left' => 40, 'right' => 40, 'top' => 80, 'bottom' => 80 }] },
        { 'kind' => 'door', 'name' => 'CÁNH SOI DỌC', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'lines', 'dir' => 'v', 'count' => 5, 'left' => 60, 'right' => 60, 'top' => 40, 'bottom' => 40 }] },
        { 'kind' => 'door', 'name' => 'CÁNH HUỲNH M1', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'frame', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'layer' => 'VBIT ON', 'depth' => 5 },
                         { 'type' => 'frame', 'left' => 75, 'right' => 75, 'top' => 75, 'bottom' => 75, 'layer' => 'HUỲNH ỔN', 'depth' => 3 }] },
        { 'kind' => 'door', 'name' => 'CÁNH HUỲNH M3', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'cathedral', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'rise' => 70, 'layer' => 'VBIT ON', 'depth' => 5 },
                         { 'type' => 'cathedral', 'left' => 75, 'right' => 75, 'top' => 75, 'bottom' => 75, 'rise' => 70, 'layer' => 'HUỲNH ỔN', 'depth' => 3 }] },
        { 'kind' => 'door', 'name' => 'CÁNH NAN CHỚP', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'frame', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'layer' => 'VBIT ON', 'depth' => 5 },
                         { 'type' => 'louver', 'left' => 85, 'right' => 85, 'top' => 85, 'bottom' => 85, 'count' => 14, 'slot' => 12,
                           'layer' => 'NAN CHỚP', 'cut' => 'Phay hốc', 'depth' => 8, 'passes' => 2 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KÍNH', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 0,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KÍNH BO GÓC', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 40,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KÍNH VÒM', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'top_shape' => 'arch', 'rise' => 0,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KÍNH BO 2 GÓC CHÉO', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'r' => 0, 'r_tr' => 60, 'r_bl' => 60,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CÁNH KÍNH HÈM VUÔNG', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 40,
                           'hem' => true, 'hem_mode' => 'square', 'hem_width' => 10, 'hem_depth' => 8 }] }
      ].freeze
      # Built-in door styles of earlier versions that duplicated others: an
      # unchanged copy in the user's list is dropped (a changed one is kept).
      RETIRED_DOOR = [
        { 'kind' => 'door', 'name' => 'CÁNH 2 KHUNG', 'tool' => 'T2', 'cut' => 'Phay theo đường', 'cutter' => 6, 'depth' => 3, 'passes' => 1,
          'elements' => [{ 'type' => 'frame', 'left' => 50, 'right' => 50, 'top' => 50, 'bottom' => 50 },
                         { 'type' => 'frame', 'left' => 80, 'right' => 80, 'top' => 80, 'bottom' => 80 }] },
        { 'kind' => 'door', 'name' => 'CỬA KÍNH BO GÓC', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 40,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CỬA KÍNH VÒM', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'top_shape' => 'arch', 'rise' => 0,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CỬA KÍNH BO 2 GÓC CHÉO', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 60, 'right' => 60, 'top' => 60, 'bottom' => 60, 'r' => 0, 'r_tr' => 60, 'r_bl' => 60,
                           'hem' => true, 'hem_mode' => 'offset', 'hem_width' => 10, 'hem_depth' => 8 }] },
        { 'kind' => 'door', 'name' => 'CỬA KÍNH HÈM VUÔNG', 'tool' => 'T2', 'cut' => 'Phay biên trong', 'cutter' => 6, 'depth' => 18, 'passes' => 2,
          'elements' => [{ 'type' => 'glass', 'left' => 70, 'right' => 70, 'top' => 70, 'bottom' => 70, 'r' => 40,
                           'hem' => true, 'hem_mode' => 'square', 'hem_width' => 10, 'hem_depth' => 8 }] }
      ].freeze
      KINDS = %w[groove hole shape door].freeze
      SEEDS = { 'groove' => SEED, 'hole' => HOLE_SEED, 'shape' => SHAPE_SEED, 'door' => DOOR_SEED }.freeze
      attr_reader :path

      def initialize(path)
        @path = path
      end

      def self.number(t, key, min, max, fallback = 0)
        value = Float(t.fetch(key, fallback)) rescue (raise ArgumentError, "#{key}: cần nhập số.")
        raise ArgumentError, "#{key}: ngoài khoảng #{min}–#{max}." unless value.finite? && value.between?(min, max)
        value
      end

      def self.validate(t)
        raise ArgumentError, 'Mẫu rãnh không hợp lệ.' unless t.is_a?(Hash)
        name = t['name'].to_s.strip
        raise ArgumentError, 'Tên mẫu: 1–60 ký tự.' if name.empty? || name.length > 60
        tool = t['tool'].to_s.strip
        raise ArgumentError, 'Tên dao / số dao: 1–60 ký tự.' if tool.empty? || tool.length > 60
        return validate_hole(t, name, tool) if t['kind'] == 'hole'
        raise ArgumentError, 'Kiểu đường cắt không hợp lệ.' unless Marks::CUTS.include?(t['cut'])
        return validate_outline(t, name, tool) if %w[shape door].include?(t['kind'])
        # 0.9.2: grooves only (Rãnh nhanh); the other quick kinds were removed.
        out = { 'id' => id_of(t), 'kind' => 'groove', 'name' => name,
                'default' => t['default'] == true, 'kinds' => { 'groove' => true }, 'cost' => t['cost'] == true, 'tool' => tool, 'cut' => t['cut'] }
        # Rãnh nhanh + đường soi dây (LED): width ("cao") 5.3 mm, own depth.
        out['wire'] = t['wire'] == true
        out['wire_name'] = t['wire_name'].to_s.strip.empty? ? 'SOI DÂY' : t['wire_name'].to_s.strip[0, 60]
        out['wire_width'] = number(t, 'wire_width', 0.5, 100, 5.3)
        out['wire_depth'] = number(t, 'wire_depth', 0.1, 100, 5.3)
        # 1.5.2: on the hồi left / right of the LED groove, or on the same board;
        # 1.5.7: auto (the side nearer to the click) by default.
        out['wire_side'] = Marks::WIRE_SIDES.include?(t['wire_side']) ? t['wire_side'] : 'auto'
        legacy = t.fetch('margin', 0)
        limits = { 'cutter' => [0.5, 100], 'depth' => [0.1, 100], 'passes' => [1, 20], 'width' => [0, 500] }
        limits = limits.merge(Marks::MARGINS.to_h { |key| [key, Marks::MARGIN_RANGE] })
        limits.each do |key, (min, max)|
          value = Float(t.fetch(key, Marks::MARGINS.include?(key) ? legacy : 0)) rescue (raise ArgumentError, "#{key}: cần nhập số.")
          raise ArgumentError, "#{key}: ngoài khoảng #{min}–#{max}." unless value.finite? && value.between?(min, max)
          out[key] = key == 'passes' ? value.to_i : value
        end
        out
      end

      def self.id_of(t)
        t['id'].to_s.match?(/\Atpl_[0-9a-f-]{36}\z/) ? t['id'] : "tpl_#{SecureRandom.uuid}"
      end

      def self.validate_outline(t, name, tool)
        out = { 'id' => id_of(t), 'kind' => t['kind'], 'name' => name, 'default' => t['default'] == true, 'cost' => t['cost'] == true,
                'tool' => tool, 'cut' => t['cut'], 'cutter' => number(t, 'cutter', 0.5, 100, 5), 'depth' => number(t, 'depth', 0.1, 100),
                'passes' => number(t, 'passes', 1, 20, 1).to_i, 'width' => 0 }
        return out.merge('profiles' => Profiles.clean_profiles(t['profiles'])) if t['kind'] == 'shape'
        out.merge('elements' => Profiles.fill_machining(Profiles.clean_elements(t['elements']), out))
      end

      def self.validate_hole(t, name, tool)
        raise ArgumentError, 'Kiểu đường cắt không hợp lệ.' unless Marks::HOLE_CUTS.include?(t['cut'])
        diameter = number(t, 'diameter', 0.5, 500)
        { 'id' => id_of(t), 'kind' => 'hole', 'name' => name, 'default' => t['default'] == true, 'cost' => t['cost'] == true,
          'tool' => tool, 'cut' => t['cut'], 'count' => number(t, 'count', 1, 50, 1).to_i, 'pitch' => number(t, 'pitch', 0, 5000, 32),
          'diameter' => diameter, 'cutter' => [diameter, 100].min, 'depth' => number(t, 'depth', 0.1, 100),
          'passes' => number(t, 'passes', 1, 20, 1).to_i, 'width' => 0 }
      end

      # Read from disk only when the file changed.
      def all
        stamp = File.exist?(path) ? [File.mtime(path), File.size(path)] : nil
        @cache = nil unless @cache && @cache[0] == stamp
        @cache ||= [stamp, read_all]
        @cache[1].map { |t| Marshal.load(Marshal.dump(t)) }
      end

      def read_all
        return SEEDS.values.flatten.map { |t| self.class.validate(t.merge('id' => "tpl_#{seed_uuid(t['name'])}")) } unless File.exist?(path)
        data = JSON.parse(File.read(path, encoding: 'UTF-8'))
        raise ArgumentError, 'Tệp mẫu rãnh không đúng định dạng.' unless data.is_a?(Hash) && data['format'] == 'HP_GrooveTemplates' && data['templates'].is_a?(Array)
        # Old hole-only templates (LỖ, 0.9.0–0.9.1, cut "Khoan") were dropped in
        # 0.9.2 and are still left out; hole templates now carry kind "hole".
        list = data['templates'].reject { |t| t.is_a?(Hash) && t['kind'] != 'hole' && t['kinds'].is_a?(Hash) && !t['kinds']['groove'] && t['kinds']['hole'] }
        list = list.first(MAX).map { |t| self.class.validate(t) }
        # 1.4.0 glass doors (a cut line + a rebate rectangle, no real hole) of
        # the built-in names become the 1.5.1 "Ô kính" (real hole, rebate band).
        # A copy of a retired built-in is dropped while its shape is still the
        # retired one or the same as a built-in of today (layers, tools or
        # depths changed do not make it different).
        shape = ->(t) { t['elements'].map { |e| Profiles.significant(e) } }
        known = (RETIRED_DOOR + DOOR_SEED).filter_map { |r| (shape.call(self.class.validate(r)) rescue nil) }
        list = list.reject { |t| t['kind'] == 'door' && RETIRED_DOOR.any? { |r| r['name'] == t['name'] } && known.include?(shape.call(t)) }
        list = list.map do |t|
          seed = DOOR_SEED.find { |x| x['name'] == t['name'] }
          old = t['kind'] == 'door' && seed && seed['elements'].first['type'] == 'glass' && t['elements'].map { |e| e['layer'] } == ['CẮT KÍNH', 'HÈM KÍNH']
          old ? self.class.validate(seed.merge('id' => t['id'], 'default' => t['default'])) : t
        end
        # Built-in templates added by a newer version show up once (the file
        # remembers which were offered, so a deleted one does not come back).
        seeded = Array(data['seeded'])
        SEEDS.each do |kind, seed|
          had = list.any? { |t| t['kind'] == kind }
          seed.each do |t|
            next if seeded.include?(t['name']) || list.any? { |x| x['name'] == t['name'] }
            list << self.class.validate(t.merge('id' => "tpl_#{seed_uuid(t['name'])}", 'default' => had ? false : t['default']))
          end
          own = list.select { |t| t['kind'] == kind }
          own.first['default'] = true if own.none? { |t| t['default'] }
        end
        list
      end

      def default(kind = 'groove')
        list = all.select { |t| t['kind'] == kind }
        list.find { |t| t['default'] } || list.first
      end

      def find(id)
        all.find { |t| t['id'] == id } || (raise ArgumentError, 'Mẫu rãnh không còn; mở lại hộp thông số.')
      end

      # Insert or replace one template; "Mặc định" is exclusive (per kind).
      def save(template)
        t = self.class.validate(template)
        write do |list|
          raise ArgumentError, "Tối đa #{MAX} mẫu." if list.size >= MAX && list.none? { |x| x['id'] == t['id'] }
          list.each { |x| x['default'] = false if x['kind'] == t['kind'] } if t['default']
          index = list.index { |x| x['id'] == t['id'] }
          index ? list[index] = t : list << t
        end
        t
      end

      # "MẪU MỚI", "MẪU MỚI 2"… (a name not used yet).
      def free_name(name)
        base = name.to_s.strip.sub(/\s+\d+\z/, '')
        base = 'MẪU MỚI' if base.empty?
        base = base[0, 54]
        names = all.map { |t| t['name'] }
        return base unless names.include?(base)
        (2..MAX + 1).map { |i| "#{base} #{i}" }.find { |n| !names.include?(n) }
      end

      def duplicate(id)
        source = find(id)
        save(source.merge('id' => nil, 'name' => "#{source['name'][0, 54]} (bản sao)", 'default' => false))
      end

      def delete(id)
        write do |list|
          gone = list.find { |x| x['id'] == id }
          next unless gone
          same = list.select { |x| x['kind'] == gone['kind'] }
          raise ArgumentError, 'Phải còn ít nhất một mẫu loại này.' if same.size <= 1
          list.delete(gone)
          rest = list.select { |x| x['kind'] == gone['kind'] }
          rest.first['default'] = true if rest.none? { |x| x['default'] }
        end
      end

      private

      def seed_uuid(name)
        hex = Digest::SHA1.hexdigest(name)[0, 32]
        "#{hex[0, 8]}-#{hex[8, 4]}-#{hex[12, 4]}-#{hex[16, 4]}-#{hex[20, 12]}"
      end

      def write
        list = all
        yield list
        list = list.map { |t| self.class.validate(t) }
        FileUtils.mkdir_p(File.dirname(path))
        temporary = "#{path}.#{SecureRandom.uuid}.tmp"
        begin
          File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.write(JSON.pretty_generate('format' => 'HP_GrooveTemplates', 'version' => 1, 'templates' => list,
                                            'seeded' => SEEDS.values.flatten.map { |t| t['name'] }))
          end
          File.rename(temporary, path)
          @cache = nil
        ensure
          File.delete(temporary) if File.exist?(temporary)
        end
      end
    end
  end
end
