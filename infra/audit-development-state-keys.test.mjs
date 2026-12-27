import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { auditStateKeys, stateKeyNames } from './audit-development-state-keys.mjs';

const configured = Object.fromEntries(stateKeyNames.map((name, index) => [name, `active-${index}.tfstate`]));

test('accepts candidates not referenced by any protected state key', () => {
  assert.doesNotThrow(() => auditStateKeys('["retired.tfstate"]', configured));
});

test('rejects a matching key without exposing its value', () => {
  assert.throws(() => auditStateKeys('["ACTIVE-3.TFSTATE"]', configured), (error) => {
    assert.match(error.message, /STATE_RECOVERY_STATE_KEY/);
    assert.doesNotMatch(error.message, /active-3/i);
    return true;
  });
});

test('rejects missing configuration and invalid candidate lists', () => {
  assert.throws(() => auditStateKeys('["retired.tfstate"]', { ...configured, IDENTITY_STATE_KEY: '' }),
    /IDENTITY_STATE_KEY/);
  for (const input of ['not json', '[]', '{}', '["invalid key"]', '[null]']) {
    assert.throws(() => auditStateKeys(input, configured));
  }
});

test('audits every protected key used by both Terraform workflows', () => {
  for (const workflow of ['plan', 'apply']) {
    const text = readFileSync(new URL(`../.github/workflows/terraform-development-${workflow}.yml`, import.meta.url), 'utf8');
    const expression = text.split('\n').find((line) => line.trimStart().startsWith('STATE_KEY:'));
    assert.ok(expression, `Missing ${workflow} state key expression`);
    const referenced = [...expression.matchAll(/secrets\.([A-Z_]+_STATE_KEY)/g)].map((match) => match[1]).sort();
    assert.deepEqual(referenced, [...stateKeyNames].sort());
  }
  const audit = readFileSync(new URL('../.github/workflows/audit-development-state-keys.yml', import.meta.url), 'utf8');
  for (const name of stateKeyNames) assert.match(audit, new RegExp(`${name}: \\$\\{\\{ secrets\\.${name} \\}\\}`));
  assert.match(audit, /environment: \[development-terraform-plan, development-terraform-apply\]/);
});
