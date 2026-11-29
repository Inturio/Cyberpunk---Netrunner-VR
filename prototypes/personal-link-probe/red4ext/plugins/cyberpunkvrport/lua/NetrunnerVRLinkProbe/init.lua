-- NetrunnerVR · sonde du lien personnel (diagnostic temporaire). Journal : NetrunnerVRLinkProbe.log.
local Probe = require("probe")
local overlayOpen = false

registerForEvent("onInit", function()
    spdlog.info("[Sonde lien] chargée · relevé 8 s après l'arrivée en jeu")
end)
registerForEvent("onUpdate", function(elapsed) Probe.update(elapsed, overlayOpen) end)
registerForEvent("onOverlayOpen", function() overlayOpen = true end)
registerForEvent("onOverlayClose", function() overlayOpen = false end)
registerForEvent("onShutdown", function() Probe.shutdown() end)
