return function(Native,P,cfg)
    local results={};local count=0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);results[#results+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local function setup()
        local serial=0;local function obj(name,fields)
            serial=serial+1;local address=serial;local o=fields or{}
            o.IsValid=function()return true end;o.GetAddress=function()return address end
            o.GetFullName=function()return 'Object '..name end;return o
        end
        FName=function(s)return {ToString=function()return s end}end
        local world=obj('World');local player=obj('Player',{AttributeSetBase={Health={CurrentValue=100},SpiritShadow={CurrentValue=8}}})
        local target=obj('Target',{AttributeSetBase={Health={CurrentValue=100}}});local decoy=obj('Decoy')
        player.GetWorld=function()return world end;target.GetWorld=player.GetWorld;player.GetDistanceTo=function()return 100 end
        local asc=obj('ASC',{GetGameplayTagCount=function()return 0 end})
        local pursuitBase=obj('/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C')
        local klass=obj('GA_TieKuangQuanTao_Execution_02_C')
        klass.IsChildOf=function(_,parent)return parent==pursuitBase end
        local weapon=obj('Weapon_TieKuangQuanTao',{ExecutionAnims={{Channel=FName('ShachiWeapon'),ExecutionType={TagName=FName('Execution.Type.Combat.ShachiWeapon.TieKuangQuanTao')},ExecutionAbility=klass}}})
        local weaponData={ShaChiWeaponType=2};local back=obj('Backpack',{CurrentShaqiWeaponIndex=0,ShaqiWeapons={'TieKuangQuanTao'},
            GetShaqiWeaponTableData=function()error('do not guess FName ABI from TypeScript string')end,
            GetShaqiWeaponTableDataByIndex=function(_,index)assert(type(index)=='number');return weaponData end})
        local calls={};local ec=obj('Execution',{CurrentExecutionInfo={Target=decoy,StartTime=-1},PlayExactExecution=function(_,data,actor,start)
            calls[#calls+1]={data=data,target=actor,start=start}
        end})
        local weapons=obj('Weapons',{GetSlotWeapons=function()return 1 end,GetCurrentWeaponIndex=function(_,tag)eq(tag.TagName:ToString(),'Weapon.Slot.Shachi');return 0 end,
            GetSlotWeapon=function(_,tag,index,out)eq(index,0);out.WeaponConfig=weapon;return true end})
        local executionClass=obj('ExecutionClass');local weaponsClass=obj('WeaponsClass');local backClass=obj('BackClass');local targetingClass=obj('TargetingClass')
        local targeting=obj('Targeting',{HasLockTarget=function()return true end,LockTarget={Component=obj('Socket',{GetOwner=function()return target end})}})
        player.GetComponentByClass=function(_,class)if class==executionClass then return ec elseif class==weaponsClass then return weapons elseif class==targetingClass then return targeting end end
        local pc=obj('PC',{Pawn=player});local gi=obj('GI',{LocalPlayers={{PlayerController=pc}}})
        package.loaded.UEHelpers={GetGameInstance=function()return gi end}
        local libs={
            ['/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C']=pursuitBase,
            ['/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary']=obj('Gas',{GetAbilitySystemComponent=function()return asc end}),
            ['/Script/Engine.Default__GameplayStatics']=obj('Statics',{GetTimeSeconds=function()return 1 end,IsGamePaused=function()return false end}),
            ['/Script/Engine.Default__SubsystemBlueprintLibrary']=obj('Subsystem',{GetWorldSubsystem=function()return back end}),
            ['/Script/PBZCombatAsset.PBZExecutionComponent']=executionClass,
            ['/Script/SGameCombatSystem.CharacterWeaponsComponent']=weaponsClass,
            ['/Script/ProjectPBZ.PBZBackPackSubsystem']=backClass,
            ['/Script/SGameCombatSystem.TargetingComponent']=targetingClass,
        }
        StaticFindObject=function(path)return libs[path]or obj(path,{GetFunctionFlags=function()return(path:find(':SetSlotWeapon',1,true)or path:find(':PlayTimeline',1,true))and 0x400 or 0 end})end
        local hooks={};RegisterHook=function(path,fn,post)
            assert(type(fn)=='function','RegisterHook pre/script callback must be a function')
            if path:find(':SetSlotWeapon',1,true)then assert(type(post)=='function')end
            hooks[path]=path:find(':PlayTimeline',1,true)and fn or post or fn;return 1,1
        end
        local n=Native.new(cfg,P);local c=n.context()
        local function ability()
            return obj('PursuitAbility',{GetClass=function()return klass end,GetAvatarActorFromActorInfo=function()return player end,
                ['Weapon Config']=weapon,['Execution Info']={Executor=player,Target=target,IsTarget=false},ActivationCount=1})
        end
        local function param(v)return {type=function()return 'RemoteUnrealParam'end,get=function()return v end}end
        return n,c,target,weapon,weaponData,calls,ec,hooks,ability,param,asc,world,weapons,back,targeting
    end
    test('直接当前槽和第一个原生武装执行项，不使用旧目标',function()
        local n,c,t,w,data,calls,ec=setup();local edge,known=n.profile(c);eq(known,true);eq(edge.id,'TieKuangQuanTao')
        local token={kind='pursuit',target=n.ref(t)};local failure
        local accepted=n.activate(c,token,edge,function(_,_,why)failure=why end)
        if accepted==false then error(failure or'request rejected before dispatch')end
        eq(accepted,'pending')
        eq(#calls,1);eq(calls[1].target,t);eq(calls[1].data.SourceObject,w);eq(calls[1].start,0)
        eq(c.pawn.AttributeSetBase.SpiritShadow.CurrentValue,8)
    end)
    test('追击资格由原生记录决定，所有武装类别使用同一规则',function()
        for kind=0,4 do
            local n,c,t,w,data=setup();data.ShaChiWeaponType=kind
            local edge,known=n.profile(c,t)
            eq(known,true);eq(edge~=nil,true);eq(n.equipped(c,edge),true)
        end
        local n,c,t,w,data,calls,ec,h,a,param,asc,world,weapons,back=setup()
        back.GetShaqiWeaponTableDataByIndex=function()error('classification is not a pursuit contract')end
        local edge,known=n.profile(c,t);eq(known,true);eq(n.equipped(c,edge),true)
    end)
    test('无追击记录是已知无适配，原生记录缺失和行布局异常仍未解析',function()
        local n,c,t,w=setup();w.ExecutionAnims={}
        local edge,known=n.profile(c,t);eq(edge,nil);eq(known,true)
        n,c,t,w=setup();w.ExecutionAnims[1].Channel=FName('Execution')
        edge,known=n.profile(c,t);eq(edge,nil);eq(known,true)
        n,c,t,w=setup();w.ExecutionAnims[1].ExecutionAbility.IsChildOf=function()return false end
        edge,known=n.profile(c,t);eq(edge,nil);eq(known,true)
        n,c,t,w=setup();w.ExecutionAnims[1].ExecutionAbility=nil
        edge,known=n.profile(c,t);eq(edge,nil);eq(known,false)
        n,c,t,w=setup();w.ExecutionAnims[2]=w.ExecutionAnims[1]
        edge,known=n.profile(c,t);eq(edge,nil);eq(known,false)
    end)
    local function branchRow(kind,class)
        return {Channel=FName('ShachiWeapon'),ExecutionType={TagName=FName('Execution.Type.'..kind)},ExecutionAbility=class}
    end
    local function setConfigPath(weapon,dir,name)
        local path='/PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/'..dir..'/'..name..'.'..name
        weapon.GetFullName=function()return 'Object '..path end
    end
    test('妙手飞刀两种配置按原生宗师目标类别选择近程，其余使用远程',function()
        for _,variant in ipairs({'Weapon_MiaoShouFeiDao','Weapon_MiaoShouFeiDao_Evlotion'})do
            local n,c,t,w,data,calls,ec,h,make,param,asc=setup();data.ShaChiWeaponType=1
            setConfigPath(w,'MiaoShouFeiDao',variant)
            local remoteClass=w.ExecutionAnims[1].ExecutionAbility
            local closeClass={}
            for k,v in pairs(remoteClass)do closeClass[k]=v end
            closeClass.GetFullName=function()return 'Object GA_MiaoShouFeiDao_Execution_Close_C'end
            local suffix=variant=='Weapon_MiaoShouFeiDao_Evlotion' and '.Remote' or ''
            w.ExecutionAnims={
                branchRow('CombatFar.ShachiWeapon.MiaoShouFeiDao'..suffix,remoteClass),
                branchRow('Combat.ShachiWeapon.MiaoShouFeiDao',closeClass),
            }
            asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterType.Category.Master' and 1 or 0 end
            local near,known=n.profile(c,t)
            eq(known,true);eq(near and n.resolve(near.execution),closeClass)
            asc.GetGameplayTagCount=function()return 0 end
            local far=n.profile(c,t)
            eq(far and n.resolve(far.execution),remoteClass)
            local results={}
            eq(n.activate(c,{kind='pursuit',target=n.ref(t)},far,function(result)results[#results+1]=result end),'pending')
            eq(calls[1].data.ExecutionAbility,remoteClass);eq(calls[1].data.SourceObject,w);eq(calls[1].target,t)
            local prefix='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:'
            local ability=make()
            h[prefix..'K2_ActivateAbility'](param(ability));eq(results[1],'started')
            h[prefix..'K2_OnEndAbility'](param(ability),param(false));eq(results[2],true)
        end
    end)
    test('血滴子游龙叉用原生气劲流转行，虎炮用破防追击行',function()
        local cases={
            {'XueDiZi','CombatFar.ShachiWeapon.XueDiZi..Normal','CombatFar.ShachiWeapon.XueDiZi..ShaChi',2},
            {'YouLongCha','CombatFar.ShachiWeapon.YouLongCha.UnderWater','CombatFar.ShachiWeapon.YouLongCha.ShaChi',2},
            {'TigerCannon','Combat.ShachiWeapon.TigerCannon.Execution','Combat.ShachiWeapon.TigerCannon.Counter',1},
        }
        for _,case in ipairs(cases)do
            local n,c,t,w=setup();setConfigPath(w,case[1],'Weapon_'..case[1])
            local class=w.ExecutionAnims[1].ExecutionAbility
            w.ExecutionAnims={branchRow(case[2],class),branchRow(case[3],class)}
            local edge,known=n.profile(c,t);eq(known,true);eq(edge and edge.type,'Execution.Type.'..case[1+case[4]])
            w.ExecutionAnims[case[4]].ExecutionType.TagName=FName('Execution.Type.Combat.ShachiWeapon.Other')
            edge,known=n.profile(c,t);eq(edge,nil);eq(known,false)
        end
        local n,c,t,w=setup();setConfigPath(w,'YouLongCha','Weapon_YouLongCha_Interact')
        w.ExecutionAnims[1].ExecutionType.TagName=FName('Execution.Type.CombatFar.ShachiWeapon.YouLongCha')
        local edge,known=n.profile(c,t);eq(edge,nil);eq(known,true)
    end)
    test('Native前置检查排除死亡无敌跨世界超距与自己',function()
        local n,c,t,w,d,calls,ec,h,a,param,asc=setup();eq(n.validTarget(c,t),true)
        t.AttributeSetBase.Health.CurrentValue=0;eq(n.validTarget(c,t),false);t.AttributeSetBase.Health.CurrentValue=100
        asc.GetGameplayTagCount=function()return 1 end;eq(n.validTarget(c,t),false);asc.GetGameplayTagCount=function()return 0 end
        c.pawn.GetDistanceTo=function()return cfg.pursuitRange+1 end;eq(n.validTarget(c,t),false)
        c.pawn.GetDistanceTo=function()return 100 end;t.GetWorld=function()return c.pawn end;eq(n.validTarget(c,t),false)
        eq(n.validTarget(c,c.pawn),false)
    end)
    test('实际适配器回调只认同目标同配置同类同代次',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c);local got={}
        n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(...)got[#got+1]={...}end)
        local a=make();local prefix='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:'
        a['Execution Info'].Target=c.pawn;h[prefix..'K2_ActivateAbility'](param(a));eq(#got,0)
        a['Execution Info'].Target=t;h[prefix..'K2_ActivateAbility'](param(a));eq(got[1][1],'started')
        a.ActivationCount=2;h[prefix..'K2_OnEndAbility'](param(a),param(false));eq(#got,1)
        a.ActivationCount=1;h[prefix..'K2_OnEndAbility'](param(a),param(false));eq(got[2][1],true);eq(n.pursuit.pending,nil)
        eq(n.unwrap(param(false)),false)
    end)
    test('原生暗源降低会报错，不能被当作免费成功',function()
        local n,c,t,w,d,calls,ec=setup();local edge=n.profile(c)
        local audit={}
        n.log=function(message)audit[#audit+1]=message end
        ec.PlayExactExecution=function()c.pawn.AttributeSetBase.SpiritShadow.CurrentValue=7 end
        local ok=pcall(n.dispatch,c,t,edge,{})
        eq(ok,false)
        eq(audit[1]:find('before=8 after=7',1,true)~=nil,true)
        eq(c.pawn.AttributeSetBase.SpiritShadow.CurrentValue,7)
    end)
    test('暂停菜单中拒绝追击，不调用原生执行入口',function()
        local n,c,t,w,d,calls=setup();local edge=n.profile(c)
        n.find('/Script/Engine.Default__GameplayStatics').IsGamePaused=function()return true end
        eq(pcall(n.dispatch,c,t,edge,{}),false);eq(#calls,0)
    end)
    test('QTE先取消本地动作再播放追击，校验失败时不取消动作',function()
        local n,c,t,w,d,calls,ec,h,make=setup();local edge=n.profile(c)
        local action=make();action.bIsActive=true;action.bIsCancelable=false
        function action:SetCanBeCanceled(value)self.bIsCancelable=value end
        local cancellations=0
        function action:K2_CancelAbility()
            eq(self.bIsCancelable,true);eq(#calls,0)
            self.bIsActive=false;cancellations=cancellations+1
        end
        c.asc.LocalAnimMontageInfo={AnimatingAbility=action}
        local request={serial=1,token={interruptCurrent=true}}
        t.AttributeSetBase.Health.CurrentValue=0
        eq(pcall(n.dispatch,c,t,edge,request),false);eq(cancellations,0)
        t.AttributeSetBase.Health.CurrentValue=100
        n.dispatch(c,t,edge,request);eq(cancellations,1);eq(#calls,1)
    end)
    test('取消未生效时还原本次动作的原生可取消状态',function()
        local n,c,t,w,d,calls,ec,h,make=setup()
        local action=make();action.bIsActive=true;action.bIsCancelable=false
        function action:SetCanBeCanceled(value)self.bIsCancelable=value end
        function action:K2_CancelAbility()eq(self.bIsCancelable,true)end
        eq(n.forceCancelAction(c,action),false);eq(action.bIsCancelable,false)
        action.GetAvatarActorFromActorInfo=function()return t end
        action.K2_CancelAbility=function()error('foreign ability')end
        eq(n.forceCancelAction(c,action),false);eq(action.bIsCancelable,false)
    end)
    test('强制追击可取消已绑定的本地施放方，拒绝玩家作为受方的演出',function()
        local n,c,t,w,d,calls,ec,h,make=setup()
        local action=make()
        local edge=n.profile(c)
        local busy,cancellations=true,0
        c.asc.GetGameplayTagCount=function(_,tag)
            return busy and tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0
        end
        local gas=n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        function gas:GetGameplayAbilityFromSpecHandle(asc,handle)
            eq(asc,c.asc);eq(handle.Handle,7)
            return action
        end
        action.bIsActive=true
        function action:K2_CancelAbility()
            cancellations=cancellations+1;self.bIsActive=false;busy=false
        end
        local request={serial=1,token={interruptCurrent=true}}
        ec.CurrentExecutionInfo={Executor=t,Target=c.pawn,IsTarget=true,ExecutionHandle={Handle=7}}
        eq(pcall(n.dispatch,c,t,edge,request),false);eq(cancellations,0);eq(#calls,0)
        ec.CurrentExecutionInfo={Executor=c.pawn,Target=t,IsTarget=false,ExecutionHandle={Handle=7}}
        n.dispatch(c,t,edge,request);eq(cancellations,1);eq(#calls,1);eq(n.executionBusy(c),false)
    end)
    test('单独的演出标签不拦截当前本地动作的打断和实战追击',function()
        local n,c,t,w,d,calls,ec,h,make=setup()
        local edge=n.profile(c)
        c.asc.GetGameplayTagCount=function(_,tag)
            return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0
        end
        local action=make()
        action.bIsActive=true
        function action:K2_CancelAbility()self.bIsActive=false end
        c.asc.LocalAnimMontageInfo={AnimatingAbility=action}
        eq(pcall(n.dispatch,c,t,edge,{}),false);eq(action.bIsActive,true);eq(#calls,0)
        n.dispatch(c,t,edge,{serial=1,token={interruptCurrent=true}})
        eq(action.bIsActive,false);eq(#calls,1);eq(calls[1].target,t)
    end)
    test('读档装备事件可在直接输出 getter 不可用时提供已确认配置',function()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back=setup()
        weapons.GetOwner=function()return c.pawn end
        weapons.GetSlotWeapon=function()return false end
        n.install()
        h['/Script/SGameCombatSystem.CharacterWeaponsComponent:SetSlotWeapon'](param(weapons),param({TagName=FName('Weapon.Slot.Shachi')}),param(0),param(w))
        local edge,known=n.profile(c);eq(known,true);eq(edge.id,'TieKuangQuanTao');eq(n.equipped(c,edge),true)
        c.scope='other';edge,known=n.profile(c);eq(edge,nil);eq(known,false)
    end)
    test('当前槽无追击记录时按原生下一槽索引回退，当前槽有记录时优先当前槽',function()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back=setup()
        back.ShaqiWeapons={'Other','TieKuangQuanTao'}
        back.GetShaqiWeaponTableDataByIndex=function(_,index)assert(type(index)=='number');return {ShaChiWeaponType=index==0 and 0 or 2}end
        weapons.GetNextWeaponIndex=function()return 1 end
        weapons.GetSlotWeapons=function()return 0 end -- not used as authoritative equipped count
        local unsupported={ExecutionAnims={},IsValid=w.IsValid,GetAddress=function()return 100 end,GetFullName=function()return 'Object Summon'end}
        weapons.GetSlotWeapon=function(_,tag,index,out)out.WeaponConfig=index==0 and unsupported or w;return true end
        local edge,known=n.profile(c);eq(known,true);eq(edge.slot,1);eq(edge.id,'TieKuangQuanTao')
        eq(n.validTarget(c,n.ref(t)),true)
        unsupported.ExecutionAnims=w.ExecutionAnims
        edge,known=n.profile(c);eq(known,true);eq(edge.slot,0);eq(edge.id,'Other')
    end)
    test('原生槽和背包均为空且确认已持灵蛇时，允许无武装补偿',function()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back=setup()
        back.ShaqiWeapons={}
        weapons.GetSlotWeapons=function()return 0 end
        weapons.GetCurrentWeaponIndex=function()return -1 end
        local edge,known=n.profile(c);eq(edge,nil);eq(known,false)
        n.softSword=function()return true end
        edge,known=n.profile(c);eq(edge,nil);eq(known,true)
        back.ShaqiWeapons={'None',''}
        edge,known=n.profile(c);eq(edge,nil);eq(known,true)
    end)
    test('单次验收从锁定插槽直接取得目标，失败保留具体原因',function()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back,targeting=setup()
        eq(n.lockedTarget(c),t)
        c.pawn.GetDistanceTo=function()return cfg.pursuitRange+1 end
        local ok,why=n.validTarget(c,t);eq(ok,false);eq(type(why),'string');eq(n.lockedTarget(c),nil)
        targeting.HasLockTarget=function()return false end;eq(n.lockedTarget(c),nil)
    end)
    test('相同配置在背包ID提交变化后重新生成身份',function()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back=setup()
        local first=n.profile(c);back.ShaqiWeapons[1]='OtherId';local second=n.profile(c)
        eq(first.id,'TieKuangQuanTao');eq(second.id,'OtherId');eq(n.equipped(c,first),false)
    end)
    test('时间线确认同类同目标，基类结束可结算且拒绝错误来源',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c);local got={}
        n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(...)got[#got+1]={...}end)
        local a=make();a['Weapon Config']=c.pawn
        h['/Script/LegoAbility.LegoAbility:PlayTimeline'](param(a));eq(#got,0);eq(n.pursuit.pending.lastReject,'weapon source')
        a['Weapon Config']=w;h['/Script/LegoAbility.LegoAbility:PlayTimeline'](param(a));eq(got[1][1],'started')
        h['/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'](param(a),param(false))
        eq(got[2][1],true);eq(n.pursuit.pending,nil)
    end)
    test('原生弱引用执行者与目标先解包，再严格核对并正常结算',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c);local got={}
        local function weak(o)return {type=function()return 'FWeakObjectPtr'end,Get=function()return o end}end
        ec.PlayExactExecution=function(_,data,target)
            ec.CurrentExecutionInfo={Target=weak(target),Executor=weak(c.pawn)}
        end
        n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(...)got[#got+1]={...}end)
        local a=make();a['Execution Info'].Executor=weak(c.pawn);a['Execution Info'].Target=weak(c.pawn)
        local root='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:'
        h[root..'K2_ActivateAbility'](param(a));eq(#got,0);eq(n.pursuit.pending.lastReject,'target')
        a['Execution Info'].Target=weak(t);h[root..'K2_ActivateAbility'](param(a));eq(got[1][1],'started')
        h[root..'K2_OnEndAbility'](param(a),param(false));eq(got[2][1],true);eq(n.pursuit.pending,nil)
        eq(n.object(param(weak(t))),t);eq(n.object(weak(nil)),nil)
    end)
    local function completedSetup(cancelled)
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c)
        local play=ec.PlayExactExecution
        ec.PlayExactExecution=function(self,data,target,start)
            play(self,data,target,start)
            self.CurrentExecutionInfo={Executor=c.pawn,Target=target,IsTarget=false,StartTime=0,ExecutionHandle={Handle=206}}
        end
        local results={}
        n.activate(c,{kind='pursuit',target=n.ref(t),interruptCurrent=true},edge,function(...)results[#results+1]={...}end)
        local a=make();a.bIsActive=true
        a['Execution Info'].ExecutionHandle={Handle=206};a['Execution Info'].StartTime=0
        h['/Script/LegoAbility.LegoAbility:PlayTimeline'](param(a))
        eq(n.pursuit.pending.started,true)
        a.bIsActive=false
        h['/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'](param(a),param(cancelled==true))
        eq(n.pursuit.pending,nil)
        c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0 end
        local gas=n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        gas.GetGameplayAbilityFromSpecHandle=function()return nil end
        return n,c,t,edge,calls,ec,a,results
    end
    test('正常结束的同一演出记录在句柄移除后允许再次追击',function()
        local n,c,t,edge,calls,ec,a=completedSetup()
        a.IsValid=function()return false end -- Native end was observed before the instance expired.
        n.dispatch(c,t,edge,{serial=2,token={interruptCurrent=true}})
        eq(#calls,2);eq(calls[2].target,t);eq(n.completedPair,nil)
        -- Missing handles are now permissive even without another completion.
        eq(pcall(n.dispatch,c,t,edge,{serial=3,token={interruptCurrent=true}}),true)
        eq(#calls,3)
    end)
    test('未解析句柄不依赖旧结束记录，玩家受方仍拒绝',function()
        for _,change in ipairs({'handle','time','component','target','target_side','reactivated'})do
            local n,c,t,edge,calls,ec,a=completedSetup()
            if change=='handle'then ec.CurrentExecutionInfo.ExecutionHandle.Handle=207
            elseif change=='time'then ec.CurrentExecutionInfo.StartTime=1
            elseif change=='component'then ec.GetAddress=function()return 999 end
            elseif change=='target'then ec.CurrentExecutionInfo.Target=a
            elseif change=='target_side'then ec.CurrentExecutionInfo.IsTarget=true;ec.CurrentExecutionInfo.Executor=t;ec.CurrentExecutionInfo.Target=c.pawn
            else a.bIsActive=true;a.ActivationCount=a.ActivationCount+1 end
            local ok,why=pcall(n.dispatch,c,t,edge,{serial=2,token={interruptCurrent=true}})
            if change=='target_side'then
                eq(ok,false);eq(why,'active execution pair has no local executor ability');eq(#calls,1)
            else eq(ok,true);eq(#calls,2)end
        end
    end)
    test('原生结束早于派发返回且句柄随后写入时仍记录同一施放',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c)
        local a=make();a.bIsActive=true
        setmetatable(a['Execution Info'],{__index=function(_,key)
            if key=='ExecutionHandle'then error('ability never receives the component handle')end
        end})
        local root='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:'
        local play=ec.PlayExactExecution
        ec.PlayExactExecution=function(self,data,target,start)
            play(self,data,target,start)
            h[root..'K2_ActivateAbility'](param(a))
            eq(n.pursuit.pending.started,true)
            a.bIsActive=false
            h[root..'K2_OnEndAbility'](param(a),param(true))
            eq(n.pursuit.pending,nil);eq(n.completedPair,nil)
            self.CurrentExecutionInfo={Executor=c.pawn,Target=target,IsTarget=false,StartTime=0,ExecutionHandle={Handle=206}}
        end
        n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function()end)
        eq(n.completedPair.handle,206)
    end)
    test('已确认起手的原生取消结束也可识别其旧记录并保留原结算',function()
        local n,c,t,edge,calls,ec,a,results=completedSetup(true)
        eq(results[1][1],'started');eq(results[2][1],false);eq(results[2][4],true)
        n.dispatch(c,t,edge,{serial=2,token={interruptCurrent=true}})
        eq(#calls,2);eq(n.completedPair,nil)
    end)
    test('生命周期清理移除已确认的旧记录资格',function()
        local n,c,t,edge,calls
        for _,change in ipairs({'unbound','scope','clock','restore'})do
            n,c,t,edge,calls=completedSetup()
            if change=='unbound'then n.update(nil)
            elseif change=='scope'then n.update({alive=true,scope='new',now=c.now})
            elseif change=='clock'then c.now=c.now-1;n.update(c)
            else n.restore(c)end
            eq(n.completedPair,nil)
        end
    end)
    test('执行组件记录读取失败不取消已发出的追击或冒充原生结束',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c)
        local play=ec.PlayExactExecution
        ec.PlayExactExecution=function(self,data,target,start)
            play(self,data,target,start)
            self.CurrentExecutionInfo=setmetatable({Executor=c.pawn,Target=target,IsTarget=false},
                {__index=function(_,key)if key=='ExecutionHandle'then error('optional component record unreadable')end end})
        end
        local results={}
        eq(n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(...)results[#results+1]={...}end),'pending')
        eq(#calls,1);eq(n.completedPair,nil)
        local a=make();a.bIsActive=true
        h['/Script/LegoAbility.LegoAbility:PlayTimeline'](param(a))
        eq(n.pursuit.pending.started,true);eq(n.completedPair,nil)
        a.bIsActive=false
        h['/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'](param(a),param(false))
        eq(results[2][1],true);eq(n.completedPair,nil)
    end)
    test('配对演出拒绝仅输出分支与序号且不取消或派发',function()
        for _,reason in ipairs({'player_is_target','invalid_execution_handle','execution_ability_avatar_mismatch'})do
            local n,c,t,w,d,calls,ec,h,make=setup();local edge=n.profile(c)
            local output={};n.log=function(s)output[#output+1]=s end
            c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0 end
            local a=make();a.bIsActive=true
            a.GetAvatarActorFromActorInfo=function()return t end
            local gas=n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
            gas.GetGameplayAbilityFromSpecHandle=function()if reason~='execution_ability_unresolved' then return a end end
            ec.CurrentExecutionInfo={Executor=c.pawn,Target=t,IsTarget=false,StartTime=-1,
                ExecutionHandle={Handle=reason=='invalid_execution_handle' and -1 or 7}}
            if reason=='player_is_target' then ec.CurrentExecutionInfo={Executor=t,Target=c.pawn,IsTarget=true,StartTime=-1,ExecutionHandle={Handle=7}}end
            local cancelled=0
            c.asc.LocalAnimMontageInfo={AnimatingAbility=a}
            a.K2_CancelAbility=function()cancelled=cancelled+1 end
            local ok,why=pcall(n.dispatch,c,t,edge,{serial=42,token={interruptCurrent=true}})
            eq(ok,false);eq(tostring(why):find('active execution pair has no local executor ability',1,true)~=nil,true)
            eq(#calls,0);eq(cancelled,0);eq(c.pawn.AttributeSetBase.SpiritShadow.CurrentValue,8)
            eq(#output,1);eq(output[1]:find('reason='..reason,1,true)~=nil,true)
            eq(output[1]:find('serial=42',1,true)~=nil,true)
        end
    end)
    test('未解析句柄放行仍不读取失效能力或蒙太奇对象的成员',function()
        local n,c,t,w,d,calls,ec=setup();local edge=n.profile(c)
        local unsafeReads=0
        local invalid=setmetatable({
            IsValid=function()return false end,
            type=function()return 'UObject'end,
        },{__index=function(_,key)
            unsafeReads=unsafeReads+1
            error('invalid native member access: '..key)
        end})
        local output={};n.log=function(s)output[#output+1]=s end
        c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0 end
        local gas=n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        gas.GetGameplayAbilityFromSpecHandle=function()return invalid end
        ec.CurrentExecutionInfo={Executor=c.pawn,Target=t,IsTarget=false,StartTime=-1,ExecutionHandle={Handle=7}}
        c.asc.LocalAnimMontageInfo={AnimatingAbility=invalid,AnimMontage=invalid}
        local ok,why=pcall(n.dispatch,c,t,edge,{serial=45,target=n.ref(t),token={interruptCurrent=true}})
        eq(ok,true)
        eq(unsafeReads,0);eq(#calls,1);eq(#output,1)
        eq(output[1]:find('PURSUIT RESOURCE dispatch serial=45',1,true)~=nil,true)
    end)
    test('拒绝路径不再读取蒙太奇类且不取消其他动作',function()
        local n,c,t,w,d,calls,ec,h,make=setup();local edge=n.profile(c)
        local output={};n.log=function(s)output[#output+1]=s end
        c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform' and 1 or 0 end
        ec.CurrentExecutionInfo={Executor=c.pawn,Target=t,IsTarget=false,ExecutionHandle={Handle=-1}}
        local a=make();a.bIsActive=true
        a.GetClass=function()error('fixture diagnostic read error')end
        a.K2_CancelAbility=function()error('must not cancel')end
        c.asc.LocalAnimMontageInfo={AnimatingAbility=a}
        local ok,why=pcall(n.dispatch,c,t,edge,{serial=43,token={interruptCurrent=true}})
        eq(ok,false);eq(why,'active execution pair has no local executor ability');eq(#calls,0)
        eq(#output,1);eq(output[1]:find('reason=invalid_execution_handle',1,true)~=nil,true)
    end)
    test('未解析句柄连续三次仍可派发，缺原生起手确认不会当作成功',function()
        local n,c,t,w,d,calls,ec=setup();local edge=n.profile(c)
        c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform'and 1 or 0 end
        n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary').GetGameplayAbilityFromSpecHandle=function()return nil end
        local record={Executor=c.pawn,Target=t,IsTarget=false,StartTime=0,ExecutionHandle={Handle=207}}
        ec.CurrentExecutionInfo=record
        local output={};n.log=function(s)output[#output+1]=s end
        for i=1,3 do
            local got={}
            eq(n.activate(c,{kind='pursuit',target=n.ref(t),interruptCurrent=true},edge,function(...)got[#got+1]={...}end),'pending')
            eq(#calls,i);eq(#got,0);eq(ec.CurrentExecutionInfo,record)
            eq(n.executionBusy(c),true);eq(c.pawn.AttributeSetBase.SpiritShadow.CurrentValue,8)
            c.now=c.now+1.01;n.update(c)
            eq(n.pursuit.pending,nil);eq(got[1][1],false);eq(got[1][3],'activation unconfirmed')
        end
        eq(#output,3)
        for i,message in ipairs(output)do
            eq(message:find('PURSUIT RESOURCE dispatch serial='..i,1,true)~=nil,true)
            eq(message:find('before=8 after=8',1,true)~=nil,true)
        end
    end)
    test('未解析句柄仅在显式追击交接放行，仍取消可确认本地动作且重验演出归属',function()
        for _,kind in ipairs({'local','foreign','refuses_cancel','becomes_target','becomes_resolved'})do
            local n,c,t,w,d,calls,ec,h,make=setup();local edge=n.profile(c)
            c.asc.GetGameplayTagCount=function(_,tag)return tag.TagName:ToString()=='CharacterState.AbilityState.InSpecialPerform'and 1 or 0 end
            local gas=n.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
            gas.GetGameplayAbilityFromSpecHandle=function()return nil end
            ec.CurrentExecutionInfo={Executor=c.pawn,Target=t,IsTarget=false,StartTime=0,ExecutionHandle={Handle=207}}
            local a=make();a.bIsActive=true;a.bIsCancelable=true
            local cancelled=0
            if kind=='foreign'then a.GetAvatarActorFromActorInfo=function()return t end end
            a.K2_CancelAbility=function()
                cancelled=cancelled+1
                if kind~='refuses_cancel'then a.bIsActive=false end
                if kind=='becomes_target'then ec.CurrentExecutionInfo={Executor=t,Target=c.pawn,IsTarget=true}end
                if kind=='becomes_resolved'then
                    local nextAbility=make();nextAbility.bIsActive=true
                    gas.GetGameplayAbilityFromSpecHandle=function()return nextAbility end
                end
            end
            c.asc.LocalAnimMontageInfo={AnimatingAbility=a}
            eq(pcall(n.dispatch,c,t,edge,{}),false);eq(#calls,0);eq(cancelled,0)
            local ok=pcall(n.dispatch,c,t,edge,{serial=1,token={interruptCurrent=true}})
            if kind=='local'or kind=='foreign'then eq(ok,true);eq(#calls,1)
            else eq(ok,false);eq(#calls,0)end
            eq(cancelled,kind=='foreign'and 0 or 1)
        end
    end)
    test('暗源核验复用已读值，正常派发只记录本次调用及其前后值',function()
        local n,c,t,edge,calls=completedSetup()
        local output={};n.log=function(message)output[#output+1]=message end
        n.dispatch(c,t,edge,{serial=44,target=n.ref(t),token={interruptCurrent=true}})
        eq(#calls,2);eq(#output,1)
        eq(output[1]:find('PURSUIT RESOURCE dispatch serial=44',1,true)~=nil,true)
        eq(output[1]:find('before=8 after=8',1,true)~=nil,true)
    end)
    local function thunderSetup()
        local n,c,t,w,d,calls,ec,h,make,param,asc,world,weapons,back=setup()
        local cls=w.ExecutionAnims[1].ExecutionAbility
        cls.GetFullName=function()return 'Class /PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/ThunderSpear/GA_ThunderSpear_Execution.GA_ThunderSpear_Execution_C'end
        w.GetFullName=function()return 'Config /PBZCombatAsset/ActorData/Players/Hun/ShaqiWeapon/ThunderSpear/Weapon_ThunderSpear.Weapon_ThunderSpear'end
        w.ExecutionAnims[1].ExecutionType.TagName=FName('Execution.Type.Combat.ShachiWeapon.ThunderSpear')
        back.ShaqiWeapons[1]='ThunderSpear'
        return n,c,t,w,calls,ec,h,make,param
    end
    test('雷霆枪指定追击从已核对主动画起点发起，保留同目标来源及原生确认',function()
        local n,c,t,w,calls,ec,h,make,param=thunderSetup();local edge,known=n.profile(c);eq(known,true)
        local events={}
        eq(n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(v)events[#events+1]=v end),'pending')
        eq(#calls,1);eq(calls[1].start,1.2160954);eq(calls[1].target,t);eq(calls[1].data.SourceObject,w)
        eq(#events,0);eq(c.pawn.AttributeSetBase.SpiritShadow.CurrentValue,8)
        local a=make();h['/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:K2_ActivateAbility'](param(a))
        eq(events[1],'started')
    end)
    test('雷霆枪偏移只允许已核对配置类型与无受方组合，异常不取消当前动作',function()
        for _,kind in ipairs({'source','type','executed'})do
            local n,c,t,w,calls=thunderSetup()
            if kind=='source'then w.GetFullName=function()return 'Config another weapon'end end
            if kind=='type'then w.ExecutionAnims[1].ExecutionType.TagName=FName('Execution.Type.Combat.ShachiWeapon.Other')end
            if kind=='executed'then w.ExecutionAnims[1].ExecutedAbility=w end
            local edge=n.profile(c);local cancelled=0
            c.asc.LocalAnimMontageInfo={AnimatingAbility={}}
            n.forceCancelAction=function()cancelled=cancelled+1;return true end
            local reason
            eq(n.activate(c,{kind='pursuit',target=n.ref(t),interruptCurrent=true},edge,function(_,_,v)reason=v end),false)
            eq(#calls,0);eq(cancelled,0);eq(type(reason),'string')
        end
    end)
    test('取消追击也观察暗源，诊断异常不会阻止原生确认或结束结算',function()
        local n,c,t,w,d,calls,ec,h,make,param=setup();local edge=n.profile(c)
        local events,observed={},{}
        n.resourceTrace={timeline=function()error('fixture diagnostic exception')end,
            ended=function(_,context,r,cancelled)
                observed={value=context.pawn.AttributeSetBase.SpiritShadow.CurrentValue,cancelled=cancelled}
                error('fixture end diagnostic exception')
            end}
        eq(n.activate(c,{kind='pursuit',target=n.ref(t)},edge,function(value)events[#events+1]=value end),'pending')
        local a=make()
        h['/Script/LegoAbility.LegoAbility:PlayTimeline'](param(a))
        eq(events[1],'started')
        c.pawn.AttributeSetBase.SpiritShadow.CurrentValue=7
        h['/MagCombatAbilities/Abilities/BP_ActionAbilityBase.BP_ActionAbilityBase_C:K2_OnEndAbility'](param(a),param(true))
        eq(events[2],false);eq(n.pursuit.pending,nil)
        eq(observed.value,7);eq(observed.cancelled,true)
    end)
    return results,count
end
