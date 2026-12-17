# Rebuilds metropolis.blend and renders every deliverable shot (CPU Cycles; ~4-8 min per shot).
#   powershell -ExecutionPolicy Bypass -File render_all.ps1
$blender = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
Set-Location $PSScriptRoot
& $blender -b --factory-startup -P gen_textures.py | Out-Null
& $blender -b --factory-startup -P build_metropolis.py | Out-File -Encoding utf8 build.log
& $blender -b metropolis.blend -P verify_scene.py | Out-File -Encoding utf8 verify.log
$shots = @(
    @('layout_markers', '1600x1600', 40),
    @('layout',         '1600x1600', 48),
    @('hero',           '1600x900',  64),
    @('hero_blue',      '1600x900',  80),
    @('street',         '1600x900',  64),
    @('training',       '1600x900',  64),
    @('park',           '1600x900',  64)
)
foreach ($s in $shots) {
    "== $($s[0])" | Out-File -Append -Encoding utf8 render.log
    & $blender -b metropolis.blend -P render_shots.py -- $s[0] --res $s[1] --samples $s[2] 2>&1 | Out-File -Append -Encoding utf8 render.log
}
"ALL DONE" | Out-File -Append -Encoding utf8 render.log
