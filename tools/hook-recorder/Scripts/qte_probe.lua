-- Exact QTE candidates, read-only; no object enumeration or ability traversal.
local M={};local P='/Script/ProjectPBZ.'
local A='/PBZCombatAsset/Prototypes/Actions/'
local W='/PBZCombatAsset/Config/WG_ExecutePoint_ShachiWeapon.WG_ExecutePoint_ShachiWeapon_C:'
M.candidates={
    {name='Execution.Perform',path='/Script/SGameExecution.ExecutionComponent:PerformExecution',kind='execution',returns=true},
    {name='Execution.CanPerform',path='/Script/SGameExecution.ExecutionComponent:CanPerformExecution',kind='execution',returns=true,transition=true},
    {name='Execution.OverrideTarget',path='/Script/SGameExecution.ExecutionComponent:OverrideExecutionTarget',kind='execution'},
    {name='QTE.CreateTask',path=P..'AbilityTask_RegisterQTE:CreateQTETask',kind='factory',returns=true},
    {name='QTE.CreateLongPress',path=P..'AbilityTask_RegisterQTE:LongPressQTETask',kind='factory',returns=true},
    {name='QTE.InputCompleted',path=P..'AbilityTask_RegisterQTE:OnInputActionCompleted',kind='task'},
    {name='QTE.Clicked',path=P..'RegisterQTEExtensionObj:QTEClicked',kind='extension'},
    {name='QTE.Completed',path=P..'RegisterQTEExtensionObj:QTECompleted',kind='extension'},
    {name='QTE.Failed',path=P..'RegisterQTEExtensionObj:QTEFailed',kind='extension'},
    {name='QTE.Deactivate',path=P..'RegisterQTEExtensionObj:Deactivate',kind='extension'},
    {name='Controller.ApplyQTE',path=P..'PBZPlayerController:ApplyQTE',kind='controller'},
    {name='Controller.QTEPressed',path=P..'PBZPlayerController:ChangeParam_QTEPressed',kind='controller'},
    {name='Controller.FinishByInput',path=P..'PBZPlayerController:FinishQTEByInputAction',kind='controller'},
    {name='Controller.FinishObject',path=P..'PBZPlayerController:FinishQTEObject',kind='controller'},
    {name='ShachiWidget.Construct',path=W..'Construct',kind='widget',script=true},
    {name='ShachiWidget.Shown',path=W..'OnExecutionWidgetShown',kind='widget',script=true},
    {name='ShachiWidget.Destruct',path=W..'Destruct',kind='widget',script=true},
    {name='ShachiWidget.StartVFX',path=W..'NS_QTE_Start_Event',kind='widget',script=true},
    {name='ShachiWidget.SuccessVFX',path=W..'NS_QTE_Finish_Event',kind='widget',script=true},
    {name='ShachiWidget.FailVFX',path=W..'NS_QTE_Fail_Event',kind='widget',script=true},
    {name='ShachiAbility.Activate',path='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:K2_ActivateAbility',kind='ability',script=true},
    {name='ShachiAbility.End',path='/PBZCombatAsset/Prototypes/Abilities/Base/PBZ_ShachiWeaponExecutionBase.PBZ_ShachiWeaponExecutionBase_C:K2_OnEndAbility',kind='ability',script=true},
}
for _,name in ipairs({'GAA_ExecutionQTE','GAA_QTE','GAA_WaitQTEInput'})do
    for _,event in ipairs({'Received_ActionBegin','Received_ActionEnd'})do
        M.candidates[#M.candidates+1]={name=name..'.'..event,path=A..name..'.'..name..'_C:'..event,kind='action',script=true}
    end
end
local function unwrap(x)local ok,v=pcall(function()return x:get()end);return ok and v or x end
local function valid(x)local ok,v=pcall(function()return x:IsValid()end);return ok and v==true end
local function get(o,k)local ok,v=pcall(function()return o[k]end);if ok then return unwrap(v)end end
local function text(x)
    if valid(x)then return x:GetFullName()end
    if type(x)=='string'or type(x)=='number'or type(x)=='boolean'then return tostring(x)end
    local ok,v=pcall(function()return x:ToString()end);return ok and v or ''
end
local function localPawn(p)
    if not valid(p)then return end
    local pc=get(p,'Controller');if valid(pc)and pc:IsLocalPlayerController()then return p end
end
local clock,clockTried
function M.capture(row,phase,context,...)
    local args={...};local obj=unwrap(context);local result
    if phase=='post'and row.returns then result=unwrap(args[1]);table.remove(args,1)end
    for i=1,#args do args[i]=unwrap(args[i])end
    local pawn,owner='','unresolved'
    if row.kind=='factory'then
        pawn=localPawn(args[1]);if not pawn then return end
        if valid(result)then obj=result end;owner='local'
    elseif row.kind=='controller'then
        if not valid(obj)or not obj:IsLocalPlayerController()then return end
        pawn=get(obj,'Pawn');owner='local'
    elseif row.kind=='execution'then
        if not valid(obj)then return end;pawn=localPawn(obj:GetOwner());if not pawn then return end;owner='local'
    elseif row.kind=='ability'then
        if not valid(obj)then return end;pawn=localPawn(obj:GetAvatarActorFromActorInfo());if not pawn then return end;owner='local'
    elseif row.kind=='action'then
        if not valid(obj)then return end;pawn=localPawn(obj:GetAvatarActor());if not pawn then return end;owner='local'
    elseif row.kind=='widget'then
        if not valid(obj)then return end;local pc=obj:GetOwningPlayer()
        if valid(pc)then if not pc:IsLocalPlayerController()then return end;pawn=get(pc,'Pawn');owner='local'end
    elseif not valid(obj)then return end
    local parts={'owner='..owner};local function put(k,v)if v~=nil then parts[#parts+1]=k..'='..text(v)end end
    put('return',result)
    if row.kind=='execution'then
        put('channel',args[1]);local info=get(obj,'CurrentExecutionInfo')
        if info then put('target',get(info,'Target'));put('executor',get(info,'Executor'));put('execution_start',get(info,'StartTime'))end
        if row.returns and phase=='post'then local tag=args[2];put('resolved_type',tag and get(tag,'TagName'))end
    elseif row.kind=='factory'then
        put('avatar',args[1]);put('time_or_input',args[2]);put('input_or_position',args[3])
        if row.name=='QTE.CreateTask'then put('config_row',args[6]);put('create_ui',args[7])end
    elseif row.kind=='controller'then
        put('input_or_object',args[1]);put('row_or_alpha',args[2]);put('pressed',args[3]);put('voluntary_exit',args[4])
    end
    if row.kind=='task'or row.kind=='factory'then
        put('total_time',get(obj,'TotalTime'));put('current_time',get(obj,'CurrentTime'));put('input',get(obj,'ListenInputAction'))
        put('input_completed',get(obj,'bInputActionCompleted'));put('extension',get(obj,'ExtensionObj'))
    end
    if row.kind=='extension'then
        put('config_row',get(obj,'ConfigRowName'));put('input',get(obj,'InputAction'));put('finished',get(obj,'bFinished'));put('create_ui',get(obj,'bCreateUI'))
    elseif row.kind=='ability'then put('activation',get(obj,'ActivationCount'));put('arg1',args[1])
    elseif row.kind=='action'then
        local ability=obj:GetAbility();put('ability',ability);put('activation',get(ability,'ActivationCount'))
        put('qte_name',get(obj,'QTEName'));put('success',get(obj,'Success'));put('task',get(obj,'Async Task'))
    end
    if valid(pawn)then
        local ok,t=pcall(function()
            if not clockTried then clockTried=true;clock=StaticFindObject('/Script/Engine.Default__GameplayStatics')end
            if valid(clock)then return clock:GetTimeSeconds(pawn)end
        end)
        if ok then put('game_seconds',t)end
    end
    local value=table.concat(parts,'; ')
    -- CanPerform is called frequently. Retain transitions, not every frame.
    if row.transition then
        local key=text(obj)..'/'..phase..'/'..text(args[1]);local state=text(result)
        row.last=row.last or{};if row.last[key]==state then row.suppressed=(row.suppressed or 0)+1;return end;row.last[key]=state
    end
    if (row.saved or 0)>=128 then row.suppressed=(row.suppressed or 0)+1;return end
    row.saved=(row.saved or 0)+1
    return {pawn=text(pawn),object=text(obj),value=value}
end
return M
