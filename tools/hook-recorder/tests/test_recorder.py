from pathlib import Path
from tempfile import TemporaryDirectory
import csv
import os
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT.parents[1]
sys.path.insert(0, str(PROJECT / '研究/乱莺与天邈/工具/lupa-test-runtime'))
sys.path.insert(0, str(PROJECT / 'tools/llm-p0-test-runtime'))
from lupa.lua54 import LuaRuntime

with TemporaryDirectory() as folder:
    base = Path(folder)
    scripts = base / 'ue4ss/Mods/PBZHookRecorder/Scripts'
    shutil.copytree(ROOT / 'Scripts', scripts)
    settings = scripts.parent / 'hotkeys.ini'
    shutil.copy2(ROOT / 'hotkeys.ini', settings)
    game = base / 'ProjectPBZ/Saved/Logs/ProjectPBZ.log'
    game.parent.mkdir(parents=True)
    ue = base / 'ue4ss/UE4SS.log'
    out = base / 'PBZHookRecorder'
    out.mkdir()
    os.environ['LOCALAPPDATA'] = str(base)
    (out / 'probe.ini').write_text('Mode=weapons\n', encoding='ascii')
    for path in (ue, game):
        path.write_bytes(b'prior\n')
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().TEST_OUT = base.as_posix()
    lua.execute('''
        local getenv=os.getenv
        os.getenv=function(name)if name=='LOCALAPPDATA'then return TEST_OUT end;return getenv(name)end
        Key={F11=122,F12=123,ZERO=48};ModifierKey={CONTROL=1,ALT=2,SHIFT=3}
        hooks={};closed=0
        function RegisterKeyBind(key,modifiers,fn)
            if type(modifiers)=='function'then assert(key==123);stopPress=modifiers
            else assert(key==122 and modifiers[1]==1 and modifiers[2]==2);press=fn end
        end
        function ExecuteInGameThread(fn)fn()end
        function ExecuteWithDelay(ms,fn)assert(ms==45000);expire=fn end
        pendingActions={}
        function ExecuteAsync(fn)table.insert(pendingActions,fn)end
        function save()
            local actions=pendingActions;pendingActions={}
            for _,action in ipairs(actions)do action()end
        end
        function RegisterHook(path,pre,post)
            local name=path:match(':([^:]+)$')
            if path:find('PBZGameInstance:LoadGame',1,true) then name='GameInstanceLoadGame' end
            if name=='ForceSetNextWeapon'then error('test unavailable')end
            assert(not hooks[name])
            if not post then assert(post==nil);hooks[name]={post=pre};return 30,30 end
            hooks[name]={pre=pre,post=post};return 10,20
        end
        function UnregisterHook(path,pre,post)
            local name=path:match(':([^:]+)$')
            if path:find('PBZGameInstance:LoadGame',1,true) then name='GameInstanceLoadGame' end
            assert(hooks[name])
            if not hooks[name].pre then assert(pre==30 and post==30) else assert(pre==10 and post==20) end
            hooks[name]=nil;closed=closed+1
        end
        local function param(value)return {get=function()return value end}end
        function hit(hook,phase,isLocal,slotName,result)
            local controller={IsValid=function()return true end,IsLocalPlayerController=function()return isLocal end}
            local pawn={IsValid=function()return true end,Controller=controller}
            local component={IsValid=function()return true end,GetOwner=function()return pawn end,
                GetCurrentWeaponIndex=function(_,_,_)return phase=='pre' and 0 or 1 end}
            local slot={TagName={ToString=function()return slotName end}}
            local conf={IsValid=function()return true end,GetFullName=function()return 'Config /Game/Test' end}
            if phase == 'post' and (hook == 'SetCurrentWeapon' or hook == 'PendingSetCurrentWeapon') then
                assert(hooks[hook].post(param(component),param(result),param(slot),param(1))==nil)
            else
                assert(hooks[hook][phase](param(component),param(slot),param(1),param(conf))==nil)
            end
        end
    ''')
    lua.eval('dofile')(str(scripts / 'main.lua'))
    lua.execute('assert(next(hooks)==nil);press()')
    with ue.open('ab') as file:
        file.write(b'ue window\n')
    with game.open('ab') as file:
        file.write(b'game window\n')
    lua.execute('''
        hit('SetSlotWeapon','pre',true,'Weapon.Slot.Main')
        hit('SetSlotWeapon','post',true,'Weapon.Slot.Main')
        hit('SetCurrentWeapon','pre',false,'Weapon.Slot.Main')
        hit('PendingSetCurrentWeapon','pre',true,'Weapon.Slot.Secondary')
        hit('SetCurrentWeapon','pre',true,'Weapon.Slot.Main')
        hit('SetCurrentWeapon','post',true,'Weapon.Slot.Main',true)
        hit('PendingSetCurrentWeapon','post',true,'Weapon.Slot.Main',false)
        for i=1,257 do hit('SetCurrentWeapon','post',true,'Weapon.Slot.Main',true) end
        stale=hooks.SetSlotWeapon.post
        press();assert(closed==3 and next(hooks)==nil);press();assert(next(hooks)==nil)
        assert(stale()==nil)
    ''')
    with game.open('ab') as file:
        file.write(b'outside\n')
    lua.execute('save()')
    summary = next(out.glob('20*/summary.tsv'))
    body = summary.read_text()
    assert 'events_saved\t256' in body and 'callbacks_skipped_after_limit\t6' in body
    assert 'ForceSetNextWeapon\tunavailable\t0\t0\t0\t0\t' in body
    assert 'SetSlotWeapon\tregistered\t1\t1\t2\t0\t\trequested' in body
    with (summary.parent / 'events.tsv').open(newline='') as file:
        rows = list(csv.DictReader(file, delimiter='\t'))
    assert len(rows) == 256 and rows[0]['config'] == 'Config /Game/Test'
    assert [row['current_index'] for row in rows[:5]] == ['0', '1', '0', '1', '1']
    assert [row['native_return'] for row in rows[:5]] == ['', '', '', 'true', 'false']
    assert rows[3]['requested_index'] == rows[3]['current_index'] == '1'
    assert 'SetCurrentWeapon\tregistered\t2\t258\t253\t0\t\trequested' in body
    assert 'PendingSetCurrentWeapon\tregistered\t1\t1\t1\t0\t\trequested' in body
    assert (summary.parent / 'ue4ss.log').read_bytes() == b'ue window\n'
    assert (summary.parent / 'game.log').read_bytes() == b'game window\n'
    lua.execute('press()')
    game.write_bytes(b'reset')
    with ue.open('ab') as file:
        file.write(b'x' * (256 * 1024 + 1))
    lua.execute('expire();assert(next(hooks)==nil);save()')
    next_summary = next(path for path in out.glob('20*/summary.tsv') if path != summary)
    body = next_summary.read_text()
    assert 'end_reason\ttimeout' in body and 'game_log\treset_during_capture' in body
    assert 'ue4ss_log\ttruncated_at_256_KiB' in body
    assert 'ue4ss_bytes\t262144' in body
    hotkeys = lua.eval('dofile')(str(scripts / 'hotkeys.lua'))
    parse = hotkeys['parse']
    keys = lua.globals().Key
    modifiers = lua.globals().ModifierKey
    normalized = parse('alt + control + f11', keys, modifiers)
    assert normalized['label'] == 'Ctrl+Alt+F11'
    assert normalized['id'] == parse('CTRL+ALT+F11', keys, modifiers)['id']
    assert parse('Shift+0', keys, modifiers)['key'] == 48
    for invalid in ('Ctrl+Ctrl+F11', 'F11+F12', 'F11+', 'Ctrl', 'Typo'):
        assert lua.eval('pcall')(parse, invalid, keys, modifiers)[0] is False
    settings.write_text('Start=Ctrl+Alt+F11\nStop=F12\n')
    lua.execute("local now=os.date;os.date=function(...)return '20990101-000000Z'end")
    lua.eval('dofile')(str(scripts / 'main.lua'))
    lua.execute('stopPress();assert(next(hooks)==nil);press();press();assert(hooks.SetSlotWeapon);stopPress();assert(next(hooks)==nil);save()')
    distinct = next(out.glob('2099*/summary.tsv')).read_text()
    assert 'start_hotkey\tCtrl+Alt+F11' in distinct and 'stop_hotkey\tF12' in distinct


    (out / 'probe.ini').write_text('Mode=load\n', encoding='ascii')
    lua.execute("os.date=function(...)return '20990102-000000Z'end")
    lua.execute(''' 
        function RegisterLoadMapPreHook(fn) assert(not mapPre);mapPre=fn end
        function RegisterLoadMapPostHook(fn) assert(not mapPost);mapPost=fn end
        function ExecuteWithDelay(ms,fn) assert(ms==120000);expire=fn end
        function runMap(fn,name)
            local world={IsValid=function()return true end,GetFullName=function()return name end}
            assert(fn(nil,{get=function()return world end})==nil)
        end
        function runRestart(isLocal)
            local pawn={IsValid=function()return true end,GetFullName=function()return 'Pawn TestPawn'end}
            local controller={IsValid=function()return true end,Pawn=pawn,IsLocalPlayerController=function()return isLocal end}
            assert(hooks.ClientRestart.post({get=function()return controller end})==nil)
        end
    ''')
    lua.eval('dofile')(str(scripts / 'main.lua'))
    lua.execute('''
        local unreadable={get=function()error('inactive hook must not read native arguments')end}
        mapPre(nil,unreadable);stopPress();assert(next(hooks)==nil)
        press();assert(hooks.ClientRestart and not hooks.SetCurrentWeapon)
        assert(hooks.LoadGame.pre()==nil)
        runMap(mapPre,'World Title');runMap(mapPost,'World Play')
        runRestart(false);runRestart(true);assert(hooks.EndPBZLoadingScreen.post()==nil)
        stopPress();assert(next(hooks)==nil);mapPost(nil,unreadable);save()
    ''')
    load_summary = (out / '20990102-000000Z-001/summary.tsv').read_text()
    assert 'mode\tload' in load_summary and 'events_saved\t5' in load_summary
    assert 'PlayerController.ClientRestart\tregistered\t0\t2\t1\t0' in load_summary
    assert 'Engine.LoadMap.post\tregistered\t0\t1\t1\t0\t\tgated' in load_summary
    with (out / '20990102-000000Z-001/events.tsv').open(newline='') as file:
        load_rows = list(csv.DictReader(file, delimiter='\t'))
    assert [row['world'] for row in load_rows] == ['', 'World Title', 'World Play', '', '']
    assert load_rows[-2]['pawn'] == 'Pawn TestPawn'
    assert [row['phase'] for row in load_rows] == ['pre', 'pre', 'post', 'post', 'post']
    assert load_rows[-1]['hook'] == 'BP_GameInstance.EndPBZLoadingScreen'

    (out / 'probe.ini').unlink()
    (scripts.parent / 'probe.ini').write_text('Mode=batch\n', encoding='ascii')
    helper = scripts.parent / 'Tools/RecorderFeedback.exe'
    helper.parent.mkdir()
    helper.write_bytes(b'fixture')
    staging = out / 'pending'
    occupied = staging / '20990103-000000Z-001'
    occupied.mkdir()
    (occupied / 'summary.tsv').write_text('prior recording')
    lua.execute(r''' 
        os.date=function(...)return '20990103-000000Z'end
        mapPre=nil;mapPost=nil
        commands={}
        local execute=os.execute
        os.execute=function(command)
            if command:match('^start ')then table.insert(commands,command);return true end
            return execute(command)
        end
        function captureBatch()
            local function arg(value)return {get=function()return value end}end
            local forbidden={get=function()error('save payload must not be read')end}
            hooks.TeleportTo.pre(nil,arg('PBZ_Xigu_WP'),forbidden,forbidden)
            hooks.OnCompletedTeleportTo.post(nil,forbidden,forbidden,forbidden,arg(false))
            hit('SetCurrentWeapon','post',true,'Weapon.Slot.Main',true)
            hooks.Construct.post(arg({IsValid=function()return true end,
                GetOwningPlayer=function()end,GetFullName=function()return 'Widget TestBuffBar'end}))
            local controller={IsValid=function()return true end,IsLocalPlayerController=function()return true end}
            local pawn={IsValid=function()return true end,GetFullName=function()return 'Pawn TestPawn'end,Controller=controller}
            local ability={IsValid=function()return true end,GetAvatarActorFromActorInfo=function()return pawn end}
            hooks.K2_OnEndAbility.post(arg(ability),arg(false))
        end
    ''')
    lua.eval('dofile')(str(scripts / 'main.lua'))
    lua.execute('press();save();assert(#commands==1 and commands[1]:match("%-%-start$"));captureBatch();stopPress();save()')
    assert lua.eval('commands[2]').endswith('--finish 20990103-000000Z-002')
    assert (occupied / 'summary.tsv').read_text() == 'prior recording'
    batch = staging / '20990103-000000Z-002'
    assert {file.name for file in batch.iterdir()} == {'events.tsv', 'summary.tsv', 'ue4ss.log', 'game.log'}
    batch_summary = (batch / 'summary.tsv').read_text()
    assert 'mode\tbatch' in batch_summary and 'events_saved\t5' in batch_summary
    with (batch / 'events.tsv').open(newline='') as file:
        rows = list(csv.DictReader(file, delimiter='\t'))
    assert all(None not in row for row in rows)
    assert rows[0]['world'] == 'PBZ_Xigu_WP' and rows[1]['value'] == 'false'
    assert rows[2]['current_index'] == '1' and rows[2]['native_return'] == 'true'
    assert rows[3]['object'] == 'Widget TestBuffBar'
    assert rows[4]['hook'] == 'HeiMoShang.Reborn.End' and rows[4]['value'] == 'false'
    lua.execute('press();save();expire();save()')
    timeout = staging / '20990103-000000Z-003'
    assert lua.eval('commands[4]').endswith('--finish 20990103-000000Z-003')
    assert 'end_reason\ttimeout' in (timeout / 'summary.tsv').read_text()

print('PASS: weapons/load/batch, pre/post and local scope, both log boundaries, event and log caps, unique staging, helper arguments, missing helper timestamp fallback, timeout, and hotkeys')
