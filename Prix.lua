-- Forever Gold: auction house prices on the character's market, first from THEIR last scan (what they really find
-- at their AH, no sync needed), otherwise from the site (ForeverGold_Data.lua, written by the install command).
-- Decided on 03/12/2026.
--   ForeverGoldData = {v = 1, date = "...", marches = {["eu/rp/horde/faction"] = {maj = "...", prix = "id,value,speed;..."}}}
-- Value in copper; speed from 1 (rarely sells) to 3 (sells well), 0 if unknown (a scan doesn't know it: the
-- site's is used). Only the character's market is unpacked into tables (a few thousand items).
local ADDON, ns = ...

local SCAN_VALABLE = 3 * 24 * 3600     -- beyond this, the player's scan is too old: the site takes over

local site, scan, marcheCharge, scanQuand = {}, {}, nil, nil

-- The player's last full scan on this market, if it isn't too old.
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

-- The site's prices for a market. The site has no neutral-AH prices: near Booty Bay, Gadgetzan or Everlook, the
-- player's faction prices stand in.
local function marcheDuSite(cle)
  local donnees = type(ForeverGoldData) == "table" and ForeverGoldData.marches
  if not donnees or not cle then return end
  if donnees[cle] then return donnees[cle] end
  if cle:match("/neutral$") then
    local faction = (UnitFactionGroup("player") or ""):lower()
    return donnees[(cle:gsub("/neutral$", "/" .. faction .. "/faction"))]
  end
end

-- The market can change without a loading screen (walking into Booty Bay's neutral AH): follow it.
local function suivreMarche()
  local cle = ns.marche()
  if cle and cle ~= marcheCharge then ns.chargerPrix(cle) end
end

function ns.chargerPrix(cle)
  site, marcheCharge = {}, cle
  local m = marcheDuSite(cle)
  if type(m) == "table" and type(m.prix) == "string" then
    for id, valeur, vitesse in m.prix:gmatch("(%d+),(%d+),(%d)") do
      site[tonumber(id)] = {tonumber(valeur), tonumber(vitesse)}
    end
  end
  chargerScan(cle)
end

-- A new scan finished on the loaded market: its prices are used right away.
function ns.scanTermine(cle)
  if cle and cle == marcheCharge then chargerScan(cle) end
end

-- (value in copper, speed, source "scan" or "site", scan time, lowest price) of an item, or nil.
function ns.prix(id)
  if not id then return end
  suivreMarche()
  local s, w = scan[id], site[id]
  if s then return s[1], w and w[2] or 0, "scan", scanQuand, s[2] end
  if w then return w[1], w[2], "site" end
end

function ns.datePrix()
  suivreMarche()
  local morceaux = {}
  if scanQuand then morceaux[#morceaux + 1] = ns.T.ton_scan .. " " .. date("%d/%m %H:%M", scanQuand) end
  local m = marcheDuSite(marcheCharge)
  if m then morceaux[#morceaux + 1] = ns.SITE .. " " .. tostring(m.maj or ForeverGoldData.date or "?") end
  if #morceaux > 0 then return ns.nomMarche(marcheCharge) .. " : " .. table.concat(morceaux, ", ") end
end

-- For other addons (RottenPlanner during the transition): ForeverGold.prix(item) returns the same.
ForeverGold = ForeverGold or {}
ForeverGold.prix = function(id) return ns.prix(id) end
