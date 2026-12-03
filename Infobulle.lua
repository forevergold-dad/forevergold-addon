-- Forever Gold : le prix de l'hôtel des ventes du marché du perso dans l'infobulle des objets, avec sa vitesse de
-- vente et le prix chez le marchand (pour une pile : le total, et l'unité entre parenthèses).
local ADDON, ns = ...

local function argent(cuivre)
  if GetCoinTextureString then return GetCoinTextureString(cuivre) end
  return string.format("%dg %ds %dc", cuivre / 10000, (cuivre / 100) % 100, cuivre % 100)
end

local VITESSES = {[1] = "|cffff7f50", [2] = "|cffffd27a", [3] = "|cff7fe07f"}

local function depuis(t)
  local s = math.max(0, GetServerTime() - (t or 0))
  if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min" end
  if s < 86400 then return math.floor(s / 3600) .. " h" end
  return math.floor(s / 86400) .. " j"
end

function ns.lignesPrix(id, nombre)
  nombre = (nombre and nombre > 1) and nombre or 1
  local lignes = {}
  local valeur, vitesse, source, quand, mini = ns.prix(id)
  if valeur and valeur > 0 then
    local texte = argent(valeur * nombre) .. (nombre > 1 and ("  (" .. argent(valeur) .. ")") or "")
    local vente = ns.T.vente[vitesse or 0]
    lignes[#lignes + 1] = {ns.T.hv .. (vente and (" " .. VITESSES[vitesse] .. vente .. "|r") or ""), texte}
    -- D'où vient ce prix : le dernier scan du joueur (et le moins cher vu), ou le site.
    local origine = source == "scan" and ns.T.src_scan:format(depuis(quand)) or ns.T.src_site
    if source == "scan" and mini and mini < valeur then origine = origine .. " · " .. ns.T.le_moins_cher:format(argent(mini)) end
    lignes[#lignes + 1] = {"|cff999999" .. origine .. "|r"}
  end
  -- Le client Forever n'a plus GetItemInfo en global (rangé dans C_Item, comme le WoW moderne) : erreur en jeu le 03/12/2026.
  local infos = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local marchand = infos and select(11, infos(id))
  if marchand and marchand > 0 then
    lignes[#lignes + 1] = {ns.T.marchand, argent(marchand * nombre)}
  end
  return lignes
end

local function ajouter(infobulle, id, nombre)
  if not id or infobulle.foreverGoldFait == id then return end
  infobulle.foreverGoldFait = id
  local lignes = ns.lignesPrix(id, nombre)
  if #lignes == 0 then return end
  for _, l in ipairs(lignes) do
    if l[2] then infobulle:AddDoubleLine("|cffe6b85c" .. l[1] .. "|r", l[2], 1, 1, 1, 1, 1, 1)
    else infobulle:AddLine(l[1]) end
  end
  infobulle:Show()
end

local function nombreSurvole(infobulle)
  local proprio = infobulle.GetOwner and infobulle:GetOwner()
  local f = proprio and proprio.GetParent and proprio:GetParent()
  if proprio and f and f.GetID and proprio.GetID and C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(f:GetID(), proprio:GetID())
    if type(info) == "table" then return info.stackCount end
  end
end

-- Les clients récents passent par TooltipDataProcessor, les plus anciens par OnTooltipSetItem.
for _, infobulle in ipairs({GameTooltip, ItemRefTooltip}) do
  if infobulle then infobulle:HookScript("OnTooltipCleared", function(self) self.foreverGoldFait = nil end) end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(infobulle, donnees)
    if infobulle ~= GameTooltip and infobulle ~= ItemRefTooltip then return end
    ajouter(infobulle, donnees and donnees.id, nombreSurvole(infobulle))
  end)
else
  for _, infobulle in ipairs({GameTooltip, ItemRefTooltip}) do
    if infobulle then
      infobulle:HookScript("OnTooltipSetItem", function(self)
        local _, lien = self:GetItem()
        ajouter(self, lien and tonumber(lien:match("item:(%d+)")), nombreSurvole(self))
      end)
    end
  end
end
