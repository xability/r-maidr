#!/usr/bin/env node
// node .github/scripts/widget-scatter-smoke.mjs <dir-from-widget-scatter-smoke.R>
// The browser adapters run after the widgets draw. Check what the live region
// actually reads in All and each team, including ties and a depth of zero.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { chromium } from 'playwright';

const dir = process.argv[2];
if (!dir) throw new Error('usage: widget-scatter-smoke.mjs <dir-of-html>');
const points = JSON.parse(readFileSync(path.join(dir, 'points.json'), 'utf8'));
const teams = [...new Set(points.map(p => p.g))].sort();
const browser = await chromium.launch({ executablePath: process.env.MAIDR_SMOKE_CHROMIUM });

async function check(page, name) {
  const errors = [];
  page.on('pageerror', error => errors.push(String(error)));
  await page.goto(pathToFileURL(path.resolve(dir, name + '.html')).href);
  const target = page.locator('figure[id^="maidr-figure-"] > div[tabindex="0"]');
  await target.waitFor({ state: 'attached' });
  const live = page.locator('#maidr-text-container');
  async function press(key, expected) {
    await page.keyboard.press(key);
    await live.filter({ hasText: expected }).waitFor({ state: 'attached' });
    return (await live.textContent()).trim();
  }

  const visited = [];
  for (let layer = 1; layer <= 3; layer++) {
    const title = await press(layer === 1 ? 'Tab' : 'PageUp', new RegExp(`layer ${layer} of 3`, 'i'));
    const team = layer === 1 ? null : teams.find(label => title.split(' at ')[0].includes(label));
    if (layer > 1) {
      assert.ok(team, title);
      visited.push(team);
    }
    for (const x of [1, 2]) {
      const rows = points.filter(p => p.x === x && (!team || p.g === team));
      const column = new RegExp(`^[^,]+ is ${x},`);
      const summary = await press(x === 1 && team ? 'Control+ArrowLeft' : 'ArrowRight', column);
      const readings = [];
      for (let i = 1; i <= rows.length; i++) {
        const text = rows.length === 1 ? summary : await press(
          i === 1 ? 'Enter' : 'ArrowRight', new RegExp(`^Point ${i} of ${rows.length},`),
        );
        // Axis names differ between adapters. Keep each mark's own values
        // together even when the widget has changed the order of a tie.
        const match = text.match(/ is (\d+), [^,]+ is (\d+), Depth is (\d+), Team is (\w+)/);
        assert.ok(match, text);
        readings.push({ x: +match[1], y: +match[2], depth: +match[3], g: match[4] });
      }
      const byDepth = (a, b) => a.depth - b.depth;
      assert.deepEqual(readings.sort(byDepth), rows.sort(byDepth));
      if (rows.length > 1) await press('Escape', column);
    }
  }
  assert.deepEqual(visited.sort(), teams);
  await press('PageDown', /layer 2 of 3/i);
  await press('PageDown', /layer 1 of 3/i);
  assert.deepEqual(errors, []);
}

let failed = 0;
for (const name of ['plotly', 'ggplotly', 'highcharter', 'echarts4r']) {
  const page = await browser.newPage({ locale: 'en-US' });
  page.setDefaultTimeout(5000);
  try {
    await check(page, name);
    console.log(`ok   ${name} read every depth and team in All and both groups`);
  } catch (error) {
    failed++;
    const last = await page.locator('#maidr-text-container').allTextContents().catch(() => []);
    console.error(`FAIL ${name} last announcement: ${last.join(' ')}`, error);
  } finally {
    await page.close();
  }
}
await browser.close();
if (failed) process.exitCode = 1;
