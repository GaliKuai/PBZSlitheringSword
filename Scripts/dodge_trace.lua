-- Temporary, bounded observation of an authenticated manual dodge only.
-- Uses known references/getters; never changes gameplay or enumerates objects.
local M={}
function M.new(N,stance)
    local s={episodes=0}
    local function id(o)return N.valid(o)and N.path(o)or'-'end
    local function active(o)return N.valid(o)and o.bIsActive==true end
    local function sample(c,event)
        local r=s.record
        if not r or not c or not c.alive or c.scope~=r.scope or c.now<r.at
            or c.now-r.at>3 or r.samples>=64 then s.record=nil;return end
        local a=N.resolve(r.ability)
        if not a or a.ActivationCount~=r.activation then s.record=nil;return end
        r.samples=r.samples+1
        local info=c.asc.LocalAnimMontageInfo
        local current=info and N.object(info.AnimatingAbility)
        local ownedMontage=info and N.object(info.AnimMontage)
        local mesh=c.pawn.Mesh
        local anim=N.valid(mesh)and mesh:GetAnimInstance()
        local playing=N.valid(anim)and N.object(anim:GetCurrentActiveMontage())
        local target=N.resolve(r.montage)
        local position=N.valid(anim)and target and anim:Montage_GetPosition(target)or-1
        local layer=stance:diagnoseDodge(c)
        local state=table.concat({tostring(active(a)),id(current),tostring(active(current)),id(ownedMontage),id(playing),
            tostring(target and N.sameRef(r.montage,playing)or false),layer},'|')
        if state==r.last and event=='tick'then return end
        r.last=state
        N.log(('MANUAL SIDESTEP TRACE id=%d event=%s dt=%.3f activation=%s dodge_active=%s montage_position=%s state=%s')
            :format(r.serial,event,c.now-r.at,tostring(r.activation),tostring(active(a)),tostring(position),state))
    end
    local function safe(c,event)
        local ok,why=pcall(sample,c,event)
        if not ok then
            s.record=nil
            if not s.reportedError then s.reportedError=true;N.log('DODGE trace failed: '..tostring(why))end
        end
    end
    function s:presented(c,r)
        -- Retain identities, never a borrowed native wrapper or raw struct.
        self.candidate={scope=c.scope,ability=r.ability,activation=r.activation,montage=r.patch.replacement}
        if self.record then safe(c,'next_dodge');self.record=nil end
    end
    function s:evaded(c,ability,perfect)
        local r=self.candidate
        if perfect~=true or not r or not c or not c.alive or r.scope~=c.scope
            or not N.sameRef(r.ability,ability)or not N.valid(ability)or ability.ActivationCount~=r.activation
            or r.traced or self.record or self.episodes>=8 then return end
        r.traced=true
        self.episodes=self.episodes+1
        self.record={scope=r.scope,ability=r.ability,activation=r.activation,montage=r.montage,
            serial=self.episodes,at=c.now,samples=0}
        safe(c,'perfect_result')
    end
    function s:update(c)if self.record then safe(c,'tick')end end
    function s:ended(c,ability,activation)
        local r=self.record
        if r and N.sameRef(r.ability,ability)and r.activation==activation then safe(c,'native_end')end
    end
    function s:reset()self.record=nil;self.candidate=nil end
    return s
end
return M
