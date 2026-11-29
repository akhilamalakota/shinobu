// Checks that the moving field (site/field.js) starts from today's still picture: with no drift and no pointer,
// every cell has to get the same character as in site-src/make-backdrop.py, which draws backdrop-wide.svg.
// Run from the repository root:   node site-src/test-field.mjs      (needs python3 for the other half)
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const field = createRequire(import.meta.url)(path.join(REPO, 'site/field.js'));
const mine = field.still();
const py = `
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("mb", sys.argv[1]); mb = importlib.util.module_from_spec(spec); spec.loader.exec_module(mb)
print(json.dumps(mb.cells(mb.WIDE_COLS, mb.WIDE_ROWS, 7, mb.wide_value)))
`;
const theirs = JSON.parse(execFileSync('python3', ['-I', '-c', py, path.join(REPO, 'site-src/make-backdrop.py')], { maxBuffer: 1 << 26 }).toString());
let differ = 0, filled = 0;
for (let i = 0; i < theirs.length; i++) { if (theirs[i]) filled++; if (theirs[i] !== mine[i]) differ++; }
console.log(`${theirs.length} cells (${field.cols} x ${field.rows}), ${filled} with a character in the still picture`);
console.log(differ ? `FAIL: ${differ} cells differ` : 'ok: the moving field starts from the same character in every cell');
process.exit(differ ? 1 : 0);
