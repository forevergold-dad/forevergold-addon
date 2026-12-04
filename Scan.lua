-- Forever Gold: the auction house scan.
-- When the auction house opens, a full scan (C_AuctionHouse.ReplicateItems: every auction at once, at most once
-- every 15 minutes, a server limit), read in small chunks each frame so the game doesn't freeze
-- (tens of thousands of auctions). Per item: the lowest unit price, the "typical" price (the one below which
-- sit the cheapest 20% of copies on sale), the quantity and the number
-- of auctions. The scan is stored in ForeverGoldDB.scans, which the game only writes to disk on /reload or
-- logout. Nothing is ever posted, bought or cancelled; seller names are not read.
local ADDON, ns = ...

local ATTENTE = 15 * 60          -- seconds between two full scans, for the whole account (server limit)
local RECENT = 4 * 3600          -- an auction house scanned less than 4 h ago isn't scanned again on its own (no scan
                                 -- every time the player visits the AH); /fg scan does it anyway
local REPONSE_MAX = 45           -- seconds for the server to send the list, otherwise it refused (successful scans
                                 -- all answered well before)
-- The server sends the list in chunks (the first one was 11,264 rows in game): in 0.2.2 reading started on the
-- first chunk and stopped there. A list found without the event is only taken once its size hasn't changed for
-- STABLE seconds; while reading, the size is followed (it can still grow); and the scan is only done
-- once it hasn't grown for FIN_STABLE seconds.
local STABLE = 5
local FIN_STABLE = 3
local BUDGET_OUVERT = 6          -- ms of reading per frame, auction house open (the player is using it)
local BUDGET_FERME = 25          -- ... and closed: finish before the list goes away
local SCANS_GARDES = 6
local TYPIQUE = 0.20

local scan = {etat = "repos"}
ns.scanEnCours = scan
local ouvert = false
local lecteur = CreateFrame("Frame")
lecteur:Hide()

local function nombre(n)
  return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- What's needed to find the market afterwards if the game couldn't tell (no C_GameRules, for example): the
-- server number from the character's GUID ("Player-6926-..."), the region and the rules read. Nothing personal.
-- The 15-min wait applies to the whole account, whatever the realm or character (in game, an RP realm not
-- scanned for a long time was refused 11 min after a scan on another realm; with one wait per
-- realm, the addon made requests the server refuses).
local function hotel()
  return "compte"
end

local function diagnostic()
  local guid = UnitGUID("player") or ""
  return tonumber(guid:match("^Player%-(%d+)%-")), ns.region(), ns.regles()
end

-- An item's summary: "id,min,typical,quantity,auctions".
function ns.resumer(id, unites, nombres)
  local ordre = {}
  local total = 0
  for k = 1, #unites do
    ordre[k] = k
    total = total + nombres[k]
  end
  table.sort(ordre, function(a, b) return unites[a] < unites[b] end)
  local seuil, cumul, typique = total * TYPIQUE, 0, unites[ordre[1]]
  for _, k in ipairs(ordre) do
    cumul = cumul + nombres[k]
    typique = unites[k]
    if cumul >= seuil then break end
  end
  return id .. "," .. unites[ordre[1]] .. "," .. typique .. "," .. total .. "," .. #unites
end

local function finir(partiel)
  lecteur:Hide()
  local morceaux, objets = {}, 0
  for id, a in pairs(scan.objets) do
    objets = objets + 1
    morceaux[objets] = ns.resumer(id, a.u, a.n)
  end
  table.sort(morceaux)
  local db = ns.db
  if objets > 0 then
    table.insert(db.scans, {marche = scan.marche, t = scan.debut, objets = objets, annonces = scan.lues,
                            total = scan.total, partiel = partiel or nil, version = ns.VERSION,
                            serveur = scan.serveur, region = scan.region, regles = scan.regles, faction = scan.faction,
                            donnees = table.concat(morceaux, ";")})
    while #db.scans > SCANS_GARDES do table.remove(db.scans, 1) end
  end
  if not partiel and objets > 0 and ns.scanTermine then ns.scanTermine(scan.marche) end   -- its prices are used right away
  if partiel then
    db.scansPar[scan.hotel] = nil      -- not a whole scan: it will be retried next time the AH opens
    ns.dire(ns.T.scan_partiel:format(scan.lues, scan.total))
  else
    ns.dire(ns.T.scan_fini:format(objets, scan.lues, ns.SITE))
  end
  if not scan.marche then ns.dire(ns.T.marche_inconnu) end
  if partiel then
    ns.panneau({texte = ns.T.p_partiel:format(nombre(scan.lues), nombre(scan.total)), couleur = "attention", bas = ns.T.p_refait})
  else
    ns.panneau({texte = ns.COCHE .. ns.T.p_fini:format(nombre(objets)), couleur = "ok", valeur = 100,
                bas = scan.marche and ns.T.p_reload or ns.T.marche_inconnu, basCouleur = "normal"})
  end
  scan.etat, scan.objets = "repos", nil
end

-- An auction: (name, icon, count, quality, usable, level, level type, min bid, increment, buyout,
-- bid, highest bidder, its full name, seller, its full name, status, item, all known).
local function lire(i)
  local _, _, nombre, _, _, _, _, _, _, achat, _, _, _, _, _, _, id = C_AuctionHouse.GetReplicateItemInfo(i)
  if not id then return false end
  if achat and achat > 0 and nombre and nombre > 0 then
    local a = scan.objets[id]
    if not a then
      a = {u = {}, n = {}}
      scan.objets[id] = a
    end
    a.u[#a.u + 1] = math.floor(achat / nombre)
    a.n[#a.n + 1] = nombre
  end
  return true
end

lecteur:SetScript("OnUpdate", function()
  local taille = C_AuctionHouse.GetNumReplicateItems() or 0
  if taille > scan.total then
    scan.total, scan.grandi = taille, GetTime()      -- one more chunk arrived
  end
  local fin = debugprofilestop() + (ouvert and BUDGET_OUVERT or BUDGET_FERME)
  while scan.i < scan.total and debugprofilestop() < fin do
    if lire(scan.i) then
      scan.lues, scan.vides = scan.lues + 1, 0
    else
      scan.vides = scan.vides + 1
      if scan.vides > 500 then return finir(true) end   -- the list is gone (window closed too early)
    end
    scan.i = scan.i + 1
  end
  local pour = math.floor(scan.i * 100 / math.max(scan.total, 1))
  if pour ~= scan.pour then
    scan.pour = pour
    ns.panneau({texte = ns.T.p_lecture:format(nombre(scan.i), nombre(scan.total)), valeur = pour,
                bas = ouvert and ns.T.p_lecture_bas or ns.T.p_lecture_ferme})
  end
  -- Everything is read: wait FIN_STABLE more seconds without a new chunk before saying "done".
  if scan.i >= scan.total and GetTime() - scan.grandi >= FIN_STABLE then finir(scan.lues < scan.total * 0.95) end
end)

-- The list is here: start reading.
local function commencer(total)
  if scan.veille then scan.veille:Cancel(); scan.veille = nil end
  scan.etat, scan.total, scan.i, scan.lues, scan.vides, scan.pour = "lecture", total, 0, 0, 0, nil
  scan.grandi = GetTime()
  scan.debut, scan.objets = GetServerTime(), {}
  lecteur:Show()
end

-- Every second during the request: the elapsed time in the panel, the list if it arrived without
-- the event, and after REPONSE_MAX seconds without a list, the server's refusal (its limit can cover
-- the whole account): the 15-min wait is then kept instead of asking again at every opening.
local function veiller()
  if scan.etat ~= "attente" then
    if scan.veille then scan.veille:Cancel(); scan.veille = nil end
    return
  end
  -- A list found without the event is only taken if it changed since the request (never the previous one) and if
  -- its size hasn't moved for STABLE seconds (the server sends it in chunks).
  local total = C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems() or 0
  if total ~= scan.vue then scan.vue, scan.vueDepuis = total, GetTime() end
  if total > 0 and total ~= scan.avant and GetTime() - scan.vueDepuis >= STABLE then return commencer(total) end
  local ecoule = math.floor(GetTime() - scan.demande)
  if ecoule >= REPONSE_MAX then
    scan.veille:Cancel(); scan.veille = nil
    scan.etat = "repos"
    return ns.panneau({texte = ns.T.p_refuse, couleur = "attention",
                       bas = ns.T.p_refuse_bas:format(date("%H:%M", (ns.db.scansPar[scan.hotel] or GetServerTime()) + ATTENTE))})
  end
  ns.panneau({texte = ns.T.p_demande .. " " .. ecoule .. " s", valeur = 0, bas = ns.T.p_demande_bas})
end

-- The last full scan of THIS auction house (same realm, same faction or neutral AH) less than RECENT ago.
local function scanRecent()
  local marche, serveur = ns.marche(), diagnostic()
  if not marche or not serveur then return end
  local scans = ns.db.scans
  for k = #scans, 1, -1 do
    local s = scans[k]
    if s.marche == marche and s.serveur == serveur and not s.partiel and GetServerTime() - (s.t or 0) < RECENT then
      return s
    end
  end
end

local function duree(secondes)
  local minutes = math.max(1, math.floor(secondes / 60))
  if minutes < 60 then return minutes .. " min" end
  return string.format("%dh%02d", math.floor(minutes / 60), minutes % 60)
end

local function tenter(force)
  if scan.etat ~= "repos" or not C_AuctionHouse or not C_AuctionHouse.ReplicateItems then return end
  local recent = not force and scanRecent()
  if recent then
    return ns.panneau({texte = ns.COCHE .. ns.T.p_recent:format(duree(GetServerTime() - recent.t)),
                       bas = ns.T.p_recent_bas:format(date("%H:%M", recent.t + RECENT)), basCouleur = "normal"})
  end
  local cle = hotel()
  local reste = (ns.db.scansPar[cle] or 0) + ATTENTE - GetServerTime()
  if reste > 0 then
    return ns.panneau({texte = ns.T.p_attente:format(math.ceil(reste / 60)), bas = ns.resumeDernier()})
  end
  scan.avant = C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems() or 0
  scan.vue, scan.vueDepuis = scan.avant, GetTime()
  local ok = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then return end
  ns.db.scansPar[cle] = GetServerTime()
  scan.hotel = cle
  scan.etat, scan.demande, scan.marche = "attente", GetTime(), ns.marche()
  scan.serveur, scan.region, scan.regles = diagnostic()
  scan.faction = (UnitFactionGroup("player") or ""):lower()
  ns.panneau({texte = ns.T.p_demande, valeur = 0, bas = ns.T.p_demande_bas})
  scan.veille = C_Timer.NewTicker(1, veiller)
end

ns.sur("AUCTION_HOUSE_SHOW", function()
  ouvert = true
  if scan.etat == "repos" then tenter() end
  if scan.etat == "lecture" then
    ns.panneau({texte = ns.T.p_lecture:format(nombre(scan.i), nombre(scan.total)), valeur = scan.pour or 0, bas = ns.T.p_lecture_bas})
  end
end)
ns.sur("AUCTION_HOUSE_CLOSED", function() ouvert = false end)

-- /fg scan: scan again now, even if this auction house was scanned less than 4 h ago (the game's
-- 15-min limit still applies).
function ns.scanForce()
  if not ouvert then return ns.dire(ns.T.ouvre_hv) end
  if scan.etat ~= "repos" then return ns.dire(ns.T.scan_en_cours) end
  tenter(true)
end

-- The list arrives (the event can fire several times): reading starts on the first non-empty list.
ns.sur("REPLICATE_ITEM_LIST_UPDATE", function()
  if scan.etat ~= "attente" then return end
  local total = C_AuctionHouse.GetNumReplicateItems() or 0
  if total > 0 then commencer(total) end
end)
