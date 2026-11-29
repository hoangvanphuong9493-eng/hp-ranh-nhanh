# encoding: UTF-8
require_relative 'profiles'
module HP
  module ParametricCabinet
    # Marks placed on a OneClick board: a groove along an edge ("Rãnh nhanh")
    # or a round hole ("Lỗ nhanh"). A mark stores which board, which broad face
    # and its distance to board edges, never absolute coordinates, so it
    # follows the board when the cabinet is resized.
    # Pure Ruby: boards are { size: [x, y, z] mm, name: }.
    module Marks
      EPS = 0.001
      # groove: Rãnh nhanh, hole: Lỗ nhanh, shape: Rãnh tùy chỉnh (outlines at a
      # point), door: Cánh biên dạng (paths from the door edges).
      KINDS = %w[groove hole shape door].freeze
      CUTS = ['Phay hốc', 'Phay biên trong', 'Phay biên ngoài', 'Phay theo đường'].freeze
      HOLE_CUTS = ['Đường cắt trong', 'Phay hốc', 'Khoan'].freeze
      # Cut types as HP Gcode reads them from a link's config_data.
      GCODE_CUT = { 'Phay hốc' => 'pocket', 'Phay biên trong' => 'inside', 'Phay biên ngoài' => 'outside',
                    'Đường cắt trong' => 'inside', 'Khoan' => 'drill', 'Phay theo đường' => 'on_vector' }.freeze
      # A cut may go through the board and a little deeper (into the spoil board).
      THROUGH = 5.0
      # Space left at each end of a groove, by the axis the groove runs along:
      # X trái/phải, Y trước/sau, Z dưới/trên. Negative = the cutter runs past
      # the board edge (no cutter radius left at the end).
      MARGINS = %w[m_left m_right m_front m_back m_bottom m_top].freeze
      END_KEYS = { 0 => %w[m_left m_right], 1 => %w[m_front m_back], 2 => %w[m_bottom m_top] }.freeze
      MARGIN_RANGE = [-100, 5000].freeze
      NUMBERS = {
        'offset' => [0, 5000], 'offset2' => [0, 5000], 'width' => [0, 500], 'depth' => [0.1, 100],
        'cutter' => [0.5, 100], 'passes' => [1, 20], 'diameter' => [0.5, 500]
      }.merge(MARGINS.to_h { |key| [key, MARGIN_RANGE] }).freeze
      PART = /\A[\w:.\-]{1,120}\z/
      module_function

      # A board is a box 0..size along its own three axes. Most boards stand
      # square in the cabinet: their axes are the cabinet's and :origin is
      # their low corner. A sloped board (nóc chéo của tủ cầu thang…) also has
      # :rot — its three unit axes in cabinet coordinates — and :origin is its
      # box corner. Always go through these to change between the two.
      def to_frame(board, p)
        o = board[:origin]
        r = board[:rot]
        return 3.times.map { |i| o[i] + p[i].to_f } unless r
        3.times.map { |k| o[k] + r[0][k] * p[0].to_f + r[1][k] * p[1].to_f + r[2][k] * p[2].to_f }
      end

      def to_local(board, q)
        o = board[:origin]
        d = 3.times.map { |i| q[i].to_f - o[i] }
        vec_local(board, d)
      end

      def vec_frame(board, v)
        r = board[:rot]
        return v.map(&:to_f) unless r
        3.times.map { |k| r[0][k] * v[0].to_f + r[1][k] * v[1].to_f + r[2][k] * v[2].to_f }
      end

      def vec_local(board, v)
        r = board[:rot]
        return v.map(&:to_f) unless r
        r.map { |a| a[0] * v[0].to_f + a[1] * v[1].to_f + a[2] * v[2].to_f }
      end

      # The box of a board as the cabinet sees it: [lo, size] (frame, mm).
      def aabb(board)
        board[:aabb] || [board[:origin], board[:size]]
      end

      # Thickness = the smallest size; on ties Z, then X, then Y.
      def thickness_axis(size)
        [2, 0, 1].min_by { |axis| size[axis] }
      end

      def edge?(edge)
        edge.is_a?(Array) && edge.size == 2 && [0, 1, 2].include?(edge[0]) && [true, false].include?(edge[1])
      end

      def normalize(list)
        raise ArgumentError, 'Rãnh: cần danh sách, tối đa 300.' unless list.is_a?(Array) && list.size <= 300
        list.map do |m|
          raise ArgumentError, 'Rãnh: dữ liệu không hợp lệ.' unless m.is_a?(Hash) && m['id'].to_s.match?(/\Ag\d{1,6}\z/) && m['part'].to_s.match?(PART)
          kind = m.fetch('kind', 'groove')
          raise ArgumentError, 'Rãnh: kiểu không hợp lệ.' unless KINDS.include?(kind)
          m = { 'edge' => [0, false], 'offset' => 0 }.merge(m) if kind == 'door' # a door style needs no reference edge
          raise ArgumentError, 'Rãnh: mặt phải là high hoặc low.' unless %w[high low].include?(m['side'])
          raise ArgumentError, 'Rãnh: cạnh tham chiếu không hợp lệ.' unless edge?(m['edge'])
          out = { 'id' => m['id'], 'part' => m['part'], 'kind' => kind, 'side' => m['side'], 'edge' => m['edge'] }
          if %w[hole shape].include?(kind)
            raise ArgumentError, 'Lỗ: cạnh thứ hai không hợp lệ.' unless edge?(m['edge2']) && m['edge2'][0] != m['edge'][0]
            out['edge2'] = m['edge2']
          end
          out['profiles'] = Profiles.clean_profiles(m['profiles']) if kind == 'shape'
          out['rotate'] = (Float(m.fetch('rotate', 0)) rescue 0.0) % 360 if kind == 'shape'
          if kind == 'door'
            out['elements'] = Profiles.clean_elements(m['elements'])
            out['tpl'] = m['tpl'] if m['tpl'].to_s.match?(/\Atpl_[\w-]{1,60}\z/) # follows later changes of its template
          end
          legacy = m.fetch('margin', 0) # 0.9.0–0.9.1: one "Chừa hai đầu" for both ends
          NUMBERS.each do |key, (min, max)|
            next if key == 'offset2' && !%w[hole shape].include?(kind)
            next if key == 'diameter' && kind != 'hole'
            fallback = MARGINS.include?(key) ? legacy : { 'width' => 0, 'diameter' => m['cutter'] }[key]
            value = Float(m.fetch(key, fallback)) rescue (raise ArgumentError, "Rãnh: #{key} cần là số.")
            raise ArgumentError, "Rãnh: #{key} ngoài khoảng #{min}–#{max}." unless value.finite? && value.between?(min, max)
            out[key] = key == 'passes' ? value.to_i : value
          end
          %w[name tool cut].each do |key|
            text = m[key].to_s.strip
            raise ArgumentError, "Rãnh: #{key} trống hoặc quá dài." if text.empty? || text.length > 60
            out[key] = text
          end
          out['cost'] = m['cost'] == true
          # Soi dây linked to its rãnh LED: worked out again from it at every
          # redraw (follows a resized cabinet, goes when the LED groove goes).
          if m['wire_of'].to_s.match?(/\A(@led|g\d{1,6})\z/) && m['wire'].is_a?(Hash)
            w = m['wire']
            at = Array(w['at']).first(3).map { |v| (Float(v) rescue 0.5).clamp(0.0, 1.0) }
            out['wire_of'] = m['wire_of']
            out['wire'] = { 'side' => WIRE_SIDES.include?(w['side']) ? w['side'] : 'auto', 'width' => (Float(w['width']) rescue 5.3),
                            'depth' => (Float(w['depth']) rescue 5.3), 'name' => w['name'].to_s[0, 60], 'at' => at.size == 3 ? at : [0.5, 0.5, 0.5] }
          end
          out['panel'] = m['panel'].select { |k, _| %w[sheet_id oc_id sheet_type name nc axis].include?(k) } if m['panel'].is_a?(Hash)
          out
        end
      end

      # Groove width: 0 means one cutter pass (width = cutter diameter).
      def width(m)
        m['width'].to_f > 0 ? m['width'] : m['cutter']
      end

      # Shape in the board's own coordinates (0..size):
      #   groove: { kind: 'rect', thick:, plane:, into:, ranges: { axis => [a, b] } }
      #   hole:   { kind: 'circle', thick:, plane:, into:, center: { axis => v }, radius: }
      def shape(board, m)
        size = board[:size]
        thick = thickness_axis(size)
        return door_shape(board, m, thick) if m['kind'] == 'door'
        axis, high = m['edge']
        raise ArgumentError, "#{m['name']}: cạnh không thuộc mặt tấm." if axis == thick
        raise ArgumentError, "#{m['name']}: sâu hơn độ dày tấm #{board[:name]} quá #{THROUGH} mm." if m['depth'] > size[thick] + THROUGH
        base = { thick: thick, plane: m['side'] == 'high' ? size[thick] : 0.0, into: m['side'] == 'high' ? -1 : 1 }
        from = ->(ax, hi, offset) { hi ? size[ax] - offset : offset }
        return poly_shape(board, m, base, from) if m['kind'] == 'shape'
        if m['kind'] == 'hole'
          axis2, high2 = m['edge2']
          r = (m['diameter'] || m['cutter']) / 2.0
          center = { axis => from.call(axis, high, m['offset']), axis2 => from.call(axis2, high2, m['offset2']) }
          center.each do |ax, v|
            raise ArgumentError, "#{m['name']}: lỗ vượt khỏi tấm #{board[:name]}." unless v - r >= -EPS && v + r <= size[ax] + EPS
          end
          return base.merge(kind: 'circle', center: center, radius: r)
        end
        along = ([0, 1, 2] - [thick, axis]).first
        w = width(m)
        raise ArgumentError, "#{m['name']}: vượt khỏi tấm #{board[:name]}." if m['offset'] + w > size[axis] + EPS
        low_key, high_key = END_KEYS[along]
        a = m[low_key].to_f
        b = size[along] - m[high_key].to_f
        raise ArgumentError, "#{m['name']}: chừa đầu rãnh quá lớn." unless b - a > EPS && a < size[along] - EPS && b > EPS
        across = high ? [size[axis] - m['offset'] - w, size[axis] - m['offset']] : [m['offset'], m['offset'] + w]
        # ranges: the real cut (may run past the board); face_ranges: what is drawn on the board.
        base.merge(kind: 'rect', ranges: { axis => across, along => [a, b] },
                   face_ranges: { axis => across, along => [[a, 0.0].max, [b, size[along]].min] })
      end

      # The two face axes [u, v] of a board (u across, v up for a door).
      def face_axes(size)
        [0, 1, 2] - [thickness_axis(size)]
      end

      def on_face(base, u_axis, v_axis, u, v)
        p = [0.0, 0.0, 0.0]
        p[base[:thick]] = base[:plane]
        p[u_axis] = u
        p[v_axis] = v
        p
      end

      # Rãnh tùy chỉnh: outlines around the anchor point (two nearest edges).
      def poly_shape(board, m, base, from)
        size = board[:size]
        u_axis, v_axis = face_axes(size)
        anchor = { m['edge'][0] => from.call(m['edge'][0], m['edge'][1], m['offset']), m['edge2'][0] => from.call(m['edge2'][0], m['edge2'][1], m['offset2']) }
        anchor.each do |ax, v|
          raise ArgumentError, "#{m['name']}: điểm đặt nằm ngoài tấm #{board[:name]}." unless v.between?(-EPS, size[ax] + EPS)
        end
        loops = m['profiles'].map do |p|
          Profiles.profile_points(p, m['rotate']).map { |u, v| on_face(base, u_axis, v_axis, anchor[u_axis] + u, anchor[v_axis] + v) }
        end
        base.merge(kind: 'poly', paths: loops.map { |points| { points: points, closed: true } }, center: anchor)
      end

      # Cánh biên dạng: on the face chosen (side), measured from the door edges.
      # Each element has its own face (ngoài / trong), layer and machining
      # (empty values come from the template): parts: [{ element:, machining:,
      # thick:, plane:, into:, paths: }]. A cut may go through (cánh kính).
      def door_shape(board, m, thick)
        size = board[:size]
        u_axis, v_axis = face_axes(size)
        outer_high = m['side'] == 'high'
        part = lambda do |index, face, machining, paths2d, extra = {}|
          high = face == 'in' ? !outer_high : outer_high
          base = { thick: thick, plane: high ? size[thick] : 0.0, into: high ? -1 : 1 }
          raise ArgumentError, "#{m['name']}: sâu hơn độ dày tấm #{board[:name]} quá #{THROUGH} mm." if machining['depth'] > size[thick] + THROUGH
          to3 = ->(points) { points.map { |u, v| on_face(base, u_axis, v_axis, u, v) } }
          paths = paths2d.map do |path|
            { points: to3.call(path[:points]), closed: path[:closed], holes: Array(path[:holes]).map { |h| to3.call(h) } }
          end
          # Phay hốc: drawn as faces (pockets, rings for a rebate); else lines.
          base.merge(element: index, machining: machining, paths: paths, fill: machining['cut'] == 'Phay hốc').merge(extra)
        end
        parts = m['elements'].each_with_index.flat_map do |e, index|
          next [part.call(index, e['face'], door_machining(m, e), Profiles.element_paths(e, size[u_axis], size[v_axis]))] unless e['type'] == 'glass'
          # Ô kính: cut through (its thickness + "cắt sâu thêm") and the rebate.
          glass = Profiles.glass_paths(e, size[u_axis], size[v_axis])
          cut = door_machining(m, e)
          cut['name'] = e['layer'] || 'CẮT KÍNH'
          cut['cut'] = e['cut'] || 'Phay biên trong'
          cut['depth'] = e['depth'] || (size[thick] + e['extra'].to_f).round(2)
          # The opening is cut right through the door (the board itself gets the hole).
          list = [part.call(index, e['face'], cut, [glass[:cut]], pierce: true)]
          if glass[:hem]
            hem = { 'name' => e['hem_layer'] || 'HÈM KÍNH', 'tool' => e['hem_tool'] || m['tool'], 'cut' => e['hem_cut'] || 'Phay hốc',
                    'depth' => e['hem_depth'], 'passes' => e['hem_passes'] || 1, 'cutter' => e['hem_cutter'] || m['cutter'] }
            # The rebate is the band between the opening and its offset: a ring.
            list << part.call(index, e['hem_face'], hem, [glass[:hem].merge(holes: [glass[:cut][:points]])])
          end
          list
        end
        outer = { thick: thick, plane: outer_high ? size[thick] : 0.0, into: outer_high ? -1 : 1 }
        outer.merge(kind: 'paths', paths: parts.flat_map { |p| p[:paths] }, parts: parts)
      end

      # Name (layer), tool, cut, depth, passes, cutter of one door element.
      def door_machining(m, e)
        out = {}
        out['name'] = e['layer'] || m['name']
        %w[tool cut depth passes cutter].each { |key| out[key] = e[key].nil? ? m[key] : e[key] }
        out
      end

      # Every drawn path of a shape, lifted `lift` mm off the face:
      # [{ points:, closed: }] in board coordinates.
      def outlines(shape, lift = 0.05)
        return [{ points: outline(shape, lift), closed: true }] unless shape[:paths]
        shift = -shape[:into] * lift
        lifted = ->(points) { points.map { |p| q = p.dup; q[shape[:thick]] += shift; q } }
        shape[:paths].map do |path|
          { points: lifted.call(path[:points]), closed: path[:closed], holes: Array(path[:holes]).map { |h| lifted.call(h) } }
        end
      end

      # Outline points (board coordinates, mm) slightly outside the face.
      def outline(shape, lift = 0.05)
        plane = shape[:plane] - shape[:into] * lift
        if shape[:kind] == 'circle'
          a, b = shape[:center].keys
          segments = [Profiles.segments(shape[:radius], 360), 24].max
          segments.times.map do |i|
            angle = 2 * Math::PI * i / segments
            p = [0.0, 0.0, 0.0]
            p[shape[:thick]] = plane
            p[a] = shape[:center][a] + shape[:radius] * Math.cos(angle)
            p[b] = shape[:center][b] + shape[:radius] * Math.sin(angle)
            p
          end
        else
          ranges = shape[:ranges] # the real cut, also past the board edge (negative margins)
          a, b = ranges.keys
          [[0, 0], [1, 0], [1, 1], [0, 1]].map do |i, j|
            p = [0.0, 0.0, 0.0]
            p[shape[:thick]] = plane
            p[a] = ranges[a][i]
            p[b] = ranges[b][j]
            p
          end
        end
      end

      # Box occupied by the cut, for previews: [origin, size] in board coordinates.
      def cut_box(board, shape, depth)
        origin = [0.0, 0.0, 0.0]
        size = [0.0, 0.0, 0.0]
        if shape[:paths]
          points = shape[:paths].flat_map { |p| p[:points] }
          ([0, 1, 2] - [shape[:thick]]).each do |ax|
            lo, hi = points.map { |p| p[ax] }.minmax
            origin[ax] = lo
            size[ax] = [hi - lo, 0.1].max
          end
        elsif shape[:kind] == 'circle'
          shape[:center].each { |ax, v| origin[ax] = v - shape[:radius]; size[ax] = 2 * shape[:radius] }
        else
          shape[:ranges].each { |ax, (a, b)| origin[ax] = a; size[ax] = b - a }
        end
        origin[shape[:thick]] = shape[:into].positive? ? 0.0 : board[:size][shape[:thick]] - depth
        size[shape[:thick]] = depth
        [origin, size]
      end

      # Where the cursor is on a broad face: the nearest edge, and the nearest
      # edge on the other axis too.
      def placement(board, local_point)
        size = board[:size]
        thick = thickness_axis(size)
        candidates = ([0, 1, 2] - [thick]).flat_map { |ax| [[ax, false, local_point[ax]], [ax, true, size[ax] - local_point[ax]]] }
        axis, high, distance = candidates.min_by { |c| c[2] }
        other = candidates.reject { |c| c[0] == axis }.min_by { |c| c[2] }
        { edge: [axis, high], offset: distance.clamp(0, size[axis]), edge2: [other[0], other[1]], offset2: other[2].clamp(0, size[other[0]]) }
      end

      # New groove or hole from a template (Liên kết khác) and a placement.
      def from_template(template, id, part, side, place, offset = nil)
        kind = KINDS.include?(template['kind']) ? template['kind'] : 'groove'
        m = { 'id' => id, 'part' => part, 'kind' => kind, 'side' => side, 'edge' => place[:edge], 'offset' => (offset || place[:offset]).to_f.round(1),
              'width' => template['width'] || 0, 'depth' => template['depth'], 'cutter' => template['cutter'],
              'passes' => template['passes'], 'name' => template['name'], 'tool' => template['tool'], 'cut' => template['cut'], 'cost' => template['cost'] }
        MARGINS.each { |key| m[key] = template.fetch(key, template.fetch('margin', 0)) }
        if %w[hole shape].include?(kind)
          m['edge2'] = place[:edge2]
          m['offset2'] = place[:offset2].to_f.round(1)
        end
        m['diameter'] = template['diameter'] if kind == 'hole'
        if kind == 'shape'
          m['profiles'] = template['profiles']
          m['rotate'] = place[:rotate].to_f
        end
        if kind == 'door'
          m['elements'] = template['elements']
          m['tpl'] = template['id'] if template['id']
        end
        m
      end

      # Đường soi dây of an LED groove: a groove `wire_width` wide crossing
      # from the LED groove to the end of the board — to the back for an LED
      # groove referenced across Y (hồi, vách), else to the far edge — at the
      # point clicked along the LED groove.
      def wire_for(board, m, point, t, toward_high = nil)
        size = board[:size]
        thick = thickness_axis(size)
        a, high = m['edge']
        b = ([0, 1, 2] - [thick, a]).first
        ww = t['wire_width'].to_f
        raise ArgumentError, 'Soi dây: chiều rộng phải > 0.' unless ww.positive?
        center = high ? size[a] - m['offset'] - width(m) / 2.0 : m['offset'] + width(m) / 2.0
        q = point[b].to_f.clamp(ww / 2.0, size[b] - ww / 2.0)
        edge = [b, q > size[b] / 2.0]
        offset = edge[1] ? size[b] - q - ww / 2.0 : q - ww / 2.0
        low_key, high_key = END_KEYS[a]
        margins = MARGINS.to_h { |key| [key, 0.0] }
        toward_high = a == 1 || !high if toward_high.nil?
        if toward_high
          margins[low_key] = center.round(1) # from the LED groove to the back / high end
        else
          margins[high_key] = (size[a] - center).round(1)
        end
        m.slice('part', 'side', 'tool', 'cutter', 'passes', 'cost', 'panel')
         .merge('kind' => 'groove', 'id' => 'g0', 'cut' => 'Phay hốc', 'edge' => edge, 'offset' => offset.round(1), 'width' => ww,
                'depth' => t['wire_depth'].to_f, 'name' => t['wire_name'].to_s.strip.empty? ? 'SOI DÂY' : t['wire_name'].to_s.strip)
         .merge(margins)
      end

      # auto: the side nearer to the click (default from 1.5.7).
      WIRE_SIDES = %w[auto left right same].freeze
      HOI_GAP = 50.0 # how far a hồi may stand from the end of the LED board (mm)

      # Đường soi dây (rãnh LED + soi dây). It is cut where the shelf (đợt)
      # covers it once fitted: on the hồi, its lower edge level with the
      # underside of the đợt (or its upper edge level with the top of a đáy).
      # - LED groove on a hồi / vách (dọc): on that board, from the LED groove
      #   to the back, at the đợt nearest to the click (else at the click).
      # - LED groove across a đợt / nóc / đáy: on the hồi at its left or right
      #   end ("Soi dây đi về"), from the LED groove to the back.
      # - LED groove across X (dọc trên hậu…): on that board, from the LED
      #   groove to its left or right edge, at the click.
      # boards: the frame's boards ({ id:, origin:, size: } in the frame, mm).
      # Returns [mark, board].
      def wire_mark(boards, board, m, point, t)
        side = WIRE_SIDES.include?(t['wire_side']) ? t['wire_side'] : 'auto'
        side = point[0].to_f < board[:size][0] / 2.0 ? 'left' : 'right' if side == 'auto'
        thick = thickness_axis(board[:size])
        a = m['edge'][0]
        along = ([0, 1, 2] - [thick, a]).first
        ww = t['wire_width'].to_f
        raise ArgumentError, 'Soi dây: chiều rộng phải > 0.' unless ww.positive?
        # A sloped board: the wire stays on it (from the LED groove to its end).
        return [wire_for(board, m, point, t), board] if board[:rot]
        boards = boards.reject { |b| b[:rot] }
        if thick == 0
          # Rãnh LED ngang trên hồi: it runs to the back by itself; a wire
          # going up from it would show. None is made (said in the tooltip).
          raise ArgumentError, 'rãnh LED ngang trên hồi đã chạy ra phía sau — không cần soi dây' if a == 2
          return [wire_for(board, m, point, t), board] unless a == 1
          band = shelf_band(boards, board, m['side'], board[:origin][2] + point[2].to_f, ww)
          return [band ? wire_along_y(board, m, t, band, center_y(board, m)) : wire_for(board, m, point, t), board]
        end
        return [wire_for(board, m, point, t), board] if side == 'same'
        return [wire_for(board, m, point, t, side == 'right'), board] if a == 0
        return [wire_for(board, m, point, t), board] unless thick == 2 && along == 0
        size = board[:size]
        origin = board[:origin]
        led_y = center_y(board, m)
        bottom = origin[2]
        top = origin[2] + size[2]
        # Hidden behind the board end first; just outside it when the board
        # lies over the hồi (nóc / đáy on top of the hồi).
        bands = m['side'] == 'high' ? [[top - ww, top], [top, top + ww]] : [[bottom, bottom + ww], [bottom - ww, bottom]]
        left = side == 'left'
        x_end = left ? origin[0] : origin[0] + size[0]
        centre = ->(b) { b[:origin][0] + b[:size][0] / 2.0 }
        candidates = boards.select do |b|
          next false if b.equal?(board) || b[:id] == board[:id] || thickness_axis(b[:size]) != 0
          next false unless led_y.between?(b[:origin][1] - EPS, b[:origin][1] + b[:size][1] + EPS)
          (centre.call(b) - x_end).abs <= HOI_GAP
        end.sort_by { |b| (centre.call(b) - x_end).abs }
        found = nil
        bands.each do |z0, z1|
          hoi = candidates.find { |b| z0 >= b[:origin][2] - EPS && z1 <= b[:origin][2] + b[:size][2] + EPS }
          found = [hoi, [z0, z1]] if hoi
          break if found
        end
        raise ArgumentError, "Soi dây: không thấy hồi bên #{left ? 'trái' : 'phải'} của #{board[:name] || 'tấm'} (sát mặt có rãnh LED)." unless found
        hoi, band = found
        wire = wire_along_y(hoi, m, t, band, led_y)
        [wire.merge('part' => hoi[:id], 'side' => left ? 'high' : 'low'), hoi]
      end

      # The wire of an LED groove again, from what the wire keeps (its side,
      # size and where along the LED groove it was clicked, as a fraction of
      # the LED board). Returns [mark, board]; raises when it cannot be made.
      def relinked_wire(boards, led_board, led, wire)
        w = wire['wire']
        point = (0..2).map { |i| w['at'][i].to_f * led_board[:size][i] }
        t = { 'wire_side' => w['side'], 'wire_width' => w['width'], 'wire_depth' => w['depth'], 'wire_name' => w['name'] }
        fresh, board = wire_mark(boards, led_board, led, point, t)
        [fresh.merge('id' => wire['id'], 'wire_of' => wire['wire_of'], 'wire' => w, 'panel' => board[:panel]).compact, board]
      end

      # Y (frame, mm) of the middle of an LED groove referenced across Y.
      def center_y(board, m)
        a, high = m['edge']
        return board[:origin][1] + board[:size][1] / 2.0 unless a == 1
        board[:origin][1] + (high ? board[:size][1] - m['offset'] - width(m) / 2.0 : m['offset'] + width(m) / 2.0)
      end

      # The đợt fitted against this face of the hồi whose underside is nearest
      # to z: the band [underside, underside + ww] (frame Z), or nil.
      def shelf_band(boards, hoi, face, z, ww)
        x = hoi[:origin][0] + (face == 'high' ? hoi[:size][0] : 0.0)
        shelves = boards.select do |b|
          next false if b[:id] == hoi[:id] || thickness_axis(b[:size]) != 2
          near = face == 'high' ? (b[:origin][0] - x).abs : (b[:origin][0] + b[:size][0] - x).abs
          near <= 3.0 &&
            b[:origin][1] < hoi[:origin][1] + hoi[:size][1] - EPS && b[:origin][1] + b[:size][1] > hoi[:origin][1] + EPS &&
            b[:origin][2] >= hoi[:origin][2] - EPS && b[:origin][2] + ww <= hoi[:origin][2] + hoi[:size][2] + EPS
        end
        shelf = shelves.min_by { |b| (b[:origin][2] - z).abs }
        shelf && [shelf[:origin][2], shelf[:origin][2] + ww]
      end

      # A wire on `board` (thickness X), band = [z0, z1] in the frame, from
      # y_start (frame) to the back end of the board.
      def wire_along_y(board, m, t, band, y_start)
        margins = MARGINS.to_h { |key| [key, 0.0] }
        margins['m_front'] = (y_start - board[:origin][1]).clamp(0, board[:size][1]).round(1)
        m.slice('part', 'side', 'tool', 'cutter', 'passes', 'cost', 'panel')
         .merge('kind' => 'groove', 'id' => 'g0', 'cut' => 'Phay hốc', 'edge' => [2, false], 'offset' => [band[0] - board[:origin][2], 0.0].max.round(1),
                'width' => t['wire_width'].to_f, 'depth' => t['wire_depth'].to_f,
                'name' => t['wire_name'].to_s.strip.empty? ? 'SOI DÂY' : t['wire_name'].to_s.strip)
         .merge(margins)
      end

      # Holes "Số lượng" > 1: a row along the second edge, "Khoảng cách tâm" apart.
      # (ids are given when the marks are stored)
      def hole_row(template, part, side, place)
        count = [template['count'].to_i, 1].max
        count.times.map do |i|
          from_template(template, 'g0', part, side, place.merge(offset2: place[:offset2].to_f + i * template['pitch'].to_f))
        end
      end

      # The link data HP Gcode reads (like a OneClick link's config_data):
      # tool, depth, passes and cut type straight from the template.
      def gcode_config(m)
        tool = m['tool'].to_s.strip
        cfg = { 'name' => m['name'], 'toolName' => tool, 'cutDepth' => m['depth'], 'cutPass' => m['passes'],
                'cutType' => GCODE_CUT.fetch(m['cut'], 'pocket'), 'hp_source' => 'HP Rãnh Nhanh' }
        cfg['toolNumber'] = Regexp.last_match(1).to_i if tool =~ /\A[Tt]?(\d+)\z/
        if m['kind'] == 'hole'
          cfg['diameter'] = m['diameter'] || m['cutter']
        else
          cfg['tool_diameter'] = m['cutter']
        end
        cfg
      end

      # HP Gcode link type: a groove is a "chanel" link, a hole a "khoan_moi" link.
      def gcode_type(m)
        m['kind'] == 'hole' ? 'khoan_moi' : 'chanel'
      end

      # The point a mark is placed at (hole centre, custom groove anchor), in
      # board coordinates on its face; nil for grooves and doors.
      def anchor(board, m)
        s = shape(board, m)
        return nil unless s[:center]
        p = [0.0, 0.0, 0.0]
        p[s[:thick]] = s[:plane]
        s[:center].each { |ax, v| p[ax] = v }
        p
      end

      def next_id(list)
        "g#{(list.map { |e| e['id'][1..].to_i }.max || 0) + 1}"
      end
    end
  end
end
