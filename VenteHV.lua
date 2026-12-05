-- Forever Gold: the auction house selling helper (taken over from RottenPlanner/HV.lua on 03/12/2026: price and
-- selling features move to Forever Gold, using the prices from the player's own scan).
-- When the AH opens, a panel (below the scan panel) suggests items to sell one by one, with a price: under
-- the cheapest auction from other sellers that doesn't go below the floor (vendor price plus the margin, and
-- 70% of the value), those below it (dumped) ignored; 1 copper under for a commodity, in steps for an
-- item (like Auctionator); at most 150% of the value; with no competition, the value. The value: the player's last
-- scan, otherwise the site (Prix.lua). Duration by sell speed, 8 h if the 24 h deposit eats too much of the profit.
-- Which items: RottenPlanner's decision when it's installed ("hv": it knows quests, the account's professions
-- and the mule); otherwise a cautious rule (not bound, sells, earns more than at a vendor). The game requires
-- a click or key press per auction. While this panel is active, RottenPlanner's doesn't open
-- (ForeverGold.venteHV): never both.
local ADDON, ns = ...

local FR = GetLocale() == "frFR"
local T = FR and {
  titre = "Vente", poster = "Mettre en vente", passer = "Passer", passer_aide = "Objet suivant",
  marchand = "Marchand", marchand_aide = "Le vendre au prochain marchand", garder = "Garder", garder_aide = "Ne jamais le vendre",
  rien = "Rien de rentable à mettre en vente.", fin = "Fin de la liste.", recherche = "Recherche du prix à l'HV…",
  sous = "%s sous la moins chère (%s)", bradees = ", %d bradée(s) ignorée(s)", tres_chere = "HV très chère : 150 %% de la valeur",
  sous_plancher = "toutes les enchères sous le plancher : la valeur", sans_concurrence = "aucune concurrence : la valeur",
  muette = "HV muette : la valeur", sans_prix = "|cffff6060aucun prix connu ni enchère : à mettre en vente à la main|r",
  duree = "%d h  ·  dépôt %s", gain = "%s+%s|r de plus qu'au marchand", scan_age = "ton scan, il y a %s", hv_live = "prix de l'HV en direct",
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
  sous = "%s under the cheapest (%s)", bradees = ", %d dumped ignored", tres_chere = "AH very expensive: 150%% of value",
  sous_plancher = "every auction below the floor: value", sans_concurrence = "no competition: value",
  muette = "AH not answering: value", sans_prix = "|cffff6060no known price and no auction: post it by hand|r",
  duree = "%dh  ·  deposit %s", gain = "%s+%s|r more than at a vendor", scan_age = "your scan, %s ago", hv_live = "live AH price",
  risque = "|cffff6060Risky: the deposit is lost if it doesn't sell.|r", ton_scan = "your scan", site = "forevergold.dad",
  vite = "sells very fast", bien = "sells well", lent = "sells slowly", rare = "rarely sells", inconnue = "unknown speed",
  depot_cher = "24h deposit too high", main = "set by hand", poste = "%s x%d at %s each.", echec = "posting failed: %s",
  au_marchand = "%s will be sold at the next vendor.", garde = "%s: always kept.",
  actif = "AH selling helper: %s", oui = "on", non = "off (RottenPlanner's comes back if installed)",
  marge = "margin over vendor price: %d%%",
}

local DUREES = {[2] = 1, [8] = 2, [24] = 3}       -- 2 h, 8 h, 24 h: game index for PostItem / PostCommodity
local CUT = 0.05
local FRAIS = 2 * 3600       -- the player's own scan younger than this is the AH price; older, the AH is asked live
local ATTENTE_HV = 8         -- seconds to wait for the AH's answer (it's slow while the full scan runs), then...
local ESSAIS = 2             -- ... ask again, up to this many times, before falling back on the known value
local file, idx = {}, 0
local courant          -- {bag, slot, link, id, commodity, price, source, duration}
local recherche        -- the price search in progress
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

local function argent(c) return ns.argent(c) end

-- (name, link, quality, icon, vendor price, class) of an item.
local function infoObjet(id)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not f then return end
  local nom, lien, qualite, _, _, _, _, _, _, icone, marchand, classe = f(id)
  if nom then return {nom = nom, lien = lien, qualite = qualite, icone = icone, marchand = marchand or 0, classe = classe} end
end

-- An item's value: {mv, liq (speed 1 to 3, 0 unknown), source}.
local function valeur(id)
  local v, vitesse, source = ns.prix(id)
  if v and v > 0 then return {mv = v, liq = vitesse or 0, source = source == "scan" and T.ton_scan or T.site} end
end

-- Undercut for an item (not a commodity): Auctionator's steps (unit price in copper -> gap).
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

-- Items to suggest. With RottenPlanner, its decision (it knows quests, the account's professions, the mule); without
-- it: not bound, not kept, sells (or green and better gear) and earns more at the AH than at a vendor.
local CLASSES = {[2] = true, [3] = true, [4] = true, [7] = true, [9] = true, [15] = true}   -- weapon, gem, armor, trade goods, recipe, misc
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

-- The final price from other sellers' auctions (unit prices, cheapest first; nil: no answer from
-- the AH; empty list: no auctions).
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
      local source = T.sous:format(argent(e.commo and 1 or (suivie - px)), argent(suivie))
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

-- Commodity or not: asked again when the item is at hand (the status can be unknown while the item isn't loaded yet,
-- and a commodity then searched as an item got no usable answer: "no known price" with 16,000 on sale, 04/12/2026).
local function estCommodite(e, loc)
  local statut = loc and C_AuctionHouse.GetItemCommodityStatus(loc)
  if statut == Enum.ItemCommodityStatus.Commodity then e.commo = true
  elseif statut == Enum.ItemCommodityStatus.Item then e.commo = false end
  return e.commo
end

local function envoyer(r)
  -- The AH throttles queries (busy with the full scan, for instance): wait until it's ready.
  if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
    r.enAttente = true
    return
  end
  r.enAttente = nil
  pcall(C_AuctionHouse.SendSearchQuery, r.cle, {{sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false}}, true)
end

local function attendreReponse(r)
  C_Timer.After(ATTENTE_HV, function()
    if recherche ~= r or r.repondu then return end
    if r.essais < ESSAIS then
      r.essais = r.essais + 1
      envoyer(r)
      return attendreReponse(r)
    end
    -- Still no answer: the known value (older scan or site). A late answer still replaces it.
    r.e.prix, r.e.source = ns.fixerPrix(r.e, nil)
    majPanneau()
  end)
end

-- The price: the player's own scan if fresh (it IS what's at the AH), otherwise the AH right now.
local function chercherPrix(e)
  local loc = emplacementValide(e)
  if not loc then return end
  estCommodite(e, loc)
  local v, _, source, quand, mini = ns.prix(e.id)
  if source == "scan" and quand and GetServerTime() - quand < FRAIS then
    local autres = {}
    if mini and mini > 0 and mini < v then autres[1] = mini end
    autres[#autres + 1] = v
    e.prix, e.source = ns.fixerPrix(e, autres)
    e.origine = ns.ICONE.scan .. " " .. T.scan_age:format(ns.depuis(quand))
    return
  end
  e.origine = ns.ICONE.hv .. " " .. T.hv_live
  local cle = e.commo and C_AuctionHouse.MakeItemKey(e.id) or C_AuctionHouse.GetItemKeyFromItem(loc)
  local r = {e = e, cle = cle, essais = 1}
  recherche = r
  envoyer(r)
  attendreReponse(r)
end

local function repondre(e, autres)
  if recherche then recherche.repondu = true end
  recherche = nil
  e.prix, e.source = ns.fixerPrix(e, autres)
  majPanneau()
end

-- The answer is matched on the item only: a commodity can answer an item search and the other way round.
ns.sur("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  if not recherche or recherche.e.id ~= itemID then return end
  local e = recherche.e
  e.commo = true
  local autres = {}
  for i = 1, math.min(C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0, 50) do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    if r and r.unitPrice and (r.numOwnerItems or 0) < (r.quantity or 0) then table.insert(autres, r.unitPrice) end
  end
  repondre(e, autres)
end)

ns.sur("ITEM_SEARCH_RESULTS_UPDATED", function(cle)
  if not recherche or not cle or cle.itemID ~= recherche.e.id then return end
  local e = recherche.e
  local autres = {}
  for i = 1, math.min(C_AuctionHouse.GetNumItemSearchResults(cle) or 0, 50) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(cle, i)
    if r and not r.containsOwnerItems and r.buyoutAmount and r.buyoutAmount > 0 then
      table.insert(autres, math.floor(r.buyoutAmount / math.max(1, r.quantity or 1)))
    end
  end
  table.sort(autres)
  repondre(e, autres)
end)

ns.sur("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  if recherche and recherche.enAttente then envoyer(recherche) end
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

-- "Vendor" and "Keep" go to RottenPlanner's lists if it's there (its vendor selling uses them).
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

-- Duration: sells well: 8 h; slow, rare or unknown: 24 h, unless the 24 h deposit eats more than 30% of the profit.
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
  estCommodite(e, loc)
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
  -- How fast it sells: the bars, and in words when hovered.
  p.vitesse = CreateFrame("Frame", nil, p)
  p.vitesse:SetSize(22, 16)
  p.vitesse:SetPoint("TOPRIGHT", -12, -54)
  p.vitesse.barres = p.vitesse:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.vitesse.barres:SetPoint("RIGHT")
  p.vitesse:EnableMouse(true)
  p.vitesse:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(ns.T.vente[self.niveau or 0], 1, 1, 1)
    GameTooltip:Show()
  end)
  p.vitesse:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
  -- Below the scan panel, otherwise to the right of the AH.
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
    panneau.vitesse:Hide()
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
    panneau.vitesse:Hide()
    texteDetails({T.recherche})
    panneau.poster:Disable()
    return
  end
  local loc = emplacementValide(courant)
  local n = loc and C_AuctionHouse.GetAvailablePostCount and C_AuctionHouse.GetAvailablePostCount(loc) or 1
  local p = valeur(courant.id)
  panneau.vitesse.niveau = p and p.liq or 0
  panneau.vitesse.barres:SetText(ns.barres(panneau.vitesse.niveau))
  panneau.vitesse:Show()
  local gain = courant.prix * n * (1 - CUT) - (o and o.marchand or 0) * n
  local depot, raisonDuree
  if loc then courant.duree, depot, raisonDuree = choisirDuree(courant, loc, n, gain) end
  panneau.prix:SetText(argent(courant.prix) .. (n > 1 and string.format("  |cffbcab8fx%d|r", n) or ""))
  -- One idea per line, with an icon: where the price comes from, the value and vendor price, duration and deposit,
  -- what it earns over a vendor.
  local lignes = {
    (courant.origine or "") .. "  |cff8a8a8a" .. (courant.source or "") .. "|r",
    (p and (ns.ICONE.hv .. " " .. argent(p.mv) .. "     ") or "")
      .. ns.ICONE.marchand .. " " .. argent(o and o.marchand or 0),
    courant.duree and (ns.ICONE.duree .. " " .. T.duree:format(courant.duree, argent(depot or 0))) or nil,
    gain > 0 and T.gain:format("|cff60ff60", argent(gain)) or nil,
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
ns.fileVente = function() return file end      -- for tests

-- On by default; RottenPlanner doesn't open its panel while this one is active.
ns.sur("ADDON_LOADED", function(nom)
  if nom ~= ADDON then return end
  ForeverGold = ForeverGold or {}
  ForeverGold.venteHV = reglages().actif
  ForeverGold.fileVente = ns.fileVente        -- read only, for tests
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
