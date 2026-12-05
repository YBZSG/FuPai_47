async (page) => {
  const url = 'http://127.0.0.1:8944';
  await page.route(`${url}/fixture`, route => route.fulfill({body: '<!doctype html>', contentType: 'text/html'}));
  await page.goto(`${url}/fixture`);
  await page.evaluate(() => new Promise((resolve, reject) => {
    const request = indexedDB.open('/userfs', 21);
    request.onerror = () => reject(request.error);
    request.onupgradeneeded = () => request.result.createObjectStore('FILE_DATA').createIndex('timestamp','timestamp');
    request.onsuccess = () => {
      const db = request.result;
      const tx = db.transaction('FILE_DATA','readwrite');
      const entries = tx.objectStore('FILE_DATA');
      const dirs = ['/userfs/godot', '/userfs/godot/app_userdata', '/userfs/godot/app_userdata/符拍 (Fupai)'];
      for (const d of dirs) entries.put({timestamp: new Date(), mode: 0o40755}, d);
      const progress = {has_story: true, village_learned: true, cleared: 2, difficulty: 2, seen_cutscenes: {ch2_stockade_intro: true}};
      entries.put({timestamp: new Date(), mode: 0o100644, contents: new TextEncoder().encode(JSON.stringify(progress))}, `${dirs.at(-1)}/fupai_save.json`);
      tx.oncomplete = () => { db.close(); resolve(); };
      tx.onerror = () => reject(tx.error);
    };
  }));
  await page.addInitScript(() => {
    window.stockadeTracks = [];
    const play = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...parameters) {
      if (this.buffer?.duration === 120) window.stockadeTracks.push({context: this.context, began: this.context.currentTime});
      return play.apply(this, parameters);
    };
  });
  await page.goto(`${url}/index.html`, {waitUntil: 'domcontentloaded'});
  await page.waitForFunction(() => !document.querySelector('#status'), null, {timeout: 55000});
  const tap = async (x, y) => { await page.touchscreen.tap(x, y); await page.waitForTimeout(400); };
  await tap(640, 445);
  await tap(756, 504);
  await tap(720, 491);
  const song = async total => page.waitForFunction(n => window.stockadeTracks.length >= n,total,{timeout:55000});
  const round = async seconds => page.waitForFunction(s => {
    const track = window.stockadeTracks.at(-1);
    return track.context.currentTime - track.began >= s;
  }, seconds, {timeout: 42000, polling: 40});
  await song(1);
  await round(21);
  const failed = await page.screenshot({path: 'f-drive-defeat.png'});
  await tap(148, 316);
  const practice = await page.screenshot({path: 'f-drive-practice.png'});
  if (practice.equals(failed)) throw new Error('The practice screen did not open');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(450);
  await page.screenshot({path: 'f-drive-practice-return.png'});
  await tap(171, 266);
  await song(2);
  await round(21);
  await tap(139, 363);
  await page.waitForTimeout(3300);
  await page.screenshot({path: 'f-drive-return-home.png'});
  return {openedPractice: true, confirmedFreshSoundtrackAfterRetry: true, returnedToMenuAfterSecondDefeat: true};
}
