import { AbsoluteFill, Composition, Img, registerRoot, staticFile, useCurrentFrame } from "raea";

const width = 1280;
const height = 720;
const fps = 60;
const frames = 8 * fps;

function Wash({ x, y, size, quadrant, mask }: {
  x: number; y: number; size: number; quadrant: 0 | 3; mask: string;
}) {
  const tileHeight = size * 470 / 836;
  return <div style={{
    position: "absolute", left: x, top: y, width: size, height: tileHeight,
    overflow: "hidden", maskImage: mask, mixBlendMode: "multiply",
  }}>
    <Img src={staticFile("valley_ink.png")} alt="" style={{
      position: "absolute", width: size * 2, height: tileHeight * 2,
      left: quadrant === 3 ? -size : 0, top: quadrant === 3 ? -tileHeight : 0,
      filter: "grayscale(1)",
    }} />
  </div>;
}

function Ring({ size, opacity, angle }: { size: number; opacity: number; angle: number }) {
  return <Img src={staticFile("ink_circle.png")} alt="" style={{
    position: "absolute", left: (width - size) / 2, top: 295 - size / 2,
    width: size, height: size, opacity, transform: "rotate(" + angle + "deg)",
  }} />;
}

function InkRiver() {
  const loop = useCurrentFrame() / frames;
  const angle = 2 * Math.PI * loop;
  const drift = Math.sin(angle);
  const rotation = loop * 360;
  return <AbsoluteFill style={{
    overflow: "hidden",
    background: "radial-gradient(ellipse at 50% 40%, #fefefc 4%, #f1f1ee 57%, #d9ddda 100%)",
  }}>
    <Wash x={-98 + 16 * drift} y={35 + 8 * Math.cos(angle)} size={597}
      quadrant={0} mask="radial-gradient(ellipse at 5% 40%, black 20%, #000b 45%, transparent 73%)" />
    <Wash x={545 - 14 * drift} y={393 + 9 * Math.cos(angle)} size={909}
      quadrant={3} mask="radial-gradient(ellipse at 74% 65%, black 24%, #000a 49%, transparent 75%)" />
    <div style={{
      position: "absolute", width: 1130, height: 210, left: 30 + 120 * drift, top: 465,
      background: "radial-gradient(ellipse, #fefffcd9, #fbfcf861 44%, transparent 72%)",
      opacity: .73 + .23 * Math.cos(angle),
    }} />
    {[0.13, 0.63].map((offset) => {
      const age = (loop + offset) % 1;
      return <Ring key={offset} size={335 + 190 * age}
        opacity={.105 * Math.sin(Math.PI * age) ** 2} angle={rotation - 27 + 12 * age} />;
    })}
    <Ring size={363 + 13 * drift} opacity={.24 + .045 * Math.cos(angle)} angle={rotation - 24} />
  </AbsoluteFill>;
}

registerRoot(() => <Composition id="ink-river" width={width} height={height}
  fps={fps} durationInFrames={frames} component={InkRiver} />);
