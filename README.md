# MelaCut

Extensión para **Trimble SketchUp** (2020–2025+) orientada al taller de melamina: despiece en tiempo real, cantos, ranuras, optimización 2D guillotina y presupuesto.

**Autor:** Dionicio Guerrero · **Versión:** 1.2.0

Repositorio: [github.com/dio-guerrero/MELACUT-plugin](https://github.com/dio-guerrero/MELACUT-plugin)

<p align="center">
  <a href="https://github.com/dio-guerrero/MELACUT-plugin/releases/latest/download/melacut_v1.2.0.rbz">
    <img src="https://img.shields.io/badge/Descargar-RBZ_v1.2.0-0F5B8A?style=for-the-badge" alt="Descargar MelaCut v1.2.0 RBZ" />
  </a>
</p>

<p align="center">
  <a href="https://github.com/dio-guerrero/MELACUT-plugin/releases/latest/download/melacut_v1.2.0.rbz">Descargar <code>melacut_v1.2.0.rbz</code> (Release)</a>
  ·
  <a href="https://github.com/dio-guerrero/MELACUT-plugin/raw/main/dist/melacut_v1.2.0.rbz">Descarga directa (rama <code>main</code>)</a>
  ·
  <a href="#instalación">Instalación</a>
  ·
  <a href="docs/AUDITORIA_MELACUT.md">Documentación técnica</a>
</p>

Al publicar el tag `v1.2.0`, el workflow [Build RBZ](.github/workflows/build-rbz.yml) adjunta el `.rbz` al release. Hasta entonces usa la descarga directa desde `main`.

## Características

- Inspector de **despiece** sincronizado con la selección 3D (agrupación por medidas, cantos y ranura).
- **Asignador de cantos** y nombre (L1, L2, A1, A2 — delgado / grueso).
- **Ranuras** (básica, simple, D25, vidrio, personalizada) como datos de taller.
- **Auto-componente** al confirmar extrusión (Empujar/Tirar + ENTER).
- **Optimización** de corte en plancha (guillotina 2D) y **presupuesto** desde el catálogo de materiales.
- Exportación **CSV**, ficha **PNG** e impresión **A4** para taller.

## Requisitos

- SketchUp **2020 o superior** (Windows o macOS).
- Sin dependencias externas (Ruby y HtmlDialog incluidos en SketchUp).

## Instalación

### Opción A — Archivo RBZ (recomendada)

1. Descarga el RBZ desde el [último release](https://github.com/dio-guerrero/MELACUT-plugin/releases/latest/download/melacut_v1.2.0.rbz) o [`dist/melacut_v1.2.0.rbz`](dist/melacut_v1.2.0.rbz) en el repositorio.
2. Abre SketchUp → **Ventana** → **Administrador de extensiones** (o *Extension Manager*).
3. **Instalar extensión…** → selecciona el `.rbz`.
4. Reinicia SketchUp si te lo pide.
5. Activa **MelaCut** en el administrador si aparece deshabilitada.

### Opción B — Instalación manual (desarrollo)

Copia en la carpeta **Plugins** de SketchUp:

- `melacut.rb` (raíz de Plugins)
- carpeta `melacut/` completa (con `main.rb`, HTML e `icons/`)

Ruta típica en Windows:

`%AppData%\SketchUp\SketchUp 2024\SketchUp\Plugins\`

Detalle en [`melacut/INSTALACION_MANUAL.txt`](melacut/INSTALACION_MANUAL.txt).

## Uso rápido

1. Barra de herramientas **MelaCut** → abrir el inspector.
2. Selecciona un módulo o piezas en el modelo para cargar el despiece.
3. Usa **Asignador de cantos** y **Ranuras** con componentes seleccionados.
4. Pestaña **Optimización** → configura materiales en **Configuración** → **Optimizar corte**.

Checklist de pruebas: [`docs/PRUEBAS_SKETCHUP.md`](docs/PRUEBAS_SKETCHUP.md).

## Estructura del repositorio

```text
melacut.rb              # Registro SketchupExtension
melacut/                # Código de la extensión
  main.rb
  dialog.html
  assigner_dialog.html
  ranuras_dialog.html
  icons/
  build_rbz.ps1
dist/                   # Paquete instalable (.rbz) para usuarios
docs/                   # Auditoría y pruebas
```

## Generar el RBZ

Desde PowerShell en la raíz del repo:

```powershell
powershell -ExecutionPolicy Bypass -File .\melacut\build_rbz.ps1
```

El archivo se crea en `dist/melacut_v1.2.0.rbz`. Súbelo a **Releases** de GitHub para el enlace de descarga definitivo.

## Licencia

MIT — ver [LICENSE](LICENSE).

## Créditos

Desarrollado por **Dionicio Guerrero**. Compatible con la API de extensiones de Trimble SketchUp.