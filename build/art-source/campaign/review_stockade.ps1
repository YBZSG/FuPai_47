param([string]$Pass='晴墨连续实机')
$ErrorActionPreference='Stop'
$q=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out=Join-Path 'F:/音游/FuPai_47/build/评审/2026-11-27_木栅听风' $Pass
[IO.Directory]::CreateDirectory($out)|Out-Null
$env:APPDATA=Join-Path $out 'profile'
$p=Start-Process 'F:/音游/Godot_v4.7-stable_win64.exe' -ArgumentList @('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/run.log"'),'--write-movie',('"'+$out+'/film.avi"'),'--fixed-fps','60','--quit-after','7500','res://qa_temp/Clip.tscn','--','--chapter-film','2','--bridge-complete-review') -WindowStyle Hidden -PassThru -Wait
if($p.ExitCode -or (Select-String "$out/run.log" -Pattern '^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw "Stockade movie failed: $Pass"}
if(-not (Select-String "$out/run.log" -Pattern 'CAPTURED 1 gameplay excerpts')) {throw 'The complete chapter was not captured.'}
ffmpeg -loglevel error -y -i "$out/film.avi" -c:v libx264 -preset veryfast -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$out/film.mp4"
if($LASTEXITCODE) {throw 'Video conversion failed.'}
