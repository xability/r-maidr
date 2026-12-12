#!/usr/bin/env node
// Use the percentile band example from the keyboard and check what it says.
//
// The example (`inst/examples/ggplot2/percentile_band.R`) is the one chart
// of its kind the package ships, and it needs ggdist, which a sandbox
// without it could not render (#451). This loads the page
// `percentile-band-smoke.R` wrote, in headless Chromium, and does what a
// reader does with it:
//
//   - Right Arrow onto the chart, then Up and Down through every quantile
//     at the first x, past both ends, and Right and Left along every x;
//   - Page Up and Page Down, which on a chart of one layer say so and stay
//     on the point (Space replays it);
//   - D, the chart's description, closed with Escape;
//   - B, braille: on, the braille area focused and drawn, a move along it,
//     and off again;
//   - T, the text mode: terse, off, verbose, each with a move under it;
//   - S, sonification: off and on again (there is no audio here, so only
//     the announcement and the absence of a page error are checked);
//   - R, review: on, the review field holding the point's reading, and off.
//
// Every announcement that names a value is read back against
// `percentile-band.json`, the median and interval bounds ggdist computed
// for the drawing: "Week is 3", "Median Sales is 16", "90th percentile
// Sales is 19.8", "Middle 80% is 12.2 to 19.8". maidr.js rounds to two
// decimal places, so a reading within that rounding passes. The payload's
// own quantiles are checked against the same file exactly.
//
// A page error, a key that changes nothing, an empty announcement, or a
// value that disagrees with the drawing fails the check.
//
//     node .github/scripts/percentile-band-smoke.mjs <dir>
//
// Needs the `playwright` package and its Chromium; `MAIDR_SMOKE_CHROMIUM`
// names an executable to use instead, as in highlight-smoke.mjs.

import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';
import path from 'node:path';

const dir = process.argv[2];
if (!dir) {
  console.error('usage: percentile-band-smoke.mjs <dir>');
  process.exit(2);
}

const drawn = JSON.parse(readFileSync(path.join(dir, 'percentile-band.json'), 'utf8'));
const points = drawn.points;
// The labels go into patterns, so any character special there is escaped.
const literal = text => String(text).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const xLabel = literal(drawn.x_label);
const yLabel = literal(drawn.y_label);

const settle = 400;
const launch = {};
if (process.env.MAIDR_SMOKE_CHROMIUM) {
  launch.executablePath = process.env.MAIDR_SMOKE_CHROMIUM;
}
const browser = await chromium.launch(launch);
const page = await browser.newPage();
const errors = [];
page.on('pageerror', error => errors.push(String(error)));
page.on('console', message => {
  if (message.type() === 'error') {
    console.log(`console error: ${message.text()}`);
  }
});

await page.goto('file://' + path.resolve(dir, 'percentile-band.html'));
await page.waitForTimeout(settle * 2);

const failures = [];
const fail = message => failures.push(message);

// --- The payload against the drawing -------------------------------------

const payload = await page.evaluate(() => {
  const svg = document.querySelector('svg[maidr-data]');
  return svg ? JSON.parse(svg.getAttribute('maidr-data')) : null;
});
const layers = payload ? payload.subplots.flat().flatMap(subplot => subplot.layers) : [];
const band = layers.find(layer => layer.type === 'percentile_band');
if (!band) {
  fail(`no percentile_band layer in the payload (types: ${layers.map(layer => layer.type).join(', ') || 'none'})`);
} else {
  console.log(`payload: ${layers.length} layer(s), percentile_band with ${band.data.length} x position(s), ${band.selectors.length} selector(s)`);
  if (band.data.length !== points.length) {
    fail(`payload has ${band.data.length} x positions, the drawing ${points.length}`);
  }
  if (band.selectors.length !== points[0].bands.length + 1) {
    fail(`payload has ${band.selectors.length} selectors, expected one per band and one for the median (${points[0].bands.length + 1})`);
  }
  band.data.forEach((point, i) => {
    const at = points[i];
    if (!at) {
      return;
    }
    const expected = [{ level: 0.5, value: at.median }];
    for (const b of at.bands) {
      expected.push({ level: (1 - b.width) / 2, value: b.lower });
      expected.push({ level: (1 + b.width) / 2, value: b.upper });
    }
    expected.sort((a, b) => a.level - b.level);
    if (Number(point.x) !== Number(at.x)) {
      fail(`payload x ${point.x} at position ${i + 1}, the drawing has ${at.x}`);
    }
    if (point.quantiles.length !== expected.length) {
      fail(`payload has ${point.quantiles.length} quantiles at x ${at.x}, the drawing ${expected.length}`);
      return;
    }
    point.quantiles.forEach((q, j) => {
      const e = expected[j];
      if (Math.abs(q.level - e.level) > 1e-9 || Math.abs(q.value - e.value) > 1e-9 * Math.max(1, Math.abs(e.value))) {
        fail(`payload quantile ${q.level} = ${q.value} at x ${at.x}, the drawing has ${e.level} = ${e.value}`);
      }
    });
  });
}

// --- Reading the page -----------------------------------------------------

const observe = () => page.evaluate(() => {
  const live = document.querySelector('[id^="maidr-announcement-"]')
    || document.querySelector('#maidr-text-container, [aria-live]');
  const braille = document.querySelector('textarea[id^="maidr-braille-textarea"]');
  const review = document.querySelector('input[id^="maidr-review-input"]');
  const dialog = Array.from(document.querySelectorAll('[role="dialog"]'))
    .find(element => element.getClientRects().length > 0);
  const active = document.activeElement;
  return {
    text: live ? live.textContent.trim() : '',
    braille: braille ? braille.value : null,
    caret: braille ? braille.selectionStart : null,
    review: review ? review.value : null,
    dialog: dialog ? dialog.textContent.trim().replace(/\s+/g, ' ') : null,
    active: active ? active.id || active.tagName : null,
  };
});

const steps = [];
const press = async (key, note = '') => {
  await page.keyboard.press(key);
  await page.waitForTimeout(settle);
  const seen = await observe();
  steps.push({ key, ...seen });
  console.log(`${key.padEnd(10)} ${note ? `[${note}] ` : ''}${seen.text}`);
  return seen;
};

// A number as maidr.js writes it: thousands separated by commas, then
// decimals. The comma after a value is the list's, not the number's.
const NUM = '-?\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?|-?\\d+(?:\\.\\d+)?';
const number = text => Number(text.replace(/,/g, ''));
// Close enough to the drawn value for maidr.js's two decimal places.
const near = (announced, expected) =>
  Math.abs(announced - expected) <= 0.0051 + 1e-6 * Math.abs(expected);
const ordinal = level => {
  const percent = Math.round(level * 1000) / 10;
  return `${percent}th`;
};

// Read one announcement back against the drawing. Returns what it named, or
// null when it named no point.
const check = (text, where) => {
  const xMatch = text.match(new RegExp(`${xLabel} is (${NUM})`));
  if (!xMatch) {
    return null;
  }
  const x = number(xMatch[1]);
  const at = points.find(point => Math.abs(Number(point.x) - x) < 1e-9);
  if (!at) {
    fail(`${where}: "${text}" names ${xLabel} ${x}, which the drawing does not have`);
    return null;
  }
  const named = { x };
  const median = text.match(new RegExp(`Median(?: ${yLabel})? is (${NUM})`));
  if (median) {
    named.median = number(median[1]);
    if (!near(named.median, at.median)) {
      fail(`${where}: "${text}" reads the median as ${median[1]}, the drawing has ${at.median}`);
    }
  }
  const percentile = text.match(new RegExp(`([\\d.]+)th percentile ${yLabel} is (${NUM})`));
  if (percentile) {
    const level = Number(percentile[1]) / 100;
    const value = number(percentile[2]);
    const bound = at.bands.flatMap(b => [
      { level: (1 - b.width) / 2, value: b.lower },
      { level: (1 + b.width) / 2, value: b.upper },
    ]).find(q => Math.abs(q.level - level) < 1e-6);
    named.level = level;
    if (!bound) {
      fail(`${where}: "${text}" names the ${percentile[1]}th percentile, which the drawing does not have`);
    } else if (!near(value, bound.value)) {
      fail(`${where}: "${text}" reads the ${percentile[1]}th percentile as ${percentile[2]}, the drawing has ${bound.value}`);
    }
  } else if (!median) {
    fail(`${where}: "${text}" names an x but neither the median nor a percentile`);
  }
  const middle = text.match(new RegExp(`Middle ([\\d.]+)% is (${NUM}) to (${NUM})`));
  if (middle) {
    const width = Number(middle[1]) / 100;
    const b = at.bands.find(entry => Math.abs(entry.width - width) < 1e-6);
    if (!b) {
      fail(`${where}: "${text}" names a middle ${middle[1]}%, which the drawing does not have`);
    } else if (!near(number(middle[2]), b.lower) || !near(number(middle[3]), b.upper)) {
      fail(`${where}: "${text}" reads the middle ${middle[1]}% as ${middle[2]} to ${middle[3]}, the drawing has ${b.lower} to ${b.upper}`);
    }
  } else if (percentile) {
    fail(`${where}: "${text}" reads a percentile without the band it bounds`);
  }
  return named;
};

const expectText = (seen, pattern, where) => {
  if (!pattern.test(seen.text)) {
    fail(`${where}: expected ${pattern}, the page said "${seen.text}"`);
  }
};

const noMore = /No more data/;
const levels = points[0].bands.map(b => b.width).sort((a, b) => a - b);

await page.keyboard.press('Tab');
await page.waitForTimeout(settle);

// Onto the chart: the first x, on the median.
let seen = await press('ArrowRight', 'enter');
let named = check(seen.text, 'Right Arrow onto the chart');
if (!named || named.x !== Number(points[0].x) || named.median === undefined || named.level !== undefined) {
  fail(`Right Arrow onto the chart: expected ${xLabel} ${points[0].x} on the median, the page said "${seen.text}"`);
}

// Up through the upper bounds, innermost band first, then past the top.
for (const width of levels) {
  seen = await press('ArrowUp', 'up');
  named = check(seen.text, 'Up Arrow');
  const level = (1 + width) / 2;
  if (!named || named.level === undefined || Math.abs(named.level - level) > 1e-6) {
    fail(`Up Arrow: expected the ${ordinal(level)} percentile, the page said "${seen.text}"`);
  }
}
expectText(await press('ArrowUp', 'past the top'), noMore, 'Up Arrow past the top');

// Down to the median again, through the lower bounds, then past the bottom.
for (let i = 0; i < levels.length; i++) {
  check((await press('ArrowDown', 'down')).text, 'Down Arrow');
}
seen = steps[steps.length - 1];
named = check(seen.text, 'Down Arrow to the median');
if (!named || named.median === undefined || named.level !== undefined) {
  fail(`Down Arrow back to the median: the page said "${seen.text}"`);
}
for (const width of levels) {
  seen = await press('ArrowDown', 'down');
  named = check(seen.text, 'Down Arrow');
  const level = (1 - width) / 2;
  if (!named || named.level === undefined || Math.abs(named.level - level) > 1e-6) {
    fail(`Down Arrow: expected the ${ordinal(level)} percentile, the page said "${seen.text}"`);
  }
}
expectText(await press('ArrowDown', 'past the bottom'), noMore, 'Down Arrow past the bottom');

// Right along every x on the lowest quantile, past the end, and back.
for (let i = 1; i < points.length; i++) {
  seen = await press('ArrowRight', 'right');
  named = check(seen.text, 'Right Arrow');
  if (!named || named.x !== Number(points[i].x)) {
    fail(`Right Arrow: expected ${xLabel} ${points[i].x}, the page said "${seen.text}"`);
  }
}
expectText(await press('ArrowRight', 'past the end'), noMore, 'Right Arrow past the end');
for (let i = points.length - 2; i >= 0; i--) {
  seen = await press('ArrowLeft', 'left');
  named = check(seen.text, 'Left Arrow');
  if (!named || named.x !== Number(points[i].x)) {
    fail(`Left Arrow: expected ${xLabel} ${points[i].x}, the page said "${seen.text}"`);
  }
}
const here = seen.text;

// Page Up and Page Down: the chart has one layer, so each says there is no
// other, and the point stays where it was.
for (const key of ['PageUp', 'PageDown']) {
  seen = await press(key, 'layer');
  if (layers.length === 1) {
    expectText(seen, /No additional layer/, key);
  } else if (!seen.text || seen.text === here) {
    fail(`${key}: nothing changed on a chart of ${layers.length} layers`);
  }
}
seen = await press('Space', 'replay');
if (layers.length === 1 && seen.text !== here) {
  fail(`Space after Page Up and Page Down: expected "${here}" again, the page said "${seen.text}"`);
}

// D: the description, and Escape back to the chart.
seen = await press('d', 'description');
if (!seen.dialog) {
  fail('D: no description dialog opened');
} else {
  console.log(`           description: ${seen.dialog.slice(0, 160)}...`);
  if (!/Percentile Band/i.test(seen.dialog)) {
    fail(`D: the description does not name the chart type: "${seen.dialog.slice(0, 160)}"`);
  }
}
seen = await press('Escape', 'close description');
if (seen.dialog) {
  fail('Escape: the description dialog stayed open');
}

// B: braille on, a move along it, and off.
seen = await press('b', 'braille');
expectText(seen, /Braille is on/, 'B');
if (!seen.braille || !/[⠀-⣿]/.test(seen.braille)) {
  fail(`B: the braille area is empty or holds no braille: "${seen.braille}"`);
}
if (!seen.active || !/braille/.test(seen.active)) {
  fail(`B: focus is on ${seen.active}, not the braille area`);
}
const caret = seen.caret;
seen = await press('ArrowRight', 'braille right');
named = check(seen.text, 'Right Arrow in braille');
if (!named || named.x !== Number(points[1].x)) {
  fail(`Right Arrow in braille: expected ${xLabel} ${points[1].x}, the page said "${seen.text}"`);
}
if (seen.caret === caret) {
  fail(`Right Arrow in braille: the braille caret stayed at ${caret}`);
}
seen = await press('b', 'braille off');
expectText(seen, /Braille is off/, 'B again');

// T: terse, off, verbose, with a move under each.
const modes = [];
for (const mode of ['terse', 'off', 'verbose']) {
  seen = await press('t', 'text mode');
  expectText(seen, new RegExp(`Text mode is ${mode}`), `T to ${mode}`);
  const moved = await press(modes.length % 2 === 0 ? 'ArrowRight' : 'ArrowLeft', `in ${mode}`);
  modes.push({ mode, text: moved.text });
  if (mode === 'verbose') {
    check(moved.text, 'a move in verbose text mode');
  }
}
const terse = modes.find(entry => entry.mode === 'terse');
if (!terse.text || /Text mode is/.test(terse.text)) {
  fail(`T: a move in terse mode said nothing new: "${terse.text}"`);
}
// With text off, a move says nothing of the point: the page keeps saying
// the mode. The move still happens, which the verbose move after it shows:
// Right in terse, Left with text off, Right in verbose lands where terse
// did.
const off = modes.find(entry => entry.mode === 'off');
if (off.text !== 'Text mode is off') {
  fail(`T: a move with text off said "${off.text}", not nothing`);
}
const verbose = modes.find(entry => entry.mode === 'verbose');
const terseX = number((terse.text.match(new RegExp(`^(${NUM}),`)) || [])[1] ?? 'NaN');
const verboseX = number((verbose.text.match(new RegExp(`${xLabel} is (${NUM})`)) || [])[1] ?? 'NaN');
if (!Number.isFinite(verboseX)) {
  fail(`T: a move back in verbose mode does not name the x: "${verbose.text}"`);
} else if (verboseX !== terseX) {
  fail(`T: Right in terse read ${xLabel} ${terseX}, then Left with text off and Right in verbose read ${verboseX}; the move with text off did not move`);
}

// S: sonification off and on.
expectText(await press('s', 'sound'), /Sound is off/, 'S');
expectText(await press('s', 'sound'), /Sound is on/, 'S again');

// R: review on, holding the point, and off.
const point = await press('Space', 'replay');
seen = await press('r', 'review');
expectText(seen, /Review is on/, 'R');
if (!seen.active || !/review/.test(seen.active)) {
  fail(`R: focus is on ${seen.active}, not the review field`);
}
if (!seen.review || seen.review !== point.text) {
  fail(`R: the review field holds "${seen.review}", the point reads "${point.text}"`);
} else {
  console.log(`           review field: ${seen.review}`);
}
expectText(await press('r', 'review off'), /Review is off/, 'R again');

await browser.close();

// A step that says nothing at all is a key that did nothing a reader can
// hear.
steps.forEach(step => {
  if (!step.text) {
    fail(`${step.key}: the page said nothing`);
  }
});
for (const error of errors) {
  fail(`page error: ${error}`);
}

if (failures.length > 0) {
  console.error(`\n${failures.length} problem(s) with the percentile band example:`);
  for (const failure of failures) {
    console.error(`  - ${failure}`);
  }
  process.exit(1);
}
console.log(`\npercentile band example: ${steps.length} key presses, every reading matches the drawing, D, B, T, S and R respond`);
