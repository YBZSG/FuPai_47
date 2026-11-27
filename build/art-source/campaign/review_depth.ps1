$ErrorActionPreference='Stop'
$q=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out='F:/音游/FuPai_47/build/评审/2026-11-27_整体纵深'
$env:APPDATA=Join-Path $out 'profile'
foreach($chapter in 0..5) {
    $number=$chapter+1
    $film=Join-Path $out "第${number}关"
    $p=Start-Process 'F:/音游/Godot_v4.7-stable_win64.exe' -ArgumentList @('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$film+'.log"'),'--write-movie',('"'+$film+'.avi"'),'--fixed-fps','60','--quit-after','1800','res://qa_temp/Clip.tscn','--','--chapter-film',$chapter,'--depth-review') -WindowStyle Hidden -PassThru -Wait
    if($p.ExitCode -or (Select-String "$film.log" -Pattern '^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw "Chapter $number capture failed"}
    if(-not (Select-String "$film.log" -Pattern 'CAPTURED 1 gameplay excerpts')) {throw "Chapter $number did not finish"}
    ffmpeg -loglevel error -y -i "$film.avi" -c:v libx264 -preset veryfast -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$film.mp4"
    if($LASTEXITCODE) {throw "Chapter $number conversion failed"}
    ffmpeg -v error -i "$film.mp4" -f null -
    if($LASTEXITCODE) {throw "Chapter $number decode failed"}
    Remove-Item -LiteralPath "$film.avi"
    Write-Output "CAPTURE_COMPLETE chapter=$number"
}
$lines=1..6 | ForEach-Object {"file '第$($_)关.mp4'"}
[IO.File]::WriteAllLines((Join-Path $out '连续摘录.txt'),$lines,[Text.UTF8Encoding]::new($false))
ffmpeg -loglevel error -y -f concat -safe 0 -i "$out/连续摘录.txt" -c copy -movflags +faststart "$out/六关空间与墨线.mp4"
if($LASTEXITCODE) {throw 'Compilation failed'}
ffprobe -v error -show_entries format=duration,size -show_entries stream=codec_name,width,height,r_frame_rate,sample_rate -of json "$out/六关空间与墨线.mp4"
