// Quickhack icons above a target (hack_indicator.lua): which targets the player is hacking, what is uploading
// and what waits behind it. The game's own indicator (QuickHackMappinController) comes out empty or as a brief
// red dot once the port lifts it into the world; it is hidden only for the targets the mod draws itself.
//
// The running hack is the one its upload event carries: GetCurrentlyUploadingAction stays empty until the
// player owns the queue perk.

@addField(PlayerPuppet) private let nrvHackTargets: array<EntityID>;
@addField(PlayerPuppet) private let nrvHackActions: array<ref<ScriptableDeviceAction>>;
@addField(PlayerPuppet) private let nrvHackIndicatorReady: Bool;

@addMethod(PlayerPuppet)
private final func NetrunnerVRHackSlot(target: EntityID) -> Int32 {
  let i: Int32 = 0;
  while i < ArraySize(this.nrvHackTargets) {
    if Equals(this.nrvHackTargets[i], target) {
      return i;
    };
    i += 1;
  };
  return -1;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRTrackHack(target: EntityID, action: ref<ScriptableDeviceAction>) -> Void {
  let slot: Int32 = this.NetrunnerVRHackSlot(target);
  if slot >= 0 {
    this.nrvHackActions[slot] = action;
    return;
  };
  if ArraySize(this.nrvHackTargets) >= 16 {
    ArrayErase(this.nrvHackTargets, 0);
    ArrayErase(this.nrvHackActions, 0);
  };
  ArrayPush(this.nrvHackTargets, target);
  ArrayPush(this.nrvHackActions, action);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRForgetHackTarget(target: EntityID) -> Void {
  let slot: Int32 = this.NetrunnerVRHackSlot(target);
  if slot >= 0 {
    ArrayErase(this.nrvHackTargets, slot);
    ArrayErase(this.nrvHackActions, slot);
  };
}

// ready: the mod can draw its indicator, so the game's one steps aside.
@addMethod(PlayerPuppet)
public final func NetrunnerVRHackTargetCount(ready: Bool) -> Int32 {
  this.nrvHackIndicatorReady = ready;
  return ArraySize(this.nrvHackTargets);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRDrawsHack(target: EntityID) -> Bool {
  return this.nrvHackIndicatorReady && this.NetrunnerVRHackSlot(target) >= 0;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRHackTarget(index: Int32) -> EntityID {
  let empty: EntityID;
  if index >= 0 && index < ArraySize(this.nrvHackTargets) {
    return this.nrvHackTargets[index];
  };
  return empty;
}

// Number of hacks (the running one included) and progress of the running one; empty when nothing uploads.
// The upload's stat pool is what the game itself reads to know that a target is being hacked. m_isInactive does
// not tell: the game also sets it on an upload that goes on, when the player cannot pay for one more hack.
@addMethod(PlayerPuppet)
public final func NetrunnerVRHackState(target: EntityID) -> array<Float> {
  let slot: Int32 = this.NetrunnerVRHackSlot(target);
  let object: ref<GameObject> = GameInstance.FindEntityByID(this.GetGame(), target) as GameObject;
  let puppet: ref<ScriptedPuppet> = object as ScriptedPuppet;
  let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(this.GetGame());
  let id: StatsObjectID = Cast<StatsObjectID>(target);
  let upload: ref<ScriptableDeviceAction>;
  let queue: wref<DeviceActionQueue>;
  let result: array<Float>;
  let count: Int32 = 1;
  if slot < 0 || !IsDefined(object) || !IsDefined(pools) {
    return result;
  };
  upload = this.nrvHackActions[slot];
  if !IsDefined(upload) || upload.m_isTargetDead
    || !pools.HasActiveStatPool(id, gamedataStatPoolType.QuickHackUpload) {
    return result;
  };
  // The game drops its indicator with the target, even while the upload's pool is still there.
  if IsDefined(puppet) && (puppet.IsDead() || ScriptedPuppet.IsDefeated(puppet)) {
    return result;
  };
  queue = upload.GetDeviceActionQueue();
  if IsDefined(queue) {
    count += queue.GetQueueSize();
  };
  ArrayPush(result, Cast<Float>(count));
  ArrayPush(result, ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.QuickHackUpload, true) / 100.0, 0.0, 1.0));
  return result;
}

// The icon the game gives the same hack: 0 is the running one, then the queue in order.
@addMethod(PlayerPuppet)
public final func NetrunnerVRHackIcon(target: EntityID, index: Int32) -> TweakDBID {
  let slot: Int32 = this.NetrunnerVRHackSlot(target);
  let upload: ref<ScriptableDeviceAction>;
  let queue: wref<DeviceActionQueue>;
  let records: array<ref<ObjectAction_Record>>;
  let icon: wref<ChoiceCaptionIconPart_Record>;
  let empty: TweakDBID;
  if slot < 0 || index < 0 {
    return empty;
  };
  upload = this.nrvHackActions[slot];
  if !IsDefined(upload) {
    return empty;
  };
  if index == 0 {
    icon = upload.GetInteractionIcon();
  } else {
    queue = upload.GetDeviceActionQueue();
    if IsDefined(queue) {
      queue.GetAllQueuedActionObjectRecords(records);
    };
    if index <= ArraySize(records) && IsDefined(records[index - 1]) && IsDefined(records[index - 1].ObjectActionUI()) {
      icon = records[index - 1].ObjectActionUI().CaptionIcon();
    };
  };
  if !IsDefined(icon) || !IsDefined(icon.TexturePartID()) {
    return empty;
  };
  return icon.TexturePartID().GetID();
}

// Where the game hangs its own indicator. A slot that is missing or astray falls back above the target.
@addMethod(PlayerPuppet)
public final func NetrunnerVRHackAnchor(target: EntityID) -> Vector4 {
  let object: ref<GameObject> = GameInstance.FindEntityByID(this.GetGame(), target) as GameObject;
  let slots: ref<SlotComponent>;
  let transform: WorldTransform;
  let position: Vector4;
  let slot: Vector4;
  if !IsDefined(object) {
    return position;
  };
  position = object.GetWorldPosition();
  slots = object.GetUISlotComponent();
  if IsDefined(slots) && slots.GetSlotTransform(object.GetQuickHackIndicatorSlotName(), transform) {
    slot = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(transform));
    if Vector4.Distance(slot, position) < 6.0 {
      slot.W = 1.0;
      return slot;
    };
  };
  if object.IsPuppet() {
    position.Z += 2.0;
  } else {
    position.Z += 0.6;
  };
  position.W = 1.0;
  return position;
}

private func NetrunnerVRTrackUpload(evt: ref<UploadProgramProgressEvent>, owner: wref<GameObject>) -> Void {
  let player: ref<PlayerPuppet>;
  if !IsDefined(evt) || !IsDefined(owner) || !IsDefined(evt.action) || NotEquals(evt.state, EUploadProgramState.STARTED)
    || NotEquals(evt.progressBarType, EProgressBarType.UPLOAD)
    || NotEquals(evt.progressBarContext, EProgressBarContext.QuickHack) {
    return;
  };
  player = evt.action.GetExecutor() as PlayerPuppet;
  if IsDefined(player) {
    player.NetrunnerVRTrackHack(owner.GetEntityID(), evt.action);
  };
}

@wrapMethod(GameplayRoleComponent)
protected cb func OnUploadProgressStateChanged(evt: ref<UploadProgramProgressEvent>) -> Bool {
  NetrunnerVRTrackUpload(evt, this.GetOwner());
  return wrappedMethod(evt);
}

// Vehicles raise their indicator themselves.
@wrapMethod(VehicleComponent)
protected cb func OnUploadProgramProgress(evt: ref<UploadProgramProgressEvent>) -> Bool {
  NetrunnerVRTrackUpload(evt, this.GetVehicle());
  return wrappedMethod(evt);
}

@addField(QuickHackMappinController) private let nrvConcealed: Bool;

// Only the uploads the mod draws: the duration bar of an effect and the hacks of others keep the game's indicator.
@wrapMethod(QuickHackMappinController)
private final func UpdateView() -> Void {
  let player: ref<PlayerPuppet>;
  let conceal: Bool;
  wrappedMethod();
  if !IsDefined(this.m_rootWidget) || !IsDefined(this.m_data) {
    return;
  };
  if Equals(this.m_data.m_progressBarContext, EProgressBarContext.QuickHack)
    && Equals(this.m_data.m_progressBarType, EProgressBarType.UPLOAD) {
    if IsDefined(this.m_data.m_action) {
      player = this.m_data.m_action.GetExecutor() as PlayerPuppet;
      conceal = IsDefined(player) && player.NetrunnerVRDrawsHack(this.m_data.m_action.GetRequesterID());
    } else {
      // A queued hack moving up has no action until the next progress update.
      conceal = this.nrvConcealed;
    };
  };
  if conceal {
    this.m_rootWidget.SetOpacity(0.0);
  } else {
    if this.nrvConcealed {
      this.m_rootWidget.SetOpacity(1.0);
    };
  };
  this.nrvConcealed = conceal;
}
