async (page) => {
  const folder = 'H:/FuPai-Release-0.5.2/approved-qa/web';
  await page.mouse.click(613, 489);
  await page.waitForTimeout(450);
  await page.screenshot({path: `${folder}/desktop-settings.png`});
  await page.keyboard.press('Escape');
  await page.waitForTimeout(300);
  await page.mouse.click(615, 375);
  await page.waitForTimeout(550);
  await page.screenshot({path: `${folder}/desktop-chapters.png`});
}
