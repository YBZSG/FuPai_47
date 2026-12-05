from pathlib import Path
import json, re, subprocess

import numpy as np
import torch
from transformers import WhisperForConditionalGeneration, WhisperProcessor


root = Path("F:/音游/FuPai_47")
out = Path(__file__).parent
poses = {"boy_point","grandfather_wait","hermit_fan","traveler_leaf","traveler_grain","traveler_ask","porter_point","boatman_guide","porter_thanks","traveler_depart"}
items = {}
for row in (root/"data/story/StoryScript.gd").read_text(encoding="utf-8").splitlines():
    scene = re.fullmatch(r'\t"([^"]+)": \{',row)
    if scene: name, idx = scene[1], 0
    if not row.startswith('\t\t\t{"speaker"'): continue
    idx += 1
    line = json.loads(row.strip().rstrip(","))
    key = f"{name}_{idx:02d}"
    if line.get("portrait","")+"_"+line.get("pose","") in poses or name == "ch1_bridge_outro":
        items[key]=line["text"]
torch.set_num_threads(4)
cache = next((Path.home()/".cache/huggingface/hub/models--openai--whisper-small/snapshots").iterdir())
processor = WhisperProcessor.from_pretrained(cache,local_files_only=True)
model = WhisperForConditionalGeneration.from_pretrained(cache,local_files_only=True).eval()
done = {}
for key in sorted(items,key=lambda i: (not i.startswith("ch1_bridge_outro"),i)):
    path = root/"assets/audio/story/voice"/(key+".ogg")
    samples=np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",str(path),"-ar","16000","-ac","1","-f","f32le","-"]),np.float32).copy()
    duration = len(samples)/16000.
    buf=np.pad(samples, (0,-len(samples)%320)); rms=np.sqrt((buf.reshape(-1,320)**2).mean(1)+1e-14)
    quiet=rms < max(.002,np.percentile(rms,85)*.12)
    edges=np.diff(np.r_[False,quiet,False].astype(int))
    pauses=[(round(a*.02,2),round(b*.02,2)) for a,b in zip(np.flatnonzero(edges==1),np.flatnonzero(edges==-1)) if b-a>=6]
    feat=processor(samples,sampling_rate=16000,return_tensors="pt",return_attention_mask=True)
    with torch.no_grad():
        result=model.generate(feat.input_features,attention_mask=feat.attention_mask,return_token_timestamps=True,
                              return_dict_in_generate=True,language="chinese",task="transcribe",num_beams=1)
    ids=result["sequences"][0].tolist()
    ts=result["token_timestamps"][0].tolist()
    # Chinese characters can occupy multiple tokenizer pieces.
    words=[]; pending=[]; onset=None
    for i,t in zip(ids,ts):
        if i in processor.tokenizer.all_special_ids: continue
        if not pending: onset=t
        pending.append(i)
        word=processor.tokenizer.decode(pending,skip_special_tokens=True)
        if "\ufffd" in word: continue
        words.append([round(onset,2),word]); pending=[]
    done[key]=dict(text=items[key],duration=duration,marks=words,pauses=pauses)
    (out/"speech-marks.json").write_text(json.dumps(done,ensure_ascii=False,indent=1),encoding="utf-8")
    print(key,duration,pauses,words,flush=True)
