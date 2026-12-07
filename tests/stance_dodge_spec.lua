return function(NativeDodge)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword.GA_Hun_AdvancedDash_SlitheringSword_C'
    local function setup()
        local function o(name,t)local v=t or{};v.name=name;return v end
        local hooks,logs={},{}
        local pawn=o('pawn',{AttributeSetBase={Shachi={CurrentValue=50},Shachi_Max={CurrentValue=100}}})
        local c={scope='world',alive=true,now=1,pawn=pawn,asc=o('asc')}
        local a=o('dodge',{bIsActive=true,ActivationCount=1,['Invulnerable Duration']=.25,GetClass=function()return o(CLASS)end,
            GetAvatarActorFromActorInfo=function()return pawn end})
        local stock=o('/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dodge_L.AM_Hun_Tang_Dodge_L')
        local t=o('timeline',{GetOuter=function()return c.wrongOwner and o('foreign')or a end,GetFName=function()return 'Leftward'end,
            Actions={}})
        local action=o('montage action',{GetClass=function()return o('/Script/LegoAbility.LGAAction_PlayMontage')end,
            GetOuter=function()return t end,GetAbility=function()return a end,MontageToPlay=stock,PlayRate=1})
        for i=1,7 do t.Actions[i]={StartTime=i/1000,duration=.25,Action=i==5 and action or o('native'..i)}end
        local n={context=function()return c end,valid=function(x)return type(x)=='table'and x.name~=nil and not x.invalid end,
            ref=function(x)return x end,resolve=function(x)return x and not x.invalid and x or nil end,
            sameRef=function(x,y)return x==y end,object=function(x)return x end,unwrap=function(x)return type(x)=='table'and x.param and x.value or x end,
            path=function(x)return x.name end,text=function(x)return x end,log=function(x)logs[#logs+1]=x end}
        n.find=function(path)
            assert(not path:find('MakeSpecHandle',1,true)and not path:find('GE_Cost_',1,true),'cost API must be removed')
            if path=='/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary'then
                return {GetActiveGameplayEffectTotalDuration=function(_,h)return c.effectDuration or .15 end,
                    GetActiveGameplayEffectRemainingDuration=function(_,p,h)return(c.effectDuration or .15)+(c.extra or 0)end}
            end
            if path=='/Script/SGameUtils.Default__AbilityUtils'then
                return {ModifyActiveEffectStartTime=function(_,asc,h,extra)eq(asc,c.asc);eq(h.Handle,9);c.extra=(c.extra or 0)+extra end}
            end
            return o('fn',{GetFunctionFlags=function()return path:find('/Script/',1,true)==1 and 0x400 or 0 end})
        end
        FName=function(x)return x end
        RegisterHook=function(path,pre,post)hooks[path:match(':([^:]+)$')]={pre,post}end
        function c.asc:BP_ApplyGameplayEffectToSelf()error('manual dodge must not apply costs')end
        function c.asc:BP_ApplyGameplayEffectSpecToSelf()error('manual dodge must not apply specs')end
        local stance={retains=function()return not c.unlocked end}
        function stance:consumeManualDodge()return not c.noManual end
        function stance:dodgeStarted(ability)eq(ability,a);c.nativeStarts=(c.nativeStarts or 0)+1 end
        function stance:dodgeEnded(ability,activation)eq(ability,a);eq(activation,a.ActivationCount);c.nativeEnds=(c.nativeEnds or 0)+1 end
        local created={}
        local dodge={createStanceMontage=function(_,context,side)
            eq(context,c);if c.badMontage then error('missing package')end
            created[#created+1]=side;return o('private '..side)
        end}
        local s=NativeDodge.new(n,stance,dodge);eq(s:install(),true);s:update(c)
        local function run(value)
            local rate={param=true,value=value or 1,set=function(self,v)self.value=v end}
            hooks.PlayTimeline[1](a,t,rate);c.rate=rate.value
        end
        local function finish()hooks.K2_OnEndAbility[1](a);a.bIsActive=false end
        return s,c,a,t,action,stock,run,finish,created,logs,nil,hooks
    end
    test('手动闪身原生行不变，时间线放慢30%且独立无敌计时同步延长，无费用',function()
        local s,c,a,t,action,stock,run,finish,created=setup()
        local nativeRows={};for i,r in ipairs(t.Actions)do nativeRows[i]={r.StartTime,r.duration,r.Action}end
        c.pawn.AttributeSetBase.Shachi.CurrentValue=0
        s:preload(c);run();run();eq(c.rate,.7);run(.7);eq(c.rate,.7)
        eq(action.MontageToPlay.name,'private left');eq(action.PlayRate,1)
        eq(math.abs(a['Invulnerable Duration']-.25/.7)<.000001,true)
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);eq(s.nextSide,'right');eq(#created,1)
        for i,r in ipairs(t.Actions)do eq(r.StartTime,nativeRows[i][1]);eq(r.duration,nativeRows[i][2]);eq(r.Action,nativeRows[i][3])end
        eq(s:started(a),true);eq(c.nativeStarts,1)
        finish();eq(action.MontageToPlay,stock);eq(a['Invulnerable Duration'],.25);eq(c.nativeEnds,1)
        a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private right');eq(s.nextSide,'left')
        eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,0);finish()
    end)
    test('独立原生完闪效果仅按本次手动能力及精确类扩窗一次，其他效果不改',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup();run();eq(c.rate,.7)
        local post=hooks.BP_ApplyGameplayEffectToOwner[2]
        post(a,{Handle=9},{name='foreign effect'});eq(c.extra,nil)
        local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
        post(a,{Handle=9},perfect);eq(math.abs(c.extra-.15*(1/.7-1))<.000001,true)
        post(a,{Handle=9},perfect);eq(math.abs(c.extra-.15*(1/.7-1))<.000001,true)
        finish();eq(a['Invulnerable Duration'],.25)
    end)
    test('无敌属性异常回退动画且不翻转，完闪失效或外来能力不扩窗，外部数值不覆盖恢复',function()
        local perfect={name='/PBZDeflectSystem/GameplayEffects/GE_PerfectDash.GE_PerfectDash_C'}
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        a['Invulnerable Duration']=0;run();eq(action.MontageToPlay,stock);eq(s.nextSide,'left');eq(c.rate,1)
        finish();a['Invulnerable Duration']=.25;a.bIsActive=true;a.ActivationCount=2;run()
        hooks.BP_ApplyGameplayEffectToOwner[2]({name='foreign'},{Handle=9},perfect);eq(c.extra,nil)
        hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=-1},perfect);eq(c.extra,nil)
        c.scope='new';hooks.BP_ApplyGameplayEffectToOwner[2](a,{Handle=9},perfect);eq(c.extra,nil)
        a['Invulnerable Duration']=.8;finish();eq(a['Invulnerable Duration'],.8)
    end)
    test('无手动按键请求或无架势时保留原版动画，不自动闪身且不注册命中或扣费钩子',function()
        local s,c,a,t,action,stock,run,finish,created,logs,source,hooks=setup()
        c.noManual=true;run();eq(action.MontageToPlay,stock);eq(#created,0);eq(s.cast,nil)
        c.noManual=false;c.unlocked=true;run();eq(action.MontageToPlay,stock);eq(s.cast,nil)
        eq(hooks.MakeSpecHandle,nil);eq(hooks.K2_CanActivateAbility,nil)
        eq(hooks.OnEvadeDamage,nil);eq(hooks.DealDamageToAvatar,nil)
    end)
    test('素材准备失败或原蒙太奇不符不替换不翻转，失败下一施放可恢复',function()
        for _,failure in ipairs({'badMontage','changedStock'})do
            local s,c,a,t,action,stock,run,finish=setup()
            if failure=='badMontage'then c.badMontage=true else stock.name='foreign montage'end
            run();eq(action.MontageToPlay,stock);eq(s.nextSide,'left')
            eq(c.pawn.AttributeSetBase.Shachi.CurrentValue,50)
            finish();c.badMontage=false;stock.name='/PBZCombatAsset/ActorData/Players/Hun/Montage/TangBlade/Dash/AM_Hun_Tang_Dodge_L.AM_Hun_Tang_Dodge_L'
            a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private left')
        end
    end)
    test('外来时间线不改，外部修改蒙太奇后不覆盖恢复，代次结束只处理所属动作',function()
        local s,c,a,t,action,stock,run,finish=setup()
        c.wrongOwner=true;run();eq(action.MontageToPlay,stock)
        c.wrongOwner=false;run();local foreign={name='other mod'};action.MontageToPlay=foreign;finish()
        eq(action.MontageToPlay,foreign)
    end)
    test('能力失效换世界还原自有字段并重置交替，错误结束代次不还原新动作',function()
        local s,c,a,t,action,stock,run,finish=setup();run()
        a.bIsActive=false;s:update(c);eq(action.MontageToPlay,stock);eq(s.cast,nil)
        a.bIsActive=true;a.ActivationCount=2;run();eq(action.MontageToPlay.name,'private right')
        a.ActivationCount=3;finish();eq(action.MontageToPlay.name,'private right')
        c.scope='other';s:update(c);eq(action.MontageToPlay,stock);eq(s.nextSide,'left')
    end)
    return rows,count
end
