import importlib.util
from pathlib import Path
import subprocess,time,json,sys
q=Path(__file__).parent
s=importlib.util.spec_from_file_location('native_entry',q/'native-entry.py')
game=importlib.util.module_from_spec(s);s.loader.exec_module(game)
h=game.win()
with open(q/'native-entry'/'record.log','w',encoding='utf-8') as log:
    proc=subprocess.Popen(['ffmpeg','-y','-hide_banner','-loglevel','warning','-f','lavfi','-i',f'gfxcapture=hwnd={h}:capture_cursor=0:max_framerate=30','-vf','hwdownload,format=bgra,format=yuv420p','-t',sys.argv[1],'-r','30','-c:v','libx264','-preset','veryfast','-crf','19','-an',str(q/'native-entry'/'menu-to-stockade.mp4')],stdout=log,stderr=log)
    time.sleep(1.0)
    game.click(h,550,485)
    print('Play pressed',flush=True)
    sys.exit(proc.wait(timeout=int(sys.argv[1])+35))
