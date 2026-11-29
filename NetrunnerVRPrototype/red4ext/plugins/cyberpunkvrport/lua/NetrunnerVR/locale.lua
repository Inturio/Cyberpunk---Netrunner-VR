local Locale = {}
local loaded, translations = pcall(require, "locale_translations")
if not loaded then translations = {} end

-- Native quickhack and scanner data already arrive in the game's language.
local labels = {
    memory = { "Mémoire vive", "Memory" },
    cost = { "Coût %d RAM", "Cost %d RAM" },
    upload = { "Envoi ", "Upload " },
    duration = { "Durée ", "Duration " },
    cooldown = { "Recharge ", "Cooldown " },
    queue = { "File de quickhacks", "Quickhack queue" },
    loadingHacks = { "Recherche des quickhacks…", "Loading quickhacks…" },
    uploading = { "En cours · %s", "Uploading · %s" },
    radialHint = { "Déplacer la main pour choisir  ·  Clic pour envoyer  ·  Clic au centre pour fermer",
        "Move your hand to select  ·  Click to upload  ·  Click in the centre to close" },
    unavailableTarget = { "Cible indisponible", "Target unavailable" },
    data = { "Données", "Data" },
    locked = { "Verrouillé", "Locked" },
    health = { "Santé", "Health" },
    database = { "Base de données · %s", "Database · %s" },
    ncpd = { "Base de données du NCPD", "NCPD database" },
    reward = { "Récompense", "Bounty" },
    category = { "Catégorie", "Category" },
    wanted = { "Recherché pour", "Wanted for" },
    npc = { "Résultats du scan", "Scan results" },
    vehicle = { "Analyse du véhicule", "Vehicle scan" },
    device = { "Analyse de l'appareil", "Device scan" },
    production = { "Production", "Production" },
    power = { "Puissance", "Power" },
    horsepower = { "%d ch", "%d hp" },
    mass = { "Masse", "Mass" },
    drivetrain = { "Transmission", "Drivetrain" },
    threat = { "Menace", "Threat" },
    affiliation = { "Affiliation", "Affiliation" },
    weapon = { "Arme", "Weapon" },
    status = { "État", "Status" },
    abilities = { "Capacités", "Abilities" },
    resistant = { "Résiste à", "Resistant to" },
    vulnerable = { "Vulnérable à", "Vulnerable to" },
    vulnerabilities = { "Vulnérabilités", "Vulnerabilities" },
    retargetHint = { "Stick haut / bas pour changer de cible", "Stick up / down to switch targets" },
    Boss = { "Boss", "Boss" },
    Elite = { "Élite", "Elite" },
    MaxTac = { "Max-Tac", "MaxTac" },
    Officer = { "Officier", "Officer" },
    Rare = { "Rare", "Rare" },
    physical = { "Physique", "Physical" },
    thermal = { "Thermique", "Thermal" },
    electric = { "Électrique", "Electrical" },
    chemical = { "Chimique", "Chemical" },
    hacking = { "Piratage", "Hacking" },
    hostile = { "Hostile", "Hostile" },
    neutral = { "Neutre", "Neutral" },
    friendly = { "Allié", "Friendly" },
    overclock = { "Overclock actif", "Overclock active" },
    overclockTime = { "Overclock · %s", "Overclock · %s" },
    overclockCooldown = { "Overclock · recharge %s", "Overclock · cooldown %s" },
    healthCost = { "Coût %d PV", "Cost %d HP" },
    ramAndHealth = { "%d RAM + %d PV", "%d RAM + %d HP" },
    queueSlots = { "%d / %d places", "%d / %d slots" },
    traceRisk = { "Peut déclencher un traçage", "May trigger a trace" },
    traceAcceleration = { "Peut accélérer le traçage", "May accelerate the trace" },
    traceProgress = { "Traçage · %d %%", "Tracing · %d%%" },
    notTraceable = { "Non traçable", "Untraceable" },
    ramInsufficient = { "RAM insuffisante", "Insufficient RAM" },
    queueFull = { "File pleine", "Queue full" },
    outOfRange = { "Cible hors de portée", "Target out of range" },
    lineOfSight = { "Cible hors de vue", "Target out of sight" },
    hackUnavailable = { "Quickhack indisponible", "Quickhack unavailable" },
    breachTitle = { "PROTOCOLE D’INTRUSION", "BREACH PROTOCOL" },
    breachConnecting = { "Connexion au terminal…", "Connecting to terminal…" },
    breachOpacity = { "FOND", "BACKDROP" },
    breachGripHint = { "Grip sur un bord pour déplacer, sur un coin pour redimensionner.",
        "Grip an edge to move, or a corner to resize." },
    breachNoTimer = { "SANS CHRONO", "NO TIMER" },
    breachAttempt = { "Tentative %d", "Attempt %d" },
    breachDevice = { "%d appareil relié", "%d connected device" },
    breachDevices = { "%d appareils reliés", "%d connected devices" },
    breachBuffer = { "TAMPON", "BUFFER" },
    breachSequences = { "SÉQUENCES ET RÉCOMPENSES", "SEQUENCES AND REWARDS" },
    breachTouchHint = { "Touche une case allumée avec l’index, puis recule le doigt.",
        "Touch a lit cell with your index finger, then pull back." },
    breachAlternate = { "Alterne lignes et colonnes.", "Alternate rows and columns." },
    breachMatch = { "Reproduis les séquences dans le tampon.", "Match the sequences in the buffer." },
    breachClose = { "FERMER", "CLOSE" },
    breachComplete = { "Intrusion réussie", "Breach complete" },
    breachPartial = { "Intrusion partielle", "Partial breach" },
    breachFailed = { "Échec de l’intrusion", "Breach failed" },
}

local language = "fr-fr"
local regions = {
    ar = "ar-ar", cs = "cz-cz", cz = "cz-cz", de = "de-de", en = "en-us",
    es = "es-es", fr = "fr-fr", hu = "hu-hu", it = "it-it", ja = "jp-jp", jp = "jp-jp",
    ko = "kr-kr", kr = "kr-kr", pl = "pl-pl", pt = "pt-br", ru = "ru-ru",
    th = "th-th", tr = "tr-tr", uk = "ua-ua", ua = "ua-ua", zh = "zh-cn",
}
local aliases = { ["zh-hant"] = "zh-tw", ["zh-hk"] = "zh-tw", ["zh-hans"] = "zh-cn",
    ["es-419"] = "es-mx", ["es-la"] = "es-mx" }
local decimalComma = { fr = true, de = true, es = true, it = true, pt = true, pl = true, ru = true,
    cz = true, hu = true, tr = true, ua = true }

function Locale.refresh(player)
    local ok, code = pcall(function() return NameToString(player:NetrunnerVRLanguage()) end)
    if ok and type(code) == "string" and code ~= "" then
        code = code:lower():gsub("_", "-")
        local family = code:match("^([a-z]+)")
        language = aliases[code] or (translations[code] and code) or regions[family] or "en-us"
    end
end

function Locale.text(key)
    local entry = labels[key]
    local catalog = translations[language]
    return catalog and catalog[key] or entry and entry[language == "fr-fr" and 1 or 2]
end

function Locale.english()
    return not decimalComma[language:sub(1, 2)]
end

function Locale.language() return language end

return Locale
