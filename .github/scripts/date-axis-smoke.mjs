#!/usr/bin/env node
// Read every chart from `date-axis-smoke.R` from the keyboard, in a browser
// whose clock is in Chicago and then in one whose clock is in Seoul, and
// check that each point is announced at the date and time of the tick it is
// drawn at (#448).
//
// The faults the 2026-12-05 audit found elsewhere all read fine in the
// payload and wrong on the page: a point read as the axis's own number, as
// an ISO string in UTC, or a day early west of Greenwich, because the page
// turned a date into text in the reader's zone rather than the axis's. So
// the check is made where the reader is. Each page is opened once per zone
// with Playwright's `timezoneId`; the keyboard walks the layer right and
// back; and every reading is held against the chart's sidecar JSON, which
// says for each point its y, the date or date-time it stands for in the
// zone the axis is drawn in, and the label of the tick at it.
//
// A chart fails when:
// * a reading carries no date at all -- a number where a date was drawn;
// * a reading's date or time is one no point of the chart sits at, as a
//   reading in UTC or in the reader's zone would be, or it is paired with
//   another point's y;
// * a point is never read;
// * a tick the sidecar names is not drawn on the page, or, on the charts
//   whose ticks write the date and time in full, a point on a tick is read
//   without that tick's text;
// * the page throws.
//
//     node .github/scripts/date-axis-smoke.mjs <dir-of-html-and-json>
//
// Needs the `playwright` package and its Chromium; `MAIDR_SMOKE_CHROMIUM`
// names an executable to use instead.

import { chromium } from 'playwright';
import { readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';

const dir = process.argv[2];
if (!dir) {
  console.error('usage: date-axis-smoke.mjs <dir-of-html-and-json>');
  process.exit(2);
}

const files = readdirSync(dir).filter(f => f.endsWith('.html')).sort();
if (files.length === 0) {
  console.error(`no .html documents in ${dir}`);
  process.exit(2);
}

const zones = ['America/Chicago', 'Asia/Seoul'];
const settle = 300;
const launch = {};
if (process.env.MAIDR_SMOKE_CHROMIUM) {
  launch.executablePath = process.env.MAIDR_SMOKE_CHROMIUM;
}
const browser = await chromium.launch(launch);

const datePattern = /\d{4}-\d{2}-\d{2}(?: \d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?)?/;
const ignorable = /no more data|no data|cannot move|end of/i;

let failed = 0;
let checked = 0;
for (const zone of zones) {
  const context = await browser.newContext({ timezoneId: zone });
  for (const file of files) {
    const sidecar = JSON.parse(
      readFileSync(path.join(dir, file.replace(/\.html$/, '.json')), 'utf8'),
    );
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', error => errors.push(String(error)));

    await page.goto('file://' + path.resolve(dir, file));
    await page.waitForTimeout(settle * 2);

    const offset = await page.evaluate(() => new Date(Date.UTC(2026, 0, 15)).getTimezoneOffset());
    const drawn = await page.evaluate(() => {
      const svg = document.querySelector('svg[maidr-data]');
      if (!svg) {
        return null;
      }
      return Array.from(svg.querySelectorAll('text'))
        .map(text => text.textContent.trim())
        .filter(text => text.length > 0);
    });

    await page.keyboard.press('Tab');
    await page.waitForTimeout(settle);

    const read = () => page.evaluate(() => {
      // The text container first: a selector list would take whichever live
      // region comes first in the document.
      const live = document.querySelector('#maidr-text-container')
        ?? document.querySelector('[aria-live]');
      return live ? live.textContent.trim() : '';
    });

    const n = sidecar.points.length;
    const keys = [
      ...Array(n + 1).fill('ArrowRight'),
      ...Array(n + 1).fill('ArrowLeft'),
    ];
    const readings = [];
    for (const key of keys) {
      await page.keyboard.press(key);
      await page.waitForTimeout(settle);
      readings.push(await read());
    }

    const problems = [];
    if (drawn === null) {
      problems.push('no maidr svg on the page');
    } else {
      const missing = sidecar.ticks.filter(tick => !drawn.includes(tick));
      if (missing.length) {
        problems.push(`ticks not drawn: ${missing.join(', ')} (drawn: ${drawn.join(' | ')})`);
      }
    }

    const byX = new Map(sidecar.points.map(point => [point.x, point]));
    const seen = new Set();
    const shown = [];
    for (const text of readings) {
      if (!text || ignorable.test(text)) {
        continue;
      }
      const match = text.match(datePattern);
      if (!match) {
        problems.push(`read with no date: "${text}"`);
        continue;
      }
      const announced = match[0];
      const point = byX.get(announced);
      if (!point) {
        problems.push(`read "${announced}", where no point sits in ${sidecar.zone}: "${text}"`);
        continue;
      }
      const rest = text.slice(match.index + announced.length);
      if (!new RegExp(`(^|[^\\d.])${point.y}([^\\d.]|$)`).test(rest)) {
        problems.push(`read "${announced}" with another point's y: "${text}"`);
        continue;
      }
      if (sidecar.full_ticks && point.tick && !text.includes(point.tick)) {
        problems.push(`read "${announced}" on the tick "${point.tick}" without its text: "${text}"`);
        continue;
      }
      if (!seen.has(announced)) {
        seen.add(announced);
        shown.push(`"${text}"`);
      }
    }
    const unread = sidecar.points.filter(point => !seen.has(point.x)).map(point => point.x);
    if (unread.length) {
      problems.push(`never read: ${unread.join(', ')}`);
    }
    if (errors.length) {
      problems.push(`page errors: ${errors.join(' | ')}`);
    }

    checked += 1;
    const ok = problems.length === 0;
    if (!ok) {
      failed += 1;
    }
    console.log(
      `${ok ? 'ok  ' : 'FAIL'} [${zone}, UTC${offset > 0 ? '-' : '+'}${Math.abs(offset) / 60}] ${file} (axis in ${sidecar.zone})`,
    );
    for (const line of shown) {
      console.log(`       ${line}`);
    }
    for (const problem of problems) {
      console.log(`     ! ${problem}`);
    }
    await page.close();
  }
  await context.close();
}

await browser.close();

if (failed > 0) {
  console.error(`${failed} of ${checked} chart readings put a point at a date or time its tick does not show`);
  process.exit(1);
}
console.log(`${checked} chart readings (${files.length} charts in ${zones.length} zones) announced every point at its tick's date and time`);
