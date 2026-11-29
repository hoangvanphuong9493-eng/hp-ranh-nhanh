# encoding: UTF-8
require_relative 'art'
module HP
  module ParametricCabinet
    # Outlines of "Rãnh tùy chỉnh" (shapes placed at a point) and of the door
    # styles of "Cánh biên dạng" (paths laid out from the door edges), in the
    # 2D coordinates of a board face (u, v in mm). Pure Ruby.
    module Profiles
      PROFILE_TYPES = { 'rect' => 'Chữ nhật', 'slot' => 'Oval (rãnh dài)', 'circle' => 'Tròn', 'polygon' => 'Đa giác', 'art' => 'Hình mẫu' }.freeze
      ELEMENT_TYPES = { 'glass' => 'Ô kính (khoét thủng + hèm)', 'frame' => 'Khung', 'arch' => 'Khung vòm', 'cathedral' => 'Khung vai vòm', 'lines' => 'Đường soi',
                        'louver' => 'Nan chớp', 'cross' => 'Chéo' }.freeze
      # Machining of one door element (empty = the template's value); the
      # layer is "HP " + its name.
      ELEMENT_TEXT = %w[layer tool cut].freeze
      ELEMENT_MACHINING = { 'depth' => [0.1, 100], 'passes' => [1, 20], 'cutter' => [0.5, 100] }.freeze
      # Ô kính: corner radii of its own (empty = "Bo góc"), a square or arched
      # top, the cut through (thickness + "cắt sâu thêm") and the glass rebate
      # (hèm kính) — offset from the opening shape, or a square around it.
      GLASS_CORNERS = %w[r_tl r_tr r_bl r_br].freeze
      HEM_TEXT = %w[hem_layer hem_tool hem_cut].freeze
      HEM_NUMBERS = { 'hem_width' => [0.5, 300, 10], 'hem_depth' => [0.1, 100, 8], 'extra' => [0, 5, 0.3] }.freeze
      HEM_OPTIONAL = { 'hem_cutter' => [0.5, 100], 'hem_passes' => [1, 20] }.freeze
      PROFILE_NUMBERS = { 'w' => [1, 3000, 100], 'h' => [1, 3000, 40], 'r' => [0, 1500, 0], 'n' => [3, 24, 6],
                          'dx' => [-3000, 3000, 0], 'dy' => [-3000, 3000, 0], 'angle' => [-360, 360, 0] }.freeze
      ELEMENT_NUMBERS = { 'left' => [0, 3000, 60], 'right' => [0, 3000, 60], 'top' => [0, 3000, 60], 'bottom' => [0, 3000, 60],
                          'r' => [0, 1500, 0], 'rise' => [0, 3000, 80], 'count' => [1, 200, 3], 'span' => [0, 3000, 0],
                          'slot' => [1, 500, 10] }.freeze
      # Sample outlines ("Biên dạng mẫu") added to a custom groove in one click.
      SAMPLES = {
        'Tay nắm âm 160×40' => [{ 'type' => 'slot', 'w' => 160, 'h' => 40 }],
        'Chữ nhật bo góc 100×60 R10' => [{ 'type' => 'rect', 'w' => 100, 'h' => 60, 'r' => 10 }],
        'Tròn Ø50' => [{ 'type' => 'circle', 'w' => 50 }],
        'Lục giác 80' => [{ 'type' => 'polygon', 'w' => 80, 'n' => 6 }],
        'Tam giác 80' => [{ 'type' => 'polygon', 'w' => 80, 'n' => 3 }],
        'Oval 80×16 nghiêng 5°' => [{ 'type' => 'slot', 'w' => 80, 'h' => 16, 'angle' => 5 }],
        'Lục giác + tam giác + oval (như ảnh)' => [{ 'type' => 'polygon', 'w' => 100, 'n' => 6, 'dx' => -180 },
                                                   { 'type' => 'polygon', 'w' => 90, 'n' => 3, 'dx' => -40, 'angle' => 20 },
                                                   { 'type' => 'slot', 'w' => 90, 'h' => 25, 'dx' => 150, 'angle' => 5 }],
        'Hai lỗ tay nắm 128 (Ø10)' => [{ 'type' => 'circle', 'w' => 10, 'dx' => -64 }, { 'type' => 'circle', 'w' => 10, 'dx' => 64 }],
        'Khung chữ nhật đôi 200×100' => [{ 'type' => 'rect', 'w' => 200, 'h' => 100 }, { 'type' => 'rect', 'w' => 160, 'h' => 60 }]
      }.merge(Art.names.to_h { |name| ["Hình #{name.downcase} 80", [{ 'type' => 'art', 'art' => name, 'w' => 80, 'h' => 80 }]] }).freeze
      # Curves are cut as short straight pieces: enough of them that a piece
      # strays at most CHORD mm from the true arc (smooth when cut on the CNC).
      CHORD = 0.02
      ORIENTS = %w[up down left right].freeze
      module_function

      # Pieces for an arc of `radius` mm turning `degrees`.
      def segments(radius, degrees)
        r = radius.to_f
        return 1 if r <= CHORD
        step = 2 * Math.acos(1 - CHORD / r) * 180 / Math::PI
        (degrees.abs / step).ceil.clamp([(degrees.abs / 15.0).ceil, 2].max, [degrees.abs.ceil, 4].max)
      end

      def number(hash, key, (min, max, default), label)
        value = Float(hash.fetch(key, default)) rescue (raise ArgumentError, "#{label}: #{key} cần là số.")
        raise ArgumentError, "#{label}: #{key} ngoài khoảng #{min}–#{max}." unless value.finite? && value.between?(min, max)
        key == 'n' || key == 'count' ? value.to_i : value
      end

      def clean_profiles(list)
        raise ArgumentError, 'Rãnh tùy chỉnh: cần 1–30 biên dạng.' unless list.is_a?(Array) && list.size.between?(1, 30)
        list.map do |p|
          raise ArgumentError, 'Biên dạng không hợp lệ.' unless p.is_a?(Hash) && PROFILE_TYPES.key?(p['type'])
          out = { 'type' => p['type'] }
          if p['type'] == 'art'
            raise ArgumentError, "Không có hình mẫu #{p['art']}." unless Art::SHAPES.key?(p['art'])
            out['art'] = p['art']
          end
          PROFILE_NUMBERS.each { |key, spec| out[key] = number(p, key, spec, 'Biên dạng') }
          out['h'] = out['w'] if %w[circle polygon].include?(out['type'])
          out['r'] = [out['r'], [out['w'], out['h']].min / 2.0].min
          out
        end
      end

      def clean_elements(list)
        raise ArgumentError, 'Cánh: cần 1–20 biên dạng.' unless list.is_a?(Array) && list.size.between?(1, 20)
        list.map do |e|
          raise ArgumentError, 'Biên dạng cánh không hợp lệ.' unless e.is_a?(Hash) && ELEMENT_TYPES.key?(e['type'])
          out = { 'type' => e['type'], 'dir' => e['dir'] == 'v' ? 'v' : 'h', 'face' => e['face'] == 'in' ? 'in' : 'out' }
          out['orient'] = e['orient'] if ORIENTED.include?(e['type']) && TURNED.key?(e['orient'])
          ELEMENT_NUMBERS.each { |key, spec| out[key] = number(e, key, spec, 'Biên dạng cánh') }
          ELEMENT_TEXT.each do |key|
            text = e[key].to_s.strip
            raise ArgumentError, "Biên dạng cánh: #{key} quá dài." if text.length > 60
            out[key] = text unless text.empty?
          end
          ELEMENT_MACHINING.each do |key, (min, max)|
            next if e[key].nil? || e[key].to_s.strip.empty?
            out[key] = number(e, key, [min, max, nil], 'Biên dạng cánh')
          end
          clean_glass(e, out) if out['type'] == 'glass'
          out
        end
      end

      # What makes the shape of an element (to tell real duplicates): the
      # values it is drawn from, rounded; machining and unused keys left out.
      SHAPE_KEYS = { 'frame' => %w[r], 'arch' => %w[rise r orient], 'cathedral' => %w[rise span r orient], 'lines' => %w[dir count],
                     'louver' => %w[count slot], 'cross' => [] }.freeze
      def significant(e)
        keys = %w[type left right top bottom]
        if e['type'] == 'glass'
          keys += %w[top_shape hem]
          keys += %w[rise orient] if e['top_shape'] == 'arch'
          keys += %w[hem_mode hem_width] if e['hem'] != false
        else
          keys += SHAPE_KEYS.fetch(e['type'], [])
        end
        out = keys.to_h { |k| [k, e[k].is_a?(Numeric) ? e[k].to_f.round(2) : e[k]] }
        out['orient'] ||= 'up' if keys.include?('orient')
        out['corners'] = GLASS_CORNERS.map { |k| (e[k].nil? ? e['r'] : e[k]).to_f.round(2) } if e['type'] == 'glass'
        out
      end

      # Every element of a door template carries its own layer, tool, cut,
      # cutter, depth and passes (shown and edited on its card); missing ones
      # come from the template. An ô kính keeps no depth (= right through).
      def fill_machining(elements, t)
        elements.map do |e|
          e = e.dup
          glass = e['type'] == 'glass'
          e['layer'] ||= glass ? 'CẮT KÍNH' : t['name']
          e['tool'] ||= t['tool']
          e['cut'] ||= glass ? 'Phay biên trong' : t['cut']
          e['cutter'] ||= t['cutter']
          e['passes'] ||= t['passes']
          e['depth'] ||= t['depth'] unless glass
          if glass
            e['hem_layer'] ||= 'HÈM KÍNH'
            e['hem_tool'] ||= t['tool']
            e['hem_cut'] ||= 'Phay hốc'
            e['hem_cutter'] ||= t['cutter']
            e['hem_passes'] ||= 1
          end
          e
        end
      end

      def clean_glass(e, out)
        out['top_shape'] = e['top_shape'] == 'arch' ? 'arch' : 'rect'
        out['hem'] = e['hem'] != false
        out['hem_mode'] = e['hem_mode'] == 'square' ? 'square' : 'offset'
        out['hem_face'] = e['hem_face'] == 'out' ? 'out' : 'in'
        GLASS_CORNERS.each do |key|
          next if e[key].nil? || e[key].to_s.strip.empty?
          out[key] = number(e, key, [0, 1500, nil], 'Ô kính')
        end
        HEM_NUMBERS.each { |key, spec| out[key] = number(e, key, spec, 'Hèm kính') }
        HEM_TEXT.each do |key|
          text = e[key].to_s.strip
          out[key] = text[0, 60] unless text.empty?
        end
        HEM_OPTIONAL.each do |key, (min, max)|
          next if e[key].nil? || e[key].to_s.strip.empty?
          out[key] = number(e, key, [min, max, nil], 'Hèm kính')
        end
        out
      end

      # Rectangle with its own radius at each corner [dưới trái, dưới phải,
      # trên phải, trên trái]; 0 = square corner.
      def corner_rect(u0, v0, u1, v1, radii)
        most = [(u1 - u0) / 2.0, (v1 - v0) / 2.0].min
        bl, br, tr, tl = radii.map { |r| r.to_f.clamp(0, most) }
        points = []
        [[u1 - br, v0 + br, -90, br, u1, v0], [u1 - tr, v1 - tr, 0, tr, u1, v1], [u0 + tl, v1 - tl, 90, tl, u0, v1], [u0 + bl, v0 + bl, 180, bl, u0, v0]].each do |cu, cv, start, r, pu, pv|
          if r <= 1e-6
            points << [pu, pv]
          else
            n = segments(r, 90)
            (0..n).each { |i| a = (start + 90.0 * i / n) * Math::PI / 180; points << [cu + r * Math.cos(a), cv + r * Math.sin(a)] }
          end
        end
        dedupe(points)
      end

      # The bottom edge of a (rounded) rectangle, left corner first, so the
      # outline goes on up the right side without crossing itself.
      def bottom_left_to_right(points, u0, u1, v0, r)
        low = points.select { |_, v| v <= v0 + r + 1e-6 }
        mid = (u0 + u1) / 2.0
        low.select { |u, _| u < mid } + low.select { |u, _| u >= mid }
      end

      # Opening with an arched top (rise 0 = half circle) and its own bottom corners.
      def arched_opening(u0, v0, u1, v1, rise, bl, br)
        half = (u1 - u0) / 2.0
        rise = rise.to_f <= 0 ? half : rise.to_f
        rise = [rise, v1 - v0 - 1].min
        bottom = bottom_left_to_right(corner_rect(u0, v0, u1, v1, [bl, br, 0, 0]), u0, u1, v0, [bl, br].max)
        radius = (half**2 + rise**2) / (2 * rise)
        cu = u0 + half
        cv = v1 - radius
        start = Math.atan2(v1 - rise - cv, half)
        top = arc_points(cu, cv, radius, start, Math::PI - start)
        dedupe(bottom + [[u1, v1 - rise]] + top + [[u0, v1 - rise]])
      end

      # Hướng vòm (ô kính, khung vòm, vai vòm): the arch on top (up), at the
      # bottom (down), on the left or right side. The element is laid out
      # "up" on the turned door, then turned back: [left right top bottom]
      # and corners [bl br tr tl] of the turned door ← keys of the real door.
      TURNED = { 'down' => [%w[right left bottom top], %w[r_tr r_tl r_bl r_br]],
                 'right' => [%w[top bottom right left], %w[r_tl r_bl r_br r_tr]],
                 'left' => [%w[bottom top left right], %w[r_br r_tr r_tl r_bl]] }.freeze
      ORIENTED = %w[glass arch cathedral].freeze

      def orient_of(e)
        ORIENTED.include?(e['type']) && TURNED.key?(e['orient']) ? e['orient'] : 'up'
      end

      # Paths of e (orientation `o`) from its "up" layout on the turned door.
      def turned(e, width, height)
        o = orient_of(e)
        sides, corners = TURNED[o]
        c = e.merge('orient' => 'up')
        %w[left right top bottom].zip(sides).each { |key, real| c[key] = e[real] }
        %w[r_bl r_br r_tr r_tl].zip(corners).each { |key, real| e[real].nil? ? c.delete(key) : c[key] = e[real] }
        side = %w[left right].include?(o)
        w2, h2 = side ? [height, width] : [width, height]
        back = case o
               when 'down' then ->(u, v) { [width - u, height - v] }
               when 'right' then ->(u, v) { [v, height - u] }
               else ->(u, v) { [width - v, u] }
               end
        out = yield(c, w2, h2)
        turn = ->(path) { path && path.merge(points: path[:points].map { |u, v| back.call(u, v) }) }
        out.is_a?(Hash) ? out.transform_values { |path| turn.call(path) } : out.map { |path| turn.call(path) }
      end

      # Ô kính: { cut: path, hem: path or nil } on a door width × height.
      def glass_paths(e, width, height)
        return turned(e, width, height) { |c, w, h| glass_paths(c, w, h) } unless orient_of(e) == 'up'
        u0 = e['left']
        u1 = width - e['right']
        v0 = e['bottom']
        v1 = height - e['top']
        raise ArgumentError, "Ô kính: khoảng cách tới cạnh lớn hơn cánh #{width.round}×#{height.round}." unless u1 - u0 > 1 && v1 - v0 > 1
        r = ->(key) { e[key].nil? ? e['r'].to_f : e[key].to_f }
        radii = [r.call('r_bl'), r.call('r_br'), r.call('r_tr'), r.call('r_tl')]
        arched = e['top_shape'] == 'arch'
        cut = arched ? arched_opening(u0, v0, u1, v1, e['rise'], radii[0], radii[1]) : corner_rect(u0, v0, u1, v1, radii)
        hem = nil
        if e['hem']
          w = e['hem_width']
          raise ArgumentError, 'Hèm kính rộng hơn khung cánh.' unless u0 - w > 0 && v0 - w > 0 && u1 + w < width && v1 + w < height
          hem = if e['hem_mode'] == 'square'
                  corner_rect(u0 - w, v0 - w, u1 + w, v1 + w, [0, 0, 0, 0])
                elsif arched
                  # Same arc centre, radius + w: an even rebate around the arch.
                  half = (u1 - u0) / 2.0
                  rise = e['rise'].to_f <= 0 ? half : [e['rise'].to_f, v1 - v0 - 1].min
                  radius = (half**2 + rise**2) / (2 * rise)
                  centre = v1 - radius
                  wide = half + w
                  far = radius + w
                  shoulder = far >= wide ? centre + Math.sqrt(far**2 - wide**2) : v1 + w
                  arched_opening(u0 - w, v0 - w, u1 + w, v1 + w, v1 + w - shoulder, radii[0].positive? ? radii[0] + w : 0, radii[1].positive? ? radii[1] + w : 0)
                else
                  corner_rect(u0 - w, v0 - w, u1 + w, v1 + w, radii.map { |x| x.positive? ? x + w : 0 })
                end
        end
        { cut: { points: cut, closed: true }, hem: hem && { points: hem, closed: true } }
      end

      def dedupe(points)
        points.each_with_object([]) { |p, out| out << p unless out.last && (out.last[0] - p[0]).abs < 1e-6 && (out.last[1] - p[1]).abs < 1e-6 }
              .tap { |out| out.pop if out.size > 1 && (out.first[0] - out.last[0]).abs < 1e-6 && (out.first[1] - out.last[1]).abs < 1e-6 }
      end

      # Counter-clockwise rectangle (u0..u1, v0..v1) with round corners r.
      def rounded_rect(u0, v0, u1, v1, r)
        return [[u0, v0], [u1, v0], [u1, v1], [u0, v1]] if r <= 1e-6
        r = [r, (u1 - u0) / 2.0, (v1 - v0) / 2.0].min
        corners = [[u1 - r, v0 + r, -90], [u1 - r, v1 - r, 0], [u0 + r, v1 - r, 90], [u0 + r, v0 + r, 180]]
        dedupe(corners.flat_map do |cu, cv, start|
          n = segments(r, 90)
          (0..n).map do |i|
            a = (start + 90.0 * i / n) * Math::PI / 180
            [cu + r * Math.cos(a), cv + r * Math.sin(a)]
          end
        end)
      end

      def circle(cu, cv, radius)
        n = [segments(radius, 360), 32].max
        n.times.map { |i| a = 2 * Math::PI * i / n; [cu + radius * Math.cos(a), cv + radius * Math.sin(a)] }
      end

      # Points of an arc from angle `from` to `to` (radians, counter-clockwise).
      def arc_points(cu, cv, radius, from, to)
        n = segments(radius, (to - from) * 180 / Math::PI)
        (0..n).map { |i| a = from + (to - from) * i / n; [cu + radius * Math.cos(a), cv + radius * Math.sin(a)] }
      end

      # One custom-groove outline around (0, 0), turned by its own angle plus
      # `turn`, then moved by its dx, dy (also turned).
      def profile_points(p, turn = 0)
        w = p['w'].to_f
        h = p['h'].to_f
        local = case p['type']
                when 'art' then Art.outline(p['art']).map { |u, v| [u * w / 100.0, v * h / 100.0] }
                when 'circle' then circle(0, 0, w / 2)
                when 'polygon' then p['n'].times.map { |i| a = 2 * Math::PI * i / p['n'] + Math::PI / 2; [w / 2 * Math.cos(a), w / 2 * Math.sin(a)] }
                when 'slot' then rounded_rect(-w / 2, -h / 2, w / 2, h / 2, [w, h].min / 2.0)
                else rounded_rect(-w / 2, -h / 2, w / 2, h / 2, p['r'].to_f)
                end
        own = p['angle'].to_f * Math::PI / 180
        all = turn.to_f * Math::PI / 180
        spin = ->(u, v, a) { [u * Math.cos(a) - v * Math.sin(a), u * Math.sin(a) + v * Math.cos(a)] }
        du, dv = spin.call(p['dx'].to_f, p['dy'].to_f, all)
        local.map { |u, v| q = spin.call(*spin.call(u, v, own), all); [q[0] + du, q[1] + dv] }
      end

      # Door style paths on a door face width × height (u right, v up):
      # [{ points: [[u, v]…], closed: }]. Measured from the door edges, so the
      # style follows any door size.
      def door_paths(elements, width, height)
        elements.flat_map { |e| element_paths(e, width, height) }
      end

      # The paths of one door element.
      def element_paths(e, width, height)
        return turned(e, width, height) { |c, w, h| element_paths(c, w, h) } unless orient_of(e) == 'up'
        [e].flat_map do |e|
          u0 = e['left']
          u1 = width - e['right']
          v0 = e['bottom']
          v1 = height - e['top']
          raise ArgumentError, "#{ELEMENT_TYPES[e['type']]}: khoảng cách tới cạnh lớn hơn cánh #{width.round}×#{height.round}." unless u1 - u0 > 1 && v1 - v0 > 1
          case e['type']
          when 'frame' then [{ points: rounded_rect(u0, v0, u1, v1, e['r']), closed: true }]
          when 'arch' then [{ points: arch(u0, v0, u1, v1, [e['rise'], v1 - v0 - 1].min, e['r']), closed: true }]
          when 'glass' then g = glass_paths(e, width, height); [g[:cut], g[:hem]].compact
          when 'cathedral' then [{ points: cathedral(u0, v0, u1, v1, [e['rise'], v1 - v0 - 1].min, e['span'], e['r']), closed: true }]
          when 'cross' then [{ points: [[u0, v0], [u1, v1]], closed: false }, { points: [[u0, v1], [u1, v0]], closed: false }]
          when 'louver'
            # Nan chớp: slots with round ends, spread over the area.
            n = e['count']
            slot = [e['slot'], (v1 - v0) / n.to_f].min
            raise ArgumentError, 'Nan chớp: vùng quá hẹp.' unless slot > 0.5 && u1 - u0 > slot
            n.times.map do |k|
              vc = n == 1 ? (v0 + v1) / 2.0 : v0 + slot / 2.0 + (v1 - v0 - slot) * k / (n - 1).to_f
              { points: rounded_rect(u0, vc - slot / 2.0, u1, vc + slot / 2.0, slot / 2.0), closed: true }
            end
          else
            n = e['count']
            if e['dir'] == 'v'
              n.times.map { |k| u = n == 1 ? (u0 + u1) / 2.0 : u0 + (u1 - u0) * k / (n - 1).to_f; { points: [[u, v0], [u, v1]], closed: false } }
            else
              n.times.map { |k| v = n == 1 ? (v0 + v1) / 2.0 : v0 + (v1 - v0) * k / (n - 1).to_f; { points: [[u0, v], [u1, v]], closed: false } }
            end
          end
        end
      end

      # Khung vai vòm: flat shoulders, an arc `span` wide (0 = 60 % of the
      # width) rising `rise` in the middle of the top.
      def cathedral(u0, v0, u1, v1, rise, span, r = 0)
        width = u1 - u0
        span = span.to_f <= 0 ? width * 0.6 : [span.to_f, width].min
        top = v1 - rise
        bottom = r > 1e-6 ? bottom_left_to_right(rounded_rect(u0, v0, u1, v1, r), u0, u1, v0, r) : [[u0, v0], [u1, v0]]
        return dedupe(bottom + [[u1, v1], [u0, v1]]) if rise <= 1e-6
        half = span / 2.0
        radius = (half**2 + rise**2) / (2 * rise)
        cu = u0 + width / 2.0
        cv = v1 - radius
        start = Math.atan2(top - cv, half)
        arc = arc_points(cu, cv, radius, start, Math::PI - start)
        dedupe(bottom + [[u1, top], [cu + half, top]] + arc + [[cu - half, top], [u0, top]])
      end

      # Frame whose top is an arc rising `rise` above its sides.
      def arch(u0, v0, u1, v1, rise, r = 0)
        bottom = r > 1e-6 ? bottom_left_to_right(rounded_rect(u0, v0, u1, v1, r), u0, u1, v0, r) : [[u0, v0], [u1, v0]]
        return dedupe(bottom + [[u1, v1], [u0, v1]]) if rise <= 1e-6
        half = (u1 - u0) / 2.0
        radius = (half**2 + rise**2) / (2 * rise)
        cu = u0 + half
        cv = v1 - radius
        start = Math.atan2(v1 - rise - cv, half)
        top = arc_points(cu, cv, radius, start, Math::PI - start)
        dedupe(bottom + [[u1, v1 - rise]] + top + [[u0, v1 - rise]])
      end
    end
  end
end
