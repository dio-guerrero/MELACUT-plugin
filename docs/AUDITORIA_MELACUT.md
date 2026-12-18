# AUDITORÍA TÉCNICA — MelaCut v1.2.0

**Autor del plugin:** Dionicio Guerrero  
**Fecha de auditoría:** 18 de diciembre de 2025  
**Repositorio:** proyecto MelaCut (estructura lista para GitHub)

---

## 1. Resumen general del proyecto

MelaCut es una extensión para Trimble SketchUp orientada al taller de melamina: creación asistida de componentes (tableros), inspección de despiece en tiempo real, asignación de cantos (delgado/grueso), ranuras como datos de fabricación, optimización 2D tipo guillotina, presupuesto y exportación (CSV, PNG, impresión A4).

El código del repositorio corresponde a **MelaCut v1.2.0**, con `main.rb` y `dialog.html` completos, assets en `melacut/icons/` y paquete instalable en `dist/melacut_v1.2.0.rbz`.

---

## 2. Tecnologías utilizadas

| Capa | Tecnología |
|------|------------|
| Host | Trimble SketchUp 2020–2025+ (Windows / macOS) |
| Backend | Ruby — API `SketchupExtension`, `UI::HtmlDialog`, observers, `JSON`, `Set` |
| Frontend | HTML5, CSS3, JavaScript (sin framework) |
| Gráficos | Canvas 2D (nesting, fichas PNG) |
| Persistencia modelo | `AttributeDictionary` `MelaCut_Data` en componentes |
| Persistencia UI | `localStorage` (HtmlDialog) + `melacut/user_settings.json` (Ruby) |
| Build / distribución | ZIP renombrado `.rbz` → `dist/` — script `melacut/build_rbz.ps1` |

No hay npm, gems externas ni pipeline de compilación.

---

## 3. Estructura de carpetas y archivos

```text
melacut/                       # Raíz del repositorio Git
├── README.md
├── LICENSE
├── melacut.rb
├── dist/
│   └── melacut_v1.2.0.rbz     # Descarga para usuarios
├── docs/
│   ├── AUDITORIA_MELACUT.md
│   └── PRUEBAS_SKETCHUP.md
└── melacut/
    ├── main.rb
    ├── dialog.html
    ├── assigner_dialog.html
    ├── ranuras_dialog.html
    ├── icons/
    ├── INSTALACION_MANUAL.txt
    ├── user_settings.json     # Runtime (gitignore)
    └── build_rbz.ps1
```

---

## 4. Arquitectura actual

1. **Carga:** `melacut.rb` → `Sketchup.register_extension` → `melacut/main.rb`.
2. **Ruby:** observers de selección, modelo y aplicación; extracción recursiva de piezas; agrupación; callbacks HtmlDialog.
3. **UI:** tres `UI::HtmlDialog` independientes; puente `window.sketchup.*` (CEF).
4. **Datos:** geometría y materiales SketchUp + metadatos MelaCut en diccionarios de atributos.

```mermaid
flowchart LR
  melacut_rb[melacut.rb] --> main_rb[main.rb]
  main_rb --> dialogs[HtmlDialogs]
  main_rb --> observers[Observers]
  dialogs --> js[dialog.html JS]
  js -->|callbacks| main_rb
  observers -->|inspect_selection| dialogs
```

---

## 5. Funcionalidades existentes (operativas)

| Nombre | Archivo | Estado |
|--------|---------|--------|
| Registro extensión | `melacut.rb` | Operativa |
| Toolbar / menú (6 comandos) | `main.rb` | Operativa (con iconos si existe `icons/`) |
| Inspector despiece + agrupación | `main.rb`, `dialog.html` | Operativa |
| Selección bidireccional 3D ↔ tabla | `main.rb`, `dialog.html` | Operativa |
| Persistencia cantos, veta, ranura, nombre, rotado | `main.rb` | Operativa |
| Persistencia código material manual | `main.rb` | Operativa (post-recuperación: `material_codigo`) |
| Asignador cantos y nombre | `assigner_dialog.html` | Operativa |
| Ranuras (metadatos) | `ranuras_dialog.html` | Operativa |
| Auto-componente al extruir | `main.rb` | Operativa (`require 'set'`) |
| Toggle modelado inteligente | `main.rb` | Operativa |
| Export CSV | `main.rb`, `dialog.html` | Operativa |
| Optimización guillotina 2D | `dialog.html` | Operativa (cliente) |
| Presupuesto | `dialog.html` | Operativa (tras optimizar) |
| Catálogo materiales | `dialog.html` + `user_settings.json` | Operativa |
| Copiar / PNG ficha / print A4 | `dialog.html` | Operativa |
| Tema claro/oscuro | `dialog.html` | Operativa |
| Modo demo sin SketchUp | `dialog.html` | Operativa |

---

## 6. Funcionalidades incompletas

| Funcionalidad | Detalle |
|---------------|---------|
| Modo “Despiece fijado” | Implementado en Ruby: bloquea recarga automática salvo `force_reload` o resaltado de pieza única. |
| Edición largo/ancho/cantidad en modal | Solo sesión/UI; no modifica geometría 3D. |
| Ranuras | Solo metadatos; sin geometría de ranura en el modelo. |
| PDF | Impresión del navegador embebido, no PDF nativo. |
| `sessionEdits` vs modelo | Mezcla manual hasta refrescar selección. |

---

## 7. Funcionalidades pendientes

- Export DXF / CNC.
- Geometría de ranuras en SketchUp.
- Sincronización completa catálogo ↔ materiales SketchUp (más allá del código derivado del nombre).
- Empaquetado firmado / Extension Warehouse (opcional).
- Tests automáticos (no hay suite).

---

## 8. Errores encontrados (y estado tras recuperación)

| Prioridad | Problema | Estado |
|-----------|----------|--------|
| P0 | `Set` sin `require 'set'` | **Corregido** |
| P1 | Falta carpeta `icons/` | **Corregido** (desde RBZ v1.2.0) |
| P1 | `ranuras_dialog.html` ~1 MB base64 | **Corregido** (PNG en `icons/`) |
| P2 | Lock despiece no efectivo en Ruby | **Corregido** |
| P2 | `materialCodigo` no persistía | **Corregido** |
| P2 | Google Fonts CDN | **Corregido** (fuentes sistema) |
| P3 | Código muerto en `main.rb` | **Reducido** |
| P3 | Tooltip v1.0 vs v1.2.0 | **Corregido** |
| P3 | JSON en `execute_script` | **Mitigado** (Base64 para `updatePieces`) |

---

## 9. Dependencias necesarias

| Dependencia | Requerida |
|-------------|-----------|
| SketchUp 2020+ con `UI::HtmlDialog` | Sí |
| Ruby estándar (`json`, `set`) | Sí (incluido en SketchUp) |
| Internet | No (offline tras correcciones) |
| Gems / Node | No |

---

## 10. Compatibilidad con SketchUp

- Declarado: 2020–2025+, Windows y Mac.
- Menú: `Extensions` / `Plugins` (ES/EN).
- Unidades: dimensiones vía `.to_mm` en API interna.
- HtmlDialog: rutas relativas `icons/...` desde HTML en carpeta `melacut/`.

---

## 11. Problemas que impiden su ejecución

Con los cambios de recuperación aplicados, **no hay bloqueantes conocidos** en revisión estática. Riesgos residuales:

- Modelos con unidades no métricas mal interpretadas en esquinas extremas.
- Nombres de piezas con comillas en JSON (mitigado con Base64 en carga masiva).
- Permisos de escritura en `melacut/user_settings.json` en instalaciones restringidas.

---

## 12. Pasos para ejecutarlo

### Instalación desarrollo (Windows)

1. Copiar `melacut.rb` y carpeta `melacut/` a  
   `%AppData%\SketchUp\SketchUp 202X\SketchUp\Plugins\`  
   o crear junction:  
   `mklink /J "%AppData%\SketchUp\SketchUp 2024\SketchUp\Plugins\melacut" "<ruta-clon>\melacut"`
2. Colocar `melacut.rb` en `Plugins\` (copia o junction del archivo raíz).
3. Reiniciar SketchUp; activar extensión MelaCut si se solicita.
4. Ver `melacut/INSTALACION_MANUAL.txt` para usuarios finales.

### Instalación RBZ

1. Descargar `dist/melacut_v1.2.0.rbz` desde el repositorio (botón en README) o ejecutar `melacut/build_rbz.ps1`.
2. SketchUp → Ventana → Administrador de extensiones → Instalar extensión → elegir `.rbz`.

### Prueba rápida

Ver checklist detallado en [PRUEBAS_SKETCHUP.md](./PRUEBAS_SKETCHUP.md).

---

## 13. Recomendaciones técnicas

1. Mantener **una sola fuente de verdad** (este workspace); alinear RBZ publicado con `build_rbz.ps1`.
2. No reescribir la arquitectura: Ruby delgado + UI monolítica es adecuada para el alcance.
3. Priorizar pruebas reales en SketchUp tras cada cambio en `dialog.html`.
4. Considerar dividir `dialog.html` solo cuando exista herramienta de build mínima acordada.
5. Documentar en taller que optimización y presupuesto son **algoritmos heurísticos**, no certificación CAM.

---

## 14. Plan de trabajo por etapas

| Etapa | Contenido | Estado implementación |
|-------|-----------|------------------------|
| **1** | `require 'set'`, auto-componente estable | Hecho |
| **2** | Iconos, manual, instalación dev | Hecho |
| **3** | Lock despiece, `materialCodigo`, limpieza, versiones | Hecho |
| **4** | Ranuras PNG externos, settings JSON, fuentes offline | Hecho |
| **5** | Checklist pruebas | [PRUEBAS_SKETCHUP.md](./PRUEBAS_SKETCHUP.md) |
| **6** | Base64 en bridge, código muerto | Parcial (bridge principal) |
| **7** | Script RBZ | `melacut/build_rbz.ps1` |

### Verificación por etapa

- **1:** Extruir tablero → ENTER → componente sin error `Set` en consola Ruby.
- **2:** Iconos visibles en toolbar; tres diálogos abren.
- **3:** Lock fija lista; material editado persiste tras cerrar/abrir MelaCut.
- **4:** Ranuras carga rápido; catálogo persiste en `user_settings.json`.
- **5:** Completar checklist manual en SketchUp.
- **6:** Consola sin errores JS; sin regresiones en selección.
- **7:** RBZ instala limpio en máquina sin carpeta dev.

---

*Documento generado en el marco de la recuperación técnica del proyecto MelaCut. No sustituye pruebas en SketchUp.*