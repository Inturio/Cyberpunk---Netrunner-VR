return {
    lockViewDegrees = 65,
    uploadOnPress = true,
    -- Roue ouverte : stick gauche vers le bas = cible suivante (à droite),
    -- vers le haut = cible précédente (à gauche).
    stickCycleTargets = true,
    eyeTracking = false,         -- sélection au regard avec le pont OpenXR chargé
    classicCompact = false,      -- liste de quickhacks native en format compact
    -- Mod Settings synchronise la zone d'ouverture et la taille avec les réglages du jeu.
    wheelAnchor = "floating",     -- "floating" : ouverture devant la poitrine ; "wrist" : à la main libre
    wheelScale = 0.65,            -- 0.6 petite, 0.65 moyenne, 1.0 grande (taille d'origine)
    permanentWheelAvailable = true,
    permanentWheel = false,
    permanentWheelHeight = 1,   -- 0 : haute, 1 : moyenne, 2 : basse
    personalLinkHandoff = false, -- transfert aux prises supplémentaires de Personal Link Cable
    freezeWorld = false,         -- fige le monde pendant le mini-jeu d’intrusion VR
    -- Zone de hack de la roue flottante : main gauche devant la poitrine, jamais près de la tête.
    zoneBelowHead = { 0.12, 0.70 }, -- main entre 12 et 70 cm sous les yeux
    zoneAhead = 0.10,               -- au moins 10 cm devant les yeux
    zoneHeadClearance = 0.28,       -- et à plus de 28 cm de la tête (geste de l'oreille)
    -- Mode radial : zone morte centrale et distance de sélection de la main (mètres).
    radialDeadZone = 0.035,
    radialSelect = 0.065,
    radialDetentDegrees = 9,      -- marge angulaire pour éviter les allers-retours à la frontière d'une case
}
