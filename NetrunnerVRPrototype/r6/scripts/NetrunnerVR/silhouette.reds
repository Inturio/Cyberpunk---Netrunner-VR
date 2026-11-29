// Keep the silhouette in RenderVisionElements, the port's separate stereo outline layer.

public class NetrunnerVRSilhouetteExpiry extends DelayCallback {
  public let player: wref<PlayerPuppet>;
  public let token: Int32;

  public func Call() -> Void {
    if IsDefined(this.player) {
      this.player.NetrunnerVRSilhouetteExpire(this.token);
    };
  }
}

@addField(PlayerPuppet) private let nrvSilhouetteTarget: wref<GameObject>;
@addField(PlayerPuppet) private let nrvSilhouetteClaim: ref<FocusForcedHighlightData>;
@addField(PlayerPuppet) private let nrvSilhouettePhaseAt: Float;
@addField(PlayerPuppet) private let nrvSilhouettePaletteAt: Float;
@addField(PlayerPuppet) private let nrvSilhouetteSightTarget: EntityID;
@addField(PlayerPuppet) private let nrvSilhouetteSightAt: Float;
@addField(PlayerPuppet) private let nrvSilhouetteSight: Bool;
@addField(PlayerPuppet) private let nrvSilhouetteDeadline: Float;
@addField(PlayerPuppet) private let nrvSilhouetteToken: Int32;

@wrapMethod(VisionModeComponent)
private final func ForceVisionAppearance(data: ref<FocusForcedHighlightData>) -> Void {
  let appearance: VisionAppearance;
  if Equals(data.sourceName, n"NetrunnerVR.Silhouette") {
    appearance = data.GetVisionApperance();
    appearance.showThroughWalls = false;
    GameInstance.GetVisionModeSystem(this.GetOwner().GetGame())
      .ForceVisionAppearance(this.GetOwner(), appearance, data.inTransitionTime);
    return;
  };
  wrappedMethod(data);
}

@wrapMethod(VisionModeComponent)
protected final func ForwardHighlightToSlaveEntity(data: ref<FocusForcedHighlightData>, apply: Bool) -> Void {
  // Held weapons keep their own stack and do not take the pulse from their owner.
  if IsDefined(data) && Equals(data.sourceName, n"NetrunnerVR.Silhouette") {
    return;
  };
  wrappedMethod(data, apply);
}

@addMethod(VisionModeComponent)
public final func NetrunnerVRSilhouetteClaim(previous: ref<FocusForcedHighlightData>, next: ref<FocusForcedHighlightData>) -> Bool {
  if IsDefined(next) && !this.HasForcedHighlightOnStack(next) {
    this.AddForcedHighlight(next);
  };
  if IsDefined(previous) && previous != next {
    this.RemoveForcedHighlight(previous);
  };
  return IsDefined(next) && this.m_activeForcedHighlight == next;
}

@addMethod(GameObject)
public final func NetrunnerVRSilhouetteClaim(previous: ref<FocusForcedHighlightData>, next: ref<FocusForcedHighlightData>) -> Bool {
  return IsDefined(this.m_visionComponent) && this.m_visionComponent.NetrunnerVRSilhouetteClaim(previous, next);
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRSilhouetteClear() -> Void {
  if IsDefined(this.nrvSilhouetteTarget) && IsDefined(this.nrvSilhouetteClaim) {
    this.nrvSilhouetteTarget.NetrunnerVRSilhouetteClaim(this.nrvSilhouetteClaim, null);
  };
  this.nrvSilhouetteTarget = null;
  this.nrvSilhouetteClaim = null;
  this.nrvSilhouettePhaseAt = 0.0;
  this.nrvSilhouetteToken += 1;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRSilhouetteClearScan() -> Void {
  if IsDefined(this.nrvSilhouetteClaim) {
    this.NetrunnerVRSilhouetteClear();
  };
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRSilhouetteSchedule(delay: Float) -> Void {
  let callback: ref<NetrunnerVRSilhouetteExpiry> = new NetrunnerVRSilhouetteExpiry();
  callback.player = this;
  callback.token = this.nrvSilhouetteToken;
  GameInstance.GetDelaySystem(this.GetGame()).DelayCallback(callback, delay, false);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRSilhouetteExpire(token: Int32) -> Void {
  let remaining: Float;
  if token != this.nrvSilhouetteToken || !IsDefined(this.nrvSilhouetteClaim) {
    return;
  };
  remaining = this.nrvSilhouetteDeadline - EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
  if remaining <= 0.0 {
    this.NetrunnerVRSilhouetteClear();
  } else {
    this.NetrunnerVRSilhouetteSchedule(remaining);
  };
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRSilhouetteScanSight(point: Vector4) -> Bool {
  let camera: ref<CameraSystem> = GameInstance.GetCameraSystem(this.GetGame());
  let space: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGame());
  let transform: Transform;
  let origin: Vector4;
  let collision: TraceResult;
  if !IsDefined(camera) || !IsDefined(space) || !camera.GetActiveCameraWorldTransform(transform) {
    return false;
  };
  origin = Transform.GetPosition(transform);
  origin.W = 1.0;
  return !space.SyncRaycastByQueryPreset(origin, point, n"Sight Blocker", collision, true, false)
    || Vector4.Distance(Vector4(collision.position.X, collision.position.Y, collision.position.Z, 1.0), point) <= 0.30;
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRSilhouetteOutline(target: ref<GameObject>) -> EFocusOutlineType {
  let puppet: ref<ScriptedPuppet> = target as ScriptedPuppet;
  let outline: EFocusOutlineType;
  let attitude: EAIAttitude;
  if IsDefined(puppet) {
    if puppet.IsPrevention() {
      // The minimap uses Prevention_Red against V and Prevention_LightBlue otherwise.
      return NPCPuppet.IsInCombatWithTarget(puppet, this) ? EFocusOutlineType.HOSTILE : EFocusOutlineType.NEUTRAL;
    };
    attitude = GameObject.GetAttitudeTowards(puppet, this);
    if Equals(attitude, EAIAttitude.AIA_Friendly) {
      return EFocusOutlineType.FRIENDLY;
    };
    if Equals(puppet.GetCurrentOutline(), EFocusOutlineType.HOSTILE)
      || Equals(attitude, EAIAttitude.AIA_Hostile) || puppet.IsAggressive() {
      // The minimap's Neutral_Aggressive state has no focus slot. Reuse the quest accent.
      return NPCPuppet.IsInCombat(puppet) ? EFocusOutlineType.HOSTILE : EFocusOutlineType.QUEST;
    };
    return EFocusOutlineType.DISTRACTION;
  };
  outline = target.GetCurrentOutline();
  return Equals(outline, EFocusOutlineType.INVALID) ? EFocusOutlineType.HACKABLE : outline;
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRSilhouetteFill(outline: EFocusOutlineType) -> EFocusForcedHighlightType {
  switch outline {
    case EFocusOutlineType.HOSTILE:
    case EFocusOutlineType.AOE:
      return EFocusForcedHighlightType.HOSTILE;
    case EFocusOutlineType.FRIENDLY:
      return EFocusForcedHighlightType.FRIENDLY;
    case EFocusOutlineType.QUEST:
      return EFocusForcedHighlightType.QUEST;
    case EFocusOutlineType.HACKABLE:
      return EFocusForcedHighlightType.HACKABLE;
    case EFocusOutlineType.IMPORTANT_INTERACTION:
    case EFocusOutlineType.ITEM:
      return EFocusForcedHighlightType.IMPORTANT_INTERACTION;
    case EFocusOutlineType.BACKDOOR:
      return EFocusForcedHighlightType.BACKDOOR;
    case EFocusOutlineType.WEAKSPOT:
    case EFocusOutlineType.ENEMY_NETRUNNER:
      return EFocusForcedHighlightType.WEAKSPOT;
    case EFocusOutlineType.CLUE:
      return EFocusForcedHighlightType.CLUE;
    case EFocusOutlineType.DISTRACTION:
      return EFocusForcedHighlightType.DISTRACTION;
  };
  return EFocusForcedHighlightType.NEUTRAL;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRSilhouetteScan(targetID: EntityID, point: Vector4, visible: Bool) -> Bool {
  let target: ref<GameObject>;
  let next: ref<FocusForcedHighlightData>;
  let outline: EFocusOutlineType;
  let now: Float;
  let first: Bool;
  let pulse: Bool;
  let phaseChanged: Bool;
  let result: Bool;
  if visible && point.W > 0.5 && EntityID.IsDefined(targetID) && !this.IsDead() {
    target = GameInstance.FindEntityByID(this.GetGame(), targetID) as GameObject;
  };
  if !IsDefined(target) || !target.IsAttached() || target == this {
    this.NetrunnerVRSilhouetteClearScan();
    return false;
  };
  now = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
  if targetID != this.nrvSilhouetteSightTarget || now >= this.nrvSilhouetteSightAt {
    this.nrvSilhouetteSightTarget = targetID;
    this.nrvSilhouetteSight = this.NetrunnerVRSilhouetteScanSight(point);
    this.nrvSilhouetteSightAt = now + 0.07;
  };
  if !this.nrvSilhouetteSight {
    this.NetrunnerVRSilhouetteClearScan();
    return false;
  };
  first = target != this.nrvSilhouetteTarget;
  if first {
    this.NetrunnerVRSilhouetteClear();
    this.nrvSilhouetteTarget = target;
    this.NetrunnerVRSilhouetteSchedule(0.45);
  };
  this.nrvSilhouetteDeadline = now + 0.45;
  next = this.nrvSilhouetteClaim;
  if first || now >= this.nrvSilhouettePaletteAt {
    outline = this.NetrunnerVRSilhouetteOutline(target);
    this.nrvSilhouettePaletteAt = now + 0.10;
  } else {
    outline = next.outlineType;
  };
  pulse = first || Equals(next.hudData.context, HighlightContext.FULL);
  phaseChanged = first || now >= this.nrvSilhouettePhaseAt;
  if phaseChanged {
    pulse = first || !pulse;
    this.nrvSilhouettePhaseAt = now + (first ? 0.36 : (pulse ? 0.67 : 1.65));
  };
  if first || phaseChanged || NotEquals(outline, next.outlineType) {
    next = new FocusForcedHighlightData();
    next.sourceID = this.GetEntityID();
    next.sourceName = n"NetrunnerVR.Silhouette";
    // Keeping the outline slot in both phases preserves the target's category as the fill fades.
    next.highlightType = pulse ? this.NetrunnerVRSilhouetteFill(outline) : EFocusForcedHighlightType.INVALID;
    next.outlineType = outline;
    // Vehicles and devices can both use HACKABLE in vanilla. Keep vehicle pulses unpatterned.
    next.patternType = pulse && !target.IsVehicle() ? VisionModePatternType.Netrunner : VisionModePatternType.Default;
    next.priority = EPriority.VeryHigh;
    next.inTransitionTime = first || !phaseChanged ? 0.12 : (pulse ? 0.32 : 0.52);
    next.hudData = new HighlightInstance();
    next.hudData.SetContext(pulse ? HighlightContext.FULL : HighlightContext.OUTLINE, false, false);
  };
  result = target.NetrunnerVRSilhouetteClaim(this.nrvSilhouetteClaim, next);
  this.nrvSilhouetteClaim = next;
  return result;
}

