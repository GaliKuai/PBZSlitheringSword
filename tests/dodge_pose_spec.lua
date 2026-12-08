return function(Pose)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,why=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(why)or nil}end
    local function setup()
        local function obj(name,t)local o=t or{};o.name=name;return o end
        local skeleton=obj('skeleton')
        local asset=obj('stance idle',{Skeleton=skeleton,GetClass=function()return obj('/Script/Engine.AnimSequence')end,
            GetPlayLength=function()return 6.3 end})
        local c={scope='world',alive=true,allowed=true,logs={},plays=0,stops=0}
        local a=obj('native dodge',{bIsActive=true,ActivationCount=1,invulnerable=.4})
        local montage=obj('our dodge');c.current=montage
        local stopped={}
        local anim=obj('anim',{GetOwningActor=function()return c.wrongOwner and obj('other')or c.pawn end,
            GetCurrentActiveMontage=function()return c.current end,
            Montage_GetIsStopped=function(_,m)return stopped[m]==true end,
            Montage_Play=function(_,m,rate,kind,start,stopAll)
                eq(rate,1);eq(kind,0);eq(start,0);eq(stopAll,false)
                c.plays=c.plays+1;c.current=m
                if c.failPlay then return 0 end
                if c.endDuringPlay then a.bIsActive=false end
                return 630
            end,
            Montage_Stop=function(_,blend,m)
                eq(blend,.3);eq(m,c.poseMontage);c.stops=c.stops+1
                if not c.rejectStop then stopped[m]=true;if c.current==m then c.current=nil end end
            end})
        local skin=obj('skin',{Skeleton=skeleton})
        c.pawn=obj('pawn',{Mesh=obj('mesh',{GetSkinnedAsset=function()return skin end,GetAnimInstance=function()return anim end})})
        local n={valid=function(o)return type(o)=='table'and o.name~=nil and not o.invalid end,
            object=function(o)return o end,ref=function(o)return o end,resolve=function(o)return o and not o.invalid and o or nil end,
            sameRef=function(x,y)return x~=nil and x==y end,path=function(o)return o.name end,
            log=function(s)c.logs[#c.logs+1]=s end}
        n.find=function(path)
            if path:find('Hun_SoftSword_Stance_Idle_Loop',1,true)then return asset end
            if path:find('SGameAIFunctionLibrary',1,true)then return obj('duplicate',{DuplicateObject=function(_,source,owner)
                eq(source,asset);eq(owner,c.pawn)
                c.duplicate=obj('private idle',{GetOuter=function()return owner end,
                    Notifies=setmetatable({true},{__index={Empty=function(t)t[1]=nil end}})})
                return c.duplicate
            end})end
            if path=='/Script/Engine.Default__AnimMontage'then return obj('factory',{
                CreateSlotAnimationAsDynamicMontage_WithBlendSettings=function(_,source,slot,bi,bo,rate,loops,trigger)
                    eq(source,c.duplicate);eq(slot,'FullBody');eq(bi.Blend.BlendTime,.3);eq(bo.Blend.BlendTime,.3)
                    eq(rate,1);eq(loops,100);eq(trigger,-1)
                    c.poseMontage=obj('private pose');return c.poseMontage
                end})end
            error('unexpected native API: '..path)
        end
        local stance={canHoldDodgePose=function(_,context,ability,generation)
            eq(context,c);eq(ability,a);eq(generation,1);return c.allowed
        end}
        FName=function(s)return s end
        local s=Pose.new(n,stance)
        local r={scope=c.scope,ability=a,activation=1,timing={blendOut=.3},patch={replacement=montage}}
        return s,c,r,a,asset,anim,montage
    end
    test('复现蒙太奇先结束能力仍活动的空档，只补原生背剑待机，不修改能力时长',function()
        local s,c,r,a,asset=setup();s:prepare(c)
        eq(asset.bEnableRootMotion,nil);eq(c.duplicate.bEnableRootMotion,false);eq(c.duplicate.bForceRootLock,true);eq(#c.duplicate.Notifies,0)
        s:update(c,r,a);eq(c.plays,0);eq(r.sawDodgeMontage,true)
        c.current=nil;s:update(c,r,a)
        eq(c.plays,1);eq(a.bIsActive,true);eq(a.invulnerable,.4);eq(a.ActivationCount,1)
        eq(r.poseLease.montage,c.poseMontage);s:update(c,r,a);eq(c.plays,1)
        a.bIsActive=false;s:release(r);eq(c.stops,1);eq(r.poseLease,nil)
    end)
    test('未见原闪身、外来动画和资格撤销时不抢动作，停止只针对自有蒙太奇',function()
        local s,c,r,a=setup();c.current=nil;s:update(c,r,a);eq(c.plays,0)
        c.current=r.patch.replacement;s:update(c,r,a)
        local foreign={name='attack'};c.current=foreign;s:update(c,r,a);eq(c.plays,0)
        c.current=nil;s:update(c,r,a);eq(c.plays,1)
        c.current=foreign;c.allowed=false;s:update(c,r,a)
        eq(c.current,foreign);eq(c.stops,1);eq(r.poseLease,nil);eq(a.bIsActive,true)
    end)
    test('停止静默拒绝保留租约且最多五次尝试，成功读回或实例失效才释放',function()
        local s,c,r,a,asset,anim=setup();s:update(c,r,a);c.current=nil;s:update(c,r,a);c.rejectStop=true
        for i=1,8 do eq(pcall(s.release,s,r),false)end
        eq(c.stops,5);eq(r.poseLease~=nil,true)
        anim.invalid=true;s:release(r);eq(r.poseLease,nil)
        s,c,r,a=setup();s:update(c,r,a);c.current=nil;s:update(c,r,a);c.rejectStop=true
        eq(pcall(s.release,s,r),false);c.rejectStop=false;s:release(r);eq(c.stops,2);eq(r.poseLease,nil)
    end)
    test('播放失败先登记自有租约，原生动作变化可检测，不伪称填补成功',function()
        for _,failure in ipairs({'failPlay','endDuringPlay'})do
            local s,c,r,a=setup();s:update(c,r,a);c.current=nil;c[failure]=true
            eq(pcall(s.update,s,c,r,a),false);eq(r.poseLease~=nil,true);eq(#c.logs,0)
            s:release(r);eq(c.stops,1);eq(r.poseLease,nil)
        end
    end)
    test('异骨架错误长度和外来动画实例拒绝播放',function()
        for _,failure in ipairs({'skeleton','length','owner'})do
            local s,c,r,a,asset=setup()
            if failure=='skeleton'then asset.Skeleton={name='other'}
            elseif failure=='length'then asset.GetPlayLength=function()return 1 end
            else c.wrongOwner=true end
            if failure=='owner'then eq(pcall(s.update,s,c,r,a),false)
            else eq(pcall(s.prepare,s,c),false)end
            eq(c.plays,0);eq(a.bIsActive,true)
        end
    end)
    return rows,count
end
