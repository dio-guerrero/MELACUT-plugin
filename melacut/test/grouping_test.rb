# frozen_string_literal: true
# Prueba de agrupación sin SketchUp: ruby melacut/test/grouping_test.rb
require_relative '../lib/grouping'

def assert_eq(a, b, msg)
  raise "#{msg}: #{a.inspect} != #{b.inspect}" unless a == b
end

base = {
  'materialCodigo' => 'BL18',
  'espesor' => 18,
  'largo' => 600,
  'ancho' => 400,
  'veta' => true,
  'ranura' => '-',
  'cantoL1' => 'D',
  'cantoL2' => '-',
  'cantoA1' => 'G',
  'cantoA2' => '-'
}

k1 = DionicioGuerrero::MelaCut::Grouping.strict_key_from_piece_hash(base)
swapped = base.merge('cantoL1' => '-', 'cantoL2' => 'D')
k2 = DionicioGuerrero::MelaCut::Grouping.strict_key_from_piece_hash(swapped)
assert_eq(k1, k2, 'cantos L1/L2 intercambiables')

diff = base.merge('largo' => 601)
k3 = DionicioGuerrero::MelaCut::Grouping.strict_key_from_piece_hash(diff)
raise 'medida distinta debe cambiar clave' if k1 == k3

puts 'grouping_test: OK'