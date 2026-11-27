param([ValidateSet('thrower','pole')][string]$Form,[string[]]$Clips)
$ErrorActionPreference='Stop'
if(!$Clips) {$Clips=if($Form -eq 'thrower') {@('guard','motion','recoil')} else {@('guard','motion','push','recoil','retreat')}}
$out=Join-Path $env:TEMP 'fupai-bridge-actors'
[IO.Directory]::CreateDirectory($out)|Out-Null
foreach($clip in $Clips) {
 $process=Start-Process 'D:/blander/blender.exe' -ArgumentList @('--background','--threads','6','--python',('"'+$PSScriptRoot+'/cloth_workshop.py"'),'--',$clip,$Form) -WindowStyle Hidden -RedirectStandardOutput "$out/$Form-$clip.log" -RedirectStandardError "$out/$Form-$clip.err" -PassThru -Wait
 if($process.ExitCode -or !(Select-String -LiteralPath "$out/$Form-$clip.log" -Pattern '^CLOTH_COMPLETE')) {throw "Cloth bake failed: $Form $clip"}
 Write-Output "BAKED $Form $clip"
}
