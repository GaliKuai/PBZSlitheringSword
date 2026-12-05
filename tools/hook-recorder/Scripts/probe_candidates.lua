local save='/Script/ProjectPBZ.PBZSaveLoadSubsystem:'
local reborn='/PBZCombatAsset/ActorData/Players/Hun/Abilities/HeiMoShang/GA_Hun_HeiMoShang_Reborn.GA_Hun_HeiMoShang_Reborn_C:'
local hud='/Game/PBZContent/UI/FrontEnd/W_BuffBar.W_BuffBar_C:'
local dead='/Game/PBZContent/UI/InGame/Dead/W_PlayerDead.W_PlayerDead_C:'

return {
    {name='SaveLoadSubsystem.TeleportTo',path=save..'TeleportTo',scope='teleport'},
    {name='SaveLoadSubsystem.TeleportToBySaveActorID',path=save..'TeleportToBySaveActorID',scope='teleport'},
    {name='SaveLoadSubsystem.OnCompletedTeleportTo',path=save..'OnCompletedTeleportTo',scope='teleport_result'},
    {name='PBZGameSystem.AddDiedTime',path='/Script/ProjectPBZ.PBZGameSystem:AddDiedTime'},
    {name='PBZGameMode.BroadcastRestartGame',path='/Script/ProjectPBZ.PBZGameMode:BroadcastRestartGame'},
    {name='CharacterWeaponsComponent.OnRestarted',path='/Script/SGameCombatSystem.CharacterWeaponsComponent:OnRestarted',scope='component'},
    {name='PlayerController.ClientSetHUD',path='/Script/Engine.PlayerController:ClientSetHUD',scope='controller'},
    {name='W_PlayerDead.BP_OnActivated',path=dead..'BP_OnActivated',scope='widget',script=true},
    {name='W_PlayerDead.BP_OnDeactivated',path=dead..'BP_OnDeactivated',scope='widget',script=true},
    {name='W_BuffBar.Construct',path=hud..'Construct',scope='widget',script=true},
    {name='W_BuffBar.Destruct',path=hud..'Destruct',scope='widget',script=true},
    {name='HeiMoShang.Reborn.Activate',path=reborn..'K2_ActivateAbility',scope='ability',script=true},
    {name='HeiMoShang.Reborn.End',path=reborn..'K2_OnEndAbility',scope='ability',script=true,captureCancelled=true},
}
