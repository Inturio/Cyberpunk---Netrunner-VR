// A script bridge for the native AccessPoint socket and action. The physical
// plug and its input are provided by the caller.

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRIsOrdinaryPersonalLink() -> Bool {
  let customAction = this.m_personalLinkCustomInteraction;
  return this.HasPersonalLinkSlot() && !this.m_personalLinkForced && !this.m_disablePersonalLinkAutoDisconnect
    && (!TDBID.IsValid(customAction) || Equals(customAction, t"Interactions.None"));
}

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRCanStartPersonalLink() -> Bool {
  return this.IsPersonalLinkDisconnected() && !this.IsDisabled() && this.IsPowered()
    && this.HasNetworkBackdoor() && !this.WasHackingMinigameSucceeded()
    && !this.m_shouldSkipNetrunnerMinigame;
}

@addField(Device) private let nrvPersonalLinkAttemptUntil: Float;

@addMethod(Device)
private final func NetrunnerVRGetPersonalLinkController() -> ref<ScriptableDeviceComponentPS> {
  let ps: ref<ScriptableDeviceComponentPS>;
  if NotEquals(this.GetClassName(), n"AccessPoint") || !IsDefined(this.m_IKslotComponent) {
    return null;
  };
  ps = this.GetDevicePS();
  if !IsDefined(ps) || NotEquals(ps.GetClassName(), n"AccessPointControllerPS")
    || !ps.NetrunnerVRIsOrdinaryPersonalLink() {
    return null;
  };
  return ps;
}

@addMethod(Device)
private final func NetrunnerVRGetPersonalLinkTransform(out socket: WorldTransform) -> Bool {
  let ps = this.NetrunnerVRGetPersonalLinkController();
  let slot: CName;
  if !IsDefined(ps) || !ps.NetrunnerVRCanStartPersonalLink() {
    return false;
  };
  slot = this.GetSlotTag();
  return NotEquals(slot, n"None") && this.m_IKslotComponent.GetSlotTransform(slot, socket);
}

@addMethod(Device)
public final func NetrunnerVRPersonalLinkSocket() -> array<Vector4> {
  let result: array<Vector4>;
  let socket: WorldTransform;
  let position: Vector4;
  let orientation: Quaternion;
  if this.NetrunnerVRGetPersonalLinkTransform(socket) {
    position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(socket));
    position.W = 1.0;
    orientation = WorldTransform.GetOrientation(socket);
    ArrayPush(result, position);
    ArrayPush(result, Vector4(orientation.i, orientation.j, orientation.k, orientation.r));
  };
  return result;
}

// Stable result codes for Lua. The engine remains the owner of disconnects,
// including the automatic disconnect after the mini-game.
@addMethod(Device)
public final func NetrunnerVRPersonalLinkStatus() -> Int32 {
  let ps = this.NetrunnerVRGetPersonalLinkController();
  if !IsDefined(ps) {
    return -1;
  };
  switch ps.GetPersonalLinkStatus() {
    case EPersonalLinkConnectionStatus.NOT_CONNECTED:
      return 0;
    case EPersonalLinkConnectionStatus.CONNECTING:
      return 1;
    case EPersonalLinkConnectionStatus.CONNECTED:
      return 2;
    case EPersonalLinkConnectionStatus.DISCONNECTING:
      return 3;
  };
  return -1;
}

@addMethod(Device)
public final func NetrunnerVRInsertPersonalLink(player: ref<PlayerPuppet>, plugPosition: Vector4) -> Bool {
  let socket: WorldTransform;
  let position: Vector4;
  let ps: ref<ScriptableDeviceComponentPS>;
  let psm: ref<IBlackboard>;
  let menu: ref<IBlackboard>;
  let action: ref<TogglePersonalLink>;
  let choice: InteractionChoice;
  let now: Float;
  let game = this.GetGame();
  let defs = GetAllBlackboardDefs();
  if !IsDefined(player) || player.IsDead() || !(plugPosition.W >= 0.5)
    || NotEquals(GameInstance.GetPlayerSystem(game).GetLocalPlayerControlledGameObject(), player)
    || !this.NetrunnerVRGetPersonalLinkTransform(socket) {
    return false;
  };
  position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(socket));
  position.W = 1.0;
  if !(Vector4.Distance(position, Vector4(plugPosition.X, plugPosition.Y, plugPosition.Z, 1.0)) <= 0.05) {
    return false;
  };
  ps = this.GetDevicePS();
  psm = player.GetPlayerStateMachineBlackboard();
  menu = GameInstance.GetBlackboardSystem(game).Get(defs.UI_System);
  if !ps.IsInDirectInteractionRange() || !ps.IsInteractive()
    || !IsDefined(psm) || !IsDefined(menu) || menu.GetBool(defs.UI_System.IsInMenu)
    || psm.GetBool(defs.PlayerStateMachine.IsInteractingViaPersonalLink)
    || psm.GetBool(defs.PlayerStateMachine.IsInteractingWithDevice)
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.BlockDeviceInteractions")
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoWorldInteractions")
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.PhoneCallRestriction") {
    return false;
  };
  now = EngineTime.ToFloat(GameInstance.GetSimTime(game));
  if now < this.nrvPersonalLinkAttemptUntil {
    return false;
  };
  action = ps.GetActionByName(n"TogglePersonalLink",
    ps.GenerateContext(gamedeviceRequestType.Direct, Device.GetInteractionClearance(), player, this.GetEntityID())) as TogglePersonalLink;
  if !IsDefined(action) || action.IsInactive() || !action.IsInteractionChoiceValid()
    || action.m_shouldSkipMiniGame || !ps.IsPersonalLinkDisconnected()
    || NotEquals(action.m_cachedStatus, EPersonalLinkConnectionStatus.NOT_CONNECTED) {
    return false;
  };
  choice = action.GetInteractionChoice();
  if ChoiceTypeWrapper.IsType(choice.choiceMetaData.type, gameinteractionsChoiceType.CheckFailed) {
    return false;
  };
  // The persistency event changes the device state after dispatch. Reject a
  // duplicate insertion impulse during that interval.
  this.nrvPersonalLinkAttemptUntil = now + 0.5;
  if this.ExecuteAction(action, player) {
    return true;
  };
  this.nrvPersonalLinkAttemptUntil = 0.0;
  return false;
}
