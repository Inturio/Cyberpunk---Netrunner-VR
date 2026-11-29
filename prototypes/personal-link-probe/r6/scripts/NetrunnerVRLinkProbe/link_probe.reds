// NetrunnerVR · sonde du lien personnel. Diagnostic en lecture seule : ces méthodes décrivent
// l'objet du lien personnel, les composants du joueur et les prises proches. Le module Lua
// NetrunnerVRLinkProbe les appelle et écrit le résultat dans son journal.

@addMethod(PlayerPuppet)
public final func NrvLinkProbeAsyncHash(value: ResourceAsyncRef) -> String {
  return ToString(ResourceAsyncRef.GetHash(value));
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeRefHash(value: ResourceRef) -> String {
  return ToString(ResourceRef.GetHash(value));
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbePathHash(path: ResRef) -> String {
  let reference: ResourceAsyncRef;
  ResourceAsyncRef.SetPath(reference, path);
  return ToString(ResourceAsyncRef.GetHash(reference));
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeVector(v: Vector4) -> String {
  return FloatToStringPrec(v.X, 3) + "," + FloatToStringPrec(v.Y, 3) + "," + FloatToStringPrec(v.Z, 3);
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeQuat(q: Quaternion) -> String {
  return FloatToStringPrec(q.i, 4) + "," + FloatToStringPrec(q.j, 4) + "," + FloatToStringPrec(q.k, 4) + ","
    + FloatToStringPrec(q.r, 4);
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeIsLinkName(name: CName) -> Bool {
  let text = StrLower(NameToString(name));
  return StrContains(text, "link") || StrContains(text, "cable") || StrContains(text, "plug");
}

// Bones, link bones and chunk materials of a loaded mesh.
@addMethod(PlayerPuppet)
public final func NrvLinkProbeMeshDetail(mesh: ref<CMesh>, appearance: CName) -> String {
  let text: String;
  let links: Int32 = 0;
  let i: Int32 = 0;
  let found: ref<meshMeshAppearance>;
  let candidate: ref<meshMeshAppearance>;
  let materials: String;
  if !IsDefined(mesh) {
    return " ressource=non-chargée";
  };
  while i < ArraySize(mesh.boneNames) {
    if this.NrvLinkProbeIsLinkName(mesh.boneNames[i]) {
      links += 1;
    };
    i += 1;
  };
  text = " os=" + ToString(ArraySize(mesh.boneNames)) + " osLien=" + ToString(links)
    + " apparences=" + ToString(ArraySize(mesh.appearances));
  i = 0;
  while i < ArraySize(mesh.appearances) {
    candidate = mesh.appearances[i];
    if IsDefined(candidate) && (Equals(candidate.name, appearance) || !IsDefined(found)) {
      found = candidate;
    };
    i += 1;
  };
  if IsDefined(found) {
    i = 0;
    while i < ArraySize(found.chunkMaterials) {
      materials += (i > 0 ? "|" : "") + ToString(i) + ":" + NameToString(found.chunkMaterials[i]);
      i += 1;
    };
    text += " matériaux[" + NameToString(found.name) + "]=" + materials;
  };
  return text;
}

// Rig and graph of an animated component. The full bone list is written for a small rig;
// for a large one (the player's body), only the bones whose name concerns the link.
@addMethod(PlayerPuppet)
public final func NrvLinkProbeRigDetail(animated: ref<AnimatedComponent>) -> String {
  let rigRef: ResourceRef = animated.rig;
  let graphRef: ResourceRef = animated.graph;
  let rig: ref<animRig>;
  let text: String;
  let bones: String;
  let tracks: String;
  let count: Int32;
  let i: Int32 = 0;
  text = " rig=" + this.NrvLinkProbeRefHash(rigRef) + " graphe=" + this.NrvLinkProbeRefHash(graphRef);
  rig = ResourceRef.GetResource(rigRef) as animRig;
  if !IsDefined(rig) {
    return text + " rigRessource=non-chargée";
  };
  count = ArraySize(rig.boneNames);
  while i < count {
    if count <= 80 || this.NrvLinkProbeIsLinkName(rig.boneNames[i]) {
      bones += " " + ToString(i) + ":" + NameToString(rig.boneNames[i]);
    };
    i += 1;
  };
  i = 0;
  while i < ArraySize(rig.trackNames) {
    tracks += (i > 0 ? "|" : "") + NameToString(rig.trackNames[i]);
    i += 1;
  };
  i = 0;
  while i < ArraySize(rig.referenceTracks) {
    tracks += (i > 0 ? "|" : " réf=") + FloatToStringPrec(rig.referenceTracks[i], 2);
    i += 1;
  };
  return text + " nbOs=" + ToString(count) + " pistes=" + tracks + " os:" + bones;
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeDescribe(component: ref<IComponent>) -> String {
  let text: String;
  let placed: ref<IPlacedComponent>;
  let hard: ref<entHardTransformBinding>;
  let skinned: ref<entSkinnedMeshComponent>;
  let mesh: ref<MeshComponent>;
  let animated: ref<AnimatedComponent>;
  let slots: ref<SlotComponent>;
  let i: Int32 = 0;
  let slotText: String;
  if !IsDefined(component) {
    return "composant nul";
  };
  text = NameToString(component.GetClassName()) + " '" + NameToString(component.GetName()) + "' "
    + (component.IsEnabled() ? "actif" : "inactif");
  placed = component as IPlacedComponent;
  if IsDefined(placed) && IsDefined(placed.parentTransform) {
    text += " parent=" + NameToString(placed.parentTransform.bindName);
    hard = placed.parentTransform as entHardTransformBinding;
    if IsDefined(hard) && NotEquals(hard.slotName, n"None") {
      text += "@" + NameToString(hard.slotName);
    };
  };
  skinned = component as entSkinnedMeshComponent;
  if IsDefined(skinned) {
    text += " mesh=" + this.NrvLinkProbeAsyncHash(skinned.mesh) + " app=" + NameToString(skinned.meshAppearance)
      + " masque=" + ToString(skinned.chunkMask);
    if IsDefined(skinned.skinning) {
      text += " skin=" + NameToString(skinned.skinning.bindName);
    };
    text += this.NrvLinkProbeMeshDetail(skinned.meshResource, skinned.meshAppearance);
  };
  mesh = component as MeshComponent;
  if IsDefined(mesh) {
    text += " mesh=" + this.NrvLinkProbeAsyncHash(mesh.mesh) + " app=" + NameToString(mesh.meshAppearance)
      + " masque=" + ToString(mesh.chunkMask);
    text += this.NrvLinkProbeMeshDetail(mesh.meshResource, mesh.meshAppearance);
  };
  animated = component as AnimatedComponent;
  if IsDefined(animated) {
    text += this.NrvLinkProbeRigDetail(animated);
  };
  slots = component as SlotComponent;
  if IsDefined(slots) {
    while i < ArraySize(slots.slots) {
      if this.NrvLinkProbeIsLinkName(slots.slots[i].slotName) || this.NrvLinkProbeIsLinkName(slots.slots[i].boneName)
        || StrContains(StrLower(NameToString(slots.slots[i].boneName)), "hand")
        || StrContains(StrLower(NameToString(slots.slots[i].boneName)), "forearm") {
        slotText += " " + NameToString(slots.slots[i].slotName) + "@" + NameToString(slots.slots[i].boneName);
      };
      i += 1;
    };
    text += " emplacements=" + ToString(ArraySize(slots.slots)) + slotText;
  };
  return text;
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbePose(component: ref<IComponent>) -> String {
  let placed = component as IPlacedComponent;
  let transform: WorldTransform;
  if !IsDefined(placed) {
    return "";
  };
  transform = placed.worldTransform;
  return "pos=" + this.NrvLinkProbeVector(WorldPosition.ToVector4(WorldTransform.GetWorldPosition(transform)))
    + " rot=" + this.NrvLinkProbeQuat(WorldTransform.GetOrientation(transform));
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeEntity(entity: ref<Entity>) -> String {
  if !IsDefined(entity) {
    return "entité nulle";
  };
  return NameToString(entity.GetClassName()) + " modèle=" + this.NrvLinkProbePathHash(entity.GetTemplatePath())
    + " apparence=" + NameToString(entity.GetCurrentAppearanceName())
    + " pos=" + this.NrvLinkProbeVector(entity.GetWorldPosition())
    + " rot=" + this.NrvLinkProbeQuat(entity.GetWorldOrientation());
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeComponents(entity: ref<Entity>) -> array<ref<IComponent>> {
  let empty: array<ref<IComponent>>;
  if !IsDefined(entity) {
    return empty;
  };
  return entity.GetComponents();
}

// Item in an attachment slot, for example "AttachmentSlots.PersonalLink".
@addMethod(PlayerPuppet)
public final func NrvLinkProbeSlotItem(slot: TweakDBID) -> ref<ItemObject> {
  return GameInstance.GetTransactionSystem(this.GetGame()).GetItemInSlot(this, slot);
}

// Whether the game can load a depot path, and its hash, for the candidate templates.
@addMethod(PlayerPuppet)
public final func NrvLinkProbeResources() -> array<String> {
  let depot = GameInstance.GetResourceDepot();
  let lines: array<String>;
  let paths: array<ResRef>;
  let names: array<String>;
  let i: Int32 = 0;
  ArrayPush(paths, r"base\\gameplay\\cyberware\\personal_link\\player_personal_link.ent");
  ArrayPush(names, "base player_personal_link.ent");
  ArrayPush(paths, r"ep1\\gameplay\\cyberware\\personal_link\\player_personal_link_ep1.ent");
  ArrayPush(names, "ep1 player_personal_link_ep1.ent");
  ArrayPush(paths, r"base\\characters\\cyberware\\player\\a0_001__personal_link\\a0_001__personal_link.rig");
  ArrayPush(names, "rig femme");
  ArrayPush(paths, r"base\\characters\\cyberware\\player\\a0_001_ma__personal_link\\a0_001_ma__personal_link.rig");
  ArrayPush(names, "rig homme");
  ArrayPush(paths, r"base\\characters\\cyberware\\player\\a0_001__personal_link\\a0_001__personal_link.mesh");
  ArrayPush(names, "mesh femme");
  ArrayPush(paths, r"base\\characters\\cyberware\\player\\a0_001_ma__personal_link\\a0_001_ma__personal_link.mesh");
  ArrayPush(names, "mesh homme");
  ArrayPush(paths, r"base\\gameplay\\anim_graphs\\personal_link.animgraph");
  ArrayPush(names, "graphe");
  while i < ArraySize(paths) {
    ArrayPush(lines, names[i] + " hash=" + this.NrvLinkProbePathHash(paths[i]) + " existe="
      + (IsDefined(depot) && depot.ResourceExists(paths[i]) ? "oui" : "non"));
    i += 1;
  };
  return lines;
}

// The bone names of a rig loaded from the depot. The token loads asynchronously: until it has
// finished, the answer is a single "en attente" line and the caller asks again later.
@addField(PlayerPuppet)
private let nrvLinkProbeTokens: array<ref<ResourceToken>>;

@addMethod(PlayerPuppet)
public final func NrvLinkProbeDepotRig(male: Bool) -> String {
  let depot = GameInstance.GetResourceDepot();
  let path: ResRef = male
    ? r"base\\characters\\cyberware\\player\\a0_001_ma__personal_link\\a0_001_ma__personal_link.rig"
    : r"base\\characters\\cyberware\\player\\a0_001__personal_link\\a0_001__personal_link.rig";
  let index = male ? 1 : 0;
  let token: ref<ResourceToken>;
  let rig: ref<animRig>;
  let bones: String;
  let i: Int32 = 0;
  if !IsDefined(depot) {
    return "dépôt indisponible";
  };
  while ArraySize(this.nrvLinkProbeTokens) < 2 {
    ArrayPush(this.nrvLinkProbeTokens, null);
  };
  token = this.nrvLinkProbeTokens[index];
  if !IsDefined(token) {
    token = depot.LoadResource(path);
    this.nrvLinkProbeTokens[index] = token;
  };
  if !IsDefined(token) {
    return "chargement refusé";
  };
  if token.IsFailed() {
    return "chargement en échec";
  };
  if !token.IsFinished() {
    return "en attente";
  };
  rig = token.GetResource() as animRig;
  if !IsDefined(rig) {
    return "ressource absente";
  };
  while i < ArraySize(rig.boneNames) {
    bones += " " + ToString(i) + ":" + NameToString(rig.boneNames[i]);
    i += 1;
  };
  return "nbOs=" + ToString(ArraySize(rig.boneNames)) + " os:" + bones;
}

// Reference value of the rig's first float track (attach_plug, 0 in the shipped rigs). The vanilla
// graph overrides the plug IK weight with this track, so raising it lets the IK test run without
// the workspot animation. Answers the values written, or why nothing was.
@addMethod(PlayerPuppet)
public final func NrvLinkProbeSetAttachPlug(value: Float) -> String {
  let text: String;
  let rig: ref<animRig>;
  let i: Int32 = 0;
  while i < ArraySize(this.nrvLinkProbeTokens) {
    if IsDefined(this.nrvLinkProbeTokens[i]) && this.nrvLinkProbeTokens[i].IsLoaded() {
      rig = this.nrvLinkProbeTokens[i].GetResource() as animRig;
      if IsDefined(rig) && ArraySize(rig.referenceTracks) > 0 {
        text += " rig" + ToString(i) + ":" + FloatToStringPrec(rig.referenceTracks[0], 2) + "->" + FloatToStringPrec(value, 2);
        rig.referenceTracks[0] = value;
      };
    };
    i += 1;
  };
  return StrLen(text) > 0 ? text : "aucun rig chargé";
}

// The two features the personal link graph reads: playerIK.point places gp_attach_plug_target,
// WorkspotIK switches the IK request on and turns the target.
@addMethod(PlayerPuppet)
public final func NrvLinkProbeDriveIk(target: ref<GameObject>, point: Vector4, rotation: Quaternion, enabled: Bool) {
  let ik: ref<animAnimFeature_IK>;
  let workspot: ref<AnimFeature_WorkspotIK>;
  if !IsDefined(target) {
    return;
  };
  ik = new animAnimFeature_IK();
  ik.point = point;
  ik.weight = 1.0;
  workspot = new AnimFeature_WorkspotIK();
  workspot.isInteractingWithDevice = enabled;
  workspot.rightHandRotation = rotation;
  AnimationControllerComponent.ApplyFeature(target, n"playerIK", ik);
  AnimationControllerComponent.ApplyFeature(target, n"WorkspotIK", workspot);
}

// Personal link sockets of the devices near the player, with the device state.
@addMethod(Device)
public final func NrvLinkProbeSocket() -> String {
  let options: array<CName>;
  let transform: WorldTransform;
  let ps: ref<ScriptableDeviceComponentPS>;
  let text: String;
  let i: Int32 = 0;
  let player = GetPlayer(this.GetGame()) as PlayerPuppet;
  if !IsDefined(this.m_IKslotComponent) || !IsDefined(player) {
    return "";
  };
  ps = this.GetDevicePS();
  ArrayPush(options, n"personalLinkSlotRight");
  ArrayPush(options, n"personalLinkSlot");
  ArrayPush(options, n"personalLinkSlotBottom");
  ArrayPush(options, n"leftSlot");
  text = NameToString(this.GetClassName()) + " ps=" + (IsDefined(ps) ? NameToString(ps.GetClassName()) : "nul");
  if IsDefined(ps) {
    text += " prise=" + (ps.HasPersonalLinkSlot() ? "oui" : "non") + " état=" + EnumValueToString("EPersonalLinkConnectionStatus",
      Cast<Int64>(EnumInt(ps.GetPersonalLinkStatus())));
  };
  while i < ArraySize(options) {
    if this.m_IKslotComponent.GetSlotTransform(options[i], transform) {
      text += " " + NameToString(options[i]) + " pos="
        + player.NrvLinkProbeVector(WorldPosition.ToVector4(WorldTransform.GetWorldPosition(transform)))
        + " rot=" + player.NrvLinkProbeQuat(WorldTransform.GetOrientation(transform));
    };
    i += 1;
  };
  return text;
}

@addMethod(PlayerPuppet)
public final func NrvLinkProbeSockets() -> array<String> {
  let lines: array<String>;
  let targeting = GameInstance.GetTargetingSystem(this.GetGame());
  let query = TSQ_ALL();
  let parts: array<TS_TargetPartInfo>;
  let examined: array<EntityID>;
  let component: wref<TargetingComponent>;
  let device: wref<Device>;
  let line: String;
  let i: Int32 = 0;
  if !IsDefined(targeting) {
    return lines;
  };
  query.maxDistance = 3.0;
  query.testedSet = TargetingSet.Complete;
  query.ignoreInstigator = true;
  query.includeSecondaryTargets = true;
  if !targeting.GetTargetParts(this, query, parts) {
    return lines;
  };
  while i < ArraySize(parts) {
    component = TS_TargetPartInfo.GetComponent(parts[i]);
    i += 1;
    // The game compiler has no continue: skip by nesting.
    device = null;
    if IsDefined(component) {
      device = component.GetEntity() as Device;
    };
    if IsDefined(device) && !ArrayContains(examined, device.GetEntityID()) {
      ArrayPush(examined, device.GetEntityID());
      line = device.NrvLinkProbeSocket();
      if StrLen(line) > 0 {
        ArrayPush(lines, line);
      };
    };
  };
  return lines;
}
