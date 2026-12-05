-- UE4SS 1ceefac8 converts returned structs to reflected-field Lua tables.
-- GameplayEffectSpecHandle.Data is NOT reflected. Consume the original return
-- inside the native post hook, before its parameter storage goes out of scope.
local M={}
function M.new(N,gas)
    local pending,registered
    local path='/Script/GameplayAbilities.AbilitySystemBlueprintLibrary:MakeSpecHandle'
    local function install()
        if registered then return end
        RegisterHook(path,function()end,function(_,result,effect,instigator,causer)
            local p=pending
            if not p then return end
            local function matches(param,wanted)
                local o=N.unwrap(param)
                return N.valid(o) and o:GetAddress()==wanted:GetAddress()
            end
            -- Never consume or alter unrelated game/other-mod calls.
            if not matches(effect,p.effect) or not matches(instigator,p.pawn) or not matches(causer,p.pawn) then return end
            pending=nil;p.called=true
            p.ok,p.err=pcall(function()
                local spec=N.unwrap(result)
                assert(spec:type()=='UScriptStruct','Spec return did not preserve native userdata')
                local actual=gas():GetGameplayEffectFromSpecHandle(spec)
                assert(N.valid(actual) and actual:GetAddress()==p.effect:GetAddress(),'Spec effect identity lost')
                assert(gas():GetDurationPolicyFromGameplayEffectSpecHandle(spec)==2,'Spec is not HasDuration')
                -- These mutate the SAME native shared Spec. Ignore their lossy
                -- Lua table return values; never assign those back to spec.
                gas():SetDuration(spec,p.duration)
                if p.value~=nil then gas():AssignSetByCallerMagnitude(spec,FName('AttributeOpMagnitude'),p.value)end
                assert(gas():IsDurationGameplayEffectSpecHandle(spec),'Spec duration check failed')
                p.consume(p.asc:BP_ApplyGameplayEffectSpecToSelf(spec))
            end)
            -- No return override, no native pointer escapes this callback.
        end)
        registered=true
    end
    local bridge={}
    function bridge.apply(effect,pawn,asc,value,duration,consume)
        assert(not pending,'recursive Spec request')
        assert(N.valid(effect) and effect.DurationPolicy==2,'refuse non-duration asset')
        assert(type(duration)=='number'and duration>0 and duration<math.huge,'invalid effect duration')
        install()
        local p={effect=effect,pawn=pawn,asc=asc,value=value,duration=duration,consume=consume}
        pending=p
        local ok,err=pcall(function()gas():MakeSpecHandle(effect,pawn,pawn,1)end)
        pending=nil
        assert(ok,err)
        assert(p.called,'native Spec post hook did not run; no fallback allowed')
        assert(p.ok,p.err)
    end
    return bridge
end
return M
