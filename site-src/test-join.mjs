// Checks the join page's reading of an invite link (site/join.js) against the shared test vectors
// (spec/test-vectors.txt, kind: group-name): the page has to show a group's name exactly as the apps do.
// Run from the repository root:   node site-src/test-join.mjs
// It loads join.js as the browser would, with a stand-in page, and needs nothing but Node.
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

// A stand-in for the page: the few elements join.js touches, and its address.
function page(hash) {
  const els = {};
  const el = (id) => (els[id] ??= { id, hidden: false, textContent: '', href: '', addEventListener() {} });
  const ready = [];
  const ctx = {
    TextEncoder, decodeURIComponent, String, Array, navigator: {},
    location: { hash, href: 'https://darkproof.app/join' + hash },
    document: { title: '', getElementById: el, addEventListener: (what, fn) => { if (what === 'DOMContentLoaded') ready.push(fn); } },
    window: { addEventListener() {} },
  };
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(path.join(REPO, 'site/join.js'), 'utf8'), ctx);
  ready.forEach((fn) => fn());
  return { ctx, els, title: () => ctx.document.title };
}

let bad = 0, n = 0;
const want = (name, got, exp) => {
  n++;
  const ok = got === exp;
  if (!ok) bad++;
  console.log((ok ? 'ok    ' : 'FAIL  ') + name + (ok ? '' : `\n        got      ${JSON.stringify(got)}\n        expected ${JSON.stringify(exp)}`));
};
const hex = (s) => Buffer.from(s, 'utf8').toString('hex');
const pct = (h) => h.replace(/../g, '%$&').toUpperCase();

// The vectors: blocks of "key: value" lines, a comment line above each says what it is.
const blocks = fs.readFileSync(path.join(REPO, 'spec/test-vectors.txt'), 'utf8').split(/\n\s*\n/);
const vectors = [];
for (const b of blocks) {
  const lines = b.split('\n');
  if (!lines.some((l) => l.trim() === 'kind: group-name')) continue;
  const v = { note: (lines.filter((l) => l.startsWith('#')).pop() || '').replace(/^#\s*/, '') };
  for (const l of lines) { const m = /^(\w+):\s*(.*)$/.exec(l); if (m) v[m[1]] = m[2].trim(); }
  vectors.push(v);
}
const CODE = 'ABCD-EFGH-JKLM-NPQR';
const PIN = '0123456789abcdef0123456789abcdef';

console.log(`--- the ${vectors.length} group-name vectors: the name as the page shows it`);
const base = page('');
for (const v of vectors) {
  const name = Buffer.from(v.name_hex ?? '', 'hex').toString('utf8');
  want(`cleanName: ${v.note}`, hex(base.ctx.cleanName(name)), v.shown_hex ?? '');
}
console.log('--- the same names through a whole link: the heading, and the name the app is handed');
for (const v of vectors) {
  const shown = Buffer.from(v.shown_hex ?? '', 'hex').toString('utf8');
  const p = page(`#name=${pct(v.name_hex ?? '')}&code=${CODE}`);
  want(`heading: ${v.note}`, p.els.title.textContent, `Join “${shown}”`);
  const handed = /[?&]name=([^&]*)/.exec(p.els.open.href)?.[1] ?? '';
  want(`handed on: ${v.note}`, hex(decodeURIComponent(handed)), v.shown_hex ?? '');
}

console.log('--- the code and the admins a link names');
const facts = (hash) => { const p = page(hash); return p.els.ok.hidden ? 'not an invite' : `${p.els.code.textContent} | ${p.els.admins.textContent} | ${p.els.open.href}`; };
const none = 'This link names no admins. Anyone who has the code could pose as the group.';
want('no admins item', facts(`#name=Family&code=${CODE}`), `${CODE} | ${none} | darkproof://join?name=Family&code=${CODE}`);
want('one admin', facts(`#name=Family&code=${CODE}&admins=${PIN}`), `${CODE} | This link names 1 admin. Only they can let you in. | darkproof://join?name=Family&code=${CODE}&admins=${PIN}`);
want('three admins', facts(`#name=Family&code=${CODE}&admins=${PIN.repeat(3)}`), `${CODE} | This link names 3 admins. Only they can let you in. | darkproof://join?name=Family&code=${CODE}&admins=${PIN.repeat(3)}`);
want('five admins, the most a link names', facts(`#name=Family&code=${CODE}&admins=${PIN.repeat(5)}`).split(' | ')[1], 'This link names 5 admins. Only they can let you in.');
for (const [what, admins] of Object.entries({
  'six admins: names nobody, as in the apps': PIN.repeat(6), 'half an admin': PIN.slice(0, 16), 'one and a half': PIN + PIN.slice(0, 16),
  'capital hex digits': PIN.toUpperCase(), 'not hex': 'g'.repeat(32), 'an empty item': '', 'markup': '%3Cb%3E' + PIN,
})) want(`admins item, ${what}`, facts(`#name=Family&code=${CODE}&admins=${admins}`), `${CODE} | ${none} | darkproof://join?name=Family&code=${CODE}`);
want('the first admins item counts', facts(`#name=Family&code=${CODE}&admins=${PIN}&admins=${PIN.repeat(2)}`).split(' | ')[1], 'This link names 1 admin. Only they can let you in.');

console.log('--- what is not an invite, and what a name can not do');
want('a code of 7 characters', facts('#name=Family&code=ABCD-EF'), 'not an invite');
want('a code of 8 characters', facts('#name=Family&code=ABCD-EFG').split(' | ')[0], 'ABCD-EFG');
want('a code of 200 characters', facts('#name=Family&code=' + 'A'.repeat(200)).split(' | ')[0], 'A'.repeat(200));
want('a code of 201 characters', facts('#name=Family&code=' + 'A'.repeat(201)), 'not an invite');
want('no code', facts('#name=Family'), 'not an invite');
want('nothing', facts(''), 'not an invite');
const p1 = page(`#name=%3Cimg%20src%3Dx%20onerror%3Dalert(1)%3E&code=${CODE}`);
want('markup in a name stays text, and is cut to 24', p1.els.title.textContent, 'Join “<img src=x onerror=alert”');
want('no name: "Group"', page(`#code=${CODE}`).els.title.textContent, 'Join “Group”');
want('a name of nothing but characters that draw nothing: "Group"', page(`#name=%E2%80%8B%E2%80%AE%EF%BB%BF&code=${CODE}`).els.title.textContent, 'Join “Group”');
want("the page's title carries the cleaned name", page(`#name=%E2%80%AEFam%E2%80%8Bily&code=${CODE}`).title(), 'Join Family on DarkProof');
const long = page(`#name=${encodeURIComponent('A'.repeat(23) + '😀' + 'B')}&code=${CODE}`);
want('a name cut at 24 never ends in half a character', hex(long.els.title.textContent), hex('Join “' + 'A'.repeat(23) + '”'));

console.log(bad ? `RESULT: ${bad} of ${n} FAILED` : `RESULT: all ${n} as expected`);
process.exit(bad ? 1 : 0);
