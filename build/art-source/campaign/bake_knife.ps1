param([ValidateSet('first','second')][string]$Set)
$ErrorActionPreference='Stop'
$clips=if($Set -eq 'first'){@('guard','right','left','up','down','air_right')}else{@('air_left','air_up','air_down','recoil','air_recoil','push','retreat')}
$out=Join-Path $env:TEMP 'fupai-knife-cloth'
foreach($clip in $clips) {
 $process=Start-Process 'D:/blander/blender.exe' -ArgumentList @('--background','--threads','6','--python',('"'+$PSScriptRoot+'/cloth_workshop.py"'),'--',$clip,'knife') -WindowStyle Hidden -RedirectStandardOutput "$out/$clip.log" -RedirectStandardError "$out/$clip.err" -PassThru -Wait
 if($process.ExitCode -or !(Select-String -LiteralPath "$out/$clip.log" -Pattern '^CLOTH_COMPLETE')) {throw "Cloth bake failed: $clip"}
 Write-Output "BAKED $clip"
}
