param(
    [string]$Work = (Join-Path ([IO.Path]::GetTempPath()) 'fupai-startup-ink'),
    [string]$Raea = (Join-Path $env:LOCALAPPDATA 'raea-portable/0.1.12/unpacked/raea/bin/raea.exe'),
    [string]$Theora
)

$ErrorActionPreference = 'Stop'
if (-not $Theora) {
    $Theora = & uv run --no-project --with 'imageio-ffmpeg==0.8.2' python -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())'
    if ($LASTEXITCODE) { throw 'Could not locate the verified Theora encoder' }
}
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$media = New-Item -ItemType Directory -Force -Path (Join-Path $Work 'media')
Copy-Item -LiteralPath (Join-Path $root 'assets/art/ink_circle.png'), (Join-Path $root 'assets/art/valley_ink.png') -Destination $media.FullName
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'ink_river.tsx') -Destination $Work

Push-Location -LiteralPath $Work
try {
    & $Raea check ink_river.tsx --quick
    if ($LASTEXITCODE) { throw 'RAEA startup composition failed its check' }
    & $Raea render ink_river.tsx -o ink_river.mp4 --quality high
    if ($LASTEXITCODE) { throw 'RAEA startup composition failed to render' }
    & $Theora -nostdin -y -v error -xerror -i ink_river.mp4 -an -c:v libtheora -q:v 7 -pix_fmt yuv420p ink_river.ogv
    if ($LASTEXITCODE) { throw 'Theora startup background failed to encode' }
    & ffmpeg -nostdin -v error -xerror -i ink_river.ogv -f null -
    if ($LASTEXITCODE) { throw 'Theora startup background failed to decode' }
    Copy-Item -LiteralPath ink_river.ogv -Destination (Join-Path $root 'assets/art/startup_ink.ogv')
} finally {
    Pop-Location
}
