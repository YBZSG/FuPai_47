import ctypes as C,os
from ctypes import wintypes as W
from PIL import Image
u=C.windll.user32; gd=C.windll.gdi32
@C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
def see(w,lp):
 pid=W.DWORD();u.GetWindowThreadProcessId(w,C.byref(pid))
 if pid.value!=50120:return 1
 label=C.create_unicode_buffer(200);u.GetWindowTextW(w,label,200);rect=W.RECT();u.GetClientRect(w,C.byref(rect));print(hex(w),repr(label.value),rect.right,rect.bottom,u.IsWindowVisible(w))
 if rect.right<500 or rect.bottom<300:return 1
 dc=u.GetDC(w);mem=gd.CreateCompatibleDC(dc);bm=gd.CreateCompatibleBitmap(dc,rect.right,rect.bottom);old=gd.SelectObject(mem,bm);ok=u.PrintWindow(w,mem,3);print('printwindow',ok)
 buf=C.create_string_buffer(rect.right*rect.bottom*4);gd.GetBitmapBits(bm,len(buf),buf);img=Image.frombytes('RGB',(rect.right,rect.bottom),buf.raw,'raw','BGRX');img.save(os.path.join(os.environ['TEMP'],'fupai-score-dec05','native-home.png'));gd.SelectObject(mem,old);gd.DeleteObject(bm);gd.DeleteDC(mem);u.ReleaseDC(w,dc)
 return 1
u.EnumWindows(see,0)
