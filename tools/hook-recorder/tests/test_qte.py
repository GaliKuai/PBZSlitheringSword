from pathlib import Path
from tempfile import TemporaryDirectory
import sys,csv,json,shutil
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'tools/llm-p0-test-runtime'))
from lupa.lua54 import LuaRuntime
with TemporaryDirectory() as tmp:
    base=Path(tmp);out=base/'PBZHookRecorder';out.mkdir();capture=out/'capture';capture.mkdir()
    scripts=base/'Scripts';shutil.copytree(ROOT/'Scripts',scripts)
    (out/'probe.ini').write_text('Mode=qte\n','ascii')
    lua=LuaRuntime(unpack_returned_tuples=True);lua.globals().BASE=base.as_posix();lua.globals().SOURCE=(ROOT/'Scripts').as_posix()
    lua.execute('''
        realDofile=dofile
        function dofile(path)
            if path:match('hotkeys.lua$')then return {load=function()return {
                start={label='[',id='start',key=1,modifiers={}},stop={label=']',id='stop',key=2,modifiers={}}}end}end
            if path:match('feedback.lua$')then return {new=function()return {
                stage=function()return BASE..'/PBZHookRecorder/capture'end,launch=function()return true end}end}end
            return realDofile(path)
        end
        os.getenv=function(name)if name=='LOCALAPPDATA'then return BASE end end
        Key={};ModifierKey={};hooks={};keys={};closed=0
        function RegisterKeyBind(key,fn)keys[key]=fn end
        function RegisterHook(path,pre,post)
            assert(not hooks[path]);hooks[path]=post and {pre=pre,post=post}or{post=pre};return 1,2
        end
        function UnregisterHook(path)assert(hooks[path]);hooks[path]=nil;closed=closed+1 end
        function ExecuteInGameThread(fn)fn()end
        function ExecuteAsync(fn)fn()end
        function ExecuteWithDelay(ms,fn)assert(ms==90000);expire=fn end
        function StaticFindObject(path)
            if path:find('Default__GameplayStatics',1,true)then return nil end
            return {GetFunctionFlags=function()return path:find('K2_',1,true)and 0 or 0x400 end}
        end
        function param(v)return {get=function()return v end}end
        local pc={IsValid=function()return true end,IsLocalPlayerController=function()return true end}
        pawn={Controller=pc,IsValid=function()return true end,GetFullName=function()return 'Pawn LocalPlayer'end}
        target={IsValid=function()return true end,GetFullName=function()return 'Pawn Enemy'end}
        component={IsValid=function()return true end,GetFullName=function()return 'ExecutionComponent Local'end,
            GetOwner=function()return pawn end,CurrentExecutionInfo={Executor=pawn,Target=target,StartTime=2.3}}
        npcComponent={IsValid=function()return true end,GetFullName=function()return 'ExecutionComponent NPC'end,
            GetOwner=function()return {IsValid=function()return true end,Controller={IsValid=function()return true end,IsLocalPlayerController=function()return false end}}end}
    ''')
    qte=lua.eval('dofile')(str(scripts/'qte_probe.lua'))
    assert len(qte['candidates'])==16
    lua.globals().Q=qte
    lua.execute('''
        local row={kind='execution',returns=true,transition=true}
        local event=Q.capture(row,'post',param(component),param(true),param('ShachiWeapon'),param({TagName='Execution.Type.ShachiWeapon'}))
        assert(event.value:find('return=true',1,true)and event.value:find('target=Pawn Enemy',1,true))
        assert(Q.capture(row,'post',param(component),param(true),param('ShachiWeapon'))==nil)
        local negative=Q.capture(row,'post',param(component),param(false),param('ShachiWeapon'));assert(negative and negative.value:find('return=false',1,true))
        assert(Q.capture(row,'post',param(npcComponent),param(true),param('ShachiWeapon'))==nil)
        assert(row.suppressed==1)
        local extension={IsValid=function()return true end,GetFullName=function()return 'Extension one'end,ConfigRowName='Counter',bFinished=true}
        event=Q.capture({kind='extension'},'post',param(extension))
        assert(event.value:find('owner=unresolved',1,true)and event.value:find('finished=true',1,true))
        local cap={kind='extension'}
        for i=1,128 do assert(Q.capture(cap,'post',param(extension)))end
        assert(Q.capture(cap,'post',param(extension))==nil and cap.suppressed==1)
    ''')
    lua.eval('dofile')(str(scripts/'main.lua'))
    lua.execute('''
        assert(next(hooks)==nil);keys[1]()
        local count=0;for _ in pairs(hooks)do count=count+1 end;assert(count==16)
        local path='/Script/SGameExecution.ExecutionComponent:PerformExecution'
        assert(hooks[path].pre(param(component),param('ShachiWeapon'))==nil)
        assert(hooks[path].post(param(component),param(true),param('ShachiWeapon'))==nil)
        stale=hooks[path].post;keys[2]();assert(closed==0 and hooks[path].post==stale)
        assert(stale(param(component),param(true),param('ShachiWeapon'))==nil)
    ''')
    summary=(capture/'summary.tsv').read_text('utf-8');assert 'mode\tqte' in summary and 'events_saved\t2' in summary and 'event_limit\t1024' in summary
    with (capture/'events.tsv').open(encoding='utf-8',newline='') as f:rows=list(csv.DictReader(f,delimiter='\t'))
    assert len(rows)==2 and all(None not in r for r in rows)
    assert rows[0]['phase']=='pre' and rows[1]['phase']=='post' and 'return=true' in rows[1]['value']
    assert 'target=Pawn Enemy' in rows[1]['value'] and rows[1]['pawn']=='Pawn LocalPlayer'
    assert 'retained_inert' in summary and 'flags.Execution.Perform\t1024' in summary
    lua.execute('''
        local before=0;for _ in pairs(hooks)do before=before+1 end
        keys[1]();local after=0;for _ in pairs(hooks)do after=after+1 end;assert(before==after and after==16)
        stale(param(component),param(false),param('ShachiWeapon'))
        keys[2]();assert(closed==0);stale(param(component),param(true),param('ShachiWeapon'))
    ''')
    with (capture/'events.tsv').open(encoding='utf-8',newline='') as f:second=list(csv.DictReader(f,delimiter='\t'))
    assert len(second)==1 and 'return=false' in second[0]['value']
    assert all('WG_ExecutePoint' not in v['path'] and '/Actions/' not in v['path'] for v in qte['candidates'].values())
    print(json.dumps({'passed':True,'candidates':16,'checks':['local ownership','native post return ordering','no return override','transition suppression','per-candidate cap','unresolved ownership labeled','mode start/stop','zero QTE unregister calls','stale callback inert','TSV export columns','pre/post execution target correlation']},ensure_ascii=True))
