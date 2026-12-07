return function(P)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)
        local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}
    end
    local function setup()
        local names={'TakenReductionMultiplier_Physical','TakenReductionMultiplier_Elemental'}
        local attributes={};local original={};local effects={};local serial=0
        local c={now=5,alive=true,scope='world',asc={},pawn={AttributeSetBase=attributes}}
        local state={}
        local function definition(name,owner)
            local modifier={Attribute={AttributeName=name},ModifierOp=1,
                ModifierMagnitude={MagnitudeCalculationType=3,SetByCallerMagnitude={DataName='AttributeOpMagnitude'}}}
            function modifier:GetStructAddress()return self end
            return {DurationPolicy=2,GEComponents={},Modifiers={modifier},
                GetClass=function()return true end,GetOuter=function()return owner end}
        end
        for _,name in ipairs(names) do
            attributes[name]={BaseValue=1,CurrentValue=1}
            local stem='GE_MA_'..name..'_0_Mul'
            original['/PBZCombatAsset/Config/AttributesModifyEffect/'..stem..'.'..stem]=definition(name)
        end
        local function create(duration,attribute,previous)
            serial=serial+1
            effects[serial]={duration=duration,attribute=attribute,previous=previous}
            return {Handle=serial}
        end
        function c.asc:RemoveActiveGameplayEffect(handle,stacks)
            eq(stacks,-1);local effect=effects[handle.Handle]
            if not effect then return false end
            if state.rejectRemoval then return false end
            if effect.attribute then effect.attribute.CurrentValue=effect.previous end
            if effect.invulnerable then state.invulnerable=state.invulnerable-1 end
            effects[handle.Handle]=nil
            return true
        end
        local invulnerability={GetCDO=function()return {DurationPolicy=1,StackingType=0}end}
        function c.asc:MakeEffectContext() return c.pawn end
        function c.asc:GetGameplayTagCount(tag)
            eq(tag.TagName,'CharacterState.Stand.Invulnerable.SpecialMove')
            return state.invulnerable or 0
        end
        function c.asc:BP_ApplyGameplayEffectToSelf(effect,level,context)
            eq(effect,invulnerability);eq(level,1);eq(context,c.pawn)
            if state.invalidHandle then return {Handle=-1}end
            local handle=create(-1)
            if not state.dropTag then
                state.invulnerable=(state.invulnerable or 0)+1
                effects[handle.Handle].invulnerable=true
            end
            return handle
        end
        local gas={
            GetActiveGameplayEffectTotalDuration=function(_,h)return effects[h.Handle].duration end,
            GetActiveGameplayEffectRemainingDuration=function()return 0 end,
            GetActiveGameplayEffectStackCount=function(_,h)return effects[h.Handle] and 1 or 0 end,
        }
        local combat={}
        function combat:ApplyAbstractEndure(pawn,tag,duration)
            eq(pawn,c.pawn)
            eq(tag.TagName,'CharacterState.Hitreact.Endure.Stand.Abstract.Hun.ShachiAttack')
            eq(duration,state.counter and 30 or 1.5)
            return create(state.badDuration and .25 or duration)
        end
        local n={valid=function(o)return type(o)=='table'end,unwrap=function(o)return o end,
            text=function(o)return o end,ref=function(o)return o end,sameRef=function(a,b)return a==b end,
            log=function(message)state.last=message end}
        function n.find(path)
            if path:find('AbilitySystemBlueprintLibrary',1,true)then return gas end
            if path:find('PBZCombatUtils',1,true)then return combat end
            if path=='/PBZCombatAsset/Prototypes/GameplayEffects/GE_PBZSpecialMoveInvulnerable.GE_PBZSpecialMoveInvulnerable_C' then
                return invulnerability
            end
            return original[path]
        end
        local spec={new=function()
            return {apply=function(ge,pawn,asc,multiplier,duration,own)
                eq(pawn,c.pawn);eq(asc,c.asc);eq(multiplier,state.counter and .5 or .4)
                eq(duration,state.counter and 30 or 1.5)
                local modifier=ge.Modifiers[1];eq(modifier.ModifierOp,4)
                local attribute=attributes[modifier.Attribute.AttributeName]
                local previous=attribute.CurrentValue
                attribute.CurrentValue=previous*multiplier
                own(create(duration,attribute,previous))
            end}
        end}
        FName=function(name)return name end
        EObjectFlags={RF_Transient=0}
        StaticConstructObject=function(_,owner,_,_,_,_,_,copy)
            return definition(copy.Modifiers[1].Attribute.AttributeName,owner)
        end
        return P.new(n,spec),c,state,effects,attributes,names
    end
    test('保护持续1.5秒，减伤60%并保留已有承伤倍率',function()
        local p,c,state,effects,attributes,names=setup()
        attributes[names[1]].CurrentValue=.75
        eq(p:grant(c),true);eq(#p.active.handles,3);eq(attributes[names[1]].BaseValue,1)
        eq(math.abs(attributes[names[1]].CurrentValue-.3)<.00001,true)
        c.now=6.49;p:update(c);eq(#p.active.handles,3)
        c.now=6.5;p:update(c);eq(p.active,nil);eq(next(effects),nil);eq(attributes[names[1]].CurrentValue,.75)
    end)
    test('再次开窗刷新同一保护，切换世界回收旧角色效果',function()
        local p,c,state,effects,attributes,names=setup()
        eq(p:grant(c),true)
        local nextWindow={now=6,alive=true,scope=c.scope,asc=c.asc,pawn=c.pawn}
        eq(p:grant(nextWindow),true);eq(attributes[names[1]].CurrentValue,.4);eq(p.active.untilTime,7.5)
        p:update({now=6,alive=true,scope='different'})
        eq(next(effects),nil);eq(attributes[names[1]].CurrentValue,1)
    end)
    test('霸体读回失败会回收已施加的霸体和双通道减伤',function()
        local p,c,state,effects,attributes,names=setup();state.badDuration=true
        eq(p:grant(c),false);eq(p.active,nil);eq(next(effects),nil);eq(attributes[names[2]].CurrentValue,1)
    end)
    test('反击保护由本次施放结束回收，追击保护随后独立计时',function()
        local p,c,state,effects,attributes,names=setup();state.counter=true
        eq(p:grantCounter(c,'cast',.5),true);eq(attributes[names[1]].CurrentValue,.5)
        c.now=7;p:update(c);p:endCounter('old');eq(attributes[names[1]].CurrentValue,.5)
        p:endCounter('cast');eq(next(effects),nil);eq(attributes[names[1]].CurrentValue,1)
        state.counter=false;eq(p:grant(c),true)
        p:endCounter('cast');eq(attributes[names[1]].CurrentValue,.4);eq(p.active.untilTime,8.5)
    end)
    test('五连无敌延续到本次收招，与追击保护和已有无敌独立',function()
        local p,c,state,effects,attributes,names=setup()
        local entry={activation=4}
        state.invulnerable=1
        eq(p:grant(c),true);eq(p:grantDance(c,entry),true)
        eq(#p.dance.handles,1);eq(state.invulnerable,2);eq(attributes[names[1]].CurrentValue,.4)
        p:endDance({activation=4},'other cast');eq(p.dance.entry,entry)
        c.now=8;p:update(c);eq(p.active,nil);eq(p.dance.entry,entry);eq(state.invulnerable,2)
        eq(attributes[names[1]].CurrentValue,1)
        p:endDance(entry,'five-hit ended');eq(p.dance,nil);eq(next(effects),nil);eq(state.invulnerable,1)
        eq(p:grantDance(c,entry),true)
        p:update({alive=true,scope='another',now=c.now});eq(next(effects),nil);eq(p.dance,nil);eq(state.invulnerable,1)
        state.dropTag=true
        eq(p:grantDance(c,entry),false);eq(p.dance,nil);eq(next(effects),nil);eq(state.invulnerable,1)
    end)
    test('无效保护句柄拒绝成功，清理失败保留租约等待实际移除后再释放',function()
        local p,c,state,effects=setup();local entry={activation=9}
        state.invalidHandle=true;eq(p:grantDance(c,entry),false);eq(p.dance,nil);eq(next(effects),nil)
        state.invalidHandle=false;eq(p:grantDance(c,entry),true)
        state.rejectRemoval=true;p:endDance(entry,'test failure')
        eq(p.dance.releaseRequested,true);eq(next(effects)~=nil,true)
        eq(p:grantDance(c,{activation=10}),false)
        state.rejectRemoval=false;p:update(c);eq(p.dance,nil);eq(next(effects),nil)
    end)
    return rows,count
end
