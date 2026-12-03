import { AbsoluteFill, Img, staticFile, useCurrentFrame } from "raea";
import timing from "./timing.json";
import acting from "./bridge-sampled.json";
import posture from "./posture-sampled.json";
import departure from "./traveler-departure.json";

const W = 1280, H = 720;
const groundY = 591;
// Pixel centers of the registered shoe contacts in the 360 px release cells.
const heroSole = 337.5 / 360, porterSole = 351.5 / 360;
const [greet, thanks, question, point, depart] = timing.lines.map(line => line.start / 2);
type Pose = "traveler_grain" | "traveler_ask" | "porter_thanks" | "porter_point" | "traveler_depart";
type View = { z: number; x: number; y: number; plate?: "carriers" | "trail"; solo?: "hero" | "porter" };

function clamp(x: number, low: number, high: number) { return Math.min(high, Math.max(low, x)); }
function mix(a: number, b: number, t: number) { return a + (b - a) * t; }
export function smooth(t: number) { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); }
function camera(t: number): View {
  function move(a: number, b: number, start: number[], end: number[], plate?: View["plate"]): View {
    const u = smooth((t-a)/(b-a));
    return {z:mix(start[0],end[0],u), x:mix(start[1],end[1],u), y:mix(start[2],end[2],u), plate};
  }
  function twoShot(a: number, b: number, startZoom: number, endZoom: number, startX = W/2, endX = W/2): View {
    const u = smooth((t-a)/(b-a)), z = mix(startZoom,endZoom,u);
    // A dolly toward both actors pivots on the planks so the live dialogue paper clears their feet.
    return {z, x:mix(startX,endX,u), y:groundY-(groundY-H/2)/z};
  }
  if (t < greet+42) return twoShot(0,greet+42,1,1.035);
  if (t < greet+108) return twoShot(greet+42,greet+108,1.10,1.14);
  if (t < thanks) return {...move(greet+108,thanks,[1.95,439,274],[2.09,423,267]),solo:"hero"};
  if (t < thanks+64) return {...move(thanks,thanks+64,[1.54,837,330],[1.61,846,321]),solo:"porter"};
  if (t < thanks+88) return twoShot(thanks+64,thanks+88,1.09,1.10);
  if (t < thanks+145) return move(thanks+88,thanks+145,[1.83,644,335],[1.98,665,332],"carriers");
  if (t < question) return twoShot(thanks+145,question,1.08,1.10);
  if (t < point) return {...move(question,point,[1.58,455,321],[1.68,445,306]),solo:"hero"};
  if (t < point+59) return {...move(point,point+59,[1.52,823,323],[1.58,802,311]),solo:"porter"};
  if (t < depart) return twoShot(point+59,depart,1.06,1.11);
  if (t < depart+117) return move(depart,depart+117,[1.20,706,414],[1.12,625,375],"trail");
  if (t < depart+180) return twoShot(depart+117,depart+180,1.13,1.10);
  if (t < depart+200) return {...move(depart+180,depart+200,[1.96,447,526],[2.00,432,529]),solo:"hero"};
  // Hold the camera as he walks and settles. The bridge and the other actor stay put.
  return twoShot(depart+200,timing.frames/2,1.075,1.075,610,610);
}

export function Picture() {
  const frame = useCurrentFrame(), t = frame / 2;
  const view = camera(t), z = view.z;
  const cx = clamp(view.x, W/(2*z), W-W/(2*z)), cy = clamp(view.y, H/(2*z), H-H/(2*z));
  const left = (x: number) => W/2 + (x-cx)*z;
  const top = (y: number) => H/2 + (y-cy)*z;
  const still = (file: string, x: number, y: number, w: number, h: number) =>
    <Img src={staticFile(file)} alt="" style={{position:"absolute",left:left(x),top:top(y),width:w*z,height:h*z}}/>;
  function person(pose: Pose, index: number, x: number, side: number, anchorX: number, sole: number, talk: number) {
    const isPorter = pose.startsWith("porter");
    const curves = posture.curves;
    const phase = (frame/timing.fps+(isPorter ? 1.37 : 0))*posture.fps % (curves.ParamBreath.length-1);
    const at = Math.floor(phase);
    const read = (values: number[]) => mix(values[at],values[at+1],phase-at);
    const toward = isPorter ? -1 : pose === "traveler_depart" ? 1 - 2*smooth((index-24)/48) : 1;
    const lean = toward*.58*mix(read(curves.ParamListenBodyAngleX),read(curves.ParamBodyAngleX),talk);
    const rise = mix((read(curves.ParamListenBreath)-.35)*.005,(read(curves.ParamBreath)-.35)*.008,talk);
    const height = side*(1+rise/sole);
    return <Img src={staticFile(`${pose}-${index}.png`)} alt="" style={{
      position:"absolute", left:left(x-anchorX*side), top:top(groundY-sole*height), width:side*z, height:height*z,
      transformOrigin:`50% ${sole*100}%`, transform:`skewX(${-lean/sole}deg)`
    }}/>;
  }
  function shade(x: number, y: number, w: number) {
    return <div style={{position:"absolute",left:left(x-w/2),top:top(y-6),width:w*z,height:11*z,
      backgroundImage:"radial-gradient(ellipse, rgba(41,34,25,.49) 0%, rgba(48,41,28,.24) 39%, transparent 73%)"}}/>;
  }

  const stageLeft = W/2-256, porterX = W/2+256, heroSize = 536, porterSize = 495, standingAnchor = 174/360;
  const curves = acting.curves;
  const hasSetBag = t >= thanks+88;
  const leaving = t >= depart+180;
  const heroPose: Pose = leaving ? "traveler_depart" : hasSetBag ? "traveler_ask" : "traveler_grain";
  const heroCell = Math.round((leaving ? curves.ParamTravelerDepart : hasSetBag ? curves.ParamTravelerAsk : curves.ParamTravelerLift)[frame]);
  const heroAnchor = leaving ? departure.hip_x[0] : standingAnchor;
  // The drawing carries its own body travel. Apply only its sampled subframe remainder
  // and keep the planted shoe on the same plank as the Godot dialogue.
  const drawnTravel = leaving ? (departure.hip_x[heroCell]-heroAnchor)*heroSize : 0;
  const shoeCorrection = leaving ? departure.planted_x[heroCell]*heroSize : 0;
  const heroX = stageLeft + curves.ParamTravelerTravelX[frame] - drawnTravel + shoeCorrection;
  const porterPose: Pose = t >= point ? "porter_point" : "porter_thanks";
  const porterCell = Math.round((t >= point ? curves.ParamPorterIndicate : curves.ParamPorterBow)[frame]);
  const porterAnchor = (porterPose === "porter_point" ? 195.5 : 176.5)/360;
  const sackX = stageLeft+(308/512-standingAnchor)*heroSize, sackY = groundY+(396/512-heroSole)*heroSize;
  const shadowX = leaving
    ? heroX+(departure.foot_x[heroCell]-heroAnchor)*heroSize
    : heroX;
  const enter = (cue: number) => smooth((t-cue)/7);
  const heroTalk = enter(greet)-enter(thanks)+enter(question)-enter(point)+enter(depart);
  const porterTalk = enter(thanks)-enter(question)+enter(point)-enter(depart);
  return <AbsoluteFill style={{overflow:"hidden",backgroundColor:"#514832"}}>
    {still(view.plate === "trail" ? "trail-detail.png" : view.solo ? "bridge-soft.png" : "bridge-background.png",0,0,W,H)}
    {!view.plate && <>
      {view.solo !== "porter" && <>
        {shade(shadowX,groundY,144)}
        {hasSetBag && <>{shade(sackX+38,groundY,69)}{still("sack.png",sackX,sackY,74*heroSize/512,89*heroSize/512)}</>}
        {person(heroPose,heroCell,heroX,heroSize,heroAnchor,heroSole,heroTalk)}
      </>}
      {view.solo !== "hero" && <>{shade(porterX,groundY,142)}{person(porterPose,porterCell,porterX,porterSize,porterAnchor,porterSole,porterTalk)}</>}
    </>}
  </AbsoluteFill>;
}

