local M={}
local ROOT='/PBZCombatAsset/ActorData/Players/Hun/'
local STANCE=ROOT..'Abilities/SlitheringSword/GA_Hun_SlitheringSword_Stance.GA_Hun_SlitheringSword_Stance_C'
local PASSIVE=ROOT..'Weapon/SlitheringSword/UpgradeData/GA_SlitheringSword_Passive.GA_SlitheringSword_Passive_C'
local AUTO='Ability.Action.Hun.Special.SlitheringSword.PotentialAttack'
local DODGE='/PBZDeflectSystem/Abilities/BP_PlayerDodge_Base.BP_PlayerDodge_Base_C:OnEvadeDamage'
local SPECIAL='/PBZDeflectSystem/Abilities/BP_PlayerPerfectDodge_Base.BP_PlayerPerfectDodge_Base_C:Do Perfect Dodge'
local RED='Bullet.Tag.Feature.Deflect.RedEye'
local BLUE='Bullet.Tag.Feature.Deflect.'
local PERFECT='Deflect.Result.Perfect'
local STRONG='Deflect.Result.PerfectCounter'

function M.new(N,core)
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
        if kind==4 or kind==5 then return 'special' end
        local lib=N.find('/Script/GameplayTags.Default__BlueprintGameplayTagLibrary')
        local data=N.object(property(bullet,'BulletData'))
        local live=property(bullet,'BulletTags')
        local base=N.valid(data) and data.BulletTags
        if not lib or not (live or base or kind==0 or kind==1) then return end
        local function has(name)
            return (live and lib:HasTag(live,tag(name),false))
                or (base and lib:HasTag(base,tag(name),false))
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
        local identity
        if type(hitTime)=='number' and hitTime>0 then
            identity=string.format('%.17g',hitTime)
        else
            local generation=property(ability,'ActivationCount')
            if type(generation)~='number' then return end
            identity=ability:GetAddress()..'/'..generation
        end
        local id=table.concat({enemy:GetAddress(),bullet:GetAddress(),sourceId,identity},'/')
        local before=core.energy
        if core:award(kind,id) then
            N.log(('MOMENTUM award=%s energy=%g->%g'):format(kind,before,core.energy))
        end
    end
    function s:guard(ability,result)
        if not N.valid(ability) or N.path(ability:GetClass())~=STANCE then return end
        local c=N.context()
        if not owns(c,ability) or not same(N.object(result.DefenderAvatar),c.pawn) then return end
        local outcome=N.text(result.DeflectResult.TagName)
        local bullet=N.object(result.SourceBullet)
        local kind=color(N.object(result.SourceAction),bullet)
        local enemy=N.object(result.SourceAvatar)
        if kind=='blue' and (outcome==PERFECT or outcome==STRONG or outcome=='Deflect.Result.Great') then
            award(c,'blue',ability,enemy,bullet,result.HitGameTime)
        elseif kind=='ordinary' and (outcome==PERFECT or outcome==STRONG) then
            award(c,'guard',ability,enemy,bullet,result.HitGameTime)
        end
    end
    local function evaded(ability,source,sourceBullet,perfect)
        if N.unwrap(perfect)~=true then return end
        local c=N.context()
        if not owns(c,ability) then return end
        local bullet=N.object(sourceBullet)
        if color(nil,bullet)=='ordinary' then
            award(c,'dodge',ability,N.object(source),bullet)
        end
    end
    local function perfectDodge(ability,_,receiveFrame)
        local c=N.context()
        if not owns(c,ability) or not ability.bIsActive then return end
        local frame=ability['Current Frame']
        if N.text(frame.DeflectResult.TagName)~=PERFECT or not same(N.object(frame.DefenderAvatar),c.pawn) then return end
        local bullet=N.object(frame.SourceBullet)
        local received=N.unwrap(receiveFrame)
        if not received or not same(bullet,N.object(received.Bullet)) or frame.HitGameTime~=received.HitGameTime then return end
        if color(N.object(frame.SourceAction),bullet)=='red' then
            award(c,'red',ability,N.object(frame.SourceAvatar),bullet,frame.HitGameTime)
        end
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
        self.ready=dodge and red
        if self.ready and not self.announced then
            self.announced=true
            N.log('MOMENTUM dodge hooks ready')
        end
    end
    return s
end
return M
