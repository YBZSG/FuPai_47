from concurrent.futures import ThreadPoolExecutor
import importlib.util
import json
from pathlib import Path
import re
import subprocess
from urllib.parse import urlsplit

import requests

root=Path("F:/音游/FuPai_47")
base=Path("H:/FuPai-CastReview-20261204")
qa=base/"voice-candidates"
qa.mkdir(exist_ok=True)
spec=importlib.util.spec_from_file_location("fupai_voice",root/"tools/generate_story_voice.py")
voice=importlib.util.module_from_spec(spec)
spec.loader.exec_module(voice)
key=voice.KEY_FILE.read_text("utf-8-sig").strip()
if not re.fullmatch(r"sk-[A-Za-z0-9._:-]{24,158}",key) or key.startswith(("sk-proj-","sk-svcacct-","sk-admin-")):
    raise RuntimeError("The project's DashScope key file does not contain a single usable DashScope credential")
cast={
 "糕铺摊主": ("Maia",1.04),
 "店主": ("Serena",1.02),
 "岸上乡亲": ("Katerina",1.06)
}
work=[(f"{scene}_{idx:02d}",who,text) for scene,idx,who,text in voice.parse_story_script(voice.STORY_SCRIPT) if who in cast]
assert len(work)==4,work

def render(job):
    line,who,text=job
    timbre,speed=cast[who]
    body={"model":"qwen3-tts-flash","input":{"text":text,"voice":timbre,"language_type":"Chinese"}}
    try:
        resp=requests.post(voice.QWEN_URL,json=body,
            headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"},timeout=(15,50))
        data=resp.json() if "json" in resp.headers.get("Content-Type","") else {}
        if resp.status_code!=200:
            code=data.get("code","")
            if not isinstance(code,str) or not re.fullmatch(r"[A-Za-z0-9._-]{1,85}",code):
                code="unavailable"
            raise RuntimeError(f"DashScope HTTP {resp.status_code}, {code}")
        address=urlsplit(data["output"]["audio"]["url"])
        if address.scheme not in ("http","https") or not (address.hostname or "").endswith(".aliyuncs.com"):
            raise RuntimeError("Unexpected media host in TTS response")
        media=requests.get(address._replace(scheme="https").geturl(),timeout=(15,50),allow_redirects=False)
        if media.status_code!=200:
            raise RuntimeError(f"DashScope media HTTP {media.status_code}")
        raw=qa/(line+".wav")
        raw.write_bytes(media.content)
        recording=qa/(line+".ogg")
        voice.convert_to_ogg(raw,recording,atempo=speed)
        sec=float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","default=nw=1:nk=1",recording]))
        print(f"{line} | {who} | {timbre} | {sec:.2f} sec",flush=True)
        return line,{"speaker":who,"model":body["model"],"voice":timbre,"seconds":round(sec,6),"atempo":speed,"text":text}
    except requests.RequestException as exc:
        raise RuntimeError(f"{line}: TTS transport failed ({exc.__class__.__name__})") from None

with ThreadPoolExecutor(max_workers=3) as pool:
    results={}
    errors=[]
    for job, future in [(job,pool.submit(render,job)) for job in work]:
        try:
            k,row=future.result()
            results[k]=row
        except Exception as exc:
            print(f"{job[0]}: {exc}",flush=True)
            errors.append(job[0])
(qa/"candidate_manifest.json").write_text(json.dumps(results,ensure_ascii=False,indent=2),"utf-8")
raise SystemExit(bool(errors))
