param([string]$Pass)
$ErrorActionPreference='Stop'
$qa=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out=Join-Path "$env:TEMP/fupai-tailored-cloth" $Pass
New-Item -ItemType Directory -Force -Path $out | Out-Null
$env:APPDATA=Join-Path $out 'profile'
$argsList=@('--path',('"'+$qa+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/run.log"'),'--write-movie',('"'+$out+'/film.avi"'),'--fixed-fps','60','res://qa_temp/ClothReview.tscn')
$process=Start-Process 'F:/音游/Godot_v4.7-stable_win64.exe' -ArgumentList $argsList -WindowStyle Hidden -PassThru -Wait
if($process.ExitCode -or (Select-String -LiteralPath "$out/run.log" -Pattern '^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw "Review failed: $Pass"}
ffmpeg -loglevel error -y -i "$out/film.avi" -c:v libx264 -preset fast -crf 16 -pix_fmt yuv420p -movflags +faststart "$out/film.mp4"
if($LASTEXITCODE) {throw "Video conversion failed: $Pass"}
Write-Output "TRAVELER_REVIEW $out/film.mp4"
