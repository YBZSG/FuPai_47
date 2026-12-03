import { AbsoluteFill, Audio, Composition, Mix, registerRoot, Sequence, staticFile, useCurrentFrame } from "raea";
import { Picture, smooth } from "./picture";
import timing from "./timing.json";

const W = 1280, H = 720, fps = timing.fps;
const [greet, thanks, question, point, depart] = timing.lines.map(line => line.start / 2);

function Caption({speaker, text, duration, last}: {speaker: string; text: string; duration: number; last: boolean}) {
  const frame = useCurrentFrame();
  const opacity = last ? 1-smooth((frame-duration+20)/20) : 1;
  return <AbsoluteFill style={{opacity,pointerEvents:"none"}}>
    <div style={{position:"absolute",left:0,bottom:0,width:W,height:192,
      backgroundImage:"linear-gradient(0deg, rgba(27,27,22,.97) 0%, rgba(37,33,27,.73) 57%, rgba(48,41,31,.00) 100%)"}}/>
    <div style={{position:"absolute",top:573,width:W,textAlign:"center",fontSize:22,lineHeight:1.1,color:"#f2cd93",fontFamily:"QiaoBrush"}}>{speaker}</div>
    <div style={{position:"absolute",top:599,width:W,textAlign:"center",fontSize:34,lineHeight:1.17,
      whiteSpace:"nowrap",color:"#fff5db",fontFamily:"QiaoBrush"}}>{text}</div>
  </AbsoluteFill>;
}

function Captions() {
  return <>{timing.lines.map((line,i) => line.captions.map((cue,j) => {
    const start = line.start + Math.round(Number(cue[0])*fps);
    const next = line.captions[j+1];
    const last = i === timing.lines.length-1 && !next;
    const end = next ? line.start+Math.round(Number(next[0])*fps) : last ? line.start+Math.round(11.08*fps) : timing.lines[i+1].start;
    return <Sequence key={start} name={String(cue[1])} from={start} durationInFrames={end-start}>
      <Caption speaker={line.speaker} text={String(cue[1])} duration={end-start} last={last}/>
    </Sequence>;
  }))}</>;
}

function Sound() {
  return <>
    <Mix lufs={-16}/>
    <Sequence from={0} durationInFrames={timing.frames} layout="none"><Audio src={staticFile("river.wav")} gainDb={-16} fadeIn={.38} fadeOut={.65}/></Sequence>
    {timing.lines.map((line,i)=><Sequence key={i} name={line.speaker+i} from={line.start} layout="none">
      <Audio src={staticFile(`voice-${i+1}.wav`)} bus="voice"/>
    </Sequence>)}
    {[[greet+46,"cloth",-14],[thanks+77,"board",-18],[point+23,"cloth",-20],[depart+258,"steps",-14]].map(([t,file,gain])=>
      <Sequence key={String(t)} from={Number(t)*2} layout="none">
        <Audio src={staticFile(String(file)+".wav")} gainDb={Number(gain)}/>
      </Sequence>)}
  </>;
}

function Film() {
  const frame = useCurrentFrame();
  const title = smooth(frame/14)*(1-smooth((frame-82)/22));
  const finish = smooth((frame-(timing.frames-19))/19);
  return <AbsoluteFill style={{backgroundColor:"#292a23",overflow:"hidden"}}>
    <style>{`@font-face {font-family:QiaoBrush;src:url("${staticFile("brush.ttf")}") format("truetype");}`}</style>
    <Picture/>
    {title > 0 && <div style={{position:"absolute",right:78,top:82,color:"#3b3830",fontSize:40,fontFamily:"QiaoBrush",opacity:title}}>桥上的粮担</div>}
    <Captions/><Sound/>
    {finish > 0 && <AbsoluteFill style={{backgroundColor:"#242722",opacity:finish}}/>}
  </AbsoluteFill>;
}

registerRoot(() =>
  <Composition id="bridge-film" component={Film} width={W} height={H} fps={fps} durationInFrames={timing.frames}/>
);
