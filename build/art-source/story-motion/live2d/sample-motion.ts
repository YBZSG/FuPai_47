import { readFileSync, writeFileSync } from 'node:fs';
import { CubismFramework } from 'cubism-framework/live2dcubismframework';
import { CubismIdManager } from 'cubism-framework/id/cubismidmanager';
import { Value } from 'cubism-framework/utils/cubismjson';
import { CubismMotion } from 'cubism-framework/motion/cubismmotion';
import { CubismMotionQueueManager } from 'cubism-framework/motion/cubismmotionqueuemanager';

const [inputPath, outputPath, fpsArg] = process.argv.slice(2);
const fps = Number(fpsArg);
if (!inputPath || !outputPath || !(Number.isFinite(fps) && fps > 0)) {
  throw Error('Usage: node sample-motion.cjs input.motion3.json output.json fps');
}
const source = readFileSync(inputPath);
const input = JSON.parse(source.toString('utf8'));
if (input.Version !== 3 || input.Meta.Loop || !input.Curves.every(c => c.Target === 'Parameter')) {
  throw Error('Expected a non-looping Cubism 3 parameter motion.');
}
const ids: string[] = input.Curves.map(c => c.Id);
if (new Set(ids).size !== ids.length) throw Error('The motion has a repeated parameter ID.');

// Motion3 requires the Framework's IDs and JSON values. Core's mesh/model
// loader is separate from this offline parameter sink.
const manager = new CubismIdManager();
CubismFramework.getIdManager = () => manager;
Value.staticInitializeNotForClientCall();
const bytes = source.buffer.slice(source.byteOffset, source.byteOffset + source.byteLength);
const motion = CubismMotion.create(bytes, source.byteLength, undefined, undefined, true);
if (!motion) throw Error('Live2D CubismMotion rejected the motion3 schema or segment counts.');
motion.setEffectIds([], []);
motion.setLoop(false);
const playback = new CubismMotionQueueManager();
playback.startMotion(motion, false);
const indexById = new Map(ids.map((id, i) => [id, i]));
const values = new Float64Array(ids.length);
const model = {
  getParameterIndex: id => indexById.get(id.getString()) ?? -1,
  getParameterValueByIndex: i => values[i],
  setParameterValueByIndex: (i, value) => { values[i] = value; },
  isRepeat: () => false
};
const duration = motion.getDuration();
const steps = duration * fps;
// Merge rounding from four-decimal motion3 file times into the exact endpoint.
const ticks = Math.abs(steps - Math.round(steps)) < .000051 * fps ? Math.round(steps) : Math.ceil(steps);
const curves = Object.fromEntries(ids.map(id => [id, [] as number[]]));
for (let i = 0; i <= ticks; i++) {
  const at = i === ticks ? duration : i / fps;
  playback.doUpdateMotion(model as any, at);
  ids.forEach((id, j) => {
    if (!Number.isFinite(values[j])) throw Error('Invalid Cubism value for ' + id + ' at ' + at);
    curves[id].push(Number(values[j].toFixed(6)));
  });
}
writeFileSync(outputPath, JSON.stringify({fps, curves}) + '\n', 'utf8');
console.log('CubismWebFramework 5-r.5 · ' + ids.length + ' curves · ' + (ticks + 1) + ' samples · ' + fps + ' fps · endpoint ' + duration + ' s');
