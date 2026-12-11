"""Exercise the actual installer in isolated fake Steam folders; never launch a game.

The Mod Menu success fixture is synthetic, not an upstream binary compatibility
test. Only its fixture-local pinned hash changes; the production lock stays official.
"""
from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import argparse,hashlib,json,os,re,shutil,subprocess,traceback
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--mod-archive',type=Path,required=True)
p.add_argument('--loader-archive',type=Path,required=True)
p.add_argument('--output',type=Path,required=True)
p.add_argument('--powershell',default='powershell.exe')
p.add_argument('--repo',type=Path,default=Path(__file__).resolve().parents[1])
a=p.parse_args();repo=a.repo.resolve();out=a.output.resolve();out.mkdir(parents=True,exist_ok=False)
schema=json.loads((repo/'ModMenu/install-schema.json').read_text('utf-8'))
dep=json.loads((repo/'dependencies/mod-menu.json').read_text('utf-8'));name=schema['id']
exe=b'Test data only. Do not execute.'
sha=lambda b:hashlib.sha256(b).hexdigest()
steam_rel='platform/steam';plugin_rel=f'ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/{name}/main.js'
settings_rel=f'ProjectPBZ/Content/Paks/~mods/{name}.txt'
helper_rel='ue4ss/Mods/shared/UEHelpers/UEHelpers.lua'
source=(repo/'install.ps1').read_text('utf-8-sig')
assert re.search(r"\$modHash = '([0-9a-f]+)'",source)[1]==sha(a.mod_archive.read_bytes())
with ZipFile(a.mod_archive)as z:mod_files={n:z.read(n)for n in z.namelist()if n.startswith(f'{steam_rel}/ue4ss/Mods/{name}/')and not n.endswith('/')}
with ZipFile(a.loader_archive)as z:loader={n:z.read(n)for n in ['dwmapi.dll','ue4ss/UE4SS.dll',helper_rel]}
fixture_files={n:(b'var PBZ_MM_VERSION = "1.5.0";\n'if n.endswith('/Mods/PBZModsMenu/main.js')else b'Fixture only. Not executable.')for n in dep['requiredFiles']}
fixture_files['PBZModsMenu-LICENSE.txt']=b'Synthetic test archive, not upstream software.'
menu_zip=out/'fixture-menu.zip'
with ZipFile(menu_zip,'w',ZIP_DEFLATED)as z:
    for n,b in fixture_files.items():z.writestr(n,b)
rows=[]
def check(ok,message):
    if not ok:raise AssertionError(message)
def put(path,b):path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(b)
def make(label,framework=False,existing=False):
    base=out/label;game=base/'game';install=base/'installer'
    put(game/steam_rel/'PBZ.exe',exe)
    install.mkdir(parents=True)
    for folder in ['dependencies','tools','ModMenu']:
        shutil.copytree(repo/folder,install/folder)
    lock=dict(dep);lock['sha256']=sha(menu_zip.read_bytes())
    (install/'dependencies/mod-menu.json').write_text(json.dumps(lock),encoding='utf-8')
    text=source.replace(re.search(r"\$knownGameHash = '[0-9a-f]+'",source)[0],f"$knownGameHash = '{sha(exe)}'")
    seam="function Get-BlockingProcesses($Exe,$ModDir) { if(-not $Exe.StartsWith('"+str(game).replace("'","''")+"')) { throw 'FIXTURE_SCOPE' };return @() }\n"
    text=text.replace('$lock = $null',seam+'$lock = $null',1)
    (install/'install.ps1').write_text(text,encoding='utf-8-sig')
    if framework:
        for n,b in fixture_files.items():put(game/n,b)
    if existing:
        for n,b in loader.items():put(game/steam_rel/n,b)
    return base,game,install
def run(t,mode='Install',archive=True,fail=None,mod_archive=None):
    base,game,install=t
    ps=install/'install.ps1';text=ps.read_text('utf-8-sig')
    if fail:
        marker='        Commit-ModMenu $menuContext $GameRoot $record'
        if fail=='before-menu':text=text.replace(marker,"        throw 'FIXTURE_FAIL'\n"+marker)
        elif fail=='after-menu':text=text.replace(marker,marker+"\n        throw 'FIXTURE_FAIL'")
        elif fail=='during-menu':
            helper=install/'tools/install_mod_menu.ps1';body=helper.read_text('utf-8-sig')
            body=body.replace('[IO.File]::Move($write.source, $write.target)',"if ($write.relative -eq '"+plugin_rel+"') { throw 'FIXTURE_FAIL' }; [IO.File]::Move($write.source, $write.target)")
            helper.write_text(body,encoding='utf-8-sig')
        ps.write_text(text,encoding='utf-8-sig')
    cmd=[a.powershell,'-NoProfile','-File',str(ps),'-Mode',mode,'-GameRoot',str(game),'-ArchivePath',str((mod_archive or a.mod_archive).resolve()),'-LoaderArchivePath',str(a.loader_archive.resolve())]
    if archive:cmd+=['-ModMenuArchivePath',str(menu_zip)]
    env=dict(os.environ);env.pop('NEXUS_MODS_API_KEY',None)
    if Path(a.powershell).name.lower()in('powershell','powershell.exe'):
        env['PSModulePath']=str(Path(shutil.which(a.powershell)or a.powershell).parent/'Modules')
    r=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,encoding='utf-8',errors='replace',timeout=90,env=env)
    suffix=f'{mode}-{len(list(base.glob("*-stdout.txt")))}'
    (base/(suffix+'-stdout.txt')).write_text(r.stdout,encoding='utf-8');(base/(suffix+'-stderr.txt')).write_text(r.stderr,encoding='utf-8')
    text=r.stdout+r.stderr;data=None
    if r.returncode==0:
        m=re.search(r'(?m)^\{',r.stdout);check(m is not None,text);data=json.loads(r.stdout[m.start():])
    return r.returncode,data,text
def active(game):return {str(p.relative_to(game)):p.read_bytes()for p in game.rglob('*')if p.is_file()and not any(x.startswith('.')for x in p.relative_to(game).parts)}
def test(label,fn):
    try:fn();rows.append(dict(name=label,passed=True));print('PASS',label,flush=True)
    except Exception as e:rows.append(dict(name=label,passed=False,error=str(e)));traceback.print_exc()
def fresh():
    t=make('fresh-中文路径');base,game,_=t
    code,data,msg=run(t);check(code==0,msg)
    check(data['modMenuInstalled'] is True,'dependency not reported');check(data['restartRequired'] is True,'restart warning absent')
    check(data['filesVerified']==len(mod_files),'runtime count differs')
    check((game/steam_rel/helper_rel).read_bytes()==loader[helper_rel],'UEHelpers absent')
    check((game/plugin_rel).is_file(),'own plugin absent');check((game/settings_rel).is_file(),'text absent')
    for asset in schema['externalFiles']:
        check(sha((game/asset['relative']).read_bytes())==asset['sha256'],'animation bytes differ')
    for n,b in fixture_files.items():check((game/n).read_bytes()==b,'framework bytes differ '+n)
    code,data,msg=run(t,'Diagnose');check(code==0,msg);check(data['modMenu']['supported'],'diagnosis misses menu')
    check(len(data['animations'])==3 and all(x['matchesRelease']for x in data['animations']),'diagnosis misses animation verification')
    put(game/steam_rel/'ue4ss/UE4SS.log',b'[PBZSlitheringSword] 1.0.1 loaded\n')
    code,data,msg=run(t,'Diagnose');check(code==0 and data.get('recentModStartup')is True,'startup marker not recognized: '+msg)
    code,data,msg=run(t,'Rollback');check(code==0,msg)
    check(not(game/steam_rel/f'ue4ss/Mods/{name}').exists(),'runtime still active')
    check(not(game/plugin_rel).exists(),'own plugin still active after rollback')
    check(not any((game/x['relative']).exists()for x in schema['externalFiles']),'animation retained after first-install rollback')
    check((game/settings_rel).is_file(),'rollback deleted user settings')
    check((game/dep['requiredFiles'][0]).is_file(),'rollback deleted shared framework')
def preserve():
    t=make('preserve',framework=True,existing=True);_,game,_=t
    config=b'{"'+schema['fields'][0]['key'].encode()+b'":1.23,"extra":{"one":1},"other":{"one":2}}\r\n'
    mod=game/steam_rel/f'ue4ss/Mods/{name}';put(mod/'config.json',config);put(mod/'Scripts/main.lua',b'previous runtime')
    put(game/plugin_rel,b'previous own plugin')
    for asset in schema['externalFiles']:put(game/asset['relative'],b'previous animation '+asset['relative'].encode())
    put(game/'ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/OtherPlugin/main.js',b'other plugin')
    custom=b';keep comment\nunknown=42\n'+schema['fields'][0]['key'].encode()+b'=111\n'
    put(game/settings_rel,custom)
    put(game/steam_rel/helper_rel,b'custom shared helper')
    before=active(game);code,data,msg=run(t,archive=False);check(code==0,msg)
    check(data['modMenuInstalled'] is False,'existing framework replaced')
    check((mod/'config.json').read_bytes()==config,'JSON bytes changed')
    check((game/settings_rel).read_bytes()==custom,'player text changed')
    for n,b in before.items():
        if n in [str(Path(steam_rel)/f'ue4ss/Mods/{name}/Scripts/main.lua'),str(Path(plugin_rel))]+[str(Path(x['relative']))for x in schema['externalFiles']]:continue
        check((game/n).read_bytes()==b,'unrelated file changed '+n)
    code,data,msg=run(t,'Rollback',archive=False);check(code==0,msg)
    check((game/plugin_rel).read_bytes()==b'previous own plugin','previous plugin not restored')
    check((mod/'Scripts/main.lua').read_bytes()==b'previous runtime','previous runtime not restored')
    for asset in schema['externalFiles']:check((game/asset['relative']).read_bytes()==b'previous animation '+asset['relative'].encode(),'old animation not restored')
def migrate():
    t=make('migrate',framework=True,existing=True);_,game,_=t;mod=game/steam_rel/f'ue4ss/Mods/{name}'
    values={f['key']:f['default']for f in schema['fields']}
    if name=='PBZSlitheringSword':values.update(guardDamageMultiplier=.25,manualRefund=.75,rebirthAllowWeaponSwitch=True,manualCostMode='percent',rebirthMusicTrack='chihei_juebie')
    else:values.update(counterTakenMultiplier=.25,executionRestorePercent=25,stanceToggleEnabled=False,pursuitRange=987)
    values.update(extra={'one':1},other={'one':2})
    raw=json.dumps(values,ensure_ascii=False).encode();put(mod/'config.json',raw)
    code,_,msg=run(t,archive=False);check(code==0,msg)
    check((mod/'config.json').read_bytes()==raw,'migration altered source JSON')
    text=dict(line.split('=',1)for line in(game/settings_rel).read_text('utf-8').splitlines()if line and not line.startswith(';'))
    for f in schema['fields']:
        v=values[f['key']]
        if f['type']=='boolean':expected='On'if (not v if f['invert']else v)else'Off';check(text[f['key']]==expected,'toggle migration '+f['key'])
        elif f['type']=='enum':check(text[f['key']]==v,'enum migration '+f['key'])
        else:check(abs(float(text[f['key']])-(v*f['scale']+f['offset']))<1e-8,'units migration '+f['key'])
def failure(where):
    t=make('failure-'+where,framework=where=='before-menu',existing=True);_,game,_=t
    mod=game/steam_rel/f'ue4ss/Mods/{name}';put(mod/'Scripts/main.lua',b'old');put(mod/'config.json',b'{}')
    if where in ('before-menu','during-menu'):put(game/plugin_rel,b'old plugin')
    before=active(game);code,_,msg=run(t,fail=where);check(code!=0 and 'FIXTURE_FAIL'in msg,msg)
    check(active(game)==before,'failure did not restore all active bytes')
def denied(kind):
    t=make('reject-'+kind,existing=True);_,game,install=t
    if kind=='partial':put(game/'platform/steam/hid.dll',b'unknown tool')
    elif kind=='old':
        for n,b in fixture_files.items():put(game/n,b.replace(b'1.5.0',b'0.5.0'))
    elif kind=='hash':
        lock=dict(dep);(install/'dependencies/mod-menu.json').write_text(json.dumps(lock),encoding='utf-8')
    elif kind in ('duplicate','trailing','comment','array','unicode-duplicate'):
        samples={'duplicate':'{"x":1,"x":2}','trailing':'{"x":1,}','comment':'{"x":/*no*/1}','array':'[]','unicode-duplicate':'{"x":1,"\\u0078":2}'}
        for n,b in fixture_files.items():put(game/n,b)
        put(game/steam_rel/f'ue4ss/Mods/{name}/config.json',samples[kind].encode())
    before=active(game);code,_,msg=run(t,archive=kind!='missing')
    code_name={'partial':'MODMENU_CONFLICT','old':'MODMENU_CONFLICT','hash':'MODMENU_SHA256','missing':'MODMENU_REQUIRED'}.get(kind,'MODMENU_CONFIG')
    check(code!=0 and code_name in msg,msg);check(active(game)==before,'reject mutated active files')
def repair():
    t=make('repair-UEHelpers',framework=True,existing=True);_,game,_=t
    (game/steam_rel/helper_rel).unlink()
    if name=='PBZP2Routes':(game/steam_rel/helper_rel).parent.rmdir()
    code,data,msg=run(t,archive=False);check(code==0,msg);check((game/steam_rel/helper_rel).read_bytes()==loader[helper_rel],'helper repair failed')
def repeated():
    t=make('reinstall');_,game,_=t
    code,_,msg=run(t);check(code==0,msg)
    text=(game/settings_rel).read_bytes()+b';player comment\n';(game/settings_rel).write_bytes(text)
    code,_,msg=run(t,archive=False);check(code==0,msg);check((game/settings_rel).read_bytes()==text,'reinstall reset text')
    code,_,msg=run(t,'Rollback',archive=False);check(code==0,msg);check((game/plugin_rel).is_file(),'upgrade rollback removed prior plugin')
def cache():
    t=make('cache');_,game,install=t
    put(install/'.cache/PBZModsMenu-1.5.0.zip',menu_zip.read_bytes())
    code,data,msg=run(t,archive=False);check(code==0,msg);check(data['modMenuInstalled']is True,'cache prerequisite not installed')

def bad_animation():
    t=make('reject-animation',framework=True,existing=True);base,game,install=t
    altered=base/'bad-animation.zip';badname=schema['externalFiles'][0]['relative']
    with ZipFile(a.mod_archive)as source,ZipFile(altered,'w',ZIP_DEFLATED)as target:
        for n in source.namelist():target.writestr(n,b'corrupt animation'if n==badname else source.read(n))
    ps=install/'install.ps1';text=ps.read_text('utf-8-sig');text=re.sub(r"(?m)^\$modHash = '[0-9a-f]{64}'$",f"$modHash = '{sha(altered.read_bytes())}'",text);ps.write_text(text,encoding='utf-8-sig')
    before=active(game);code,_,msg=run(t,mod_archive=altered)
    check(code!=0 and 'ANIMATION_HASH'in msg,msg);check(active(game)==before,'bad animation mutated game')

def changed_animation():
    t=make('rollback-changed-animation',framework=True,existing=True);_,game,_=t
    code,_,msg=run(t,archive=False);check(code==0,msg)
    put(game/schema['externalFiles'][1]['relative'],b'external change; preserve')
    before=active(game);code,_,msg=run(t,'Rollback',archive=False)
    check(code!=0 and 'MODMENU_ROLLBACK_CONFLICT'in msg,msg);check(active(game)==before,'conflict rollback partially mutated owned files')

test('corrupt animation rejected before writes',bad_animation)
test('externally changed animation blocks rollback atomically',changed_animation)
for label,fn in [('fresh dependency / Diagnose / rollback',fresh),('preserve JSON/text/framework/plugins/helper',preserve),('migrate all units/toggles/enums',migrate),('failure before menu',lambda:failure('before-menu')),('failure during menu',lambda:failure('during-menu')),('failure after menu',lambda:failure('after-menu')),('repair UEHelpers',repair),('repeat install and upgrade rollback',repeated),('auto install cached dependency',cache)]:test(label,fn)
for kind in ['missing','partial','old','hash','duplicate','unicode-duplicate','trailing','comment','array']:test('reject '+kind,lambda kind=kind:denied(kind))
(out/'results.json').write_text(json.dumps(dict(mod=name,shell=a.powershell,syntheticModMenuArchive=True,passed=all(r['passed']for r in rows),tests=rows),ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(dict(passed=sum(r['passed']for r in rows),total=len(rows)),ensure_ascii=False))
sys_exit=0 if all(r['passed']for r in rows)else 1
raise SystemExit(sys_exit)
