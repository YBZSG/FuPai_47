import sys, json, time, subprocess, os, ctypes
from pathlib import Path
from PIL import ImageGrab, ImageStat
import win32api, win32con, win32gui, win32process
from ctypes import wintypes
sys.stdout.reconfigure(encoding='utf-8')
qa = Path(__file__).parent
root = qa / "native-entry"
root.mkdir(exist_ok=True)
hwfile = root / "window.json"
def main_window(pid):
    handles = []
    def visit(h, _):
        if win32process.GetWindowThreadProcessId(h)[1] == pid and win32gui.GetClassName(h) == "Engine":
            handles.append(h)
    win32gui.EnumWindows(visit, None)
    return handles[0] if handles else 0
def win():
    record = json.loads(hwfile.read_text())
    h = record['hwnd']
    assert win32gui.IsWindow(h) and win32process.GetWindowThreadProcessId(h)[1] == record['pid']
    return h
def screenshot(h, name):
    im = ImageGrab.grab(window=h)
    im.save(root/(name+'.jpg'),quality=91)
    print(name, im.size, ImageStat.Stat(im).stddev, flush=True)
def click(h,x,y):
    lp=win32api.MAKELONG(x,y)
    for msg,wp in [(win32con.WM_MOUSEMOVE,0),(win32con.WM_LBUTTONDOWN,win32con.MK_LBUTTON),(win32con.WM_LBUTTONUP,0)]:
        win32gui.PostMessage(h,msg,wp,lp)
        time.sleep(.065)
def key(h,code):
    scan=win32api.MapVirtualKey(code,0)<<16
    win32gui.PostMessage(h,win32con.WM_KEYDOWN,code,scan|1)
    time.sleep(.08)
    win32gui.PostMessage(h,win32con.WM_KEYUP,code,(scan|0xc0000001))
def new():
    appdata=qa/'profiles'/'standalone-menu'
    savedir=appdata/'Godot'/'app_userdata'/'符拍 (Fupai)'
    savedir.mkdir(parents=True,exist_ok=True)
    (savedir/'fupai_save.json').write_text(json.dumps({'has_story':True,'village_learned':True,'cleared':4,'seen_cutscenes':{}}),encoding='utf-8')
    exe=Path('F:/音游/FuPai_47/build/符拍-角色对齐版/符拍.exe')
    s=subprocess.STARTUPINFO()
    s.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    s.wShowWindow=4
    with open(root/'stdout.txt','wb') as stdout:
        proc=subprocess.Popen([str(exe),'--windowed','--resolution','960x540','--position','140,90','--max-fps','60','--log-file',str(root/'game.log')],cwd=exe.parent,env={**os.environ,'APPDATA':str(appdata)},startupinfo=s,stdout=stdout,stderr=subprocess.STDOUT)
    h=0
    for i in range(100):
        h=main_window(proc.pid)
        if h: break
        if proc.poll() is not None: raise RuntimeError(proc.returncode)
        time.sleep(.1)
    assert h,proc.pid
    win32gui.SetWindowPos(h,win32con.HWND_BOTTOM,110,80,0,0,win32con.SWP_NOSIZE|win32con.SWP_NOACTIVATE|win32con.SWP_SHOWWINDOW)
    hwfile.write_text(json.dumps({'hwnd':h,'pid':proc.pid}))
    time.sleep(1.2)
    print('window',proc.pid,h,win32gui.GetClientRect(h),win32gui.GetClassName(h))
    screenshot(h,'01-boot')
if __name__=='__main__':
    op=sys.argv[1]
    if op=='start': new()
    elif op=='key': key(win(),int(sys.argv[2]))
    elif op=='click': click(win(),int(sys.argv[2]),int(sys.argv[3]))
    elif op=='snap': screenshot(win(),sys.argv[2])
    elif op=='close': win32gui.PostMessage(win(),win32con.WM_CLOSE,0,0)
