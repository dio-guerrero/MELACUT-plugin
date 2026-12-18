# Empaqueta MelaCut como .rbz (ZIP) para SketchUp Extension Manager
# Uso: powershell -ExecutionPolicy Bypass -File build_rbz.ps1

$ErrorActionPreference = 'Stop'
$pluginDir = Split-Path $PSScriptRoot -Parent
if (-not (Test-Path (Join-Path $pluginDir 'melacut.rb'))) {
    throw "No se encuentra melacut.rb en $pluginDir"
}
$staging = Join-Path $env:TEMP ("melacut_rbz_" + [guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $staging | Out-Null
Copy-Item (Join-Path $pluginDir 'melacut.rb') $staging
$melacutDest = Join-Path $staging 'melacut'
New-Item -ItemType Directory -Path $melacutDest | Out-Null
$include = @(
    'main.rb', 'ranura_geometry.rb', 'dialog.html', 'assigner_dialog.html', 'ranuras_dialog.html',
    'INSTALACION_MANUAL.txt', 'icons', 'js', 'lib'
)
foreach ($item in $include) {
    $src = Join-Path $PSScriptRoot $item
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $melacutDest $item) -Recurse -Force
    } else {
        Write-Warning "Omiso (no existe): $item"
    }
}
$distDir = Join-Path $pluginDir 'dist'
if (-not (Test-Path $distDir)) { New-Item -ItemType Directory -Path $distDir | Out-Null }
$zipPath = Join-Path $distDir 'melacut_v1.2.1.rbz'
$zipTemp = Join-Path $pluginDir '_melacut_pack.zip'
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
if (Test-Path $zipTemp) { Remove-Item $zipTemp -Force }
Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $zipTemp -Force
Move-Item $zipTemp $zipPath -Force
Remove-Item $staging -Recurse -Force
Write-Host "RBZ generado: $zipPath"