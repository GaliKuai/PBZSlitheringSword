'use strict';
const fs=require('fs'),vm=require('vm'),assert=require('assert/strict'),path=require('path');
const source=fs.readFileSync(path.join(__dirname,'../ModMenu/PBZSlitheringSword/main.js'),'utf8');
let descriptor,removed,reminders=[]; const api={register(d){descriptor=d;return {ok:true};},unregister(id){removed=id;return true;},toast(text){reminders.push(text);}};
const context={PBZModsMenu:api,exports:{}};vm.runInNewContext(source,context);
assert.equal(descriptor.id,'PBZSlitheringSword');assert.equal(descriptor.store,'mods');
assert.equal(descriptor.file,'PBZSlitheringSword.txt');assert.match(descriptor.description,/重启/);
const settings=descriptor.settings.filter(s=>s.key);assert.equal(settings.length,24);
assert.equal(new Set(settings.map(s=>s.key)).size,24);
for(const s of settings){
    assert.match(s.help,/重启/);
    if(s.type==='number'){assert.equal(s.slider,false);assert(s.min<=s.default&&s.default<=s.max);assert(s.step>0);}
    else {assert.equal(s.type,'toggle');assert.equal(typeof s.default,'boolean');}
}
const defaults=Object.fromEntries(settings.map(s=>[s.key,s.default]));
assert.equal(defaults.passiveAttackSpeedBonus,20);assert.equal(defaults.executionRestorePercent,50);
assert.equal(defaults.counterTakenMultiplier,50);assert.equal(defaults.redShachiCostMultiplier,100);
assert.equal(defaults.blueHealthMultiplier,50);assert.equal(defaults.blueShachiMultiplier,50);
assert.equal(defaults.pursuitRange,8);assert.equal(defaults.stanceToggleEnabled,true);
assert(!settings.some(s=>/DodgeSpeed|ReturnSpeed/.test(s.key)));
descriptor.onChange();descriptor.onChange();assert.equal(reminders.length,1);assert.match(reminders[0],/重启游戏/);
context.exports.stop();assert.equal(removed,descriptor.id);
const queue={exports:{}};vm.runInNewContext(source,queue);assert.equal(queue.PBZModsMenu.length,1);
assert.throws(()=>vm.runInNewContext(source,{exports:{},PBZModsMenu:{register(){return {ok:false};}}}),/registration failed/);
console.log(JSON.stringify({passed:true,settings:24,groups:descriptor.settings.length-24,registration:true,queued:true,unregister:true,rejection:true}));
