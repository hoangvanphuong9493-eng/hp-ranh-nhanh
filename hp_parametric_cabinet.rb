# encoding: UTF-8
require 'sketchup.rb'
require 'extensions.rb'

module HP
  module ParametricCabinet
    unless file_loaded?(__FILE__)
      extension = SketchupExtension.new('HP Rãnh Nhanh', 'hp_parametric_cabinet/main')
      extension.description = 'Rãnh nhanh, lỗ nhanh, rãnh tùy chỉnh và cánh biên dạng trên tủ OneClick (liên kết sang HP Gcode); tự chạy theo khi tủ OneClick đổi kích thước.'
      extension.version = '1.6.5'
      extension.creator = 'HP'
      Sketchup.register_extension(extension, true)
      file_loaded(__FILE__)
    end
  end
end
