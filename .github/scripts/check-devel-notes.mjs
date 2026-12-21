// A development PR may carry the .9000 version required by CRAN-RELEASE.md
// even during CRAN's first week after publication. Inspect the complete
// incoming section, since unrelated findings can share that single NOTE.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const version = process.env.DEVELOPMENT_VERSION;
assert.equal(process.env.GITHUB_EVENT_NAME, 'pull_request');
assert.match(version, /^\d+\.\d+\.\d+\.9000$/);

const lines = readFileSync(0, 'utf8').split(/\r?\n/).filter(line => line.trim());
const statuses = lines.filter(line => line.startsWith('Status:'));
const findings = lines.filter(line => /^\* .* (ERROR|WARNING|NOTE)$/.test(line));
assert.equal(lines.at(-2), '* DONE', 'Incomplete R CMD check log');
assert.deepEqual(statuses, [lines.at(-1)]);
assert.ok(lines.some(line =>
  line.replace(/[‘’]/g, "'") === "* this is package 'maidr' version '" + version + "'"
), 'Unexpected package version in the check log');

if (lines.at(-1) === 'Status: OK') {
  assert.deepEqual(findings, []);
} else {
  assert.equal(lines.at(-1), 'Status: 1 NOTE');
  assert.equal(findings.length, 1);
  assert.match(findings[0], /^\* checking CRAN incoming feasibility \.\.\. (?:\[[\d.s/m]+\] )?NOTE$/);
  const start = lines.indexOf(findings[0]);
  const end = lines.findIndex((line, i) => i > start && line.startsWith('* '));
  assert.match(lines[end], /^\* checking package namespace information \.\.\. /);
  assert.match(lines[start + 1], /^Maintainer: ['‘].+['’]$/);

  const notes = lines.slice(start + 2, end);
  const large = 'Version contains large components (' + version + ')';
  const days = /^Days since last update: [0-6]$/;
  assert.ok(notes.length > 0, 'Missing incoming NOTE details');
  assert.ok(notes.filter(line => line === large).length <= 1);
  assert.ok(notes.filter(line => days.test(line)).length <= 1);
  for (const note of notes) {
    assert.ok(note === large || days.test(note), 'Unexpected CRAN finding: ' + note);
    console.log('Development PR only: ' + note);
  }
}
