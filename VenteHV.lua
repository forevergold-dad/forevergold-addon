-- Forever Gold : la mise en vente aidée à l'hôtel des ventes (reprise de RottenPlanner/HV.lua, demande de Dania du
-- 03/12/2026 : les fonctions de prix et de vente passent dans Forever Gold, avec les prix du scan du joueur).
-- À l'ouverture de l'HV, un panneau (sous celui du scan) propose un par un les objets à vendre, avec un prix : sous
-- l'enchère la moins chère des autres vendeurs qui ne descend pas sous le plancher (prix marchand plus la marge, et
-- 70 % de la valeur), celles en dessous (bradées) ignorées ; 1 pc dessous pour une marchandise, par paliers pour un
-- objet (comme Auctionator) ; 150 % de la valeur au plus ; sans concurrence, la valeur. La valeur : le dernier scan du
-- joueur, sinon le site (Prix.lua). La durée selon la vitesse de vente, 8 h si le dépôt de 24 h mange trop du gain.
-- Quels objets : la décision de RottenPlanner quand il est installé (« hv » : il connaît les quêtes, les métiers du
-- compte et la mule) ; sinon une règle prudente (non lié, qui se vend, qui rapporte plus qu'au marchand). Le jeu exige
-- un clic ou une touche par mise en vente. Quand ce panneau est actif, celui de RottenPlanner ne s'ouvre pas
-- (ForeverGold.venteHV) : jamais les deux.
local ADDON, ns = ...

local FR = GetLocale() == "frFR"
local T = FR and {
  titre = "Vente", poster = "Mettre en vente", passer = "Passer", passer_aide = "Objet suivant",
  marchand = "Marchand", marchand_aide = "Le vendre au prochain marchand", garder = "Garder", garder_aide = "Ne jamais le vendre",
  rien = "Rien de rentable à mettre en vente.", fin = "Fin de la liste.", recherche = "Recherche du prix à l'HV…",
  sous = "%s sous l'HV (%s)", bradees = ", %d enchère(s) bradée(s) ignorée(s)", tres_chere = "HV très chère : 150 %% de la valeur",
  sous_plancher = "toutes les enchères sous le plancher : la valeur", sans_concurrence = "aucune concurrence : la valeur",
  muette = "HV muette : la valeur", sans_prix = "|cffff6060aucun prix connu ni enchère : à mettre en vente à la main|r",
  valeur = "valeur %s (%s)  ·  marchand %s", duree = "durée %d h (%s)  ·  dépôt %s", gain = "gain sur le marchand : %s%s|r",
  risque = "|cffff6060Risqué : le dépôt est perdu si l'objet ne se vend pas.|r", ton_scan = "ton scan", site = "forevergold.dad",
  vite = "se vend très vite", bien = "se vend bien", lent = "se vend lentement", rare = "se vend rarement", inconnue = "vitesse inconnue",
  depot_cher = "dépôt de 24 h trop cher", main = "réglée à la main", poste = "%s x%d à %s l'unité.", echec = "échec de la mise en vente : %s",
  au_marchand = "%s sera vendu au prochain marchand.", garde = "%s : toujours gardé.",
  actif = "mise en vente aidée à l'HV : %s", oui = "activée", non = "coupée (celle de RottenPlanner reprend s'il est installé)",
  marge = "marge sur le prix marchand : %d %%",
} or {
  titre = "Selling", poster = "Post", passer = "Skip", passer_aide = "Next item",
  marchand = "Vendor", marchand_aide = "Sell it at the next vendor", garder = "Keep", garder_aide = "Never sell it",
  rien = "Nothing worth posting.", fin = "End of the list.", recherche = "Checking the AH price…",
  sous = "%s under the AH (%s)", bradees = ", %d dumped auction(s) ignored", tres_chere = "AH very expensive: 150%% of value",
  sous_plancher = "every auction below the floor: value", sans_concurrence = "no competition: value",
  muette = "AH not answering: value", sans_prix = "|cffff6060no known price and no auction: post it by hand|r",
  valeur = "value %s (%s)  ·  vendor %s", duree = "%dh duration (%s)  ·  deposit %s", gain = "gain over vendor: %s%s|r",
  risque = "|cffff6060Risky: the deposit is lost if it doesn't sell.|r", ton_scan = "your scan", site = "forevergold.dad",
  vite = "sells very fast", bien = "sells well", lent = "sells slowly", rare = "rarely sells", inconnue = "unknown speed",
  depot_cher = "24h deposit too high", main = "set by hand", poste = "%s x%d at %s each.", echec = "posting failed: %s",
  au_marchand = "%s will be sold at the next vendor.", garde = "%s: always kept.",
  actif = "AH selling helper: %s", oui = "on", non = "off (RottenPlanner's comes back if installed)",
  marge = "margin over vendor price: %d%%",
}

local DUREES = {[2] = 1, [8] = 2, [24] = 3}       -- 2 h, 8 h, 24 h : index du jeu pour PostItem / PostCommodity
local CUT = 0.05
local file, idx = {}, 0
local courant          -- {sac, place, lien, id, commo, prix, source, duree}
local recherche        -- la recherche de prix en cours
local panneau, majPanneau

local function reglages()
  local db = ns.db
  db.vente = db.vente or {}
  local v = db.vente
  if v.actif == nil then v.actif = true end
  v.marge = v.marge or 10
  v.duree = v.duree or "auto"
  db.garder = db.garder or {}
  db.aVendre = db.aVendre or {}
  return v
end

local function argent(c)
  c = math.floor(c or 0)
  if GetCoinTextureString then return GetCoinTextureString(c) end
  return string.format("%dg %ds %dc", c / 10000, (c / 100) % 100, c % 100)
end

-- (nom, lien, qualité, icône, prix marchand, classe) d'un objet.
local function infoObjet(id)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not f then return end
  local nom, lien, qualite, _, _, _, _, _, _, icone, marchand, classe = f(id)
  if nom then return {nom = nom, lien = lien, qualite = qualite, icone = icone, marchand = marchand or 0, classe = classe} end
end

-- La valeur d'un objet : {mv, liq (vitesse 1 à 3, 0 inconnue), source}.
local function valeur(id)
  local v, vitesse, source = ns.prix(id)
  if v and v > 0 then return {mv = v, liq = vitesse or 0, source = source == "scan" and T.ton_scan or T.site} end
end

-- Sous un prix, pour un objet (pas une marchandise) : les paliers d'Auctionator (prix à l'unité en pc -> écart).
local PALIERS = {{5000000, 10000}, {1000000, 2500}, {200000, 1000}, {50000, 500}, {10000, 200}, {2000, 100}, {500, 5}}
local function sousLe(prix, commo)
  if commo then return math.max(1, prix - 1) end
  for _, p in ipairs(PALIERS) do
    if prix > p[1] then
      local nouveau = math.floor((prix - 1) / p[2]) * p[2]
      if prix - nouveau < p[2] / 2 then nouveau = nouveau - p[2] end
      return nouveau
    end
  end
  return math.max(1, prix - 1)
end
local function arrondir(c, commo)
  c = math.max(1, math.floor(c))
  if not commo and c >= 10000 then return math.floor(c / 100) * 100 end
  return c
end

-- Les objets à proposer. Avec RottenPlanner, sa décision (il connaît quêtes, métiers du compte, mule) ; sans lui :
-- non lié, ni gardé, qui se vend (ou de l'équipement vert et mieux) et rapporte plus à l'HV qu'au marchand.
local CLASSES = {[2] = true, [3] = true, [4] = true, [7] = true, [9] = true, [15] = true}   -- arme, gemme, armure, artisanat, recette, divers
local function aVendreALHV(sac, place, info)
  local rp = rawget(_G, "RottenPlanner")
  if rp and rp.decider and rp.contexteVente then
    return rp.decider(sac, place, info, ns.contexteRP) == "hv"
  end
  local v = reglages()
  if info.isBound or info.hasNoValue or ns.db.garder[info.itemID] then return false end
  local o, p = infoObjet(info.itemID), valeur(info.itemID)
  if not o or not p or not CLASSES[o.classe] or (o.qualite or 1) < 1 then return false end
  local vendable = p.liq >= 2 or (o.qualite or 1) >= 2
  return vendable and p.mv * (1 - CUT) > o.marchand * (1 + v.marge / 100)
end

local function construireFile()
  file, idx = {}, 0
  local rp = rawget(_G, "RottenPlanner")
  ns.contexteRP = rp and rp.contexteVente and rp.contexteVente() or nil
  local vus = {}
  for sac = 0, (NUM_BAG_SLOTS or 4) do
    for place = 1, (C_Container.GetContainerNumSlots(sac) or 0) do
      local info = C_Container.GetContainerItemInfo(sac, place)
      if info and info.itemID and aVendreALHV(sac, place, info) then
        local loc = ItemLocation:CreateFromBagAndSlot(sac, place)
        local commo = C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity
        if not (commo and vus[info.itemID]) then
          vus[info.itemID] = true
          table.insert(file, {sac = sac, place = place, lien = info.hyperlink, id = info.itemID, commo = commo})
        end
      end
    end
  end
end

local function plancher(e)
  local p, o = valeur(e.id), infoObjet(e.id)
  local bas = 0
  if o and o.marchand > 0 then bas = o.marchand * (1 + reglages().marge / 100) / (1 - CUT) end
  if p then bas = math.max(bas, p.mv * 0.7) end
  return math.ceil(bas), p
end

-- Le prix final d'après les enchères des autres vendeurs (prix à l'unité, du moins cher au plus cher ; nil : pas de
-- réponse de l'HV ; liste vide : aucune enchère).
function ns.fixerPrix(e, autres)
  local bas, p = plancher(e)
  local ref = p and p.mv or bas
  e.sansPrix = nil
  if autres and #autres > 0 then
    local suivie, ignorees = nil, 0
    for _, prix in ipairs(autres) do
      if prix > bas then suivie = prix break end
      ignorees = ignorees + 1
    end
    if suivie then
      if p and suivie > p.mv * 2 then return arrondir(p.mv * 1.5, e.commo), T.tres_chere end
      local px = math.max(sousLe(suivie, e.commo), math.ceil(bas))
      local source = T.sous:format(e.commo and "1c" or argent(suivie - px), argent(suivie))
      if ignorees > 0 then source = source .. T.bradees:format(ignorees) end
      return px, source
    end
    return arrondir(math.max(bas, ref), e.commo), T.sous_plancher
  end
  if not p then
    e.sansPrix = true
    return arrondir(bas, e.commo), T.sans_prix
  end
  return arrondir(math.max(bas, ref), e.commo), autres and T.sans_concurrence or T.muette
end

local function emplacementValide(e)
  local loc = ItemLocation:CreateFromBagAndSlot(e.sac, e.place)
  if not C_Item.DoesItemExist(loc) or C_Item.GetItemID(loc) ~= e.id then return nil end
  return loc
end

local function chercherPrix(e)
  local loc = emplacementValide(e)
  if not loc then return end
  local cle = e.commo and C_AuctionHouse.MakeItemKey(e.id) or C_AuctionHouse.GetItemKeyFromItem(loc)
  recherche = {e = e, cle = cle}
  local ok = pcall(C_AuctionHouse.SendSearchQuery, cle, {{sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false}}, true)
  local r = recherche
  C_Timer.After(ok and 3 or 0, function()
    if recherche == r then
      recherche = nil
      e.prix, e.source = ns.fixerPrix(e, nil)
      majPanneau()
    end
  end)
end

ns.sur("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  if not recherche or not recherche.e.commo or recherche.e.id ~= itemID then return end
  local e = recherche.e
  recherche = nil
  local autres = {}
  for i = 1, math.min(C_AuctionHouse.GetNumCommoditySearchResults(itemID), 50) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    if r and r.unitPrice and (r.numOwnerItems or 0) < (r.quantity or 0) then table.insert(autres, r.unitPrice) end
  end
  e.prix, e.source = ns.fixerPrix(e, autres)
  majPanneau()
end)

ns.sur("ITEM_SEARCH_RESULTS_UPDATED", function(cle)
  if not recherche or recherche.e.commo or not cle or cle.itemID ~= recherche.e.id then return end
  local e, k = recherche.e, recherche.cle
  recherche = nil
  local autres = {}
  for i = 1, math.min(C_AuctionHouse.GetNumItemSearchResults(k), 50) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(k, i)
    if r and not r.containsOwnerItems and r.buyoutAmount and r.buyoutAmount > 0 then
      table.insert(autres, math.floor(r.buyoutAmount / math.max(1, r.quantity or 1)))
    end
  end
  table.sort(autres)
  e.prix, e.source = ns.fixerPrix(e, autres)
  majPanneau()
end)

local function allerA(n)
  idx = n
  courant = file[idx]
  while courant and not emplacementValide(courant) do
    table.remove(file, idx)
    courant = file[idx]
  end
  if courant and not courant.prix then chercherPrix(courant) end
  majPanneau()
end

function ForeverGold_Passer()
  if panneau and panneau:IsShown() and courant then allerA(idx + 1) end
end

-- « Marchand » et « Garder » vont dans les listes de RottenPlanner s'il est là (sa vente au marchand s'en sert).
local function liste(nom)
  local rp = rawget(_G, "RottenPlanner")
  if rp and rp.liste then return rp.liste(nom) end
  reglages()
  return ns.db[nom]
end

local function marchand()
  if not courant then return end
  liste("aVendre")[courant.id] = true
  ns.dire(T.au_marchand:format(courant.lien))
  table.remove(file, idx)
  allerA(idx)
end

local function garder()
  if not courant then return end
  liste("garder")[courant.id] = true
  ns.dire(T.garde:format(courant.lien))
  table.remove(file, idx)
  allerA(idx)
end

local function depotPour(e, loc, n, h)
  local ok, d
  if e.commo then ok, d = pcall(C_AuctionHouse.CalculateCommodityDeposit, e.id, DUREES[h], n)
  else ok, d = pcall(C_AuctionHouse.CalculateItemDeposit, loc, DUREES[h], n) end
  return ok and tonumber(d) or nil
end

-- La durée : se vend bien : 8 h ; lent, rare ou inconnu : 24 h, sauf si le dépôt de 24 h mange plus de 30 % du gain.
local function choisirDuree(e, loc, n, gain)
  local v = reglages()
  if DUREES[v.duree] then return v.duree, depotPour(e, loc, n, v.duree), T.main end
  local p = valeur(e.id)
  local liq = p and p.liq or 0
  local h, raison
  if liq >= 3 then h, raison = 8, T.bien
  elseif liq == 2 then h, raison = 24, T.lent
  elseif liq == 1 then h, raison = 24, T.rare
  else h, raison = 24, T.inconnue end
  local depot = depotPour(e, loc, n, h)
  if h == 24 and depot and gain > 0 and depot > gain * 0.3 then
    h, raison = 8, T.depot_cher
    depot = depotPour(e, loc, n, h)
  end
  return h, depot, raison
end

function ForeverGold_Poster()
  if not (panneau and panneau:IsShown() and courant and courant.prix) or courant.sansPrix then return end
  local e = courant
  local loc = emplacementValide(e)
  if not loc then allerA(idx) return end
  local n = C_AuctionHouse.GetAvailablePostCount and C_AuctionHouse.GetAvailablePostCount(loc) or 1
  if not n or n < 1 then n = 1 end
  local duree = DUREES[e.duree] or DUREES[24]
  local ok, err
  if e.commo then ok, err = pcall(C_AuctionHouse.PostCommodity, loc, duree, n, e.prix)
  else ok, err = pcall(C_AuctionHouse.PostItem, loc, duree, n, nil, e.prix * n) end
  if not ok then ns.dire(T.echec:format(tostring(err))) return end
  ns.dire(T.poste:format(e.lien, n, argent(e.prix)))
  table.remove(file, idx)
  allerA(idx)
end

local function boutonPlat(parent, texte, largeur, action, aide)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(largeur, 24)
  b.fond = b:CreateTexture(nil, "BACKGROUND")
  b.fond:SetAllPoints()
  b.fond:SetColorTexture(1, 1, 1, 0.08)
  local lumiere = b:CreateTexture(nil, "HIGHLIGHT")
  lumiere:SetAllPoints()
  lumiere:SetColorTexture(1, 1, 1, 0.12)
  b:SetNormalFontObject("GameFontNormal")
  b:SetHighlightFontObject("GameFontHighlight")
  b:SetDisabledFontObject("GameFontDisable")
  b:SetText(texte)
  b:SetScript("OnClick", action)
  if aide then
    b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(aide); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  return b
end

local function creerPanneau()
  local p = CreateFrame("Frame", "ForeverGoldVente", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  p:SetSize(240, 240)
  p:SetFrameStrata("HIGH")
  if p.SetBackdrop then
    p:SetBackdrop({bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                   tile = true, tileSize = 16, edgeSize = 14, insets = {left = 3, right = 3, top = 3, bottom = 3}})
    p:SetBackdropColor(0.07, 0.05, 0.03, 0.94)
    p:SetBackdropBorderColor(0.9, 0.72, 0.36, 1)
  end
  p:Hide()
  p.titre = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.titre:SetPoint("TOPLEFT", 12, -10)
  local fermer = boutonPlat(p, "x", 22, function() p:Hide() end)
  fermer:SetPoint("TOPRIGHT", -4, -4)
  fermer.fond:Hide()
  p.icone = p:CreateTexture(nil, "ARTWORK")
  p.icone:SetSize(36, 36)
  p.icone:SetPoint("TOPLEFT", 12, -32)
  p.icone:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p.nom = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.nom:SetPoint("TOPLEFT", p.icone, "TOPRIGHT", 8, -2)
  p.nom:SetPoint("RIGHT", -12, 0)
  p.nom:SetJustifyH("LEFT")
  p.prix = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.prix:SetPoint("TOPLEFT", p.nom, "BOTTOMLEFT", 0, -4)
  p.prix:SetJustifyH("LEFT")
  p.details = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.details:SetPoint("TOPLEFT", p.icone, "BOTTOMLEFT", 0, -10)
  p.details:SetPoint("RIGHT", -12, 0)
  p.details:SetJustifyH("LEFT")
  p.details:SetTextColor(0.74, 0.67, 0.56)
  p.poster = boutonPlat(p, T.poster, 216, ForeverGold_Poster)
  p.poster:SetPoint("BOTTOM", 0, 38)
  p.poster.fond:SetColorTexture(0.85, 0.65, 0.2, 0.35)
  local passer = boutonPlat(p, T.passer, 68, ForeverGold_Passer, T.passer_aide)
  passer:SetPoint("BOTTOMLEFT", 12, 10)
  p.marchand = boutonPlat(p, T.marchand, 68, marchand, T.marchand_aide)
  p.marchand:SetPoint("BOTTOM", 0, 10)
  p.garder = boutonPlat(p, T.garder, 68, garder, T.garder_aide)
  p.garder:SetPoint("BOTTOMRIGHT", -12, 10)
  return p
end

local function texteDetails(lignes)
  local propre = {}
  for _, ligne in ipairs(lignes) do if ligne and ligne ~= "" then table.insert(propre, ligne) end end
  panneau.details:SetText(table.concat(propre, "\n"))
  local h = #propre > 0 and (panneau.details.GetStringHeight and panneau.details:GetStringHeight() or 14 * #propre) or 0
  panneau:SetHeight(78 + h + 12 + 72)
end

majPanneau = function()
  if not panneau then return end
  -- Sous le panneau du scan, sinon à droite de l'HV.
  panneau:ClearAllPoints()
  if ForeverGoldPanneau and ForeverGoldPanneau:IsShown() then
    panneau:SetPoint("TOPLEFT", ForeverGoldPanneau, "BOTTOMLEFT", 0, -6)
  elseif AuctionHouseFrame then
    panneau:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, -24)
  end
  panneau.titre:SetText("|cffe6b85cForever Gold|r  " .. string.format("|cffbcab8f%s  %d / %d|r", T.titre, math.min(idx, #file), #file))
  if not courant then
    panneau.icone:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    panneau.nom:SetText(#file == 0 and T.rien or T.fin)
    panneau.prix:SetText("")
    texteDetails({})
    panneau.poster:Disable()
    panneau.garder:Disable()
    panneau.marchand:Disable()
    return
  end
  local o = infoObjet(courant.id)
  panneau.icone:SetTexture(o and o.icone)
  panneau.nom:SetText(courant.lien)
  panneau.garder:Enable()
  panneau.marchand:Enable()
  if not courant.prix then
    panneau.prix:SetText("")
    texteDetails({T.recherche})
    panneau.poster:Disable()
    return
  end
  local loc = emplacementValide(courant)
  local n = loc and C_AuctionHouse.GetAvailablePostCount and C_AuctionHouse.GetAvailablePostCount(loc) or 1
  local p = valeur(courant.id)
  local gain = courant.prix * n * (1 - CUT) - (o and o.marchand or 0) * n
  local depot, raisonDuree
  if loc then courant.duree, depot, raisonDuree = choisirDuree(courant, loc, n, gain) end
  panneau.prix:SetText(argent(courant.prix) .. (n > 1 and string.format("  |cffbcab8fx%d|r", n) or ""))
  local lignes = {
    courant.source,
    p and T.valeur:format(argent(p.mv), p.source, argent(o and o.marchand or 0)) or nil,
    courant.duree and T.duree:format(courant.duree, raisonDuree, argent(depot or 0)) or nil,
    T.gain:format(gain > 0 and "|cff60ff60" or "|cffff6060", argent(math.max(0, gain))),
  }
  if depot and depot > 0 and (depot >= gain * 0.5 or (p and p.liq == 1)) then table.insert(lignes, T.risque) end
  texteDetails(lignes)
  if courant.sansPrix then panneau.poster:Disable() else panneau.poster:Enable() end
end

function ns.ouvrirVente()
  if not (C_AuctionHouse and ItemLocation and C_Container) then return end
  panneau = panneau or creerPanneau()
  construireFile()
  panneau:Show()
  allerA(1)
end
ns.fileVente = function() return file end      -- pour les tests

-- Actif par défaut ; RottenPlanner n'ouvre plus son panneau tant que celui-ci est actif.
ns.sur("ADDON_LOADED", function(nom)
  if nom ~= ADDON then return end
  ForeverGold = ForeverGold or {}
  ForeverGold.venteHV = reglages().actif
  ForeverGold.fileVente = ns.fileVente        -- lecture seule, pour les tests
end)
ns.sur("AUCTION_HOUSE_SHOW", function()
  if reglages().actif then C_Timer.After(0.6, ns.ouvrirVente) end
end)
ns.sur("AUCTION_HOUSE_CLOSED", function()
  recherche, courant = nil, nil
  if panneau then panneau:Hide() end
end)

-- /fg vente on|off, /fg marge N
function ns.commandeVente(texte)
  local v = reglages()
  local quoi, n = texte:match("^vente%s*(%a*)"), tonumber(texte:match("^marge%s+(%d+)"))
  if n then
    v.marge = n
    return ns.dire(T.marge:format(n))
  end
  if quoi == "on" or quoi == "off" then v.actif = (quoi == "on") end
  ForeverGold.venteHV = v.actif
  ns.dire(T.actif:format(v.actif and T.oui or T.non))
end

BINDING_HEADER_FOREVERGOLD = "Forever Gold"
BINDING_NAME_FOREVERGOLD_POSTER = FR and "Mettre en vente l'objet proposé (HV)" or "Post the suggested item (AH)"
BINDING_NAME_FOREVERGOLD_PASSER = FR and "Passer à l'objet suivant (HV)" or "Skip to the next item (AH)"
