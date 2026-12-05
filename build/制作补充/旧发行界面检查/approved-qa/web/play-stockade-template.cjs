async (page) => {
  const actions = __ACTIONS__;
  const attributes = await page.evaluate(() => {
    const gl = document.querySelector('canvas').getContext('webgl2');
    return gl.getVertexAttrib(10, gl.CURRENT_VERTEX_ATTRIB).constructor.name;
  });
  if (attributes !== 'Uint32Array') throw new Error(`WebGL joint default is ${attributes}`);
  await page.mouse.click(615, 375);
  await page.waitForTimeout(400);
  await page.mouse.click(745, 645);
  await page.waitForFunction(() => window.fupaiAudio.some(({source}) => source.buffer?.duration === 120), null, {timeout: 25000});
  const waitForBeat = async (time) => {
    await page.waitForFunction(target => {
      const {source, start, when, offset} = window.fupaiAudio.find(({source}) => source.buffer?.duration === 120);
      return (source.context.currentTime - Math.max(start, when) + offset) * 1000 >= target;
    }, time, {timeout: 15000, polling: 5});
  };
  for (const [time, kind, key] of actions) {
    await waitForBeat(time);
    if (kind === 'shot') await page.screenshot({path: key});
    else await page.keyboard[kind](key);
  }
  await waitForBeat(120650);
  await page.screenshot({path: 'stockade-final-closed.png'});
  await page.keyboard.press('Enter');
  await page.waitForTimeout(750);
  await page.screenshot({path: 'stockade-final-lid.png'});
  await page.waitForTimeout(600);
  await page.screenshot({path: 'stockade-final-seal.png'});
  return {notesTested: actions.filter(([,kind]) => kind !== 'shot').length, webGLJointDefault: attributes};
}
