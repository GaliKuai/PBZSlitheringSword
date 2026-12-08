-- Temporary read-only Thunder Spear diagnostics. No discovery, writes or hooks.
local M={}
local CLASS='/PBZCombatAsset/ActorData/Players/Hun/Abilities/ShachiAbility/ThunderSpear/GA_ThunderSpear_Execution.GA_ThunderSpear_Execution_C'
local LIMIT,SECONDS,SAMPLES,EVENTS=6,8,80,32
function M.new(N)
    local s={count=0}
    local function scalar(v)
        if type(v)=='number'then return ('%.4f'):format(v)end
        return tostring(v):gsub('[\r\n]',' '):sub(1,384)
    end
    local function path(o)return N.valid(o)and N.path(o)or'nil'end
    local function read(out,key,fn)
        local ok,v=pcall(fn)
        out[#out+1]=key..'='..(ok and scalar(v)or('unreadable:'..scalar(v):sub(1,100)))
    end
    local function vector(v)return ('%.2f,%.2f,%.2f'):format(v.X,v.Y,v.Z)end
    local function write(r,c,stage,extra)
        local out={('PURSUIT TRACE id=%d stage=%s dt=%.4f'):format(r.id,stage,c.now-r.at),extra or''}
        local pawn=assert(N.resolve(r.pawn),'trace pawn expired')
        assert(N.sameRef(r.pawn,c.pawn)and N.sameRef(r.world,c.world),'trace context identity changed')
        read(out,'position',function()return vector(pawn:K2_GetActorLocation())end)
        read(out,'velocity',function()return vector(pawn:GetVelocity())end)
        read(out,'actorTimeScale',function()return pawn:GetActorTimeDilation()end)
        read(out,'customTimeScale',function()return pawn.CustomTimeDilation end)
        read(out,'movementMode',function()local v=N.object(pawn.CharacterMovement);return N.valid(v)and v.MovementMode or'nil'end)
        read(out,'distance',function()local t=N.resolve(r.target);return t and pawn:GetDistanceTo(t)or'nil'end)
        read(out,'targetPosition',function()local t=N.resolve(r.target);return t and vector(t:K2_GetActorLocation())or'nil'end)
        -- The native end callback clears ActorInfo after returning. Tail
        -- samples must not query the ended ability through that cleared owner.
        local a=not r.endedAt and N.resolve(r.ability)
        if a then
            assert(a.ActivationCount==r.activation and N.sameRef(r.pawn,a:GetAvatarActorFromActorInfo()),'trace ability generation changed')
            read(out,'abilityActive',function()return a.bIsActive end)
            read(out,'executionOffset',function()return a['Execution Info'].StartTime end)
            read(out,'timelineTask',function()
                local task=a:GetPlayTimelineTask()
                if not N.valid(task)then return'nil'end
                return path(task)..' time='..scalar(task.CurrentTime)..' timeline='..path(N.object(task.Timeline))
            end)
        end
        read(out,'anim',function()
            local mesh=N.object(pawn.Mesh);if not N.valid(mesh)then return'mesh=nil'end
            local anim=mesh:GetAnimInstance();if not N.valid(anim)then return'instance=nil'end
            assert(N.sameRef(r.pawn,anim:GetOwningActor()),'trace anim owner differs')
            local montage=N.object(anim:GetCurrentActiveMontage())
            return path(montage)..' position='..(N.valid(montage)and scalar(anim:Montage_GetPosition(montage))or'nil')
                ..' rate='..(N.valid(montage)and scalar(anim:Montage_GetPlayRate(montage))or'nil')
                ..' rootMode='..scalar(anim.RootMotionMode)
        end)
        read(out,'montageAbility',function()
            local info=c.asc.LocalAnimMontageInfo
            return info and path(N.object(info.AnimatingAbility))or'nil'
        end)
        read(out,'specialPerform',function()return c.asc:GetGameplayTagCount({TagName=FName('CharacterState.AbilityState.InSpecialPerform')})end)
        N.log(table.concat(out,' | '))
    end
    local function stop(reason)
        local r=s.active;s.active=nil
        if r then N.log(('PURSUIT TRACE id=%d stop=%s samples=%d events=%d'):format(r.id,reason,r.samples,r.events))end
    end
    local function safe(fn)
        local ok,why=pcall(fn)
        if not ok then
            s.active=nil
            if not s.failed then s.failed=true;pcall(N.log,'PURSUIT TRACE failed: '..scalar(why))end
        end
    end
    function s:begin(c,edge,target,stage)
        safe(function()
            if self.failed or self.count>=LIMIT or not c or not c.alive or not edge or edge.scope~=c.scope then return end
            local class=N.resolve(edge.execution)
            if not N.valid(class)or N.path(class)~=CLASS then return end
            local actor=N.resolve(target)
            if not actor or not N.sameRef(N.ref(c.world),actor:GetWorld())then return end
            if self.active and self.active.scope==c.scope and not self.active.endedAt and stage=='dispatch'then return end
            stop('superseded')
            self.count=self.count+1
            local r={id=self.count,scope=c.scope,at=c.now,pawn=N.ref(c.pawn),world=N.ref(c.world),
                target=N.ref(actor),samples=0,events=0,lastSample=c.now}
            self.active=r
            N.log('PURSUIT TRACE begin id='..r.id..' source='..stage..' class='..CLASS..' target='..path(actor)
                ..' gameTime='..scalar(c.now)..' scope='..scalar(c.scope))
            write(r,c,stage)
        end)
    end
    function s:event(c,stage,a,detail)
        safe(function()
            local r=self.active
            if not r or not c or c.scope~=r.scope or c.now<r.at or c.now-r.at>SECONDS then return end
            if r.endedAt then return end -- duplicate inherited end callbacks
            if r.events>=EVENTS then return end
            if a then
                if not N.valid(a)then return end
                local class=a:GetClass()
                if not N.valid(class)or N.path(class)~=CLASS or not N.sameRef(r.pawn,a:GetAvatarActorFromActorInfo())then return end
                local generation=a.ActivationCount
                if r.ability and (not N.sameRef(r.ability,a)or generation~=r.activation)then return end
                r.ability=N.ref(a);r.activation=generation
            end
            r.events=r.events+1
            write(r,c,stage,type(detail)=='function'and detail()or detail)
            if stage=='end'then r.endedAt=c.now end
        end)
    end
    function s:update(c)
        if not self.active then return end -- no native reads while idle
        safe(function()
            local r=self.active
            if not c or not c.alive or c.scope~=r.scope or c.now<r.at then stop('lifecycle');return end
            if c.now-r.at>=SECONDS or r.samples>=SAMPLES then stop('limit');return end
            if r.endedAt and c.now-r.endedAt>=.5 then stop('end_tail');return end
            if c.now-r.lastSample<.099 then return end
            if not r.endedAt then
                local a=N.resolve(r.ability)
                if r.ability and (not a or a.ActivationCount~=r.activation
                    or not N.sameRef(r.pawn,a:GetAvatarActorFromActorInfo()))then
                    stop('ability_expired_or_reactivated');return
                end
            end
            r.lastSample=c.now;r.samples=r.samples+1
            write(r,c,'sample')
        end)
    end
    return s
end
return M
