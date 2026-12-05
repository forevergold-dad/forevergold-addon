-- Forever Gold: the auction house price on the character's market in item tooltips, with how fast it sells and
-- the vendor price (for a stack: the total, and the unit price in brackets).
local ADDON, ns = ...

local function argent(c) return ns.argent(c) end

-- Two lines, read at a glance (an addon must be visual, not a book):
--   [AH icon] AH [speed bars] [scan icon] 12 min         1g 20s (12s)
--   [vendor icon] Vendor                                  13c
-- The bars: how fast it sells (Shift shows it in words). The small icon and age: the player's own scan, or the site.
function ns.lignesPrix(id, nombre)
  nombre = (nombre and nombre > 1) and nombre or 1
  local lignes = {}
  local valeur, vitesse, source, quand = ns.prix(id)
  if valeur and valeur > 0 then
    local origine = source == "scan" and (ns.ICONE.scan .. " " .. ns.depuis(quand)) or (ns.ICONE.site .. " " .. ns.T.src_site)
    -- A tooltip can't be hovered (it follows the mouse): Shift shows what the bars mean.
    local libelle = IsShiftKeyDown and IsShiftKeyDown() and (" |cffd0d0d0" .. ns.T.vente[vitesse or 0] .. "|r") or ""
    local gauche = ns.ICONE.hv .. " " .. ns.T.hv .. "  " .. ns.barres(vitesse) .. libelle .. "  |cff8a8a8a" .. origine .. "|r"
    local droite = argent(valeur * nombre) .. (nombre > 1 and ("  |cff8a8a8a(" .. argent(valeur) .. ")|r") or "")
    lignes[#lignes + 1] = {gauche, droite}
  end
  -- The Forever client no longer has a global GetItemInfo (moved to C_Item, as in modern WoW): in-game error on 03/12/2026.
  local infos = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local marchand = infos and select(11, infos(id))
  if marchand and marchand > 0 then
    lignes[#lignes + 1] = {ns.ICONE.marchand .. " " .. ns.T.marchand, argent(marchand * nombre)}
  end
  return lignes
end

local function ajouter(infobulle, id, nombre)
  if not id or infobulle.foreverGoldFait == id then return end
  infobulle.foreverGoldFait = id
  local lignes = ns.lignesPrix(id, nombre)
  if #lignes == 0 then return end
  for _, l in ipairs(lignes) do
    infobulle:AddDoubleLine(l[1], l[2], 0.9, 0.72, 0.36, 1, 1, 1)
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

-- Recent clients go through TooltipDataProcessor, older ones through OnTooltipSetItem.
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
