param([ValidateSet('thrower','pole')][string]$Form)
$ErrorActionPreference='Stop'
$base=$PSScriptRoot
$out=Join-Path $env:TEMP 'fupai-bridge-village'
$clips=if($Form -eq 'pole') {@('air_guard','air_motion','air_push','air_recoil')} else {@('air_guard','air_motion','air_recoil')}
foreach($clip in $clips) {
    $p=Start-Process 'D:/blander/blender.exe' -ArgumentList @('--background','--threads','6','--python',('"'+$base+'/cloth_workshop.py"'),'--',$clip,$Form) -WindowStyle Hidden -RedirectStandardOutput "$out/$Form-$clip.log" -RedirectStandardError "$out/$Form-$clip.err" -PassThru -Wait
    if($p.ExitCode) {throw "$Form $clip simulation failed: $($p.ExitCode)"}
}
Set-Content -LiteralPath "$out/$Form-air.done" -Value 'All requested cloth simulations completed.' -Encoding utf8
