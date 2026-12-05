from pathlib import Path
import importlib.util, subprocess, time
import ctypes, sys
ctypes.windll.user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
from PIL import Image
import numpy as np
q=Path(__file__).parent
s=importlib.util.spec_from_file_location('native_entry',q/'native-entry.py')
game=importlib.util.module_from_spec(s);s.loader.exec_module(game)
out=q/'pigment'/'native-entry';out.mkdir(exist_ok=True)
game.root=out;game.hwfile=out/'window.json'
game.new(); h=game.win()
def grab(path):
    subprocess.run(['ffmpeg','-hide_banner','-y','-loglevel','error','-f','lavfi','-i',f'gfxcapture=hwnd={h}:capture_cursor=0:max_framerate=30','-vf','hwdownload,format=bgra','-frames:v','1','-update','1',str(path)],check=True,timeout=8)
def verify_menu(target,name):
    ref=np.asarray(Image.open(q/'native-entry'/target).convert('RGB').resize((160,90)),dtype=float)
    actual=out/name
    for _ in range(5):
        grab(actual)
        img=np.asarray(Image.open(actual).convert('RGB').resize((160,90)),dtype=float)
        diff=np.abs(img-ref).mean()
        if diff<7:
            print(name,round(diff,2),flush=True)
            return
        time.sleep(.45)
    raise RuntimeError((name,diff))
try:
    time.sleep(.8)
    game.key(h,13)
    verify_menu('window-main.png','01-home.png')
    game.key(h,13)
    verify_menu('window-chapters.png','02-chapters.png')
    time.sleep(.6)
    game.key(h,38); time.sleep(.18); game.key(h,38); time.sleep(.35)
    verify_menu('window-chapter3.png','03-stockade.png')
    proc=subprocess.Popen(['ffmpeg','-y','-hide_banner','-loglevel','error','-f','lavfi','-i',f'gfxcapture=hwnd={h}:capture_cursor=0:max_framerate=30','-vf','hwdownload,format=bgra,format=yuv420p','-t','24','-r','30','-c:v','libx264','-preset','veryfast','-crf','16','-an',str(out/'04-enter.mp4')])
    time.sleep(.85)
    game.key(h,39); time.sleep(.25); grab(out/'03-play-focused.png'); game.key(h,13)
    code=proc.wait(timeout=50)
    if code: raise RuntimeError(code)
    print('Native menu play and screen capture complete',flush=True)
finally:
    from win32con import WM_CLOSE
    game.win32gui.PostMessage(h,WM_CLOSE,0,0)
