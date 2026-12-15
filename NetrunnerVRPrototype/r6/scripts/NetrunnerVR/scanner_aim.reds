// Scanner aim along the headset's real forward.
//
// Cyberpunk VR centres the native scanner ray on the middle of the asymmetric render window,
// about 13 degrees below where the player actually looks. The companion picks hackable targets
// along the active camera forward instead and hands the pick to the HUD through
// ResolveCurrentTarget (see lock.reds), the same path the target lock already uses.

@addField(HUDManager) private let nrvAimTarget: EntityID;
@addField(HUDManager) private let nrvAimRaw: EntityID;
@addField(HUDManager) private let nrvAimPoint: Vector4;
@addField(HUDManager) private let nrvAimRawAngle: Float;

@addMethod(PlayerPuppet)
public final func NetrunnerVRReadScannerRay() -> array<Vector4> {
  let game: GameInstance = this.GetGame();
  let targeting: ref<TargetingSystem> = GameInstance.GetTargetingSystem(game);
  let camera: ref<CameraSystem> = GameInstance.GetCameraSystem(game);
  let origin: Vector4;
  let forward: Vector4;
  let result: array<Vector4>;
  if IsDefined(targeting) && IsDefined(camera) {
    targeting.GetDefaultCrosshairData(this, origin, forward);
    forward.W = 0.0;
    if Vector4.Dot(forward, forward) > 0.25 {
      ArrayPush(result, origin);
      ArrayPush(result, forward);
      ArrayPush(result, camera.GetActiveCameraForward());
    };
  };
  return result;
}

@addMethod(HUDManager)
private final func NetrunnerVRAimCamera(out origin: Vector4, out forward: Vector4) -> Bool {
  let headset: Vector4;
  return NetrunnerVRScannerRay(this.GetGameInstance(), headset, origin, forward);
}

private func NetrunnerVRScannerRay(game: GameInstance, gaze: Vector4, out origin: Vector4, out forward: Vector4, opt gazeOnly: Bool) -> Bool {
  let camera: ref<CameraSystem> = GameInstance.GetCameraSystem(game);
  let transform: Transform;
  let lengthSquared: Float;
  if !IsDefined(camera) || !camera.GetActiveCameraWorldTransform(transform) {
    return false;
  };
  origin = Transform.GetPosition(transform);
  origin.W = 1.0;
  // The bridge returns a direction in view space, mapped to Cyberpunk's +Y forward basis.
  if gaze.W > 0.5 {
    gaze.W = 0.0;
    lengthSquared = Vector4.Dot(gaze, gaze);
    if gaze.Y > 0.0 && lengthSquared > 0.25 && lengthSquared < 4.0 {
      forward = Transform.TransformVector(transform, gaze);
      forward.W = 0.0;
      lengthSquared = Vector4.Dot(forward, forward);
      if lengthSquared > 0.25 && lengthSquared < 4.0 {
        forward = Vector4.Normalize(forward);
        return true;
      };
    };
  };
  if gazeOnly {
    return false;
  };
  forward = camera.GetActiveCameraForward();
  forward.W = 0.0;
  lengthSquared = Vector4.Dot(forward, forward);
  if lengthSquared >= 0.25 && lengthSquared < 4.0 {
    forward = Vector4.Normalize(forward);
    return true;
  };
  return false;
}

// A target the companion may pick: anything the scanner shows (passers-by and vehicles included,
// as in the vanilla scanner), except dead puppets. Hackability only decides whether the wheel opens.
// Crowd passers-by may not be HUD actors: they still get a dossier, and only registered picks are
// handed to the HUD (lock.reds), since ResolveCurrentTarget would otherwise clear its target.
@addMethod(HUDManager)
public final func NetrunnerVRAimObject(target: EntityID) -> ref<GameObject> {
  let object: ref<GameObject>;
  let puppet: ref<ScriptedPuppet>;
  if !EntityID.IsDefined(target) {
    return null;
  };
  object = GameInstance.FindEntityByID(this.GetGameInstance(), target) as GameObject;
  if !IsDefined(object) || object.IsPlayer() || !object.ShouldShowScanner() {
    return null;
  };
  puppet = object as ScriptedPuppet;
  if IsDefined(puppet) && puppet.IsDead() {
    return null;
  };
  return object;
}

@addMethod(HUDManager)
private final func NetrunnerVRAimSightClear(origin: Vector4, point: Vector4) -> Bool {
  let collision: TraceResult;
  let blocked: Bool = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance())
    .SyncRaycastByQueryPreset(origin, point, n"Sight Blocker", collision, true, false);
  if !blocked {
    return true;
  };
  return Vector4.Distance(Vector4(collision.position.X, collision.position.Y, collision.position.Z, 1.0), point) <= 0.45;
}

@addMethod(HUDManager)
private final func NetrunnerVRStockCameraActive() -> Bool {
  let player = this.GetPlayer() as PlayerPuppet;
  let psm: ref<IBlackboard>;
  if !IsDefined(player) {
    return false;
  };
  psm = player.GetPlayerStateMachineBlackboard();
  return IsDefined(psm) && psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.IsControllingDevice);
}

// Only accept an occluded target that the native scanner has already selected and can reveal through walls.
@addMethod(HUDManager)
private final func NetrunnerVRStockOccludedTarget(object: ref<GameObject>) -> Bool {
  let puppet = object as ScriptedPuppet;
  let actor: ref<HUDActor>;
  if !IsDefined(object) || NotEquals(object.GetEntityID(), this.m_scannerTarget) || !object.CanRevealRemoteActionsWheel() {
    return false;
  };
  actor = this.GetActor(object.GetEntityID());
  return this.NetrunnerVRStockCameraActive() || (object.CanPlayerScanThroughWalls() && IsDefined(actor) && actor.IsRevealed()
    && (object.IsDevice() || (IsDefined(puppet) && puppet.IsNetrunnerPuppet())
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(object, n"Int60_Ping")));
}

@addMethod(HUDManager)
private final func NetrunnerVRSetAim(target: EntityID, raw: EntityID) -> Bool {
  let changed: Bool = NotEquals(this.nrvAimTarget, target);
  this.nrvAimRaw = raw;
  if changed {
    this.nrvAimTarget = target;
    if this.ResolveCurrentTarget() {
      this.ReactToTargetChanged();
    };
  };
  return EntityID.IsDefined(target);
}

// Refreshes the pick along the camera forward, optionally excluding a previously released actor.
// Returns true with a pick.
@addMethod(HUDManager)
public final func NetrunnerVRRefreshGazeAim(gaze: Vector4) -> Bool {
  let empty: EntityID;
  return this.NetrunnerVRRefreshCenterAim(empty, gaze);
}

@addMethod(HUDManager)
public final func NetrunnerVRRefreshCenterAim(opt exclude: EntityID, opt gaze: Vector4) -> Bool {
  let point: Vector4;
  let rawId: EntityID;
  let rawAngle: Float;
  let target: EntityID = this.NetrunnerVRFindAim(exclude, gaze, false, point, rawId, rawAngle);
  this.nrvAimPoint = point;
  this.nrvAimRawAngle = rawAngle;
  return this.NetrunnerVRSetAim(target, rawId);
}

// Test a potential transfer while the wheel still owns the scanner's current target.
@addMethod(HUDManager)
public final func NetrunnerVRProbeGazeTarget(gaze: Vector4) -> EntityID {
  let empty: EntityID;
  let point: Vector4;
  let rawId: EntityID;
  let rawAngle: Float;
  return this.NetrunnerVRFindAim(empty, gaze, true, point, rawId, rawAngle);
}

@addMethod(HUDManager)
private final func NetrunnerVRFindAim(exclude: EntityID, gaze: Vector4, gazeProbe: Bool, out pick: Vector4,
                                    out rawId: EntityID, out rawAngle: Float) -> EntityID {
  let game: GameInstance = this.GetGameInstance();
  let player: ref<GameObject> = this.GetPlayer();
  let targeting: ref<TargetingSystem> = GameInstance.GetTargetingSystem(game);
  let empty: EntityID;
  let origin: Vector4;
  let forward: Vector4;
  let query: TargetSearchQuery;
  let parts: array<TS_TargetPartInfo>;
  let ids: array<EntityID>;
  let points: array<Vector4>;
  let costs: array<Float>;
  let component: wref<TargetingComponent>;
  let object: ref<GameObject>;
  let id: EntityID;
  let point: Vector4;
  let delta: Vector4;
  let distance: Float;
  let angle: Float;
  let cost: Float;
  let slot: Int32;
  let i: Int32;
  let best: Int32;
  let checks: Int32;
  let rawCost: Float = 1000.0;
  let limit: Float = gazeProbe ? 3.0 : 6.0;
  // Nearby targets still need a small gaze cone before an existing lock can move.
  let maxWidthAllowance: Float = gazeProbe ? 5.0 : 90.0;
  rawAngle = 180.0;
  if NotEquals(this.GetActiveMode(), ActiveMode.FOCUS) || this.IsHackingMinigameActive()
    || !IsDefined(player) || !IsDefined(targeting) {
    return empty;
  };
  // The controlled device supplies its own ray. A headset ray would select around V instead of the device.
  if this.NetrunnerVRStockCameraActive() {
    rawId = this.m_scannerTarget;
    return empty;
  };
  if !NetrunnerVRScannerRay(game, gaze, origin, forward, gazeProbe) {
    return empty;
  };
  // Every targetable part in view; hackability is checked below, after the cheap angle test.
  // (The game's TSF_Quickhackable also requires aggressive NPCs and would skip civilians.)
  query.testedSet = TargetingSet.Frustum;
  query.searchFilter = TSF_Not(TSFMV.Obj_Player);
  query.maxDistance = 45.0;
  query.filterObjectByDistance = true;
  query.includeSecondaryTargets = false;
  query.ignoreInstigator = true;
  targeting.GetTargetParts(player, query, parts);
  i = 0;
  while i < ArraySize(parts) {
    component = TS_TargetPartInfo.GetComponent(parts[i]);
    if IsDefined(component) {
      point = Matrix.GetTranslation(component.GetLocalToWorld());
      point.W = 1.0;
      delta = point - origin;
      delta.W = 0.0;
      distance = Vector4.Length(delta);
      angle = distance > 0.4 ? Rad2Deg(AcosF(ClampF(Vector4.Dot(delta, forward) / distance, -1.0, 1.0))) : 180.0;
      object = null;
      if angle < 20.0 {
        object = component.GetEntity() as GameObject;
      };
      if IsDefined(object) && IsDefined(this.NetrunnerVRAimObject(object.GetEntityID())) {
        id = object.GetEntityID();
        // Body width forgives a near miss; the current pick keeps a small advantage.
        cost = angle - MinF(Rad2Deg(AtanF(0.32, distance)), maxWidthAllowance);
        if !gazeProbe && Equals(id, this.nrvAimTarget) {
          cost -= 2.0;
        };
        if cost < limit && (!gazeProbe || IsDefined(this.NetrunnerVRLockObject(id))) {
          slot = ArrayFindFirst(ids, id);
          if slot < 0 {
            ArrayPush(ids, id);
            ArrayPush(points, point);
            ArrayPush(costs, cost);
          } else {
            if cost < costs[slot] {
              costs[slot] = cost;
              points[slot] = point;
            };
          };
        };
        if cost < rawCost {
          rawCost = cost;
          rawId = id;
        };
      };
    };
    i += 1;
  };
  // The look-at object too: some passers-by have no targeting part. Its hit point is checked
  // against the real view axis like any part, so an offset look-at ray simply fails the cone.
  object = targeting.GetLookAtObject(player, true, false);
  if IsDefined(object) && IsDefined(this.NetrunnerVRAimObject(object.GetEntityID())) {
    id = object.GetEntityID();
    point = targeting.GetLookAtPosition(player, true, false);
    point.W = 1.0;
    delta = point - origin;
    delta.W = 0.0;
    distance = Vector4.Length(delta);
    if distance > 0.4 {
      angle = Rad2Deg(AcosF(ClampF(Vector4.Dot(delta, forward) / distance, -1.0, 1.0)));
      cost = angle - MinF(Rad2Deg(AtanF(0.32, distance)), maxWidthAllowance);
      if !gazeProbe && Equals(id, this.nrvAimTarget) {
        cost -= 2.0;
      };
      if cost < limit && (!gazeProbe || IsDefined(this.NetrunnerVRLockObject(id))) {
        slot = ArrayFindFirst(ids, id);
        if slot < 0 {
          ArrayPush(ids, id);
          ArrayPush(points, point);
          ArrayPush(costs, cost);
        } else {
          if cost < costs[slot] {
            costs[slot] = cost;
            points[slot] = point;
          };
        };
      };
      if cost < rawCost {
        rawCost = cost;
        rawId = id;
      };
    };
  };
  rawAngle = rawCost;
  if rawCost >= limit {
    rawId = empty;
  };
  // Try the cheapest candidates in order; only they pay for a sight test.
  checks = 0;
  while checks < 4 && ArraySize(ids) > 0 {
    best = 0;
    i = 1;
    while i < ArraySize(ids) {
      if costs[i] < costs[best] {
        best = i;
      };
      i += 1;
    };
    if !Equals(ids[best], exclude) && (this.NetrunnerVRStockOccludedTarget(this.NetrunnerVRAimObject(ids[best]))
      || this.NetrunnerVRAimSightClear(origin, points[best])) {
      pick = points[best];
      return ids[best];
    };
    ArrayErase(ids, best);
    ArrayErase(points, best);
    ArrayErase(costs, best);
    checks += 1;
  };
  return empty;
}

// Finds a visible neighbour on the requested side, without changing scanner aim or the current lock.
// Camera-relative angles keep the ordering independent of world distance and the offset native frustum.
@addMethod(HUDManager)
public final func NetrunnerVRCycleAim(current: EntityID, direction: Int32) -> EntityID {
  let game: GameInstance = this.GetGameInstance();
  let player: ref<GameObject> = this.GetPlayer();
  let targeting: ref<TargetingSystem> = GameInstance.GetTargetingSystem(game);
  let empty: EntityID;
  let origin: Vector4;
  let forward: Vector4;
  let right: Vector4;
  let up: Vector4;
  let query: TargetSearchQuery;
  let parts: array<TS_TargetPartInfo>;
  let examined: array<EntityID>;
  let ids: array<EntityID>;
  let points: array<Vector4>;
  let scores: array<Float>;
  let component: wref<TargetingComponent>;
  let object: ref<GameObject>;
  let currentObject: ref<GameObject>;
  let id: EntityID;
  let point: Vector4;
  let delta: Vector4;
  let ahead: Float;
  let distance: Float;
  let yaw: Float;
  let pitch: Float;
  let currentYaw: Float;
  let currentPitch: Float;
  let sideGap: Float;
  let score: Float;
  let side: Float = direction > 0 ? 1.0 : -1.0;
  let hasBaseline: Bool;
  let best: Int32;
  let i: Int32;
  let checks: Int32;
  if direction == 0 || NotEquals(this.GetActiveMode(), ActiveMode.FOCUS) || this.IsHackingMinigameActive()
    || !IsDefined(player) || !IsDefined(targeting) || !this.NetrunnerVRAimCamera(origin, forward) {
    return empty;
  };
  right = Vector4.Cross(forward, Vector4(0.0, 0.0, 1.0, 0.0));
  right.W = 0.0;
  if Vector4.Length(right) < 0.1 {
    return empty;
  };
  right = Vector4.Normalize(right);
  up = Vector4.Cross(right, forward);
  currentObject = this.NetrunnerVRLockObject(current);
  if IsDefined(currentObject) {
    delta = this.NetrunnerVRActorLockPoint(currentObject, origin, forward) - origin;
    ahead = Vector4.Dot(delta, forward);
    if ahead > 0.4 {
      hasBaseline = true;
      currentYaw = Rad2Deg(AtanF(Vector4.Dot(delta, right), ahead));
      currentPitch = Rad2Deg(AtanF(Vector4.Dot(delta, up), ahead));
    };
  };
  query.testedSet = TargetingSet.Complete;
  query.searchFilter = TSF_Not(TSFMV.Obj_Player);
  query.maxDistance = 45.0;
  query.filterObjectByDistance = true;
  query.includeSecondaryTargets = true;
  query.ignoreInstigator = true;
  targeting.GetTargetParts(player, query, parts);
  i = 0;
  while i < ArraySize(parts) {
    component = TS_TargetPartInfo.GetComponent(parts[i]);
    object = null;
    if IsDefined(component) {
      object = component.GetEntity() as GameObject;
    };
    if IsDefined(object) && NotEquals(object.GetEntityID(), current) && !ArrayContains(examined, object.GetEntityID()) {
      id = object.GetEntityID();
      ArrayPush(examined, id);
      if IsDefined(this.NetrunnerVRLockObject(id)) {
        point = this.NetrunnerVRActorLockPoint(object, origin, forward);
        delta = point - origin;
        distance = Vector4.Length(delta);
        ahead = Vector4.Dot(delta, forward);
        if distance > 0.4 && distance <= query.maxDistance && ahead > 0.0 {
          yaw = Rad2Deg(AtanF(Vector4.Dot(delta, right), ahead));
          pitch = Rad2Deg(AtanF(Vector4.Dot(delta, up), ahead));
          sideGap = (yaw - currentYaw) * side;
          // The closest horizontal neighbour wins, with a penalty for targets on another level.
          // If the previous actor is gone or behind the player, start from the centre of the view.
          if AbsF(yaw) <= 48.0 && AbsF(pitch) <= 32.0 && (!hasBaseline || sideGap > 0.18) {
            score = AbsF(yaw - currentYaw) + 0.9 * AbsF(pitch - currentPitch) + 0.12 * AbsF(yaw);
            if IsDefined(currentObject) && (currentObject.IsPuppet() ? !object.IsPuppet() : object.IsPuppet()) {
              score += 4.0;
            };
            if !hasBaseline && sideGap < -0.5 {
              score += 10.0;
            };
            ArrayPush(ids, id);
            ArrayPush(points, point);
            ArrayPush(scores, score);
          };
        };
      };
    };
    i += 1;
  };
  // Raycast the strongest candidates in order. An exact tie has a deterministic actor order.
  while checks < 8 && ArraySize(ids) > 0 {
    best = 0;
    i = 1;
    while i < ArraySize(ids) {
      if scores[i] < scores[best] || (Equals(scores[i], scores[best]) && EntityID.GetHash(ids[i]) < EntityID.GetHash(ids[best])) {
        best = i;
      };
      i += 1;
    };
    if this.NetrunnerVRStockOccludedTarget(this.NetrunnerVRLockObject(ids[best]))
      || this.NetrunnerVRLockSightClear(origin, points[best]) {
      return ids[best];
    };
    ArrayErase(ids, best);
    ArrayErase(points, best);
    ArrayErase(scores, best);
    checks += 1;
  };
  return empty;
}

@addMethod(HUDManager)
public final func NetrunnerVRClearCenterAim() -> Void {
  let empty: EntityID;
  this.nrvAimRawAngle = 180.0;
  this.NetrunnerVRSetAim(empty, empty);
}

@addMethod(HUDManager)
public final func NetrunnerVRCenterAimTarget() -> EntityID {
  return this.nrvAimTarget;
}

// Whether the current pick opens the quickhack wheel (the marker tells hackable from scan-only).
@addMethod(HUDManager)
public final func NetrunnerVRCenterAimHackable() -> Bool {
  let object: ref<GameObject> = this.NetrunnerVRAimObject(this.nrvAimTarget);
  return IsDefined(object) && this.IsRegistered(this.nrvAimTarget) && object.CanRevealRemoteActionsWheel();
}

// The best candidate before the release exclusion: the released actor while the player still looks at it.
@addMethod(HUDManager)
public final func NetrunnerVRCenterAimRaw() -> EntityID {
  return this.nrvAimRaw;
}

// Where the aim marker sits: on the pick, or along the forward at the first obstacle (max 25 m).
@addMethod(PlayerPuppet)
public final func NetrunnerVRCenterAimPoint(opt gaze: Vector4) -> Vector4 {
  let hud: ref<HUDManager> = this.GetHudManager();
  let origin: Vector4;
  let forward: Vector4;
  let far: Vector4;
  let collision: TraceResult;
  let empty: Vector4;
  let psm: ref<IBlackboard> = this.GetPlayerStateMachineBlackboard();
  if IsDefined(psm) && psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.IsControllingDevice) {
    gaze.W = 0.0;
  };
  if !NetrunnerVRScannerRay(this.GetGame(), gaze, origin, forward) {
    return empty;
  };
  if IsDefined(hud) && IsDefined(hud.NetrunnerVRAimObject(hud.NetrunnerVRCenterAimTarget())) {
    return hud.NetrunnerVRCenterAimPick();
  };
  far = origin + forward * 25.0;
  far.W = 1.0;
  if GameInstance.GetSpatialQueriesSystem(this.GetGame())
    .SyncRaycastByQueryPreset(origin + forward * 0.3, far, n"Sight Blocker", collision, true, false) {
    far = Vector4(collision.position.X, collision.position.Y, collision.position.Z, 1.0);
    if Vector4.Distance(origin, far) < 1.2 {
      far = origin + forward * 1.2;
      far.W = 1.0;
    };
  };
  return far;
}

@addMethod(HUDManager)
public final func NetrunnerVRCenterAimPick() -> Vector4 {
  let point: Vector4 = this.nrvAimPoint;
  point.W = 1.0;
  return point;
}
