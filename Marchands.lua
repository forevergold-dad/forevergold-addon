-- Forever Gold : ce que vendent les marchands, au vrai prix du serveur Forever. Les fichiers du client donnent un prix
-- d'achat, mais pas forcément celui que demande le serveur, et la liste des marchands de WoW Classic n'est pas celle
-- de Forever (un joueur l'a signalé le 03/12/2026). À chaque ouverture d'un marchand : chaque objet vendu contre de
-- l'or, son prix, la taille du lot et le stock limité éventuel. Envoyé avec les scans ; le site s'en sert à la place
-- des fichiers du jeu. Le PNJ n'est connu que par son numéro ; rien sur le joueur.
local ADDON, ns = ...

local GARDES = 300          -- marchands gardés (le dernier relevé de chacun)

-- (prix du lot en cuivre, taille du lot, stock (-1 : illimité), coût en monnaie spéciale ?)
local function article(i)
  local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
  if type(info) == "table" then
    return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost or info.extendedCost
  end
  if GetMerchantItemInfo then   -- l'ancienne fonction, si le client l'a encore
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
  -- Les plus anciens partent au-delà de GARDES marchands.
  local tous = {}
  for id, m in pairs(db.marchands) do tous[#tous + 1] = {id, m.t or 0} end
  if #tous > GARDES then
    table.sort(tous, function(a, b) return a[2] < b[2] end)
    for k = 1, #tous - GARDES do db.marchands[tous[k][1]] = nil end
  end
end

-- Ce que les marchands RACHÈTENT : le prix de vente au marchand des fichiers du jeu n'est peut-être pas celui que paie
-- le serveur Forever (demande de Dania, 04/12/2026). Le vrai prix se lit dans la liste de rachat du marchand (les
-- objets que le joueur vient de vendre, avec ce qu'il en a reçu) : {objet = {p = prix unitaire payé, c = prix des
-- fichiers du jeu, t, r = région}}. Le site compare les deux.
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

-- La liste du marchand arrive juste après l'ouverture : on la lit un instant plus tard. La liste de rachat change à
-- chaque vente (MERCHANT_UPDATE).
ns.sur("MERCHANT_SHOW", function()
  C_Timer.After(0.5, releve)
  C_Timer.After(0.5, releveRachats)
end)
ns.sur("MERCHANT_UPDATE", function()
  if MerchantFrame and MerchantFrame:IsShown() then releveRachats() end
end)
