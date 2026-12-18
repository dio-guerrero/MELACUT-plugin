# Checklist de pruebas — MelaCut v1.2.1

Ejecutar en SketchUp **2020 o superior** con la extensión instalada desde Plugins o RBZ.

## Carga y shell

- [ ] SketchUp arranca sin errores Ruby relacionados con MelaCut al inicio.
- [ ] Menú **Extensiones → MelaCut** visible (o Plugins en inglés).
- [ ] Toolbar **MelaCut** con iconos (no solo texto).
- [ ] Consola Ruby vacía de `uninitialized constant Set` al extruir.

## Auto-componente

- [ ] Dibujar rectángulo, **Empujar/Tirar** con medida (ej. 560), **ENTER**.
- [ ] Se crea componente `componente #N` y mensaje en barra de estado.
- [ ] Toggle **Auto-Componente al Empujar** desactiva el comportamiento.

## Inspector de despiece

- [ ] Abrir MelaCut con un módulo seleccionado: tabla con piezas agrupadas.
- [ ] Selección vacía: lista se mantiene si ya había despiece cargado.
- [ ] Seleccionar 1 pieza con lista cargada: resalta fila sin recargar todo.
- [ ] Seleccionar 2+ piezas: aparece botón **Refrescar**.
- [ ] Clic en fila: selección en modelo 3D.
- [ ] **Modo Despiece Fijado**: cambiar selección no recarga lista; refrescar manual sí.

## Asignador de cantos

- [ ] Requiere selección; sin selección muestra mensaje.
- [ ] Ciclo L1/L2/A1/A2 (- / D / G) y presets 4D, 4G, etc.
- [ ] Enter guarda y oculta pieza.
- [ ] **Mostrar todo** restaura visibilidad.

## Ranuras

- [ ] Abre con pieza seleccionada; preview PNG carga rápido.
- [ ] Cambiar tipo y lado actualiza vista.
- [ ] Enter guarda metadatos; columna ranura en despiece actualizada.

## Persistencia

- [ ] Editar código material en modal → guardar → cerrar MelaCut → reabrir: código persiste.
- [ ] Editar catálogo materiales → existe/actualiza `melacut/user_settings.json`.
- [ ] Guardar `.skp` y reabrir: cantos y ranuras en componentes intactos.

## Optimización y presupuesto

- [ ] Sin catálogo para material del despiece: banner de advertencia.
- [ ] **Optimizar corte**: canvas con planchas y rendimiento.
- [ ] Pestaña presupuesto muestra datos tras optimizar.
- [ ] Export CSV guarda archivo vía diálogo SketchUp.

## Impresión / export

- [ ] PNG ficha despiece descarga en navegador embebido.
- [ ] Imprimir hojas A4 taller abre diálogo de impresión.

## Regresión

- [ ] Abrir `dialog.html` en Chrome (demo): piezas demo solo fuera de SketchUp.
- [ ] Cerrar todos los dialogs: observer de selección se limpia (sin lag al seleccionar).
- [ ] Varios clics de canto en tabla despiece: un solo paso de Deshacer revierte el bloque.
- [ ] **Mostrar todo** restaura piezas ocultas dentro de módulos anidados.
- [ ] Multi-selección en asignador con piezas rotadas/escaladas: badge de medidas coherentes si son iguales en mm.

---

**Resultado:** _____ / _____ ítems OK  
**Versión SketchUp:** __________  
**Fecha:** __________  
**Notas:**