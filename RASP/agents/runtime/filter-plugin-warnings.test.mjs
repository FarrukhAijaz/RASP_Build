import assert from 'node:assert/strict';
import test from 'node:test';
import { Readable } from 'node:stream';
import { filterPluginWarnings, PluginWarningFilter } from './filter-plugin-warnings.mjs';

const warning = type => `Warning: Failed to register requirement link type "${type}".\nError message: Unable to resolve the name 'linktypes.${type}'.\n`;
const first = warning('intland_codebeamer_rmi');
const second = warning('codebeamer_rmi');

async function stream(chunks) {
  const output = Readable.from(chunks).pipe(new PluginWarningFilter());
  let result = '';
  for await (const chunk of output) result += chunk.toString();
  return result;
}

test('only complete allowlisted plugin blocks are removed', () => {
  assert.equal(filterPluginWarnings(first + second), '');
  assert.equal(filterPluginWarnings(`[\b${first.trimEnd()}]\b \n`), '');
  assert.equal(filterPluginWarnings(first.replaceAll('\n', '\r\n')), '');
  assert.equal(filterPluginWarnings(first.trimEnd()), '');
});

test('model warnings, Codebeamer link failures and real errors remain exact', () => {
  const model = 'Warning: Model codebeamer_input has an unmapped port.\nError: Required link codebeamer_rmi is broken.\n';
  assert.equal(filterPluginWarnings(first + model + second), model);
  assert.equal(filterPluginWarnings(model), model);
});

test('unrecognized or mismatched diagnostics remain visible', () => {
  const mismatch = first.replace('linktypes.intland_codebeamer_rmi', 'linktypes.codebeamer_rmi');
  const other = warning('model_links');
  const error = first.replace('Unable to resolve the name', 'Model initialization failed for');
  assert.equal(filterPluginWarnings(mismatch + other + error), mismatch + other + error);
  assert.equal(filterPluginWarnings(first.split('\n')[0]), first.split('\n')[0]);
});

test('streaming preserves mixed text at every chunk boundary', async () => {
  const text = 'RASP_STAGE_ENTER\n' + first + 'Warning: Model timing is invalid.\n' + second + 'RASP_STAGE_EXIT\n';
  const expected = filterPluginWarnings(text);
  for (let boundary = 0; boundary <= text.length; boundary++) {
    assert.equal(await stream([Buffer.from(text.slice(0, boundary)), Buffer.from(text.slice(boundary))]), expected);
  }
});

test('streaming preserves unmatched blocks, consecutive titles and EOF', async () => {
  const text = first.split('\n')[0] + '\n' + second + 'Error: compilation failed';
  assert.equal(await stream([text]), filterPluginWarnings(text));
  assert.equal(await stream([first.trimEnd()]), '');
  assert.equal(await stream([first.split('\n')[0]]), first.split('\n')[0]);
});

test('long unrelated lines are bounded and UTF-8 remains intact', async () => {
  const text = 'x'.repeat(70000) + ' — model warning\n' + first + 'end';
  const bytes = Buffer.from(text);
  assert.equal(await stream([bytes.subarray(0, 65537), bytes.subarray(65537, 70003), bytes.subarray(70003)]), filterPluginWarnings(text));
});
