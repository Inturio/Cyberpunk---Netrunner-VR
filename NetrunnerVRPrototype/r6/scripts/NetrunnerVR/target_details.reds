// Target dossier for the VR scanner card.
//
// The game's own CompileScannerChunks fills UI_ScannerModules with everything the vanilla scanner
// panel shows (name, affiliation, NCPD bounty, abilities, resistances...). The companion asks it for
// the target the player picked, reads the chunks back the same frame and flattens them into lines
// "kind|value|...". The vanilla panel itself stays muted on the Lua side.

@addField(PlayerPuppet) private let nrvDossierIcons: array<TweakDBID>;
@addField(PlayerPuppet) private let nrvDossierCompiled: EntityID;

private func NetrunnerVRScannerLabel(value: String) -> String {
  let localized: String;
  if StrLen(value) == 0 || Equals(value, "None") || StrContains(value, "{TEXT_") {
    return "";
  };
  localized = GetLocalizedText(value);
  if StrContains(localized, "{TEXT_") {
    return "";
  };
  if StrLen(localized) > 0 && NotEquals(localized, "None") {
    return localized;
  };
  return value;
}

private func NetrunnerVRField(value: String) -> String {
  return StrReplaceAll(StrReplaceAll(value, "|", "/"), "\n", " ");
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRTargetDetailsScanned(target: EntityID) -> Bool {
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let scanner: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGame()).Get(defs.UI_Scanner);
  return EntityID.IsDefined(target) && IsDefined(scanner)
    && Equals(scanner.GetEntityID(defs.UI_Scanner.ScannedObject), target);
}

// What the native scanner itself has under its (offset) ray: the dossier's last fallback.
@addMethod(PlayerPuppet)
public final func NetrunnerVRScannedObject() -> EntityID {
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let scanner: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGame()).Get(defs.UI_Scanner);
  let empty: EntityID;
  if !IsDefined(scanner) {
    return empty;
  };
  return scanner.GetEntityID(defs.UI_Scanner.ScannedObject);
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRDossierIcon(index: Int32) -> TweakDBID {
  let empty: TweakDBID;
  if index >= 0 && index < ArraySize(this.nrvDossierIcons) {
    return this.nrvDossierIcons[index];
  };
  return empty;
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRDossierIconIndex(id: TweakDBID) -> Int32 {
  ArrayPush(this.nrvDossierIcons, id);
  return ArraySize(this.nrvDossierIcons) - 1;
}

// The vanilla name chunk of an archetyped NPC is "{TEXT_PRIMARY}{TEXT_SECONDARY}" with text params
// that script cannot read back. Rebuild both lines from the character record as CompileScannerChunks does.
@addMethod(PlayerPuppet)
private final func NetrunnerVRPuppetNames(puppet: ref<ScriptedPuppet>, out primary: String, out secondary: String) -> Void {
  let record: ref<Character_Record> = TweakDBInterface.GetCharacterRecord(puppet.GetRecordID());
  let archetype: CName;
  if !IsDefined(record) {
    primary = NetrunnerVRScannerLabel(puppet.GetDisplayName());
    return;
  };
  if puppet.IsCharacterCivilian() && IsNameValid(record.DisplayName()) {
    primary = GetLocalizedText(LocKeyToString(record.DisplayName()));
  } else if IsNameValid(record.FullDisplayName()) {
    primary = GetLocalizedText(LocKeyToString(record.FullDisplayName()));
  } else if IsNameValid(record.DisplayName()) {
    primary = GetLocalizedText(LocKeyToString(record.DisplayName()));
  } else {
    primary = NetrunnerVRScannerLabel(puppet.GetDisplayName());
  };
  if IsDefined(record.ArchetypeData()) && IsDefined(record.ArchetypeData().Type()) && !record.SkipDisplayArchetype() {
    archetype = record.ArchetypeData().Type().LocalizedName();
    if NotEquals(archetype, n"None") {
      secondary = GetLocalizedText(NameToString(archetype));
    };
  };
  if Equals(primary, secondary) {
    secondary = "";
  };
  if StrContains(primary, "{TEXT_") || StrContains(primary, "LocKey#") {
    primary = "";
  };
}

@addMethod(PlayerPuppet)
private final func NetrunnerVRResistKind(stat: gamedataStatType) -> String {
  switch stat {
    case gamedataStatType.PhysicalResistance: return "physical";
    case gamedataStatType.ThermalResistance: return "thermal";
    case gamedataStatType.ElectricResistance: return "electric";
    case gamedataStatType.ChemicalResistance: return "chemical";
    case gamedataStatType.HackingResistance: return "hacking";
  };
  return "";
}

// CompileScannerChunks only writes the chunks its object type and preset show. Empty every chunk
// the dossier reads first, so nothing from the previous target can leak into this one.
@addMethod(PlayerPuppet)
private final func NetrunnerVRClearDossierChunks(modules: ref<IBlackboard>) -> Void {
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let empty: Variant;
  modules.SetVariant(defs.UI_ScannerModules.ScannerName, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerFaction, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerRarity, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerBountySystem, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerWeaponBasic, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerAbilities, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerResistances, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVulnerabilities, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerDescription, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerDeviceStatus, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleName, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleManufacturer, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleProductionYears, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleMass, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleInfo, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleHorsepower, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleState, empty);
  modules.SetVariant(defs.UI_ScannerModules.ScannerVehicleDriveLayout, empty);
}

// Vehicle scans use their own chunks: name, maker, years, power, mass, drive, state and info.
@addMethod(PlayerPuppet)
private final func NetrunnerVRVehicleDossier(modules: ref<IBlackboard>, out result: array<String>) -> String {
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let name: ref<ScannerVehicleName> = FromVariant<ref<ScannerVehicleName>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleName));
  let maker: ref<ScannerVehicleManufacturer> = FromVariant<ref<ScannerVehicleManufacturer>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleManufacturer));
  let years: ref<ScannerVehicleProdYears> = FromVariant<ref<ScannerVehicleProdYears>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleProductionYears));
  let mass: ref<ScannerVehicleMass> = FromVariant<ref<ScannerVehicleMass>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleMass));
  let power: ref<ScannerVehicleHorsepower> = FromVariant<ref<ScannerVehicleHorsepower>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleHorsepower));
  let drive: ref<ScannerVehicleDriveLayout> = FromVariant<ref<ScannerVehicleDriveLayout>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleDriveLayout));
  let state: ref<ScannerVehicleState> = FromVariant<ref<ScannerVehicleState>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleState));
  let info: ref<ScannerVehicleInfo> = FromVariant<ref<ScannerVehicleInfo>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVehicleInfo));
  let text: String;
  let display: String;
  if IsDefined(name) {
    display = NetrunnerVRScannerLabel(name.GetDisplayName());
  };
  if IsDefined(maker) && StrLen(maker.GetVehicleManufacturer()) > 0 {
    ArrayPush(result, "maker|" + NetrunnerVRField(maker.GetVehicleManufacturer()) + "|"
      + IntToString(this.NetrunnerVRDossierIconIndex(TDBID.Create("UIIcon." + maker.GetVehicleManufacturer()))));
  };
  if IsDefined(years) && StrLen(years.GetProdYears()) > 0 {
    ArrayPush(result, "years|" + NetrunnerVRField(NetrunnerVRScannerLabel(years.GetProdYears())));
  };
  if IsDefined(power) && power.GetHorsepower() > 0 {
    ArrayPush(result, "power|" + IntToString(power.GetHorsepower()));
  };
  if IsDefined(mass) && mass.GetMass() > 0 {
    ArrayPush(result, "mass|" + IntToString(mass.GetMass()));
  };
  if IsDefined(drive) {
    text = NetrunnerVRScannerLabel(drive.GetDriveLayout());
    if StrLen(text) > 0 {
      ArrayPush(result, "drive|" + NetrunnerVRField(text));
    };
  };
  if IsDefined(state) {
    text = NetrunnerVRScannerLabel(state.GetVehicleState());
    if StrLen(text) > 0 {
      ArrayPush(result, "status|" + NetrunnerVRField(text));
    };
  };
  if IsDefined(info) {
    text = NetrunnerVRScannerLabel(info.GetVehicleInfo());
    if StrLen(text) > 0 {
      ArrayPush(result, "desc|" + NetrunnerVRField(text));
    };
  };
  return display;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRTargetDossier(target: EntityID, compile: Bool) -> array<String> {
  let result: array<String>;
  let game: GameInstance = this.GetGame();
  let object: ref<GameObject> = GameInstance.FindEntityByID(game, target) as GameObject;
  let puppet: ref<ScriptedPuppet> = object as ScriptedPuppet;
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let modules: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game).Get(defs.UI_ScannerModules);
  let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(game);
  let id: StatsObjectID;
  let nameChunk: ref<ScannerName>;
  let factionChunk: ref<ScannerFaction>;
  let rarityChunk: ref<ScannerRarity>;
  let bountyChunk: ref<ScannerBountySystem>;
  let weaponChunk: ref<ScannerWeaponBasic>;
  let abilitiesChunk: ref<ScannerAbilities>;
  let resistChunk: ref<ScannerResistances>;
  let vulnerabilityChunk: ref<ScannerVulnerabilities>;
  let descriptionChunk: ref<ScannerDescription>;
  let statusChunk: ref<ScannerDeviceStatus>;
  let bounty: BountyUI;
  let abilities: array<wref<GameplayAbility_Record>>;
  let resists: array<ScannerStatDetails>;
  let vulnerabilities: array<Vulnerability>;
  let customDescriptions: array<String>;
  let icon: TweakDBID;
  let primary: String;
  let secondary: String;
  let text: String;
  let kind: String;
  let current: Float;
  let maximum: Float;
  let value: Int32;
  let i: Int32;
  if !IsDefined(object) || Equals(target, this.GetEntityID()) || !IsDefined(modules) {
    return result;
  };
  if compile {
    this.NetrunnerVRClearDossierChunks(modules);
    object.CompileScannerChunks();
    this.nrvDossierCompiled = target;
  };
  ArrayClear(this.nrvDossierIcons);
  id = Cast<StatsObjectID>(target);
  if IsDefined(object as VehicleObject) {
    primary = this.NetrunnerVRVehicleDossier(modules, result);
  };

  if IsDefined(puppet) {
    ArrayPush(result, "type|npc");
  } else if IsDefined(object as VehicleObject) {
    ArrayPush(result, "type|vehicle");
  } else if IsDefined(object as Device) {
    ArrayPush(result, "type|device");
  } else {
    ArrayPush(result, "type|other");
  };

  nameChunk = FromVariant<ref<ScannerName>>(modules.GetVariant(defs.UI_ScannerModules.ScannerName));
  if IsDefined(puppet) && (!IsDefined(nameChunk) || nameChunk.HasArchetype()) {
    this.NetrunnerVRPuppetNames(puppet, primary, secondary);
  } else if IsDefined(nameChunk) && StrLen(primary) == 0 {
    primary = NetrunnerVRScannerLabel(nameChunk.GetDisplayName());
  };
  if StrLen(primary) == 0 {
    primary = NetrunnerVRScannerLabel(object.GetDisplayName());
  };
  if StrLen(primary) > 0 {
    ArrayPush(result, "name|" + NetrunnerVRField(primary));
  };
  if StrLen(secondary) > 0 {
    ArrayPush(result, "role|" + NetrunnerVRField(secondary));
  };

  factionChunk = FromVariant<ref<ScannerFaction>>(modules.GetVariant(defs.UI_ScannerModules.ScannerFaction));
  if IsDefined(factionChunk) {
    text = NetrunnerVRScannerLabel(factionChunk.GetFaction());
    if StrLen(text) > 0 {
      ArrayPush(result, "faction|" + NetrunnerVRField(text));
    };
  };

  if IsDefined(puppet) {
    rarityChunk = FromVariant<ref<ScannerRarity>>(modules.GetVariant(defs.UI_ScannerModules.ScannerRarity));
    if IsDefined(rarityChunk) {
      ArrayPush(result, "rarity|" + ToString(rarityChunk.GetRarity()) + "|" + (rarityChunk.IsCivilian() ? "1" : "0"));
    };
    switch RPGManager.CalculatePowerDifferential(object) {
      case gameEPowerDifferential.TRASH: value = 1; break;
      case gameEPowerDifferential.EASY: value = 2; break;
      case gameEPowerDifferential.NORMAL: value = 3; break;
      case gameEPowerDifferential.HARD: value = 4; break;
      case gameEPowerDifferential.IMPOSSIBLE: value = 5; break;
      default: value = 0;
    };
    if value > 0 {
      ArrayPush(result, "threat|" + IntToString(value));
    };
    if !puppet.IsDead() && IsDefined(puppet.GetAttitudeAgent()) && IsDefined(this.GetAttitudeAgent()) {
      switch GameObject.GetAttitudeTowards(puppet, this) {
        case EAIAttitude.AIA_Friendly: ArrayPush(result, "attitude|friendly"); break;
        case EAIAttitude.AIA_Neutral: ArrayPush(result, "attitude|neutral"); break;
        case EAIAttitude.AIA_Hostile: ArrayPush(result, "attitude|hostile"); break;
      };
    };
    if IsDefined(pools) {
      maximum = pools.GetStatPoolMaxPointValue(id, gamedataStatPoolType.Health);
      if maximum > 0.0 {
        current = ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.Health, false), 0.0, maximum);
        ArrayPush(result, "health|" + IntToString(RoundF(current)) + "|" + IntToString(RoundF(maximum)));
      };
    };
  };

  bountyChunk = FromVariant<ref<ScannerBountySystem>>(modules.GetVariant(defs.UI_ScannerModules.ScannerBountySystem));
  if IsDefined(puppet) && IsDefined(bountyChunk) {
    bounty = bountyChunk.GetBounty();
    if bounty.moneyReward > 0 || bounty.streetCredReward > 0 || ArraySize(bounty.transgressions) > 0 {
      ArrayPush(result, "bounty|" + NetrunnerVRField(NetrunnerVRScannerLabel(bounty.issuedBy)) + "|"
        + IntToString(bounty.moneyReward) + "|" + IntToString(bounty.streetCredReward) + "|"
        + IntToString(bounty.level) + "|" + (bounty.hasAccess ? "1" : "0"));
      i = 0;
      while i < ArraySize(bounty.transgressions) {
        text = NetrunnerVRScannerLabel(bounty.transgressions[i]);
        if StrLen(text) > 0 {
          ArrayPush(result, "crime|" + NetrunnerVRField(text));
        };
        i += 1;
      };
    };
  };

  weaponChunk = FromVariant<ref<ScannerWeaponBasic>>(modules.GetVariant(defs.UI_ScannerModules.ScannerWeaponBasic));
  if IsDefined(puppet) && IsDefined(weaponChunk) && NotEquals(weaponChunk.GetWeapon(), n"None") {
    text = NetrunnerVRScannerLabel(NameToString(weaponChunk.GetWeapon()));
    if StrLen(text) > 0 {
      ArrayPush(result, "weapon|" + NetrunnerVRField(text));
    };
  };

  abilitiesChunk = FromVariant<ref<ScannerAbilities>>(modules.GetVariant(defs.UI_ScannerModules.ScannerAbilities));
  if IsDefined(puppet) && IsDefined(abilitiesChunk) {
    abilities = abilitiesChunk.GetAbilities();
    i = 0;
    while i < ArraySize(abilities) {
      if IsDefined(abilities[i]) && abilities[i].ShowInCodex() {
        text = GetLocalizedText(NameToString(abilities[i].Loc_key_name()));
        icon = TDBID.Create("UIIcon.");
        TDBID.Append(icon, abilities[i].GetID());
        if StrLen(text) > 0 {
          ArrayPush(result, "ability|" + NetrunnerVRField(text) + "|" + IntToString(this.NetrunnerVRDossierIconIndex(icon)));
        };
      };
      i += 1;
    };
  };

  resistChunk = FromVariant<ref<ScannerResistances>>(modules.GetVariant(defs.UI_ScannerModules.ScannerResistances));
  if IsDefined(puppet) && IsDefined(resistChunk) {
    resists = resistChunk.GetResistances();
    i = 0;
    while i < ArraySize(resists) {
      kind = this.NetrunnerVRResistKind(resists[i].statType);
      value = RoundMath(resists[i].value);
      if StrLen(kind) > 0 && value != 0 {
        ArrayPush(result, "resist|" + kind + "|" + IntToString(value));
      };
      i += 1;
    };
  };

  if !IsDefined(puppet) {
    statusChunk = FromVariant<ref<ScannerDeviceStatus>>(modules.GetVariant(defs.UI_ScannerModules.ScannerDeviceStatus));
    if IsDefined(statusChunk) {
      text = NetrunnerVRScannerLabel(statusChunk.GetDeviceStatus());
      if StrLen(text) > 0 {
        ArrayPush(result, "status|" + NetrunnerVRField(text));
      };
    };
    vulnerabilityChunk = FromVariant<ref<ScannerVulnerabilities>>(modules.GetVariant(defs.UI_ScannerModules.ScannerVulnerabilities));
    if IsDefined(vulnerabilityChunk) {
      vulnerabilities = vulnerabilityChunk.GetVulnerabilities();
      i = 0;
      while i < ArraySize(vulnerabilities) {
        text = GetLocalizedText(NameToString(vulnerabilities[i].vulnerabilityName));
        if StrLen(text) > 0 {
          ArrayPush(result, "vuln|" + NetrunnerVRField(text) + "|"
            + IntToString(this.NetrunnerVRDossierIconIndex(vulnerabilities[i].icon)) + "|"
            + (vulnerabilities[i].isActive ? "1" : "0"));
        };
        i += 1;
      };
    };
  };

  descriptionChunk = FromVariant<ref<ScannerDescription>>(modules.GetVariant(defs.UI_ScannerModules.ScannerDescription));
  if IsDefined(descriptionChunk) {
    text = NetrunnerVRScannerLabel(descriptionChunk.GetDefaultDescription());
    if StrLen(text) > 0 {
      ArrayPush(result, "desc|" + NetrunnerVRField(text));
    };
    customDescriptions = descriptionChunk.GetCustomDescriptions();
    i = 0;
    while i < ArraySize(customDescriptions) {
      text = NetrunnerVRScannerLabel(customDescriptions[i]);
      if StrLen(text) > 0 {
        ArrayPush(result, "desc|" + NetrunnerVRField(text));
      };
      i += 1;
    };
  };
  return result;
}

// Health and attitude change during a fight; read them without recompiling the chunks.
@addMethod(PlayerPuppet)
public final func NetrunnerVRTargetVitals(target: EntityID) -> array<String> {
  let result: array<String>;
  let puppet: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGame(), target) as ScriptedPuppet;
  let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(this.GetGame());
  let id: StatsObjectID = Cast<StatsObjectID>(target);
  let current: Float;
  let maximum: Float;
  if !IsDefined(puppet) || Equals(target, this.GetEntityID()) {
    return result;
  };
  if !puppet.IsDead() && IsDefined(puppet.GetAttitudeAgent()) && IsDefined(this.GetAttitudeAgent()) {
    switch GameObject.GetAttitudeTowards(puppet, this) {
      case EAIAttitude.AIA_Friendly: ArrayPush(result, "attitude|friendly"); break;
      case EAIAttitude.AIA_Neutral: ArrayPush(result, "attitude|neutral"); break;
      case EAIAttitude.AIA_Hostile: ArrayPush(result, "attitude|hostile"); break;
    };
  };
  if IsDefined(pools) {
    maximum = pools.GetStatPoolMaxPointValue(id, gamedataStatPoolType.Health);
    if maximum > 0.0 {
      current = ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.Health, false), 0.0, maximum);
      ArrayPush(result, "health|" + IntToString(RoundF(current)) + "|" + IntToString(RoundF(maximum)));
    };
  };
  return result;
}

// Gives the native scanned object its own chunks back after the companion compiled another target.
@addMethod(PlayerPuppet)
public final func NetrunnerVRRestoreScannerChunks() -> Void {
  let defs: ref<AllBlackboardDefinitions> = GetAllBlackboardDefs();
  let scanner: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGame()).Get(defs.UI_Scanner);
  let scanned: EntityID;
  let object: ref<GameObject>;
  let empty: EntityID;
  if !EntityID.IsDefined(this.nrvDossierCompiled) || !IsDefined(scanner) {
    return;
  };
  scanned = scanner.GetEntityID(defs.UI_Scanner.ScannedObject);
  if EntityID.IsDefined(scanned) && NotEquals(scanned, this.nrvDossierCompiled) {
    object = GameInstance.FindEntityByID(this.GetGame(), scanned) as GameObject;
    if IsDefined(object) {
      object.CompileScannerChunks();
    };
  };
  this.nrvDossierCompiled = empty;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRTargetDetailsAnchor(target: EntityID) -> Vector4 {
  let object: ref<GameObject> = GameInstance.FindEntityByID(this.GetGame(), target) as GameObject;
  let position: Vector4;
  if !IsDefined(object) || Equals(object.GetEntityID(), this.GetEntityID()) {
    return position;
  };
  position = object.GetWorldPosition();
  position.Z += IsDefined(object as ScriptedPuppet) ? 1.45 : 0.45;
  position.W = 1.0;
  return position;
}
