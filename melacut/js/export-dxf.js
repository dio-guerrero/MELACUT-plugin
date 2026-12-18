/* MelaCut — exportación DXF (piezas en mm, capa = código material) */
(function(global) {
  'use strict';

  function dxfPair(code, value) {
    return String(code) + '\n' + String(value) + '\n';
  }

  function melacutBuildDespieceDxf(pieces) {
    if (!Array.isArray(pieces) || pieces.length === 0) return '';

    let out = '';
    out += dxfPair(0, 'SECTION');
    out += dxfPair(2, 'HEADER');
    out += dxfPair(9, '$INSUNITS');
    out += dxfPair(70, 4);
    out += dxfPair(0, 'ENDSEC');
    out += dxfPair(0, 'SECTION');
    out += dxfPair(2, 'ENTITIES');

    let originX = 0;
    let rowY = 0;
    let rowMaxH = 0;
    const gap = 80;

    pieces.forEach(function(p) {
      const qty = Math.max(1, parseInt(p.cantidad, 10) || 1);
      const w = Math.max(0, parseFloat(p.largo) || 0);
      const h = Math.max(0, parseFloat(p.ancho) || 0);
      const layer = (p.materialCodigo || 'MELACUT').toString().replace(/[<>\/\\":;?*|,=`]/g, '_').slice(0, 64);

      for (let i = 0; i < qty; i++) {
        if (originX > 0 && originX + w > 12000) {
          originX = 0;
          rowY += rowMaxH + gap;
          rowMaxH = 0;
        }
        rowMaxH = Math.max(rowMaxH, h);

        const pts = [
          [originX, rowY],
          [originX + w, rowY],
          [originX + w, rowY + h],
          [originX, rowY + h]
        ];

        out += dxfPair(0, 'LWPOLYLINE');
        out += dxfPair(8, layer);
        out += dxfPair(90, 4);
        out += dxfPair(70, 1);
        pts.forEach(function(pt) {
          out += dxfPair(10, pt[0].toFixed(3));
          out += dxfPair(20, pt[1].toFixed(3));
        });

        const label = (p.nombre || 'Pieza').toString().replace(/\\/g, '\\\\');
        out += dxfPair(0, 'TEXT');
        out += dxfPair(8, layer);
        out += dxfPair(10, (originX + 5).toFixed(3));
        out += dxfPair(20, (rowY + 12).toFixed(3));
        out += dxfPair(40, 8);
        out += dxfPair(1, label);

        originX += w + gap;
      }
    });

    out += dxfPair(0, 'ENDSEC');
    out += dxfPair(0, 'EOF');
    return out;
  }

  global.melacutBuildDespieceDxf = melacutBuildDespieceDxf;
})(typeof window !== 'undefined' ? window : globalThis);