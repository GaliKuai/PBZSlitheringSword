"""Run the real Windows installer against isolated fake-game folders.

Supply the two original, checksum-verified release ZIPs. Only copied test scripts
receive a fake EXE reference hash and an isolated process-list seam. No actual
game path, registry setting, running game or repository installer is modified.
"""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import argparse, hashlib, json, os, re, shutil, subprocess, traceback, uuid

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--mod-archive',type=Path,required=True)
parser.add_argument('--loader-archive',type=Path,required=True)
parser.add_argument('--output',type=Path,required=True)
parser.add_argument('--powershell',default='powershell.exe')
parser.add_argument('--installer',type=Path,default=Path(__file__).resolve().parents[1]/'install.ps1')
args=parser.parse_args()
REPO=Path(__file__).resolve().parents[1]
source=args.installer.read_text('utf-8-sig')
OUT=args.output.resolve();OUT.mkdir(parents=True,exist_ok=False)
HELPER='ue4ss/Mods/shared/UEHelpers/UEHelpers.lua'
FAKE_EXE=b'PBZ installer regression fixture. Never execute this file.'
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(args.mod_archive.read_bytes())==re.search(r"(?m)^\$modHash = '([0-9a-f]{64})'",source)[1]
assert sha(args.loader_archive.read_bytes())=='0b6b7f9430502c1fbeadb09740e586063dce42fe4f7d7a3ee7be51c9bd6ca304'
with ZipFile(args.loader_archive)as z:
    loader_files={n:z.read(n)for n in ['dwmapi.dll','ue4ss/UE4SS.dll',HELPER]}
expected_helper=sha(loader_files[HELPER])
rows=[]

def check(ok,message):
    if not ok:raise AssertionError(message)

def make(name,existing=False,helper=False,unknown_loader=False):
    root=OUT/name;game=root/'game';steam=game/'platform/steam';steam.mkdir(parents=True)
    (steam/'PBZ.exe').write_bytes(FAKE_EXE)
    # These tests focus on UE4SS; menu prerequisite behavior has its own suite.
    for folder in ['dependencies','tools','ModMenu']:
        shutil.copytree(REPO/folder,root/folder)
    dep=json.loads((REPO/'dependencies/mod-menu.json').read_text('utf-8'))
    for relative in dep['requiredFiles']:
        p=game/relative;p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(b'var PBZ_MM_VERSION = "1.5.0";' if relative.endswith('/Mods/PBZModsMenu/main.js') else b'fixture only')
    if existing:
        for n in ['dwmapi.dll','ue4ss/UE4SS.dll']:
            p=steam/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(loader_files[n])
        if unknown_loader:(steam/'ue4ss/UE4SS.dll').write_bytes(b'unknown loader; preserve')
    if helper:
        p=steam/HELPER;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(loader_files[HELPER])
    return root,game,steam,steam/'ue4ss/Mods/PBZSlitheringSword'

def script(root,*,fake_hash=True,fail=False,loader_archive=None,running=False):
    text=source
    if fake_hash:
        text,n=re.subn(r"(?m)^\$knownGameHash = '[0-9a-f]{64}'$",f"$knownGameHash = '{sha(FAKE_EXE)}'",text)
        assert n==1
    # The seam is added only to this fixture's script. Every invocation below
    # explicitly supplies its fake GameRoot; the production script stays intact.
    fixture=str(root.resolve()).replace("'","''")
    inject=f"""function Get-BlockingProcesses($Exe, $ModDir) {{
    if (-not ([IO.Path]::GetFullPath($Exe).StartsWith('{fixture}', [StringComparison]::OrdinalIgnoreCase))) {{ throw 'FIXTURE_SCOPE' }}
    {"return 'PBZ'" if running else 'return @()'}
}}
"""
    assert text.count('$lock = $null')==1
    text=text.replace('$lock = $null',inject+'\n$lock = $null')
    if fail:
        assert text.count('$modMoved = $true')==1
        text=text.replace('$modMoved = $true',"$modMoved = $true\n        throw 'FIXTURE_FAILURE_AFTER_MOD_MOVE'")
    if loader_archive:
        text,n=re.subn(r"(?m)^\$loaderHash = '[0-9a-f]{64}'$",f"$loaderHash = '{sha(loader_archive.read_bytes())}'",text)
        assert n==1
    p=root/('install-'+uuid.uuid4().hex+'.ps1');p.write_text(text,encoding='utf-8-sig');return p

def run(root,game,mode='Install',**options):
    archive=options.pop('loader_archive',None)
    p=script(root,loader_archive=archive,**options)
    cmd=[args.powershell,'-NoProfile','-File',str(p),'-Mode',mode,'-GameRoot',str(game),
         '-ArchivePath',str(args.mod_archive.resolve()),'-LoaderArchivePath',str((archive or args.loader_archive).resolve())]
    env=dict(os.environ)
    if Path(args.powershell).name.lower() in ('powershell.exe','powershell'):
        # A PowerShell 7 parent can pass its module path to Windows PowerShell
        # 5.1, hiding the latter's built-in Get-FileHash. Isolate the child only.
        shell=Path(shutil.which(args.powershell)or args.powershell)
        env['PSModulePath']=str(shell.parent/'Modules')
    result=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,encoding='utf-8',errors='replace',timeout=90,env=env)
    (root/(p.stem+'-stdout.txt')).write_text(result.stdout,encoding='utf-8')
    (root/(p.stem+'-stderr.txt')).write_text(result.stderr,encoding='utf-8')
    data=None
    if result.returncode==0:
        # Warnings can precede JSON; the status starts with a brace on its line.
        start=re.search(r'(?m)^\{',result.stdout)
        check(start is not None,'missing JSON result: '+result.stdout)
        data=json.loads(result.stdout[start.start():])
    return result.returncode,data,result.stdout+result.stderr

def test(name,fn):
    try:fn();rows.append(dict(name=name,passed=True))
    except Exception as e:rows.append(dict(name=name,passed=False,error=str(e)));traceback.print_exc()

def fresh():
    root,game,steam,mod=make('fresh-全新安装')
    code,data,out=run(root,game);check(code==0,out)
    check(data['loaderInstalled'] is True,'new loader not reported')
    check(data['filesVerified']==62,'MOD file count changed')
    check((steam/HELPER).is_file(),'UEHelpers missing after successful fresh install')
    check(sha((steam/HELPER).read_bytes())==expected_helper,'helper bytes differ')
    check(set(p.name for p in (steam/'ue4ss/Mods').iterdir())=={'shared','PBZSlitheringSword'},'sample mods unexpectedly installed')
    code,data,out=run(root,game,'Diagnose');check(code==0,out)
    check(data.get('ueHelpersPresent') is True,'Diagnose omits helper availability')
    check(data.get('ueHelpersMatchesReference') is True,'Diagnose does not verify reference helper')
    check('UEHELPERS_MISSING' not in data['issues'],'healthy installation diagnosed missing helper')
    code,data,out=run(root,game,'Rollback');check(code==0,out)
    check(not mod.exists(),'first-install rollback retains active mod')
    check((steam/HELPER).is_file(),'normal rollback removed shared dependency')

def repair():
    root,game,steam,mod=make('repair-existing',existing=True)
    (mod/'Scripts').mkdir(parents=True);(mod/'Scripts/main.lua').write_bytes(b'old MOD')
    custom=b'{ "custom" : "preserve exact bytes" }\r\n';(mod/'config.json').write_bytes(custom)
    other=steam/'ue4ss/Mods/OtherMod/Scripts/main.lua';other.parent.mkdir(parents=True);other.write_bytes(b'other MOD')
    dll=(steam/'ue4ss/UE4SS.dll').read_bytes()
    code,data,out=run(root,game,'Diagnose');check(code==0,out)
    check(data.get('ueHelpersPresent') is False,'missing dependency not diagnosed')
    check('UEHELPERS_MISSING'in data['issues'],'missing dependency issue not listed')
    code,data,out=run(root,game);check(code==0,out)
    check((steam/HELPER).is_file(),'existing broken loader was not repaired')
    check(data['loaderInstalled'] is False,'existing loader replaced')
    check(data.get('ueHelpersInstalled') is True,'dependency repair not reported')
    check((mod/'config.json').read_bytes()==custom,'custom config replaced')
    check((steam/'ue4ss/UE4SS.dll').read_bytes()==dll and other.read_bytes()==b'other MOD','unrelated files changed')
    code,data,out=run(root,game,'Rollback');check(code==0,out)
    check((mod/'Scripts/main.lua').read_bytes()==b'old MOD','rollback did not restore previous MOD')
    check((mod/'config.json').read_bytes()==custom,'rollback changed old config')
    check((steam/HELPER).is_file(),'rollback removed repaired shared dependency')

def preserve():
    root,game,steam,mod=make('preserve-helper',existing=True,helper=True)
    custom=b'-- existing UEHelpers from the player; preserve byte for byte\n'
    (steam/HELPER).write_bytes(custom)
    dll=(steam/'ue4ss/UE4SS.dll').read_bytes()
    code,data,out=run(root,game);check(code==0,out)
    check((steam/HELPER).read_bytes()==custom,'existing helper overwritten')
    check(data.get('ueHelpersInstalled') is False,'existing helper claimed as installed')
    check((steam/'ue4ss/UE4SS.dll').read_bytes()==dll,'existing DLL overwritten')

def repair_failure():
    root,game,steam,mod=make('repair-failure',existing=True)
    (mod/'Scripts').mkdir(parents=True);(mod/'Scripts/main.lua').write_bytes(b'old MOD')
    (mod/'config.json').write_bytes(b'{"saved":true}')
    code,data,out=run(root,game,fail=True)
    check(code!=0 and 'FIXTURE_FAILURE_AFTER_MOD_MOVE'in out,out)
    check(not(steam/HELPER).exists(),'failed repair left shared dependency installed')
    check((mod/'Scripts/main.lua').read_bytes()==b'old MOD','failed repair lost old MOD')
    check((mod/'config.json').read_bytes()==b'{"saved":true}','failed repair changed config')

def fresh_failure():
    root,game,steam,mod=make('fresh-failure')
    code,data,out=run(root,game,fail=True)
    check(code!=0 and 'FIXTURE_FAILURE_AFTER_MOD_MOVE'in out,out)
    check(not mod.exists() and not(steam/'ue4ss').exists() and not(steam/'dwmapi.dll').exists(),'failed fresh install left active files')

def unknown():
    root,game,steam,mod=make('unknown-loader',existing=True,unknown_loader=True)
    code,data,out=run(root,game)
    check(code!=0 and 'UEHELPERS_MISSING'in out,'unknown loader missing helper was silently accepted: '+out)
    check(not mod.exists() and not(steam/HELPER).exists(),'unknown loader was modified')

def bad_helper(kind):
    root,game,steam,mod=make('bad-helper-'+kind)
    bad=root/'loader-fixture.zip'
    with ZipFile(args.loader_archive)as src,ZipFile(bad,'w',ZIP_DEFLATED)as target:
        for n in src.namelist():
            if n==HELPER:
                if kind=='missing':continue
                target.writestr(n,b'corrupt helper fixture');continue
            target.writestr(n,src.read(n))
    code,data,out=run(root,game,loader_archive=bad)
    check(code!=0 and ('UEHELPERS_HASH'in out or kind=='missing'and 'UEHelpers.lua'in out),'expected dependency validation did not reject package: '+out)
    check(not mod.exists() and not(steam/'ue4ss').exists() and not(steam/'dwmapi.dll').exists(),'bad package modified active files')

def build_guard():
    root,game,steam,mod=make('game-hash-guard')
    code,data,out=run(root,game,fake_hash=False)
    check(code!=0 and 'GAME_BUILD'in out,'expected production build guard not reached: '+out)
    check(not mod.exists() and not(steam/'ue4ss').exists(),'build guard failure modified files')

def process_guard():
    root,game,steam,mod=make('process-guard')
    code,data,out=run(root,game,running=True)
    check(code!=0 and 'RUNNING'in out,'expected process guard not reached: '+out)
    check(not mod.exists() and not(steam/'ue4ss').exists(),'process guard failure modified files')

def reparse_guard():
    root,game,steam,mod=make('shared-junction',existing=True)
    external=root/'outside-game';external.mkdir()
    shared=steam/'ue4ss/Mods/shared';shared.parent.mkdir(parents=True)
    quote=lambda p:"'"+str(p).replace("'","''")+"'"
    command='New-Item -ItemType Junction -Path '+quote(shared)+' -Target '+quote(external)+' | Out-Null'
    made=subprocess.run([args.powershell,'-NoProfile','-Command',command],capture_output=True)
    check(made.returncode==0,'fixture could not create directory junction')
    code,data,out=run(root,game)
    check(code!=0 and 'REPARSE_POINT'in out,'shared junction was not rejected: '+out)
    check(not list(external.iterdir()) and not mod.exists(),'junction target was modified')

for name,fn in [('fresh_install_diagnose_rollback',fresh),('repair_upgrade_preserve_rollback',repair),
                ('preserve_existing_helper',preserve),('repair_failure_rollback',repair_failure),
                ('fresh_failure_rollback',fresh_failure),('unknown_loader_missing_helper_rejected',unknown),
                ('missing_helper_archive_rejected',lambda:bad_helper('missing')),
                ('corrupt_helper_archive_rejected',lambda:bad_helper('corrupt')),
                ('production_game_hash_guard',build_guard),('running_process_guard',process_guard),
                ('shared_directory_reparse_guard',reparse_guard)]:test(name,fn)
out=dict(passed=all(r['passed']for r in rows),cases=len(rows),powershell=args.powershell,
    mod_archive_sha256=sha(args.mod_archive.read_bytes()),loader_archive_sha256=sha(args.loader_archive.read_bytes()),
    helper_sha256=expected_helper,game_touched=False,fixture_seams=['fake EXE reference hash','fixture-scoped process list','explicit failure injection'],results=rows)
(OUT/'results.json').write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(out,ensure_ascii=False,indent=2));raise SystemExit(0 if out['passed']else 1)
