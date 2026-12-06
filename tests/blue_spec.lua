return function(Blue,Core,cfg)
    local rows,count={},0
    local function eq(a,b)
        count=count+1
        assert(a==b,tostring(a)..' ~= '..tostring(b))
    end
    local function test(name,fn)
        local ok,err=pcall(fn)
        rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err) or nil}
    end
    local function setup()
        FName=function(name)return name end
        local WEAPONS='/Script/SGameCombatSystem.CharacterWeaponsComponent:'
        local PHASE='/MagCombatAbilities/Actions/GAAction_ActionPhase.GAAction_ActionPhase_C:Received_ActionBegin'
        local SWT='/PBZCombatAsset/ActorData/Players/Hun/Abilities/HeiMoShang/GA_Hun_HeiMoShang_SWT.GA_Hun_HeiMoShang_SWT_C:'
        local MAIN={TagName='Weapon.Slot.Main'}
        local sword={path='/PBZCombatAsset/ActorData/Players/Hun/Weapon/SlitheringSword/Weapon_Hun_SlitheringSword.Weapon_Hun_SlitheringSword'}
        local other={path='Other'}
        local h={slots={[0]=sword,[1]=other},index=0,hooks={},logs={}}
        RegisterHook=function(path,pre,post)h.hooks[path]={pre=pre,post=post}end
        local c={scope='local',alive=true,now=1,pawn={},asc={LocalAnimMontageInfo={}}}
        local component={
            GetOwner=function()return c.pawn end,
            GetCurrentWeaponIndex=function()return h.index end,
            GetSlotWeapons=function()return h.slotCount or 2 end,
            GetSlotWeapon=function(_,_,index,out)out.WeaponConfig=h.slots[index];return out.WeaponConfig~=nil end,
            GetChangeWeaponAbilityWeapon=function(_,_,tag,config,index)
                tag.OutSlotTag=MAIN;config.WeaponConfig=other;index.Index=1
            end,
            GetAbilityWeapon=function(_,ability,tag,_,config,index)
                tag.OutSlotTag=ability.mappedSlot;config.WeaponConfig=ability.mappedWeapon;index.Index=ability.mappedIndex
            end,
        }
        local state=Core.new(cfg)
        state:reset('fixture',c.scope)
        state.energy=300;state.goldRuntimeReady=false
        state:advance(1)
        state:beginCounter('cast')
        state:counterSuccess('cast',{},true)
        state.counter.blueChoice={}
        state:finishCounter('cast',false)
        local w={armed=true,core=state}
        function w:offerBlueSwitch()return state:blueOffer()end
        function w:commitBlueSwitch(_,candidate,offer,weapon)
            eq(candidate,state);return state:confirmBlueSwitch(offer,weapon)
        end
        local n={
            unwrap=function(v)return v end,object=function(v)return v end,
            valid=function(v)return v~=nil end,path=function(obj)return obj and obj.path end,
            ref=function(obj)return obj and {object=obj,path=obj.path} end,
            resolve=function(r)return r and r.object end,
            sameRef=function(r,o)return r~=nil and r.object==o end,
            text=function(x)return x end,context=function()return c end,
            log=function(line)h.logs[#h.logs+1]=line end,
            find=function(path)return{path=path,GetFunctionFlags=function()
                return (path==PHASE or path:find(':K2_',1,true)) and 0 or 0x400
            end}end,
        }
        local blue=Blue.new(n,w);blue:install()
        eq(blue.ready,true)
        function h:change(request,index,returned,tag)
            local hook=self.hooks[WEAPONS..'SetCurrentWeapon']
            hook.pre(component,tag or MAIN,request)
            self.index=index
            hook.post(component,returned,tag or MAIN,request)
        end
        function h:replace(index,config)
            self.slots[index]=config
            self.hooks[WEAPONS..'SetSlotWeapon'].post(component,MAIN,index,config)
        end
        local function ability(name,source,root,base)
            local timeline={GetFName=function()return h.failed and 'Failed' or 'Main' end}
            local a={bIsActive=true,ActivationCount=5,avatar=c.pawn,timeline=timeline,config=source or other}
            function a:GetAvatarActorFromActorInfo()return self.avatar end
            function a:GetClass()
                local weapon=root or 'Other/Attack'
                local asset='GA_Hun_'..weapon:match('^[^/]+')..'_'..name
                return {path='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'..weapon..'/'..asset..'.'..asset..'_C'}
            end
            function a:GetCurrentSourceObject()return self.config end
            function a:IsA(class)return base and class.path:match('%.([^%.]+)_C$')==base end
            function a:GetPlayTimelineTask()return {Timeline=timeline} end
            return a
        end
        function h:phase(a,timeline)
            self.hooks[PHASE].pre({GetAbility=function()return a end,GetTimeline=function()return timeline or a.timeline end})
        end
        function h:nativeSwitchEvent(event,a)
            self.hooks[SWT..event].pre(a)
        end
        function h:damage(a)
            return blue:damageMultipliers(c,a)
        end
        h.c=c;h.blue=blue;h.state=state;h.other=other;h.sword=sword
        h.attack=ability('A1');h.switch=ability('SWT');h.wrong=ability('A1',sword)
        h.blackAttack=ability('A',other,'HeiMoShang','BP_LightAttack_Base')
        h.blackDash=ability('Dash',other,'HeiMoShang')
        -- GA_Hun_YanYueDao_C derives from BP_Hun_Long_C_Base, BP_C_Base and BP_CombatArt_Base.
        h.combatArt=ability('C',other,'YanYueDao','BP_CombatArt_Base')
        h.mainSlot=MAIN
        return h
    end
    test('真实主槽切换才确认转蓝，再切刀立刻取消',function()
        local h=setup()
        h:change(0,0,true)
        h:change(1,0,true)
        h:change(1,0,false)
        h:change(1,0,true,{TagName='Weapon.Slot.Shachi'})
        eq(h.blue:activeState(),nil);eq(h.state.mode,'purple');eq(h.state.energy,300)
        h:change(1,1,true)
        eq(h.blue:activeState(),h.state);eq(h.state.mode,'blue_pending');eq(h.state.energy,300)
        h:change(1,1,false)
        eq(h.state.mode,'blue_pending')
        h:change(0,0,true)
        eq(h.blue:activeState(),nil);eq(h.state.mode,'purple');eq(h.state.energy,0)
    end)
    test('切手技吃倍率但不启动，首招同帧三个伤害通道倍率生效',function()
        local h=setup();h:change(1,1,true)
        h.switch.config=nil
        h:phase(h.switch)
        local hp,shachi,_,kind=h:damage(h.switch)
        eq(hp,1.5);eq(shachi,1.5);eq(kind,'switch');eq(h.state.mode,'blue_pending')
        eq(h:damage(h.wrong),nil);eq(h.state.mode,'blue_pending')
        h.failed=true;eq(h:damage(h.attack),nil)
        h.failed=false
        local firstHp,firstShachi,_,firstKind=h:damage(h.attack)
        eq(h.state.mode,'blue_active')
        eq(firstHp,1.5);eq(firstShachi,1.5);eq(firstKind,'attack')
        eq(h:damage(h.attack),1.5)
        h.c.now=h.c.now+cfg.blueDrainSeconds/2;h.blue:update(h.c)
        eq(h.state.energy,150)
        h.c.now=h.c.now+cfg.blueDrainSeconds;h.blue:update(h.c)
        eq(h.state.mode,'purple');eq(h.state.energy,0);eq(h:damage(h.attack),nil)
    end)
    test('原生确认第三个主槽时允许转蓝并绑定准确的起止槽位',function()
        local h=setup();h.slotCount=3;h.slots[2]=h.other
        h:change(2,2,true)
        eq(h.blue.binding.originIndex,0);eq(h.blue.binding.index,2);eq(h.state.mode,'blue_pending')
        h:replace(2,{});eq(h.state.mode,'purple');eq(h.blue.binding,nil)
        h=setup();h.slotCount=3;h.slots[0]=nil;h.slots[2]=h.sword;h.index=2
        h:change(1,1,true)
        eq(h.blue.binding.originIndex,2);eq(h.state.mode,'blue_pending')
        h:replace(2,{});eq(h.state.mode,'purple');eq(h.blue.binding,nil)
    end)
    test('切手技超过一秒，结束后才开始完整待启动窗口',function()
        local h=setup();h:change(1,1,true)
        h.c.now=1.4
        h:nativeSwitchEvent('K2_ActivateAbility',h.switch)
        h.c.now=3;h.blue:update(h.c)
        eq(h.state.mode,'blue_pending');eq(h.state.energy,300);eq(h.state.pending,cfg.bluePendingSeconds)
        eq(h:damage(h.switch),1.5)
        h:nativeSwitchEvent('K2_OnEndAbility',h.wrong)
        h.c.now=4;h.blue:update(h.c)
        eq(h.state.pending,cfg.bluePendingSeconds)
        h:nativeSwitchEvent('K2_OnEndAbility',h.switch)
        h.c.now=4.9;h.blue:update(h.c)
        eq(h.state.mode,'blue_pending')
        h.c.now=4+cfg.bluePendingSeconds+.01;h.blue:update(h.c)
        eq(h.state.mode,'purple');eq(h.state.energy,300)
    end)
    test('黑魔伤根目录轻击按继承识别并吃同招倍率，排除非攻击',function()
        local h=setup();h:change(1,1,true)
        h:nativeSwitchEvent('K2_ActivateAbility',h.switch)
        h.c.now=3
        h:nativeSwitchEvent('K2_OnEndAbility',h.switch)
        h.c.now=4.1
        h:phase(h.blackDash)
        eq(h.state.mode,'blue_pending')
        h:phase(h.blackAttack)
        eq(h.state.mode,'blue_active');eq(h.state.energy,300)
        eq(h:damage(h.blackAttack),1.5)
        eq(h:damage(h.blackDash),nil)
    end)
    test('偃月刀根目录绝技属于切入主槽并可触发蓝色增伤',function()
        local h=setup();h:change(1,1,true)
        local a=h.combatArt
        a.config=nil;a.mappedWeapon=h.other;a.mappedIndex=1
        a.mappedSlot={TagName='Weapon.Slot.Shachi'}
        eq(h:damage(a),nil);eq(h.state.mode,'blue_pending')
        a.mappedSlot=h.mainSlot
        local hp,shachi=h:damage(a)
        eq(hp,1.5);eq(shachi,1.5);eq(h.state.mode,'blue_active')
    end)
    test('缺少武器来源时按原生主槽归属核对攻击',function()
        local h=setup();h:change(1,1,true)
        local a=h.blackAttack
        a.config=nil;a.mappedWeapon=h.other;a.mappedIndex=1
        a.mappedSlot={TagName='Weapon.Slot.Shachi'};h:phase(a)
        eq(h.state.mode,'blue_pending')
        a.mappedSlot=h.mainSlot;a.mappedWeapon=h.sword;h:phase(a)
        eq(h.state.mode,'blue_pending')
        a.mappedWeapon=h.other;h:phase(a)
        eq(h.state.mode,'blue_active')
        local _,shachi=h:damage(a);eq(shachi,1.5)
    end)
    test('蒙太奇交接兼容取消，预输入普通攻击直接进入蓝色衰减',function()
        local h=setup();h:change(1,1,true)
        h.c.asc.LocalAnimMontageInfo.AnimatingAbility=h.switch
        h.blue:update(h.c)
        h.c.now=3
        h.switch.bIsActive=false
        h:phase(h.attack)
        eq(h.state.mode,'blue_active');eq(h.state.energy,300)
        h:nativeSwitchEvent('K2_OnEndAbility',h.switch)
        eq(h:damage(h.attack),1.5)
        h.c.now=4;h.blue:update(h.c);eq(h.state.energy,275)
    end)
    test('正常起手、蒙太奇备用、待启动超时与换装清理',function()
        local h=setup();h:change(1,1,true)
        h:phase(h.attack,{})
        eq(h.state.mode,'blue_pending')
        h.c.asc.LocalAnimMontageInfo.AnimatingAbility=h.attack
        h.blue:update(h.c);eq(h.state.mode,'blue_active')
        h:replace(1,h.other);eq(h.state.mode,'blue_active')
        h:replace(0,{});eq(h.state.mode,'purple')
        local a=setup();a:change(1,1,true);a.c.now=a.c.now+cfg.bluePendingSeconds;a.blue:update(a.c)
        eq(a.state.mode,'purple');eq(a.state.energy,300);eq(a.blue:activeState(),nil)
        local b=setup();b:change(1,1,true);b:phase(b.attack)
        eq(b.state.mode,'blue_active');b.c.alive=false;b.blue:update(b.c);eq(b.state.energy,0)
    end)

    test('审核回归：蓝转金后同帧切刀应保留金色',function()
        local h=setup();h:change(1,1,true)
        h.state.goldRuntimeReady=true
        h.state:setGoldInput(true)
        h.c.now=h.c.now+cfg.goldChargeSeconds+.001
        h.state:advance(h.c.now)
        eq(h.state:setGoldInput(false),true);eq(h.state.mode,'gold')
        h:change(0,0,true)
        eq(h.state.mode,'gold');eq(h.state.energy,300)
    end)
    return rows,count
end
