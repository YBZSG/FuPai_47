param([ValidateSet('check','actors','film')][string]$Mode,[string]$Pass)
$ErrorActionPreference='Stop'
$q=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out=Join-Path "$env:TEMP/fupai-bridge-actors" $Pass
[IO.Directory]::CreateDirectory($out)|Out-Null
$env:APPDATA=Join-Path $out 'profile'
$env:BRIDGE_CAPTURE=$out
$engineArgs=@('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/run.log"'))
if($Mode -eq 'check') {$engineArgs+=@('--headless','res://qa_temp/BridgeActors.tscn','--','--check')}
else {
 $engineArgs+=@('--write-movie',('"'+$out+'/film.avi"'),'--fixed-fps','60','--quit-after','1700')
 if($Mode -eq 'actors') {$engineArgs+='res://qa_temp/BridgeActors.tscn'}
 else {$engineArgs+=@('res://qa_temp/Clip.tscn','--','--chapter-film','1','--passage-film')}
}
$process=Start-Process 'F:/音游/Godot_v4.7-stable_win64.exe' -ArgumentList $engineArgs -WindowStyle Hidden -PassThru -Wait
Select-String -LiteralPath "$out/run.log" -Pattern '^PASS|^FAIL|^ERROR:|^SCRIPT ERROR:|^WARNING:|BRIDGE_ACTORS|CAPTURED' | ForEach-Object Line
if($process.ExitCode -or (Select-String -LiteralPath "$out/run.log" -Pattern '^FAIL|^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw "Review failed: $Pass"}
if($Mode -ne 'check') {
 ffmpeg -loglevel error -y -i "$out/film.avi" -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$out/film.mp4"
 if($LASTEXITCODE) {throw "Video conversion failed: $Pass"}
}
