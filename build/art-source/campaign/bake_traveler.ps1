param([string[]]$Clips=@('run','walk','advance','right','left','up','down','guard','push'))
$ErrorActionPreference='Stop'
$out=Join-Path $env:TEMP 'fupai-tailored-cloth'
New-Item -ItemType Directory -Force -Path $out | Out-Null
foreach($clip in $Clips) {
 $process=Start-Process 'D:/blander/blender.exe' -ArgumentList @('--background','--threads','6','--python',('"'+$PSScriptRoot+'/cloth_workshop.py"'),'--',$clip) -WindowStyle Hidden -RedirectStandardOutput "$out/$clip.log" -RedirectStandardError "$out/$clip.err" -PassThru -Wait
 if($process.ExitCode -or !(Select-String -LiteralPath "$out/$clip.log" -Pattern '^CLOTH_COMPLETE')) {throw "Cloth bake failed: $clip"}
 Write-Output "BAKED $clip"
}
