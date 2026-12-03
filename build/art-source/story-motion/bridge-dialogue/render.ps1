param(
    [string]$Work = (Join-Path ([IO.Path]::GetTempPath()) 'fupai-bridge-film'),
    [string]$Raea = (Join-Path $env:LOCALAPPDATA 'raea-portable/0.1.12/unpacked/raea/bin/raea.exe'),
    [string]$Theora
)
$ErrorActionPreference = 'Stop'
$Work = [IO.Path]::GetFullPath($Work)
if (-not $Theora) {
    $Theora = & uv run --no-project --with 'imageio-ffmpeg==0.8.2' python -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())'
    if ($LASTEXITCODE) { throw 'Could not locate the verified Theora encoder' }
}
& python (Join-Path $PSScriptRoot 'prepare.py') $Work
if ($LASTEXITCODE) { throw 'Could not stage the five painted performances' }
Push-Location -LiteralPath $Work
try {
    & $Raea check edit.tsx --quick
    if ($LASTEXITCODE) { throw 'RAEA composition check failed' }
    & $Raea render clean.tsx -o clean.mp4 --quality high
    if ($LASTEXITCODE) { throw 'RAEA clean picture render failed' }
    & python (Join-Path $PSScriptRoot 'deliver.py') game $Work --theora $Theora
    if ($LASTEXITCODE) { throw 'Godot shot or hold frame failed validation' }
    & $Raea render edit.tsx -o film.mp4 --audio mix.wav --quality high
    if ($LASTEXITCODE) { throw 'RAEA dialogue film render failed' }
    & python (Join-Path $PSScriptRoot 'deliver.py') share $Work
    if ($LASTEXITCODE) { throw 'Share copy failed validation' }
} finally { Pop-Location }
