"""Generate GUI fields and defaults from the authoritative Lua schema."""
from pathlib import Path
import json,re,subprocess,hashlib
ROOT=Path(__file__).resolve().parents[1]
fields=[];defaults={}
for key,default,low,high,label,group,hint in re.findall(
    r'^    (\w+)=\{([\d.]+),(-?[\d.]+),([\d.]+)\}, -- ([^|\n]+)\|([^|\n]+)\|([^\n]+)',
    (ROOT/'Scripts/config.lua').read_text('utf-8'),re.M):
    default,low,high=map(float,(default,low,high))
    fields.append(dict(Key=key,Default=default,Min=low,Max=high,Label=label,Group=group,Hint=hint+f' 范围 {low:g}～{high:g}。',Boolean=False))
    defaults[key]=default
for key,default,label,group,hint in re.findall(
    r"^    (\w+)=\{(true|false),'boolean'\}, -- ([^|\n]+)\|([^|\n]+)\|([^\n]+)",
    (ROOT/'Scripts/config.lua').read_text('utf-8'),re.M):
    fields.append(dict(Key=key,Default=0,DefaultBool=default=='true',Min=0,Max=1,Label=label,Group=group,Hint=hint,Boolean=True))
    defaults[key]=default=='true'
assert len(fields)==27,'Every runtime field must have GUI metadata'
tool=ROOT/'配置工具'
(tool/'schema.json').write_text(json.dumps(fields,ensure_ascii=False,indent=2)+'\n','utf-8')
(ROOT/'config.example.json').write_text(json.dumps(defaults,ensure_ascii=False,indent=2)+'\n','utf-8')
exe=tool/'灵蛇软剑配置.exe'
subprocess.run(['C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe','/nologo','/target:winexe','/optimize+',
    '/reference:System.Windows.Forms.dll','/reference:System.Drawing.dll','/reference:System.Web.Extensions.dll',
    '/out:'+str(exe),str(tool/'ConfigEditor.cs'),str(tool/'StrictJson.cs'),str(tool/'SelfTest.cs')],check=True)
print(json.dumps(dict(fields=len(fields),exe=str(exe),sha256=hashlib.sha256(exe.read_bytes()).hexdigest()),ensure_ascii=True))
