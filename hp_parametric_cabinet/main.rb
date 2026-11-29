# encoding: UTF-8
# Bootstrap. If the plugin code cannot load (wrong Ruby version, damaged
# install…), keep a menu entry that shows the exact error instead of silently
# losing the menu and toolbar.
begin
  require_relative 'core'
rescue ScriptError, StandardError => error
  details = "#{error.class}: #{error.message}\n#{Array(error.backtrace).first(5).join("\n")}"
  module HP
    module ParametricCabinet; end
  end
  HP::ParametricCabinet.const_set(:LOAD_ERROR, details.freeze) unless HP::ParametricCabinet.const_defined?(:LOAD_ERROR)
  if defined?(UI) && defined?(Sketchup)
    UI.menu('Extensions').add_submenu('HP Rãnh Nhanh').add_item('Lỗi nạp plugin (xem chi tiết)') do
      UI.messagebox("HP Rãnh Nhanh không nạp được (Ruby #{RUBY_VERSION}, SketchUp #{Sketchup.version}).\n\n#{details}")
    end
    puts "HP Rãnh Nhanh: lỗi nạp — #{details}"
  end
end
