local Native = require("vr_api")
local live = require("theme").live

local DeviceView = {}
local activeId, refreshIn, isTurret
local hidden = {}

function DeviceView.clear()
    for _, mesh in ipairs(hidden) do
        if live(mesh) then
            if isTurret then
                pcall(function() mesh:Toggle(true) end)
            else
                pcall(function() mesh:TemporaryHide(false) end)
            end
        end
    end
    activeId, refreshIn, isTurret, hidden = nil, nil, nil, {}
end

function DeviceView.update(elapsed)
    local player = Game.GetPlayer()
    local device = live(player) and player:NetrunnerVRControlledOptics()
    local readPose = Native.VRViewWorldPos
    if not live(device) or type(readPose) ~= "function" then
        if activeId then DeviceView.clear() end
        return
    end
    local id = device:GetEntityID().hash
    if not id or id == 0 then
        if activeId then DeviceView.clear() end
        return
    end
    if id ~= activeId then
        DeviceView.clear()
        activeId, refreshIn, isTurret = id, 0, device:IsTurret()
    end
    -- The VR port reports the player's view pose as invalid during turret control.
    -- The native takeover state remains authoritative while the turret camera is active.
    if not isTurret then
        local pose = readPose()
        if not pose or not (pose.w > 0.5) then
            DeviceView.clear()
            return
        end
    end
    refreshIn = refreshIn - (elapsed or 0)
    if refreshIn > 0 then return end
    -- Appearances can finish loading after the camera switches.
    refreshIn = 0.25
    local firstMeshes = #hidden == 0
    for _, mesh in ipairs(device:NetrunnerVRDeviceViewMeshes()) do
        if live(mesh) then
            local alreadyHidden = false
            for _, saved in ipairs(hidden) do
                if saved == mesh then
                    alreadyHidden = true
                    break
                end
            end
            if isTurret then
                -- Animated turret meshes can ignore TemporaryHide.
                if mesh:IsEnabled() then
                    mesh:Toggle(false)
                    if not alreadyHidden then hidden[#hidden + 1] = mesh end
                end
            elseif not alreadyHidden then
                mesh:TemporaryHide(true)
                hidden[#hidden + 1] = mesh
            end
        end
    end
    if firstMeshes and #hidden > 0 then
        spdlog.info(("Vue à distance · %d maillages masqués · appareil %s"):format(#hidden, tostring(id)))
    end
end

return DeviceView
