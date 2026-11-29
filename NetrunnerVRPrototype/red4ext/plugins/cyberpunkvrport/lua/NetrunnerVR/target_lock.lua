local TargetLock = {}
TargetLock.__index = TargetLock

function TargetLock.new(settings)
    return setmetatable({ viewDegrees = settings.lockViewDegrees }, TargetLock)
end

function TargetLock:start(hud, targetId)
    if not hud:NetrunnerVRStartTargetLock(targetId, self.viewDegrees) then return false end
    self.active = { hud = hud, targetId = targetId }
    return true
end

function TargetLock:transfer(hud, targetId)
    if not hud:NetrunnerVRTransferTargetLock(targetId, self.viewDegrees) then return false end
    self.active = { hud = hud, targetId = targetId }
    return true
end

function TargetLock:stop()
    local lock = self.active
    self.active = nil
    if lock and IsDefined(lock.hud) then lock.hud:NetrunnerVRStopTargetLock() end
end

function TargetLock:validate(checkSight)
    local lock = self.active
    if not lock then return true end
    if not IsDefined(lock.hud) or not lock.hud:NetrunnerVRRefreshTargetLock(lock.targetId, checkSight) then
        return false, "cible verrouillée hors du champ, masquée ou invalide"
    end
    return true
end

return TargetLock
