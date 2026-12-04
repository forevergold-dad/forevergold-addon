-- Forever Gold : le scan de l'hôtel des ventes.
-- À l'ouverture de l'hôtel des ventes, un scan complet (C_AuctionHouse.ReplicateItems : toutes les annonces d'un coup,
-- une fois toutes les 15 minutes au plus, c'est le serveur qui le limite), lu par petits morceaux à chaque image pour
-- que le jeu ne gèle pas (des dizaines de milliers d'annonces). Par objet : le prix unitaire le plus bas, le prix
-- « typique » (celui sous lequel sont les 20 % les moins chers des exemplaires en vente), la quantité et le nombre
-- d'annonces. Le scan est rangé dans ForeverGoldDB.scans, que le jeu n'écrit sur le disque qu'au /reload ou à la
-- déconnexion. Rien n'est jamais posté, acheté ni annulé ; les noms des vendeurs ne sont pas lus.
local ADDON, ns = ...

local ATTENTE = 15 * 60          -- secondes entre deux scans complets, pour tout le compte (limite du serveur)
local RECENT = 4 * 3600          -- un hôtel des ventes scanné depuis moins de 4 h n'est pas rescanné tout seul (demande de
                                 -- Dania, 04/12/2026 : pas un scan à chaque passage à l'HV) ; /fg scan le refait
local REPONSE_MAX = 45           -- secondes pour que le serveur envoie la liste, sinon il a refusé (les scans réussis
                                 -- ont tous répondu bien avant)
-- Le serveur envoie la liste par morceaux (le premier a fait 11 264 lignes en jeu) : en 0.2.2 la lecture partait au
-- premier morceau et s'arrêtait là. Une liste trouvée sans événement n'est prise que si sa taille n'a plus bougé depuis
-- STABLE secondes ; pendant la lecture, la taille est suivie (elle peut encore grandir) ; et le scan n'est terminé que
-- quand elle n'a plus grandi depuis FIN_STABLE secondes.
local STABLE = 5
local FIN_STABLE = 3
local BUDGET_OUVERT = 6          -- ms de lecture par image, hôtel des ventes ouvert (le joueur s'en sert)
local BUDGET_FERME = 25          -- ... et fermé : finir avant que la liste ne disparaisse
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

-- De quoi retrouver le marché après coup si le jeu n'a pas su le dire (C_GameRules absent, par exemple) : le numéro
-- du serveur tiré de l'identifiant du perso (« Player-6926-… »), la région et les règles lues. Rien de personnel.
-- L'attente de 15 min vaut pour tout le compte, quel que soit le royaume ou le perso (choix de Dania le 03/12/2026 :
-- en jeu, un royaume RP pas scanné depuis longtemps a été refusé 11 min après un scan sur un autre royaume ; par
-- royaume, l'addon faisait des demandes que le serveur refuse).
local function hotel()
  return "compte"
end

local function diagnostic()
  local guid = UnitGUID("player") or ""
  return tonumber(guid:match("^Player%-(%d+)%-")), ns.region(), ns.regles()
end

-- Le résumé d'un objet : « id,min,typique,quantité,annonces ».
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
  if not partiel and objets > 0 and ns.scanTermine then ns.scanTermine(scan.marche) end   -- ses prix servent tout de suite
  if partiel then
    db.scansPar[scan.hotel] = nil      -- on n'a pas eu un scan entier : il sera retenté à la prochaine ouverture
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

-- Une annonce : (nom, icône, nombre, qualité, utilisable, niveau, type de niveau, enchère mini, incrément, achat
-- immédiat, enchère, meilleur enchérisseur, son nom complet, vendeur, son nom complet, état, objet, tout connu).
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
    scan.total, scan.grandi = taille, GetTime()      -- un morceau de plus est arrivé
  end
  local fin = debugprofilestop() + (ouvert and BUDGET_OUVERT or BUDGET_FERME)
  while scan.i < scan.total and debugprofilestop() < fin do
    if lire(scan.i) then
      scan.lues, scan.vides = scan.lues + 1, 0
    else
      scan.vides = scan.vides + 1
      if scan.vides > 500 then return finir(true) end   -- la liste a disparu (fenêtre fermée trop tôt)
    end
    scan.i = scan.i + 1
  end
  local pour = math.floor(scan.i * 100 / math.max(scan.total, 1))
  if pour ~= scan.pour then
    scan.pour = pour
    ns.panneau({texte = ns.T.p_lecture:format(nombre(scan.i), nombre(scan.total)), valeur = pour,
                bas = ouvert and ns.T.p_lecture_bas or ns.T.p_lecture_ferme})
  end
  -- Tout est lu : on attend encore FIN_STABLE secondes sans nouveau morceau avant de dire « terminé ».
  if scan.i >= scan.total and GetTime() - scan.grandi >= FIN_STABLE then finir(scan.lues < scan.total * 0.95) end
end)

-- La liste est là : on commence la lecture.
local function commencer(total)
  if scan.veille then scan.veille:Cancel(); scan.veille = nil end
  scan.etat, scan.total, scan.i, scan.lues, scan.vides, scan.pour = "lecture", total, 0, 0, 0, nil
  scan.grandi = GetTime()
  scan.debut, scan.objets = GetServerTime(), {}
  lecteur:Show()
end

-- Chaque seconde pendant la demande : le temps écoulé dans le panneau, la liste si elle est arrivée sans que
-- l'événement ne vienne, et au bout de REPONSE_MAX secondes sans liste, le refus du serveur (sa limite peut couvrir
-- tout le compte) : on garde alors l'attente de 15 min sur cet hôtel des ventes au lieu de redemander à chaque ouverture.
local function veiller()
  if scan.etat ~= "attente" then
    if scan.veille then scan.veille:Cancel(); scan.veille = nil end
    return
  end
  -- Une liste trouvée sans événement n'est prise que si elle a changé depuis la demande (jamais celle d'avant) et si
  -- sa taille n'a plus bougé depuis STABLE secondes (le serveur l'envoie par morceaux).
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

-- Le dernier scan complet de CET hôtel des ventes (même royaume, même camp ou HV neutre) depuis moins de RECENT.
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

-- /fg scan : refaire le scan maintenant, même si cet hôtel des ventes a été scanné il y a moins de 4 h (la limite de
-- 15 min du jeu reste).
function ns.scanForce()
  if not ouvert then return ns.dire(ns.T.ouvre_hv) end
  if scan.etat ~= "repos" then return ns.dire(ns.T.scan_en_cours) end
  tenter(true)
end

-- La liste arrive (l'événement peut venir plusieurs fois) : on commence la lecture à la première liste non vide.
ns.sur("REPLICATE_ITEM_LIST_UPDATE", function()
  if scan.etat ~= "attente" then return end
  local total = C_AuctionHouse.GetNumReplicateItems() or 0
  if total > 0 then commencer(total) end
end)
