# Quick low-res previews of every shot (about 1-2 min each) to catch problems before the long renders.
$blender = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force previews | Out-Null
& $blender -b --factory-startup -P build_metropolis.py | Out-File -Encoding utf8 build.log
foreach ($s in 'hero', 'street', 'training', 'park', 'hero_blue', 'street_blue') {
    & $blender -b metropolis.blend -P render_shots.py -- $s --res 800x450 --samples 20 --out "$PSScriptRoot\previews\$s.png" 2>&1 | Out-File -Append -Encoding utf8 preview.log
}
"PREVIEWS DONE" | Out-File -Append -Encoding utf8 preview.log
