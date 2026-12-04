import { AbsoluteFill, Composition, Img, registerRoot, staticFile, useCurrentFrame } from "raea";

const width = 1280;
const height = 720;

function GrainInsert() {
  const frame = useCurrentFrame();
  // Expose the push on twos and let the seal read before the cut to the two figures.
  const scales = [1, 1.015, 1.036, 1.054, 1.065, 1.07, 1.07];
  const scale = scales[Math.floor(frame / 2)];
  return <AbsoluteFill style={{ overflow: "hidden" }}>
    <Img src={staticFile("grain-detail.png")} alt="" style={{
      position: "absolute", width: width * scale, height: height * scale,
      left: width * (1 - scale) * .34, top: height * (1 - scale) * .52,
    }} />
  </AbsoluteFill>;
}

registerRoot(() => <Composition id="grain-insert" width={width} height={height}
  fps={24} durationInFrames={14} component={GrainInsert} />);
