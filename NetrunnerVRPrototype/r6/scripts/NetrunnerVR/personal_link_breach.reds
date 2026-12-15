// Optional hand-off from Personal Link Cable. Resolve its scriptable system at runtime.
@addField(PlayerPuppet)
private let nrvExternalBreachDevice: EntityID;

@if(ModuleExists("Codeware"))
@addMethod(PlayerPuppet)
public final func NetrunnerVRReserveExternalBreach(device: EntityID) -> Bool {
  let system = GameInstance.GetScriptableSystemsContainer(this.GetGame()).Get(n"PersonalLinkSystem");
  let cls = IsDefined(system) ? Reflection.GetClassOf(ToVariant(system), true) : null;
  if !EntityID.IsDefined(device) || !this.nrvBreachRoutingEnabled || EntityID.IsDefined(this.nrvBreachRoutedDevice)
    || !IsDefined(cls) || !IsDefined(cls.GetFunction(n"IsBreachHost")) {
    return false;
  };
  this.nrvExternalBreachDevice = device;
  return true;
}

@if(!ModuleExists("Codeware"))
@addMethod(PlayerPuppet)
public final func NetrunnerVRReserveExternalBreach(device: EntityID) -> Bool {
  return false;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRClearExternalBreach(device: EntityID) -> Void {
  let empty: EntityID;
  if Equals(this.nrvExternalBreachDevice, device) {
    this.nrvExternalBreachDevice = empty;
  };
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRIsExternalBreach(device: EntityID) -> Bool {
  return EntityID.IsDefined(device) && Equals(this.nrvExternalBreachDevice, device)
    && this.NetrunnerVRBreachOwnsRequest(device);
}

@if(ModuleExists("Codeware"))
@addMethod(PlayerPuppet)
private final func NetrunnerVRExternalBreachHost(device: EntityID) -> Bool {
  let system = GameInstance.GetScriptableSystemsContainer(this.GetGame()).Get(n"PersonalLinkSystem");
  let cls = IsDefined(system) ? Reflection.GetClassOf(ToVariant(system), true) : null;
  let method = IsDefined(cls) ? cls.GetFunction(n"IsBreachHost") : null;
  let target = GameInstance.FindEntityByID(this.GetGame(), device) as GameObject;
  if !IsDefined(method) || !IsDefined(target) {
    return false;
  };
  let args: array<Variant>;
  ArrayPush(args, ToVariant(target));
  return FromVariant<Bool>(method.Call(system, args));
}

@if(!ModuleExists("Codeware"))
@addMethod(PlayerPuppet)
private final func NetrunnerVRExternalBreachHost(device: EntityID) -> Bool {
  return false;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRExternalBreachSignal(value: String, claim: Bool) -> Bool {
  if !IsStringValid(value) || !this.nrvBreachRoutingEnabled || !EntityID.IsDefined(this.nrvExternalBreachDevice) {
    return false;
  };
  let def = GetAllBlackboardDefs().NetworkBlackboard;
  let boards = GameInstance.GetBlackboardSystem(this.GetGame());
  let board = boards.Get(def);
  let device = this.nrvExternalBreachDevice;
  if !this.NetrunnerVRBreachPhysicalNetwork(board, def) || NotEquals(board.GetEntityID(def.DeviceID), device)
    || NotEquals(board.GetString(def.NetworkName), value) || EntityID.IsDefined(this.nrvBreachRoutedDevice)
    || !this.NetrunnerVRExternalBreachHost(device) {
    return false;
  };
  if claim {
    // The menu controller receives this notification before opening the fullscreen scenario.
    // Keep every puzzle input on the board and consume only the request to show the scenario.
    board.SetString(def.NetworkName, "", false);
    this.NetrunnerVRBreachAuthorize(device);
    if !this.NetrunnerVRBreachClaimRequest(device, board, def) {
      board.SetString(def.NetworkName, value, false);
      this.NetrunnerVRBreachCancelAuthorization(device);
      return false;
    };
    let minigameDef = GetAllBlackboardDefs().HackingMinigame;
    let minigame = boards.Get(minigameDef);
    if IsDefined(minigame) {
      minigame.SetInt(minigameDef.State, EnumInt(HackingMinigameState.Unknown));
    };
    let time = GameInstance.GetTimeSystem(this.GetGame());
    if IsDefined(time) && time.IsTimeDilationActive(n"PersonalLink") {
      time.UnsetTimeDilation(n"PersonalLink", n"None");
    };
  };
  return true;
}

@wrapMethod(gameuiInGameMenuGameController)
protected cb func OnBreachingNetwork(value: String) -> Bool {
  let player = this.m_player as PlayerPuppet;
  if IsDefined(player) && player.NetrunnerVRExternalBreachSignal(value, true) {
    return false;
  };
  return wrappedMethod(value);
}

@wrapMethod(HUDManager)
protected cb func OnBreachingNetwork(value: String) -> Bool {
  let system = GameInstance.GetPlayerSystem(this.GetGameInstance());
  let player = IsDefined(system) ? system.GetLocalPlayerControlledGameObject() as PlayerPuppet : null;
  if IsDefined(player) && player.NetrunnerVRExternalBreachSignal(value, false) {
    return wrappedMethod("");
  };
  return wrappedMethod(value);
}
