-- Forever Gold : le petit panneau accroché à droite de la fenêtre de l'hôtel des ventes. Il montre le marché, l'état
-- du scan (attente, demande, lecture avec sa barre de progression, terminé) et ce qu'il faut faire ensuite.
local ADDON, ns = ...

local LARGEUR = 240
local COULEURS = {normal = {1, 0.82, 0}, ok = {0.5, 0.88, 0.5}, attention = {1, 0.62, 0.25}, erreur = {1, 0.35, 0.3},
                  doux = {0.7, 0.7, 0.7}}
local COCHE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t "
local panneau

local function creer()
  local hv = AuctionHouseFrame
  if not hv then return nil end
  local f = CreateFrame("Frame", "ForeverGoldPanneau", hv, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(LARGEUR, 130)
  f:SetPoint("TOPLEFT", hv, "TOPRIGHT", 6, -24)
  if f.SetBackdrop then
    f:SetBackdrop({bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                   tile = true, tileSize = 16, edgeSize = 14, insets = {left = 3, right = 3, top = 3, bottom = 3}})
    f:SetBackdropColor(0.07, 0.05, 0.03, 0.94)
    f:SetBackdropBorderColor(0.9, 0.72, 0.36, 1)
  end
  f.titre = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.titre:SetPoint("TOPLEFT", 12, -10)
  f.titre:SetText("|cffe6b85cForever Gold|r")
  -- Le marché sur sa propre ligne (à côté du titre, il le chevauchait avec les polices du jeu).
  f.marche = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.marche:SetPoint("TOPLEFT", 12, -28)
  f.marche:SetTextColor(0.75, 0.75, 0.75)
  f.etat = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.etat:SetPoint("TOPLEFT", 12, -46)
  f.etat:SetWidth(LARGEUR - 24)
  f.etat:SetJustifyH("LEFT")
  f.barre = CreateFrame("StatusBar", nil, f)
  f.barre:SetSize(LARGEUR - 24, 14)
  f.barre:SetPoint("TOPLEFT", f.etat, "BOTTOMLEFT", 0, -8)
  f.barre:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  f.barre:SetStatusBarColor(0.9, 0.72, 0.36)
  f.barre:SetMinMaxValues(0, 100)
  f.fondBarre = f.barre:CreateTexture(nil, "BACKGROUND")
  f.fondBarre:SetAllPoints()
  f.fondBarre:SetColorTexture(0, 0, 0, 0.5)
  f.pour = f.barre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.pour:SetPoint("CENTER")
  f.bas = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.bas:SetWidth(LARGEUR - 24)
  f.bas:SetJustifyH("LEFT")
  return f
end

-- etat : {texte, couleur, valeur (0 à 100, nil = pas de barre), bas, basCouleur}
function ns.panneau(etat)
  panneau = panneau or creer()
  if not panneau then return end
  panneau.marche:SetText(ns.nomMarche(ns.marche()))
  local c = COULEURS[etat.couleur or "normal"]
  panneau.etat:SetText(etat.texte or "")
  panneau.etat:SetTextColor(c[1], c[2], c[3])
  if etat.valeur then
    panneau.barre:Show()
    panneau.barre:SetValue(etat.valeur)
    panneau.pour:SetText(math.floor(etat.valeur) .. " %")
  else
    panneau.barre:Hide()
  end
  local b = COULEURS[etat.basCouleur or "doux"]
  panneau.bas:SetText(etat.bas or "")
  panneau.bas:SetTextColor(b[1], b[2], b[3])
  -- Chaque ligne sous la précédente, et le panneau à la hauteur de ce qu'il contient (un texte sur deux lignes ne
  -- déborde plus).
  panneau.bas:ClearAllPoints()
  panneau.bas:SetPoint("TOPLEFT", etat.valeur and panneau.barre or panneau.etat, "BOTTOMLEFT", 0, -8)
  local function haut(texte) return texte.GetStringHeight and texte:GetStringHeight() or 14 end
  panneau:SetHeight(46 + haut(panneau.etat) + (etat.valeur and 22 or 0) + 8 + (etat.bas and haut(panneau.bas) or 0) + 14)
  panneau:Show()
end

-- Le dernier scan, pour la ligne du bas : « Dernier scan 14:32 · 4 812 objets ».
function ns.resumeDernier()
  local d = ns.db and ns.db.scans[#ns.db.scans]
  if not d then return ns.T.p_jamais end
  return ns.T.p_dernier:format(date("%H:%M", d.t), d.objets)
end

ns.COCHE = COCHE
