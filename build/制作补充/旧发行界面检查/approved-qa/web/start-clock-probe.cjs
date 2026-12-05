async (page) => {
  const url = 'http://127.0.0.1:8942';
  await page.route(`${url}/test-profile`, route => route.fulfill({contentType: 'text/html', body: '<!doctype html>'}));
  await page.goto(`${url}/test-profile`);
  await page.evaluate(() => new Promise((resolve, reject) => {
    const request = indexedDB.open('/userfs', 21);
    request.onerror = () => reject(request.error);
    request.onupgradeneeded = () => request.result.createObjectStore('FILE_DATA').createIndex('timestamp', 'timestamp');
    request.onsuccess = () => {
      const db = request.result;
      const tx = db.transaction('FILE_DATA', 'readwrite');
      const files = tx.objectStore('FILE_DATA');
      const dirs = ['/userfs/godot', '/userfs/godot/app_userdata', '/userfs/godot/app_userdata/符拍 (Fupai)'];
      for (const dir of dirs) files.put({timestamp: new Date(), mode: 0o40755}, dir);
      const save = {
        has_story: true, village_learned: true, cleared: 2, water_quality: 1, difficulty: 0,
        seen_cutscenes: {ch2_stockade_intro: true},
      };
      files.put({timestamp: new Date(), mode: 0o100644, contents: new TextEncoder().encode(JSON.stringify(save))}, `${dirs.at(-1)}/fupai_save.json`);
      tx.onerror = () => reject(tx.error);
      tx.oncomplete = () => { db.close(); resolve(); };
    };
  }));
  const small = (await page.viewportSize()).height < 600;
  await page.addInitScript(() => {
    const start = AudioBufferSourceNode.prototype.start;
    window.fupaiAudio = [];
    AudioBufferSourceNode.prototype.start = function (...args) {
      window.fupaiAudio.push({ source: this, start: this.context.currentTime, when: args[0] || 0, offset: args[1] || 0 });
      return start.apply(this, args);
    };
  });
  const begun = Date.now();
  await page.goto(`${url}/clock-probe/index.html`, {waitUntil: 'domcontentloaded'});
  await page.waitForFunction(() => !document.querySelector('#status') || document.querySelector('#status-notice').innerText.trim(), null, {timeout: 55000});
  const notice = await page.locator('#status-notice').textContent({timeout: 600}).catch(() => null);
  if (notice) throw new Error(notice);
  await page.waitForTimeout(650);
  const prefix = `H:/FuPai-Release-0.5.2/approved-qa/web/clock-probe-${small ? 'mobile' : 'desktop'}`;
  await page.screenshot({path: `${prefix}-idle.png`});
  await page.waitForTimeout(750);
  await page.screenshot({path: `${prefix}-idle-next.png`});
  console.log(JSON.stringify({startupMs: Date.now() - begun, viewport: page.viewportSize(), agent: await page.evaluate(() => navigator.userAgent)}));
  if (!small) await page.keyboard.press('Enter');
  else await page.touchscreen.tap(640, 475);
  await page.waitForTimeout(1200);
  await page.screenshot({path: `${prefix}-menu.png`});
}
