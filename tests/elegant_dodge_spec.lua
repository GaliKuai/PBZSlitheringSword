return function(Dodge)
    local rows,count={},0
    local function eq(actual,expected)
        count=count+1
        assert(actual==expected,tostring(actual)..' ~= '..tostring(expected))
    end
    local function test(name,run)
        local ok,why=pcall(run)
        rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why) or nil}
    end
    local function setup(tuning)
        local function object(name,fields)
            local o=fields or {}
            o.name=name
            function o:GetAddress() return self end
            return o
        end
        local hooks,queue,played,paths={},{},{},{}
        local skeleton=object('skeleton')
        local meshAsset=object('player mesh asset',{Skeleton=skeleton})
        local root='/PBZCombatAsset/ActorData/Players/Hun/Abilities/'
        local names={'SlitheringSword/GA_Hun_AdvancedDash_SlitheringSword',
            'Common/GA_Hun_AdvancedDash_Continuous_02_Common','Common/GA_Hun_AdvancedDash_Continuous_03_Common'}
        local stock=object('stock',{SequenceLength=.6})
        local c
        local anim=object('anim',{current=stock,
            GetCurrentActiveMontage=function(self)return self.current end,
            Montage_GetEffectivePlayRate=function()return 1 end,Montage_GetPosition=function()return .2 end,
            PlaySlotAnimationAsDynamicMontage=function(instance,animation,slot,blendIn,blendOut,rate,loops,trigger,start)
                eq(slot,instance.autoMode and 'FullBody'or'DefaultSlot');eq(loops,1);eq(#animation.Notifies,0)
                if instance.autoMode then
                    eq(blendIn,.035);eq(blendOut,c and c.expectedBlend or .18/.7);eq(trigger,.18);eq(start,0)
                    eq(trigger<animation:GetPlayLength(),true)
                end
                eq(animation.bEnableRootMotion,instance.autoMode==true)
                eq(animation.bForceRootLock,instance.autoMode~=true)
                eq(instance.autoMode and rate==(c.expectedRate or .9*.7)or rate>2 and rate<3,true)
                played[#played+1]=animation.name
                return object('replacement')
            end})
        local driver=object('driver',{move={X=0,Y=-1},GetCurrentMoveInputRaw=function(self)return self.move end})
        local pawn=object('pawn',{GetLocomotionDriverComponent=function()return driver end,
            Mesh=object('mesh',{GetAnimInstance=function()return anim end,GetSkinnedAsset=function()return meshAsset end})})
        local ability=object('ability',{bIsActive=true,ActivationCount=1,
            GetAvatarActorFromActorInfo=function()return pawn end})
        local function stage(number)
            local name=names[number]
            ability.GetClass=function()return object(root..name..'.'..name:match('[^/]+$')..'_C')end
        end
        stage(1)
        c={scope='world',alive=true,now=10,pawn=pawn,soft=true,pc={},
            asc={LocalAnimMontageInfo={AnimatingAbility=ability,AnimMontage=stock}}}
        local bullet=object('bullet',{owner=object('enemy'),data=object('data',{BulletTags={}}),kind=1,
            GetSourceAction=function(self)return object('source',{DeflectBulletType=self.kind})end})
        local natives={context=function()return c end,softSword=function()return c.soft end,
            valid=function(o)return type(o)=='table' and o.name~=nil end,
            path=function(o)return o.name end,unwrap=function(o)return o end,object=function(o)return o end,
            ref=function(o)return o end,resolve=function(o)return o end,sameRef=function(a,b)return a==b end,
            log=function()end,text=function(v)return v end}
        local tagLib={HasTag=function(_,tags,tag)return tags[tag.TagName]==true end}
        local duplicate={DuplicateObject=function(_,original,owner)
            return object(original.name,{GetOuter=function()return owner end,GetPlayLength=function()return original.native and 31/78 or 1 end,
                Notifies=setmetatable({true},{__index={Empty=function(a)a[1]=nil end}})})
        end}
        local softPath
        local function clip(path)
            return object('native_'..path:sub(-1),{native=true,Skeleton=c.badSkeleton and object('wrong')or skeleton,
                GetClass=function()return object('/Script/Engine.AnimSequence')end,
                GetPlayLength=function()return c.badLength and .5 or 31/78 end})
        end
        local loader={MakeSoftObjectPath=function(_,path)softPath=path;return path end,
            Conv_SoftObjPathToSoftObjRef=function()return io.stdout end,
            Conv_SoftObjectReferenceToString=function()return c.badSoftPath and 'wrong'or softPath end,
            LoadAsset_Blocking=function(_,ref)eq(ref,io.stdout);c.softLoads=(c.softLoads or 0)+1
                if not c.missingAsset then return clip(softPath)end
            end}
        natives.find=function(path)
            if path:find('BP_PlayerDodge_Base',1,true) then return {GetFunctionFlags=function()return 0 end} end
            if path:find('GameplayTagLibrary',1,true) then return tagLib end
            if path:find('SGameAIFunctionLibrary',1,true) then return duplicate end
            if path:find('KismetSystemLibrary',1,true)then return loader end
            if path=='/Script/Engine.Default__AnimMontage'then
                return object('montage factory',{CreateSlotAnimationAsDynamicMontage_WithBlendSettings=function(_,asset,slot,bi,bo,rate,loops,trigger)
                    eq(slot,'FullBody');eq(rate,.9);eq(loops,1);eq(bo.Blend.BlendTime,c.expectedBlend or .18/.7);eq(trigger,.18)
                    eq(asset.bEnableRootMotion,true);eq(asset.bForceRootLock,false);eq(#asset.Notifies,0)
                    return object('unplayed native montage')
                end})
            end
            if path:match(':GetOwnerAvatar$') then return function(b)return b.owner end end
            if path:match(':GetData$') then return function(b)return b.data end end
            if path:match(':HasMatchingTag$') then return function()return false end end
            paths[#paths+1]=path
            if path:find('Hun_Skin_Skeleton',1,true)then return skeleton end
            if path:find('LS_CrescentStance_',1,true)then
                if c.useSoftLoader then return end
                return clip(path)
            end
            return object('donor montage',{SlotAnimTracks={{SlotName='DefaultSlot',AnimTrack={AnimSegments={{
                AnimReference=object(path:sub(-1)),AnimStartTime=0,AnimPlayRate=1,LoopingCount=1}}}}}})
        end
        FName=function(v)return v end
        RegisterHook=function(path,callback)hooks[path:match(':([^:]+)$')]=callback end
        ExecuteInGameThreadWithDelay=function(_,callback)queue[#queue+1]=callback end
        local dodge=Dodge.new(natives,tuning)
        eq(dodge.install,nil)
        eq(next(hooks),nil)
        local function activate()hooks.K2_ActivateAbility(ability)end
        local function evade(perfect)hooks.OnEvadeDamage(ability,bullet.owner,bullet,perfect)end
        local function flush()
            for _,callback in ipairs(queue) do callback() end
            queue={}
        end
        return c,ability,bullet,driver,anim,played,activate,evade,flush,stage,dodge
    end
    test('显式手动预览准备私有动画且播放前重验玩家归属',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        anim.autoMode=true
        local present=dodge:preparePreview(c,'left')
        eq(type(present),'function');eq(#played,0)
        eq(present(),true);eq(#played,1)
        eq(played[1],'native_L')
        driver.move.Y=1;eq(dodge:preparePreview(c,'right')(),true);eq(played[2],'native_R')
        c.alive=false;eq(present(),false);eq(#played,2)
        c.alive=true
        c.soft=true;c.scope='other';eq(present(),false);eq(#played,2)
    end)
    test('手动预览拒绝异骨架或不符长度的动画资源',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        c.badSkeleton=true;eq(pcall(dodge.preparePreview,dodge,c,'left'),false)
        c.badSkeleton=false;c.badLength=true;eq(pcall(dodge.preparePreview,dodge,c,'left'),false)
        c.badLength=false;anim.autoMode=true
        eq(dodge:preparePreview(c,'left')(),true);eq(played[1],'native_L')
    end)
    test('强制预览绕过武器和输入方向但仍拒绝失效玩家作用域',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        c.soft=false;driver.move={X=1,Y=0};anim.autoMode=true
        local present=dodge:preparePreview(c,'right')
        eq(type(present),'function');eq(present(),true);eq(played[1],'native_R')
        c.alive=false;eq(present(),false);eq(#played,1)
        c.alive=true;c.scope='different';eq(present(),false)
    end)
    test('未加载的新增包走原生软引用，路径及无效返回有明确失败且不播放',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        c.useSoftLoader=true;anim.autoMode=true
        eq(dodge:preparePreview(c,'left')(),true);eq(c.softLoads,1);eq(played[1],'native_L')
        eq(dodge:preparePreview(c,'left')(),true);eq(c.softLoads,1)
        c.badSoftPath=true;local ok,why=pcall(dodge.preparePreview,dodge,c,'right')
        eq(ok,false);eq(tostring(why):find('reference path differs',1,true)~=nil,true)
        c.badSoftPath=false;c.missingAsset=true;ok,why=pcall(dodge.preparePreview,dodge,c,'right')
        eq(ok,false);eq(tostring(why):find('load returned invalid',1,true)~=nil,true);eq(#played,2)
    end)
    test('原生闪避工厂只创建蒙太奇不提前播放，避免中断GAS能力',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        local montage=dodge:createStanceMontage(c,'left')
        eq(montage.name,'unplayed native montage');eq(#played,0)
    end)
    test('回正热配置只改变混合时长，预览冻结准备时速度，战斗资产速率不重复缩放',function()
        local state={slow=.35,blendOut=.18/.7*2}
        local tuning={snapshot=function()return{slow=state.slow,blendOut=state.blendOut}end}
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup(tuning)
        anim.autoMode=true;c.expectedBlend=state.blendOut;c.expectedRate=.9*state.slow
        local preview=dodge:preparePreview(c,'left')
        state.slow=1.4;state.blendOut=.18/.7/2
        eq(preview(),true)
        c.expectedBlend=state.blendOut;c.expectedRate=.9*state.slow
        eq(dodge:preparePreview(c,'right')(),true)
        eq(dodge:createStanceMontage(c,'left').name,'unplayed native montage')
        c.expectedBlend=.4
        eq(dodge:createStanceMontage(c,'left',{slow=.7,blendOut=.4}).name,'unplayed native montage')
    end)
    test('无显式方向不允许准备动画，不注册敌方命中或完闪自动替换钩子',function()
        local c,a,b,driver,anim,played,activate,evade,flush,stage,dodge=setup()
        eq(pcall(dodge.preparePreview,dodge,c),false);eq(#played,0);eq(dodge.install,nil)
    end)
    return rows,count
end
