@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetList() -> wref<ListController> {
  return this.m_listController;
}

@addMethod(QuickhacksListGameController)
private final func NetrunnerVRGetRow(index: Int32) -> ref<QuickhackData> {
  let list: wref<ListController> = this.m_listController;
  let widget: wref<inkWidget>;
  let row: ref<ListItemController>;
  if !IsDefined(list) || index < 0 || index >= list.Size() {
    return null;
  };
  widget = list.GetItemAt(index);
  if !IsDefined(widget) {
    return null;
  };
  row = widget.GetController() as ListItemController;
  if !IsDefined(row) {
    return null;
  };
  return row.GetData() as QuickhackData;
}

@addMethod(QuickhacksListGameController)
private final func NetrunnerVRGetCurrentRow() -> ref<QuickhackData> {
  let list: wref<ListController> = this.m_listController;
  if IsDefined(list) {
    return this.NetrunnerVRGetRow(list.GetSelectedIndex());
  };
  return null;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetSelection(target: EntityID) -> Bool {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  return EntityID.IsDefined(target) && IsDefined(row) && !row.m_noQuickhackData
    && Equals(row.m_actionOwner, target);
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetOwner() -> EntityID {
  let empty: EntityID;
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) {
    return row.m_actionOwner;
  };
  return empty;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetTitle() -> String {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) {
    return GetLocalizedText(row.m_title);
  };
  return "";
}

// Highest {prefixN} placeholder in a localized string, plus one; 0 without any.
private func NetrunnerVRPlaceholderCount(text: String, prefix: String) -> Int32 {
  let count: Int32 = 0;
  let i: Int32 = 0;
  while i < 10 {
    if StrContains(text, "{" + prefix + IntToString(i) + "}") {
      count = i + 1;
    };
    i += 1;
  };
  return count;
}

private func NetrunnerVRNumber(value: Float) -> String {
  let whole: Int32 = RoundF(value);
  if AbsF(value - Cast<Float>(whole)) < 0.05 {
    return IntToString(whole);
  };
  return FloatToStringPrec(value, 1);
}

// The quickhack panel shows the raw localized text. Its {float_N} and {int_N} values live in the
// UI data of the hack's status effects, or of the program item's gameplay packages.
@addMethod(QuickhacksListGameController)
private final func NetrunnerVRFillDescription(row: ref<QuickhackData>, text: String) -> String {
  let neededFloats: Int32 = NetrunnerVRPlaceholderCount(text, "float_");
  let neededInts: Int32 = NetrunnerVRPlaceholderCount(text, "int_");
  let floats: array<Float>;
  let ints: array<Int32>;
  let found: Bool = neededFloats == 0 && neededInts == 0;
  let effect: wref<ObjectActionEffect_Record>;
  let status: wref<StatusEffect_Record>;
  let ui: wref<StatusEffectUIData_Record>;
  let item: wref<Item_Record>;
  let packages: array<wref<GameplayLogicPackage_Record>>;
  let attached: array<wref<GameplayLogicPackage_Record>>;
  let package: wref<GameplayLogicPackageUIData_Record>;
  let i: Int32 = 0;
  while !found && i < ArraySize(row.m_actionCompletionEffects) {
    effect = row.m_actionCompletionEffects[i];
    status = IsDefined(effect) ? effect.StatusEffect() : null;
    ui = IsDefined(status) ? status.UiData() : null;
    if IsDefined(ui) && ui.GetFloatValuesCount() >= neededFloats && ui.GetIntValuesCount() >= neededInts {
      floats = ui.FloatValues();
      ints = ui.IntValues();
      found = true;
    };
    i += 1;
  };
  if !found && ItemID.IsValid(row.m_itemID) {
    item = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(row.m_itemID));
    if IsDefined(item) {
      item.OnEquip(packages);
      item.OnAttach(attached);
      i = 0;
      while i < ArraySize(attached) {
        ArrayPush(packages, attached[i]);
        i += 1;
      };
      i = 0;
      while !found && i < ArraySize(packages) {
        package = IsDefined(packages[i]) ? packages[i].UIData() : null;
        if IsDefined(package) && package.GetFloatValuesCount() >= neededFloats && package.GetIntValuesCount() >= neededInts {
          floats = package.FloatValues();
          ints = package.IntValues();
          found = true;
        };
        i += 1;
      };
    };
  };
  i = 0;
  while i < neededFloats {
    text = StrReplaceAll(text, "{float_" + IntToString(i) + "}", i < ArraySize(floats) ? NetrunnerVRNumber(floats[i]) : "?");
    i += 1;
  };
  i = 0;
  while i < neededInts {
    text = StrReplaceAll(text, "{int_" + IntToString(i) + "}", i < ArraySize(ints) ? IntToString(ints[i]) : "?");
    i += 1;
  };
  return text;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetDescription() -> String {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) && IsStringValid(row.m_description) {
    return this.NetrunnerVRFillDescription(row, GetLocalizedText(row.m_description));
  };
  return "";
}

// Upload, duration, cooldown (seconds, 0 when absent) and tier of the selected hack.
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetTimings() -> array<Float> {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  let result: array<Float>;
  if IsDefined(row) {
    ArrayPush(result, row.m_uploadTime);
    ArrayPush(result, row.m_duration);
    ArrayPush(result, row.m_cooldown);
    ArrayPush(result, Cast<Float>(row.m_quality));
  };
  return result;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetCategory() -> String {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) && IsDefined(row.m_category) {
    return GetLocalizedText(row.m_category.LocalizedDescription());
  };
  return "";
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetRowCost(index: Int32) -> Int32 {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  if IsDefined(row) {
    return row.m_cost;
  };
  return 0;
}

// Cooldowns are effects on the player. QuickhackData.m_cooldown is the nominal duration.
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetRowCooldown(index: Int32) -> Float {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  let player: ref<GameObject> = this.GetPlayerControlledObject();
  let effects: array<ref<StatusEffect>>;
  let total: Float;
  if !IsDefined(player) || !IsDefined(row) || !TDBID.IsValid(row.m_cooldownTweak) {
    return 0.0;
  };
  GameInstance.GetStatusEffectSystem(player.GetGame())
    .GetAppliedEffectsWithID(player.GetEntityID(), row.m_cooldownTweak, effects);
  if ArraySize(effects) == 0 || !IsDefined(effects[0]) {
    return 0.0;
  };
  total = effects[0].GetTotalDuration();
  if total <= 0.0 {
    total = row.m_cooldown;
  };
  return total > 0.0 ? ClampF(effects[0].GetRemainingDuration() / total, 0.0, 1.0) : 0.0;
}

// The first entry is the active upload; subsequent entries follow the device queue's order.
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetQueue(target: EntityID) -> array<String> {
  let player: ref<GameObject> = this.GetPlayerControlledObject();
  let object: ref<GameObject>;
  let upload: ref<ScriptableDeviceAction>;
  let executor: wref<GameObject>;
  let queue: wref<DeviceActionQueue>;
  let currentRecord: ref<ObjectAction_Record>;
  let records: array<ref<ObjectAction_Record>>;
  let names: array<String>;
  let i: Int32;
  if !IsDefined(player) || !this.NetrunnerVRGetSelection(target) {
    return names;
  };
  object = GameInstance.FindEntityByID(player.GetGame(), target) as GameObject;
  if !IsDefined(object) {
    return names;
  };
  upload = object.GetCurrentlyUploadingAction();
  if !IsDefined(upload) || upload.m_isInactive || !upload.IsQuickHack() {
    return names;
  };
  executor = upload.GetExecutor();
  if !IsDefined(executor) || NotEquals(executor.GetEntityID(), player.GetEntityID()) {
    return names;
  };
  currentRecord = upload.GetObjectActionRecord();
  ArrayPush(records, currentRecord);
  queue = upload.GetDeviceActionQueue();
  if IsDefined(queue) {
    queue.GetAllQueuedActionObjectRecords(records);
  };
  while i < ArraySize(records) {
    let name: String;
    if IsDefined(records[i]) && IsDefined(records[i].ObjectActionUI()) {
      name = GetLocalizedText(LocKeyToString(records[i].ObjectActionUI().Caption()));
    } else {
      name = "";
    };
    ArrayPush(names, name);
    i += 1;
  };
  return names;
}

// The queue's stored capacity excludes the action currently uploading.
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetQueueInfo(target: EntityID) -> array<Float> {
  let player = this.GetPlayerControlledObject() as PlayerPuppet;
  let object: ref<GameObject>;
  let upload: ref<ScriptableDeviceAction>;
  let executor: wref<GameObject>;
  let queue: wref<DeviceActionQueue>;
  let pools: ref<StatPoolsSystem>;
  let stats: ref<StatsSystem>;
  let result: array<Float>;
  let used: Int32;
  let capacity: Int32 = 1;
  let progress: Float = -1.0;
  let id: StatsObjectID;
  if !IsDefined(player) || !this.NetrunnerVRGetSelection(target) {
    return result;
  };
  object = GameInstance.FindEntityByID(player.GetGame(), target) as GameObject;
  if !IsDefined(object) {
    return result;
  };
  stats = GameInstance.GetStatsSystem(player.GetGame());
  if IsDefined(stats) && QuickHackableQueueHelper.IsQueuePerkBought(player) {
    capacity += Max(0, Cast<Int32>(stats.GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.QuickHackQueueSize)));
  };
  upload = object.GetCurrentlyUploadingAction();
  if IsDefined(upload) {
    executor = upload.GetExecutor();
  };
  if IsDefined(executor) && Equals(executor.GetEntityID(), player.GetEntityID()) && !upload.m_isInactive && upload.IsQuickHack() {
    used = 1;
    queue = upload.GetDeviceActionQueue();
    if IsDefined(queue) {
      used += queue.GetQueueSize();
      if queue.GetMaxQueueSize() > 0 {
        capacity = 1 + queue.GetMaxQueueSize();
      };
    };
    pools = GameInstance.GetStatPoolsSystem(player.GetGame());
    id = Cast<StatsObjectID>(object.GetEntityID());
    if IsDefined(pools) && pools.HasActiveStatPool(id, gamedataStatPoolType.QuickHackUpload) {
      progress = ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.QuickHackUpload, true) / 100.0, 0.0, 1.0);
    };
  };
  ArrayPush(result, Cast<Float>(used));
  ArrayPush(result, Cast<Float>(capacity));
  ArrayPush(result, progress);
  return result;
}

// Active, seconds remaining, total seconds, health cost in hit points, recharge fraction (-1 if absent).
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetOverclock() -> array<Float> {
  let player = this.GetPlayerControlledObject() as PlayerPuppet;
  let row = this.NetrunnerVRGetCurrentRow();
  let active: Bool;
  let remaining: Float;
  let total: Float;
  let healthCost: Float;
  let recharge: Float = -1.0;
  let effects: array<ref<StatusEffect>>;
  let id: StatsObjectID;
  let pools: ref<StatPoolsSystem>;
  let result: array<Float>;
  if !IsDefined(player) {
    return result;
  };
  active = QuickHackableHelper.IsOverclockedStateActive(player);
  id = Cast<StatsObjectID>(player.GetEntityID());
  pools = GameInstance.GetStatPoolsSystem(player.GetGame());
  if active {
    GameInstance.GetStatusEffectSystem(player.GetGame()).GetAppliedEffectsWithID(player.GetEntityID(),
      QuickHackableHelper.GetOverclockedStateTweakDBID(), effects);
    if ArraySize(effects) > 0 && IsDefined(effects[0]) {
      total = effects[0].GetTotalDuration();
      remaining = effects[0].GetRemainingDuration();
    };
    if IsDefined(pools) && (total <= 0.0 || remaining < 0.0) {
      // A pool can govern the duration of an indefinite status effect.
      total = GameInstance.GetStatsSystem(player.GetGame()).GetStatValue(id, gamedataStatType.CyberdeckOverclockDuration);
      remaining = total * ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.CyberdeckOverclock, true) / 100.0, 0.0, 1.0);
    };
    if IsDefined(row) && !row.m_noQuickhackData && row.m_cost > 0 {
      QuickHackableHelper.CanPayWithHealthInOverclockedState(player, row.m_cost, healthCost);
    };
  } else if IsDefined(pools) && pools.HasActiveStatPool(id, gamedataStatPoolType.CyberdeckOverclock)
    && PlayerDevelopmentSystem.GetData(player).IsNewPerkBought(gamedataNewPerkType.Intelligence_Central_Milestone_3) == 3 {
    recharge = ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.CyberdeckOverclock, true) / 100.0, 0.0, 1.0);
  };
  ArrayPush(result, active ? 1.0 : 0.0);
  ArrayPush(result, MaxF(0.0, remaining));
  ArrayPush(result, MaxF(0.0, total));
  ArrayPush(result, MaxF(0.0, healthCost));
  ArrayPush(result, recharge);
  return result;
}

// Cost in native percentage points when the game shows a bump, actual trace fraction, starts-trace warning.
@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetTrace(target: EntityID) -> array<Float> {
  let player = this.GetPlayerControlledObject() as PlayerPuppet;
  let row = this.NetrunnerVRGetCurrentRow();
  let result: array<Float>;
  let pools: ref<StatPoolsSystem>;
  let id: StatsObjectID;
  let progress: Float = -1.0;
  if !IsDefined(player) || !this.NetrunnerVRGetSelection(target) || !IsDefined(row) {
    return result;
  };
  if player.IsBeingRevealed() {
    pools = GameInstance.GetStatPoolsSystem(player.GetGame());
    id = Cast<StatsObjectID>(player.GetEntityID());
    if IsDefined(pools) && pools.HasActiveStatPool(id, gamedataStatPoolType.QuickHackUpload) {
      progress = ClampF(pools.GetStatPoolValue(id, gamedataStatPoolType.QuickHackUpload, true) / 100.0, 0.0, 1.0);
    };
  };
  ArrayPush(result, row.m_showRevealInfo ? row.m_awarenessCost : 0.0);
  ArrayPush(result, progress);
  ArrayPush(result, row.m_willReveal ? 1.0 : 0.0);
  return result;
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRLanguage() -> CName {
  let userSettings: ref<UserSettings> = GameInstance.GetSettingsSystem(this.GetGame());
  let language: ref<ConfigVarListName>;
  if IsDefined(userSettings) {
    language = userSettings.GetVar(n"/language", n"OnScreen") as ConfigVarListName;
    if IsDefined(language) {
      return language.GetValue();
    };
  };
  return n"";
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRIsLocked() -> Bool {
  return this.m_isUILocked;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetActionRecord() -> TweakDBID {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  let empty: TweakDBID;
  if IsDefined(row) && IsDefined(row.m_action) {
    return row.m_action.GetObjectActionID();
  };
  return empty;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetActionName() -> CName {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) && IsDefined(row.m_action) {
    return row.m_action.GetActionID();
  };
  return n"None";
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetCost() -> Int32 {
  let row: ref<QuickhackData> = this.NetrunnerVRGetCurrentRow();
  if IsDefined(row) {
    return row.m_cost;
  };
  return 0;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetRam() -> Int32 {
  return this.m_lastFillCells;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetMaxRam() -> Int32 {
  return this.m_lastMaxCells;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetRowLabel(index: Int32) -> String {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  if IsDefined(row) {
    return GetLocalizedText(row.m_title);
  };
  return "";
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetRowIcon(index: Int32) -> TweakDBID {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  let empty: TweakDBID;
  if IsDefined(row) {
    return row.m_icon;
  };
  return empty;
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRIsRowReady(index: Int32) -> Bool {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  return IsDefined(row) && IsDefined(row.m_action) && !row.m_isLocked
    && Equals(row.m_actionState, EActionInactivityReson.Ready);
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRRowMatches(index: Int32, record: TweakDBID, action: CName) -> Bool {
  let row: ref<QuickhackData> = this.NetrunnerVRGetRow(index);
  return IsDefined(row) && IsDefined(row.m_action)
    && Equals(row.m_action.GetObjectActionID(), record) && Equals(row.m_action.GetActionID(), action);
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetReason() -> String {
  let row = this.NetrunnerVRGetCurrentRow();
  let reason: String;
  if !IsDefined(row) || row.m_noQuickhackData || (!row.m_isLocked && Equals(row.m_actionState, EActionInactivityReson.Ready)) {
    return "";
  };
  if IsStringValid(row.m_inactiveReason) {
    reason = GetLocalizedText(row.m_inactiveReason);
    if IsStringValid(reason) && NotEquals(reason, row.m_inactiveReason) {
      return reason;
    };
  };
  return GetLocalizedText(QuickhacksListGameController.EActionInactivityResonToLocalizationString(
    Equals(row.m_actionState, EActionInactivityReson.Ready) ? EActionInactivityReson.Locked : row.m_actionState));
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRGetApplyBlocker(target: EntityID, index: Int32, record: TweakDBID, action: CName) -> String {
  let player: ref<GameObject> = this.GetPlayerControlledObject();
  let selected: ref<QuickhackData> = this.m_selectedData;
  if !IsDefined(player) || !this.NetrunnerVRGetSelection(target) {
    return "joueur, cible ou ligne indisponible";
  };
  if this.m_listController.GetSelectedIndex() != index || NotEquals(this.NetrunnerVRGetActionRecord(), record)
    || NotEquals(this.NetrunnerVRGetActionName(), action) {
    return "quickhack sélectionné modifié";
  };
  let hud: ref<HUDManager> = player.GetHudManager();
  if !IsDefined(hud) || NotEquals(hud.GetCurrentTargetID(), target) {
    return "cible modifiée";
  };
  if this.m_isUILocked {
    return "panneau de quickhacks verrouillé";
  };
  if !this.NetrunnerVRIsRowReady(index) {
    let reason = this.NetrunnerVRGetReason();
    return IsStringValid(reason) ? reason : "quickhack indisponible";
  };
  if !IsDefined(selected) || !IsDefined(selected.m_action) || NotEquals(selected.m_actionOwner, target)
    || NotEquals(selected.m_action.GetObjectActionID(), record) || NotEquals(selected.m_action.GetActionID(), action) {
    return "commande native et ligne sélectionnée désynchronisées";
  };
  if selected.m_isLocked || NotEquals(selected.m_actionState, EActionInactivityReson.Ready) {
    return "quickhack indisponible · " + ToString(selected.m_actionState);
  };
  return "";
}

@addMethod(QuickhacksListGameController)
public final func NetrunnerVRApply(target: EntityID, index: Int32, record: TweakDBID, action: CName) -> Bool {
  if NotEquals(this.NetrunnerVRGetApplyBlocker(target, index, record, action), "") {
    return false;
  };
  return this.ApplyQuickHack(false);
}

// Listen while the native list is being rebuilt or absent from the HUD. The port can emit either
// the discrete directions on a full stick deflection. Some UI contexts only deliver the release.
public class NetrunnerVRRadialStickInput extends IScriptable {
  private let pending: array<Int32>;
  private let pressed: Int32;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name: CName = ListenerAction.GetName(action);
    let kind = ListenerAction.GetType(action);
    let delta: Int32 = Equals(name, n"UI_MoveUp") ? -1 : (Equals(name, n"UI_MoveDown") ? 1 : 0);
    let send: Bool;
    if delta != 0 {
      if Equals(kind, gameinputActionType.BUTTON_PRESSED) {
        this.pressed = delta;
        send = true;
      } else if Equals(kind, gameinputActionType.BUTTON_RELEASED) {
        send = this.pressed != delta;
        if this.pressed == delta {
          this.pressed = 0;
        };
      };
    };
    if send && ArraySize(this.pending) < 4 {
      ArrayPush(this.pending, delta);
    };
    return false;
  }

  public final func Drain() -> array<Int32> {
    let result: array<Int32> = this.pending;
    ArrayClear(this.pending);
    return result;
  }
}

@addField(PlayerPuppet) private let nrvRadialStick: ref<NetrunnerVRRadialStickInput>;

@addMethod(PlayerPuppet)
public final func NetrunnerVRListenRadialStick(enabled: Bool) -> Void {
  if enabled && !IsDefined(this.nrvRadialStick) {
    this.nrvRadialStick = new NetrunnerVRRadialStickInput();
    this.RegisterInputListener(this.nrvRadialStick, n"UI_MoveUp");
    this.RegisterInputListener(this.nrvRadialStick, n"UI_MoveDown");
  } else if !enabled && IsDefined(this.nrvRadialStick) {
    this.UnregisterInputListener(this.nrvRadialStick, n"UI_MoveUp");
    this.UnregisterInputListener(this.nrvRadialStick, n"UI_MoveDown");
    this.nrvRadialStick = null;
  };
}

@addMethod(PlayerPuppet)
public final func NetrunnerVRReadRadialStick() -> array<Int32> {
  let empty: array<Int32>;
  return IsDefined(this.nrvRadialStick) ? this.nrvRadialStick.Drain() : empty;
}
