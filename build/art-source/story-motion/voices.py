"""Render the voiced dialogue offline. The exported game only reads local Ogg files."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

import requests


ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets/audio/story/voice"
RECORD = Path(__file__).with_name("voices.json")
MODEL = "gpt-4o-mini-tts"
CAST = {
    "旁白": ("marin", "温和沉静的成年女叙述者，讲一段亲历的往事。"),
    "男孩": ("shimmer", "十岁男孩，自然清亮，着急去河边，亲昵地和外公说话。"),
    "阿公": ("cedar", "温厚老爷爷，低沉稍带沙哑，慈爱松弛，数步时留出呼吸。"),
    "少年": ("ash", "十五六岁少年，干净利落的年轻男声，语气安定，不逞强。"),
    "隐士": ("onyx", "年长的持扇隐士，低沉平静，带一点亲切的笑意。"),
    "乡邻": ("echo", "壮年乡亲，急切地隔着人群喊孩子上船。"),
    "挑担人": ("cedar", "中年挑担人，诚恳踏实，边扶着粮袋边说话。"),
    "拦桥恶徒": ("onyx", "蛮横的男子挡路索粮，简短粗硬。"),
    "流寇寨主": ("echo", "寨主语气轻慢自负，稍微拉长尾音。"),
    "赶车人": ("ballad", "疲惫的中年赶车人，惦记同伴，说话带一点急。"),
    "店主": ("sage", "谨慎的女店主，低声指路。"),
    "糕铺摊主": ("coral", "热心的中年女摊主，亲切自然地招呼赶路人。"),
    "守门管事": ("cedar", "办事干练的守门管事，沉稳清楚地交代接应安排。"),
    "外地船工": ("echo", "能干的外地船工，隔水招呼，声音稍远但清楚。"),
    "船家": ("ballad", "朴实有力的本地船家，语气开阔，给岸上的人安心。"),
    "岸上乡亲": ("sage", "帮老人上船的当地乡亲，声音着急但有条理。"),
    "孩子": ("nova", "年幼的本地孩子，轻快略喘，真诚发问。"),
}


READING_NOTES = {
    "prologue_village_intro_01": "宁村读 níng cūn，村字声母是 c。嘉靖读 jiā jìng。地名咬字清楚。",
    "prologue_village_raid_01": "警鼓读 jǐng gǔ，是预警的鼓。前鼻音与后鼻音要清楚。",
    "prologue_bamboo_intro_01": "倭警读 wō jǐng，宁村读 níng cūn。这两个词放慢一点，交代清楚。",
    "prologue_bamboo_outro_01": "持扇读 chí shàn，是手里拿着扇子。卷舌声母要清楚。",
    "ch0_valley_intro_02": "在比较脚与眼睛的快慢：脚 jiǎo，比 bǐ，眼睛 yǎn jing。清楚地说完整句。",
    "ch0_valley_outro_01": "隐士问少年是谁教他停下脚步的。停步读 tíng bù。停字声母是 t，两字连读清楚。",
    "ch1_bridge_outro_01": "少年指粮袋上的印记，印读 yìn，轻轻强调这个字。",
    "ch1_bridge_outro_04": "木栅读 mù zhà，是木制的栅栏。清晰地说这处路标。",
    "ch2_stockade_intro_02": "抢来读 qiǎng lái，粮读 liáng。语气清楚干脆。",
    "ch2_stockade_intro_03": "粮是粮食的粮，liáng，舌尖抵上齿，说清 L 声母。",
    "ch2_stockade_outro_04": "夜城是一座城，读 yè chéng。",
    "ch3_lantern_intro_01": "告示中的督抚读 dū fǔ，转饷读 zhuǎn xiǎng，递信读 dì xìn。句末收音要清楚。",
    "ch3_lantern_outro_01": "地图落笔是明夜，读 míng yè，轻停半拍，再清楚念出这两个字。",
    "ch5_beacons_intro_04": "稳稳说两句短句。第一句开头是船，chuán。第二句开头是桥，qiáo。两处略重读，吐字清楚。",
    "ch5_beacons_outro_01": "桥下有人在叫孩子。下面两个字读 xià miàn。清楚说完整句。",
    "ch5_beacons_outro_03": "孩子好奇少年为何停步。四个字连成一句自然的问话，清楚读 zěn me tíng le，停是停止的停，第二声。",
}


def dialogue():
    scene = ""
    for line in (ROOT / "data/story/StoryScript.gd").read_text(encoding="utf-8").splitlines():
        match = re.match(r'^\t"([a-z0-9_]+)": \{$', line)
        if match:
            scene, number = match[1], 0
        if line.lstrip().startswith('{"speaker"'):
            number += 1
            yield f"{scene}_{number:02}", json.loads(line.strip().rstrip(","))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--key-file", type=Path, help="Local credential file, read only in this process")
    parser.add_argument("--only", nargs="+", help="Render the specified line IDs")
    args = parser.parse_args()
    if args.key_file:
        content = args.key_file.read_text(encoding="utf-8-sig")
        token = re.search(r'(?<![\w-])sk-[A-Za-z0-9_-]+', content)
        if not token:
            raise SystemExit("No OpenAI API key found in the selected file")
        key = token[0]
    else:
        key = os.environ["OPENAI_API_KEY"]
    record = json.loads(RECORD.read_text(encoding="utf-8")) if RECORD.exists() else {}
    OUT.mkdir(parents=True, exist_ok=True)
    pending = []
    for line_id, line in dialogue():
        if args.only and line_id not in args.only:
            continue
        voice, direction = CAST[line["speaker"]]
        body = dict(model=MODEL, voice=voice, input=line["text"], response_format="wav",
                    instructions="说自然的普通话。只朗读输入的台词，一字不增，不报角色名，不唱，不加背景音乐。"+direction)
        if line_id in READING_NOTES:
            body["instructions"] += READING_NOTES[line_id]
        signature = hashlib.sha256(json.dumps(body, ensure_ascii=False).encode()).hexdigest()
        if (OUT / (line_id + ".ogg")).exists() and record.get(line_id, {}).get("signature") == signature:
            continue
        pending.append((line_id, line["speaker"], signature, body))
    with ThreadPoolExecutor(max_workers=3) as pool:
        jobs = {pool.submit(render_line, key, *item): item[0] for item in pending}
        failed = []
        for job in as_completed(jobs):
            if job.exception():
                failed.append(jobs[job])
                print(f"{jobs[job]}: {job.exception()}", flush=True)
                continue
            line_id, receipt = job.result()
            record[line_id] = receipt
            updated = RECORD.with_suffix(".tmp")
            updated.write_text(json.dumps(record, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
            updated.replace(RECORD)
            print(f"{line_id} {receipt['seconds']:.2f}s", flush=True)
        if failed:
            raise SystemExit("Recordings still needed: " + ", ".join(failed))


def render_line(key, line_id, speaker, signature, body):
    endpoint = "https://api.openai.com/v1/audio/speech"
    for attempt in range(2):
        try:
            response = requests.post(endpoint, json=body, headers={"Authorization": "Bearer " + key},
                                     timeout=(20, 180), allow_redirects=False)
            break
        except requests.exceptions.Timeout:
            if attempt:
                raise
    if response.status_code != 200:
        code = response.json().get("error", {}).get("code") if "json" in response.headers.get("Content-Type", "") else None
        raise RuntimeError(f"{line_id}: OpenAI speech HTTP {response.status_code} ({code})")
    target = OUT / (line_id + ".ogg")
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / "line.wav"
        wav.write_bytes(response.content)
        ogg = Path(temp) / "line.ogg"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-af",
                        "loudnorm=I=-17:TP=-1.5:LRA=9", "-ar", "24000", "-ac", "1",
                        "-c:a", "libvorbis", "-q:a", "5", str(ogg)], check=True)
        duration = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries",
                         "format=duration", "-of", "default=nw=1:nk=1", str(ogg)], text=True))
        if duration < 0.25:
            raise ValueError(f"Empty recording for {line_id}")
        staged = target.with_suffix(".part")
        staged.write_bytes(ogg.read_bytes())
        staged.replace(target)
    return line_id, dict(model=MODEL, voice=body["voice"], speaker=speaker, seconds=duration, signature=signature)


if __name__ == "__main__":
    main()
