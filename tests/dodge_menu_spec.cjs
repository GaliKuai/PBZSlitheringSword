const fs = require('fs');
const vm = require('vm');
const assert = require('assert/strict');
const source = fs.readFileSync(process.argv[2], 'utf8');
let description, removed;
const scope = { exports: {}, globalThis: { PBZModsMenu: {
  register(value) { description = value; return { ok: true }; },
  unregister(id) { removed = id; }
} } };
vm.runInNewContext(source, scope);
assert.equal(scope.exports.ready, true);
assert.equal(description.id, 'PBZSlitheringDodge');
assert.equal(description.store, 'mods');
assert.equal(description.file, 'PBZSlitheringDodge.txt');
assert.equal(description.settings.length, 2);
assert.deepEqual(Array.from(description.settings, s => s.key), ['DodgeSpeed', 'ReturnSpeed']);
for (const s of description.settings) {
  assert.equal(s.type, 'number'); assert.equal(s.min, 50); assert.equal(s.max, 200);
  assert.equal(s.step, 5); assert.equal(s.default, 100); assert.equal(s.slider, true);
  assert.equal(s.suffix, '%');
}
scope.exports.stop(); assert.equal(removed, 'PBZSlitheringDodge'); assert.equal(scope.exports.ready, false);
assert.throws(() => vm.runInNewContext(source, { exports: {}, globalThis: {} }), /Mods Menu/);
assert.throws(() => vm.runInNewContext(source, { exports: {}, globalThis: { PBZModsMenu: { register: () => ({ ok: false, issues: ['bad'] }) } } }), /bad/);
console.log(JSON.stringify({ passed: true, settings: 2, registration: true, unregister: true, missing_framework: true, rejected_registration: true }));
