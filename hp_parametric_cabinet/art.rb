# encoding: UTF-8
module HP
  module ParametricCabinet
    # Picture outlines for "Rãnh tùy chỉnh" (tay nắm gỗ hình con vật, mặt
    # trăng, ngôi sao…): each is one closed outline, centred and fitted in a
    # 100 × 100 box (aspect kept), y up. A profile of type "art" scales it to
    # its Rộng × Cao. Most animals are built as the outline of overlapping
    # ellipses (body, head, ears, legs) seen from one centre point.
    module Art
      # [cx, cy, rx, ry, rotation°]
      SHAPES = {
        'Ngôi sao' => :star,
        'Trái tim' => :heart,
        'Mặt trăng' => :moon,
        'Đám mây' => [[0, -14, 44, 12, 0], [-24, -2, 20, 20, 0], [2, 10, 26, 26, 0], [26, -2, 19, 19, 0]],
        'Gấu' => [[0, -6, 38, 36, 0], [-31, 27, 16, 16, 0], [31, 27, 16, 16, 0]],
        'Thỏ' => [[0, -22, 33, 29, 0], [-15, 20, 12, 30, -14], [15, 20, 12, 30, 14]],
        'Sư tử' => [[0, 0, 30, 30, 0]] + 14.times.map { |i| a = 2 * Math::PI * i / 14; [33 * Math.cos(a), 33 * Math.sin(a), 11, 11, 0] },
        'Voi' => [[8, 0, 34, 24, 0], [-26, 8, 20, 20, 0], [-16, 10, 14, 19, 0], [-44, -10, 6, 18, 18],
                  [-8, -24, 7, 10, 0], [26, -24, 7, 10, 0], [43, 4, 8, 3, -30]],
        'Hà mã' => [[6, 0, 38, 22, 0], [-30, 4, 18, 16, 0], [-44, -2, 10, 13, 0], [-31, 20, 5, 5, 0], [-21, 19, 5, 5, 0],
                    [-12, -20, 7, 9, 0], [24, -20, 7, 9, 0]],
        'Cá voi' => [[-6, 0, 42, 22, 0], [32, 8, 14, 7, 45], [40, 22, 14, 6, -25], [44, 16, 8, 10, 0]],
        'Rùa' => [[0, 4, 34, 24, 0], [-40, 0, 11, 8, 0], [-20, -18, 8, 8, 0], [20, -18, 8, 8, 0], [38, -2, 7, 3, -10]],
        'Hươu cao cổ' => [[14, -4, 27, 15, 0], [-6, 20, 8, 27, 28], [-21, 44, 13, 7, 25], [-15, 53, 3, 7, -10],
                         [0, -24, 5, 16, 0], [12, -24, 5, 16, 0], [24, -24, 5, 16, 0], [34, -24, 5, 16, 0], [42, 2, 10, 3, -40]]
      }.freeze
      # The centre the ellipse outlines are seen from (inside every part).
      CENTRES = { 'Thỏ' => [0, -10], 'Cá voi' => [0, 2], 'Voi' => [4, 0], 'Hà mã' => [0, 0], 'Hươu cao cổ' => [12, -2], 'Đám mây' => [0, -4] }.freeze
      module_function

      def names
        SHAPES.keys
      end

      # Unit outline (fitted in 100 × 100, centred), cached.
      def outline(name)
        @cache ||= {}
        @cache[name] ||= fit(raw(name))
      end

      def raw(name)
        spec = SHAPES.fetch(name) { raise ArgumentError, "Không có hình mẫu #{name}." }
        case spec
        when :star then 10.times.map { |i| a = Math::PI / 2 + Math::PI * i / 5; r = i.even? ? 50 : 21; [r * Math.cos(a), r * Math.sin(a)] }
        when :heart
          160.times.map { |i| t = 2 * Math::PI * i / 160; [16 * Math.sin(t)**3, 13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t)] }
        when :moon then crescent
        else union(spec, CENTRES.fetch(name, [0, 0]))
        end
      end

      def fit(points)
        xs, ys = points.transpose
        cx = (xs.min + xs.max) / 2.0
        cy = (ys.min + ys.max) / 2.0
        k = 100.0 / [xs.max - xs.min, ys.max - ys.min].max
        points.map { |x, y| [((x - cx) * k).round(3), ((y - cy) * k).round(3)] }
      end

      # Outline of overlapping ellipses: along each direction from the centre,
      # the farthest ellipse boundary.
      def union(ellipses, centre, samples = 288)
        ox, oy = centre
        samples.times.filter_map do |i|
          a = 2 * Math::PI * i / samples
          dx = Math.cos(a)
          dy = Math.sin(a)
          far = ellipses.filter_map do |cx, cy, rx, ry, rot|
            t = rot * Math::PI / 180
            px = (ox - cx) * Math.cos(t) + (oy - cy) * Math.sin(t)
            py = -(ox - cx) * Math.sin(t) + (oy - cy) * Math.cos(t)
            vx = dx * Math.cos(t) + dy * Math.sin(t)
            vy = -dx * Math.sin(t) + dy * Math.cos(t)
            qa = (vx / rx)**2 + (vy / ry)**2
            qb = 2 * (px * vx / rx**2 + py * vy / ry**2)
            qc = (px / rx)**2 + (py / ry)**2 - 1
            disc = qb * qb - 4 * qa * qc
            next if disc.negative?
            root = (-qb + Math.sqrt(disc)) / (2 * qa)
            root.positive? ? root : nil
          end.max
          far && [ox + dx * far, oy + dy * far]
        end
      end

      # Moon: a circle minus an offset circle.
      def crescent(n = 240)
        outer = n.times.map { |i| a = 2 * Math::PI * i / n; [50 * Math.cos(a), 50 * Math.sin(a)] }
        inside = ->(x, y) { (x - 22)**2 + (y - 10)**2 < 44**2 }
        start = outer.each_index.find { |i| inside.call(*outer[i - 1]) && !inside.call(*outer[i]) }
        arc = outer.rotate(start).take_while { |x, y| !inside.call(x, y) }
        inner = n.times.map { |i| a = 2 * Math::PI * i / n; [22 + 44 * Math.cos(a), 10 + 44 * Math.sin(a)] }
        cut = inner.select { |x, y| x * x + y * y < 50**2 }
        first = inner.each_index.find { |i| inner[i - 1][0]**2 + inner[i - 1][1]**2 >= 50**2 && inner[i][0]**2 + inner[i][1]**2 < 50**2 }
        cut = inner.rotate(first).take_while { |x, y| x * x + y * y < 50**2 } if first
        tail = arc.last
        cut = cut.reverse if (cut.first[0] - tail[0])**2 + (cut.first[1] - tail[1])**2 > (cut.last[0] - tail[0])**2 + (cut.last[1] - tail[1])**2
        arc + cut
      end
    end
  end
end
