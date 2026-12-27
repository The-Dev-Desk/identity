import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

test('external SQL cannot destroy the existing server or retain a database on another server', { skip: !process.env.TERRAFORM_TEST_BINARY }, () => {
  const cwd = path.join(path.dirname(fileURLToPath(import.meta.url)), 'terraform');
  const binary = process.env.TERRAFORM_TEST_BINARY;
  const directory = 'tests/fixtures/sql_transition';
  const run = (...args) => spawnSync(binary, args, { cwd, encoding: 'utf8' });
  const init = run('init', '-backend=false', '-input=false', '-lockfile=readonly', '-no-color', `-test-directory=${directory}`);
  assert.equal(init.status, 0, init.stderr || init.stdout);
  const result = run('test', '-no-color', `-test-directory=${directory}`);
  const output = result.stdout + result.stderr;
  assert.equal(result.status, 1, output);
  assert.match(output, /external_server_must_not_destroy_managed_server"\.\.\. fail/);
  assert.match(output, /external_server_must_not_replace_managed_database"\.\.\. fail/);
  assert.match(output, /azurerm_mssql_server\.database\[0\].*lifecycle\.prevent_destroy/s);
  assert.match(output, /managed database ID differs from the configured Identity database/i);
});
