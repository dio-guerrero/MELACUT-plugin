# frozen_string_literal: true
# encoding: UTF-8
# ==============================================================================
# MelaCut v1.2.0 - Inspector de Despiece en Tiempo Real
# Autor: Dionicio Guerrero
# Destino: Trimble SketchUp 2020 a 2025+ (Windows & Mac)
# ==============================================================================
require 'sketchup.rb'
require 'extensions.rb'

module DionicioGuerrero
  module MelaCut
    EXTENSION_NAME    = 'MelaCut'.freeze unless defined?(EXTENSION_NAME)
    EXTENSION_VERSION = '1.2.0'.freeze unless defined?(EXTENSION_VERSION)

    unless file_loaded?(__FILE__)
      # Ruta estándar recomendada por Trimble SketchUp API para extensiones .rbz
      loader = File.join(File.dirname(__FILE__), 'melacut', 'main')
      loader = File.join('melacut', 'main') unless File.exist?(loader + '.rb')

      ext = SketchupExtension.new(EXTENSION_NAME, loader)
      ext.description = 'Inspector de Despiece en Tiempo Real, Modelado Inteligente con Auto-Componentes (R, P, ENTER 18mm) y Asignación de Cantos. Autor: Dionicio Guerrero.'
      ext.version     = EXTENSION_VERSION
      ext.creator     = 'Dionicio Guerrero'
      ext.copyright   = '2025 Dionicio Guerrero'
      Sketchup.register_extension(ext, true)
      file_loaded(__FILE__)
    end
  end
end
