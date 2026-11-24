"""Conform YuE2's five instrumental stems to the 60-bar game cue.

python render_performance.py <cue_id> <instrumental_mix.flac>
The argument is the sum of drums, bass, piano, guitar and other, at unity gain.
"""
from pathlib import Path
import subprocess
import sys

import numpy as np
from scipy import signal
from scipy.io import wavfile
from scipy.ndimage import gaussian_filter1d

NAME, SOURCE = sys.argv[1:]
OUTPUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
RATE = 32000
audio = np.frombuffer(subprocess.check_output(
    ["ffmpeg","-v","error","-i",SOURCE,"-ar",str(RATE),"-ac","2","-f","f32le","-"]
), np.float32).reshape(-1,2)
mono = signal.resample_poly(audio.mean(axis=1),1,4)
f,_,spectrum = signal.stft(mono,8000,nperseg=512,noverlap=472)
log = np.log1p(np.abs(spectrum)*1800)
def flux(low,high):
    band = log[(f>=low)&(f<high)]
    attacks = np.maximum(np.diff(band, axis=1, prepend=band[:,:1]),0).mean(axis=0)
    return attacks/(np.percentile(attacks,90)+1e-6)
energy = gaussian_filter1d(.48*flux(35,220)+.32*flux(220,1800)+.20*flux(1800,3900),1.8)
energy = np.maximum(energy-gaussian_filter1d(energy,45),0)
centered = energy-energy.mean()
corr = signal.correlate(centered,centered,method="fft")[len(energy)-1:] / np.arange(len(energy),0,-1)
period = max(range(75,140), key=lambda i:(corr[i]+.8*corr[2*i]+.45*corr[4*i])*(1-.15*abs(np.log(i/100))))
lags = np.arange(round(period*.84),round(period*1.17)+1)
cost = 36*np.log(lags/period)**2
merit = energy/(np.percentile(energy,90)+1e-6)
score = np.zeros(len(energy))
previous = np.full(len(energy),-1,int)
for i in range(lags[-1],len(energy)):
    candidates = score[i-lags]-cost
    k = int(candidates.argmax())
    score[i] = merit[i]+candidates[k]
    previous[i] = i-lags[k]
i = len(energy)-lags[-1]+int(score[-lags[-1]:].argmax())
beats = []
while i>=0:
    beats.append(i/200)
    i = previous[i]
beats.reverse()
first = max(range(min(8,len(beats)-8)),key=lambda i:sum(energy[round(beats[j]*200)] for j in range(i,min(i+32,len(beats)),4)))
bars = (len(beats)-first-1)//4
assert bars >= 8
# Stretch continuous four-bar phrases, keeping instrument articulation and dynamics.
# Adjacent cuts share the same source beat. Tail overlaps soften reprises.
def phrase(start,count):
    a = round(beats[first+start*4]*RATE)
    b = round(beats[first+(start+count)*4]*RATE)
    n = count*RATE*2
    overlap = 640
    ratio = (b-a)/n
    source = audio[a:min(len(audio),b+round(RATE*.35))]
    raw = subprocess.check_output(["ffmpeg","-v","error","-f","f32le","-ar",str(RATE),"-ac","2","-i","-",
        "-af",f"rubberband=tempo={ratio}:transients=crisp:window=long,apad,atrim=end_sample={n+overlap}",
        "-f","f32le","-"],input=source.tobytes())
    return np.frombuffer(raw,np.float32).reshape(-1,2).copy()

blocks = bars//4
arrangement = list(range(min(14,blocks)))
while len(arrangement)<14:
    interior = list(range(1,max(2,blocks-1))) if blocks>=3 else list(range(blocks))
    arrangement.extend(interior[:14-len(arrangement)])
starts = [i*4 for i in arrangement[:14]]+[bars-4]
mix = np.zeros((RATE*120+640,2),np.float32)
for index,start in enumerate(starts):
    segment = phrase(start,4)
    if index:
        segment[:640] *= np.linspace(0,1,640)[:,None]
    segment[-640:] *= np.linspace(1,0,640)[:,None]
    at = index*8*RATE
    mix[at:at+len(segment)]+=segment
mix = mix[:RATE*120]
if NAME == "valley":
    # 隐士先示范银斩，随后以同一段器乐重奏金斩。保留切口的短交叠。
    replay = mix[80*RATE:96*RATE].copy()
    fade = np.linspace(0, 1, 640)[:,None]
    replay[:640] = mix[96*RATE:96*RATE+640] * (1-fade) + replay[:640]*fade
    replay[-640:] = replay[-640:] * (1-fade) + mix[112*RATE-640:112*RATE]*fade
    mix[96*RATE:112*RATE] = replay
    mix[115*RATE:118*RATE] *= np.linspace(1, 0, 3*RATE)[:,None]
    mix[118*RATE:] = 0
mix *= .83/max(.01,np.abs(mix).max())
# Quiet footwork cues retain the first prototype's one-two-rest-four articulation.
for beat in range(240):
    if beat%4==2: continue
    t = np.arange(round(.2*RATE))/RATE
    drum = np.sin(2*np.pi*(57*t+1.1*(1-np.exp(-34*t))))*np.exp(-22*t)
    at = beat*RATE//2
    mix[at:at+len(t)] += (drum*(.074 if beat%4==0 else .047))[:,None]
mix[-RATE:] *= np.linspace(1,0,RATE)[:,None]
mix *= .92/max(.92,np.abs(mix).max())
pcm = np.int16(mix*32767)
subprocess.run(["ffmpeg","-v","error","-y","-f","s16le","-ar",str(RATE),"-ac","2","-i","-",
    "-c:a","libvorbis","-q:a","6","-metadata","artist=YuE2 Studio","-metadata","title="+NAME,
    str(OUTPUT/f"{NAME}.ogg")],input=pcm.tobytes(),check=True)
clip = signal.resample_poly(mix[32*RATE:48*RATE].mean(axis=1),1,2)
clip[:96]*=np.linspace(0,1,96)
clip[-96:]*=np.linspace(1,0,96)
wavfile.write(OUTPUT/f"{NAME}_phrase.wav",16000,np.int16(clip*32767))
print(NAME,"source seconds",round(len(audio)/RATE,2),"measured pulse",round(12000/period,1),"bars",bars,"-> 60 bars / 120 s")
