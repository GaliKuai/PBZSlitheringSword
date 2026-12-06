local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/'
local STANCE=ROOT..'Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local PASSIVE=ROOT..'Weapon/SlitheringSword/UpgradeData/GA_SlitheringSword_Passive.GA_SlitheringSword_Passive_C'
local AUTO='Ability.Action.Hun.Special.SlitheringSword.PotentialAttack'
local DODGE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:OnEvadeDamage'
local SPECIAL='/PBZDeflectSystem/Abilities/BP_PlayerPerfectDodge_Base.BP_PlayerPerfectDodge_Base_C:Do Perfect Dodge'
local EXECUTION_DODGE='/PBZDeflectSystem/Abilities/BP_Hun_PerfectDodge_ExecutionBase.BP_Hun_PerfectDodge_ExecutionBase_C:Do Perfect Dodge'
local STANCE_IMPACT='/PBZDeflectSystem/Abilities/BP_StanceAction_Base_Player.BP_StanceAction_Base_Player_C:On Impact'
local RED='Bullet.Tag.Feature.Deflect.RedEye'
local BLUE='Bullet.Tag.Feature.Deflect.'
local PERFECT='Deflect.Result.Perfect'
local STRONG='Deflect.Result.PerfectCounter'

function M.new(N,core,playFilledSegments)
    local s={hooks={}}
    local function same(a,b) return N.sameRef(N.ref(a),b) end
    local function tag(name) return {TagName=FName(name)} end
    local function eligible(c)
        return c and c.alive and core.scope==c.scope and N.softSword(c)
    end
    local function owns(c,ability)
        return eligible(c) and N.valid(ability) and same(ability:GetAvatarActorFromActorInfo(),c.pawn)
    end
    local function property(object,name)
        local ok,value=pcall(function()return object[name]end)
        if ok then return value end
    end
    local function color(action,bullet)
        local kind=property(action,'DeflectBulletType') or property(action,'Deflect Bullet Type')
        if kind==2 then return 'blue' end
        if kind==3 then return 'red' end
        if kind==0 or kind==4 or kind==5 then return 'special' end
        if not N.valid(bullet) then return end
        local hasTag=N.find('/Script/SGameCombatSystem.BulletInterface:HasMatchingTag')
        if not hasTag then return kind==1 and 'ordinary' or nil end
        local function has(name)
            return hasTag(bullet,tag(name),false)==true
        end
        if has(RED) then return 'red' end
        if has(BLUE..'PowerAttack') or has(BLUE..'HoldDeflect') then return 'special' end
        if has(BLUE..'BlueEye') or has(BLUE..'CanDodgeAfterDeflect') or has(BLUE..'ImmediateDodgeAfterDeflect') then
            return 'blue'
        end
        return 'ordinary'
    end
    local function award(c,kind,ability,enemy,bullet,hitTime)
        if not N.valid(bullet) or not N.valid(enemy) or same(enemy,c.pawn) or not same(enemy:GetWorld(),c.world) then return end
        local source=N.object(property(bullet,'BulletSourceAbility'))
        local sourceId=N.valid(source) and (source:GetAddress()..'/'..tostring(property(source,'ActivationCount'))) or '-'
        local hitKey=table.concat({enemy:GetAddress(),bullet:GetAddress(),sourceId},'/')
        local timed=type(hitTime)=='number' and hitTime>0
        local previous=s.lastRed
        if kind=='red' and previous and previous.scope==c.scope and previous.generation==core.generation
            and previous.key==hitKey and (not timed or not previous.hitTime)
            and c.now>=previous.at and c.now-previous.at<.2 then return end
        local identity
        if timed then
            identity=string.format('%.17g',hitTime)
        else
            local generation=property(ability,'ActivationCount')
            if type(generation)~='number' then return end
            identity=ability:GetAddress()..'/'..generation
        end
        local id=hitKey..'/'..identity
        local before=core.energy
        local awarded,previousTier,tier=core:award(kind,id)
        if awarded then
            if kind=='red' then
                s.lastRed={key=hitKey,scope=c.scope,generation=core.generation,at=c.now,hitTime=timed and hitTime}
            end
            N.log(('MOMENTUM award=%s energy=%g->%g'):format(kind,before,core.energy))
            if playFilledSegments and tier>previousTier then playFilledSegments(previousTier+1,tier) end
        end
    end
    function s:guard(ability,payload)
        if core.mode~='purple' or not N.valid(ability) then return end
        local c=N.context()
        if not owns(c,ability) then return end
        local stance=N.path(ability:GetClass())==STANCE
        local result=N.unwrap(payload)
        if not same(N.object(result.DefenderAvatar),c.pawn) then return end
        local outcome=N.text(result.DeflectResult.TagName)
        if outcome~=PERFECT and outcome~=STRONG and outcome~='Deflect.Result.Great' then return end
        local bullet=N.object(result.SourceBullet)
        local kind=color(N.object(result.SourceAction),bullet)
        local enemy=N.object(result.SourceAvatar)
        if kind=='blue' then
            award(c,'blue',ability,enemy,bullet,result.HitGameTime)
        elseif stance and kind=='ordinary' and (outcome==PERFECT or outcome==STRONG) then
            award(c,'guard',ability,enemy,bullet,result.HitGameTime)
        end
    end
    local function evaded(ability,source,sourceBullet,perfect)
        if core.mode~='purple' or N.unwrap(perfect)~=true then return end
        local c=N.context()
        if not owns(c,ability) then return end
        local bullet=N.object(sourceBullet)
        local kind=color(nil,bullet)
        if kind=='ordinary' or kind=='red' then
            award(c,kind=='red' and 'red' or 'dodge',ability,N.object(source),bullet)
        end
    end
    local function perfectDodge(ability,_,receiveFrame)
        if core.mode~='purple' then return end
        local c=N.context()
        if not owns(c,ability) or not ability.bIsActive then return end
        local received=N.unwrap(receiveFrame)
        if not received then return end
        local bullet=N.object(received.Bullet)
        if not N.valid(bullet) then return end
        local frame=ability['Current Frame']
        if not frame or not same(bullet,N.object(frame.SourceBullet)) then return end
        if N.text(frame.DeflectResult.TagName)~=PERFECT then return end
        local defender=N.object(frame.DefenderAvatar)
        if N.valid(defender) and not same(defender,c.pawn) then return end
        local action=N.object(received.SourceAction)
        if not N.valid(action) then action=N.object(frame.SourceAction) end
        local kind=color(action,bullet)
        if kind~='red' then return end
        local enemy=N.object(frame.SourceAvatar)
        if not N.valid(enemy) then enemy=N.object(property(bullet,'BulletOwnerAvatar')) end
        local hitTime=frame.HitGameTime
        if type(hitTime)~='number' or hitTime<=0 then hitTime=received.HitGameTime end
        award(c,'red',ability,enemy,bullet,hitTime)
    end

    function s:release()
        local patch=self.passive
        if not patch then return end
        local ability=N.resolve(patch.ref)
        if ability then
            if patch.increment and ability.PotentialEnergyPerEvent==0 then
                ability.PotentialEnergyPerEvent=patch.increment
            end
            if patch.removedAuto and #ability.ActivateAbilityTagsOnFull.GameplayTags==0 then
                local lib=assert(N.find('/Script/GameplayTags.Default__BlueprintGameplayTagLibrary'))
                ability.ActivateAbilityTagsOnFull=lib:MakeGameplayTagContainerFromTag(tag(AUTO))
            end
        end
        self.passive=nil
    end
    function s:syncPassive(c)
        if not eligible(c) then self:release();return end
        local existing=self.passive and N.resolve(self.passive.ref)
        if existing and self.passive.scope==c.scope and existing.bIsActive then return end
        self:release()
        local cls=N.find(PASSIVE)
        local utils=N.find('/Script/SGameUtils.Default__AbilityUtils')
        local gas=N.find('/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary')
        local lib=N.find('/Script/GameplayTags.Default__BlueprintGameplayTagLibrary')
        if not (cls and utils and gas and lib) then return end
        local handle=utils:FindAbilityByClass(c.asc,cls)
        if not handle or type(handle.Handle)~='number' or handle.Handle<0 then return end
        local out={}
        local ability=N.object(gas:GetGameplayAbilityFromSpecHandle(c.asc,handle,out))
        if not N.valid(ability) or not ability.bIsActive or not owns(c,ability)
            or N.path(ability:GetClass())~=PASSIVE or N.path(ability):find('Default__',1,true) then return end
        local increment=ability.PotentialEnergyPerEvent
        local tags=ability.ActivateAbilityTagsOnFull
        local hasAuto=lib:HasTag(tags,tag(AUTO),true)
        if hasAuto and #tags.GameplayTags~=1 then
            error('native automatic attack tag container changed')
        end
        local patch={ref=N.ref(ability),scope=c.scope,increment=increment,removedAuto=hasAuto}
        self.passive=patch
        local ok,why=pcall(function()
            ability.PotentialEnergyPerEvent=0
            if hasAuto then ability.ActivateAbilityTagsOnFull={GameplayTags={},ParentTags={}} end
            assert(ability.PotentialEnergyPerEvent==0
                and not lib:HasTag(ability.ActivateAbilityTagsOnFull,tag(AUTO),true),'native passive readback failed')
        end)
        if not ok then self:release();error(why) end
        N.log('MOMENTUM original passive suppressed for local Slithering Sword')
    end
    function s:install()
        local function install(path,callback)
            if self.hooks[path] then return true end
            local f=N.find(path)
            if not f or (f:GetFunctionFlags()&0x400)~=0 then return false end
            RegisterHook(path,function(context,...)
                local ok,why=pcall(callback,N.object(context),...)
                if not ok and self.hookError~=tostring(why) then
                    self.hookError=tostring(why)
                    N.log('MOMENTUM event failed: '..self.hookError)
                end
            end)
            self.hooks[path]=true
            return true
        end
        local dodge=install(DODGE,evaded)
        local red=install(SPECIAL,perfectDodge)
        local blueImpact=install(STANCE_IMPACT,function(ability,_,result) self:guard(ability,result) end)
        local executionDodge=install(EXECUTION_DODGE,perfectDodge)
        self.ready=dodge and red and blueImpact and executionDodge
        if self.ready and not self.announced then
            self.announced=true
            N.log('MOMENTUM dodge hooks ready')
        end
    end
    return s
end
return M
