# encoding: UTF-8
# A small stand-in for the SketchUp Ruby API: enough geometry, groups,
# attributes, layers, tools and dialogs to run HP Rãnh Nhanh outside SketchUp.
# Units inside are inches, as in SketchUp.
require 'matrix'
require 'json'

class Numeric
  def mm; self / 25.4; end
  def to_l; to_f; end
end

MB_YESNO = 4
IDYES = 6
IDNO = 7
MF_CHECKED = 8
MF_UNCHECKED = 0
MF_GRAYED = 1
GL_LINES = 1
GL_LINE_STRIP = 3

def file_loaded?(name); ($loaded_files ||= []).include?(name); end
def file_loaded(name); ($loaded_files ||= []) << name; end

class SketchupExtension
  attr_accessor :description, :version, :creator, :name, :path
  def initialize(name, path); @name = name; @path = path; end
end

module Geom
  class Vector3d
    attr_reader :x, :y, :z
    def initialize(*a); a = a.first.to_a if a.size == 1; @x, @y, @z = a.map(&:to_f); end
    def to_a; [x, y, z]; end
    def length; Math.sqrt(x * x + y * y + z * z); end
    def normalize; l = length; Vector3d.new(x / l, y / l, z / l); end
    def dot(o); x * o.x + y * o.y + z * o.z; end
    def cross(o); Vector3d.new(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); end
    def *(k); k.is_a?(Vector3d) ? cross(k) : Vector3d.new(x * k, y * k, z * k); end
    def +(o); Vector3d.new(x + o.x, y + o.y, z + o.z); end
    def reverse; self * -1; end
    def transform(t); v = t.m * Vector[x, y, z, 0.0]; Vector3d.new(v[0], v[1], v[2]); end
  end

  class Point3d
    attr_reader :x, :y, :z
    def initialize(*a); a = a.first.to_a if a.size == 1; a = [0, 0, 0] if a.empty?; @x, @y, @z = a.map(&:to_f); end
    def to_a; [x, y, z]; end
    def -(o); o.is_a?(Point3d) ? Vector3d.new(x - o.x, y - o.y, z - o.z) : Point3d.new(x - o.x, y - o.y, z - o.z); end
    def +(o); Point3d.new(x + o.x, y + o.y, z + o.z); end
    def ==(o); o.respond_to?(:to_a) && to_a.zip(o.to_a).all? { |a, b| (a - b.to_f).abs < 1e-9 }; end
    def distance(o); (self - Point3d.new(o)).length; end
    def transform(t); t.apply(self); end
  end

  class Transformation
    attr_reader :m
    def initialize(m = nil)
      @m = if m.is_a?(Matrix) then m
           elsif m.is_a?(Point3d) || (m.is_a?(Array) && m.size == 3) then Transformation.translation(m).m
           else Matrix.identity(4)
           end
    end
    def self.translation(v)
      v = v.to_a
      rows = Matrix.identity(4).to_a
      3.times { |i| rows[i][3] = v[i].to_f }
      new(Matrix.rows(rows))
    end
    def self.scaling(*s)
      s = [s[0], s[0], s[0]] if s.size == 1
      new(Matrix.diagonal(s[0].to_f, s[1].to_f, s[2].to_f, 1.0))
    end
    # Rotation about an axis through a point (angle in radians).
    def self.rotation(point, axis, angle)
      a = Vector3d.new(axis).normalize
      c = Math.cos(angle)
      s = Math.sin(angle)
      t = 1 - c
      r = [[t * a.x * a.x + c, t * a.x * a.y - s * a.z, t * a.x * a.z + s * a.y],
           [t * a.x * a.y + s * a.z, t * a.y * a.y + c, t * a.y * a.z - s * a.x],
           [t * a.x * a.z - s * a.y, t * a.y * a.z + s * a.x, t * a.z * a.z + c]]
      rows = r.map { |row| row + [0.0] } + [[0.0, 0.0, 0.0, 1.0]]
      p = Point3d.new(point)
      translation(p.to_a) * new(Matrix.rows(rows)) * translation(p.to_a.map(&:-@))
    end
    def *(o); o.is_a?(Transformation) ? Transformation.new(m * o.m) : o.transform(self); end
    def inverse
      raise ArgumentError, 'transformation matrix is not invertible' if m.determinant.abs < 1e-14
      Transformation.new(m.inverse)
    end
    def origin; Point3d.new(m[0, 3], m[1, 3], m[2, 3]); end
    def xaxis; Vector3d.new(m[0, 0], m[1, 0], m[2, 0]).normalize; end
    def yaxis; Vector3d.new(m[0, 1], m[1, 1], m[2, 1]).normalize; end
    def zaxis; Vector3d.new(m[0, 2], m[1, 2], m[2, 2]).normalize; end
    def to_a; (0..3).flat_map { |c| (0..3).map { |r| m[r, c].to_f } }; end
    def apply(p); v = m * Vector[p.x, p.y, p.z, 1.0]; Point3d.new(v[0], v[1], v[2]); end
  end

  class BoundingBox
    def initialize; @pts = []; end
    def add(*pts); @pts.concat(pts.flatten.map { |p| Point3d.new(p) }); self; end
    def empty?; @pts.empty?; end
    def min; Point3d.new(*3.times.map { |i| @pts.map { |p| p.to_a[i] }.min || 0 }); end
    def max; Point3d.new(*3.times.map { |i| @pts.map { |p| p.to_a[i] }.max || 0 }); end
    def corner(i); lo = min.to_a; hi = max.to_a; Point3d.new(i & 1 == 0 ? lo[0] : hi[0], i & 2 == 0 ? lo[1] : hi[1], i & 4 == 0 ? lo[2] : hi[2]); end
    def center; Point3d.new(*min.to_a.zip(max.to_a).map { |a, b| (a + b) / 2.0 }); end
    def to_a; [min.to_a, max.to_a]; end
  end
end

module Sketchup
  class Color
    attr_reader :rgb
    def initialize(*a); @rgb = a; end
  end

  module Attributes
    def attrs; @attrs ||= Hash.new { |h, k| h[k] = {} }; end
    # Reading never creates a dictionary (as in SketchUp).
    def get_attribute(d, k, default = nil); attrs.key?(d) && attrs[d].key?(k) ? attrs[d][k] : default; end
    def set_attribute(d, k, v); attrs[d][k] = v; end
    def delete_attribute(d, k = nil); return unless attrs.key?(d); k ? attrs[d].delete(k) : attrs.delete(d); end
    def attribute_dictionary(d, _create = false); attrs.key?(d) && !attrs[d].empty? ? attrs[d] : nil; end
    def attribute_dictionaries; attrs.empty? ? nil : attrs; end
  end

  class Entity
    include Attributes
    @@pid = 100
    @@registry = {}
    attr_reader :persistent_id
    attr_accessor :parent, :material
    attr_writer :hidden, :layer
    def self.registry; @@registry; end
    def initialize(parent); @parent = parent; @persistent_id = (@@pid += 1); @valid = true; @@registry[@persistent_id] = self; end
    def valid?; @valid; end
    def erase!; @valid = false; parent.remove(self); end
    def invalidate!; @valid = false; end
    def locked?; false; end
    def hidden?; !!@hidden; end
    def layer; @layer || (Sketchup.active_model && Sketchup.active_model.layers['Layer0']); end
    def model; Sketchup.active_model; end
  end

  class Vertex
    attr_reader :position
    def initialize(p); @position = p; end
    # Shared vertices in SketchUp: here, equal positions.
    def ==(other); other.is_a?(Vertex) && position == other.position; end
    alias eql? ==
    def hash; position.to_a.map { |v| v.round(7) }.hash; end
  end

  Loop = Struct.new(:vertices) # one class: loops compare by their vertices

  class Edge < Entity
    attr_reader :start, :end, :faces
    attr_writer :soft, :smooth
    attr_accessor :curve
    def initialize(parent, a, b); super(parent); @start = Vertex.new(a); @end = Vertex.new(b); @faces = []; end
    def vertices; [@start, @end]; end
    def soft?; !!@soft; end
    def smooth?; !!@smooth; end
    def length; (@end.position - @start.position).length; end
  end

  class Face < Entity
    attr_reader :points, :inner
    attr_accessor :back_material
    def initialize(parent, points); super(parent); @points = points; @inner = []; end
    def vertices; points.map { |p| Vertex.new(p) }; end
    def outer_loop; Loop.new(vertices); end
    def loops; [outer_loop] + inner.map { |pts| Loop.new(pts.map { |q| Vertex.new(q) }) }; end
    def edges; vertices.each_index.map { |i| Edge.new(parent, points[i], points[(i + 1) % points.size]) }; end
    def normal
      n = [0.0, 0.0, 0.0]
      points.each_with_index do |p, i|
        q = points[(i + 1) % points.size]
        n[0] += (p.y - q.y) * (p.z + q.z)
        n[1] += (p.z - q.z) * (p.x + q.x)
        n[2] += (p.x - q.x) * (p.y + q.y)
      end
      Geom::Vector3d.new(*n).normalize
    end
    def area
      n = [0.0, 0.0, 0.0]
      points.each_with_index do |p, i|
        q = points[(i + 1) % points.size]
        n[0] += (p.y - q.y) * (p.z + q.z)
        n[1] += (p.z - q.z) * (p.x + q.x)
        n[2] += (p.x - q.x) * (p.y + q.y)
      end
      Math.sqrt(n.sum { |c| c * c }) / 2.0
    end
    def reverse!; @points = points.reverse; self; end
    # Do `pts` lie on this face, inside its outline box?
    def holds?(pts)
      n = normal
      a = points.first
      return false unless pts.all? { |q| ((q - a).dot(n)).abs < 1e-6 }
      3.times.all? do |i|
        lo, hi = points.map { |q| q.to_a[i] }.minmax
        pts.all? { |q| q.to_a[i].between?(lo - 1e-6, hi + 1e-6) }
      end
    end
    # Erasing a face drawn inside another one leaves a hole in it (as SketchUp).
    def erase!
      host = parent.items.grep(Face).find { |f| !f.equal?(self) && f.holds?(points) }
      host.inner << points if host
      super
    end
    # Push a face along its normal. Drawn on a board face and pushed exactly
    # to the opposite face it makes a hole through the board (as SketchUp).
    def pushpull(distance)
      off = normal * distance
      top = points.map { |p| p + off }
      ents = parent
      host = ents.items.grep(Face).find { |f| !f.equal?(self) && f.holds?(points) }
      far = ents.items.grep(Face).find { |f| !f.equal?(self) && !f.equal?(host) && f.holds?(top) }
      n = points.size
      if host && far
        ents.remove(self)
        host.inner << points
        far.inner << top
        n.times { |i| ents.items << Face.new(ents, [points[i], points[(i + 1) % n], top[(i + 1) % n], top[i]]) }
        n.times { |i| ents.items << Edge.new(ents, points[i], top[i]) }
        return nil
      end
      ents.remove(self)
      faces = [Face.new(ents, points.reverse), Face.new(ents, top)]
      n.times { |i| faces << Face.new(ents, [points[i], points[(i + 1) % n], top[(i + 1) % n], top[i]]) }
      faces.each { |f| ents.items << f }
      n.times do |i|
        [Edge.new(ents, points[i], points[(i + 1) % n]), Edge.new(ents, top[i], top[(i + 1) % n]), Edge.new(ents, points[i], top[i])].each do |e|
          e.faces.push(:a, :b)
          ents.items << e
        end
      end
      nil
    end
  end

  class Text < Entity; end
  class ConstructionPoint < Entity
    attr_accessor :position
  end

  class Entities
    include Enumerable
    attr_reader :items, :owner
    def initialize(owner); @owner = owner; @items = []; end
    # Groups using these entities (copies of a group share one definition).
    def instances; @instances ||= []; end
    def each(&b); items.dup.each(&b); end
    def to_a; items.dup; end
    def empty?; items.empty?; end
    def length; items.size; end
    alias size length
    def [](i); items[i]; end
    def remove(e); e.invalidate! if e.respond_to?(:invalidate!); items.delete(e); end
    def entities; self; end
    def model; Sketchup.active_model; end
    def clear!; items.each { |e| e.invalidate! if e.respond_to?(:invalidate!) }; items.clear; end
    def add_group(*ents)
      g = Group.new(self)
      ents.flatten.each { |e| items.delete(e); e.parent = g.entities; g.entities.items << e }
      items << g
      g
    end
    def add_circle(center, normal, radius, segments = 24)
      n = Geom::Vector3d.new(normal).normalize
      a = n.x.abs < 0.9 ? Geom::Vector3d.new(1, 0, 0) : Geom::Vector3d.new(0, 1, 0)
      u = n.cross(a).normalize
      v = n.cross(u)
      c = Geom::Point3d.new(center)
      pts = segments.times.map { |i| t = 2 * Math::PI * i / segments; c + u * (radius * Math.cos(t)) + v * (radius * Math.sin(t)) }
      curve = Struct.new(:center, :radius, :normal, :vertices).new(c, radius, n, pts.map { |q| Vertex.new(q) })
      pts.each_index.map { |i| e = Edge.new(self, pts[i], pts[(i + 1) % segments]); e.curve = curve; items << e; e }
    end
    def add_edges(*pts)
      pts = pts.first if pts.size == 1
      pts = pts.map { |q| Geom::Point3d.new(q) }
      pts.each_cons(2).map { |a, b| e = Edge.new(self, a, b); items << e; e }
    end
    def add_face(*pts)
      pts = pts.first if pts.size == 1
      pts = pts.map { |e| e.start.position } if pts.first.is_a?(Edge)
      pts = pts.map { |p| Geom::Point3d.new(p) }
      return nil if pts.size < 3
      f = Face.new(self, pts)
      items << f
      f
    end
    def add_text(_t, _p); t = Text.new(self); items << t; t; end
    def add_cpoint(p); c = ConstructionPoint.new(self); c.position = Geom::Point3d.new(p); items << c; c; end
    def erase_entities(list); Array(list).each { |e| e.invalidate! if e.respond_to?(:invalidate!); items.delete(e) }; end
    def transform_entities(t, list); Array(list).each { |e| e.transform!(t) }; end
    def parent; owner; end
  end

  class ComponentDefinition
    include Attributes
    attr_reader :entities
    def initialize(entities); @entities = entities; end
    def count_instances; entities.instances.size; end
    def instances; entities.instances; end
    def bounds
      pts = entities.grep(Face).flat_map(&:points) + entities.grep(ConstructionPoint).map(&:position) +
            entities.grep(Group).flat_map { |g| g.local_points.map { |p| p.transform(g.transformation) } }
      Geom::BoundingBox.new.add(pts.empty? ? [Geom::Point3d.new(0, 0, 0)] : pts)
    end
    def model; Sketchup.active_model; end
  end

  class Group < Entity
    attr_accessor :name, :transformation
    attr_reader :entities
    def initialize(parent)
      super(parent)
      @entities = Entities.new(self)
      @entities.instances << self
      @definition = ComponentDefinition.new(@entities)
      @transformation = Geom::Transformation.new
      @name = ''
    end
    def definition; @definition; end
    # A copy placed by OneClick / Ctrl+Move: same definition as `other`.
    def share_definition_of(other)
      @entities.instances.delete(self)
      @entities = other.entities
      @definition = other.definition
      @entities.instances << self
      self
    end
    # Its own copy of the faces and edges (as SketchUp's make_unique).
    def make_unique
      return self if @entities.instances.size < 2
      old = @entities
      fresh = Entities.new(self)
      copy = ->(from, to) { from.attrs.each { |d, h| h.each { |k, v| to.set_attribute(d, k, v) } } }
      old.items.each do |e|
        if e.is_a?(Face)
          f = Face.new(fresh, e.points.dup)
          f.inner.concat(e.inner.map(&:dup))
          f.material = e.material
          f.back_material = e.back_material
          copy.call(e, f)
          fresh.items << f
        elsif e.is_a?(Edge)
          c = Edge.new(fresh, e.start.position, e.end.position)
          copy.call(e, c)
          fresh.items << c
        end
      end
      old.instances.delete(self)
      defn = ComponentDefinition.new(fresh)
      copy.call(@definition, defn)
      @entities = fresh
      @definition = defn
      fresh.instances << self
      self
    end
    def transform!(t); @transformation = t * @transformation; end
    def add_observer(o); (@observers ||= []) << o; true; end
    def manifold?; true; end
    # As SketchUp: the contents go to the parent, placed as they were; groups
    # inside become new instances (new ids) of the same definitions; the
    # group's own attributes are lost.
    def explode
      dest = parent
      t = transformation
      out = entities.items.dup.map do |e|
        case e
        when Group
          g = e.class.new(dest)
          g.share_definition_of(e)
          g.transformation = t * e.transformation
          g.name = e.name
          e.attrs.each { |d, h| h.each { |k, v| g.set_attribute(d, k, v) } }
          g.layer = e.layer
          g.hidden = e.hidden?
          e.entities.instances.delete(e)
          e.invalidate!
          dest.items << g
          g
        when Face
          f = Face.new(dest, e.points.map { |p| p.transform(t) })
          f.inner.concat(e.inner.map { |l| l.map { |p| p.transform(t) } })
          dest.items << f
          f
        when Edge
          x = Edge.new(dest, e.start.position.transform(t), e.end.position.transform(t))
          dest.items << x
          x
        when ConstructionPoint
          c = ConstructionPoint.new(dest)
          c.position = e.position.transform(t)
          c.hidden = e.hidden?
          dest.items << c
          c
        end
      end.compact
      entities.instances.delete(self)
      dest.remove(self)
      out
    end
    # Everything inside counts (faces, construction points, sub-groups), as in SketchUp.
    def bounds
      pts = local_points
      pts = [Geom::Point3d.new(0, 0, 0)] if pts.empty?
      Geom::BoundingBox.new.add(pts.map { |p| p.transform(transformation) })
    end
    def local_points
      entities.grep(Face).flat_map(&:points) + entities.grep(ConstructionPoint).map(&:position) +
        entities.grep(Group).flat_map { |g| g.local_points.map { |p| p.transform(g.transformation) } }
    end
  end

  class ComponentInstance < Group; end

  class Selection
    include Enumerable
    def initialize; @items = []; end
    def each(&b); @items.each(&b); end
    def to_a; @items.dup; end
    def length; @items.size; end
    alias size length
    def empty?; @items.empty?; end
    def first; @items.first; end
    def clear; @items.clear; end
    def add(*e); @items.concat(e.flatten); end
    def remove(*e); e.flatten.each { |x| @items.delete(x) }; end
    def add_observer(o); (@observers ||= []) << o; end
    def remove_observer(o); (@observers ||= []).delete(o); end
  end

  class Layer
    attr_accessor :name, :folder
    attr_writer :visible
    def initialize(n); @name = n; @visible = true; end
    def visible?; @visible; end
  end

  class LayerFolder
    attr_reader :name, :layers
    attr_accessor :folder
    def initialize(n); @name = n; @layers = []; end
    def visible?; true; end
    def add_layer(l); l.folder.layers.delete(l) if l.folder; @layers << l; l.folder = self; end
  end

  class Layers
    include Enumerable
    attr_reader :folders
    def initialize; @list = [Layer.new('Layer0')]; @folders = []; end
    def [](n); @list.find { |l| l.name == n }; end
    def add(n); self[n] || (@list << Layer.new(n)).last; end
    def add_folder(n); f = LayerFolder.new(n); @folders << f; f; end
    def each(&b); @list.each(&b); end
  end

  class Material
    attr_accessor :name, :color
    def initialize(n); @name = n; end
  end

  class Materials
    def initialize; @list = []; end
    def [](n); @list.find { |m| m.name == n }; end
    def add(n); m = Material.new(n); @list << m; m; end
  end

  class Tools
    attr_accessor :active_tool_name
    def initialize; @active_tool_name = 'SelectionTool'; end
    def add_observer(o); (@observers ||= []) << o; true; end
  end

  class Model
    attr_reader :entities, :layers, :materials, :selection, :tools, :operations, :tool
    attr_accessor :active_path
    def initialize
      @entities = Entities.new(self)
      @layers = Layers.new
      @materials = Materials.new
      @selection = Selection.new
      @tools = Tools.new
      @operations = []
      @open = nil
      @active_path = nil
    end
    def model; self; end
    def start_operation(name, *_); @open = name; true; end
    def commit_operation; @operations << @open; @open = nil; true; end
    def abort_operation; @open = nil; true; end
    def find_entity_by_persistent_id(id)
      e = Entity.registry[id.to_i]
      e && e.valid? ? e : nil
    end
    def add_observer(o); (@observers ||= []) << o; true; end
    def select_tool(t); @tool.deactivate(nil) if @tool && @tool.respond_to?(:deactivate) rescue nil; @tool = t; t&.activate; end
    def active_view; @view ||= MockView.new([Geom::Point3d.new(0, 0, 0), Geom::Vector3d.new(0, 0, -1)]); end
  end

  class InputPoint
    attr_reader :position, :degrees_of_freedom, :tooltip
    def initialize; @valid = false; @position = Geom::Point3d.new; @degrees_of_freedom = 3; @tooltip = ''; end
    def pick(*_); @valid = false; end
    def valid?; @valid; end
    def display?; false; end
    def draw(_view); end
    def copy!(o); @position, @degrees_of_freedom, @tooltip = o.position, o.degrees_of_freedom, o.tooltip; self; end
  end

  class ModelObserver; end
  class AppObserver; end
  class SelectionObserver; end
  class ToolsObserver; end
  class EntityObserver; end

  @defaults = {}
  class << self
    attr_accessor :active_model, :status_text, :vcb_label, :vcb_value
    def read_default(s, k, d = nil); @defaults.fetch([s, k], d); end
    def write_default(s, k, v); @defaults[[s, k]] = v; end
    def version; '26.0.0'; end
    def add_observer(o); (@app_observers ||= []) << o; true; end
    def register_extension(ext, _load); (@extensions ||= []) << ext; true; end
  end
end

class MockView
  attr_accessor :tooltip, :drawing_color, :line_width
  attr_reader :ray, :invalidated, :drawn
  def initialize(ray); @ray = ray; @invalidated = 0; @drawn = []; end
  def pickray(*_); @ray; end
  def invalidate; @invalidated += 1; end
  def draw(mode, pts); @drawn << [mode, pts]; end
  def draw_points(*_); end
end

module UI
  @messages = []
  @timers = []
  class << self
    attr_reader :messages, :timers, :menus, :context_handlers
    attr_accessor :answer
    def messagebox(text, *_); @messages << text; @answer || IDYES; end
    def beep; end
    def start_timer(seconds, repeat = false, &b); @timers << [seconds, repeat, b]; @timers.size; end
    def stop_timer(_id); end
    def menu(name = 'Extensions'); (@menus ||= {})[name] ||= Menu.new(name); end
    def add_context_menu_handler(&b); (@context_handlers ||= []) << b; end
  end

  class Menu
    attr_reader :name, :items
    def initialize(n); @name = n; @items = []; end
    def add_submenu(n); m = Menu.new(n); @items << m; m; end
    def add_item(c, &b); @items << [c, b]; @items.size; end
    def add_separator; @items << :sep; end
    def set_validation_proc(*_); end
  end

  class Command
    attr_accessor :tooltip, :status_bar_text, :small_icon, :large_icon, :menu_text
    attr_reader :block
    def initialize(t, &b); @t = t; @block = b; end
    def to_s; @t; end
  end

  class Toolbar
    attr_reader :name, :items
    def initialize(n); @name = n; @items = []; end
    def add_item(c); @items << c; end
    def add_separator; @items << :sep; end
    def restore; end
    def show; end
  end

  class HtmlDialog
    STYLE_DIALOG = 0
    STYLE_WINDOW = 1
    attr_reader :callbacks, :scripts
    def initialize(*_); @callbacks = {}; @scripts = []; @visible = false; end
    def set_file(_f); end
    def set_html(_h); end
    def add_action_callback(n, &b); @callbacks[n] = b; end
    def show; @visible = true; end
    def visible?; @visible; end
    def bring_to_front; end
    def close; @visible = false; @on_closed&.call; end
    def set_on_closed(&b); @on_closed = b; end
    def execute_script(s); @scripts << s; end
  end
end

Sketchup.active_model = Sketchup::Model.new
