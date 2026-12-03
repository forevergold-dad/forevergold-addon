-- Forever Gold : les prix de l'hôtel des ventes du marché du perso, d'abord ceux de SON dernier scan (ce qu'il trouve
-- vraiment à son HV, sans attendre de synchro), sinon ceux du site (ForeverGold_Data.lua, déposé par la commande
-- d'installation) : choix de Dania, 03/12/2026.
--   ForeverGoldData = {v = 1, date = "...", marches = {["eu/rp/horde/faction"] = {maj = "...", prix = "id,valeur,vitesse;..."}}}
-- Valeur en cuivre ; vitesse de 1 (se vend rarement) à 3 (se vend bien), 0 si inconnue (le scan ne la connaît pas :
-- on prend celle du site). Seul le marché du perso est déplié en tables (quelques milliers d'objets).
local ADDON, ns = ...

local SCAN_VALABLE = 3 * 24 * 3600     -- au-delà, un scan du joueur est trop vieux : le site prend le relais

local site, scan, marcheCharge, scanQuand = {}, {}, nil, nil

-- Le dernier scan complet du joueur sur ce marché, s'il n'est pas trop vieux.
local function chargerScan(cle)
  scan, scanQuand = {}, nil
  local scans = ns.db and ns.db.scans or {}
  for k = #scans, 1, -1 do
    local s = scans[k]
    if s.marche == cle and not s.partiel and type(s.donnees) == "string" then
      if GetServerTime() - (s.t or 0) > SCAN_VALABLE then return end
      for id, mini, typique in s.donnees:gmatch("(%d+),(%d+),(%d+),%d+,%d+") do
        scan[tonumber(id)] = {tonumber(typique), tonumber(mini)}
      end
      scanQuand = s.t
      return
    end
  end
end

function ns.chargerPrix(cle)
  site, marcheCharge = {}, cle
  local donnees = type(ForeverGoldData) == "table" and ForeverGoldData.marches
  local m = donnees and cle and donnees[cle]
  if type(m) == "table" and type(m.prix) == "string" then
    for id, valeur, vitesse in m.prix:gmatch("(%d+),(%d+),(%d)") do
      site[tonumber(id)] = {tonumber(valeur), tonumber(vitesse)}
    end
  end
  chargerScan(cle)
end

-- Un nouveau scan terminé sur le marché chargé : ses prix servent tout de suite.
function ns.scanTermine(cle)
  if cle and cle == marcheCharge then chargerScan(cle) end
end

-- (valeur en cuivre, vitesse, source « scan » ou « site », heure du scan, prix le plus bas) d'un objet, ou nil.
function ns.prix(id)
  if not id then return end
  local s, w = scan[id], site[id]
  if s then return s[1], w and w[2] or 0, "scan", scanQuand, s[2] end
  if w then return w[1], w[2], "site" end
end

function ns.datePrix()
  local morceaux = {}
  if scanQuand then morceaux[#morceaux + 1] = ns.T.ton_scan .. " " .. date("%d/%m %H:%M", scanQuand) end
  local donnees = type(ForeverGoldData) == "table" and ForeverGoldData.marches
  local m = donnees and marcheCharge and donnees[marcheCharge]
  if m then morceaux[#morceaux + 1] = ns.SITE .. " " .. tostring(m.maj or ForeverGoldData.date or "?") end
  if #morceaux > 0 then return ns.nomMarche(marcheCharge) .. " : " .. table.concat(morceaux, ", ") end
end

-- Pour les autres addons (RottenPlanner pendant la transition) : ForeverGold.prix(objet) donne la même chose.
ForeverGold = ForeverGold or {}
ForeverGold.prix = function(id) return ns.prix(id) end
