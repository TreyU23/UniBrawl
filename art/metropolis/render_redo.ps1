# Rebuild + render the shots that show the crates / park path (after the coplanar-face fix).
$blender = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
Set-Location $PSScriptRoot
& $blender -b --factory-startup -P build_metropolis.py | Out-File -Encoding utf8 build.log
& $blender -b metropolis.blend -P verify_scene.py | Out-File -Encoding utf8 verify.log
$shots = @(
    @('training',       '1600x900',  64),
    @('park',           '1600x900',  64),
    @('layout',         '1600x1600', 48),
    @('layout_markers', '1600x1600', 40)
)
foreach ($s in $shots) {
    "== $($s[0])" | Out-File -Append -Encoding utf8 render2.log
    & $blender -b metropolis.blend -P render_shots.py -- $s[0] --res $s[1] --samples $s[2] 2>&1 | Out-File -Append -Encoding utf8 render2.log
}
"ALL DONE" | Out-File -Append -Encoding utf8 render2.log
