from pathlib import Path
import argparse,json,re,subprocess
import numpy as np
from scipy.signal import correlate

root=Path("F:/音游/FuPai_47")
qa=Path(__file__).parent
parser=argparse.ArgumentParser()
parser.add_argument("movie",type=Path)
parser.add_argument("log",type=Path)
scope=parser.add_mutually_exclusive_group()
scope.add_argument("--bridge",action="store_true")
scope.add_argument("--short",action="store_true")
scope.add_argument("--village",action="store_true")
args=parser.parse_args()
chunks={}
for match in re.finditer(r"WHOLE_CUT (\w+) (\d+) (\d+)",args.log.read_text(encoding="utf-8",errors="replace")):
    name,start,end=match.groups(); chunks[name]=(int(start),int(end))
groups=[["boy_point","grandfather_wait"],["hermit_fan"],["traveler_leaf"],
        ["traveler_grain","porter_thanks","traveler_ask","porter_point","traveler_depart"],["boatman_guide"]]
if args.bridge: groups=[groups[3]]
if args.short: groups=[groups[3][1:4]]
if args.village: groups=[['boy_point','grandfather_wait','boy_reply']]
ids={"boy_point":"prologue_village_intro_02","grandfather_wait":"prologue_village_intro_03","hermit_fan":"ch0_valley_intro_01",
     "traveler_leaf":"ch0_valley_outro_02","traveler_grain":"ch1_bridge_outro_01","porter_thanks":"ch1_bridge_outro_02",
     "traveler_ask":"ch1_bridge_outro_03","porter_point":"ch1_bridge_outro_04","traveler_depart":"ch1_bridge_outro_05",
     "boatman_guide":"ch5_beacons_intro_04","boy_reply":"prologue_village_intro_04"}
data=json.loads(subprocess.check_output(["ffprobe","-v","error","-show_streams","-of","json",str(args.movie)]))
video,audio=data["streams"][:2]
fps_n,fps_d=map(int,video["avg_frame_rate"].split("/"))
fps=fps_n/fps_d
assert fps==60 and int(audio["sample_rate"])==48000
filters=[]; current=0; clock=[]
for groupnum, names in enumerate(groups):
    start,end=chunks[names[0]][0],chunks[names[-1]][1]
    # Movie frame 'start' is the first picture for this page; 'end' already displays the next page.
    first,last=start,end
    length=(last-first)/fps
    filters.append(f"[0:v]trim=start_frame={first}:end_frame={last},setpts=PTS-STARTPTS[v{groupnum}]")
    filters.append(f"[0:a]atrim=start_sample={start*800}:end_sample={end*800},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.008,afade=t=out:st={length-.016:.6f}:d=0.016[a{groupnum}]")
    for name in names:
        clock.append((name,current+(chunks[name][0]-start)/fps))
    current+=length
filters.append("".join(f"[v{i}][a{i}]" for i in range(len(groups)))+f"concat=n={len(groups)}:v=1:a=1[vid][sound]")
kind = 'village' if args.village else 'short' if args.short else 'bridge' if args.bridge else 'all'
graph=qa/(kind+'.ffgraph')
graph.write_text(";\n".join(filters),encoding="utf-8")
out=qa/{'village':'宁村-男孩迈步与接话.mp4','short':'桥头道谢与指路-整身原机位.mp4','bridge':'桥头五句-整身实机.mp4','all':'守望-有声立绘动作实机.mp4'}[kind]
subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(args.movie),"-filter_complex_script",str(graph),
                "-map","[vid]","-map","[sound]","-c:v","libx264","-preset","fast","-crf","18","-pix_fmt","yuv420p",
                "-c:a","aac","-b:a","192k","-movflags","+faststart",str(out)],check=True)
def sound(p):
    r=subprocess.check_output(["ffmpeg","-v","error","-i",str(p),"-map","0:a:0","-ac","1","-ar","8000","-f","f32le","-"])
    return np.frombuffer(r,np.float32)
mixed=sound(out); checks=[]
for action,t in clock:
    voice=sound(root/"assets/audio/story/voice"/(ids[action]+".ogg"))
    ref=voice[round(.18*8000):min(round(3.7*8000),len(voice)-1200)]
    lo=max(0,round((t-.13)*8000))
    piece=mixed[lo:round((t+.5)*8000)+len(ref)]
    scores=correlate(piece,ref,mode="valid",method="fft"); loc=int(scores.argmax())
    coef=float(scores[loc]/(np.linalg.norm(ref)*np.linalg.norm(piece[loc:loc+len(ref)])+1e-12))
    checks.append({"action":action,"start":round(t,3),"voice_match":round(coef,3),"mix_offset":round((lo+loc)/8000.-t-.18,3)})
print(out,round(current,3),checks)
(qa/(kind+'-voice-check.json')).write_text(json.dumps(checks,ensure_ascii=False,indent=1),encoding="utf-8")
