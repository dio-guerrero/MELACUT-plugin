# frozen_string_literal: true
# encoding: UTF-8
# ==============================================================================
# MelaCut - main.rb (Controlador Principal, Observer y Puente HtmlDialog)
# Autor: Dionicio Guerrero
# ==============================================================================
require 'sketchup.rb'
require 'json'
require 'set'
require_relative 'lib/grouping'
require_relative 'ranura_geometry'

module DionicioGuerrero
  module MelaCut
    ATTR_DICT = 'MelaCut_Data'.freeze unless defined?(ATTR_DICT)
    SETTINGS_FILENAME = 'user_settings.json'.freeze unless defined?(SETTINGS_FILENAME)
    @dialog = nil
    @assigner_dialog = nil
    @ranuras_dialog = nil
    @observer = nil
    @suppress_observer = false
    @last_assigner_entity = nil
    @despiece_locked = false
    @assigner_pending_json = nil
    @assigner_save_generation = 0
    @ranura_pending_json = nil
    @ranura_save_generation = 0
    @canto_pending_pieces = {}
    @canto_save_generation = 0
    @settings_pending_json = nil
    @settings_save_generation = 0
    @modified_entities_to_hide = []
    @modified_ranuras_to_hide = []
    @smart_modeling_enabled = true
    @model_observer = nil
    @app_observer = nil

    def self.suppress_observer?
      @suppress_observer == true
    end

    def self.set_suppress_observer(val)
      @suppress_observer = val
    end

    def self.smart_modeling_enabled?
      @smart_modeling_enabled == true
    end

    def self.toggle_smart_mode
      @smart_modeling_enabled = !@smart_modeling_enabled
      status = @smart_modeling_enabled ? 'ACTIVADO' : 'DESACTIVADO'
      Sketchup.status_text = "MelaCut: Modo Modelado Inteligente #{status}"
      UI.messagebox("Modo Modelado Inteligente MelaCut: #{status}\n\nConvierte piezas a componentes automáticamente al confirmar medida o estiramiento en Empujar/Tirar.") rescue nil
    end

    # Calcula el nombre correlativo por defecto: componente #1, componente #2, etc.
    def self.next_component_name(model = Sketchup.active_model)
      return 'componente #1' unless model
      max_num = 0
      model.definitions.each do |cdef|
        name = cdef.name.to_s
        if name =~ /componente\s*#?(\d+)/i
          n = $1.to_i
          max_num = n if n > max_num
        end
      end
      model.entities.grep(Sketchup::ComponentInstance).each do |ci|
        name = ci.name.to_s
        if name =~ /componente\s*#?(\d+)/i
          n = $1.to_i
          max_num = n if n > max_num
        end
      end
      "componente ##{max_num + 1}"
    end

    # Comprobación de sólido cerrado (manifold / estanco de 6 caras)
    def self.check_solid_status(entity)
      return false unless entity
      if entity.respond_to?(:manifold?) && entity.manifold?
        return true
      end
      ents = if entity.respond_to?(:definition) && entity.definition
        entity.definition.entities
      elsif entity.respond_to?(:entities)
        entity.entities
      else
        nil
      end
      if ents
        faces = ents.grep(Sketchup::Face)
        return faces.length >= 6
      end
      false
    rescue
      false
    end

    # Análisis automático de dimensiones y orientación del espesor (en cualquier eje X, Y o Z)
    def self.analyze_piece_geometry(entity)
      return { espesor: 18, ancho: 100, largo: 100, axis: 'Z' } unless entity
      bb = entity.bounds
      t = entity.respond_to?(:transformation) ? entity.transformation : nil

      if entity.respond_to?(:definition) && entity.definition && entity.definition.bounds.width > 0
        db = entity.definition.bounds
        if t
          xs = Math.sqrt(t.to_a[0]**2 + t.to_a[1]**2 + t.to_a[2]**2)
          ys = Math.sqrt(t.to_a[4]**2 + t.to_a[5]**2 + t.to_a[6]**2)
          zs = Math.sqrt(t.to_a[8]**2 + t.to_a[9]**2 + t.to_a[10]**2)
          xs = 1.0 if xs.zero?
          ys = 1.0 if ys.zero?
          zs = 1.0 if zs.zero?
          dx = (db.width * xs).to_mm.round
          dy = (db.height * ys).to_mm.round
          dz = (db.depth * zs).to_mm.round
        else
          dx = db.width.to_mm.round
          dy = db.height.to_mm.round
          dz = db.depth.to_mm.round
        end
      else
        dx = bb.width.to_mm.round
        dy = bb.height.to_mm.round
        dz = bb.depth.to_mm.round
      end

      # Identificar eje del espesor (la menor dimensión)
      axis = 'Z'
      if dx <= dy && dx <= dz
        axis = 'X'
      elsif dy <= dx && dy <= dz
        axis = 'Y'
      else
        axis = 'Z'
      end

      sorted_dims = [dx, dy, dz].sort
      espesor = sorted_dims[0]
      ancho   = sorted_dims[1]
      largo   = sorted_dims[2]

      { espesor: espesor, ancho: ancho, largo: largo, axis: axis, dx: dx, dy: dy, dz: dz }
    end

    # Detección automática al empujar: convierte la pieza recién extruida en componente sin ventana emergente
    def self.handle_auto_component(model)
      return unless @smart_modeling_enabled
      return if @suppress_observer
      return if model.active_path && !model.active_path.empty?

      # Timer diferido (20ms) para permitir que SketchUp cierre su transacción interna de Empujar/Tirar
      UI.start_timer(0.02, false) do
        next if @suppress_observer
        next unless model && model.valid?
        next if model.active_path && !model.active_path.empty?

        loose_faces = model.active_entities.grep(Sketchup::Face)
        next if loose_faces.empty?

        visited = Set.new
        board_entities = nil

        loose_faces.reverse_each do |face|
          next unless face.valid?
          next if visited.include?(face)

          connected = face.all_connected
          connected.grep(Sketchup::Face).each { |f| visited.add(f) }

          loose_block = connected.select { |e| model.active_entities.to_a.include?(e) }
          block_faces = loose_block.grep(Sketchup::Face)

          # Un tablero cerrado tiene al menos 5 o 6 caras y 12 aristas
          if block_faces.length >= 5 && loose_block.grep(Sketchup::Edge).length >= 12
            board_entities = loose_block
            break
          end
        end

        next unless board_entities && !board_entities.empty?

        set_suppress_observer(true)
        begin
          model.start_operation('Auto-Componente MelaCut', true)

          group = model.active_entities.add_group(board_entities)
          comp = group.to_component
          comp_name = next_component_name(model)
          comp.definition.name = comp_name
          comp.name = comp_name

          geom_info = analyze_piece_geometry(comp)
          dict = comp.definition.attribute_dictionary(ATTR_DICT, true)
          dict['espesor_detectado'] = geom_info[:espesor]
          dict['largo_detectado']   = geom_info[:largo]
          dict['ancho_detectado']   = geom_info[:ancho]
          dict['eje_espesor']       = geom_info[:axis]
          dict['custom_nombre']     = comp_name

          is_solid = check_solid_status(comp)
          model.commit_operation

          # Seleccionar el componente recién creado
          model.selection.clear
          model.selection.add(comp)

          # Aviso en la barra de estado inferior
          if is_solid
            Sketchup.status_text = "MelaCut: Creado '#{comp_name}' (#{geom_info[:largo]}x#{geom_info[:ancho]}x#{geom_info[:espesor]}mm) [Sólido OK]"
          else
            Sketchup.status_text = "MelaCut: Aviso - '#{comp_name}' no es un sólido cerrado"
          end

          # Pasar automáticamente a la herramienta Seleccionar (barra espaciadora)
          Sketchup.send_action("selectSelectionTool:")

          inspect_selection(model.selection) if @dialog && @dialog.visible?
        ensure
          set_suppress_observer(false)
        end
      end
    end

    # Observer del Modelo para detectar extrusiones al dar ENTER en Empujar/Tirar
    class MelaCutModelObserver < Sketchup::ModelObserver
      def onTransactionCommit(model)
        return if DionicioGuerrero::MelaCut.suppress_observer?
        # Permitir edición manual de componentes con doble clic: si el usuario está dentro de un componente o grupo, no intervenir
        return if model.active_path && !model.active_path.empty?
        DionicioGuerrero::MelaCut.handle_auto_component(model)
      rescue => e
        puts "[MelaCut ModelObserver error] #{e.message}"
      end
    end

    # Observer de la Aplicación para enlazar automáticamente en nuevos modelos
    class MelaCutAppObserver < Sketchup::AppObserver
      def onNewModel(model)
        DionicioGuerrero::MelaCut.attach_runtime_observers(model)
      end

      def onOpenModel(model)
        DionicioGuerrero::MelaCut.attach_runtime_observers(model)
      end
    end

    def self.attach_runtime_observers(model = Sketchup.active_model)
      return unless model && model.valid?

      @model_observer ||= MelaCutModelObserver.new
      model.remove_observer(@model_observer) rescue nil
      model.add_observer(@model_observer) rescue nil

      Sketchup.status_text = "MelaCut activo: Empujar con medida + ENTER crea componente automáticamente sin ventanas"
    end

    def self.init_system
      @app_observer ||= MelaCutAppObserver.new
      Sketchup.remove_observer(@app_observer) rescue nil
      Sketchup.add_observer(@app_observer) rescue nil

      attach_runtime_observers(Sketchup.active_model)
    end

    # Observer en Tiempo Real para la Seleccion de SketchUp
    class MelaCutSelectionObserver < Sketchup::SelectionObserver
      def onSelectionBulkChange(selection)
        return if DionicioGuerrero::MelaCut.suppress_observer?
        DionicioGuerrero::MelaCut.inspect_selection(selection)
        DionicioGuerrero::MelaCut.inspect_assigner_selection(selection)
        DionicioGuerrero::MelaCut.inspect_ranuras_selection(selection)
      rescue => e
        puts "[MelaCut Observer Error] #{e.message}"
      end

      def onSelectionCleared(selection)
        return if DionicioGuerrero::MelaCut.suppress_observer?
        DionicioGuerrero::MelaCut.inspect_selection(selection)
        DionicioGuerrero::MelaCut.inspect_assigner_selection(selection)
        DionicioGuerrero::MelaCut.inspect_ranuras_selection(selection)
      rescue => e
        puts "[MelaCut Observer Error] #{e.message}"
      end

      def onSelectionAdded(selection, entity)
        return if DionicioGuerrero::MelaCut.suppress_observer?
        DionicioGuerrero::MelaCut.inspect_selection(selection)
        DionicioGuerrero::MelaCut.inspect_assigner_selection(selection)
        DionicioGuerrero::MelaCut.inspect_ranuras_selection(selection)
      rescue => e
        puts "[MelaCut Observer Error] #{e.message}"
      end

      def onSelectionRemoved(selection, entity)
        return if DionicioGuerrero::MelaCut.suppress_observer?
        DionicioGuerrero::MelaCut.inspect_selection(selection)
        DionicioGuerrero::MelaCut.inspect_assigner_selection(selection)
        DionicioGuerrero::MelaCut.inspect_ranuras_selection(selection)
      rescue => e
        puts "[MelaCut Observer Error] #{e.message}"
      end
    end

    # Calcula dimensiones reales del tablero y extrae el material real del modelo
    def self.get_piece_data(entity)
      return nil unless entity.is_a?(Sketchup::ComponentInstance) || entity.is_a?(Sketchup::Group)

      # Obtencion de dimensiones precisas en coordenadas locales (respetando orientacion y rotacion 3D)
      if entity.respond_to?(:definition) && entity.definition && entity.definition.bounds.width > 0
        t = entity.transformation
        x_scale = Math.sqrt(t.to_a[0]**2 + t.to_a[1]**2 + t.to_a[2]**2)
        y_scale = Math.sqrt(t.to_a[4]**2 + t.to_a[5]**2 + t.to_a[6]**2)
        z_scale = Math.sqrt(t.to_a[8]**2 + t.to_a[9]**2 + t.to_a[10]**2)

        db = entity.definition.bounds
        dim_x = (db.width * (x_scale.zero? ? 1.0 : x_scale)).to_mm.round
        dim_y = (db.height * (y_scale.zero? ? 1.0 : y_scale)).to_mm.round
        dim_z = (db.depth * (z_scale.zero? ? 1.0 : z_scale)).to_mm.round
      else
        bb = entity.bounds
        dim_x = bb.width.to_mm.round
        dim_y = bb.height.to_mm.round
        dim_z = bb.depth.to_mm.round
      end

      dims = [dim_x, dim_y, dim_z].sort
      espesor = dims[0]
      ancho   = dims[1]
      largo   = dims[2]

      # Deteccion dinamica del material real aplicado en SketchUp
      mat = entity.material
      if !mat && entity.respond_to?(:definition)
        mat = entity.definition.material
      end

      mat_display = mat ? mat.display_name.to_s.strip : 'Blanco'
      mat_display = 'Blanco' if mat_display.empty?

      # Generar codigo segun nombre del material (ej: Blanco -> BL18, Roble -> RO18, Fondo -> FO03)
      clean_mat = mat_display.gsub(/[^a-zA-Z0-9áéíóúÁÉÍÓÚñÑ ]/, '').strip
      mat_lower = clean_mat.downcase

      prefix = if mat_lower.include?('blanco') || mat_lower.include?('white')
        'BL'
      elsif mat_lower.include?('fondo') || mat_lower.include?('mdf')
        'FO'
      elsif mat_lower.include?('roble') || mat_lower.include?('oak')
        'RO'
      elsif mat_lower.include?('gris') || mat_lower.include?('gray')
        'GR'
      elsif mat_lower.include?('negro') || mat_lower.include?('black')
        'NE'
      elsif mat_lower.include?('cedro')
        'CE'
      elsif clean_mat.length >= 2
        clean_mat[0..1].upcase
      else
        'ME'
      end

      material_code   = "#{prefix}#{espesor < 10 ? sprintf('%02d', espesor) : espesor}"
      material_nombre = clean_mat

      # Leer persistencia previa de AttributeDictionary
      dict = entity.attribute_dictionary(ATTR_DICT)
      dict_def = entity.respond_to?(:definition) ? entity.definition.attribute_dictionary(ATTR_DICT) : nil

      mat_override = (dict && dict['material_codigo']) || (dict_def && dict_def['material_codigo'])
      if mat_override && !mat_override.to_s.strip.empty?
        material_code = mat_override.to_s.strip.upcase
      end

      # Nombre identificador limpio: Priorizar Definicion del Componente (Nombre del componente en SketchUp)
      custom_nom = (dict && dict['custom_nombre']) || (dict_def && dict_def['custom_nombre'])
      if custom_nom && !custom_nom.to_s.strip.empty?
        nombre = custom_nom.to_s
      elsif entity.respond_to?(:definition) && entity.definition && !entity.definition.name.to_s.strip.empty?
        nombre = entity.definition.name.to_s
      elsif !entity.name.to_s.strip.empty?
        nombre = entity.name.to_s
      else
        nombre = "Pieza_#{largo}x#{ancho}"
      end
      nombre = nombre.gsub(/\s+/, ' ').strip

      canto_l1 = (dict && dict['canto_l1']) || (dict_def && dict_def['canto_l1']) || '-'
      canto_l2 = (dict && dict['canto_l2']) || (dict_def && dict_def['canto_l2']) || '-'
      canto_a1 = (dict && dict['canto_a1']) || (dict_def && dict_def['canto_a1']) || '-'
      canto_a2 = (dict && dict['canto_a2']) || (dict_def && dict_def['canto_a2']) || '-'
      veta     = dict ? dict['veta'] : (dict_def ? dict_def['veta'] : true)
      veta     = true if veta.nil?
      ranura_tipo  = (dict && dict['ranura_tipo'])  || (dict_def && dict_def['ranura_tipo'])  || ''
      ranura_lado  = (dict && dict['ranura_lado'])  || (dict_def && dict_def['ranura_lado'])  || 'L2'
      ranura_dist  = (dict && dict['ranura_dist'])  || (dict_def && dict_def['ranura_dist'])  || 18
      ranura_esp   = (dict && dict['ranura_esp'])   || (dict_def && dict_def['ranura_esp'])   || 4
      ranura_prof  = (dict && dict['ranura_prof'])  || (dict_def && dict_def['ranura_prof'])  || 8
      ranura_texto = (dict && dict['ranura_texto']) || (dict_def && dict_def['ranura_texto']) || ''
      ranura_val   = !ranura_texto.to_s.empty? ? ranura_texto : ((dict && dict['ranura']) || (dict_def && dict_def['ranura']) ? 'SÍ' : '-')
      rotado   = dict ? dict['rotado'] : (dict_def ? dict_def['rotado'] : false)

      # Dimensiones geométricas originales del componente 3D
      orig_largo = largo
      orig_ancho = ancho
      base_cantidad = 1

      if rotado
        temp = largo
        largo = ancho
        ancho = temp
      end

      {
        'id'               => entity.persistent_id.to_s,
        'nombre'           => nombre,
        'largo'            => largo,
        'ancho'            => ancho,
        'originalLargo'    => orig_largo,
        'originalAncho'    => orig_ancho,
        'originalCantidad' => base_cantidad,
        'espesor'          => espesor,
        'materialCodigo'   => material_code,
        'materialNombre'   => material_nombre,
        'cantidad'         => base_cantidad,
        'veta'             => veta,
        'cantoL1'          => canto_l1,
        'cantoL2'          => canto_l2,
        'cantoA1'          => canto_a1,
        'cantoA2'          => canto_a2,
        'ranura'           => ranura_val,
        'ranuraTipo'       => ranura_tipo,
        'ranuraLado'       => ranura_lado,
        'ranuraDist'       => ranura_dist,
        'ranuraEsp'        => ranura_esp,
        'ranuraProf'       => ranura_prof,
        'ranuraTexto'      => ranura_texto,
        'rotado'           => rotado
      }
    end

    # Extrae recursivamente todos los componentes y grupos terminales (piezas/tableros individuales).
    # Si el usuario selecciona un mueble completo agrupado, desglosa todos los componentes internos.
    def self.extract_leaf_pieces(entity, list = [])
      return list unless entity.is_a?(Sketchup::ComponentInstance) || entity.is_a?(Sketchup::Group)
      return list if entity.respond_to?(:hidden?) && entity.hidden?

      # Obtener entidades internas
      child_entities = if entity.is_a?(Sketchup::ComponentInstance)
        entity.definition ? entity.definition.entities : []
      else
        entity.entities
      end

      # Buscar subcomponentes o subgrupos dentro de esta entidad
      sub_pieces = child_entities.select { |c| (c.is_a?(Sketchup::ComponentInstance) || c.is_a?(Sketchup::Group)) && !(c.respond_to?(:hidden?) && c.hidden?) }

      if sub_pieces.empty?
        # Es una pieza terminal (tablero individual con caras/aristas)
        list << entity
      else
        # Es un ensamblaje o módulo contenedor (mueble, cajón, etc.) -> extraer recursivamente sus componentes
        sub_pieces.each do |sub|
          extract_leaf_pieces(sub, list)
        end
      end
      list
    end

    # Compara dimensiones de corte (largo × ancho × espesor) en mm, con escala de transformación aplicada
    def self.pieces_same_cut_dimensions?(entities)
      return true if entities.nil? || entities.length <= 1

      reference = nil
      entities.each do |e|
        data = get_piece_data(e)
        return false unless data
        dims = [data['largo'].to_i, data['ancho'].to_i, data['espesor'].to_i]
        if reference.nil?
          reference = dims
        elsif dims != reference
          return false
        end
      end
      true
    end

    def self.plugin_dir
      File.dirname(__FILE__)
    end

    def self.settings_file_path
      File.join(plugin_dir, SETTINGS_FILENAME)
    end

    def self.read_plugin_settings
      path = settings_file_path
      return {} unless File.exist?(path)

      JSON.parse(File.read(path, encoding: 'UTF-8'))
    rescue => e
      puts "[MelaCut] Error leyendo configuración: #{e.message}"
      {}
    end

    def self.write_plugin_settings(hash)
      File.write(settings_file_path, JSON.pretty_generate(hash), encoding: 'UTF-8')
    rescue => e
      puts "[MelaCut] Error guardando configuración: #{e.message}"
    end

    def self.save_plugin_settings_from_js(json_str)
      return if json_str.nil? || json_str.to_s.strip.empty?

      @settings_pending_json = json_str
      @settings_save_generation = (@settings_save_generation || 0) + 1
      generation = @settings_save_generation
      UI.start_timer(0.5, false) do
        next unless generation == @settings_save_generation
        flush_plugin_settings_save
      end
    end

    def self.flush_plugin_settings_save
      json_str = @settings_pending_json
      @settings_pending_json = nil
      return if json_str.nil? || json_str.to_s.strip.empty?

      incoming = JSON.parse(json_str)
      settings = read_plugin_settings
      settings['materials_catalog'] = incoming['materials_catalog'] if incoming.key?('materials_catalog')
      settings['opt_config'] = incoming['opt_config'] if incoming.key?('opt_config')
      write_plugin_settings(settings)
    rescue => e
      puts "[MelaCut] flush_plugin_settings_save: #{e.message}"
    end

    def self.push_ui_settings
      return unless @dialog && @dialog.visible?

      settings = read_plugin_settings
      payload = {}
      payload['materials_catalog'] = settings['materials_catalog'] if settings['materials_catalog']
      payload['opt_config'] = settings['opt_config'] if settings['opt_config']
      return if payload.empty?

      dialog_call_melacut('applyPluginSettings', payload)
    end

    def self.dialog_call_melacut(method_name, data)
      return unless @dialog && @dialog.visible?

      json = data.to_json
      b64 = [json].pack('m0')
      safe_method = method_name.to_s.gsub(/[^a-zA-Z0-9_]/, '')
      @dialog.execute_script(
        "if (window.MelaCut && window.MelaCut.#{safe_method}) { " \
        "window.MelaCut.#{safe_method}(JSON.parse(atob('#{b64}'))); }"
      )
    rescue => e
      puts "[MelaCut dialog_call_melacut] #{e.message}"
    end

    # Envío seguro de JSON a funciones globales en HtmlDialog (evita rotura por comillas en nombres, etc.)
    def self.html_dialog_call_function(dialog, js_function_ref, data = nil)
      return unless dialog && dialog.visible?

      fn = js_function_ref.to_s.strip
      return if fn.empty? || fn !~ /\Awindow\.[a-zA-Z_][a-zA-Z0-9_.]*\z/

      if data.nil?
        dialog.execute_script(
          "if (typeof #{fn} === 'function') { #{fn}(null); }"
        )
      else
        b64 = [data.to_json].pack('m0')
        dialog.execute_script(
          "if (typeof #{fn} === 'function') { #{fn}(JSON.parse(atob('#{b64}'))); }"
        )
      end
    rescue => e
      puts "[MelaCut html_dialog_call_function] #{e.message}"
    end

    def self.sync_main_dialog_piece_update(p_update)
      return unless p_update.is_a?(Hash) && p_update['id']
      dialog_call_melacut('updateSinglePiece', p_update)
    end

    # Inspeccionar la seleccion actual o todo el modelo con soporte recursivo y respeto por el nombre
    def self.inspect_selection(selection = nil, force_reload = false)
      return unless @dialog && @dialog.visible?

      model = Sketchup.active_model
      selection ||= model.selection

      if @despiece_locked && !force_reload
        unless selection.empty?
          locked_leaves = []
          selection.to_a.each { |e| extract_leaf_pieces(e, locked_leaves) }
          if locked_leaves.length == 1 && @has_loaded_pieces
            first_id = locked_leaves.first.persistent_id.to_s
            dialog_call_melacut('selectPieceById', { 'id' => first_id.to_s })
          end
        end
        return
      end

      # 1. Si no hay seleccion activa en SketchUp:
      if selection.empty?
        # Si ya hay una lista de despiece cargada, MANTENERLA INTACTA en la ventana
        if @has_loaded_pieces && !force_reload
          return
        end
        # Al abrir el plugin sin seleccion previa, la lista permanece limpia/vacia
        @has_loaded_pieces = false
        dialog_call_melacut('updatePieces', [])
        return
      else
        source_ents = selection.to_a
      end

      # Extraer recursivamente todas las piezas terminales (tableros individuales)
      all_leaf_pieces = []
      source_ents.each do |e|
        extract_leaf_pieces(e, all_leaf_pieces)
      end

      # Si no hay piezas de corte validas:
      if all_leaf_pieces.empty?
        return
      end

      # 2. Si se selecciona 1 componente y ya hay una lista cargada y NO es forzado:
      # Solo resaltar en la tabla el componente seleccionado
      if all_leaf_pieces.length == 1 && !force_reload && @has_loaded_pieces
        first_id = all_leaf_pieces.first.persistent_id.to_s
        dialog_call_melacut('selectPieceById', { 'id' => first_id.to_s })
        return
      end

      # 3. Si se seleccionan 2 o mas componentes y NO es forzado, avisar para mostrar boton en barra
      if all_leaf_pieces.length >= 2 && !force_reload && @has_loaded_pieces
        count = all_leaf_pieces.length
        dialog_call_melacut('notifyPendingSelection', count)
        return
      end

      # 4. Procesar piezas individuales:
      # AGRUPACIÓN ESTRICTA:
      # Agrupar cuando coincidan medidas (Largo x Ancho x Espesor), material, veta, ranura
      # y cantos totales (sin importar si el canto largo está en L1 o L2, o el ancho en A1 o A2).
      # El grupo toma el nombre del primer componente encontrado.
      grouped_map = {}

      all_leaf_pieces.each do |e|
        data = get_piece_data(e)
        next unless data

        key = Grouping.strict_key_from_piece_hash(data)

        if grouped_map[key]
          grouped_map[key]['cantidad'] += data['cantidad']
          grouped_map[key]['originalCantidad'] = grouped_map[key]['cantidad']
          grouped_map[key]['entity_ids'] << e.persistent_id.to_s
        else
          data['entity_ids'] = [e.persistent_id.to_s]
          data['originalCantidad'] = data['cantidad']
          grouped_map[key] = data
        end
      end

      pieces = []
      idx = 1
      grouped_map.values.each do |p|
        p['correlative'] = idx
        pieces << p
        idx += 1
      end

      @has_loaded_pieces = pieces.any?
      dialog_call_melacut('updatePieces', pieces)
    end

    def self.canto_save_queue_key(data)
      ids = data['entity_ids'] || [data['id']]
      ids.map(&:to_s).sort.join(',')
    end

    def self.apply_canto_data_to_entity(target_entity, data)
      return unless target_entity && target_entity.valid?

      dict = target_entity.attribute_dictionary(ATTR_DICT, true)
      dict['canto_l1'] = data['cantoL1']
      dict['canto_l2'] = data['cantoL2']
      dict['canto_a1'] = data['cantoA1']
      dict['canto_a2'] = data['cantoA2']
      dict['veta']     = data['veta']
      dict['ranura']   = data['ranura']
      dict['ranura_tipo']  = data['ranuraTipo'].to_s if data.key?('ranuraTipo')
      dict['ranura_lado']  = data['ranuraLado'].to_s if data.key?('ranuraLado')
      dict['ranura_dist']  = data['ranuraDist'].to_i if data.key?('ranuraDist')
      dict['ranura_esp']   = data['ranuraEsp'].to_i if data.key?('ranuraEsp')
      dict['ranura_prof']  = data['ranuraProf'].to_i if data.key?('ranuraProf')
      dict['ranura_texto'] = data['ranuraTexto'].to_s if data.key?('ranuraTexto')
      dict['rotado']   = data['rotado']
      dict['custom_nombre'] = data['nombre'].to_s if data['nombre']
      if data.key?('materialCodigo') && !data['materialCodigo'].to_s.strip.empty?
        dict['material_codigo'] = data['materialCodigo'].to_s.strip.upcase
      end
      target_entity.name = data['nombre'].to_s if data['nombre'] && !data['nombre'].to_s.empty? && target_entity.respond_to?(:name=)

      return unless target_entity.respond_to?(:definition) && target_entity.definition

      def_dict = target_entity.definition.attribute_dictionary(ATTR_DICT, true)
      def_dict['canto_l1'] = data['cantoL1']
      def_dict['canto_l2'] = data['cantoL2']
      def_dict['canto_a1'] = data['cantoA1']
      def_dict['canto_a2'] = data['cantoA2']
      def_dict['veta']     = data['veta']
      def_dict['ranura']   = data['ranura']
      def_dict['ranura_tipo']  = data['ranuraTipo'].to_s if data.key?('ranuraTipo')
      def_dict['ranura_lado']  = data['ranuraLado'].to_s if data.key?('ranuraLado')
      def_dict['ranura_dist']  = data['ranuraDist'].to_i if data.key?('ranuraDist')
      def_dict['ranura_esp']   = data['ranuraEsp'].to_i if data.key?('ranuraEsp')
      def_dict['ranura_prof']  = data['ranuraProf'].to_i if data.key?('ranuraProf')
      def_dict['ranura_texto'] = data['ranuraTexto'].to_s if data.key?('ranuraTexto')
      def_dict['rotado']   = data['rotado']
      def_dict['custom_nombre'] = data['nombre'].to_s if data['nombre']
      if data.key?('materialCodigo') && !data['materialCodigo'].to_s.strip.empty?
        def_dict['material_codigo'] = data['materialCodigo'].to_s.strip.upcase
      end
      target_entity.definition.name = data['nombre'].to_s if data['nombre'] && !data['nombre'].to_s.empty?
    end

    # Guardar cantos, dimensiones y propiedades en TODAS las entidades del grupo (con debounce)
    def self.save_canto_data(piece_json)
      return if piece_json.nil? || piece_json.to_s.strip.empty?

      data = JSON.parse(piece_json)
      @canto_pending_pieces ||= {}
      @canto_pending_pieces[canto_save_queue_key(data)] = data
      @canto_save_generation = (@canto_save_generation || 0) + 1
      generation = @canto_save_generation
      UI.start_timer(0.3, false) do
        next unless generation == @canto_save_generation
        flush_canto_data_save
      end
    rescue => e
      puts "[MelaCut save_canto_data] #{e.message}"
    end

    def self.flush_canto_data_save
      pending = @canto_pending_pieces
      @canto_pending_pieces = {}
      return if pending.nil? || pending.empty?

      model = Sketchup.active_model
      return unless model && model.valid?

      model.start_operation('MelaCut: Guardar Despiece', true)
      pending.each_value do |data|
        target_ids = data['entity_ids'] || [data['id']]
        target_ids.each do |raw_id|
          target_entity = model.find_entity_by_persistent_id(raw_id.to_i)
          apply_canto_data_to_entity(target_entity, data)
        end
      end
      model.commit_operation

      inspect_assigner_selection if @assigner_dialog && @assigner_dialog.visible?
      inspect_ranuras_selection if @ranuras_dialog && @ranuras_dialog.visible?
    rescue => e
      puts "[MelaCut flush_canto_data_save] #{e.message}"
    end

    def self.ensure_observer
      model = Sketchup.active_model
      return unless model && model.valid?
      if @observer && model.selection
        model.selection.remove_observer(@observer) rescue nil
      end
      @observer = MelaCutSelectionObserver.new
      model.selection.add_observer(@observer)
    end

    def self.check_cleanup_observer
      if (@dialog.nil? || !@dialog.visible?) && (@assigner_dialog.nil? || !@assigner_dialog.visible?) && (@ranuras_dialog.nil? || !@ranuras_dialog.visible?)
        model = Sketchup.active_model
        if @observer && model && model.valid?
          model.selection.remove_observer(@observer) rescue nil
        end
        @observer = nil
      end
    end

    def self.close_all_dialogs
      if @dialog && @dialog.visible?
        @dialog.close rescue nil
        @dialog = nil
      end
      if @assigner_dialog && @assigner_dialog.visible?
        @assigner_dialog.close rescue nil
        @assigner_dialog = nil
      end
      if @ranuras_dialog && @ranuras_dialog.visible?
        @ranuras_dialog.close rescue nil
        @ranuras_dialog = nil
      end
      check_cleanup_observer
    end

    def self.show_dialog
      ensure_observer
      @has_loaded_pieces = false

      if @dialog && @dialog.visible?
        @dialog.bring_to_front
        @dialog.set_size(1020, 640)
        inspect_selection(nil, true)
        return
      end

      html_path = File.join(File.dirname(__FILE__), 'dialog.html')

      @dialog = UI::HtmlDialog.new({
        :dialog_title    => "MelaCut v#{EXTENSION_VERSION}",
        :preferences_key => nil,
        :scrollable      => true,
        :resizable       => true,
        :width           => 1020,
        :height          => 640,
        :left            => 100,
        :top             => 100,
        :min_width       => 840,
        :min_height      => 480
      })

      if File.exist?(html_path)
        @dialog.set_file(html_path)
      else
        fallback_path = File.join('melacut', 'dialog.html')
        @dialog.set_file(fallback_path)
      end
      @dialog.set_size(1020, 640)

      @dialog.add_action_callback('ready') do |action_context, *args|
        push_ui_settings
        inspect_selection(Sketchup.active_model.selection, true)
      end

      @dialog.add_action_callback('savePluginSettings') do |action_context, json_str|
        save_plugin_settings_from_js(json_str)
      end

      @dialog.add_action_callback('loadPluginSettings') do |action_context, *args|
        push_ui_settings
      end

      @dialog.add_action_callback('logError') do |action_context, err_msg|
        puts "[MelaCut JS Error] #{err_msg}"
      end

      @dialog.add_action_callback('saveCantoData') do |action_context, piece_json|
        save_canto_data(piece_json)
      end

      @dialog.add_action_callback('flushCantoData') do |action_context, *args|
        flush_canto_data_save
      end

      @dialog.add_action_callback('toggleLock') do |action_context, locked_val|
        @despiece_locked = (locked_val.to_s == 'true')
      end

      @dialog.add_action_callback('downloadCSV') do |action_context, csv_data|
        save_path = UI.savepanel('Guardar Despiece CSV - MelaCut', nil, "despiece_melacut_#{Time.now.strftime('%Y%m%d')}.csv")
        if save_path && !save_path.empty?
          save_path += '.csv' unless save_path.downcase.end_with?('.csv')
          File.open(save_path, 'w:utf-8') { |f| f.write(csv_data) }
          UI.messagebox("Despiece guardado exitosamente en:\n#{save_path}")
        end
      end

      @dialog.add_action_callback('downloadDXF') do |action_context, dxf_data|
        save_path = UI.savepanel('Guardar Despiece DXF - MelaCut', nil, "despiece_melacut_#{Time.now.strftime('%Y%m%d')}.dxf")
        if save_path && !save_path.empty?
          save_path += '.dxf' unless save_path.downcase.end_with?('.dxf')
          File.open(save_path, 'w:utf-8') { |f| f.write(dxf_data) }
          UI.messagebox("DXF guardado en:\n#{save_path}")
        end
      end

      @dialog.add_action_callback('refreshSelection') do |action_context, *args|
        inspect_selection(Sketchup.active_model.selection, true)
      end

      @dialog.add_action_callback('selectEntity') do |action_context, raw_ids|
        model = Sketchup.active_model
        ids = if raw_ids.is_a?(Array)
          raw_ids
        elsif raw_ids.to_s.include?(',')
          raw_ids.to_s.split(',')
        else
          [raw_ids.to_s]
        end

        ents = ids.map { |raw_id| model.find_entity_by_persistent_id(raw_id.to_i) }.compact.select { |e| e.respond_to?(:valid?) && e.valid? }
        if ents.any?
          @suppress_observer = true
          model.selection.clear
          ents.each { |e| model.selection.add(e) }
          inspect_assigner_selection(model.selection) if @assigner_dialog && @assigner_dialog.visible?
          inspect_ranuras_selection(model.selection) if @ranuras_dialog && @ranuras_dialog.visible?
          UI.start_timer(0.2, false) { @suppress_observer = false }
        end
      end

      @dialog.add_action_callback('openRanurasDialog') do |action_context, entity_id|
        model = Sketchup.active_model
        if entity_id && !entity_id.to_s.empty?
          ent = model.find_entity_by_persistent_id(entity_id.to_i)
          if ent
            ent.hidden = false if ent.respond_to?(:hidden?) && ent.hidden?
            @suppress_observer = true
            model.selection.clear
            model.selection.add(ent)
            inspect_assigner_selection(model.selection) if @assigner_dialog && @assigner_dialog.visible?
            inspect_ranuras_selection(model.selection) if @ranuras_dialog && @ranuras_dialog.visible?
            UI.start_timer(0.2, false) { @suppress_observer = false }
          end
        end
        show_ranuras_dialog
      end

      @dialog.set_on_closed do
        flush_canto_data_save
        flush_plugin_settings_save
        @dialog = nil
        @has_loaded_pieces = false
        unhide_all_components
        check_cleanup_observer
      end

      @dialog.show
      @dialog.set_size(1020, 640)

      # Carga automática inmediata garantizada al abrir el plugin:
      # Se programan timers de respaldo para que, independientemente de la velocidad de inicio de Chromium CEF,
      # las piezas seleccionadas se carguen de inmediato sin necesidad de pulsar refrescar.
      UI.start_timer(0.15, false) do
        inspect_selection(Sketchup.active_model.selection, true) if @dialog && @dialog.visible?
      end
      UI.start_timer(0.45, false) do
        inspect_selection(Sketchup.active_model.selection, true) if @dialog && @dialog.visible?
      end
      UI.start_timer(0.9, false) do
        if @dialog && @dialog.visible? && !@has_loaded_pieces && Sketchup.active_model.selection.any?
          inspect_selection(Sketchup.active_model.selection, true)
        end
      rescue => e
        puts "[MelaCut Error show_dialog] #{e.message}\n#{e.backtrace.join("\n")}"
        UI.messagebox("Error al iniciar MelaCut: #{e.message}") rescue nil
      end
    end

    # ==========================================================================
    # ASIGNADOR DE CANTOS Y NOMBRE (Mini-Ventana Flotante en Tiempo Real)
    # ==========================================================================
    def self.show_assigner_dialog
      model = Sketchup.active_model
      return unless model && model.valid?

      # Requisito: Cuando no hay ningun componente seleccionado, la herramienta no debe arrancar
      sel = model.selection
      has_piece = sel.any? { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
      unless has_piece
        UI.messagebox("Por favor, seleccione uno o varios componentes en SketchUp antes de abrir el Asignador de cantos.")
        return
      end

      ensure_observer

      if @assigner_dialog && @assigner_dialog.visible?
        @assigner_dialog.bring_to_front
        inspect_assigner_selection
        return
      end

      html_path = File.join(File.dirname(__FILE__), 'assigner_dialog.html')

      @assigner_dialog = UI::HtmlDialog.new({
        :dialog_title    => 'Asignador de cantos y nombre - MelaCut',
        :preferences_key => nil,
        :scrollable      => false,
        :resizable       => true,
        :width           => 450,
        :height          => 230,
        :left            => 120,
        :top             => 120,
        :min_width       => 400,
        :min_height      => 210
      })

      if File.exist?(html_path)
        @assigner_dialog.set_file(html_path)
      else
        @assigner_dialog.set_file(File.join('melacut', 'assigner_dialog.html'))
      end
      @assigner_dialog.set_size(440, 220)

      @assigner_dialog.add_action_callback('ready') do |action_context, *args|
        inspect_assigner_selection
      end

      @assigner_dialog.add_action_callback('saveAssignerData') do |action_context, json_str|
        save_assigner_data(json_str)
      end

      @assigner_dialog.add_action_callback('hideSelected') do |action_context, *args|
        flush_assigner_data_save
        model = Sketchup.active_model
        unless model.selection.empty?
          model.start_operation('MelaCut Guardar y Ocultar', true)
          model.selection.each do |e|
            e.hidden = true if e.respond_to?(:hidden=)
          end
          model.commit_operation
          model.selection.clear
          inspect_assigner_selection
          inspect_selection(nil, true) if @dialog && @dialog.visible?
        end
      end

      @assigner_dialog.set_on_closed do
        flush_assigner_data_save
        @assigner_dialog = nil
        @modified_entities_to_hide = []
        unhide_all_components
        check_cleanup_observer
      end

      @assigner_dialog.show
      @assigner_dialog.set_size(440, 220)
      UI.start_timer(0.15, false) do
        inspect_assigner_selection if @assigner_dialog && @assigner_dialog.visible?
      end
      UI.start_timer(0.45, false) do
        inspect_assigner_selection if @assigner_dialog && @assigner_dialog.visible?
      end
    end

    def self.inspect_assigner_selection(sel = nil)
      return unless @assigner_dialog && @assigner_dialog.visible?
      sel ||= Sketchup.active_model.selection

      ents = sel.select { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
      if ents.any?
        curr_ids = ents.map { |e| e.valid? ? e.persistent_id : nil }.compact

        # Punto 6: Cada vez que se realiza un cambio en un componente y se selecciona otro, ocultar el anterior
        if @modified_entities_to_hide && @modified_entities_to_hide.any?
          to_hide = @modified_entities_to_hide.select { |e| e && e.valid? && !curr_ids.include?(e.persistent_id) }
          if to_hide.any?
            model = Sketchup.active_model
            @suppress_observer = true
            model.start_operation('MelaCut Ocultar Pieza Canteada', true)
            to_hide.each do |prev_e|
              prev_e.hidden = true if prev_e.respond_to?(:hidden=)
            end
            model.commit_operation
            @suppress_observer = false
            @modified_entities_to_hide.reject! { |e| !e.valid? || e.hidden? }
          end
        end

        @last_assigner_entities = ents
        @last_assigner_entity = ents.first
        data = get_piece_data(ents.first)
        data['selected_count'] = ents.length
        data['selected_ids'] = ents.map { |e| e.persistent_id.to_s }
        data['same_dims'] = pieces_same_cut_dimensions?(ents)
        if ents.length > 1
          # Comparar nombres de todos los componentes seleccionados
          names = ents.map { |e|
            d = get_piece_data(e)
            d ? d['nombre'].to_s.strip : ''
          }
          first_name = names.first
          all_same = names.all? { |n| n == first_name && !n.empty? }
          data['nombre'] = all_same ? first_name : ''
          data['is_full_design'] = ents.length > 10
        else
          data['is_full_design'] = false
        end
        html_dialog_call_function(@assigner_dialog, 'window.updateSelection', data)
      else
        # Lógica: Cuando se hace clic en el espacio de trabajo vacío sin seleccionar nada,
        # el componente en el que se hicieron cambios también se oculta automáticamente.
        if @modified_entities_to_hide && @modified_entities_to_hide.any?
          to_hide = @modified_entities_to_hide.select { |e| e && e.valid? }
          if to_hide.any?
            model = Sketchup.active_model
            @suppress_observer = true
            model.start_operation('MelaCut Ocultar Pieza Canteada', true)
            to_hide.each do |prev_e|
              prev_e.hidden = true if prev_e.respond_to?(:hidden=)
            end
            model.commit_operation
            @suppress_observer = false
            @modified_entities_to_hide.clear
          end
        end

        @last_assigner_entities = []
        @last_assigner_entity = nil
        html_dialog_call_function(@assigner_dialog, 'window.updateSelection', nil)
      end
    end

    def self.save_assigner_data(json_str)
      return if json_str.nil? || json_str.empty?

      @assigner_pending_json = json_str
      @assigner_save_generation = (@assigner_save_generation || 0) + 1
      generation = @assigner_save_generation
      UI.start_timer(0.3, false) do
        next unless generation == @assigner_save_generation
        flush_assigner_data_save
      end
    end

    def self.flush_assigner_data_save
      json_str = @assigner_pending_json
      @assigner_pending_json = nil
      return if json_str.nil? || json_str.to_s.strip.empty?

      begin
        data = JSON.parse(json_str)
        target_ids = data['selected_ids'] || [data['id']]
        model = Sketchup.active_model
        return unless model && model.valid?

        model.start_operation('MelaCut Asignar Canto y Nombre', true)

        should_update_name = data['nombre'] && !data['nombre'].to_s.strip.empty?
        @modified_entities_to_hide ||= []

        target_ids.each do |raw_id|
          target_entity = model.find_entity_by_persistent_id(raw_id.to_i)
          next unless target_entity && target_entity.valid?
          @modified_entities_to_hide << target_entity unless @modified_entities_to_hide.include?(target_entity)

          dict = target_entity.attribute_dictionary(ATTR_DICT, true)
          dict['canto_l1'] = data['cantoL1'] if data.key?('cantoL1')
          dict['canto_l2'] = data['cantoL2'] if data.key?('cantoL2')
          dict['canto_a1'] = data['cantoA1'] if data.key?('cantoA1')
          dict['canto_a2'] = data['cantoA2'] if data.key?('cantoA2')

          if should_update_name
            new_name = data['nombre'].to_s.strip
            dict['custom_nombre'] = new_name
            target_entity.name = new_name if target_entity.respond_to?(:name=)
          end

          if target_entity.respond_to?(:definition)
            def_dict = target_entity.definition.attribute_dictionary(ATTR_DICT, true)
            def_dict['canto_l1'] = data['cantoL1'] if data.key?('cantoL1')
            def_dict['canto_l2'] = data['cantoL2'] if data.key?('cantoL2')
            def_dict['canto_a1'] = data['cantoA1'] if data.key?('cantoA1')
            def_dict['canto_a2'] = data['cantoA2'] if data.key?('cantoA2')

            if should_update_name
              new_name = data['nombre'].to_s.strip
              def_dict['custom_nombre'] = new_name
              target_entity.definition.name = new_name
            end
          end
        end

        model.commit_operation

        if @dialog && @dialog.visible?
          target_ids.each do |tid|
            p_update = {
              'id' => tid.to_s,
              'cantoL1' => data['cantoL1'],
              'cantoL2' => data['cantoL2'],
              'cantoA1' => data['cantoA1'],
              'cantoA2' => data['cantoA2'],
              'nombre' => should_update_name ? data['nombre'].to_s.strip : nil
            }
            sync_main_dialog_piece_update(p_update)
          end
        end
      rescue => e
        puts "Error MelaCut flush_assigner_data_save: #{e.message}"
      end
    end

    # ==========================================================================
    # HERRAMIENTA RANURAS (Mini-Ventana Flotante en Tiempo Real)
    # ==========================================================================
    def self.show_ranuras_dialog
      model = Sketchup.active_model
      return unless model && model.valid?

      sel = model.selection
      has_piece = sel.any? { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
      unless has_piece
        UI.messagebox("Por favor, seleccione uno o varios componentes en SketchUp antes de abrir Ranuras.")
        return
      end

      ensure_observer

      if @ranuras_dialog && @ranuras_dialog.visible?
        @ranuras_dialog.bring_to_front
        inspect_ranuras_selection
        return
      end

      html_path = File.join(File.dirname(__FILE__), 'ranuras_dialog.html')

      @ranuras_dialog = UI::HtmlDialog.new({
        :dialog_title    => 'Ranuras - MelaCut',
        :preferences_key => nil,
        :scrollable      => false,
        :resizable       => true,
        :width           => 450,
        :height          => 330,
        :left            => 150,
        :top             => 150,
        :min_width       => 410,
        :min_height      => 290
      })

      if File.exist?(html_path)
        @ranuras_dialog.set_file(html_path)
      else
        @ranuras_dialog.set_file(File.join('melacut', 'ranuras_dialog.html'))
      end
      @ranuras_dialog.set_size(450, 330)

      @ranuras_dialog.add_action_callback('ready') do |action_context, *args|
        inspect_ranuras_selection
      end

      @ranuras_dialog.add_action_callback('saveRanuraData') do |action_context, json_str|
        save_ranura_data(json_str)
      end

      @ranuras_dialog.add_action_callback('hideSelected') do |action_context, *args|
        flush_ranura_data_save
        model = Sketchup.active_model
        next unless model && model.valid?

        to_hide = model.selection.to_a.select { |e| e.respond_to?(:hidden=) }
        if @modified_ranuras_to_hide && @modified_ranuras_to_hide.any?
          to_hide = (to_hide + @modified_ranuras_to_hide).uniq.select { |e| e && e.valid? }
        end

        if to_hide.any?
          @suppress_observer = true
          model.start_operation('MelaCut Guardar y Ocultar Ranura', true)
          to_hide.each do |e|
            e.hidden = true if e.respond_to?(:hidden=)
          end
          model.commit_operation
          @suppress_observer = false
          model.selection.clear
          @modified_ranuras_to_hide.clear if @modified_ranuras_to_hide

          if @ranuras_dialog && @ranuras_dialog.visible?
            html_dialog_call_function(@ranuras_dialog, 'window.updateSelection', nil)
          end
          inspect_selection(nil, true) if @dialog && @dialog.visible?
        end
      end

      @ranuras_dialog.add_action_callback('closeDialog') do |action_context, *args|
        @ranuras_dialog.close if @ranuras_dialog
      end

      @ranuras_dialog.set_on_closed do
        flush_ranura_data_save
        @ranuras_dialog = nil
        @modified_ranuras_to_hide = []
        unhide_all_components
        check_cleanup_observer
      end

      @ranuras_dialog.show
      @ranuras_dialog.set_size(450, 330)
      UI.start_timer(0.15, false) do
        inspect_ranuras_selection if @ranuras_dialog && @ranuras_dialog.visible?
      end
      UI.start_timer(0.45, false) do
        inspect_ranuras_selection if @ranuras_dialog && @ranuras_dialog.visible?
      end
    end

    def self.inspect_ranuras_selection(sel = nil)
      return unless @ranuras_dialog && @ranuras_dialog.visible?
      sel ||= Sketchup.active_model.selection

      ents = sel.select { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
      if ents.any?
        curr_ids = ents.map { |e| e.valid? ? e.persistent_id : nil }.compact

        # Ocultar la pieza modificada anterior al seleccionar una nueva
        if @modified_ranuras_to_hide && @modified_ranuras_to_hide.any?
          to_hide = @modified_ranuras_to_hide.select { |e| e && e.valid? && !curr_ids.include?(e.persistent_id) }
          if to_hide.any?
            model = Sketchup.active_model
            @suppress_observer = true
            model.start_operation('MelaCut Ocultar Pieza Ranurada', true)
            to_hide.each do |prev_e|
              prev_e.hidden = true if prev_e.respond_to?(:hidden=)
            end
            model.commit_operation
            @suppress_observer = false
            @modified_ranuras_to_hide.reject! { |e| !e.valid? || e.hidden? }
          end
        end

        primary_ent = ents.first
        data = get_piece_data(primary_ent)
        data['selected_ids'] = curr_ids
        data['selected_count'] = ents.length

        html_dialog_call_function(@ranuras_dialog, 'window.updateSelection', data)
      else
        # Si se deselecciona o hace clic fuera en el 3D
        if @modified_ranuras_to_hide && @modified_ranuras_to_hide.any?
          to_hide = @modified_ranuras_to_hide.select { |e| e && e.valid? }
          if to_hide.any?
            model = Sketchup.active_model
            @suppress_observer = true
            model.start_operation('MelaCut Ocultar Pieza Ranurada', true)
            to_hide.each do |prev_e|
              prev_e.hidden = true if prev_e.respond_to?(:hidden=)
            end
            model.commit_operation
            @suppress_observer = false
            @modified_ranuras_to_hide.clear
          end
        end
        html_dialog_call_function(@ranuras_dialog, 'window.updateSelection', nil)
      end
    end

    def self.save_ranura_data(json_str)
      return if json_str.nil? || json_str.empty?

      @ranura_pending_json = json_str
      @ranura_save_generation = (@ranura_save_generation || 0) + 1
      generation = @ranura_save_generation
      UI.start_timer(0.3, false) do
        next unless generation == @ranura_save_generation
        flush_ranura_data_save
      end
    end

    def self.flush_ranura_data_save
      json_str = @ranura_pending_json
      @ranura_pending_json = nil
      return if json_str.nil? || json_str.to_s.strip.empty?

      begin
        data = JSON.parse(json_str)
        target_ids = data['selected_ids'] || [data['id']]
        model = Sketchup.active_model
        return unless model && model.valid?

        model.start_operation('MelaCut Asignar Ranura', true)

        @modified_ranuras_to_hide ||= []

        target_ids.each do |raw_id|
          target_entity = model.find_entity_by_persistent_id(raw_id.to_i)
          next unless target_entity && target_entity.valid?
          @modified_ranuras_to_hide << target_entity unless @modified_ranuras_to_hide.include?(target_entity)

          dict = target_entity.attribute_dictionary(ATTR_DICT, true)
          dict['ranura_tipo']  = data['tipo'].to_s
          dict['ranura_lado']  = data['lado'].to_s
          dict['ranura_dist']  = data['dist'].to_i
          dict['ranura_esp']   = data['esp'].to_i
          dict['ranura_prof']  = data['prof'].to_i
          dict['ranura_texto'] = data['texto'].to_s
          dict['ranura']       = (data['tipo'].to_s != 'NINGUNA' && !data['texto'].to_s.empty?)

          if target_entity.is_a?(Sketchup::ComponentInstance) && target_entity.definition
            def_dict = target_entity.definition.attribute_dictionary(ATTR_DICT, true)
            def_dict['ranura_tipo']  = data['tipo'].to_s
            def_dict['ranura_lado']  = data['lado'].to_s
            def_dict['ranura_dist']  = data['dist'].to_i
            def_dict['ranura_esp']   = data['esp'].to_i
            def_dict['ranura_prof']  = data['prof'].to_i
            def_dict['ranura_texto'] = data['texto'].to_s
            def_dict['ranura']       = (data['tipo'].to_s != 'NINGUNA' && !data['texto'].to_s.empty?)
          end
        end

        model.commit_operation

        if @dialog && @dialog.visible?
          target_ids.each do |tid|
            p_update = {
              'id' => tid.to_s,
              'ranura' => data['texto'].to_s.empty? || data['tipo'].to_s == 'NINGUNA' ? '-' : data['texto'].to_s,
              'ranuraTipo' => data['tipo'],
              'ranuraLado' => data['lado'],
              'ranuraDist' => data['dist'],
              'ranuraEsp'  => data['esp'],
              'ranuraProf' => data['prof'],
              'ranuraTexto'=> data['texto']
            }
            sync_main_dialog_piece_update(p_update)
          end
        end
      rescue => e
        puts "Error MelaCut flush_ranura_data_save: #{e.message}"
      end
    end

    def self.hide_selected_components
      model = Sketchup.active_model
      if model.selection.empty?
        UI.messagebox('Seleccione un componente para ocultar.')
        return
      end
      model.start_operation('MelaCut Ocultar', true)
      model.selection.each do |e|
        e.hidden = true if e.respond_to?(:hidden=)
      end
      model.commit_operation
      inspect_assigner_selection
      inspect_selection if @dialog && @dialog.visible?
    end

    def self.unhide_entities_recursive(entities)
      return unless entities

      entities.each do |e|
        next unless e.valid?
        e.hidden = false if e.respond_to?(:hidden=)
        if e.is_a?(Sketchup::Group)
          unhide_entities_recursive(e.entities)
        elsif e.is_a?(Sketchup::ComponentInstance) && e.definition
          unhide_entities_recursive(e.definition.entities)
        end
      rescue
        next
      end
    end

    def self.unhide_all_components
      model = Sketchup.active_model
      return unless model && model.valid?

      model.start_operation('MelaCut Mostrar Todo', true)
      unhide_entities_recursive(model.entities)
      model.definitions.each do |defn|
        next unless defn && defn.valid?
        next if defn.respond_to?(:image?) && defn.image?
        unhide_entities_recursive(defn.entities)
      end
      model.commit_operation
      inspect_assigner_selection
      inspect_selection if @dialog && @dialog.visible?
    end

    unless file_loaded?(__FILE__)
      icons_dir = File.join(File.dirname(__FILE__), 'icons')
      svg_main     = File.join(icons_dir, 'melacut_logo.svg')
      png_assigner = File.join(icons_dir, 'asignador_cantos.png')
      svg_assigner = File.join(icons_dir, 'asignador_cantos.svg')
      svg_ranuras  = File.join(icons_dir, 'ranura.svg')
      png_ranuras  = File.join(icons_dir, 'ranura.png')
      svg_hide     = File.join(icons_dir, 'ocultar.svg')
      svg_unhide   = File.join(icons_dir, 'mostrar_todo.svg')

      # 1. Inspector de Despiece General
      cmd_main = UI::Command.new('MelaCut') {
        show_dialog
      }
      cmd_main.tooltip = "MelaCut v#{EXTENSION_VERSION} - Inspector de Despiece"
      cmd_main.status_bar_text = 'Inspector de despiece y asignacion de cantos de melamina'
      if File.exist?(svg_main)
        cmd_main.small_icon = svg_main
        cmd_main.large_icon = svg_main
      end

      # 2. Asignador de Cantos y Nombre
      cmd_assigner = UI::Command.new('Asignador de Cantos y Nombre') {
        show_assigner_dialog
      }
      cmd_assigner.tooltip = 'Asignador de cantos y nombre - MelaCut'
      cmd_assigner.status_bar_text = 'Asignar cantos (L1, L2, A1, A2) y renombrar componente en tiempo real'
      if File.exist?(png_assigner)
        cmd_assigner.small_icon = png_assigner
        cmd_assigner.large_icon = png_assigner
      elsif File.exist?(svg_assigner)
        cmd_assigner.small_icon = svg_assigner
        cmd_assigner.large_icon = svg_assigner
      end

      # 3. Ranuras
      cmd_ranuras = UI::Command.new('Ranuras') {
        show_ranuras_dialog
      }
      cmd_ranuras.tooltip = 'Ranuras - MelaCut'
      cmd_ranuras.status_bar_text = 'Configurar ranuras (básica, simple, D25, vidrio, personalizada)'
      if File.exist?(svg_ranuras)
        cmd_ranuras.small_icon = svg_ranuras
        cmd_ranuras.large_icon = svg_ranuras
      elsif File.exist?(png_ranuras)
        cmd_ranuras.small_icon = png_ranuras
        cmd_ranuras.large_icon = png_ranuras
      end

      # 4. Auto-Componente al Empujar (Toggle)
      cmd_smart = UI::Command.new('Auto-Componente al Empujar') {
        toggle_smart_mode
      }
      cmd_smart.tooltip = 'MelaCut - Activar/Desactivar creación automática de componente al empujar'
      cmd_smart.status_bar_text = 'Empuja una pieza y al dar ENTER se crea automáticamente el componente'
      if File.exist?(svg_main)
        cmd_smart.small_icon = svg_main
        cmd_smart.large_icon = svg_main
      end

      # 5. Ocultar Componente
      cmd_hide = UI::Command.new('Ocultar Componente') {
        hide_selected_components
      }
      cmd_hide.tooltip = 'Ocultar componente seleccionado'
      cmd_hide.status_bar_text = 'Oculta el componente seleccionado en el diseño 3D'
      if File.exist?(svg_hide)
        cmd_hide.small_icon = svg_hide
        cmd_hide.large_icon = svg_hide
      end

      # 6. Guías 3D de ranura (líneas de construcción)
      cmd_ranura_guide = UI::Command.new('Guías de ranura 3D') {
        RanuraGeometry.update_selection_guides
      }
      cmd_ranura_guide.tooltip = 'Dibujar guías de ranura en la selección'
      cmd_ranura_guide.status_bar_text = 'Líneas de construcción según metadatos MelaCut (no modifica sólidos)'
      if File.exist?(svg_ranuras)
        cmd_ranura_guide.small_icon = svg_ranuras
        cmd_ranura_guide.large_icon = svg_ranuras
      end

      # 7. Mostrar Todo
      cmd_unhide = UI::Command.new('Mostrar Todo') {
        unhide_all_components
      }
      cmd_unhide.tooltip = 'Mostrar todas las piezas ocultas'
      cmd_unhide.status_bar_text = 'Restaura la visibilidad de todas las piezas del modelo'
      if File.exist?(svg_unhide)
        cmd_unhide.small_icon = svg_unhide
        cmd_unhide.large_icon = svg_unhide
      end

      # Toolbar MelaCut
      toolbar = UI::Toolbar.new('MelaCut')
      toolbar.add_item(cmd_main)
      toolbar.add_item(cmd_assigner)
      toolbar.add_item(cmd_ranuras)
      toolbar.add_item(cmd_smart)
      toolbar.add_item(cmd_ranura_guide)
      toolbar.add_item(cmd_hide)
      toolbar.add_item(cmd_unhide)
      toolbar.restore

      # Menú Extensions / Plugins (Compatible con SketchUp en español e inglés)
      menu = UI.menu('Extensions') || UI.menu('Plugins')
      if menu
        sub = menu.add_submenu('MelaCut')
        sub.add_item(cmd_main)
        sub.add_item(cmd_assigner)
        sub.add_item(cmd_ranuras)
        sub.add_item(cmd_ranura_guide)
        sub.add_separator
        sub.add_item(cmd_smart)
        sub.add_separator
        sub.add_item(cmd_hide)
        sub.add_item(cmd_unhide)
      end

      # Inicialización automática del sistema de modelado inteligente y observers
      init_system

      file_loaded(__FILE__)
    end
  end
end
