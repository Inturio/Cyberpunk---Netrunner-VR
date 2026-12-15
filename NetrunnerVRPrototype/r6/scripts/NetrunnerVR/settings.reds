// In-game options through Mod Settings (Settings > Mods > Netrunner VR), read live by init.lua.
// Without Mod Settings none of this is compiled, PlayerPuppet.NetrunnerVRModSettings does not exist and
// init.lua keeps the values of settings.lua.

@if(ModuleExists("ModSettingsModule"))
public enum NetrunnerVRWheelAnchor {
  Floating = 0,
  Wrist = 1
}

@if(ModuleExists("ModSettingsModule"))
public enum NetrunnerVRWheelSize {
  Small = 0,
  Medium = 1,
  Large = 2
}

@if(ModuleExists("ModSettingsModule"))
public enum NetrunnerVRWheelHeight {
  High = 0,
  Middle = 1,
  Low = 2
}

@if(ModuleExists("ModSettingsModule"))
public class NetrunnerVRSettings extends ScriptableService {
  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Wheel")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "30")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-Opening")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-OpeningDescription")
  @runtimeProperty("ModSettings.displayValues.Floating", "NetrunnerVR-Settings-Chest")
  @runtimeProperty("ModSettings.displayValues.Wrist", "NetrunnerVR-Settings-Anywhere")
  public let wheelAnchor: NetrunnerVRWheelAnchor = NetrunnerVRWheelAnchor.Floating;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Wheel")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "40")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-Size")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-SizeDescription")
  @runtimeProperty("ModSettings.displayValues.Small", "NetrunnerVR-Settings-Small")
  @runtimeProperty("ModSettings.displayValues.Medium", "NetrunnerVR-Settings-Medium")
  @runtimeProperty("ModSettings.displayValues.Large", "NetrunnerVR-Settings-Large")
  public let wheelSize: NetrunnerVRWheelSize = NetrunnerVRWheelSize.Medium;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Targeting")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-SwitchTargets")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-SwitchTargetsDescription")
  public let stickCycleTargets: Bool = true;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Targeting")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.order", "20")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-EyeTracking")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-EyeTrackingDescription")
  public let eyeTracking: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Wheel")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "5")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-ClassicCompact")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-ClassicCompactDescription")
  public let classicCompact: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Wheel")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-PermanentWheel")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-PermanentWheelDescription")
  public let permanentWheel: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Wheel")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "20")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-WheelHeight")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-WheelHeightDescription")
  @runtimeProperty("ModSettings.displayValues.High", "NetrunnerVR-Settings-WheelHigh")
  @runtimeProperty("ModSettings.displayValues.Middle", "NetrunnerVR-Settings-WheelMiddle")
  @runtimeProperty("ModSettings.displayValues.Low", "NetrunnerVR-Settings-WheelLow")
  public let permanentWheelHeight: NetrunnerVRWheelHeight = NetrunnerVRWheelHeight.Middle;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-Breach")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-FreezeWorld")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-FreezeWorldDescription")
  public let freezeWorld: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netrunner VR")
  @runtimeProperty("ModSettings.category", "NetrunnerVR-Settings-PersonalLink")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "NetrunnerVR-Settings-PersonalLinkHandoff")
  @runtimeProperty("ModSettings.description", "NetrunnerVR-Settings-PersonalLinkHandoffDescription")
  public let personalLinkHandoff: Bool = false;

  private cb func OnInitialize() {
    ModSettings.RegisterListenerToClass(this);
    ModSettings.RegisterListenerToModifications(this);
  }

  private cb func OnUninitialize() {
    ModSettings.UnregisterListenerToModifications(this);
    ModSettings.UnregisterListenerToClass(this);
  }

  public cb func OnModSettingsChange() -> Void {}

  // Keep the slots of the retired radial, Smart Weapons, and cable takedown toggles for earlier Lua builds.
  public final func Values() -> array<Int32> {
    let values: array<Int32>;
    ArrayPush(values, 1);
    ArrayPush(values, EnumInt(this.wheelAnchor));
    ArrayPush(values, EnumInt(this.wheelSize));
    ArrayPush(values, this.stickCycleTargets ? 1 : 0);
    ArrayPush(values, 0);
    ArrayPush(values, this.permanentWheel ? 1 : 0);
    ArrayPush(values, this.freezeWorld ? 1 : 0);
    ArrayPush(values, EnumInt(this.permanentWheelHeight));
    ArrayPush(values, 0);
    ArrayPush(values, this.personalLinkHandoff ? 1 : 0);
    ArrayPush(values, this.eyeTracking ? 1 : 0);
    ArrayPush(values, this.classicCompact ? 1 : 0);
    return values;
  }
}

@if(ModuleExists("ModSettingsModule"))
@addMethod(PlayerPuppet)
public final func NetrunnerVRModSettings() -> array<Int32> {
  let service: ref<NetrunnerVRSettings> = GameInstance.GetScriptableServiceContainer()
    .GetService(n"NetrunnerVRSettings") as NetrunnerVRSettings;
  let empty: array<Int32>;
  if !IsDefined(service) {
    return empty;
  };
  return service.Values();
}
