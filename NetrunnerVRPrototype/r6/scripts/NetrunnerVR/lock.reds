public class NetrunnerVRTargetLockExpiry extends DelayCallback {
  public let hud: wref<HUDManager>;
  public let token: Int32;

  public func Call() -> Void {
    if IsDefined(this.hud) {
      this.hud.NetrunnerVRExpireTargetLock(this.token);
    };
  }
}

@addField(HUDManager) private let nrvLockTarget: EntityID;
@addField(HUDManager) private let nrvLockOffset: Vector4;
@addField(HUDManager) private let nrvLockDistance: Float;
@addField(HUDManager) private let nrvLockViewDot: Float;
@addField(HUDManager) private let nrvLockViewOutside: Bool;
@addField(HUDManager) private let nrvLockViewOutsideAt: Float;
@addField(HUDManager) private let nrvLockDeadline: Float;
@addField(HUDManager) private let nrvLockSightDeadline: Float;
@addField(HUDManager) private let nrvLockSightBlocked: Bool;
@addField(HUDManager) private let nrvLockSightBlockedAt: Float;
@addField(HUDManager) private let nrvLockSightGrace: Float;
@addField(HUDManager) private let nrvLockToken: Int32;

@addMethod(HUDManager)
private final func NetrunnerVRLockTime() -> Float {
  return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
}

@addMethod(HUDManager)
private final func NetrunnerVRLockObject(target: EntityID) -> ref<GameObject> {
  let object: ref<GameObject>;
  if !EntityID.IsDefined(target) || NotEquals(this.GetActiveMode(), ActiveMode.FOCUS)
    || this.IsHackingMinigameActive() || !this.IsRegistered(target) {
    return null;
  };
  object = this.NetrunnerVRAimObject(target);
  if !IsDefined(object) || !object.CanRevealRemoteActionsWheel() {
    return null;
  };
  return object;
}

@addMethod(HUDManager)
private final func NetrunnerVRActorLockPoint(object: ref<GameObject>, origin: Vector4, forward: Vector4) -> Vector4 {
  let targeting: ref<TargetingSystem> = GameInstance.GetTargetingSystem(this.GetGameInstance());
  let component: wref<TargetingComponent>;
  let point: Vector4 = object.GetWorldPosition();
  if IsDefined(targeting) {
    component = targeting.GetBestComponentOnTargetObject(origin, forward, object, TargetComponentFilterType.QuickHack);
  };
  if IsDefined(component) {
    point = Matrix.GetTranslation(component.GetLocalToWorld());
  } else {
    point.Z += object.IsPuppet() ? 1.0 : 0.3;
  };
  point.W = 1.0;
  return point;
}

@addMethod(HUDManager)
private final func NetrunnerVRLockSightClear(origin: Vector4, point: Vector4) -> Bool {
  let collision: TraceResult;
  let space: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
  if !IsDefined(space) {
    return false;
  };
  if !space.SyncRaycastByQueryPreset(origin, point, n"Sight Blocker", collision, true, false) {
    return true;
  };
  return Vector4.Distance(Vector4(collision.position.X, collision.position.Y, collision.position.Z, 1.0), point) <= 0.3;
}

@addMethod(HUDManager)
private final func NetrunnerVRLockGeometry(object: ref<GameObject>, now: Float, checkSight: Bool) -> Bool {
  let origin: Vector4;
  let forward: Vector4;
  let point: Vector4;
  let direction: Vector4;
  let blocked: Bool;
  if !this.NetrunnerVRAimCamera(origin, forward) {
    return false;
  };
  point = object.GetWorldPosition() + this.nrvLockOffset;
  point.W = 1.0;
  if Vector4.Distance(origin, point) > this.nrvLockDistance {
    return false;
  };
  direction = Vector4.Normalize(point - origin);
  if Vector4.Dot(direction, forward) < this.nrvLockViewDot {
    if !this.nrvLockViewOutside {
      this.nrvLockViewOutside = true;
      this.nrvLockViewOutsideAt = now;
    };
    if checkSight || now - this.nrvLockViewOutsideAt >= 0.45 {
      return false;
    };
  } else {
    this.nrvLockViewOutside = false;
  };
  // The short grace allows an obstruction while choosing. Upload always reads fresh sight.
  if checkSight || now >= this.nrvLockSightDeadline {
    blocked = !this.NetrunnerVRStockOccludedTarget(object) && !this.NetrunnerVRLockSightClear(origin, point);
    if blocked && !this.nrvLockSightBlocked {
      this.nrvLockSightBlockedAt = now;
    };
    this.nrvLockSightBlocked = blocked;
    this.nrvLockSightDeadline = now + 0.08;
  };
  return !this.nrvLockSightBlocked || (!checkSight && now - this.nrvLockSightBlockedAt < this.nrvLockSightGrace);
}

@addMethod(HUDManager)
private final func NetrunnerVRScheduleLockExpiry(delay: Float) -> Void {
  let callback = new NetrunnerVRTargetLockExpiry();
  callback.hud = this;
  callback.token = this.nrvLockToken;
  GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(callback, delay);
}

@addMethod(HUDManager)
public final func NetrunnerVRStartTargetLock(target: EntityID, opt viewDegrees: Float, opt rangeSlack: Float, opt sightGrace: Float) -> Bool {
  if EntityID.IsDefined(this.nrvLockTarget) || NotEquals(this.GetCurrentTargetID(), target) {
    return false;
  };
  return this.NetrunnerVRCommitTargetLock(target, viewDegrees, rangeSlack, sightGrace);
}

@addMethod(HUDManager)
public final func NetrunnerVRTransferTargetLock(target: EntityID, viewDegrees: Float) -> Bool {
  return this.NetrunnerVRCommitTargetLock(target, viewDegrees, 0.0, 0.0);
}

// Validate the candidate before changing any field of the previous lock or publishing a HUD change.
@addMethod(HUDManager)
private final func NetrunnerVRCommitTargetLock(target: EntityID, viewDegrees: Float, rangeSlack: Float, sightGrace: Float) -> Bool {
  let object: ref<GameObject> = this.NetrunnerVRLockObject(target);
  let actor: ref<HUDActor>;
  let origin: Vector4;
  let forward: Vector4;
  let point: Vector4;
  let distance: Float;
  let initialAngle: Float;
  let now: Float;
  if !IsDefined(object) || !this.NetrunnerVRAimCamera(origin, forward) {
    return false;
  };
  actor = this.GetActor(target);
  if !IsDefined(actor) {
    return false;
  };
  point = this.NetrunnerVRActorLockPoint(object, origin, forward);
  distance = Vector4.Distance(origin, point);
  if distance <= 0.4 || distance > 45.0 {
    return false;
  };
  initialAngle = AcosF(ClampF(Vector4.Dot(Vector4.Normalize(point - origin), forward), -1.0, 1.0));
  if initialAngle >= Deg2Rad(78.0)
    || (!this.NetrunnerVRStockOccludedTarget(object) && !this.NetrunnerVRLockSightClear(origin, point)) {
    return false;
  };
  now = this.NetrunnerVRLockTime();
  this.nrvLockOffset = point - object.GetWorldPosition();
  this.nrvLockDistance = distance + (rangeSlack > 0.0 ? ClampF(rangeSlack, 0.0, 5.0) : 1.5);
  this.nrvLockViewDot = CosF(MinF(initialAngle + Deg2Rad(viewDegrees > 0.0 ? ClampF(viewDegrees, 10.0, 75.0) : 40.0), Deg2Rad(78.0)));
  this.nrvLockSightBlocked = false;
  this.nrvLockSightDeadline = now + 0.08;
  this.nrvLockViewOutside = false;
  this.nrvLockSightGrace = sightGrace > 0.0 ? ClampF(sightGrace, 0.0, 0.5) : 0.18;
  this.nrvLockTarget = target;
  this.nrvLockDeadline = now + 0.45;
  this.nrvLockToken += 1;
  this.NetrunnerVRScheduleLockExpiry(0.45);
  if this.SetNewTarget(actor) {
    this.ReactToTargetChanged();
  };
  return true;
}

@addMethod(HUDManager)
public final func NetrunnerVRRefreshTargetLock(target: EntityID, opt checkSight: Bool) -> Bool {
  let now = this.NetrunnerVRLockTime();
  let object: ref<GameObject>;
  if !EntityID.IsDefined(this.nrvLockTarget) || NotEquals(this.nrvLockTarget, target) {
    return false;
  };
  object = this.NetrunnerVRLockObject(target);
  if now >= this.nrvLockDeadline || !IsDefined(object) || !this.NetrunnerVRLockGeometry(object, now, checkSight) {
    this.NetrunnerVRStopTargetLock();
    return false;
  };
  this.nrvLockDeadline = now + 0.45;
  return true;
}

@addMethod(HUDManager)
public final func NetrunnerVRStopTargetLock() -> Void {
  let empty: EntityID;
  if EntityID.IsDefined(this.nrvLockTarget) {
    this.nrvLockTarget = empty;
    if this.ResolveCurrentTarget() {
      this.ReactToTargetChanged();
    };
  };
}

@addMethod(HUDManager)
public final func NetrunnerVRExpireTargetLock(token: Int32) -> Void {
  let remaining: Float;
  if token != this.nrvLockToken || !EntityID.IsDefined(this.nrvLockTarget) {
    return;
  };
  remaining = this.nrvLockDeadline - this.NetrunnerVRLockTime();
  if remaining > 0.0 {
    this.NetrunnerVRScheduleLockExpiry(remaining);
  } else {
    this.NetrunnerVRStopTargetLock();
  };
}

@addMethod(HUDManager)
public final func NetrunnerVRLockedTarget() -> EntityID {
  return this.nrvLockTarget;
}

@addMethod(HUDManager)
public final func NetrunnerVRLockedAimPoint() -> Vector4 {
  let point: Vector4;
  let object: ref<GameObject> = this.NetrunnerVRLockObject(this.nrvLockTarget);
  if !IsDefined(object) || this.NetrunnerVRLockTime() >= this.nrvLockDeadline
    || this.nrvLockSightBlocked || this.nrvLockViewOutside {
    return point;
  };
  point = object.GetWorldPosition() + this.nrvLockOffset;
  point.W = 1.0;
  return point;
}

@wrapMethod(HUDManager)
private final func ResolveCurrentTarget() -> Bool {
  let scanned: EntityID;
  let changed: Bool;
  let object: ref<GameObject>;
  let empty: EntityID;
  let now: Float;
  if EntityID.IsDefined(this.nrvLockTarget) {
    now = this.NetrunnerVRLockTime();
    object = this.NetrunnerVRLockObject(this.nrvLockTarget);
    if now < this.nrvLockDeadline && IsDefined(object) && this.NetrunnerVRLockGeometry(object, now, false) {
      // Resolve the saved actor through the engine's HUD path while retaining the incoming raw scan.
      scanned = this.m_scannerTarget;
      this.m_scannerTarget = this.nrvLockTarget;
      changed = wrappedMethod();
      this.m_scannerTarget = scanned;
      return changed;
    };
    this.nrvLockTarget = empty;
  };
  // Without a lock, the head-forward pick replaces the offset native scan.
  if EntityID.IsDefined(this.nrvAimTarget) && this.IsRegistered(this.nrvAimTarget)
    && Equals(this.GetActiveMode(), ActiveMode.FOCUS)
    && !this.IsHackingMinigameActive() && IsDefined(this.NetrunnerVRAimObject(this.nrvAimTarget)) {
    scanned = this.m_scannerTarget;
    this.m_scannerTarget = this.nrvAimTarget;
    changed = wrappedMethod();
    this.m_scannerTarget = scanned;
    return changed;
  };
  return wrappedMethod();
}
