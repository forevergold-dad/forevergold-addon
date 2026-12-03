-- Forever Gold : les prix apportés par l'appli de synchronisation dans ForeverGold_Data.lua.
-- ForeverGoldData = {v = 1, date = "...", marches = {["eu/rp/horde/faction"] = {maj = "...", prix = "id,valeur,vitesse;..."}}}
-- valeur en cuivre, vitesse de 1 (se vend rarement) à 3 (se vend bien), 0 si inconnue. Seul le marché du perso est
-- déplié en table, au chargement (quelques milliers d'objets).
local ADDON, ns = ...

local prix, marcheCharge = {}, nil

function ns.chargerPrix(cle)
  prix, marcheCharge = {}, nil
  local donnees = type(ForeverGoldData) == "table" and ForeverGoldData.marches
  local m = donnees and cle and donnees[cle]
  if type(m) ~= "table" or type(m.prix) ~= "string" then return end
  for id, valeur, vitesse in m.prix:gmatch("(%d+),(%d+),(%d)") do
    prix[tonumber(id)] = {tonumber(valeur), tonumber(vitesse)}
  end
  marcheCharge = cle
end

-- (valeur en cuivre, vitesse) d'un objet sur le marché du perso, ou nil.
function ns.prix(id)
  local p = id and prix[id]
  if p then return p[1], p[2] end
end

function ns.datePrix()
  local donnees = type(ForeverGoldData) == "table" and ForeverGoldData.marches
  local m = donnees and marcheCharge and donnees[marcheCharge]
  if m then return ns.nomMarche(marcheCharge) .. ", " .. tostring(m.maj or ForeverGoldData.date or "?") end
end
