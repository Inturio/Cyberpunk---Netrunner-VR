local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local poseValid = false
local controlled
function IsDefined(object) return type(object) == "table" and not object.detached end
function VRViewWorldPos() return { w = poseValid and 1 or 0 } end
spdlog = { info = function() end }

local function mesh()
    return {
        calls = 0,
        enabled = true,
        toggles = 0,
        TemporaryHide = function(self, hidden)
            self.hidden = hidden
            self.calls = self.calls + 1
        end,
        Toggle = function(self, enabled)
            self.enabled = enabled
            self.toggles = self.toggles + 1
        end,
        IsEnabled = function(self) return self.enabled end,
    }
end

local function device(id, meshes, isTurret)
    return {
        GetEntityID = function() return { hash = id } end,
        IsTurret = function() return isTurret == true end,
        NetrunnerVRDeviceViewMeshes = function() return meshes end,
    }
end

local player = { NetrunnerVRControlledOptics = function() return controlled end }
Game = { GetPlayer = function() return player end }
local panel, housing, attachedMesh = mesh(), mesh(), mesh()
local cameraMeshes = { housing }
local camera = device(1, cameraMeshes)
local inactiveMesh = mesh()
inactiveMesh.enabled = false
local turret = device(2, { attachedMesh, inactiveMesh }, true)
local DeviceView = require("device_view")

controlled = camera
DeviceView.update(0)
assert(housing.calls == 0, "inactive VR pose leaves the device unchanged")
poseValid = true
DeviceView.update(0)
assert(housing.hidden and housing.calls == 1 and panel.calls == 0, "only listed render components are masked")
cameraMeshes[2] = panel
DeviceView.update(0.1)
assert(panel.calls == 0, "component discovery is throttled")
DeviceView.update(0.2)
assert(panel.hidden and housing.calls == 1, "late loads are hidden without taking the same mask twice")

controlled = turret
poseValid = false
DeviceView.update(0)
assert(not housing.hidden and not panel.hidden, "switching restores the previous camera")
assert(not attachedMesh.enabled and attachedMesh.calls == 0, "turret render components use Toggle")
DeviceView.update(0.3)
assert(not attachedMesh.enabled and attachedMesh.toggles == 1, "turret masking persists when VR Port invalidates the player view pose")
attachedMesh.enabled = true
DeviceView.update(0.3)
assert(not attachedMesh.enabled and attachedMesh.toggles == 2, "components re-enabled by the game are masked again")
controlled = nil
DeviceView.update(0)
assert(attachedMesh.enabled and attachedMesh.toggles == 3, "releasing control restores the turret")
assert(not inactiveMesh.enabled and inactiveMesh.toggles == 0, "an independently disabled mesh is untouched")

controlled = camera
poseValid = true
DeviceView.update(0)
poseValid = false
DeviceView.update(0)
assert(not housing.hidden, "loss of the VR view restores the model")
poseValid = true
DeviceView.update(0)
panel.detached = true
DeviceView.clear()
local released = housing.calls
DeviceView.clear()
assert(not housing.hidden and housing.calls == released, "shutdown tolerates detached components and repeated clearing")
print("OK - remote device mask follows takeover, late loads, track loss and shutdown")
