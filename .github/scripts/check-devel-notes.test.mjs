import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('./check-devel-notes.mjs', import.meta.url));
const large = 'Version contains large components (0.6.1.9000)';
const recent = 'Days since last update: 3';
const incoming = '* checking CRAN incoming feasibility ... [10s/23s] NOTE';
const log = [
  "* this is package 'maidr' version '0.6.1.9000'",
  incoming, "Maintainer: 'A Maintainer'", '', large, '', recent,
  '* checking package namespace information ... OK',
  '* DONE', 'Status: 1 NOTE', '',
].join('\n');

function check(input, event = 'pull_request', version = '0.6.1.9000') {
  const env = { ...process.env, GITHUB_EVENT_NAME: event, DEVELOPMENT_VERSION: version };
  return spawnSync(process.execPath, [script], { input, env, encoding: 'utf8' }).status;
}

test('accept a clean log and only the expected release timing and version notes', () => {
  for (const input of [
    log, log.replaceAll('\n', '\r\n'), log.replace(recent, ''), log.replace(large, ''),
    log.replace(incoming, '').replace(large, '').replace(recent, '').replace('1 NOTE', 'OK'),
  ]) {
    assert.equal(check(input), 0);
  }
});

test('fail closed on other findings, malformed logs, release or manual runs', () => {
  for (const input of [
    log.replace(recent, recent + '\nAdditional issue'),
    log.replace(large, 'Version contains large components (0.6.1.9001)'),
    log.replace(recent, 'Days since last update: 7'),
    log.replace(incoming, '* checking dependencies ... NOTE'),
    log.replace('* DONE', '* checking documentation ... NOTE\n* DONE'),
    log.replace('Status: 1 NOTE', 'Status: 1 WARNING'),
    log.replace('* DONE', ''), '',
  ]) {
    assert.equal(check(input), 1);
  }
  assert.equal(check(log, 'workflow_dispatch'), 1);
  assert.equal(check(log, 'pull_request', '0.6.1'), 1);
});
