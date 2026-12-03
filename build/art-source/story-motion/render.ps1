param(
    [string]$Raea = (Join-Path $env:LOCALAPPDATA 'raea-portable/0.1.12/unpacked/raea/bin/raea.exe'),
    [string]$TheoraEncoder
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$art = Join-Path $repo 'assets/art/story'
$preview = Join-Path $repo 'build/previews/守望四幕.mp4'
$scenes = 'cg_village_lamp_lost','cg_lantern_map','cg_bridge_hand_lamp','cg_epilogue_two_boats'
$names = foreach ($scene in $scenes) { "${scene}_lead"; $scene }
if (-not $TheoraEncoder) {
    $TheoraEncoder = & uv run --no-project --with 'imageio-ffmpeg==0.8.2' python -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())'
    if ($LASTEXITCODE) { throw 'Could not locate the tested libtheora encoder' }
}
$job = Join-Path ([IO.Path]::GetTempPath()) ('fupai-story-raea-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path (Join-Path $job 'media') | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'edit.tsx') -Destination $job
foreach ($name in $names) { Copy-Item -LiteralPath (Join-Path $art "$name.png") -Destination (Join-Path $job 'media') }
Push-Location $job
try {
    & $Raea check edit.tsx --quick
    if ($LASTEXITCODE) { throw 'RAEA composition check failed' }
    & $Raea render edit.tsx -o story.mp4 --quality high
    if ($LASTEXITCODE) { throw 'RAEA render failed' }
    for ($i = 0; $i -lt $names.Count; $i++) {
        $movie = $names[$i] + '.ogv'
        & $TheoraEncoder -v error -y -ss ($i * 2) -i story.mp4 -t 2 -an -c:v libtheora -q:v 8 -pix_fmt yuv420p $movie
        if ($LASTEXITCODE) { throw "Theora export failed for $movie" }
        & ffmpeg -xerror -v error -i $movie -f null NUL
        if ($LASTEXITCODE) { throw "Full-stream decode failed for $movie" }
    }
    foreach ($name in $names) {
        Copy-Item -LiteralPath ($name + '.ogv') -Destination $art
    }
    Copy-Item -LiteralPath 'story.mp4' -Destination $preview
} finally { Pop-Location }
