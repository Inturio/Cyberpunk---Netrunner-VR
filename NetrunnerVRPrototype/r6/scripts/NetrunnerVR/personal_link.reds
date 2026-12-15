// NetrunnerVR · lien personnel physique. Lua tient la vraie fiche du jeu et dessine le câble ; ces
// méthodes exposent les prises physiques proches et font passer le branchement par l'action
// native du périphérique. Le jeu garde la connexion, le mini-jeu et la déconnexion.
// Le compilateur du jeu ne connaît pas `continue` : les boucles sautent par conditions imbriquées.

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkOrdinary() -> Bool {
  let customAction = this.m_personalLinkCustomInteraction;
  return this.HasPersonalLinkSlot() && !this.m_personalLinkForced && !this.m_disablePersonalLinkAutoDisconnect
    && (!TDBID.IsValid(customAction) || Equals(customAction, t"Interactions.None"));
}

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkCanStart() -> Bool {
  if (this.IsMarkedAsQuest() || this.IsAnyMasterFlaggedAsQuest() || IsNameValid(this.GetFactToDisableQuestMarkName()))
    && this.SceneInteractionsBlocked() {
    return false;
  };
  return this.IsInteractive() && !this.IsLockedViaSequencer() && this.IsPersonalLinkDisconnected()
    && !this.IsDisabled() && this.IsPowered() && !this.GetTakeOverControlSystem().IsDeviceControlled()
    && this.HasNetworkBackdoor() && !this.WasHackingMinigameSucceeded() && !this.m_shouldSkipNetrunnerMinigame;
}

// A native, physical personal link on this particular device instance.
@addMethod(Device)
public final func NetrunnerVRLinkController() -> ref<ScriptableDeviceComponentPS> {
  let ps: ref<ScriptableDeviceComponentPS>;
  let accessPoint: ref<AccessPointControllerPS>;
  if !IsDefined(this.m_personalLinkComponent) || !IsDefined(this.m_IKslotComponent)
    || !IsNameValid(this.GetSlotTag()) {
    return null;
  };
  ps = this.GetDevicePS();
  accessPoint = ps as AccessPointControllerPS;
  if !IsDefined(ps) || (IsDefined(accessPoint) && accessPoint.IsVirtual()) || !ps.NetrunnerVRLinkOrdinary() {
    return null;
  };
  return ps;
}

@addMethod(Device)
public final func NetrunnerVRLinkSlotTransform(out socket: WorldTransform) -> Bool {
  let slot: CName = n"personalLinkSlot";
  if !IsDefined(this.m_IKslotComponent) {
    return false;
  };
  if TweakDBInterface.GetBool(t"Items.personal_link.isIKEnabled", false) {
    slot = this.GetSlotTag();
  };
  return IsNameValid(slot) && this.m_IKslotComponent.GetSlotTransform(slot, socket);
}

// The native slot drives the workspot's hand pose. On supported devices the visible connector has
// a separate mesh transform and can sit at a different angle. Its opening is centred on the XY plane.
@addMethod(Device)
private final func NetrunnerVRLinkVisualMesh() -> ref<MeshComponent> {
  let mesh: ref<MeshComponent>;
  let names: array<CName>;
  let i: Int32;
  if IsDefined(this as VendingMachine) {
    mesh = this.FindComponentByName(n"personal_link") as MeshComponent;
    if IsDefined(mesh) && mesh.IsEnabled() {
      return mesh;
    };
  };
  ArrayPush(names, n"access_point_socket_a_entropy");
  ArrayPush(names, n"access_point_socket_b_entropy");
  ArrayPush(names, n"access_point_socket_c_kitsch");
  ArrayPush(names, n"access_point_socket_d_kitsch");
  ArrayPush(names, n"access_point_socket_e_neomil");
  ArrayPush(names, n"access_point_socket_f_neomil");
  ArrayPush(names, n"access_point_socket_g_neokitsch");
  ArrayPush(names, n"access_point_socket_h_neokitsch");
  while i < ArraySize(names) {
    mesh = this.FindComponentByName(names[i]) as MeshComponent;
    if IsDefined(mesh) && mesh.IsEnabled() {
      return mesh;
    };
    i += 1;
  };
  return null;
}

@addMethod(Device)
public final func NetrunnerVRLinkVisualSocket() -> array<Vector4> {
  let result: array<Vector4>;
  let nativeSlot: WorldTransform;
  let nativePosition: Vector4;
  let position: Vector4;
  let rotation: Quaternion;
  let mesh: ref<MeshComponent>;
  let matrix: Matrix;
  let depth: Float = 0.00582;
  if !IsDefined(this.NetrunnerVRLinkController()) || !this.NetrunnerVRLinkSlotTransform(nativeSlot) {
    return result;
  };
  mesh = this.NetrunnerVRLinkVisualMesh();
  if !IsDefined(mesh) {
    return result;
  };
  matrix = mesh.GetLocalToWorld();
  if !Matrix.IsOk(matrix) {
    return result;
  };
  // Depth is measured from the mesh origin to its front rim. The D variant is recentered by design.
  switch mesh.GetName() {
    case n"access_point_socket_b_entropy":
      depth = 0.00637;
      break;
    case n"access_point_socket_d_kitsch":
      depth = 0.00313;
      break;
    case n"access_point_socket_e_neomil":
    case n"access_point_socket_f_neomil":
      depth = 0.00607;
      break;
  };
  position = Matrix.GetTranslation(matrix) + Matrix.GetAxisZ(matrix) * depth;
  position.W = 1.0;
  nativePosition = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(nativeSlot));
  nativePosition.W = 1.0;
  if Vector4.Distance(position, nativePosition) > 0.30 {
    return result;
  };
  rotation = Matrix.ToQuat(matrix);
  ArrayPush(result, position);
  ArrayPush(result, Vector4(rotation.i, rotation.j, rotation.k, rotation.r));
  return result;
}

// The socket of an access point the link can enter now: [position, orientation as i, j, k, r].
@addMethod(Device)
public final func NetrunnerVRLinkSocket() -> array<Vector4> {
  let result: array<Vector4>;
  let socket: WorldTransform;
  let position: Vector4;
  let orientation: Quaternion;
  let ps = this.NetrunnerVRLinkController();
  if IsDefined(ps) && ps.NetrunnerVRLinkCanStart() && this.NetrunnerVRLinkSlotTransform(socket) {
    position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(socket));
    position.W = 1.0;
    orientation = WorldTransform.GetOrientation(socket);
    ArrayPush(result, position);
    ArrayPush(result, Vector4(orientation.i, orientation.j, orientation.k, orientation.r));
  };
  return result;
}

// The socket of the device the plug is in, whatever the link state: the plug stays there until the
// player takes it back.
@addMethod(Device)
public final func NetrunnerVRLinkHeldSocket() -> array<Vector4> {
  let result: array<Vector4>;
  let socket: WorldTransform;
  let position: Vector4;
  let orientation: Quaternion;
  if IsDefined(this.m_IKslotComponent) && this.NetrunnerVRLinkSlotTransform(socket) {
    position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(socket));
    position.W = 1.0;
    orientation = WorldTransform.GetOrientation(socket);
    ArrayPush(result, position);
    ArrayPush(result, Vector4(orientation.i, orientation.j, orientation.k, orientation.r));
  };
  return result;
}

// Personal Link can handle additional devices. Only expose real slots on devices outside the
// standard network route, with no quest interaction to override.
@addMethod(Device)
public final func NetrunnerVRLinkExternalSocket() -> array<Vector4> {
  let empty: array<Vector4>;
  let ps = this.NetrunnerVRLinkController();
  if !IsDefined(ps) || ps.HasNetworkBackdoor() || !ps.IsInteractive() || !ps.IsPowered()
    || ps.IsDisabled() || ps.IsMarkedAsQuest() || ps.IsAnyMasterFlaggedAsQuest()
    || IsNameValid(ps.GetFactToDisableQuestMarkName()) {
    return empty;
  };
  return this.NetrunnerVRLinkHeldSocket();
}

// 0 not connected, 1 connecting, 2 connected, 3 disconnecting.
@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkStatusCode() -> Int32 {
  let status = this.GetPersonalLinkStatus();
  if Equals(status, EPersonalLinkConnectionStatus.CONNECTING) {
    return 1;
  };
  if Equals(status, EPersonalLinkConnectionStatus.CONNECTED) {
    return 2;
  };
  if Equals(status, EPersonalLinkConnectionStatus.DISCONNECTING) {
    return 3;
  };
  return 0;
}

@addMethod(Device)
public final func NetrunnerVRLinkStatus() -> Int32 {
  let ps = this.NetrunnerVRLinkController();
  return IsDefined(ps) ? ps.NetrunnerVRLinkStatusCode() : -1;
}

// Keep the persistency state of the plug's exact device while its entity may stream out.
@addField(PlayerPuppet)
private let nrvLinkOwnedDevice: ref<ScriptableDeviceComponentPS>;

@addField(PlayerPuppet)
private let nrvLinkFreeBodyDevice: EntityID;

@addField(PlayerPuppet)
private let nrvLinkOwnsDeviceInteractionFlag: Bool;

public enum NetrunnerVRLinkPending {
  None = 0,
  Inserting = 1,
  Cancelled = 2
}

@addField(ScriptableDeviceComponentPS)
private let nrvLinkPendingActor: EntityID;

@addField(ScriptableDeviceComponentPS)
private let nrvLinkPendingCancelled: Bool;

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkSetPending(actor: EntityID, cancelled: Bool) {
  this.nrvLinkPendingActor = actor;
  this.nrvLinkPendingCancelled = cancelled;
}

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkPending(actor: EntityID) -> NetrunnerVRLinkPending {
  if !EntityID.IsDefined(actor) || NotEquals(this.nrvLinkPendingActor, actor) {
    return NetrunnerVRLinkPending.None;
  };
  return this.nrvLinkPendingCancelled ? NetrunnerVRLinkPending.Cancelled : NetrunnerVRLinkPending.Inserting;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkBeginFreeBody(device: EntityID, fromVRInsert: Bool) -> Bool {
  if Equals(this.nrvLinkFreeBodyDevice, device) {
    return true;
  };
  if !fromVRInsert || EntityID.IsDefined(this.nrvLinkFreeBodyDevice) || !this.NetrunnerVRBreachAuthorized(device) {
    return false;
  };
  this.nrvLinkFreeBodyDevice = device;
  let psm = this.GetPlayerStateMachineBlackboard();
  let def = GetAllBlackboardDefs().PlayerStateMachine;
  this.nrvLinkOwnsDeviceInteractionFlag = IsDefined(psm) && !psm.GetBool(def.IsInteractingWithDevice);
  if this.nrvLinkOwnsDeviceInteractionFlag {
    // Keep the stock upper-body equipment restrictions without starting the workspot.
    psm.SetBool(def.IsInteractingWithDevice, true, true);
  };
  SaveLocksManager.RequestSaveLockAdd(this.GetGame(), n"NetrunnerVRPhysicalLink");
  return true;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkEndFreeBody(device: EntityID) -> Bool {
  this.NetrunnerVRBreachCancelAuthorization(device);
  if !EntityID.IsDefined(device) || NotEquals(this.nrvLinkFreeBodyDevice, device) {
    return false;
  };
  let empty: EntityID;
  this.nrvLinkFreeBodyDevice = empty;
  if this.nrvLinkOwnsDeviceInteractionFlag {
    this.nrvLinkOwnsDeviceInteractionFlag = false;
    let psm = this.GetPlayerStateMachineBlackboard();
    let def = GetAllBlackboardDefs().PlayerStateMachine;
    if IsDefined(psm) && !psm.GetBool(def.IsUIZoomDevice) && !psm.GetBool(def.IsControllingDevice) {
      psm.SetBool(def.IsInteractingWithDevice, false, true);
    };
  };
  SaveLocksManager.RequestSaveLockRemove(this.GetGame(), n"NetrunnerVRPhysicalLink");
  return true;
}

@wrapMethod(Device)
protected cb func OnTogglePersonalLink(evt: ref<TogglePersonalLink>) -> Bool {
  let executor = evt.GetExecutor() as GameObject;
  let player: ref<PlayerPuppet>;
  let ps = this.GetDevicePS();
  let status = ps.GetPersonalLinkStatus();
  let device = this.GetEntityID();
  let empty: EntityID;
  let pending: NetrunnerVRLinkPending;
  if Equals(status, EPersonalLinkConnectionStatus.CONNECTING) {
    if !IsDefined(executor) {
      executor = this.GetPlayerMainObject();
    };
    player = executor as PlayerPuppet;
    if IsDefined(player) {
      pending = ps.NetrunnerVRLinkPending(player.GetEntityID());
      if Equals(pending, NetrunnerVRLinkPending.Cancelled) {
        this.UpdateDeviceState();
        return false;
      };
      if Equals(pending, NetrunnerVRLinkPending.Inserting) {
        ps.NetrunnerVRLinkSetPending(empty, false);
      };
      if ps.NetrunnerVRLinkOrdinary() && player.NetrunnerVRLinkBeginFreeBody(device, Equals(pending, NetrunnerVRLinkPending.Inserting)) {
        // The device PS still completes the connection, while the VR cable supplies the visuals.
        this.UpdateDeviceState();
        return false;
      };
    };
  } else {
    player = executor as PlayerPuppet;
    if Equals(status, EPersonalLinkConnectionStatus.DISCONNECTING) && IsDefined(player)
      && (player.NetrunnerVRLinkEndFreeBody(device) || Equals(ps.NetrunnerVRLinkPending(player.GetEntityID()), NetrunnerVRLinkPending.Cancelled)) {
      this.UpdateDeviceState();
      return false;
    };
  };
  return wrappedMethod(evt);
}

@wrapMethod(ScriptableDeviceComponentPS)
public final func OnTogglePersonalLink(evt: ref<TogglePersonalLink>) -> EntityNotificationType {
  let empty: EntityID;
  let executor = evt.GetExecutor() as GameObject;
  if !IsDefined(executor) {
    executor = this.GetPlayerMainObject();
  };
  if Equals(this.GetPersonalLinkStatus(), EPersonalLinkConnectionStatus.NOT_CONNECTED) && IsDefined(executor)
    && Equals(this.NetrunnerVRLinkPending(executor.GetEntityID()), NetrunnerVRLinkPending.Cancelled) {
    // Lua may shut down before the initial native action leaves the PS queue.
    this.NetrunnerVRLinkSetPending(empty, false);
    return EntityNotificationType.DoNotNotifyEntity;
  };
  let notification = wrappedMethod(evt);
  if Equals(this.GetPersonalLinkStatus(), EPersonalLinkConnectionStatus.NOT_CONNECTED) {
    this.NetrunnerVRLinkSetPending(empty, false);
    let player = this.GetPlayerMainObject() as PlayerPuppet;
    if IsDefined(player) {
      // This also runs if the device entity has streamed out before the disconnect event.
      player.NetrunnerVRLinkEndFreeBody(PersistentID.ExtractEntityID(this.GetID()));
    };
  };
  return notification;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkOwnDevice(ps: ref<ScriptableDeviceComponentPS>) {
  this.nrvLinkOwnedDevice = ps;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkOwnsActiveConnection() -> Bool {
  return IsDefined(this.nrvLinkOwnedDevice) && this.nrvLinkOwnedDevice.NetrunnerVRLinkStatusCode() > 0;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkOwnedStatus(device: EntityID) -> Int32 {
  let ps = this.nrvLinkOwnedDevice;
  if !IsDefined(ps) || !Equals(PersistentID.ExtractEntityID(ps.GetID()), device) {
    return -1;
  };
  return ps.NetrunnerVRLinkStatusCode();
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkDisconnect(device: EntityID) -> Bool {
  let status = this.NetrunnerVRLinkOwnedStatus(device);
  if status < 0 || status > 2 || !this.nrvLinkOwnedDevice.NetrunnerVRLinkOrdinary()
    || NotEquals(GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject(), this) {
    return false;
  };
  let actor = this.GetEntityID();
  let pending = this.nrvLinkOwnedDevice.NetrunnerVRLinkPending(actor);
  if Equals(pending, NetrunnerVRLinkPending.Cancelled) {
    return true;
  };
  if Equals(pending, NetrunnerVRLinkPending.Inserting) && status <= 1 {
    this.nrvLinkOwnedDevice.NetrunnerVRLinkSetPending(actor, true);
  };
  this.NetrunnerVRBreachCancelAuthorization(device);
  if status == 0 {
    return Equals(pending, NetrunnerVRLinkPending.Inserting);
  };
  this.nrvLinkOwnedDevice.DisconnectPersonalLink(this, n"direct");
  return true;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkAbortBreach(device: EntityID) -> Bool {
  let status = this.NetrunnerVRLinkOwnedStatus(device);
  if (status != 1 && status != 2) || !this.NetrunnerVRBreachNetworkActive(device)
    || !this.nrvLinkOwnedDevice.NetrunnerVRLinkOrdinary()
    || NotEquals(GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject(), this) {
    return false;
  };
  // Follow the device's normal cancellation, without changing puzzle success or attempts.
  this.nrvLinkOwnedDevice.FinalizeNetrunnerDive(HackingMinigameState.Unknown);
  return true;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkReleaseDevice(device: EntityID) -> Void {
  if this.NetrunnerVRLinkOwnedStatus(device) == 0 {
    this.NetrunnerVRLinkEndFreeBody(device);
    this.NetrunnerVRBreachEndWorld(device);
    this.NetrunnerVRBreachClearReleasedNetwork(device);
    this.nrvLinkOwnedDevice = null;
  };
}

@addField(Device)
private let nrvLinkAttemptUntil: Float;

@addMethod(ScriptableDeviceComponentPS)
public final func NetrunnerVRLinkDirectAction(context: GetActionsContext) -> ref<DeviceAction> {
  let actions: array<ref<DeviceAction>>;
  let action: ref<ScriptableDeviceAction>;
  let link: ref<TogglePersonalLink>;
  let hack: ref<ActionHacking>;
  let choice: InteractionChoice;
  let i: Int32;
  this.GetActions(actions, context);
  this.FinalizeGetActions(actions);
  while i < ArraySize(actions) {
    action = actions[i] as ScriptableDeviceAction;
    i += 1;
    if IsDefined(action) && !action.IsInactive() && action.IsInteractionChoiceValid() {
      choice = action.GetInteractionChoice();
      if ArraySize(choice.data) > 0 && !ChoiceTypeWrapper.IsType(choice.choiceMetaData.type, gameinteractionsChoiceType.CheckFailed) {
        link = action as TogglePersonalLink;
        hack = action as ActionHacking;
        if IsDefined(link) && !link.m_shouldSkipMiniGame
          && Equals(link.m_cachedStatus, EPersonalLinkConnectionStatus.NOT_CONNECTED) {
          return link;
        };
        if IsDefined(hack) && hack.WasPassed() {
          return hack;
        };
      };
    };
  };
  return null;
}

// The plug entered the socket: the native action, with the checks of the interaction it replaces.
// 1 accepted; refusals: -1 no socket, -2 too far, -3 player state, -4 too soon, -5 no valid action,
// -6 execution refused.
@addMethod(Device)
public final func NetrunnerVRLinkInsert(player: ref<PlayerPuppet>, plug: Vector4) -> Int32 {
  let game = this.GetGame();
  let defs = GetAllBlackboardDefs();
  let ps = this.NetrunnerVRLinkController();
  let socket: WorldTransform;
  let visual: array<Vector4>;
  let position: Vector4;
  let psm: ref<IBlackboard>;
  let menu: ref<IBlackboard>;
  let context: GetActionsContext;
  let action: ref<DeviceAction>;
  let empty: EntityID;
  let now: Float;
  if !IsDefined(player) || !IsDefined(ps) || !ps.NetrunnerVRLinkCanStart() || !this.NetrunnerVRLinkSlotTransform(socket) {
    return -1;
  };
  position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(socket));
  visual = this.NetrunnerVRLinkVisualSocket();
  if ArraySize(visual) == 2 {
    position = visual[0];
  };
  position.W = 1.0;
  if !(Vector4.Distance(position, Vector4(plug.X, plug.Y, plug.Z, 1.0)) <= 0.12) {
    return -2;
  };
  psm = player.GetPlayerStateMachineBlackboard();
  menu = GameInstance.GetBlackboardSystem(game).Get(defs.UI_System);
  if player.IsDead() || NotEquals(GameInstance.GetPlayerSystem(game).GetLocalPlayerControlledGameObject(), player)
    || player.NetrunnerVRLinkOwnsActiveConnection()
    || !IsDefined(psm) || !IsDefined(menu) || menu.GetBool(defs.UI_System.IsInMenu)
    || psm.GetBool(defs.PlayerStateMachine.IsInteractingViaPersonalLink)
    || psm.GetBool(defs.PlayerStateMachine.IsInteractingWithDevice)
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.BlockDeviceInteractions")
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoWorldInteractions")
    || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.PhoneCallRestriction") {
    return -3;
  };
  now = EngineTime.ToFloat(GameInstance.GetSimTime(game));
  if now < this.nrvLinkAttemptUntil {
    return -4;
  };
  context = ps.GenerateContext(gamedeviceRequestType.Direct, Device.GetInteractionClearance(), player, this.GetEntityID());
  action = ps.NetrunnerVRLinkDirectAction(context);
  if !IsDefined(action) {
    return -5;
  };
  // The device changes state after the dispatch: a second insertion impulse in that time is refused.
  this.nrvLinkAttemptUntil = now + 0.5;
  player.NetrunnerVRBreachAuthorize(this.GetEntityID());
  ps.NetrunnerVRLinkSetPending(player.GetEntityID(), false);
  if this.ExecuteAction(action, player) {
    player.NetrunnerVRLinkOwnDevice(ps);
    return 1;
  };
  ps.NetrunnerVRLinkSetPending(empty, false);
  player.NetrunnerVRBreachCancelAuthorization(this.GetEntityID());
  this.nrvLinkAttemptUntil = 0.0;
  return -6;
}

// Access points around the player that have a personal link socket.
@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkDevices(maxDistance: Float) -> array<ref<Device>> {
  let devices: array<ref<Device>>;
  let targeting = GameInstance.GetTargetingSystem(this.GetGame());
  let query = TSQ_ALL();
  let parts: array<TS_TargetPartInfo>;
  let examined: array<EntityID>;
  let component: wref<TargetingComponent>;
  let device: ref<Device>;
  let i: Int32 = 0;
  if !IsDefined(targeting) {
    return devices;
  };
  query.maxDistance = maxDistance;
  query.testedSet = TargetingSet.Complete;
  query.ignoreInstigator = true;
  query.includeSecondaryTargets = true;
  device = targeting.GetLookAtObject(this, true, false) as Device;
  if IsDefined(device) && Vector4.Distance(this.GetWorldPosition(), device.GetWorldPosition()) <= maxDistance
    && IsDefined(device.NetrunnerVRLinkController()) {
    ArrayPush(examined, device.GetEntityID());
    ArrayPush(devices, device);
  };
  targeting.GetTargetParts(this, query, parts);
  while i < ArraySize(parts) {
    component = TS_TargetPartInfo.GetComponent(parts[i]);
    i += 1;
    device = null;
    if IsDefined(component) {
      device = component.GetEntity() as Device;
    };
    if IsDefined(device) && !ArrayContains(examined, device.GetEntityID()) {
      ArrayPush(examined, device.GetEntityID());
      if IsDefined(device.NetrunnerVRLinkController()) {
        ArrayPush(devices, device);
      };
    };
  };
  return devices;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLinkLookedDevice(maxDistance: Float) -> String {
  let targeting: ref<TargetingSystem> = GameInstance.GetTargetingSystem(this.GetGame());
  let device: ref<Device>;
  let socket: WorldTransform;
  let ps: ref<ScriptableDeviceComponentPS>;
  let label: String;
  if IsDefined(targeting) {
    device = targeting.GetLookAtObject(this, true, false) as Device;
  };
  if !IsDefined(device) || Vector4.Distance(this.GetWorldPosition(), device.GetWorldPosition()) > maxDistance {
    return "";
  };
  label = NameToString(device.GetClassName()) + " " + ToString(device.GetEntityID());
  ps = device.NetrunnerVRLinkController();
  if !IsDefined(ps) || !device.NetrunnerVRLinkSlotTransform(socket) {
    return label + " · pas de prise native compatible";
  };
  return label + (ps.NetrunnerVRLinkCanStart() ? " · prise native disponible" : " · prise native inactive");
}
