param([ValidateSet('motion','shots','film','interior','footwork','performance')][string]$Mode,[string]$Pass)
$ErrorActionPreference='Stop'
$q=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out=Join-Path "$env:TEMP/fupai-creek-paint" $Pass
[IO.Directory]::CreateDirectory($out)|Out-Null
$env:APPDATA=Join-Path $out 'profile'
$env:NIGHT_CAPTURE=$out
$engineArgs=@('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/run.log"'))
if($Mode -eq 'motion') {$engineArgs+=@('--headless','res://qa_temp/NightSpace.tscn')}
if($Mode -eq 'shots') {$engineArgs+=@('res://qa_temp/NightSpace.tscn','--','--shots')}
if($Mode -eq 'performance') {$engineArgs+=@('res://qa_temp/Clip.tscn','--','--chapter-film','3','--night-performance')}
if($Mode -in @('film','interior','footwork')) {
 $option=if($Mode -eq 'film') {'--night-complete-review'} elseif($Mode -eq 'footwork') {'--night-footwork-review'} else {'--night-interior-review'}
 $engineArgs+=@('--write-movie',('"'+$out+'/film.avi"'),'--fixed-fps','60','--quit-after','7400','res://qa_temp/Clip.tscn','--','--chapter-film','3',$option)
}
$process=Start-Process 'F:/音游/Godot_v4.7-stable_win64.exe' -ArgumentList $engineArgs -WindowStyle Hidden -PassThru -Wait
Select-String -LiteralPath "$out/run.log" -Pattern '^PASS|^FAIL|^ERROR:|^SCRIPT ERROR:|^WARNING:|DONE failures|CAPTURED|NIGHT_PERFORMANCE' | ForEach-Object Line
if($process.ExitCode -or (Select-String -LiteralPath "$out/run.log" -Pattern '^FAIL|^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw "Review failed: $Pass"}
if($Mode -in @('film','interior','footwork')) {
 ffmpeg -loglevel error -y -i "$out/film.avi" -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$out/film.mp4"
 if($LASTEXITCODE) {throw "Video conversion failed: $Pass"}
}
