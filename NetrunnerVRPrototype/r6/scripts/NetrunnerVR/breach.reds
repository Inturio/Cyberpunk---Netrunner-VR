// Keep the access point and puzzle rules native. Only the VR surface is shown to the player.
native func NetrunnerVRBreachResultStageNative(logic: ref<IScriptable>, controller: ref<IScriptable>) -> Int32;

public class NetrunnerVRBreachFreezeExpiry extends DelayCallback {
  public let player: wref<PlayerPuppet>;

  public func Call() -> Void {
    if IsDefined(this.player) {
      this.player.NetrunnerVRBreachCheckFreeze();
    };
  }
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachClearance(origin: Vector4, center: Vector4, right: Vector4, up: Vector4, scale: Float) -> Bool {
  let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGame());
  let column = -1;
  let row: Int32;
  let endpoint: Vector4;
  let hit: TraceResult;
  if !IsDefined(spatial) {
    return false;
  };
  while column <= 1 {
    row = -1;
    while row <= 1 {
      // Visible canvas bounds, plus clearance for the edge and contact plane.
      endpoint = center + right * (Cast<Float>(column) * 0.278 * scale) + up * (Cast<Float>(row) * 0.172 * scale);
      endpoint = endpoint + Vector4.Normalize(endpoint - origin) * 0.025;
      endpoint.W = 1.0;
      if spatial.SyncRaycastByQueryPreset(origin, endpoint, n"Sight Blocker", hit, true, false)
        || spatial.SyncRaycastByCollisionPreset(origin, endpoint, n"World Static", hit, true, false)
        || spatial.SyncRaycastByCollisionPreset(origin, endpoint, n"World Dynamic", hit, false, true) {
        return false;
      };
      row += 1;
    };
    column += 1;
  };
  return true;
}

@addField(PlayerPuppet)
private let nrvBreachDevice: EntityID;

@addField(PlayerPuppet)
private let nrvBreachAuthorizationUntil: Float;

@addField(PlayerPuppet)
private let nrvBreachRoutedDevice: EntityID;

@addField(PlayerPuppet)
private let nrvBreachRoutingEnabled: Bool;

@addField(PlayerPuppet)
private let nrvBreachRouteInterrupted: Bool;

@addField(PlayerPuppet)
private let nrvBreachWorldStarted: Bool;

@addField(PlayerPuppet)
private let nrvBreachMinigameWasActive: Bool;

@addField(PlayerPuppet)
private let nrvBreachMinigameWasDilated: Bool;

@addField(PlayerPuppet)
private let nrvBreachFreezeRenewAt: Float;

@addField(PlayerPuppet)
private let nrvBreachFreezeUntil: Float;

@addField(PlayerPuppet)
private let nrvBreachFreezeExpiry: DelayID;

@addField(PlayerPuppet)
private let nrvBreachFreezeBlocksMovement: Bool;

@addField(PlayerPuppet)
private let nrvBreachRetiringDevice: EntityID;

@addField(PlayerPuppet)
private let nrvBreachRetiringUntil: Float;

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachEnableRouting(enabled: Bool) {
  this.nrvBreachRoutingEnabled = enabled;
  if !enabled {
    this.NetrunnerVRBreachThawWorld();
  };
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachAuthorize(device: EntityID) {
  let empty: EntityID;
  this.nrvBreachDevice = device;
  this.nrvBreachAuthorizationUntil = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame())) + 8.0;
  this.nrvBreachRetiringDevice = empty;
  this.nrvBreachRetiringUntil = 0.0;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachCancelAuthorization(device: EntityID) {
  let empty: EntityID;
  if Equals(this.nrvBreachDevice, device) {
    this.nrvBreachDevice = empty;
    this.nrvBreachAuthorizationUntil = 0.0;
  };
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachOwnsRequest(device: EntityID) -> Bool {
  return EntityID.IsDefined(device) && Equals(this.nrvBreachRoutedDevice, device);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachAuthorized(device: EntityID) -> Bool {
  return this.nrvBreachRoutingEnabled && EntityID.IsDefined(device) && Equals(device, this.nrvBreachDevice)
    && EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame())) <= this.nrvBreachAuthorizationUntil;
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRBreachPhysicalNetwork(board: wref<IBlackboard>, def: ref<NetworkBlackboardDef>) -> Bool {
  return IsDefined(board) && !board.GetBool(def.RemoteBreach) && !board.GetBool(def.ItemBreach)
    && !board.GetBool(def.OfficerBreach) && !board.GetBool(def.SuicideBreach);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachNetworkActive(device: EntityID) -> Bool {
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let board = GameInstance.GetBlackboardSystem(this.GetGame()).Get(def);
  return IsDefined(board) && EntityID.IsDefined(device) && Equals(board.GetEntityID(def.DeviceID), device)
    && (this.NetrunnerVRBreachOwnsRequest(device) || Equals(device, this.nrvBreachRetiringDevice)
      || IsStringValid(board.GetString(def.NetworkName)));
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachClearReleasedNetwork(device: EntityID) {
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let board = GameInstance.GetBlackboardSystem(this.GetGame()).Get(def);
  let empty: EntityID;
  if EntityID.IsDefined(device) && Equals(device, this.nrvBreachRetiringDevice)
    && this.NetrunnerVRBreachPhysicalNetwork(board, def) && Equals(board.GetEntityID(def.DeviceID), device)
    && !IsStringValid(board.GetString(def.NetworkName)) {
    board.SetEntityID(def.DeviceID, empty);
  };
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachSuppressRepeatedRequest(device: EntityID) -> Bool {
  return this.NetrunnerVRBreachOwnsRequest(device)
    || (EntityID.IsDefined(device) && Equals(device, this.nrvBreachRetiringDevice)
      && EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame())) < this.nrvBreachRetiringUntil);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachClaimRequest(device: EntityID, board: wref<IBlackboard>, def: ref<NetworkBlackboardDef>) -> Bool {
  let current: EntityID;
  if !this.NetrunnerVRBreachAuthorized(device) || EntityID.IsDefined(this.nrvBreachRoutedDevice)
    || !IsDefined(board) || board.GetBool(def.RemoteBreach) || board.GetBool(def.ItemBreach)
    || board.GetBool(def.SuicideBreach) || IsStringValid(board.GetString(def.NetworkName)) {
    return false;
  };
  current = board.GetEntityID(def.DeviceID);
  if EntityID.IsDefined(current) && NotEquals(current, device) {
    return false;
  };
  this.nrvBreachRoutedDevice = device;
  this.nrvBreachRouteInterrupted = false;
  this.NetrunnerVRBreachCancelAuthorization(device);
  return true;
}

@wrapMethod(Device)
private final func DisplayConnectionWindowOnPlayerHUD(shouldDisplay: Bool, attempt: Int32) {
  let player = GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject() as PlayerPuppet;
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let board = GameInstance.GetBlackboardSystem(this.GetGame()).Get(def);
  let device = this.GetEntityID();
  if shouldDisplay && IsDefined(player) && IsDefined(board) && !board.GetBool(def.RemoteBreach) {
    if player.NetrunnerVRBreachSuppressRepeatedRequest(device) {
      return;
    };
    if player.NetrunnerVRBreachClaimRequest(device, board, def) {
      let ps = this.GetDevicePS();
      let minigameDef = GetAllBlackboardDefs().HackingMinigame;
      let minigame = GameInstance.GetBlackboardSystem(this.GetGame()).Get(minigameDef);
      if IsDefined(minigame) {
        // A completed controller leaves a terminal value on this shared board.
        minigame.SetInt(minigameDef.State, EnumInt(HackingMinigameState.Unknown));
      };
      board.SetInt(def.DevicesCount, ps.GetNetworkSizeCount());
      board.SetBool(def.OfficerBreach, false);
      board.SetVariant(def.MinigameDef, ToVariant(ps.GetMinigameDefinition()));
      board.SetInt(def.Attempt, attempt);
      board.SetEntityID(def.DeviceID, device);
      // NetworkName is the notification that enters the fullscreen menu and starts its visual effect.
      return;
    };
  };
  wrappedMethod(shouldDisplay, attempt);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachBeginWorld(device: EntityID) -> Bool {
  if !this.NetrunnerVRBreachOwnsRequest(device) || !this.NetrunnerVRBreachNetworkActive(device)
    || this.nrvBreachRouteInterrupted || this.nrvBreachWorldStarted {
    return false;
  };
  let psm = this.GetPlayerStateMachineBlackboard();
  let time = GameInstance.GetTimeSystem(this.GetGame());
  this.nrvBreachMinigameWasActive = IsDefined(psm) && psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.IsInMinigame);
  this.nrvBreachMinigameWasDilated = IsDefined(time) && time.IsTimeDilationActive(n"hacking_minigame");
  this.nrvBreachWorldStarted = true;
  return true;
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRBreachReleaseTime() {
  let time = GameInstance.GetTimeSystem(this.GetGame());
  if IsDefined(time) && !this.nrvBreachMinigameWasDilated && time.IsTimeDilationActive(n"hacking_minigame") {
    time.UnsetTimeDilation(n"hacking_minigame");
  };
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRBreachThawWorld() {
  if this.nrvBreachFreezeRenewAt <= 0.0 {
    return;
  };
  this.nrvBreachFreezeRenewAt = 0.0;
  this.nrvBreachFreezeUntil = 0.0;
  GameInstance.GetDelaySystem(this.GetGame()).CancelCallback(this.nrvBreachFreezeExpiry);
  if this.nrvBreachFreezeBlocksMovement {
    StatusEffectHelper.RemoveStatusEffect(this, t"GameplayRestriction.NoMovement");
    this.nrvBreachFreezeBlocksMovement = false;
  };
  let time = GameInstance.GetTimeSystem(this.GetGame());
  if IsDefined(time) {
    time.UnsetTimeDilation(n"netrunner_vr_breach_freeze");
    time.UnsetTimeDilationOnLocalPlayerZero(n"netrunner_vr_breach_freeze");
  };
  let audio = GameInstance.GetAudioSystem(this.GetGame());
  if IsDefined(audio) {
    audio.State("st_pause", "st_pause_game_running");
    audio.Play(n"sys_sfx_and_vo_unpause");
  };
}

@addMethod(PlayerPuppet)
public const final func NetrunnerVRBreachFreezeActive() -> Bool {
  return this.nrvBreachFreezeUntil > EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachCheckFreeze() -> Void {
  if !this.NetrunnerVRBreachFreezeActive() {
    this.NetrunnerVRBreachThawWorld();
  };
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  this.NetrunnerVRBreachThawWorld();
  return wrappedMethod();
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachSetWorldFrozen(device: EntityID, enabled: Bool) -> Bool {
  if !this.NetrunnerVRBreachOwnsRequest(device) {
    return false;
  };
  if !enabled || !this.nrvBreachWorldStarted || this.nrvBreachRouteInterrupted {
    this.NetrunnerVRBreachThawWorld();
    return false;
  };
  let time = GameInstance.GetTimeSystem(this.GetGame());
  if !IsDefined(time) {
    return false;
  };
  let now = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
  if now >= this.nrvBreachFreezeRenewAt {
    if this.nrvBreachFreezeRenewAt == 0.0 {
      if !StatusEffectSystem.ObjectHasStatusEffect(this, t"GameplayRestriction.NoMovement") {
        this.nrvBreachFreezeBlocksMovement = StatusEffectHelper.ApplyStatusEffect(this, t"GameplayRestriction.NoMovement");
      };
      let audio = GameInstance.GetAudioSystem(this.GetGame());
      if IsDefined(audio) {
        // The game's pause mix leaves its UI bus available for the intrusion.
        audio.Play(n"sys_sfx_and_vo_pause");
        audio.State("st_pause", "st_pause_game_paused");
      };
    } else {
      GameInstance.GetDelaySystem(this.GetGame()).CancelCallback(this.nrvBreachFreezeExpiry);
    };
    // Near-zero simulation keeps rendering and Ink ticking. A finite request expires if Lua stops.
    time.SetTimeDilationOnLocalPlayerZero(n"netrunner_vr_breach_freeze", 1.0, 1.50);
    time.SetTimeDilation(n"netrunner_vr_breach_freeze", 0.0001, 1.50);
    this.nrvBreachFreezeRenewAt = now + 0.40;
    this.nrvBreachFreezeUntil = now + 1.50;
    let expiry = new NetrunnerVRBreachFreezeExpiry();
    expiry.player = this;
    this.nrvBreachFreezeExpiry = GameInstance.GetDelaySystem(this.GetGame()).DelayCallback(expiry, 1.55, false);
  };
  return time.IsTimeDilationActive(n"netrunner_vr_breach_freeze");
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachKeepWorldLive(device: EntityID) -> Bool {
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let board = GameInstance.GetBlackboardSystem(this.GetGame()).Get(def);
  if !this.NetrunnerVRBreachOwnsRequest(device) || !this.nrvBreachWorldStarted || this.nrvBreachRouteInterrupted
    || !this.NetrunnerVRBreachPhysicalNetwork(board, def) || NotEquals(board.GetEntityID(def.DeviceID), device)
    || IsStringValid(board.GetString(def.NetworkName)) {
    return false;
  };
  this.NetrunnerVRBreachReleaseTime();
  return true;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachEndWorld(device: EntityID) {
  let empty: EntityID;
  if !this.NetrunnerVRBreachOwnsRequest(device) {
    return;
  };
  this.NetrunnerVRBreachThawWorld();
  this.nrvBreachRetiringDevice = device;
  this.nrvBreachRetiringUntil = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame())) + 5.0;
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let board = GameInstance.GetBlackboardSystem(this.GetGame()).Get(def);
  if this.nrvBreachWorldStarted && this.NetrunnerVRBreachPhysicalNetwork(board, def)
    && !IsStringValid(board.GetString(def.NetworkName)) {
    let current = board.GetEntityID(def.DeviceID);
    if !EntityID.IsDefined(current) || Equals(device, current) {
      let psm = this.GetPlayerStateMachineBlackboard();
      if IsDefined(psm) && !this.nrvBreachMinigameWasActive && psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.IsInMinigame) {
        psm.SetBool(GetAllBlackboardDefs().PlayerStateMachine.IsInMinigame, false, true);
      };
      this.NetrunnerVRBreachReleaseTime();
    };
  };
  this.nrvBreachWorldStarted = false;
  this.nrvBreachRoutedDevice = empty;
  this.NetrunnerVRBreachCancelAuthorization(device);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRBreachInterrupt() {
  if EntityID.IsDefined(this.nrvBreachRoutedDevice) {
    this.nrvBreachRouteInterrupted = true;
    this.NetrunnerVRBreachThawWorld();
  };
}

@addMethod(PlayerPuppet)
public const final func NetrunnerVRBreachWorldOpen() -> Bool {
  return EntityID.IsDefined(this.nrvBreachRoutedDevice) && !this.nrvBreachRouteInterrupted;
}

@wrapMethod(HUDManager)
public const final func IsHackingMinigameActive() -> Bool {
  let system = GameInstance.GetPlayerSystem(this.GetGameInstance());
  let player = IsDefined(system) ? system.GetLocalPlayerControlledGameObject() as PlayerPuppet : null;
  return (IsDefined(player) && player.NetrunnerVRBreachWorldOpen()) || wrappedMethod();
}

@wrapMethod(MenuScenario_Idle)
protected cb func OnLeaveScenario(nextScenario: CName) -> Bool {
  let playerSystem = GameInstance.GetPlayerSystem(GetGameInstance());
  if IsDefined(playerSystem) {
    let player = playerSystem.GetLocalPlayerControlledGameObject() as PlayerPuppet;
    if IsDefined(player) {
      player.NetrunnerVRBreachInterrupt();
    };
  };
  return wrappedMethod(nextScenario);
}

@addField(HackingMinigameGameController)
private let nrvBreachDevice: EntityID;

@addField(HackingMinigameGameController)
private let nrvBreachLogic: wref<gameuiHackingMinigameLogicController>;

@addField(HackingMinigameGameController)
private let nrvBreachRevision: Int32;

@wrapMethod(HackingMinigameGameController)
protected cb func OnUninitialize() -> Bool {
  let empty: EntityID;
  this.nrvBreachDevice = empty;
  this.nrvBreachLogic = null;
  return wrappedMethod();
}
@wrapMethod(HackingMinigameGameController)
protected cb func OnGridCellPressed(wasHorizontalyActive: Bool) -> Bool {
  if EntityID.IsDefined(this.nrvBreachDevice) {
    this.nrvBreachRevision += 1;
  };
  return wrappedMethod(wasHorizontalyActive);
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachRevision() -> Int32 {
  return this.nrvBreachRevision;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachDevice() -> EntityID {
  return this.nrvBreachDevice;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachBindDevice(device: EntityID) {
  this.nrvBreachDevice = device;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachInProgress() -> Bool {
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let network: ref<IBlackboard>;
  if !EntityID.IsDefined(this.nrvBreachDevice) || this.m_contextHelpOverlay || !IsDefined(this.m_bbMinigame)
    || NotEquals(IntEnum<HackingMinigameState>(this.m_bbMinigame.GetInt(GetAllBlackboardDefs().HackingMinigame.State)),
      HackingMinigameState.InProgress) {
    return false;
  };
  network = this.GetBlackboardSystem().Get(def);
  return IsDefined(network) && Equals(network.GetEntityID(def.DeviceID), this.nrvBreachDevice);
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachStage() -> Int32 {
  if EntityID.IsDefined(this.nrvBreachDevice) && IsDefined(this.nrvBreachLogic) {
    // Only this entity's controller can attest a result.
    return NetrunnerVRBreachResultStageNative(this.nrvBreachLogic, this);
  };
  return 0;
}

@addMethod(HackingMinigameGameController)
private final func NetrunnerVRBreachFindLogic(widget: wref<inkWidget>, depth: Int32) -> wref<gameuiHackingMinigameLogicController> {
  let logic: wref<gameuiHackingMinigameLogicController>;
  let parent: wref<inkCompoundWidget>;
  let index: Int32;
  if !IsDefined(widget) || depth < 0 {
    return null;
  };
  logic = widget.GetControllerByType(n"gameuiHackingMinigameLogicController") as gameuiHackingMinigameLogicController;
  if IsDefined(logic) {
    return logic;
  };
  parent = widget as inkCompoundWidget;
  if IsDefined(parent) {
    while index < parent.GetNumChildren() {
      logic = this.NetrunnerVRBreachFindLogic(parent.GetWidgetByIndex(index), depth - 1);
      if IsDefined(logic) {
        return logic;
      };
      index += 1;
    };
  };
  return null;
}

@addMethod(HackingMinigameGameController)
private final func NetrunnerVRBreachLogic() -> wref<gameuiHackingMinigameLogicController> {
  if !IsDefined(this.nrvBreachLogic) && this.NetrunnerVRBreachInProgress() {
    this.nrvBreachLogic = this.NetrunnerVRBreachFindLogic(this.GetRootWidget(), 6);
  };
  return this.nrvBreachLogic;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachDimension() -> Int32 {
  let logic = this.NetrunnerVRBreachLogic();
  let dimension = this.m_dimension;
  if !IsDefined(logic) || !inkWidgetRef.IsValid(logic.grid) || dimension < 2 || dimension > 9
    || inkUniformGridRef.GetWrappingWidgetCount(logic.grid) != Cast<Uint32>(dimension)
    || inkCompoundRef.GetNumChildren(logic.grid) != dimension * dimension {
    return 0;
  };
  return dimension;
}

@addMethod(HackingMinigameGameController)
private final func NetrunnerVRBreachGridCell(logic: wref<gameuiHackingMinigameLogicController>, row: Int32,
  column: Int32, dimension: Int32) -> wref<inkCompoundWidget> {
  if Equals(inkUniformGridRef.GetOrientation(logic.grid), inkEOrientation.Vertical) {
    return inkCompoundRef.GetWidgetByIndex(logic.grid, column * dimension + row) as inkCompoundWidget;
  };
  return inkCompoundRef.GetWidgetByIndex(logic.grid, row * dimension + column) as inkCompoundWidget;
}

@addMethod(HackingMinigameGameController)
private final func NetrunnerVRBreachReadText(parent: wref<inkCompoundWidget>, path: CName) -> String {
  let widget: wref<inkText>;
  if IsDefined(parent) {
    widget = parent.GetWidgetByPathName(path) as inkText;
  };
  return IsDefined(widget) ? widget.GetText() : "";
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachCells() -> array<String> {
  let values: array<String>;
  let i: Int32;
  let cell: wref<inkCompoundWidget>;
  let code: String;
  let dimension = this.NetrunnerVRBreachDimension();
  let logic = this.NetrunnerVRBreachLogic();
  while i < dimension * dimension {
    cell = this.NetrunnerVRBreachGridCell(logic, i / dimension, i % dimension, dimension);
    code = this.NetrunnerVRBreachReadText(cell, logic.gridCellTextWidgetRelativePath);
    ArrayPush(values, Equals(code, logic.gridCellDisabledSymbol) ? "" : code);
    i += 1;
  };
  return values;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachTraps() -> array<Bool> {
  let values: array<Bool>;
  let i: Int32;
  let cell: wref<inkCompoundWidget>;
  let icon: wref<inkWidget>;
  let container: wref<inkWidget>;
  let dimension = this.NetrunnerVRBreachDimension();
  let logic = this.NetrunnerVRBreachLogic();
  while i < dimension * dimension {
    cell = this.NetrunnerVRBreachGridCell(logic, i / dimension, i % dimension, dimension);
    if IsDefined(cell) {
      icon = cell.GetWidgetByPathName(logic.gridCellTrapIconWidgetRelativePath);
      container = cell.GetWidgetByPathName(logic.gridCellTrapIconContainerRelativePath);
      ArrayPush(values, IsDefined(icon) && icon.IsVisible() && icon.GetOpacity() > 0.01
        && IsDefined(container) && container.IsVisible() && container.GetOpacity() > 0.01);
    } else {
      ArrayPush(values, false);
    };
    i += 1;
  };
  return values;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachCapacity() -> Int32 {
  let logic = this.NetrunnerVRBreachLogic();
  return IsDefined(logic) && inkWidgetRef.IsValid(logic.buffer) ? inkCompoundRef.GetNumChildren(logic.buffer) : 0;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachBuffer() -> array<String> {
  let sequence: array<String>;
  let i: Int32;
  let capacity = this.NetrunnerVRBreachCapacity();
  let logic = this.NetrunnerVRBreachLogic();
  while i < capacity {
    ArrayPush(sequence, this.NetrunnerVRBreachReadText(inkCompoundRef.GetWidgetByIndex(logic.buffer, i) as inkCompoundWidget,
      logic.bufferCellTextWidgetRelativePath));
    i += 1;
  };
  return sequence;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachPrograms() -> array<String> {
  let sequence: array<String>;
  let data: array<UnlockableProgram>;
  let chains: array<CharactersChain>;
  let progress: array<Int32>;
  let possible: array<Bool>;
  let rowCount: Int32;
  let chainIndex: Int32;
  let owner: Int32;
  let matched: Int32;
  let i: Int32;
  let cellIndex: Int32;
  let capacity: Int32;
  let slotWidth: Float;
  let nativeLayout: Bool;
  let buffer: array<String>;
  let used: Int32;
  let offset: Int32;
  let left: Float;
  let program: wref<inkCompoundWidget>;
  let instructions: wref<inkCompoundWidget>;
  let text: String;
  let code: String;
  let marks: String;
  let title: String;
  let note: String;
  let status: String;
  let action: wref<MinigameAction_Record>;
  let logic = this.NetrunnerVRBreachLogic();
  if !IsDefined(logic) || !inkWidgetRef.IsValid(logic.programs) {
    return sequence;
  };
  rowCount = inkCompoundRef.GetNumChildren(logic.programs);
  capacity = this.NetrunnerVRBreachCapacity();
  if capacity > 0 {
    slotWidth = inkWidgetRef.GetDesiredSize(logic.buffer).X / Cast<Float>(capacity);
    // The hidden Ink controller can report a tiny nonzero desired size before layout.
    nativeLayout = slotWidth >= 16.0 && slotWidth <= 2048.0;
  };
  buffer = this.NetrunnerVRBreachBuffer();
  while used < ArraySize(buffer) && NotEquals(buffer[used], "") {
    used += 1;
  };
  data = this.GetUnlockablePrograms();
  chains = this.GetProgramsChains();
  ArrayResize(progress, rowCount);
  ArrayResize(possible, rowCount);
  while chainIndex < ArraySize(chains) {
    owner = chains[chainIndex].ownerId;
    if owner >= 0 && owner < rowCount {
      // A zero entry denotes a row without a native chain.
      progress[owner] = Cast<Int32>(chains[chainIndex].matchedValues) + 1;
      possible[owner] = chains[chainIndex].isPossible && !chains[chainIndex].isFulfilled;
    };
    chainIndex += 1;
  };
  while i < rowCount {
    program = inkCompoundRef.GetWidgetByIndex(logic.programs, i) as inkCompoundWidget;
    if IsDefined(program) && program.IsVisible() {
      instructions = program.GetWidgetByPathName(logic.programEntryInstructionContainerRelativePath) as inkCompoundWidget;
      if IsDefined(instructions) {
        cellIndex = 0;
        matched = progress[i] - 1;
        text = "";
        marks = "";
        while cellIndex < instructions.GetNumChildren() {
          code = this.NetrunnerVRBreachReadText(instructions.GetWidgetByIndex(cellIndex) as inkCompoundWidget,
            logic.programCellTextWidgetRelativePath);
          if NotEquals(code, "") {
            text = Equals(text, "") ? code : text + "  " + code;
            marks = marks + (cellIndex < matched ? "1" : "0");
          };
          cellIndex += 1;
        };
        if NotEquals(text, "") {
          title = "";
          note = "";
          status = Equals(program.GetState(), logic.programSucceedStateName) ? "+" :
            Equals(program.GetState(), logic.programFailedStateName) ? "!" : "-";
          // The native builder keeps each program's original row index, including hidden rows.
          if i < ArraySize(data) {
            action = TweakDBInterface.GetMinigameActionRecord(data[i].programTweakID);
            if IsDefined(action) && IsDefined(action.ObjectActionUI()) {
              title = GetLocalizedText(LocKeyToString(action.ObjectActionUI().Caption()));
              note = GetLocalizedText(LocKeyToString(action.ObjectActionUI().Description()));
            };
            if Equals(title, "") {
              title = NameToString(data[i].name);
              if StrContains(title, "LocKey#") {
                title = GetLocalizedText(title);
              };
              if Equals(title, "None") {
                title = "";
              };
            };
            if data[i].isFulfilled {
              status = "+";
            };
          };
          text = status + "\n" + StrReplaceAll(title, "\n", " ") + "\n" + text + "\n" + StrReplaceAll(note, "\n", " ");
          offset = 0;
          left = instructions.GetMargin().left;
          if nativeLayout && left >= 0.0 && left <= slotWidth * Cast<Float>(capacity) {
            // Ink positions the instruction row using a left margin in buffer-cell units.
            offset = RoundF(left / slotWidth);
          } else {
            if matched >= 0 {
              // The hidden widget can skip layout. Use the start of the active native prefix instead.
              // A negative value retains the last position after the native chain ends.
              offset = possible[i] && Equals(status, "-") ? Max(0, used - matched) : -1;
            };
          };
          if matched >= 0 || offset != 0 {
            text = text + "\n" + marks;
          };
          if offset != 0 {
            text = text + "\n" + ToString(offset);
          };
          ArrayPush(sequence, text);
        };
      };
    };
    i += 1;
  };
  return sequence;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachTimerConfig() -> array<Float> {
  let result: array<Float>;
  let data: MinigameData;
  let game = this.GetPlayerControlledObject().GetGame();
  let settings = GameInstance.GetSettingsSystem(game);
  let timer = settings.GetVar(n"/accessibility/difficulty", n"MinigameTimer") as ConfigVarBool;
  if IsDefined(this.m_bbMinigame) && IsDefined(this.m_miniGameRecord) {
    data = FromVariant<MinigameData>(this.m_bbMinigame.GetVariant(GetAllBlackboardDefs().HackingMinigame.MinigameDefaults));
    ArrayPush(result, data.timeLimit);
    ArrayPush(result, this.m_miniGameRecord.TimeLimit());
    ArrayPush(result, Cast<Float>(this.m_numberAttempts));
    ArrayPush(result, data.timerWaitsForInteraction ? 1.0 : 0.0);
    ArrayPush(result, IsDefined(timer) && !timer.GetValue() ? 0.0 : 1.0);
  };
  return result;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachNetworkInfo() -> array<String> {
  let result: array<String>;
  let game = this.GetPlayerControlledObject().GetGame();
  let actor = GameInstance.FindEntityByID(game, this.nrvBreachDevice) as Device;
  let network = GetAllBlackboardDefs().NetworkBlackboard;
  let board = this.GetBlackboardSystem().Get(network);
  let name: String;
  let localized: String;
  if IsDefined(actor) && IsDefined(board) && Equals(board.GetEntityID(network.DeviceID), this.nrvBreachDevice) {
    name = actor.GetDevicePS().GetNetworkName();
    if StrContains(name, "LocKey#") {
      localized = GetLocalizedText(name);
      name = localized;
    };
    ArrayPush(result, name);
    ArrayPush(result, ToString(board.GetInt(network.DevicesCount)));
  };
  return result;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachTimer() -> Float {
  let value: Float;
  if IsDefined(this.m_bbMinigame) {
    value = this.m_bbMinigame.GetFloat(GetAllBlackboardDefs().HackingMinigame.TimerLeftPercent);
  };
  return ClampF(value, 0.0, 1.0);
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachTimerText() -> String {
  let logic = this.NetrunnerVRBreachLogic();
  if IsDefined(logic) && inkWidgetRef.IsValid(logic.timer) && inkWidgetRef.IsVisible(logic.timer) {
    return inkTextRef.GetText(logic.timer);
  };
  return "";
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachColumnMajor() -> Bool {
  let logic = this.NetrunnerVRBreachLogic();
  return IsDefined(logic) && Equals(inkUniformGridRef.GetOrientation(logic.grid), inkEOrientation.Vertical);
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachSelectionLogic() -> wref<inkLogicController> {
  return this.NetrunnerVRBreachInProgress() ? this.NetrunnerVRBreachLogic() : null;
}

@addMethod(HackingMinigameGameController)
public final func NetrunnerVRBreachResultLogic() -> wref<inkLogicController> {
  let stage = this.NetrunnerVRBreachStage();
  if !EntityID.IsDefined(this.nrvBreachDevice) || (stage != 2 && stage != 3) {
    return null;
  };
  let logic = this.NetrunnerVRBreachLogic();
  return NetrunnerVRBreachResultStageNative(logic, this) > 0 ? logic : null;
}
