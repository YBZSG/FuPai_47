async (page) => {
  await page.evaluate(() => {
    const gl2 = WebGL2RenderingContext.prototype;
    window.invalidDraws = [];
    const draw = gl2.drawElements;
    gl2.drawElements = function (...args) {
      if (window.invalidDraws.length >= 6) return draw.apply(this, args);
      this.getError();
      draw.apply(this, args);
      const error = this.getError();
      if (!error) return;
      const program = this.getParameter(this.CURRENT_PROGRAM);
      const attributes = [];
      const count = this.getProgramParameter(program, this.ACTIVE_ATTRIBUTES);
      for (let i = 0; i < count; ++i) {
        const active = this.getActiveAttrib(program, i);
        const loc = this.getAttribLocation(program, active.name);
        attributes.push({name: active.name, declaredType: active.type, loc,
          enabled: this.getVertexAttrib(loc, this.VERTEX_ATTRIB_ARRAY_ENABLED),
          type: this.getVertexAttrib(loc, this.VERTEX_ATTRIB_ARRAY_TYPE),
          integer: this.getVertexAttrib(loc, this.VERTEX_ATTRIB_ARRAY_INTEGER),
          divisor: this.getVertexAttrib(loc, this.VERTEX_ATTRIB_ARRAY_DIVISOR),
        });
      }
      window.invalidDraws.push({error, args, attributes});
    };
  });
  const longTracks = () => window.fupaiAudio.filter(({source}) => source.buffer?.duration >= 100);
  const before = await page.evaluate(longTracks).then(list => list.length);
  await page.mouse.click(146, 545);
  await page.waitForFunction(total => window.fupaiAudio.filter(({source}) => source.buffer?.duration >= 100).length > total, before, {timeout: 22000});
  await page.waitForTimeout(1100);
  await page.screenshot({path: 'desktop-stage-retry.png'});
  await page.keyboard.press('Escape');
  await page.waitForTimeout(500);
  await page.screenshot({path: 'desktop-pause-retry.png'});
  return await page.evaluate(() => window.invalidDraws);
}
