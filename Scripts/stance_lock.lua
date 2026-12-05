local M={}
local DEFLECT='/PBZDeflectSystem/Abilities/BP_PlayerDeflectPassive.BP_PlayerDeflectPassive_C:'
local STANCE='/PBZDeflectSystem/Abilities/BP_StanceAction_Base_Player.BP_StanceAction_Base_Player_C:'
local SWORD_STANCE='/PBZCombatAsset/ActorData/Players/Hun/Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local CROUCH='/SGameLocomotionDriver/Input/IA_Crouch.IA_Crouch'
local LOADED='/Game/PBZContent/Blueprint/BP_GameInstance.BP_GameInstance_C:EndPBZLoadingScreen'

function M.new(N,core)
    local s={hooks={},callbacks={},rawGuard=false}
    local function same(first,second)
        return N.valid(first) and N.valid(second) and first:GetAddress()==second:GetAddress()
            and N.path(first)==N.path(second)
    end
    local function tag(c,name)
        return c.asc:GetGameplayTagCount({TagName=FName(name)})>0
    end
    local function blocked(c)
        return tag(c,'CharacterState.Stand.Break')
            or tag(c,'CharacterState.AbilityState.InSpecialPerform')
    end
    local function owns(c,ability)
        return c and N.valid(ability) and same(ability:GetAvatarActorFromActorInfo(),c.pawn)
    end
    local function activeStance()
        local ability=N.resolve(s.stance)
        return ability and ability.bIsActive and ability or nil
    end

    function s:unlock(reason,release,playExit)
        if not core.locked then return end
        core:interruptStance()
        self.nextResume=nil
        local ability=activeStance()
        if release and ability then
            ability['Stance Key Down']=false
            if playExit and N.valid(ability) and ability.bIsActive then
                ability['Go To Stance Or End'](ability,false,true)
            end
        end
        N.log('STANCE unlocked reason='..reason..' physical_guard='..tostring(self.rawGuard))
    end

    function s:clearScope(reason,samePlayer)
        local release=samePlayer and not self.rawGuard
        local ok,why=pcall(self.unlock,self,reason,release,release)
        self.scope=nil
        self.rawGuard=false
        core.rawLB=false -- a lifecycle reset must not count as a physical release
        self.stance=nil
        self.lastCrouch=nil
        self.crouchBaseline=false
        self.lastTime=nil
        if not ok then N.log('STANCE lifecycle release failed: '..tostring(why)) end
    end

    function s:trackScope(c)
        if not c or not c.alive or c.scope~=s.scope or s.lastTime and c.now<s.lastTime then
            s:clearScope('player or world changed',c and c.alive and c.scope==s.scope)
            s.scope=c and c.alive and c.scope or nil
        end
        if c and c.alive then s.lastTime=c.now end
        return s.scope~=nil
    end

    local crouchPressed
    local function guardEvent(context,held)
        local c=N.context()
        local ability=N.object(context)
        if not owns(c,ability) or not s:trackScope(c) then return end
        if held and not s.rawGuard and not core.locked and s.ready then
            s.crouchBaseline=false
            crouchPressed(c)
        end
        s.rawGuard=held
        core:setLB(held)
        if not held and core.locked then s.nextResume=c.now end
    end
    local function stanceEvent(context,ended)
        local ability=N.object(context)
        if not N.valid(ability) or N.path(ability:GetClass())~=SWORD_STANCE then return end
        local c=N.context()
        if not owns(c,ability) or not s:trackScope(c) then return end
        if ended then
            if N.sameRef(s.stance,ability) then s.stance=nil end
            if core.locked then s.nextResume=c.now end
        else
            s.stance=N.ref(ability)
            if core.locked and not blocked(c) then ability['Stance Key Down']=true end
        end
    end
    local function releaseEvent(context)
        if not core.locked then return end
        local ability=N.object(context)
        local c=N.context()
        if not owns(c,ability) or not s:trackScope(c) or not core.locked or not N.sameRef(s.stance,ability) or blocked(c) then return end
        if ability.bIsActive then
            ability['Stance Key Down']=true
            ability['Go To Stance Or End'](ability,false,false)
        end
    end
    local function hook(path,callback)
        if s.hooks[path] then return true end
        local func=N.find(path)
        if not func or (func:GetFunctionFlags()&0x400)~=0 then return false end
        local safe=function(...)
            local ok,why=pcall(callback,...)
            if not ok then N.log('STANCE hook failed: '..tostring(why))end
        end
        RegisterHook(path,safe)
        s.hooks[path]=true
        s.callbacks[#s.callbacks+1]=safe
        return true
    end
    function s:install()
        local down=hook(DEFLECT..'On Stance Key Down',function(context)guardEvent(context,true)end)
        local up=hook(DEFLECT..'On Stance Key Release',function(context)guardEvent(context,false)end)
        local begin=hook(STANCE..'K2_ActivateAbility',function(context)stanceEvent(context,false)end)
        local ended=hook(STANCE..'K2_OnEndAbility',function(context)stanceEvent(context,true)end)
        local release=hook(STANCE..'On Stance Key Up',releaseEvent)
        local loaded=hook(LOADED,function()
            local c=N.context()
            s:clearScope('loading screen ended',c and c.alive and c.scope==s.scope)
        end)
        self.ready=down and up and begin and ended and release and loaded
        if self.ready and not self.announced then
            self.announced=true
            N.log('STANCE hooks ready: guard press/release and local stance lifecycle')
        end
        return self.ready
    end

    crouchPressed=function(c)
        local action=N.resolve(s.crouch)
        if not action then
            action=N.find(CROUCH)
            if not N.valid(action) then return false end
            s.crouch=N.ref(action)
        end
        local input=c.pc.PlayerInput
        if not N.valid(input) then return false end
        local actions=input.ActionInstanceData
        if not actions:Contains(action) then return false end
        local instance=N.unwrap(actions:Find(action))
        local stamp=instance.LastTriggeredWorldTime
        if type(stamp)~='number' then return false end
        local event=instance.TriggerEvent
        local triggered=type(event)=='number' and (event&1)~=0
        if not s.crouchBaseline then
            s.crouchBaseline=true
            s.lastCrouch=stamp
            s.crouchElapsed=instance.ElapsedTriggeredTime
            s.crouchActive=triggered
            return false
        end
        local wasTriggered=s.crouchActive
        s.crouchActive=triggered
        if stamp==s.lastCrouch then return false end
        local elapsed=instance.ElapsedTriggeredTime
        local fresh=not wasTriggered or type(elapsed)=='number'
            and (type(s.crouchElapsed)~='number' or elapsed<=s.crouchElapsed)
        s.lastCrouch=stamp
        s.crouchElapsed=elapsed
        return fresh
    end

    function s:update(c)
        if not self:trackScope(c) or not self.ready then return end
        if not self.rawGuard and not core.locked then
            self.crouchBaseline=false
            return
        end
        local eligible=N.softSword(c) and not blocked(c)
        if not eligible then
            self:unlock('weapon change, guard break or execution',true)
            self.crouchBaseline=false
            return
        end
        local game=N.find('/Script/Engine.Default__GameplayStatics')
        if not game or game:IsGamePaused(c.pawn) then
            self.crouchBaseline=false
            return
        end
        if crouchPressed(c) then
            if core.locked then
                self:unlock('crouch pressed',not self.rawGuard,true)
            elseif self.rawGuard and activeStance() then
                core:setLB(true)
                core:stanceToggle(true,true)
                N.log('STANCE locked: native crouch with physical guard')
            else
                return
            end
            local movement=c.pawn.CharacterMovement
            if c.pawn.bIsCrouched or N.valid(movement) and movement.bWantsToCrouch then c.pawn:UnCrouch(false) end
        end
        if not core.locked then return end
        local ability=activeStance()
        if ability then
            if ability['Stance Key Down']~=true then ability['Stance Key Down']=true end
            return
        end
        if self.nextResume and c.now<self.nextResume then return end
        self.nextResume=c.now+.15
        if not tag(c,'CharacterState.Space.Ground') then return end
        local stanceClass=N.find(SWORD_STANCE)
        if stanceClass and c.asc:TryActivateAbilityByClass(stanceClass,false) then
            N.log('STANCE resumed through native stance activation')
        end
    end
    return s
end
return M
