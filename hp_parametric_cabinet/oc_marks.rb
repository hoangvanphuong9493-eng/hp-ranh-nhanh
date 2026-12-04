# encoding: UTF-8
require 'json'
require 'digest'
require_relative 'marks'
module HP
  module ParametricCabinet
    # Free grooves on OneClick cabinets.
    #
    # OneClick objects are only READ (fuji_dict sheet_type / sheet_id / name and
    # the panel bounds). Nothing is written into a OneClick group. The marks and
    # their drawing live in an HP overlay group placed next to the OneClick frame
    # (same parent, same transformation). A mark refers to its panel by
    # OneClick's sheet_id (then fuji_oneclick_id, then type + name), so when
    # OneClick rebuilds the cabinet the overlay is redrawn on the new panels.
    # Each groove name gets its own layer ("HP RÃNH LED", "HP RÃNH TÙY CHỈNH"…) inside
    # the layer folder "HP RÃNH TỰ DO" (layer folders: SketchUp 2021+).
    module GrooveLayers
      FOLDER = 'HP RÃNH TỰ DO'.freeze
      module_function

      def name_for(mark_name)
        text = mark_name.to_s.strip
        text = 'RÃNH' if text.empty?
        text.match?(/\AHP\s/i) ? text : "HP #{text}"
      end

      def layer(model, mark_name, folder_name = FOLDER)
        layers = model.layers
        name = name_for(mark_name)
        layer = layers[name] || layers.add(name)
        folder_name = folder_name.to_s.strip.empty? ? FOLDER : folder_name.to_s.strip
        if layers.respond_to?(:add_folder) && layer.respond_to?(:folder) && layer.folder.nil?
          folder = layers.folders.find { |f| f.name == folder_name } || layers.add_folder(folder_name)
          folder.add_layer(layer)
        end
        layer
      rescue StandardError
        layer
      end
    end

    module OcMarks
      FUJI = 'fuji_dict'.freeze
      ANCHOR = 2 # how the groove group keeps itself (see redraw)
      module_function

      # OneClick data on the instance, or on its definition (components).
      def fuji(entity, key)
        value = entity.get_attribute(FUJI, key)
        value.nil? && entity.respond_to?(:definition) ? entity.definition.get_attribute(FUJI, key) : value
      rescue StandardError
        nil
      end

      def instance?(entity)
        entity.is_a?(Sketchup::Group) || entity.is_a?(Sketchup::ComponentInstance)
      end

      def frame?(entity)
        instance?(entity) && entity.valid? && fuji(entity, 'comp_type') == 'FujiFrame'
      end

      # Thickest a single board can be (mm); a "panel" thicker than this is a
      # container (khung cánh, ngăn…) and is walked into instead.
      MAX_BOARD = 60.0

      def holds_panels?(entity)
        entity.definition.entities.any? { |c| instance?(c) && (fuji(c, 'sheet_type') || fuji(c, 'comp_type')) }
      end

      def overlay?(entity)
        entity.is_a?(Sketchup::Group) && entity.valid? && entity.get_attribute(DICT, 'oc_overlay', false)
      end

      # Shown on screen: not hidden, tag (and its tag folders) visible.
      def visible?(entity)
        return false if entity.hidden?
        layer = entity.layer
        return false if layer && !layer.visible?
        folder = layer.respond_to?(:folder) ? layer.folder : nil
        while folder
          return false if folder.respond_to?(:visible?) && !folder.visible?
          folder = folder.respond_to?(:folder) ? folder.folder : nil
        end
        true
      end

      # Panels of a OneClick frame as boxes in frame coordinates (mm). Read-only.
      # Walks every level: shelves and dividers can sit in sub-frames ("chia
      # khung", khung cánh) or plain groups inside the frame. visible_only skips
      # what is hidden (hidden doors must not block the tool), but grooves are
      # always matched against all panels.
      def panels(frame, visible_only = false)
        out = []
        used = Hash.new(0)
        walk = lambda do |entities, transform, depth|
          entities.each do |e|
            next unless instance?(e)
            next if visible_only && !visible?(e)
            t = transform * e.transformation
            next unless invertible?(t) # flattened (hidden) part: not a board, nothing inside read
            sheet = fuji(e, 'sheet_type')
            box = nil
            if sheet
              lo, size, rot, aabb = measure(e, t)
              box = [lo, size] unless size.min > MAX_BOARD || holds_panels?(e)
            elsif e.is_a?(Sketchup::Group) && manual_board?(e)
              # A board drawn by hand (a plain group) inside the cabinet.
              lo, size, rot, aabb = measure(e, t)
              sheet = MANUAL
              hand = true
            end
            if box || hand
              lo, size = box if box
              sheet_id = fuji(e, 'sheet_id')
              oc_id = fuji(e, 'fuji_oneclick_id')
              key = sheet_id || (oc_id && "oc#{oc_id}") || "#{sheet}_#{e.name}"
              id = "oc:#{key.to_s.gsub(/[^\w.\-]/, '_')}"[0, 110]
              id = "hp:#{e.persistent_id}" if hand
              used[id] += 1
              id = "#{id}.#{used[id]}" if used[id] > 1 # same panel component placed twice
              extra = rot ? { rot: rot, aabb: aabb } : {}
              out << { id: id, name: e.name.to_s.empty? ? (hand ? 'Tấm vẽ tay' : sheet) : e.name, origin: lo, size: size, role: hand ? 'manual' : 'oc', entity: e, transform: t, **extra,
                       panel: { 'sheet_id' => sheet_id, 'oc_id' => oc_id, 'sheet_type' => sheet, 'name' => e.name.to_s } }
            elsif depth < 10 && (e.is_a?(Sketchup::Group) || fuji(e, 'comp_type'))
              # FujiSubFrame (back, khung cánh…), nested frames, plain groups:
              # shelves can sit at any level. Components without OneClick data
              # (handles, hinges, imported models) are never walked: they can
              # hold huge meshes.
              walk.call(e.definition.entities, t, depth + 1)
            end
          end
        end
        # A board drawn by hand standing on its own: it is its own "cabinet".
        return [own_board(frame)].compact unless frame?(frame)
        walk.call(frame.definition.entities, Geom::Transformation.new, 0)
        out
      end

      # ------------------------------------------------ boards drawn by hand
      # A group / component drawn by hand (no OneClick data) whose own faces
      # make a board: at least 6 faces, 1–60 mm thick, 20 mm or more long.
      # Quick grooves, holes and custom grooves work on it as on a OneClick
      # board; standing alone it is its own "cabinet" (its marks are kept in
      # a groove group next to it, as for a cabinet).
      MANUAL = 'HP_MANUAL'.freeze

      def manual_board?(entity)
        return false unless instance?(entity) && entity.valid?
        return false if overlay?(entity) || groove?(entity) || frame?(entity)
        return false if entity.attribute_dictionary('fuji_dict') || entity.definition.attribute_dictionary('fuji_dict')
        ents = entity.definition.entities
        return false if ents.length > 3000
        faces = ents.grep(Sketchup::Face)
        return false if faces.size < 6 || faces.size > 400
        return false if ents.any? { |c| instance?(c) && (fuji(c, 'sheet_type') || fuji(c, 'comp_type')) }
        _lo, size, = measure(entity, unscale(entity))
        size.min.between?(1.0, MAX_BOARD) && size.max >= 20.0
      rescue StandardError
        false
      end

      # A OneClick board left standing alone (its cabinet exploded): no
      # cabinet to follow any more, so it is its own "cabinet", as a board
      # drawn by hand.
      def loose_panel?(entity)
        return false unless instance?(entity) && entity.valid? && fuji(entity, 'sheet_type')
        return false if overlay?(entity) || groove?(entity) || frame?(entity) || holds_panels?(entity)
        ents = entity.definition.entities
        return false if ents.length > 6000
        return false if ents.grep(Sketchup::Face).size < 6
        _lo, size, = measure(entity, unscale(entity))
        size.min.between?(1.0, MAX_BOARD) && size.max >= 20.0
      rescue StandardError
        false
      end

      # A board standing alone: drawn by hand, or a OneClick board out of its cabinet.
      def board_host?(entity)
        manual_board?(entity) || loose_panel?(entity)
      end

      def host?(entity)
        frame?(entity) || board_host?(entity)
      end

      # Groups worth looking into for cabinets / boards: plain groups and
      # OneClick sub-frames left by an exploded cabinet (never a board, a
      # cabinet or a groove group).
      def walkable?(entity)
        return false if overlay?(entity) || groove?(entity) || frame?(entity)
        !fuji(entity, 'sheet_type')
      end

      # Where a host keeps its groove group: [entities, placement]. A OneClick
      # cabinet: next to it. A hand-drawn board: at the top of the model,
      # placed as the board is in the model — a cabinet group made again by
      # its own tool (contents cleared) must not take the groove data with it.
      # (A board inside a component used several times stays next to itself.)
      def home(host)
        return [host.parent.entities, host.transformation] if frame?(host)
        chain = path_up(host)
        return [host.parent.entities, host.transformation] unless chain
        place = chain.reverse.inject(Geom::Transformation.new) { |t, e| t * e.transformation }
        [host.model.entities, place]
      end

      # Instances from the host up to the model (host first), or nil when a
      # group / component on the way is used more than once.
      def path_up(host)
        chain = [host]
        e = host
        10.times do
          parent = e.parent
          list = parent.respond_to?(:instances) ? parent.instances.to_a : []
          return chain if list.empty? # the model
          return nil if list.size > 1
          e = list.first
          chain << e
        end
        nil
      rescue StandardError
        nil
      end

      # A groove group not where it belongs (a hand-drawn board's group left
      # inside the cabinet group by 1.6.2–1.6.3): moved there, with all its
      # data; the board's groove groups are handed over to it.
      def rehome(frame, overlay)
        entities, place = home(frame)
        return overlay if overlay.parent.equal?(entities) || overlay.parent.entities.equal?(entities)
        fresh = entities.add_group
        fresh.name = overlay.name
        fresh.transformation = place
        (overlay.attribute_dictionaries || {}).each do |dict|
          name, pairs = dict.is_a?(Array) ? dict : [dict.name, dict.keys.map { |k| [k, dict[k]] }]
          next unless name == DICT
          pairs.each { |k, v| fresh.set_attribute(DICT, k, v) }
        end
        frame.definition.entities.grep(Sketchup::Group).each do |g|
          g.set_attribute(DICT, 'overlay_pid', fresh.persistent_id) if g.get_attribute(DICT, 'overlay_pid') == overlay.persistent_id
        end
        overlay.erase! if overlay.valid?
        register(fresh)
        fresh
      rescue StandardError
        overlay
      end

      # Middle of a hand-drawn board in the model (mm).
      def world_center(host)
        chain = path_up(host) || [host]
        t = chain.reverse.inject(Geom::Transformation.new) { |m, e| m * e.transformation }
        host.definition.bounds.center.transform(t).to_a.map { |v| (v.to_f * 25.4).round(2) }
      end

      # A hand-drawn board made again (its cabinet tool replaced it, maybe at
      # another size): a board of the same name, not followed by another
      # groove group, nearest to where it was (within 1,5 m). Read only.
      def board_again(overlay)
        name = overlay.get_attribute(DICT, 'host_name').to_s
        at = Array(overlay.get_attribute(DICT, 'host_at')).map(&:to_f)
        return nil if at.size != 3
        model = overlay.model
        taken = model_overlays(model).reject { |g| g.equal?(overlay) }.map { |g| g.get_attribute(DICT, 'frame_pid') }
        found = []
        walk = lambda do |entities, depth|
          entities.each do |e|
            next unless instance?(e) && e.valid?
            next if overlay?(e) || groove?(e) || frame?(e)
            if board_host?(e)
              found << e unless taken.include?(e.persistent_id)
            elsif depth < 8 && walkable?(e)
              walk.call(e.definition.entities, depth + 1)
            end
          end
        end
        walk.call(model.entities, 0)
        key = ->(n) { n.to_s.sub(/\A\s*\[\d+\]\s*/, '').strip.downcase }
        same = found.select { |e| e.name.to_s.strip == name.strip }
        same = found.select { |e| key.call(e.name) == key.call(name) } if same.empty?
        same = found if name.strip.empty?
        best = same.min_by { |e| dist(world_center(e), at) }
        best && dist(world_center(best), at) <= (name.strip.empty? ? 50.0 : 1500.0) ? best : nil
      rescue StandardError
        nil
      end

      def dist(a, b)
        Math.sqrt(3.times.sum { |i| (a[i].to_f - b[i].to_f)**2 })
      end

      def model_overlays(model)
        (@overlays || []).select { |o| o.valid? && o.model == model }
      end

      # The scaling of an instance (the Scale tool): a hand-drawn board is
      # measured in its own axes at its real size.
      def unscale(entity)
        a = entity.transformation.to_a
        len = ->(i) { Math.sqrt(a[i]**2 + a[i + 1]**2 + a[i + 2]**2) }
        Geom::Transformation.scaling(len.call(0), len.call(4), len.call(8))
      end

      # The one board of a hand-drawn board standing alone.
      def own_board(host)
        t = unscale(host)
        lo, size, rot, aabb = measure(host, t)
        return nil if size.min > MAX_BOARD || size.min < 1.0
        name = host.name.to_s.empty? ? 'Tấm vẽ tay' : host.name.to_s
        board = { id: 'hp:board', name: name, origin: lo, size: size, role: 'manual', entity: host, transform: t,
                  panel: { 'sheet_id' => fuji(host, 'sheet_id'), 'oc_id' => fuji(host, 'fuji_oneclick_id'),
                           'sheet_type' => fuji(host, 'sheet_type') || MANUAL, 'name' => host.name.to_s } }
        rot ? board.merge(rot: rot, aabb: aabb) : board
      end

      # Box of a board from its own faces (grooves and other marks placed
      # inside it never change its size): [lo, size, rot, aabb] in the
      # coordinates `t` leads to (mm); rot / aabb only for a sloped board.
      def measure(e, t)
        faces = e.definition.entities.grep(Sketchup::Face)
        points = faces.flat_map { |f| f.vertices.map(&:position) }
        points = 8.times.map { |i| e.definition.bounds.corner(i) } if points.empty?
        corners = points.map { |p| p.transform(t).to_a.map { |v| v.to_f * 25.4 } }
        lo = 3.times.map { |i| corners.map { |c| c[i] }.min.round(4) }
        hi = 3.times.map { |i| corners.map { |c| c[i] }.max.round(4) }
        size = hi.each_with_index.map { |v, i| v - lo[i] }
        # A sloped board (its faces not square to the cabinet): measured
        # along its own axes, else its box is far too big to be a board.
        return [lo, size, nil, nil] if faces.empty? || square?(faces, t)
        lo_s, size_s, rot = sloped_box(faces, t, corners)
        [lo_s, size_s, rot, [lo, size]]
      end

      # SketchUp 2026: Transformation#inverse (and setting such a
      # transformation) raises for a transformation that flattens an axis to
      # zero. OneClick may keep a hidden part that way: it is not a board, and
      # nothing inside it is read; a cabinet like that is not redrawn.
      def invertible?(t)
        a = t.to_a
        det = a[0] * (a[5] * a[10] - a[6] * a[9]) + a[1] * (a[6] * a[8] - a[4] * a[10]) + a[2] * (a[4] * a[9] - a[5] * a[8])
        det.abs > 1e-12
      rescue StandardError
        false
      end

      # Every face of the board square to the cabinet axes (the usual case).
      def square?(faces, t)
        areas = faces.map { |f| loop_area(f.outer_loop) }
        big = areas.max.to_f
        faces.each_with_index.all? do |f, i|
          next true if areas[i] < big * 0.05 # walls of an opening, small bevels…
          n = f.normal.transform(t)
          l = n.length.to_f
          l < 1e-9 || [n.x, n.y, n.z].map { |c| (c.to_f / l).abs }.max > 0.999
        end
      end

      # Area of a loop (its own units), by Newell's formula.
      def loop_area(loop)
        pts = loop.vertices.map { |v| v.position.to_a.map(&:to_f) }
        n = [0.0, 0.0, 0.0]
        pts.each_with_index do |p, i|
          q = pts[(i + 1) % pts.size]
          n[0] += (p[1] - q[1]) * (p[2] + q[2])
          n[1] += (p[2] - q[2]) * (p[0] + q[0])
          n[2] += (p[0] - q[0]) * (p[1] + q[1])
        end
        Math.sqrt(n.sum { |c| c * c }) / 2.0
      end

      # Box of a sloped board along its own axes: [corner (frame mm), size,
      # rot]. Thickness = across its biggest face; length along that face's
      # longest edge. Each own axis is given to the cabinet axis it is closest
      # to (so trái / phải / trước / sau / dưới / trên still read naturally).
      def sloped_box(faces, t, corners)
        mm = ->(p) { p.transform(t).to_a.map { |v| v.to_f * 25.4 } }
        sub = ->(a, b) { 3.times.map { |i| a[i] - b[i] } }
        dot = ->(a, b) { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
        cross = ->(a, b) { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
        unit = ->(a) { l = Math.sqrt(dot.call(a, a)); l < 1e-12 ? nil : a.map { |v| v / l } }
        newell = lambda do |pts|
          n = [0.0, 0.0, 0.0]
          pts.each_with_index do |p, i|
            q = pts[(i + 1) % pts.size]
            n[0] += (p[1] - q[1]) * (p[2] + q[2])
            n[1] += (p[2] - q[2]) * (p[0] + q[0])
            n[2] += (p[0] - q[0]) * (p[1] + q[1])
          end
          n
        end
        loops = faces.map { |f| f.outer_loop.vertices.map { |v| mm.call(v.position) } }
        biggest = loops.max_by { |pts| Math.sqrt(dot.call(newell.call(pts), newell.call(pts))) }
        n = unit.call(newell.call(biggest))
        a, b = biggest.each_with_index.map { |p, i| [p, biggest[(i + 1) % biggest.size]] }.max_by { |p, q| dot.call(sub.call(q, p), sub.call(q, p)) }
        e = sub.call(b, a)
        u = unit.call(sub.call(e, n.map { |v| v * dot.call(e, n) }))
        v = unit.call(cross.call(n, u))
        basis = [u, v, n]
        rot = Array.new(3)
        taken = {}
        basis.each_index.flat_map { |i| 3.times.map { |ax| [basis[i][ax].abs, i, ax] } }.sort_by { |score, _, _| -score }.each do |_, i, ax|
          next if taken[[:b, i]] || taken[[:a, ax]]
          vec = basis[i]
          vec = vec.map(&:-@) if vec[ax].negative?
          rot[ax] = vec.map { |x| x.round(9) }
          taken[[:b, i]] = taken[[:a, ax]] = true
        end
        local = corners.map { |c| rot.map { |r| dot.call(r, c) } }
        lo = 3.times.map { |i| local.map { |q| q[i] }.min }
        hi = 3.times.map { |i| local.map { |q| q[i] }.max }
        size = 3.times.map { |i| (hi[i] - lo[i]).round(4) }
        corner = 3.times.map { |k| rot.each_index.sum { |i| rot[i][k] * lo[i] }.round(4) }
        [corner, size, rot]
      end

      # Panel for a mark, also after OneClick rebuilt (new entities, same ids).
      def match(panels, mark)
        info = mark['panel'] || {}
        panels.find { |p| p[:id] == mark['part'] } ||
          (info['sheet_id'] && panels.find { |p| p[:panel]['sheet_id'] == info['sheet_id'] }) ||
          (info['oc_id'] && panels.find { |p| p[:panel]['oc_id'] == info['oc_id'] && p[:panel]['sheet_type'] == info['sheet_type'] && name_key(p[:panel]['name']) == name_key(info['name']) }) ||
          panels.find { |p| p[:panel]['sheet_type'] == info['sheet_type'] && p[:panel]['name'] == info['name'] }
      end

      # Board name without OneClick's running number: "[2]Hồi trái" → "hồi trái".
      def name_key(name)
        name.to_s.sub(/\A\s*\[\d+\]\s*/, '').strip.downcase
      end

      def frame_box(boxes)
        lo = 3.times.map { |i| boxes.map { |b| Marks.aabb(b)[0][i] }.min }
        hi = 3.times.map { |i| boxes.map { |b| Marks.aabb(b)[0][i] + Marks.aabb(b)[1][i] }.max }
        [lo, hi.each_with_index.map { |v, i| [v - lo[i], 1.0].max }]
      end

      # Middle of a board as a fraction of the cabinet (0..1 on each axis).
      def norm_center(board, fbox)
        lo, size = fbox
        o, s = Marks.aabb(board)
        3.times.map { |i| ((o[i] + s[i] / 2.0 - lo[i]) / size[i]).round(4) }
      end

      def panel_info(board, fbox)
        board[:panel].merge('nc' => norm_center(board, fbox), 'axis' => Marks.thickness_axis(board[:size]))
      end

      # How alike an old board (what a mark remembers) and a board of now are:
      # lower is closer, nil = cannot be the same board.
      def likeness(info, board, fbox)
        now = board[:panel]
        return nil if info['sheet_type'] && now['sheet_type'] && info['sheet_type'] != now['sheet_type']
        return nil if info['axis'] && info['axis'] != Marks.thickness_axis(board[:size])
        same_name = name_key(info['name']) == name_key(now['name']) && !name_key(info['name']).empty?
        if info['nc'].is_a?(Array) && info['nc'].size == 3
          d = Math.sqrt(norm_center(board, fbox).zip(info['nc']).sum { |a, b| (a - b.to_f)**2 })
          return nil if d > 0.2 # a board much farther away is another board
        else
          return nil unless same_name || info['sheet_type']
          d = 0.3
        end
        d + (same_name ? 0 : 0.3) - (info['oc_id'] && info['oc_id'] == now['oc_id'] ? 0.05 : 0)
      end

      # After OneClick changed the cabinet the boards may carry new ids, new
      # numbers ([n]) and new sizes. Each board a mark was on is found again —
      # by its ids, else the most alike board of the same kind and place
      # (each new board taken once) — and the mark is moved onto it, with
      # what it needs to be found next time.
      def reanchor(list, boxes)
        return list if boxes.empty? || list.empty?
        fbox = frame_box(boxes)
        parts = list.map { |m| m['part'] }.uniq
        infos = parts.to_h { |pid| [pid, (list.find { |m| m['part'] == pid }['panel'] || {})] }
        found = {}
        taken = {}
        parts.each do |pid|
          info = infos[pid]
          b = boxes.find { |p| p[:id] == pid } || (info['sheet_id'] && boxes.find { |p| p[:panel]['sheet_id'] == info['sheet_id'] })
          next unless b && !taken[b[:id]]
          found[pid] = b
          taken[b[:id]] = true
        end
        pairs = (parts - found.keys).flat_map do |pid|
          boxes.filter_map { |b| (score = likeness(infos[pid], b, fbox)) && [score, pid, b] unless taken[b[:id]] }
        end
        pairs.sort_by(&:first).each do |_score, pid, b|
          next if found[pid] || taken[b[:id]]
          found[pid] = b
          taken[b[:id]] = true
        end
        list.map do |m|
          b = found[m['part']]
          next m unless b
          info = panel_info(b, fbox)
          next m if m['part'] == b[:id] && m['panel'] == info
          m.merge('part' => b[:id], 'panel' => info)
        end
      end

      def overlay_for(frame, create = false)
        entities, place = home(frame)
        groups = entities.grep(Sketchup::Group).select { |g| overlay?(g) }
        overlay = groups.find { |g| g.get_attribute(DICT, 'frame_pid') == frame.persistent_id }
        # A hand-drawn board's groove group made by 1.6.2–1.6.3 sits next to
        # the board (inside its cabinet group): still used.
        unless overlay || frame?(frame)
          overlay = frame.parent.entities.grep(Sketchup::Group).find { |g| overlay?(g) && g.get_attribute(DICT, 'frame_pid') == frame.persistent_id }
        end
        # The cabinet made again by OneClick: its old groove group (left with
        # no cabinet, at the same place) is used, never a second one.
        overlay ||= groups.find do |g|
          old = (g.model.find_entity_by_persistent_id(g.get_attribute(DICT, 'frame_pid')) rescue nil)
          same_kind = (g.get_attribute(DICT, 'host_kind') == 'manual') == !frame?(frame)
          same_kind && !(old && host?(old)) && g.transformation.origin.distance(place.origin) < 0.04
        end
        overlay.set_attribute(DICT, 'frame_pid', frame.persistent_id) if overlay && create && overlay.get_attribute(DICT, 'frame_pid') != frame.persistent_id
        return overlay if overlay || !create
        overlay = entities.add_group
        overlay.transformation = place
        overlay.name = "HP Rãnh tự do — #{frame.name.to_s.empty? ? 'tủ OneClick' : frame.name}"
        overlay.set_attribute(DICT, 'oc_overlay', true)
        overlay.set_attribute(DICT, 'frame_pid', frame.persistent_id)
        overlay.set_attribute(DICT, 'marks', '[]')
        register(overlay)
        overlay
      end

      def marks(overlay)
        JSON.parse(overlay.get_attribute(DICT, 'marks', '[]'))
      rescue JSON::ParserError
        []
      end

      def frame_of(overlay)
        frame = overlay.model.find_entity_by_persistent_id(overlay.get_attribute(DICT, 'frame_pid'))
        return frame if frame && host?(frame)
        return board_again(overlay) if overlay.get_attribute(DICT, 'host_kind') == 'manual'
        # OneClick made the cabinet again as a new object: the one standing
        # where the cabinet was (the groove group keeps its placement), not
        # already followed by another groove group. Read only here; the new
        # id is written when the grooves are redrawn.
        entities = overlay.parent.respond_to?(:entities) ? overlay.parent.entities : nil
        return nil unless entities
        taken = entities.grep(Sketchup::Group).select { |g| !g.equal?(overlay) && overlay?(g) }.map { |g| g.get_attribute(DICT, 'frame_pid') }
        here = overlay.transformation.origin
        near = entities.select { |e| frame?(e) && !taken.include?(e.persistent_id) }.min_by { |e| e.transformation.origin.distance(here) }
        near && near.transformation.origin.distance(here) < 0.04 ? near : nil # within 1 mm
      rescue StandardError
        nil
      end

      # HP groove groups this overlay put inside a OneClick board.
      def own_grooves(board, overlay)
        board.definition.entities.grep(Sketchup::Group).select { |g| g.get_attribute(DICT, 'overlay_pid') == overlay.persistent_id }
      end

      # Changes when the cabinet moves, a board changes size, OneClick rebuilds
      # a board (new entity, grooves inside it gone) or the marks change.
      def signature(frame, list, boxes, overlay)
        used = list.map do |m|
          b = match(boxes, m)
          # Where each groove/hole group is: moved or copied by the user = changed.
          places = b && own_grooves(b[:entity], overlay).map { |g| [g.persistent_id] + g.transformation.origin.to_a.map { |v| v.to_f.round(5) } }
          b && [b[:origin], b[:size], b[:entity].persistent_id, places]
        end
        # Every board of the cabinet counts (also one without marks): a board
        # given a new id or put back by OneClick must lead to a redraw.
        all = boxes.map { |b| [b[:id], b[:origin], b[:size], b[:entity].persistent_id] }
        Digest::SHA1.hexdigest(JSON.generate([frame.persistent_id, frame.transformation.to_a.map { |v| v.round(6) }, used, list, all]))
      end

      # The board's own faces: unchanged as long as OneClick did not rebuild it.
      def face_token(board)
        Digest::SHA1.hexdigest(board.definition.entities.grep(Sketchup::Face).map(&:persistent_id).sort.join(','))
      end

      # Grooves whose group the user deleted from a board that OneClick did not
      # rebuild (same board, same faces): the user wants them gone.
      def prune_deleted(overlay, list, boxes)
        drawn = JSON.parse(overlay.get_attribute(DICT, 'drawn', '{}')) rescue {}
        list.reject do |m|
          seen = drawn[m['id']]
          board = seen && (b = match(boxes, m)) && b[:entity]
          next false unless board.is_a?(Sketchup::Group) && board.persistent_id == seen[0] && face_token(board) == seen[1]
          # Any of its groups deleted (Delete key) = the user removes the mark
          # (for a door style: the whole style, also the hole it made).
          own_grooves(board, overlay).count { |g| g.get_attribute(DICT, 'mark_id') == m['id'] } < (seen[3] || 1)
        end
      end

      # Where a hole group really is now: the centre of its circle, in the
      # coordinates of `board` (mm from the board's corner).
      def hole_center(group, board)
        points = group.entities.grep(Sketchup::Face).flat_map { |f| f.vertices.map(&:position) }
        return nil if points.empty?
        to_frame = board[:transform] * group.transformation
        frame = points.map { |p| p.transform(to_frame).to_a.map { |v| v.to_f * 25.4 } }
        Marks.to_local(board, 3.times.map { |i| frame.sum { |p| p[i] } / frame.size })
      end

      # A mark after the user moved its group on `board`: a hole takes the two
      # nearest edges at its new centre (also on another board it was pasted
      # into), a groove keeps its edge and moves across by `delta` (mm).
      def moved_mark(board, m, group, delta)
        return nil if m['kind'] == 'door' # a door style belongs to the door edges
        if m['kind'] == 'shape'
          return nil unless m['part'] == board[:id]
          point = Marks.anchor(board, m)
          return nil unless point
          (0..2).each { |i| point[i] += delta[i] unless i == Marks.thickness_axis(board[:size]) }
          place = Marks.placement(board, point)
          return m.merge('edge' => place[:edge], 'offset' => place[:offset].round(1), 'edge2' => place[:edge2], 'offset2' => place[:offset2].round(1))
        end
        if m['kind'] == 'hole'
          point = hole_center(group, board)
          return nil unless point
          thick = Marks.thickness_axis(board[:size])
          place = Marks.placement(board, point)
          return m.merge('part' => board[:id], 'panel' => board[:panel], 'side' => point[thick] > board[:size][thick] / 2.0 ? 'high' : 'low',
                         'edge' => place[:edge], 'offset' => place[:offset].round(1), 'edge2' => place[:edge2], 'offset2' => place[:offset2].round(1))
        end
        return nil unless m['part'] == board[:id] # a groove stays on its board
        axis, high = m['edge']
        m.merge('offset' => [(m['offset'] + (high ? -delta[axis] : delta[axis])).round(1), 0.0].max)
      end

      # Groups the user moved (Move) or copied (Move + Ctrl, copy/paste) inside
      # a board: the marks take the new places, copies become new marks, so the
      # next redraw puts them exactly where the user left them.
      def absorb_moves(overlay, list, boxes)
        drawn = JSON.parse(overlay.get_attribute(DICT, 'drawn', '{}')) rescue {}
        out = list.map(&:dup)
        extra = []
        boxes.each do |b|
          groups = own_grooves(b[:entity], overlay).group_by { |g| g.get_attribute(DICT, 'mark_id') }
          groups.each do |id, found|
            index = out.index { |m| m['id'] == id }
            next unless index
            # Only a groove / hole moved by the user counts: the board must be
            # the same one, with the same faces and the same size as when it
            # was drawn. OneClick resizing a board (and anything inside it)
            # is not a move — the marks are redrawn from their edges instead.
            seen = drawn[id]
            next unless seen && seen[0] == b[:entity].persistent_id && seen[1] == face_token(b[:entity])
            box = (JSON.parse(found.first.get_attribute(DICT, 'free_groove', '{}'))['panel_box_mm'] rescue nil)
            next unless box && box.flatten.zip(b[:origin] + b[:size]).all? { |x, y| (x.to_f - y.to_f).abs < 0.05 }
            original = found.find { |g| drawn[id] && drawn[id][2] == g.persistent_id } || found.first
            base = list.find { |m| m['id'] == id }
            found.each do |g|
              # A groove stretched, moved along or turned by hand (1.6.7): the
              # mark takes what the hand changed (measured against the mark
              # the group was drawn from — the list may be newer: Sửa rãnh).
              edited = base && (hand_edit(b, base, out[index], g) rescue nil)
              if edited
                g.equal?(original) ? out[index] = edited : extra << edited
                next
              end
              delta = Marks.vec_local(b, Geom::Vector3d.new(*g.transformation.origin.to_a).transform(b[:transform]).to_a.map { |v| v.to_f * 25.4 })
              still = delta.all? { |v| v.abs < 0.01 }
              next if g.equal?(original) && still
              moved = (moved_mark(b, out[index], g, delta) rescue nil)
              next unless moved
              g.equal?(original) ? out[index] = moved : extra << moved
            end
          end
        end
        extra.each { |m| out << m.merge('id' => Marks.next_id(out)) }
        out
      end

      # ------------------------------------- rãnh co kéo / dời bằng tay (1.6.7)
      EDIT_TOL = 0.05 # mm

      # `mark` (the list's) with what the user changed by hand on `group`, a
      # groove of `base`: nil when nothing was (the group still shows the
      # mark it was drawn from) or it cannot be taken in.
      def hand_edit(board, base, mark, group)
        return nil unless base.fetch('kind', 'groove') == 'groove' && !base['wire_of']
        drawn = JSON.parse(group.get_attribute(DICT, 'free_groove', '{}')) rescue nil
        return nil unless drawn.is_a?(Hash) && drawn.fetch('kind', 'groove') == 'groove' && !drawn['wire_of']
        drawn = Marks.normalize([drawn.reject { |k, _| %w[panel_box_mm element].include?(k) }.merge('id' => base['id'], 'part' => base['part'])]).first
        edited = edited_groove(board, drawn, group)
        return nil unless edited
        changed = edited.reject { |k, v| drawn[k] == v }
        fresh = Marks.normalize([mark.merge(changed)]).first
        Marks.shape(board, fresh) # the hand's change on a newer mark must still make a groove
        fresh
      rescue ArgumentError
        edited
      end

      # The rectangle a groove group shows now, in board coordinates (mm):
      # { axis => [lo, hi] } for the two face axes. nil when its faces are not
      # one flat rectangle square to the board (bent, tilted, turned at an angle).
      def groove_rect(group, board)
        points = group.entities.grep(Sketchup::Face).flat_map { |f| f.vertices.map(&:position) }
        return nil if points.size < 4
        to_frame = board[:transform] * group.transformation
        local = points.map { |p| Marks.to_local(board, p.transform(to_frame).to_a.map { |v| v.to_f * 25.4 }) }
        thick = Marks.thickness_axis(board[:size])
        lo, hi = local.map { |p| p[thick] }.minmax
        return nil if hi - lo > 0.5
        u, v = [0, 1, 2] - [thick]
        rect = { u => local.map { |p| p[u] }.minmax, v => local.map { |p| p[v] }.minmax }
        return nil if rect.values.any? { |a, b| b - a < 0.1 }
        on_side = ->(p, ax) { rect[ax].any? { |e| (p[ax] - e).abs < EDIT_TOL } }
        return nil unless local.all? { |p| on_side.call(p, u) || on_side.call(p, v) }
        corners = rect[u].product(rect[v])
        return nil unless corners.all? { |cu, cv| local.any? { |p| (p[u] - cu).abs < EDIT_TOL && (p[v] - cv).abs < EDIT_TOL } }
        rect
      end

      # A groove the user stretched, moved or turned a quarter (Move, Scale,
      # Rotate on its group, or its edges dragged inside it): the mark that
      # draws what is there now. nil when nothing changed, or when it cannot
      # be a groove of this board (then the earlier rules apply).
      def edited_groove(board, m, group)
        return nil unless m['kind'] == 'groove' && !m['wire_of'] && m['part'] == board[:id]
        rect = groove_rect(group, board)
        shape = rect && (Marks.shape(board, m) rescue nil)
        return nil unless shape && shape[:kind] == 'rect'
        was = shape[:ranges] # as drawn: the real cut, also past the board edge
        axis, high = m['edge']
        along = (was.keys - [axis]).first
        return nil unless along && rect.key?(axis) && rect.key?(along)
        same = ->(x, y) { (x - y).abs < EDIT_TOL }
        return nil if rect.all? { |ax, (a, b)| same.call(a, was[ax][0]) && same.call(b, was[ax][1]) }
        size = board[:size]
        span = ->(r) { r[1] - r[0] }
        low_min = Marks::MARGIN_RANGE[0]
        out = m.dup
        turned = !same.call(span.call(rect[axis]), span.call(was[axis])) &&
                 same.call(span.call(rect[axis]), span.call(was[along])) && same.call(span.call(rect[along]), span.call(was[axis]))
        if turned
          # A quarter turn: it runs the other way, from the nearer edge.
          axis, along = along, axis
          c0, c1 = rect[axis]
          high = size[axis] - c1 < c0
          out['edge'] = [axis, high]
          out['offset'] = [(high ? size[axis] - c1 : c0).round(1), 0.0].max
        else
          c0, c1 = rect[axis]
          unless same.call(c0, was[axis][0]) && same.call(c1, was[axis][1])
            # Wider / narrower (else just moved across: a width of 0 = cutter stays 0).
            out['width'] = (c1 - c0).round(1) unless same.call(c1 - c0, span.call(was[axis]))
            out['offset'] = [(high ? size[axis] - c1 : c0).round(1), 0.0].max
          end
        end
        # The ends: an end the user did not touch keeps its value.
        low_key, high_key = Marks::END_KEYS[along]
        a0, a1 = rect[along]
        f0, f1 = turned ? [nil, nil] : was[along]
        out[low_key] = [a0.round(1), low_min].max unless f0 && same.call(a0, f0)
        out[high_key] = [(size[along] - a1).round(1), low_min].max unless f1 && same.call(a1, f1)
        fresh = Marks.normalize([out]).first
        Marks.shape(board, fresh)
        fresh
      rescue ArgumentError
        nil
      end

      # What the groove groups look like now (place, scale, turn, their own
      # lines): a groove stretched or moved by hand is taken in at the next
      # check, before anything else (OneClick resizing the cabinet…) loses it.
      def shapes_token(list, boxes, overlay)
        groups = list.filter_map { |m| match(boxes, m) }.map { |b| b[:entity] }.uniq.flat_map { |e| own_grooves(e, overlay) }
        Digest::SHA1.hexdigest(JSON.generate(groups.map do |g|
          bb = g.definition.bounds
          [g.persistent_id, g.transformation.to_a.map { |v| v.to_f.round(6) }, bb.min.to_a.map { |v| v.to_f.round(5) }, bb.max.to_a.map { |v| v.to_f.round(5) }]
        end))
      end

      # The overlay (data) of an HP groove group placed inside a board.
      def overlay_of_groove(group)
        pid = group.get_attribute(DICT, 'overlay_pid')
        overlay = pid && group.model.find_entity_by_persistent_id(pid)
        overlay && overlay.valid? && overlay?(overlay) ? overlay : nil
      end

      def groove?(entity)
        entity.is_a?(Sketchup::Group) && entity.valid? && entity.get_attribute(DICT, 'free_groove')
      end

      # Delete the selected HP groove groups (and their data).
      def delete_grooves(groups)
        by_overlay = groups.select { |g| groove?(g) }.group_by { |g| overlay_of_groove(g) }
        by_overlay.delete(nil)
        return 0 if by_overlay.empty?
        count = 0
        operation('HP: Xóa rãnh') do
          by_overlay.each do |overlay, list|
            frame = frame_of(overlay)
            ids = list.map { |g| g.get_attribute(DICT, 'mark_id') }.compact
            kept = marks(overlay).reject { |m| ids.include?(m['id']) }
            count += marks(overlay).size - kept.size
            overlay.set_attribute(DICT, 'marks', JSON.generate(kept))
            frame ? redraw(frame, overlay, kept) : list.each { |g| g.erase! if g.valid? }
          end
        end
        count
      end

      LIFT = 0.05 # mm above the board face, so the groove top is never hidden

      # The groove as a flat, coloured face on the board face (no depth is cut
      # into the board; the depth is kept as data). points are in frame
      # coordinates; inverse maps them into `entities`.
      # A hole is a real circle (arc curve) so HP Gcode finds its centre and Ø.
      def draw_cut(entities, shape, panel, inverse, material)
        to_point = ->(p) { Geom::Point3d.new(*Marks.to_frame(panel, p).map(&:mm)).transform(inverse) }
        group = entities.add_group
        if shape[:kind] == 'circle'
          center = [0.0, 0.0, 0.0]
          center[shape[:thick]] = shape[:plane] - shape[:into] * LIFT
          shape[:center].each { |axis, v| center[axis] = v }
          axis = [0.0, 0.0, 0.0]
          axis[shape[:thick]] = 1.0
          edges = group.entities.add_circle(to_point.call(center), Geom::Vector3d.new(*Marks.vec_frame(panel, axis)).transform(inverse), shape[:radius].mm, [Profiles.segments(shape[:radius], 360), 24].max)
          face = group.entities.add_face(edges)
        elsif shape[:kind] == 'paths' && shape[:fill]
          # Door style pocket (hèm kính, nan chớp): faces; a rebate is a ring
          # (the opening is a hole in it), so only the band is milled.
          Marks.outlines(shape, LIFT).each do |path|
            f = group.entities.add_face(path[:points].map(&to_point))
            next unless f
            f.material = material
            f.back_material = material
            path[:holes].each do |hole|
              inner = group.entities.add_face(hole.map(&to_point))
              inner.erase! if inner && inner.valid? && !inner.equal?(f)
            end
          end
          face = nil
        elsif shape[:kind] == 'paths'
          # Door style: lines along the paths (cut on the line, V or flat cutter).
          Marks.outlines(shape, LIFT).each do |path|
            points = path[:points].map(&to_point)
            points << points.first if path[:closed]
            group.entities.add_edges(points)
          end
          face = nil
        elsif shape[:kind] == 'poly'
          # Rãnh tùy chỉnh: one face per outline (each is a pocket for HP Gcode).
          Marks.outlines(shape, LIFT).each do |path|
            f = group.entities.add_face(path[:points].map(&to_point))
            next unless f
            f.material = material
            f.back_material = material
          end
          face = nil
        else
          face = group.entities.add_face(Marks.outline(shape, LIFT).map(&to_point))
        end
        if face
          face.material = material
          face.back_material = material
        end
        group
      end

      MARK_NAMES = { 'hole' => 'HP Lỗ', 'shape' => 'HP Rãnh tùy chỉnh', 'door' => 'HP Cánh', 'groove' => 'HP Rãnh' }.freeze

      # Draw all marks of one overlay. Must run inside an operation.
      # Each groove is a flat face on its own layer, placed INSIDE its OneClick
      # board (like HP LINK's machining groups); only groups are added, nothing
      # of OneClick is changed. The overlay next to the frame keeps the data.
      def redraw(frame, overlay, list = marks(overlay))
        raise ArgumentError, 'Tủ OneClick đang bị thu nhỏ về 0 (biến đổi suy biến): chưa vẽ lại rãnh.' unless invertible?(frame.transformation)
        overlay = rehome(frame, overlay)
        overlay.entities.clear!
        # An empty group would be purged: one construction point keeps it.
        # Hidden, and at the middle of the cabinet / board (≤ 1.6.2 it stood
        # at its origin, which may lie outside: the bounding box grew).
        anchor = overlay.entities.add_cpoint(frame.definition.bounds.center)
        anchor.hidden = true if anchor.respond_to?(:hidden=)
        overlay.set_attribute(DICT, 'anchor', ANCHOR)
        overlay.hidden = true if overlay.respond_to?(:hidden=) && !overlay.hidden?
        overlay.transformation = home(frame)[1]
        unless frame?(frame)
          overlay.set_attribute(DICT, 'host_kind', 'manual')
          overlay.set_attribute(DICT, 'host_name', frame.name.to_s)
          overlay.set_attribute(DICT, 'host_at', world_center(frame))
        end
        boxes = panels(frame)
        overlay.set_attribute(DICT, 'frame_pid', frame.persistent_id) if overlay.get_attribute(DICT, 'frame_pid') != frame.persistent_id
        anchored = reanchor(list, boxes)
        if anchored != list
          list = anchored
          overlay.set_attribute(DICT, 'marks', JSON.generate(list))
        end
        kept = prune_deleted(overlay, absorb_moves(overlay, list, boxes), boxes)
        if kept != list
          list = kept
          overlay.set_attribute(DICT, 'marks', JSON.generate(list))
        end
        drawn = {}
        boxes.each do |b|
          old = own_grooves(b[:entity], overlay)
          b[:entity].definition.entities.erase_entities(old) unless old.empty?
        end
        model = overlay.model
        material = model.materials['HP Tủ Tham Số Rãnh'] || model.materials.add('HP Tủ Tham Số Rãnh')
        material.color = Sketchup::Color.new(208, 2, 67)
        # A mark whose board is not found now is kept (not drawn, listed as
        # "tấm không còn"): OneClick may give boards new ids and numbers when
        # the cabinet is changed — deleting them lost every groove (≤ 1.5.7).
        relinked = relink_wires(list, boxes)
        if relinked != list
          list = relinked
          overlay.set_attribute(DICT, 'marks', JSON.generate(list))
        end
        missing = []
        shapes = list.filter_map do |m|
          panel = match(boxes, m)
          shape = panel && (Marks.shape(panel, m) rescue nil)
          missing << m['id'] unless shape
          shape && [m, panel, shape]
        end
        # Cánh kính: the openings are cut right through the doors first.
        pierced = pierce_boards(overlay, boxes, shapes)
        shapes.each do |m, panel, shape|
          board = panel[:entity]
          # A door style: one group per element, each with its own face, layer
          # and machining. Everything else: one group.
          pieces = shape[:parts] ? shape[:parts].map { |part| [part, m.merge(part[:machining])] } : [[shape, m]]
          pieces.each do |piece, values|
            if board.is_a?(Sketchup::Group)
              board.make_unique if board.definition.respond_to?(:count_instances) && board.definition.count_instances > 1
              mark = draw_cut(board.definition.entities, piece.merge(kind: shape[:kind]), panel, panel[:transform].inverse, material)
              mark.set_attribute(DICT, 'overlay_pid', overlay.persistent_id)
              mark.set_attribute(DICT, 'mark_id', m['id'])
              drawn[m['id']] ||= [board.persistent_id, face_token(board), mark.persistent_id, 0]
              drawn[m['id']][3] += 1 # groups of this mark (a door style has one per part)
            else
              # A board shared as a component: drawn next to the frame instead.
              mark = draw_cut(overlay.entities, piece.merge(kind: shape[:kind]), panel, Geom::Transformation.new, material)
            end
            mark.name = "#{MARK_NAMES.fetch(m['kind'], 'HP Rãnh')} — #{values['name']}"
            # Door styles: one layer per style / element in the folder "HP CÁNH BIÊN DẠNG".
            mark.layer = m['kind'] == 'door' ? GrooveLayers.layer(model, values['name'], 'HP CÁNH BIÊN DẠNG') : GrooveLayers.layer(model, m['name'])
            mark.set_attribute(DICT, 'free_groove', JSON.generate(m.merge('panel_box_mm' => [panel[:origin], panel[:size]], 'element' => piece[:element]).compact))
            # Read by HP Gcode as a link of this board, with the tool, depth,
            # passes and cut type of the template (or of the door element).
            # A real hole in the door is cut by HP Gcode as the board's inner
            # outline (cắt trong, xuyên tấm): no link for it, or it is cut twice.
            next if piece[:pierce] && pierced.include?(board)
            mark.set_attribute(DICT, 'gcode_type', Marks.gcode_type(values))
            mark.set_attribute(DICT, 'config_data', JSON.generate(Marks.gcode_config(values)))
          end
        end
        untagged = model.layers['Layer0']
        overlay.layer = untagged if untagged && overlay.layer != untagged
        overlay.set_attribute(DICT, 'drawn', JSON.generate(drawn))
        overlay.set_attribute(DICT, 'missing', JSON.generate(missing))
        overlay.set_attribute(DICT, 'signature', signature(frame, list, boxes, overlay))
        overlay.set_attribute(DICT, 'shapes', shapes_token(list, boxes, overlay))
        missing
      end

      # ------------------------------------------------ cánh kính: real holes
      # The door is pierced in its own geometry. Before the first hole its
      # faces and edges (with OneClick's attributes) are kept in the overlay,
      # so a changed or removed style puts the door back exactly. Nothing is
      # redone while the holes already match.

      # Soi dây linked to a rãnh LED: worked out again from the LED groove as
      # the cabinet is now (đợt moved, board resized…). The LED groove gone →
      # its wire goes too. Cannot be made now → kept as it was (reported
      # missing if it no longer fits).
      def relink_wires(list, boxes)
        list.filter_map do |m|
          next m unless m['wire_of'] && m['wire'].is_a?(Hash)
          led = list.find { |x| x['id'] == m['wire_of'] && !x['wire_of'] }
          next nil unless led
          board = match(boxes, led)
          next m unless board
          begin
            fresh, = Marks.relinked_wire(boxes, board, led, m)
            Marks.normalize([fresh]).first
          rescue ArgumentError
            m
          end
        end
      end

      def attrs_of(entity)
        dicts = entity.attribute_dictionaries
        return {} unless dicts
        plain = ->(v) { v.is_a?(String) || v.is_a?(Numeric) || v == true || v == false || v.nil? }
        pairs = dicts.is_a?(Hash) ? dicts.map { |name, h| [name, h.to_a] } : dicts.map { |d| [d.name, d.keys.map { |k| [k, d[k]] }] }
        pairs.to_h { |name, list| [name, list.select { |_, v| plain.call(v) || (v.is_a?(Array) && v.all?(&plain)) }.to_h] }
      end

      def put_attrs(entity, attrs)
        attrs.each { |name, values| values.each { |k, v| entity.set_attribute(name, k, v) } }
      end

      def loop_points(loop)
        loop.vertices.map { |v| v.position.to_a.map(&:to_f) }
      end

      def snapshot(board)
        ents = board.definition.entities
        faces = ents.grep(Sketchup::Face).map do |f|
          { 'outer' => loop_points(f.outer_loop), 'inner' => f.loops.reject { |l| l == f.outer_loop }.map { |l| loop_points(l) },
            'normal' => f.normal.to_a, 'attrs' => attrs_of(f), 'material' => f.material && f.material.name,
            'back' => f.back_material && f.back_material.name }
        end
        edges = ents.grep(Sketchup::Edge).filter_map do |e|
          soft = e.respond_to?(:soft?) && e.soft?
          smooth = e.respond_to?(:smooth?) && e.smooth?
          a = attrs_of(e)
          next if a.empty? && !soft && !smooth && !e.hidden?
          { 'a' => e.start.position.to_a, 'b' => e.end.position.to_a, 'attrs' => a, 'soft' => soft, 'smooth' => smooth, 'hidden' => e.hidden? }
        end
        { 'faces' => faces, 'edges' => edges }
      end

      def restore(board, snap)
        ents = board.definition.entities
        model = board.model
        raw = ents.to_a.select { |e| e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge) }
        ents.erase_entities(raw) unless raw.empty?
        snap['faces'].each do |f|
          face = ents.add_face(f['outer'].map { |p| Geom::Point3d.new(*p) })
          next unless face
          face.reverse! if face.normal.dot(Geom::Vector3d.new(*f['normal'])) < 0
          f['inner'].each do |l|
            inner = ents.add_face(l.map { |p| Geom::Point3d.new(*p) })
            inner.erase! if inner && inner.valid? && !inner.equal?(face)
          end
          put_attrs(face, f['attrs'])
          face.material = model.materials[f['material']] if f['material']
          face.back_material = model.materials[f['back']] if f['back']
        end
        same = ->(p, q) { p.zip(q).all? { |a, b| (a - b).abs < 1e-4 } }
        snap['edges'].each do |s|
          edge = ents.grep(Sketchup::Edge).find do |e|
            a = e.start.position.to_a
            b = e.end.position.to_a
            (same.call(a, s['a']) && same.call(b, s['b'])) || (same.call(a, s['b']) && same.call(b, s['a']))
          end
          next unless edge
          put_attrs(edge, s['attrs'])
          edge.soft = true if s['soft'] && edge.respond_to?(:soft=)
          edge.smooth = true if s['smooth'] && edge.respond_to?(:smooth=)
          edge.hidden = true if s['hidden']
        end
      end

      def same_box?(snap, board)
        old = snap['faces'].flat_map { |f| f['outer'] }
        now = board.definition.entities.grep(Sketchup::Face).flat_map { |f| f.vertices.map { |v| v.position.to_a.map(&:to_f) } }
        return false if old.empty? || now.empty?
        open = board.definition.entities.grep(Sketchup::Face).any? { |f| f.loops.size > 1 }
        box = ->(pts) { 3.times.map { |i| pts.map { |p| p[i].to_f }.minmax } }
        open && box.call(old).flatten.zip(box.call(now).flatten).all? { |a, b| (a - b).abs < 1e-3 }
      rescue StandardError
        false
      end

      # One opening through the board: the outline on the face, pushed through.
      def pierce(board, points, outward, depth)
        ents = board.definition.entities
        face = ents.add_face(points)
        return false unless face
        face.reverse! if face.normal.dot(outward) < 0
        face.pushpull(-depth)
        smooth_wall(ents, points, outward)
        true
      rescue StandardError
        false
      end

      # The wall of a rounded opening is drawn smooth: the edges across the
      # board at its curved points (turning less than 30°) are softened.
      def smooth_wall(ents, points, outward)
        n = points.size
        key = ->(p) { [p.x, p.y, p.z].map { |v| (v.to_f * 1000).round } }
        curved = {}
        n.times do |i|
          a = points[i - 1]
          b = points[i]
          c = points[(i + 1) % n]
          u = Geom::Vector3d.new(b.x - a.x, b.y - a.y, b.z - a.z)
          v = Geom::Vector3d.new(c.x - b.x, c.y - b.y, c.z - b.z)
          next if u.length.to_f < 1e-9 || v.length.to_f < 1e-9
          curved[key.call(b)] = true if u.normalize.dot(v.normalize) > Math.cos(30 * Math::PI / 180)
        end
        return if curved.empty?
        axis = outward.normalize
        ents.grep(Sketchup::Edge).each do |e|
          next unless curved[key.call(e.start.position)] || curved[key.call(e.end.position)]
          d = Geom::Vector3d.new(e.end.position.x - e.start.position.x, e.end.position.y - e.start.position.y, e.end.position.z - e.start.position.z)
          next if d.length.to_f < 1e-9 || d.normalize.dot(axis).abs < 0.999
          e.soft = true if e.respond_to?(:soft=)
          e.smooth = true if e.respond_to?(:smooth=)
        end
      rescue StandardError
        nil
      end

      # Openings wanted per board (from the door styles), applied when they
      # differ from what the board has. Returns the boards that got holes.
      def pierce_boards(overlay, boxes, shapes)
        wanted = Hash.new { |h, k| h[k] = [] }
        shapes.each do |m, panel, shape|
          next unless m['kind'] == 'door' && panel[:entity].is_a?(Sketchup::Group)
          Array(shape[:parts]).select { |p| p[:pierce] }.each do |p|
            inverse = panel[:transform].inverse
            points = p[:paths].first[:points].map { |q| Geom::Point3d.new(*Marks.to_frame(panel, q).map(&:mm)).transform(inverse) }
            axis = [0.0, 0.0, 0.0]
            axis[p[:thick]] = -p[:into].to_f
            wanted[panel[:entity]] << { points: points, outward: Geom::Vector3d.new(*Marks.vec_frame(panel, axis)).transform(inverse), depth: panel[:size][p[:thick]].mm }
          end
        end
        state = JSON.parse(overlay.get_attribute(DICT, 'pierce', '{}')) rescue {}
        done = []
        boards = boxes.map { |b| b[:entity] }.select { |e| e.is_a?(Sketchup::Group) }
        boards.each do |board|
          key = board.persistent_id.to_s
          want = wanted[board]
          sig = want.empty? ? nil : Digest::SHA1.hexdigest(JSON.generate(want.map { |w| w[:points].map { |p| p.to_a.map { |v| v.to_f.round(4) } } }))
          have = state[key]
          # The door as it was pierced (same faces), or touched since (new face
          # ids) but still the same size and still cut open: the snapshot is
          # still the door to put back.
          intact = have && (have['token'] == face_token(board) || same_box?(have['snap'], board))
          if intact && have['sig'] == sig
            done << board if sig
            next
          end
          next if want.empty? && !have # never styled: nothing to do
          # Doors of the same size may share one definition (OneClick copies):
          # this door gets its own before it is changed, so the other doors
          # stay as they are.
          board.make_unique if board.definition.respond_to?(:count_instances) && board.definition.count_instances > 1
          restore(board, have['snap']) if intact # back to the door as OneClick made it
          snap = intact ? have['snap'] : snapshot(board)
          if want.empty?
            state.delete(key)
            next
          end
          ok = want.map { |w| pierce(board, w[:points], w[:outward], w[:depth]) }.all?
          state[key] = { 'sig' => sig, 'token' => face_token(board), 'snap' => snap }
          done << board if ok
        end
        # A board not read as a board right now (OneClick rebuilding, a style
        # changed…) keeps its snapshot while it is still in the model: deleting
        # it (≤ 1.6.0) left a pierced door that could never be put back.
        live = boards.map { |b| b.persistent_id.to_s }
        model = overlay.model
        state.select! do |k, _|
          next true if live.include?(k)
          e = (model.find_entity_by_persistent_id(k.to_i) rescue nil)
          e && e.valid?
        end
        overlay.set_attribute(DICT, 'pierce', JSON.generate(state))
        done
      end

      def operation(name, transparent = false)
        model = Sketchup.active_model
        model.start_operation(name, true, false, transparent)
        result = yield
        model.commit_operation
        result
      rescue StandardError
        model.abort_operation
        raise
      end

      DOOR_TYPES = /DOOR|FRONT|CANH|CÁNH|CỬA/i.freeze

      # Cánh biên dạng on the doors the user selected: door panels picked
      # inside a OneClick cabinet, or whole cabinets (their door panels). The
      # outer face is the front (smallest Y) for a door standing in the cabinet.
      # Returns the number of doors styled.
      def apply_door(model, template)
        chosen = selected_doors(model)
        raise ArgumentError, 'Chọn cánh trước (mở tủ OneClick, chọn các cánh), hoặc chọn cả tủ, rồi bấm mẫu cánh.' if chosen.empty?
        count = 0
        chosen.each do |frame, boards|
          marks = boards.uniq { |b| b[:id] }.map do |b|
            thick = Marks.thickness_axis(b[:size])
            m = Marks.from_template(template, 'g0', b[:id], thick == 1 ? 'low' : 'high', { edge: [0, false], offset: 0 })
            m.merge('panel' => b[:panel])
          end
          count += marks.size
          add(frame, marks)
        end
        count
      end

      # Khôi phục cánh: the selected doors lose their styles and get back the
      # board OneClick made (holes filled). Returns the number of doors.
      def reset_doors(model, ask = true)
        chosen = selected_doors(model)
        raise ArgumentError, 'Chọn cánh cần khôi phục: cả tủ, khung cánh, hoặc mở tủ OneClick rồi chọn các cánh.' if chosen.empty?
        count = 0
        lost = [] # doors still cut open with no snapshot left to put back
        operation('HP: Khôi phục cánh (OneClick)') do
          chosen.each do |frame, boards|
            overlay = overlay_for(frame)
            ids = boards.map { |b| b[:id] }
            if overlay
              list = marks(overlay)
              kept = list.reject { |m| m['kind'] == 'door' && ids.include?(m['part']) }
              pierced = JSON.parse(overlay.get_attribute(DICT, 'pierce', '{}')) rescue {}
              count += boards.uniq { |b| b[:id] }.count do |b|
                list.any? { |m| m['kind'] == 'door' && m['part'] == b[:id] } || pierced.key?(b[:entity].persistent_id.to_s)
              end
              overlay.set_attribute(DICT, 'marks', JSON.generate(kept))
              redraw(frame, overlay, kept)
            end
            # An older groove group next to the cabinet (left from a cabinet
            # OneClick made again) may still hold these doors: dropped there too.
            sheets = boards.map { |b| b[:panel]['sheet_id'] }.compact
            frame.parent.entities.grep(Sketchup::Group).select { |g| overlay?(g) && !g.equal?(overlay) }.each do |other|
              list = marks(other)
              mine = ->(m) { m['kind'] == 'door' && (ids.include?(m['part']) || sheets.include?((m['panel'] || {})['sheet_id'])) }
              next unless list.any?(&mine)
              rest = list.reject(&mine)
              other.set_attribute(DICT, 'marks', JSON.generate(rest))
              (f = frame_of(other)) && !f.equal?(frame) ? redraw(f, other, rest) : nil
            end
            boards.uniq { |b| b[:id] }.each do |b|
              door = b[:entity]
              next unless door.valid?
              # Door style groups left by an older groove group: removed too.
              old = door.definition.entities.grep(Sketchup::Group).select { |g| (JSON.parse(g.get_attribute(DICT, 'free_groove', '{}'))['kind'] rescue nil) == 'door' }
              door.definition.entities.erase_entities(old) unless old.empty?
              lost << [b, door] if door.definition.entities.grep(Sketchup::Face).any? { |f| f.loops.size > 1 }
            end
          end
        end
        unless lost.empty?
          names = lost.map { |b, _| b[:name] }.uniq.join(', ')
          yes = !ask || UI.messagebox("#{names}: còn lỗ khoét nhưng không còn bản lưu cánh gốc (bị mất ở bản trước 1.6.1).\n\n" \
                                      "Dựng lại thành tấm liền theo đúng kích thước cánh (giữ thuộc tính OneClick của các mặt)?", MB_YESNO) == IDYES
          if yes
            operation('HP: Dựng lại cánh liền (OneClick)') { lost.each { |_, door| flatten_board(door) } }
            count += lost.size
          end
        end
        count
      end

      # A door put back as a plain box (its own size), when no snapshot of it
      # is left: each new face takes the attributes and material of the old
      # face lying on the same side (OneClick's data on the faces is kept).
      def flatten_board(board)
        board.make_unique if board.definition.respond_to?(:count_instances) && board.definition.count_instances > 1
        faces = board.definition.entities.grep(Sketchup::Face)
        pts = faces.flat_map { |f| f.vertices.map { |v| v.position.to_a.map(&:to_f) } }
        return if pts.empty?
        lo = 3.times.map { |i| pts.map { |p| p[i] }.min }
        hi = 3.times.map { |i| pts.map { |p| p[i] }.max }
        corner = ->(i, j, k) { [[lo, hi][i][0], [lo, hi][j][1], [lo, hi][k][2]] }
        sides = [[[0, 0, 0], [0, 1, 0], [0, 1, 1], [0, 0, 1], [-1, 0, 0]], [[1, 0, 0], [1, 1, 0], [1, 1, 1], [1, 0, 1], [1, 0, 0]],
                 [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1], [0, -1, 0]], [[0, 1, 0], [1, 1, 0], [1, 1, 1], [0, 1, 1], [0, 1, 0]],
                 [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0], [0, 0, -1]], [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1], [0, 0, 1]]]
        snap_faces = sides.map do |*quad, normal|
          outer = quad.map { |i, j, k| corner.call(i, j, k) }
          axis = normal.index { |c| c != 0 }
          plane = normal[axis].positive? ? hi[axis] : lo[axis]
          # The old face on this side, the biggest one.
          same = faces.select do |f|
            n = f.normal
            [n.x, n.y, n.z][axis] * normal[axis] > 0.999 && (f.vertices.first.position.to_a[axis].to_f - plane).abs < 1e-3
          end.max_by { |f| loop_area(f.outer_loop) }
          { 'outer' => outer, 'inner' => [], 'normal' => normal, 'attrs' => same ? attrs_of(same) : {},
            'material' => same && same.material && same.material.name, 'back' => same && same.back_material && same.back_material.name }
        end
        restore(board, { 'faces' => snap_faces, 'edges' => [] })
      end

      # A door template was saved: the doors selected now (picked doors, or
      # the doors of the cabinets selected) that carry it take the new
      # values. Other doors keep theirs — changing one door changes only that
      # door. Returns the number of doors updated.
      def sync_door_template(model, template)
        keys = %w[name tool cut cutter depth passes cost elements]
        count = 0
        todo = selected_doors(model).filter_map do |frame, boards|
          overlay = overlay_for(frame)
          next unless overlay
          ids = boards.map { |b| b[:id] }
          list = marks(overlay)
          # Doors styled before 1.5.2 carry no template id: matched by name.
          linked = ->(m) { m['tpl'] ? m['tpl'] == template['id'] : m['name'] == template['name'] }
          hits = list.select { |m| m['kind'] == 'door' && linked.call(m) && ids.include?(m['part']) }
          next if hits.empty? || hits.all? { |m| keys.all? { |k| m[k] == template[k] } }
          count += hits.size
          [frame, overlay, list.map { |m| hits.include?(m) ? m.merge(template.slice(*keys)).merge('tpl' => template['id']) : m }]
        end
        return 0 if todo.empty?
        operation('HP: Cập nhật cánh đang chọn theo mẫu') do
          todo.each do |frame, overlay, list|
            list = Marks.normalize(list)
            overlay.set_attribute(DICT, 'marks', JSON.generate(list))
            redraw(frame, overlay, list)
          end
        end
        count
      end

      # Doors picked inside an open OneClick cabinet, or the door panels of
      # whole cabinets selected: { frame => [board, …] }.
      def selected_doors(model)
        chosen = Hash.new { |h, k| h[k] = [] }
        context = Array(model.respond_to?(:active_path) ? model.active_path : nil).reverse.find { |e| frame?(e) }
        door = ->(p) { p[:panel]['sheet_type'].to_s =~ DOOR_TYPES || p[:name].to_s =~ /cánh|cửa/i }
        add = ->(frame, list) { list.each { |p| chosen[frame] << p unless chosen[frame].any? { |q| q[:id] == p[:id] } } }
        model.selection.each do |e|
          if groove?(e) && context
            # A groove / door style group picked inside a board: that board.
            p = panels(context).find { |b| b[:entity].definition.entities.include?(e) }
            add.call(context, [p]) if p
            next
          end
          next unless instance?(e)
          if frame?(e)
            add.call(e, panels(e).select(&door))
          elsif context && fuji(e, 'sheet_type') && (p = panels(context).find { |b| b[:entity] == e })
            add.call(context, [p])
          else
            # Khung cánh (a sub-frame holding the doors) picked inside an open
            # cabinet, or a group holding whole cabinets: their doors.
            inside = descendants(e)
            if context
              add.call(context, panels(context).select { |b| inside[b[:entity]] && door.call(b) })
            end
            inside.each_key { |f| add.call(f, panels(f).select(&door)) if frame?(f) }
          end
        end
        chosen.reject { |_, list| list.empty? }
      end

      # Every group / component inside an entity (a few levels down).
      def descendants(entity, depth = 0, out = {})
        return out if depth > 8 || !instance?(entity)
        entity.definition.entities.each do |c|
          next unless instance?(c)
          out[c] = true
          descendants(c, depth + 1, out) unless frame?(c) && depth.positive?
        end
        out
      end

      # mark: one mark or a list (a row of holes), added in one Undo step.
      def add(frame, mark)
        added = mark.is_a?(Array) ? mark : [mark]
        title = { 'hole' => 'HP: Lỗ nhanh', 'shape' => 'HP: Rãnh tùy chỉnh', 'door' => 'HP: Cánh biên dạng' }.fetch(added.first['kind'], 'HP: Rãnh nhanh')
        operation("#{title} (OneClick)") do
          overlay = overlay_for(frame, true)
          list = marks(overlay)
          # A door face carries one style: the new one replaces the old.
          added.select { |m| m['kind'] == 'door' }.each do |d|
            list.reject! { |m| m['kind'] == 'door' && m['part'] == d['part'] && m['side'] == d['side'] }
          end
          led_id = nil
          added.each do |m|
            id = Marks.next_id(list)
            m = m.merge('id' => id)
            m['wire_of'] = led_id if m['wire_of'] == '@led'
            led_id ||= id unless m['wire_of']
            list << m
          end
          list = Marks.normalize(list)
          overlay.set_attribute(DICT, 'marks', JSON.generate(list))
          redraw(frame, overlay, list)
        end
      end

      def update(overlay, list)
        frame = frame_of(overlay)
        raise ArgumentError, 'Không tìm thấy tủ OneClick của nhóm rãnh này.' unless frame
        operation('HP: Sửa rãnh (OneClick)') do
          list = Marks.normalize(list)
          overlay.set_attribute(DICT, 'marks', JSON.generate(list))
          redraw(frame, overlay, list)
        end
      end

      # ------------------------------------------------------- follow OneClick

      def register(overlay)
        (@overlays ||= []) << overlay unless (@overlays ||= []).include?(overlay)
      end

      def scan(model)
        walk = lambda do |entities, depth|
          entities.grep(Sketchup::Group).each do |g|
            if overlay?(g) then register(g)
            elsif depth < 4 && !g.get_attribute(FUJI, 'comp_type') then walk.call(g.entities, depth + 1)
            end
          end
        end
        walk.call(model.entities, 0)
      end

      # After any committed operation: read-only check; returns the overlays
      # whose OneClick cabinet changed (size, panels or position).
      def stale(model)
        @recover_due = true if (@overlays || []).any? { |o| !o.valid? } # exploded / deleted
        (@overlays || []).select! { |o| o.valid? }
        (@overlays || []).select do |overlay|
          next false unless overlay.model == model
          frame = frame_of(overlay)
          if frame.nil? && !(@lost ||= {})[overlay.persistent_id] && !marks(overlay).empty?
            @lost[overlay.persistent_id] = true # its cabinet / board gone (exploded…): looked at once
            @recover_due = true
          end
          next false unless frame && invertible?(frame.transformation)
          list = marks(overlay)
          next false if list.empty?
          # Drawn by an older version (its point at the origin, or a hand-drawn
          # board's group left inside the cabinet group): redrawn once.
          next true if overlay.get_attribute(DICT, 'anchor') != ANCHOR
          next true if !frame?(frame) && !(overlay.parent.equal?(home(frame)[0]) || overlay.parent.entities.equal?(home(frame)[0]))
          boxes = panels(frame)
          next true if overlay.get_attribute(DICT, 'signature') != signature(frame, list, boxes, overlay)
          # A groove stretched / edited inside its group (its place may be the
          # same). Drawn by an older version (no token): left as it is.
          shapes = overlay.get_attribute(DICT, 'shapes')
          !shapes.nil? && shapes != shapes_token(list, boxes, overlay)
        end
      end

      # ------------------------------------------------ getting grooves back
      # Every groove group drawn in a board keeps its whole mark. When the
      # groove group holding the data is gone (exploded or deleted), or the
      # cabinet was exploded (its boards now stand alone), the grooves still
      # drawn in the boards are taken back as marks of the board / cabinet
      # they are in. Door styles are not taken back (their cut-through doors
      # cannot be followed without their cabinet). Returns how many.

      def recovery_due?
        @recover_due == true
      end

      def recover_all(model)
        @recover_due = false
        hosts = []
        walk = lambda do |entities, depth|
          entities.each do |e|
            next unless instance?(e) && e.valid?
            if frame?(e) || board_host?(e)
              hosts << e
            elsif depth < 8 && walkable?(e)
              walk.call(e.definition.entities, depth + 1)
            end
          end
        end
        walk.call(model.entities, 0)
        todo = hosts.filter_map { |h| (list = orphan_grooves(h)).empty? ? nil : [h, list] }
        return 0 if todo.empty?
        count = 0
        operation('HP: Nhận lại rãnh', true) { todo.each { |h, list| count += recover(h, list) } }
        count
      rescue StandardError => error
        puts "HP Rãnh Nhanh: không nhận lại được rãnh — #{error.message}"
        0
      end

      # Groove groups in the host's boards that no live groove group (of this
      # host) holds: [[board, group]…]. Boards shared by several copies are
      # left alone (whose would they be?).
      def orphan_grooves(host)
        model = host.model
        return [] unless orphan_inside?(host, model)
        panels(host).flat_map do |b|
          d = b[:entity].definition
          next [] if d.respond_to?(:count_instances) && d.count_instances > 1
          d.entities.grep(Sketchup::Group).filter_map do |g|
            data = g.get_attribute(DICT, 'free_groove')
            next unless data
            next if ((JSON.parse(data)['kind'] rescue nil) == 'door')
            pid = g.get_attribute(DICT, 'overlay_pid')
            owner = pid && (model.find_entity_by_persistent_id(pid) rescue nil)
            alive = owner && overlay?(owner) && (f = frame_of(owner)) && f.equal?(host)
            alive ? nil : [b, g]
          end
        end
      end

      # Quick look (no board measured): any groove group under the host that
      # no live groove group holds?
      def orphan_inside?(host, model)
        seen = {}
        look = lambda do |entities, depth|
          entities.grep(Sketchup::Group).any? do |g|
            if g.get_attribute(DICT, 'free_groove')
              pid = g.get_attribute(DICT, 'overlay_pid')
              owner = pid && (model.find_entity_by_persistent_id(pid) rescue nil)
              !(owner && overlay?(owner) && (f = frame_of(owner)) && f.equal?(host))
            elsif depth < 10 && !seen[g.definition]
              seen[g.definition] = true
              look.call(g.definition.entities, depth + 1)
            end
          end
        end
        look.call(host.definition.entities, 0)
      end

      # Once per model and session (the tool is started): grooves left
      # without their data by an earlier session are taken back.
      def recover_once(model)
        @recovered ||= {}
        return if @recovered[model.object_id]
        @recovered[model.object_id] = true
        recover_all(model)
      end

      def recover(host, found)
        overlay = overlay_for(host, true)
        list = marks(overlay)
        ids = {}
        from = {}
        found.group_by { |_, g| [g.get_attribute(DICT, 'overlay_pid'), g.get_attribute(DICT, 'mark_id')] }.each do |(pid, mid), pairs|
          b = pairs.first[0]
          m = (JSON.parse(pairs.first[1].get_attribute(DICT, 'free_groove')) rescue nil)
          next unless m.is_a?(Hash)
          m.delete('panel_box_mm')
          m.delete('element')
          id = Marks.next_id(list)
          ids[[pid, mid]] = id
          m = m.merge('id' => id, 'part' => b[:id], 'panel' => b[:panel])
          from[id] = pid
          list << m
          pairs.each do |_, g|
            g.set_attribute(DICT, 'overlay_pid', overlay.persistent_id)
            g.set_attribute(DICT, 'mark_id', id)
          end
        end
        # A soi dây follows its rãnh LED: the link takes the new ids. Its rãnh
        # LED now on another board standing alone (cabinet exploded): the
        # soi dây stays where it is, as a plain groove.
        list = list.map { |m| m['wire_of'] && from[m['id']] ? m.merge('wire_of' => ids[[from[m['id']], m['wire_of']]] || m['wire_of']) : m }
        here = list.map { |m| m['id'] }
        list = list.map { |m| m['wire_of'] && !here.include?(m['wire_of']) ? m.reject { |k, _| %w[wire_of wire].include?(k) } : m }
        list = Marks.normalize(list)
        overlay.set_attribute(DICT, 'marks', JSON.generate(list))
        redraw(host, overlay, list)
        from.size
      end

      def follow(overlays)
        return if overlays.empty?
        # Transparent: one Undo reverts OneClick's change and this redraw together.
        operation('HP: Rãnh theo tủ OneClick', true) do
          overlays.each { |overlay| (frame = frame_of(overlay)) && redraw(frame, overlay) }
        end
      end
    end
  end
end
