// The takeover system owns the camera and its controls. Netrunner only selects view-blocking meshes.
@addMethod(PlayerPuppet)
public final func NetrunnerVRControlledOptics() -> wref<SensorDevice> {
  let state: ref<IBlackboard> = this.GetPlayerStateMachineBlackboard();
  let takeover: ref<TakeOverControlSystem>;
  let device: wref<GameObject>;
  if !IsDefined(state) || !state.GetBool(GetAllBlackboardDefs().PlayerStateMachine.IsControllingDevice) {
    return null;
  };
  takeover = this.GetTakeOverControlSystem();
  if !IsDefined(takeover) {
    return null;
  };
  device = takeover.GetControlledObject();
  if IsDefined(device as SurveillanceCamera) || IsDefined(device as SecurityTurret) {
    return device as SensorDevice;
  };
  return null;
}

@addMethod(SensorDevice)
public final func NetrunnerVRDeviceViewMeshes() -> array<wref<IVisualComponent>> {
  let meshes: array<wref<IVisualComponent>>;
  let turret: ref<SecurityTurret> = this as SecurityTurret;
  let mounted: wref<ItemObject>;
  this.NetrunnerVRCollectDeviceViewMeshes(this, meshes);
  if IsDefined(turret) {
    mounted = GameInstance.GetTransactionSystem(this.GetGame())
      .GetItemInSlot(this, t"AttachmentSlots.WeaponRight");
    if IsDefined(mounted) {
      this.NetrunnerVRCollectDeviceViewMeshes(mounted, meshes);
    };
  };
  return meshes;
}

@addMethod(SensorDevice)
private final func NetrunnerVRCollectDeviceViewMeshes(entity: ref<Entity>, out meshes: array<wref<IVisualComponent>>) {
  let components: array<ref<IComponent>> = entity.GetComponents();
  let component: ref<IComponent>;
  let index: Int32 = 0;
  while index < ArraySize(components) {
    component = components[index];
    if (IsDefined(component as MeshComponent) || IsDefined(component as entSkinnedMeshComponent))
      && component.IsEnabled()
      && (entity != this || !ArrayContains(this.m_elementsToHideOnTCS, component.GetName())) {
      ArrayPush(meshes, component as IVisualComponent);
    };
    index += 1;
  };
}
