"""Build the deterministic runtime ZIP from this repository, without private files."""
from pathlib import Path
from zipfile import ZipFile,ZipInfo,ZIP_DEFLATED
import argparse,hashlib,json,re
R=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--output',type=Path,default=R/'artifacts/release');a=p.parse_args()
O=a.output.resolve();O.mkdir(parents=True,exist_ok=True)
version='1.0.0';name='PBZSlitheringSword';prefix=f'platform/steam/ue4ss/Mods/{name}/';payload={}
for folder,patterns in [('Scripts',['*.lua']),('Audio',['*.wav','*.dll']),('UI/Ink',['*.png','manifest.json']),('配置工具',['*.exe','schema.json'])]:
    for pattern in patterns:
        for f in sorted((R/folder).glob(pattern)):
            payload[prefix+f.relative_to(R).as_posix()]=f.read_bytes()
for filename in ('README.md','LICENSE','THIRD_PARTY_NOTICES.md','mod-id.txt','enabled.txt'):
    payload[prefix+filename]=(R/filename).read_bytes()
payload[prefix+'config.json']=(R/'config.example.json').read_bytes()
for f in sorted((R/'Animations').glob('*')):
    if f.is_file():payload['ProjectPBZ/Content/Paks/~mods/'+f.name]=f.read_bytes()
plugin=f'ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/{name}/main.js'
payload[plugin]=(R/f'ModMenu/{name}/main.js').read_bytes()
for filename in ('README.md','AGENT_INSTALL_PROMPT.md','AGENTS.md','docs/INSTALL.md','THIRD_PARTY_NOTICES.md'):
    payload['Documentation/'+filename]=(R/filename).read_bytes()
# Package text in one canonical encoding/newline form regardless of checkout EOL.
for n,data in list(payload.items()):
    if Path(n).suffix.lower() in ('.lua','.json','.md','.txt','.js'):
        payload[n]=data.replace(b'\r\n',b'\n')
schemaPath=R/'ModMenu/install-schema.json';schema=json.loads(schemaPath.read_text(encoding='utf-8'))
schema['pluginSha256']=hashlib.sha256(payload[plugin]).hexdigest()
schemaPath.write_text(json.dumps(schema,ensure_ascii=False,indent=2),encoding='utf-8',newline='\n')
assert "local VERSION='1.0.0'" in payload[prefix+'Scripts/main.lua'].decode('utf-8')
for n in ('Audio/MomentumAudio.dll','UI/Ink/frame15.png','配置工具/灵蛇软剑配置.exe','配置工具/schema.json'):
    assert prefix+n in payload,n
runtime_count=sum(n.startswith(prefix) for n in payload)
manifest={'version':version,'modId':name,'runtimeFiles':runtime_count,
          'files':{n:hashlib.sha256(data).hexdigest() for n,data in sorted(payload.items())}}
payload['package-manifest.json']=(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode('utf-8')
archive=O/'SlitheringSword_1.0.0_Mod_Only.zip'
with ZipFile(archive,'w',ZIP_DEFLATED,compresslevel=9) as z:
    for n,data in sorted(payload.items()):
        info=ZipInfo(n,date_time=(2026,12,10,0,0,0));info.compress_type=ZIP_DEFLATED;info.external_attr=0o644<<16
        z.writestr(info,data,compress_type=ZIP_DEFLATED,compresslevel=9)
with ZipFile(archive) as z:assert z.testzip() is None and len(z.namelist())==len(payload)
digest=hashlib.sha256(archive.read_bytes()).hexdigest()
(O/'SHA256SUMS.txt').write_text(f'{digest}  {archive.name}\n',encoding='ascii')
(O/'package-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
installer=R/'install.ps1';s=installer.read_text(encoding='utf-8-sig')
s=re.sub(r"(?m)^\$modHash = '[0-9a-f]{64}'$",f"$modHash = '{digest}'",s)
s=re.sub(r'if \(\$expected.Count -ne \d+\)',f'if ($expected.Count -ne {runtime_count})',s)
installer.write_text(s,encoding='utf-8-sig')
t=R/'tests/test_install.py';s=t.read_text(encoding='utf-8');s=s.replace("data['filesVerified']==45",f"data['filesVerified']=={runtime_count}");t.write_text(s,encoding='utf-8')
print(json.dumps({'archive':str(archive),'sha256':digest,'runtimeFiles':runtime_count,'entries':len(payload)},ensure_ascii=False))
