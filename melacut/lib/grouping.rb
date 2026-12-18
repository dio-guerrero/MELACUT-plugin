# frozen_string_literal: true

module DionicioGuerrero
  module MelaCut
    module Grouping
      module_function

      def strict_key_from_piece_hash(data)
        mat_code = data['materialCodigo'].to_s.upcase.strip
        esp = data['espesor'].to_i
        largo = data['largo'].to_i
        ancho = data['ancho'].to_i
        veta = data['veta'] ? 1 : 0

        ranura_str = data['ranura'].to_s.strip
        has_ranura = !ranura_str.empty? && ranura_str != '-' &&
                     ranura_str.upcase != 'NO' && ranura_str.upcase != 'NINGUNA'
        ranura_key = has_ranura ? ranura_str : 'SIN_RANURA'

        cL1 = (data['cantoL1'] && data['cantoL1'] != '-') ? data['cantoL1'].to_s.strip : '-'
        cL2 = (data['cantoL2'] && data['cantoL2'] != '-') ? data['cantoL2'].to_s.strip : '-'
        cA1 = (data['cantoA1'] && data['cantoA1'] != '-') ? data['cantoA1'].to_s.strip : '-'
        cA2 = (data['cantoA2'] && data['cantoA2'] != '-') ? data['cantoA2'].to_s.strip : '-'

        cantos_l = [cL1, cL2].sort.join(':')
        cantos_a = [cA1, cA2].sort.join(':')

        "#{mat_code}|#{esp}|#{largo}x#{ancho}|veta:#{veta}|ran:#{ranura_key}|cantL:#{cantos_l}|cantA:#{cantos_a}"
      end
    end
  end
end