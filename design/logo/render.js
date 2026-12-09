// Renders the SVGs written by make_icons.py into the 1024 px app icon PNGs (light, dark, tinted).
// Usage: python3 make_icons.py && node render.js   (needs Playwright with Chromium)
const path = require('path');
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  for (const v of ['light', 'dark', 'tinted']) {
    await page.goto('file://' + path.join(__dirname, `icon-${v}.svg`));
    await page.screenshot({ path: path.join(__dirname, `AppIcon-${v}.png`) });
  }
  await browser.close();
})();
