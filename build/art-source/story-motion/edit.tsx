import { AbsoluteFill, Composition, Easing, Img, interpolate, registerRoot, Sequence, staticFile, useCurrentFrame } from "raea";

const width = 1280;
const height = 720;
const frames = 48;
const shots = [
  { image: "cg_village_lamp_lost_lead", focus: [0.33, 0.62], zoom: 1.045, lights: [[0.30, 0.20]], water: [] },
  { image: "cg_village_lamp_lost", focus: [0.61, 0.39], zoom: 1.14, lights: [[0.27, 0.21]], water: [[0.27, 0.56]] },
  { image: "cg_lantern_map_lead", focus: [0.67, 0.43], zoom: 1.06, lights: [[0.11, 0.10]], water: [] },
  { image: "cg_lantern_map", focus: [0.73, 0.44], zoom: 1.18, lights: [[0.095, 0.08]], water: [] },
  { image: "cg_bridge_hand_lamp_lead", focus: [0.51, 0.50], zoom: 1.055, lights: [[0.12, 0.84]], water: [[0.41, 0.66]] },
  { image: "cg_bridge_hand_lamp", focus: [0.54, 0.55], zoom: 1.19, lights: [[0.24, 0.40]], water: [[0.24, 0.92]] },
  { image: "cg_epilogue_two_boats_lead", focus: [0.53, 0.04], zoom: 1.035, lights: [[0.12, 0.53], [0.94, 0.53]], water: [[0.12, 0.62], [0.94, 0.63]] },
  { image: "cg_epilogue_two_boats", focus: [0.40, 0.31], zoom: 1.09, lights: [[0.66, 0.46], [0.95, 0.48]], water: [[0.66, 0.64], [0.95, 0.64]] },
];

function Shot({ shot }: { shot: typeof shots[number] }) {
  const frame = useCurrentFrame();
  // Pull back to the unmodified painting so Godot can hold it for any reading time.
  const advance = interpolate(frame, [0, frames - 8], [0, 1], {
    extrapolateRight: "clamp", easing: Easing.inOut(Easing.cubic),
  });
  const scale = 1 + (shot.zoom - 1) * (1 - advance);
  const left = -width * (scale - 1) * shot.focus[0];
  const top = -height * (scale - 1) * shot.focus[1];
  const glow = (0.15 + 0.08 * Math.sin(frame * 0.29)) * (1 - advance);
  return (
    <AbsoluteFill style={{ backgroundColor: "#232c29", overflow: "hidden" }}>
      <div style={{ position: "absolute", left, top, width: width * scale, height: height * scale }}>
        <Img src={staticFile(shot.image + ".png")} alt="" style={{ width: "100%", height: "100%" }} />
        {shot.lights.map(([x, y]) => (
          <div key={x} style={{ position: "absolute", left: x * width * scale - 30, top: y * height * scale - 30,
            width: 60, height: 60, borderRadius: 30, opacity: glow,
            backgroundImage: "radial-gradient(ellipse, #ffda94 0%, transparent 70%)" }} />
        ))}
        {shot.water.map(([x, y]) => [0, 1, 2, 3].map(i => {
          const phase = frame * 0.09 + i * 1.6;
          const line = 13 + i * 4 + 6 * Math.sin(phase);
          return <div key={x + "-" + i} style={{ position: "absolute", left: x * width * scale - line / 2 + 4 * Math.cos(phase),
            top: y * height * scale + i * 6, width: line, height: 1.5, borderRadius: "50%",
            opacity: (0.21 + 0.12 * Math.sin(phase)) * (1 - advance), backgroundColor: "#ffe0a2" }} />;
        }))}
      </div>
    </AbsoluteFill>
  );
}

function Story() {
  return <AbsoluteFill style={{ fontFamily: "Arial" }}>{shots.map((shot, index) =>
    <Sequence key={shot.image} from={index * frames} durationInFrames={frames} name={shot.image}>
      <Shot shot={shot} />
    </Sequence>)}</AbsoluteFill>;
}

registerRoot(() => <Composition id="watchfire" component={Story} width={width} height={height} fps={24} durationInFrames={frames * shots.length} />);
