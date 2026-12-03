import { Composition, registerRoot } from "raea";
import { Picture } from "./picture";
import timing from "./timing.json";

registerRoot(() =>
  <Composition id="bridge-clean" component={Picture} width={1280} height={720} fps={timing.fps} durationInFrames={timing.frames}/>
);
