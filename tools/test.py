from pathlib import Path
import sys,json,datetime
ROOT=Path(__file__).resolve().parents[1]
# Standalone users may install lupa; this workstation already has an isolated copy.
runtime=ROOT.parents[1]/'tools/llm-p0-test-runtime'
if runtime.exists():sys.path.insert(0,str(runtime))
from lupa.lua54 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
def module(p):return lua.execute((ROOT/p).read_text('utf-8'))
cfg=module('Scripts/config.lua');values=cfg.load('missing',lua.eval('function()return nil end'),lua.eval('function()end'))
results,count=module('tests/core_spec.lua')(module('Scripts/core.lua'),values)
rows=[dict(name=r['name'],passed=r['passed'],error=r['error']) for r in results.values()]
menu,menu_count=module('tests/menu_config_spec.lua')(cfg,module('Scripts/core.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in menu.values());count+=menu_count
boundary,boundary_count=module('tests/bridge_spec.lua')(module('Scripts/core.lua'),module('Scripts/bridge.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in boundary.values());count+=boundary_count
pursuit,pursuit_count=module('tests/pursuit_spec.lua')(module('Scripts/pursuit.lua'),module('Scripts/core.lua'),module('Scripts/bridge.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in pursuit.values());count+=pursuit_count
native,native_count=module('tests/pursuit_native_spec.lua')(module('Scripts/pursuit_native.lua'),module('Scripts/pursuit.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in native.values());count+=native_count
validation,validation_count=module('tests/pursuit_validation_spec.lua')(module('tests/support/pursuit_validation.lua'),module('Scripts/core.lua'),module('Scripts/bridge.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in validation.values());count+=validation_count
window,window_count=module('tests/counter_window_spec.lua')(module('Scripts/counter_window.lua'),module('Scripts/core.lua'),module('Scripts/bridge.lua'),values,module('tests/support/counter_window_harness.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in window.values());count+=window_count
red,red_count=module('tests/red_spec.lua')(module('Scripts/core.lua'),module('Scripts/red.lua'),module('Scripts/bridge.lua'),values,module('Scripts/pursuit_protection.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in red.values());count+=red_count
ultimate,ultimate_count=module('tests/ultimate_choice_spec.lua')(module('Scripts/ultimate_choice.lua'),module('Scripts/core.lua'),module('Scripts/counter_window.lua'),module('Scripts/bridge.lua'),values,module('Scripts/blue.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in ultimate.values());count+=ultimate_count
blue,blue_count=module('tests/blue_spec.lua')(module('Scripts/blue.lua'),module('Scripts/core.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in blue.values());count+=blue_count
gold,gold_count=module('tests/gold_spec.lua')(module('Scripts/gold.lua'),module('Scripts/core.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in gold.values());count+=gold_count
counter,counter_count=module('tests/counter_native_spec.lua')(module('Scripts/counter_native.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in counter.values());count+=counter_count
momentum,momentum_count=module('tests/momentum_spec.lua')(module('Scripts/momentum.lua'),module('Scripts/core.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in momentum.values());count+=momentum_count
hud,hud_count=module('tests/hud_visibility_spec.lua')(module('Scripts/hud_visibility.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in hud.values());count+=hud_count
equipment,equipment_count=module('tests/hud_equipment_spec.lua')(module('Scripts/hud_equipment.lua'),module('Scripts/hud_visibility.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in equipment.values());count+=equipment_count
qte,qte_count=module('tests/pursuit_qte_spec.lua')(module('Scripts/pursuit_qte.lua'),module('Scripts/pursuit.lua'),module('Scripts/pursuit_cost.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in qte.values());count+=qte_count
qte_ui,qte_ui_count=module('tests/pursuit_qte_ui_spec.lua')(module('Scripts/pursuit_qte_ui.lua'),module('Scripts/ui_colors.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in qte_ui.values());count+=qte_ui_count
protection,protection_count=module('tests/pursuit_protection_spec.lua')(module('Scripts/pursuit_protection.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in protection.values());count+=protection_count
stance,stance_count=module('tests/stance_lock_spec.lua')(module('Scripts/stance_lock.lua'),module('Scripts/core.lua'),values)
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in stance.values());count+=stance_count
dodge,dodge_count=module('tests/elegant_dodge_spec.lua')(module('Scripts/elegant_dodge.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in dodge.values());count+=dodge_count
auto,auto_count=module('tests/stance_dodge_spec.lua')(module('Scripts/stance_dodge.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in auto.values());count+=auto_count
tuning,tuning_count=module('tests/dodge_tuning_spec.lua')(module('Scripts/dodge_tuning.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in tuning.values());count+=tuning_count
pose,pose_count=module('tests/dodge_pose_spec.lua')(module('Scripts/dodge_pose.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in pose.values());count+=pose_count
syntax=[]
cost,cost_count=module('tests/pursuit_cost_spec.lua')(module('Scripts/pursuit_cost.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in cost.values());count+=cost_count
resource,resource_count=module('tests/pursuit_resource_trace_spec.lua')(module('Scripts/pursuit_resource_trace.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in resource.values());count+=resource_count
entry,entry_count=module('tests/production_entry_spec.lua')((ROOT/'Scripts/main.lua').read_text('utf-8'),module('Scripts/logging.lua'),module('Scripts/ui_recovery.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in entry.values());count+=entry_count
logging,logging_count=module('tests/logging_spec.lua')(module('Scripts/logging.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in logging.values());count+=logging_count
recovery,recovery_count=module('tests/ui_recovery_spec.lua')(module('Scripts/ui_recovery.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in recovery.values());count+=recovery_count
ui_colors,ui_colors_count=module('tests/ui_colors_spec.lua')(module('Scripts/ui_colors.lua'),lua.execute('return assert(load(...))()', (ROOT/'Scripts/hud.lua').read_text('utf-8'),'@fixture/Scripts/hud.lua'),values,module('Scripts/hud_ink.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in ui_colors.values());count+=ui_colors_count
ink,ink_count=module('tests/hud_ink_spec.lua')(module('Scripts/hud_ink.lua'))
rows.extend(dict(name=r['name'],passed=r['passed'],error=r['error']) for r in ink.values());count+=ink_count
for p in (ROOT/'Scripts').glob('*.lua'):
    lua.execute('assert(load(...))',p.read_text('utf-8'));syntax.append(p.name)
for text in ['[]','null','{"x":1,"x":2}','{"gainPerfectGuard":1,}','{"gainPerfectGuard":true}','{"gainPerfectGuard":1e999}']:
    got=cfg.load('fixture',lua.eval('function(x)return function()return x end end')(text),lua.eval('function()end'))
    assert got['gainPerfectGuard']==25
out=dict(passed=all(r['passed'] for r in rows),scenarios=len(rows),assertions=count,config_checks=6,syntax=syntax,results=rows)
(ROOT/'artifacts').mkdir(exist_ok=True);(ROOT/'artifacts/core-test.json').write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n','utf-8')
print(json.dumps({k:v for k,v in out.items() if k!='results'},ensure_ascii=True))
for r in rows:
    if not r['passed']:print(json.dumps(r,ensure_ascii=True))
sys.exit(0 if out['passed'] else 1)
