param(
    [string]$Work = (Join-Path ([IO.Path]::GetTempPath()) 'fupai-grain-insert'),
    [string]$Raea = (Join-Path $env:LOCALAPPDATA 'raea-portable/0.1.12/unpacked/raea/bin/raea.exe'),
    [string]$Theora
)
$ErrorActionPreference = 'Stop'
if (-not $Theora) {
    $Theora = & uv run --no-project --with 'imageio-ffmpeg==0.8.2' python -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())'
    if ($LASTEXITCODE) { throw 'Could not locate the verified Theora encoder' }
}
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$media = New-Item -ItemType Directory -Force -Path (Join-Path $Work 'media')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets/grain-detail.png') -Destination $media.FullName
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'grain_insert.tsx') -Destination $Work
Push-Location -LiteralPath $Work
try {
    & $Raea check grain_insert.tsx --quick
    if ($LASTEXITCODE) { throw 'RAEA insert composition failed its check' }
    & $Raea render grain_insert.tsx -o grain_insert.mp4 --quality high
    if ($LASTEXITCODE) { throw 'RAEA insert rendering failed' }
    & $Theora -nostdin -y -v error -xerror -i 'grain_insert.mp4' -an -c:v libtheora -q:v 8 -pix_fmt yuv420p 'grain_insert.ogv'
    if ($LASTEXITCODE) { throw 'Theora insert encoding failed' }
    & ffmpeg -nostdin -v error -xerror -i 'grain_insert.ogv' -f null -
    if ($LASTEXITCODE) { throw 'Theora insert did not decode' }
    Copy-Item -LiteralPath 'grain_insert.ogv' -Destination (Join-Path $root 'assets/art/story/bridge_film/grain_insert.ogv')
} finally { Pop-Location }
