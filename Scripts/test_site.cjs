// Optional browser test. Run from the repo root with Playwright and Chromium installed.
const { chromium } = require("playwright");
const { pathToFileURL } = require("node:url");
const assert = require("node:assert/strict");
(async () => {
  const browser = await chromium.launch({ headless: true });
  try {
    for (const [width, height] of [
      [1440, 900],
      [390, 844],
      [768, 1024],
      [1280, 720],
      [320, 620],
    ]) {
      const page = await browser.newPage({
        viewport: { width, height },
        hasTouch: width < 800,
        reducedMotion: width === 320 ? "reduce" : "no-preference",
      });
      const errors = [];
      page.on("pageerror", (e) => errors.push(e.message));
      await page.goto(pathToFileURL("docs/index.html").href);
      await page.evaluate(() =>
        Promise.all(
          document
            .getAnimations()
            .filter((a) => a.effect.getTiming().iterations !== Infinity)
            .map((a) => a.finished),
        ),
      );
      if (width === 1440) await page.screenshot({ path: "build/landing-page.png", fullPage: true });
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
      await page.locator(".try").click();
      const view = () => page.locator(".screen").getAttribute("data-view");
      assert.equal(await view(), "summary");
      await page.getByText("Back to page").click();
      await page.evaluate(() =>
        document.querySelector(".phone").scrollIntoView({ behavior: "instant", block: "center" }),
      );
      const box = await page.locator(".phone").boundingBox();
      await page.mouse.move(box.x + 180, box.y + 200);
      await page.mouse.down();
      await page.mouse.move(box.x + 50, box.y + 220, { steps: 5 });
      await page.mouse.up();
      assert.equal(await view(), "page");
      assert.match(await page.locator(".sr").textContent(), /last light/);
      await page.getByLabel("Show tabs").click();
      assert.equal(await view(), "tabs");
      await page.keyboard.press("ArrowRight");
      await page.keyboard.press("Enter");
      assert.equal(await view(), "page");
      await page.getByLabel("New search").click();
      await page.locator("input").fill("sail");
      await page.keyboard.press("Enter");
      assert.equal(await view(), "page");
      await page.getByLabel("Open page menu").click();
      await page.locator(".sheet [data-mode=summary]").click();
      assert.equal(await view(), "summary");
      if (width === 390) {
        await page.locator(".fold").click();
        await page.evaluate(() =>
          document.querySelector(".phone").scrollIntoView({ behavior: "instant", block: "center" }),
        );
        const session = await page.context().newCDPSession(page);
        const r = await page.locator(".phone").boundingBox();
        const x = r.x + r.width / 2,
          y = r.y + r.height / 2;
        for (const gap of [90, 80, 68, 56, 44]) {
          await session.send("Input.dispatchTouchEvent", {
            type: gap === 90 ? "touchStart" : "touchMove",
            touchPoints: [
              { id: 1, x: x - gap, y: y - gap },
              { id: 2, x: x + gap, y: y + gap },
            ],
          });
        }
        await session.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });

        await page.locator(".answer button").waitFor();
        assert.equal(await view(), "summary");
        await page.locator(".answer button").tap();
        assert.equal(await view(), "page");
        console.log("Pinch and return OK");
      }
      assert.deepEqual(errors, []);
      console.log("OK", width);
      await page.close();
    }
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
