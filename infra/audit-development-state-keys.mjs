import { pathToFileURL } from 'node:url';

export const stateKeyNames = [
  'STATE_BACKEND_GROUP_STATE_KEY',
  'STATE_BACKEND_STATE_KEY',
  'STATE_RECOVERY_GROUP_STATE_KEY',
  'STATE_RECOVERY_STATE_KEY',
  'FOUNDATION_STATE_KEY',
  'ACCOUNTS_STATE_KEY',
  'IDENTITY_STATE_KEY',
  'BILLING_STATE_KEY',
];

export function auditStateKeys(candidateJson, environment) {
  let candidates;
  try {
    candidates = JSON.parse(candidateJson);
  } catch {
    throw new Error('Candidate state keys must be a JSON array.');
  }
  if (!Array.isArray(candidates) || candidates.length === 0 || candidates.length > 100 ||
      candidates.some((key) => typeof key !== 'string' || key.length > 1024 ||
        !/^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(key))) {
    throw new Error('Candidate state keys must be a nonempty array of valid state key names.');
  }
  const keys = new Set(candidates.map((key) => key.toLowerCase()));
  const missing = stateKeyNames.filter((name) => !environment[name]?.trim());
  if (missing.length) {
    throw new Error(`Protected state key settings are missing: ${missing.join(', ')}.`);
  }
  const conflicts = stateKeyNames.filter((name) => keys.has(environment[name].toLowerCase()));
  if (conflicts.length) {
    throw new Error(`Candidate state keys are referenced by protected settings: ${conflicts.join(', ')}.`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    auditStateKeys(process.env.CANDIDATE_STATE_KEYS, process.env);
    console.log('No protected state key settings reference the candidates.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
