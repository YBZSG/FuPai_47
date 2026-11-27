$ErrorActionPreference='Stop'
$q=(Get-Content "$env:TEMP/fupai47_qa_path.txt").Trim()
$out='F:/音游/FuPai_47/build/评审/2026-11-27_身形重制'
$engine='F:/音游/Godot_v4.7-stable_win64.exe'
$env:FUPAI_REVIEW=$out
$env:APPDATA=Join-Path $out ('visual-profile-'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
$p=Start-Process $engine -ArgumentList @('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/最终实机回归.log"'),'res://qa_temp/Run.tscn','--','--visual') -WindowStyle Hidden -Wait -PassThru
if($p.ExitCode) {throw 'Visual regression failed'}
Copy-Item -LiteralPath "$q/build/previews/第三击近景边界.png" -Destination "$out/实机帧/第三击近景边界.png"
$p=Start-Process $engine -ArgumentList @('--path',('"'+$q+'"'),'--resolution','1600x900','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/三面图_复验.log"'),'res://qa_temp/CreekSilhouette.tscn') -WindowStyle Hidden -Wait -PassThru
if($p.ExitCode) {throw 'Model review failed'}
$p=Start-Process $engine -ArgumentList @('--path',('"'+$q+'"'),'--resolution','1280x720','--position','-2200,20','--audio-driver','Dummy','--log-file',('"'+$out+'/整关实录.log"'),'--write-movie',('"'+$out+'/第一关完整实录.avi"'),'--fixed-fps','60','--quit-after','8000','res://qa_temp/Clip.tscn','--','--chapter-film','0','--bridge-complete-review') -WindowStyle Hidden -Wait -PassThru
if($p.ExitCode -or (Select-String "$out/整关实录.log" -Pattern '^ERROR:|^SCRIPT ERROR:|^WARNING:')) {throw 'Chapter capture failed'}
if(-not (Select-String "$out/整关实录.log" -Pattern 'CAPTURED 1 gameplay excerpts')) {throw 'Chapter capture incomplete'}
ffmpeg -v error -y -i "$out/第一关完整实录.avi" -c:v libx264 -preset veryfast -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$out/第一关完整实录.mp4"
if($LASTEXITCODE) {throw 'Chapter encoding failed'}
ffmpeg -v error -i "$out/第一关完整实录.mp4" -f null -
if($LASTEXITCODE) {throw 'Chapter decode failed'}
Remove-Item -LiteralPath "$out/第一关完整实录.avi"
ffmpeg -v error -y -ss 46.2 -i "$out/第一关完整实录.mp4" -t 18.5 -c:v libx264 -preset veryfast -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$out/交锋片_最终.mp4"
if($LASTEXITCODE) {throw 'Excerpt failed'}
foreach($t in @('0.7','1.5','3.50','6.42','6.53','6.65','6.85','10.65','14.65','17.80')) {
    ffmpeg -v error -y -ss $t -i "$out/交锋片_最终.mp4" -frames:v 1 "$out/实机帧/最终_$t.png"
    if($LASTEXITCODE) {throw 'Frame extraction failed'}
}
ffprobe -v error -show_entries format=duration,size -show_entries stream=codec_name,width,height,r_frame_rate,sample_rate -of json "$out/第一关完整实录.mp4" | Out-File -LiteralPath "$out/媒体信息.json" -Encoding utf8
ffmpeg -hide_banner -i "$out/第一关完整实录.mp4" -af volumedetect -f null - 2> "$out/整关音轨峰值.log"
if($LASTEXITCODE) {throw 'Audio check failed'}
Write-Output 'FINAL_CAPTURE_COMPLETE'
