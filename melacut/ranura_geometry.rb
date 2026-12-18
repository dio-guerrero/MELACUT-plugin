# frozen_string_literal: true

module DionicioGuerrero
  module MelaCut
    module RanuraGeometry
      GUIDE_GROUP_NAME = 'MelaCut_RanuraGuia'.freeze

      module_function

      def clear_guides(entity)
        return unless entity.is_a?(Sketchup::ComponentInstance) || entity.is_a?(Sketchup::Group)

        container = entity.is_a?(Sketchup::ComponentInstance) ? entity.definition.entities : entity.entities
        groups = container.grep(Sketchup::Group).select { |g| g.valid? && g.name == GUIDE_GROUP_NAME }
        container.erase_entities(groups) if groups.any?
      end

      def update_guides_for_entity(entity)
        return unless entity.is_a?(Sketchup::ComponentInstance) || entity.is_a?(Sketchup::Group)

        data = DionicioGuerrero::MelaCut.get_piece_data(entity)
        return unless data

        tipo = data['ranuraTipo'].to_s
        return if tipo.empty? || tipo.upcase == 'NINGUNA'

        clear_guides(entity)

        defn = entity.is_a?(Sketchup::ComponentInstance) ? entity.definition : nil
        bb = defn ? defn.bounds : entity.bounds
        return if bb.width.to_f.zero? || bb.height.to_f.zero?

        dist = data['ranuraDist'].to_f.mm
        largo = data['largo'].to_f.mm
        ancho = data['ancho'].to_f.mm
        esp = [data['espesor'].to_f.mm, 1.mm].max

        lado = data['ranuraLado'].to_s.upcase
        z = bb.min.z + (esp * 0.5)

        y0 = bb.min.y
        y1 = bb.min.y + ancho
        x0 = bb.min.x
        x1 = bb.min.x + largo

        line_pts = case lado
                   when 'L1' then [[x0 + dist, y0, z], [x0 + dist, y1, z]]
                   when 'A1' then [[x0, y0 + dist, z], [x1, y0 + dist, z]]
                   when 'A2' then [[x0, y1 - dist, z], [x1, y1 - dist, z]]
                   else [[x1 - dist, y0, z], [x1 - dist, y1, z]]
                   end

        container = defn ? defn.entities : entity.entities
        group = container.add_group
        group.name = GUIDE_GROUP_NAME
        edge = group.entities.add_line(line_pts[0], line_pts[1])
        edge.construction = true if edge.respond_to?(:construction=)
      end

      def update_selection_guides
        model = Sketchup.active_model
        return unless model && model.valid?

        sel = model.selection.to_a
        targets = []
        sel.each { |e| DionicioGuerrero::MelaCut.extract_leaf_pieces(e, targets) }
        targets = sel if targets.empty?

        model.start_operation('MelaCut Guías de ranura', true)
        targets.each do |e|
          next unless e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)
          update_guides_for_entity(e)
        end
        model.commit_operation
      end
    end
  end
end