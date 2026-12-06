-- Forever Gold: the core (events, the character's market, the /fg command, texts).
local ADDON, ns = ...

-- The version comes from the .toc (it used to be copied here by hand and fell behind: 0.4.0 while the addon was 0.4.2).
local metadonnee = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = metadonnee and metadonnee(ADDON, "Version") or "?"
ns.SITE = "forevergold.dad"

local FR = GetLocale() == "frFR"
ns.T = FR and {
  nom = "Forever Gold",
  aide = "/fg : état du scan et des prix  ·  /fg scan : refaire le scan maintenant  ·  /fg vente on|off : mise en vente aidée à l'HV  ·  /fg marge N",
  incomplet = "mise à jour pas encore chargée : quitte complètement le jeu et relance-le (/reload ne suffit pas pour les nouveaux fichiers).",
  p_recent = "HV déjà scanné il y a %s",
  p_recent_bas = "Prochain scan tout seul après %s · /fg scan pour le refaire maintenant",
  ouvre_hv = "ouvre d'abord l'hôtel des ventes, puis /fg scan",
  scan_en_cours = "un scan est déjà en cours",
  marche = "Marché",
  inconnu = "inconnu",
  dernier_scan = "Dernier scan",
  jamais = "jamais",
  donnees = "Prix de Forever Gold",
  sans_donnees = "aucun (installe l'appli Forever Gold Sync, voir %s/scan)",
  scan_lance = "scan de l'hôtel des ventes lancé…",
  scan_lecture = "lecture du scan : %d %%",
  scan_fini = "scan terminé : %d objets (%d annonces). Fais /reload ou déconnecte-toi pour l'enregistrer, puis envoie-le (appli ou %s/scan). Merci !",
  scan_partiel = "scan interrompu (%d annonces lues sur %d) : il sera refait à la prochaine ouverture.",
  scan_attente = "prochain scan possible dans %d min (le jeu n'en permet qu'un toutes les 15 min)",
  scan_rien = "le serveur n'a pas répondu au scan : il sera retenté à la prochaine ouverture.",
  marche_inconnu = "marché non reconnu : le scan est quand même gardé.",
  ton_scan = "ton scan", src_site = "site",
  hv = "HV", marchand = "Marchand", unite = " |cff8a8a8al'unité|r", pile = "Pile de %d",
  vente = {[0] = "Vitesse de vente inconnue", [1] = "Se vend rarement", [2] = "Se vend lentement", [3] = "Se vend vite"},
  p_attente = "Prochain scan dans %d min",
  p_jamais = "Aucun scan pour l'instant",
  p_dernier = "Dernier scan à %s · %s objets",
  p_demande = "Demande de toutes les annonces au serveur…",
  p_demande_bas = "Ça prend 15 à 30 secondes.",
  p_lecture = "Lecture des annonces : %s / %s",
  p_lecture_bas = "Tu peux continuer à utiliser l'HV.",
  p_lecture_ferme = "Fenêtre fermée : on finit vite.",
  p_fini = "Scan terminé : %s objets",
  p_reload = "Fais /reload pour l'enregistrer. Merci !",
  p_partiel = "Scan interrompu (%s / %s annonces)",
  p_rien = "Pas de réponse du serveur",
  p_refuse = "Le jeu a refusé le scan",
  p_refuse_bas = "Le jeu ne permet qu'un scan toutes les 15 min, tous royaumes confondus. Nouvel essai à %s.",
  p_refait = "Nouvel essai à la prochaine ouverture.",
} or {
  nom = "Forever Gold",
  aide = "/fg: scan and price status  ·  /fg scan: scan again now  ·  /fg vente on|off: AH selling helper  ·  /fg marge N",
  incomplet = "update not fully loaded: quit the game completely and start it again (/reload can't load new files).",
  p_recent = "AH already scanned %s ago",
  p_recent_bas = "Next automatic scan after %s · /fg scan to scan now",
  ouvre_hv = "open the auction house first, then /fg scan",
  scan_en_cours = "a scan is already running",
  marche = "Market",
  inconnu = "unknown",
  dernier_scan = "Last scan",
  jamais = "never",
  donnees = "Forever Gold prices",
  sans_donnees = "none (install the Forever Gold Sync app, see %s/scan)",
  scan_lance = "auction house scan started…",
  scan_lecture = "reading the scan: %d%%",
  scan_fini = "scan done: %d items (%d auctions). Type /reload or log out to save it, then send it (app or %s/scan). Thanks!",
  scan_partiel = "scan interrupted (%d of %d auctions read): it will run again next time.",
  scan_attente = "next scan possible in %d min (the game allows one every 15 min)",
  scan_rien = "the server did not answer the scan: it will be tried again next time.",
  marche_inconnu = "market not recognised: the scan is kept anyway.",
  ton_scan = "your scan", src_site = "site",
  hv = "AH", marchand = "Vendor", unite = " |cff8a8a8aeach|r", pile = "Stack of %d",
  vente = {[0] = "Unknown sell speed", [1] = "Rarely sells", [2] = "Sells slowly", [3] = "Sells fast"},
  p_attente = "Next scan in %d min",
  p_jamais = "No scan yet",
  p_dernier = "Last scan at %s · %s items",
  p_demande = "Asking the server for every auction…",
  p_demande_bas = "This takes 15 to 30 seconds.",
  p_lecture = "Reading auctions: %s / %s",
  p_lecture_bas = "You can keep using the AH.",
  p_lecture_ferme = "Window closed: finishing up.",
  p_fini = "Scan done: %s items",
  p_reload = "Type /reload to save it. Thanks!",
  p_partiel = "Scan interrupted (%s / %s auctions)",
  p_rien = "No answer from the server",
  p_refuse = "The game refused the scan",
  p_refuse_bas = "The game allows one scan every 15 min, across all realms. Trying again at %s.",
  p_refait = "Trying again next time you open the AH.",
}

function ns.dire(texte)
  DEFAULT_CHAT_FRAME:AddMessage("|cffe6b85cForever Gold|r : " .. texte)
end

-- Icons shared by the tooltip and the selling panel: an addon is read at a glance, not like a book.
local function icone(chemin, taille, rogner)
  return "|T" .. chemin .. ":" .. (taille or 14) .. ":" .. (taille or 14) .. (rogner and ":0:0:64:64:5:59:5:59" or "") .. "|t"
end
ns.ICONE = {
  hv = icone("Interface\\Minimap\\Tracking\\Auctioneer"),
  marchand = icone("Interface\\GossipFrame\\VendorGossipIcon"),
  duree = icone("Interface\\Icons\\INV_Misc_PocketWatch_01", 14, true),
  scan = icone("Interface\\Icons\\INV_Misc_Spyglass_03", 12, true),
  site = icone("Interface\\Icons\\INV_Misc_Note_01", 12, true),
}
-- Money with the game's coin icons, zero parts left out: 1[gold] 20[silver] rather than "1g 20s 0c". Not
-- GetCoinTextureString: the Forever client doesn't always have it, and its fallback was plain g/s/c letters.
local PIECES = {{10000, "Interface\\MoneyFrame\\UI-GoldIcon"}, {100, "Interface\\MoneyFrame\\UI-SilverIcon"},
                {1, "Interface\\MoneyFrame\\UI-CopperIcon"}}
function ns.argent(cuivre)
  local reste = math.max(0, math.floor((cuivre or 0) + 0.5))
  if reste == 0 then return "0|T" .. PIECES[3][2] .. ":0:0:2:0|t" end
  local morceaux = {}
  for _, piece in ipairs(PIECES) do
    local n = math.floor(reste / piece[1])
    reste = reste % piece[1]
    if n > 0 then morceaux[#morceaux + 1] = n .. "|T" .. piece[2] .. ":0:0:2:0|t" end
  end
  return table.concat(morceaux, " ")
end

-- How fast an item sells at the AH, as three small bars of growing height, like Goldmind: 1 red bar rarely sells,
-- 2 yellow slowly, 3 green fast; all grey when unknown. Drawn with a plain texture tinted in the |T escape.
local BARRE = "Interface\\Buttons\\WHITE8X8"
local TEINTES = {[1] = "230:90:70", [2] = "255:200:80", [3] = "110:220:110"}
function ns.barres(vitesse)
  local v = vitesse or 0
  local morceaux = {}
  for i = 1, 3 do
    local haut = 4 + 3 * i                        -- 7, 10, 13 pixels, bottoms aligned
    local teinte = i <= v and TEINTES[v] or "85:85:85"
    morceaux[i] = string.format("|T%s:%d:3:0:%d:8:8:0:8:0:8:%s|t", BARRE, haut, -math.floor((13 - haut) / 2), teinte)
  end
  return table.concat(morceaux, " ")
end
-- "12 min", "3 h", "2 j"/"2 d" since a server time.
function ns.depuis(t)
  local s = math.max(0, GetServerTime() - (t or 0))
  if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min" end
  if s < 86400 then return math.floor(s / 3600) .. " h" end
  return math.floor(s / 86400) .. (FR and " j" or " d")
end

-- The character's market, as Forever Gold names it: "eu/rp/horde/faction", or ".../neutral" in Booty Bay,
-- Gadgetzan and Everlook (maps 1434, 1446, 1452: their only auction house is neutral).
local NEUTRES = {[1434] = true, [1446] = true, [1452] = true}
local REGIONS = {[1] = "us", [2] = "kr", [3] = "eu", [4] = "tw", [5] = "cn"}

function ns.region()
  local nom = GetCurrentRegionName and GetCurrentRegionName()
  if type(nom) == "string" and nom ~= "" then return nom:lower() end
  local portail = GetCVar and GetCVar("portal")
  if type(portail) == "string" and portail ~= "" and portail ~= "public-test" then return portail:lower() end
  return REGIONS[GetCurrentRegion and GetCurrentRegion() or 0]
end

function ns.regles()
  local actif = C_GameRules and C_GameRules.IsGameRuleActive
  if not actif or not Enum or not Enum.GameRule then return nil end
  local function regle(nom)
    local valeur = Enum.GameRule[nom]
    if valeur == nil then return false end
    local ok, oui = pcall(actif, valeur)
    return ok and oui == true
  end
  local pvp, rp = regle("PvPRuleset"), regle("RPRuleset")
  return (pvp and rp) and "rppvp" or pvp and "pvp" or rp and "rp" or "normal"
end

function ns.marche()
  local region, regles = ns.region(), ns.regles()
  if not region or not regles then return nil end
  local carte = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if carte and NEUTRES[carte] then return region .. "/" .. regles .. "/neutral" end
  local faction = (UnitFactionGroup("player") or ""):lower()
  if faction ~= "alliance" and faction ~= "horde" then return nil end
  return region .. "/" .. regles .. "/" .. faction .. "/faction"
end

-- A market's readable name: "EU RP Horde".
local REGLES = {normal = "Normal", pvp = "PvP", rp = "RP", rppvp = "RP PvP"}
function ns.nomMarche(cle)
  if not cle then return ns.T.inconnu end
  local region, regles, faction = strsplit("/", cle)
  local camp = faction == "neutral" and (FR and "neutre" or "neutral") or (faction == "horde" and "Horde" or "Alliance")
  return region:upper() .. " " .. (REGLES[regles] or regles) .. " " .. camp
end

-- Events: each module registers its handlers with ns.sur(event, handler).
local cadre = CreateFrame("Frame")
local abonnes = {}
function ns.sur(evenement, fonction)
  if not abonnes[evenement] then
    abonnes[evenement] = {}
    cadre:RegisterEvent(evenement)
  end
  table.insert(abonnes[evenement], fonction)
end
cadre:SetScript("OnEvent", function(_, evenement, ...)
  for _, fonction in ipairs(abonnes[evenement] or {}) do fonction(...) end
end)

ns.sur("ADDON_LOADED", function(nom)
  if nom ~= ADDON then return end
  ForeverGoldDB = ForeverGoldDB or {}
  local db = ForeverGoldDB
  db.version = 1
  db.scans = db.scans or {}
  db.marches = db.marches or {}      -- markets the player has played on (the installer now brings every market)
  db.scansPar = db.scansPar or {}    -- time of the last full scan, per auction house ("server/faction")
  db.dernierScan = nil               -- before 0.2.1: a single wait for the whole account
  ns.db = db
  -- All files are loaded by now. One missing means it was added by an update while the game was running: the game only
  -- lists an addon's files when it starts, so /reload can't load it.
  if not (ns.panneau and ns.scanForce and ns.releveRachats and ns.chargerPrix and ns.commandeVente) then
    ns.dire("|cffff6060" .. ns.T.incomplet .. "|r")
  end
end)

ns.sur("PLAYER_ENTERING_WORLD", function()
  local cle = ns.marche()
  if cle then ns.db.marches[cle] = GetServerTime() end
  if ns.chargerPrix then ns.chargerPrix(cle) end
end)

SLASH_FOREVERGOLD1 = "/fg"
SLASH_FOREVERGOLD2 = "/forevergold"
SlashCmdList.FOREVERGOLD = function(texte)
  texte = strtrim((texte or ""):lower())
  if texte == "farm" and ns.farm then return ns.farm() end
  if texte == "scan" and ns.scanForce then return ns.scanForce() end
  if (texte:match("^vente") or texte:match("^marge")) and ns.commandeVente then return ns.commandeVente(texte) end
  local cle = ns.marche()
  ns.dire(ns.T.aide)
  ns.dire(ns.T.marche .. " : " .. ns.nomMarche(cle))
  local dernier = ns.db.scans[#ns.db.scans]
  ns.dire(ns.T.dernier_scan .. " : " .. (dernier and (date("%d/%m %H:%M", dernier.t) .. " (" .. ns.nomMarche(dernier.marche)
                                          .. ", " .. dernier.objets .. ")") or ns.T.jamais))
  ns.dire(ns.T.donnees .. " : " .. (ns.datePrix and ns.datePrix() or ns.T.sans_donnees:format(ns.SITE)))
end
