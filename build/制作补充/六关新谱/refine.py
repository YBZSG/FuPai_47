from pathlib import Path
p=Path(__file__).with_name("arrange.py");s=p.read_text("utf-8-sig")
s=s.replace('((1,4),(1,4,6)),((0,2,3,6),(0,2,3,6))','((1,4),(0,4,6)),((0,2,3,6),(2,3,6))')
s=s.replace("if k==0:d['phrases']",'''if k==2:d['rhythm_lesson']['count']='第一小节等半拍再出手，下一小节回到正拍'
 if k==3:d['rhythm_lesson']['count']='第二拍连打两下，下一小节用同一对短音回应'
 if k==0:d['phrases']''')
s=s.replace("d['speed_segments']=[dict",'''if k==0:
  d['stage_cues_ms']+= [[48000+j*1000,ms(24+j//2,4*(j%2))] for j in range(1,16)]
  d['stage_cues_ms'].sort()
 d['speed_segments']=[dict''')
s=s.replace("   add('parry',b,0",'''   if k==0 and b==5:slots=[0,1,2,4]
   if k==2 and b==24:slots=[0,2,4,6]
   if k==2 and b==65:slots=[0,2,3,4]
   if k==4 and b==67:slots=[0,3,4,6]
   add('parry',b,0''')
s=s.replace("   if energy(b)>.48:line(b,[6],enemy)","   if k==0 and b==5:line(b,[6],'archer_body')\n   elif slots[-1]<6 and energy(b)>.48:line(b,[6],enemy)")
s=s.replace("   add('hold',b,start", "   if k==2 and b==10:end=4\n   add('hold',b,start").replace("dir=direction[b%8],end_note_dir=", "dir=('down' if k==0 and b==6 else direction[b%8]),end_note_dir=")
s=s.replace("  line(b,slots,enemy)","  slots={(4,66):(0,3,6),(5,20):(0,3,6,7),(5,78):(0,3,4,7)}.get((k,b),slots)\n  line(b,slots,enemy)")
p.write_text(s,'utf8')
