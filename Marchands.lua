-- Forever Gold: what vendors sell, at the Forever server's real price. The client files give a buy price, but not
-- necessarily the one the server asks, and WoW Classic's vendor lists are not Forever's (a player reported it on
-- 03/12/2026). Each time a vendor is opened: every item sold for gold, its price, stack size and limited stock if
-- any. Sent with the scans; the site uses it instead of the game files.
-- The NPC is only known by its ID; nothing about the player.
local ADDON, ns = ...

local GARDES = 300          -- vendors kept (the latest reading of each)

-- (stack price in copper, stack size, stock (-1: unlimited), costs a special currency?)
local function article(i)
  local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
  if type(info) == "table" then
    return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost or info.extendedCost
  end
  if GetMerchantItemInfo then   -- the old function, if the client still has it
    local _, _, prix, lot, dispo, _, _, special = GetMerchantItemInfo(i)
    return prix, lot, dispo, special
  end
end

local function releve()
  local pnj = tonumber(((UnitGUID("npc") or ""):match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")))
  local nombre = (C_MerchantFrame and C_MerchantFrame.GetNumItems and C_MerchantFrame.GetNumItems())
                 or (GetMerchantNumItems and GetMerchantNumItems()) or 0
  if not pnj or nombre == 0 then return end
  local lignes = {}
  for i = 1, nombre do
    local objet = GetMerchantItemID and GetMerchantItemID(i)
    local prix, lot, dispo, special = article(i)
    if objet and prix and prix > 0 and not special then
      lignes[#lignes + 1] = objet .. "," .. prix .. "," .. (lot or 1) .. "," .. (dispo or -1)
    end
  end
  if #lignes == 0 then return end
  local db = ns.db
  db.marchands = db.marchands or {}
  db.marchands[pnj] = {t = GetServerTime(), region = ns.region(), objets = table.concat(lignes, ";")}
  -- The oldest go beyond GARDES vendors.
  local tous = {}
  for id, m in pairs(db.marchands) do tous[#tous + 1] = {id, m.t or 0} end
  if #tous > GARDES then
    table.sort(tous, function(a, b) return a[2] < b[2] end)
    for k = 1, #tous - GARDES do db.marchands[tous[k][1]] = nil end
  end
end

-- What vendors BUY: the vendor sell price in the game files may not be what the Forever server pays
-- (added on 04/12/2026). The real price is in the vendor's buyback list (the items the player just
-- sold, with what they got for them): {item = {p = unit price paid, c = price in the game
-- files, t, r = region}}. The site compares the two.
local RACHATS_GARDES = 3000

local function idDuLien(lien)
  return tonumber((lien or ""):match("item:(%d+)"))
end

local function releveRachats()
  local nombre = GetNumBuybackItems and GetNumBuybackItems() or 0
  if nombre == 0 then return end
  local db = ns.db
  db.rachats = db.rachats or {}
  local maintenant, region, ajoutes = GetServerTime(), ns.region(), 0
  for i = 1, nombre do
    local objet = idDuLien(GetBuybackItemLink and GetBuybackItemLink(i))
    local _, _, prix, quantite = GetBuybackItemInfo(i)
    if objet and prix and prix > 0 and (quantite or 0) > 0 then
      local fichiers = select(11, C_Item.GetItemInfo(objet))
      local avant = db.rachats[objet]
      if not avant then ajoutes = ajoutes + 1 end
      db.rachats[objet] = {p = math.floor(prix / quantite + 0.5), c = fichiers or -1, t = maintenant, r = region}
    end
  end
  if ajoutes == 0 then return end
  local tous = {}
  for id, r in pairs(db.rachats) do tous[#tous + 1] = {id, r.t or 0} end
  if #tous > RACHATS_GARDES then
    table.sort(tous, function(a, b) return a[2] < b[2] end)
    for k = 1, #tous - RACHATS_GARDES do db.rachats[tous[k][1]] = nil end
  end
end
ns.releveRachats = releveRachats

-- The vendor's list arrives just after opening: it is read a moment later. The buyback list changes with
-- each sale (MERCHANT_UPDATE).
ns.sur("MERCHANT_SHOW", function()
  C_Timer.After(0.5, releve)
  C_Timer.After(0.5, releveRachats)
end)
ns.sur("MERCHANT_UPDATE", function()
  if MerchantFrame and MerchantFrame:IsShown() then releveRachats() end
end)
