-- Forever Mobile - Parches: los últimos hotfixes y notas oficiales de WoW Forever
-- Los descarga el Companion de los foros de Blizzard (fotos\ForeverMobileParches.lua); WoW no deja a los addons
-- entrar en internet, así que se ven al entrar al juego o tras /reload.
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "Parches", "Interface\\Icons\\INV_Scroll_03", "patches" })

local function Data()
  local d = ForeverMobile_Parches
  if type(d) ~= "table" or type(d.list) ~= "table" then return nil end
  return d
end

local function Seen()
  M.db.patchSeen = M.db.patchSeen or {}
  return M.db.patchSeen
end

local function IsNew(p)
  return Seen()[p.id] ~= p.stamp
end

-- "2026-11-25" -> fecha corta en el idioma elegido
local function ShortDate(iso)
  local y, m, d = tostring(iso or ""):match("(%d+)%-(%d+)%-(%d+)")
  if not y then return iso or "" end
  return string.format("%02d/%02d/%04d", tonumber(d), tonumber(m), tonumber(y))
end

-- texto del foro: "## " son títulos y "• " elementos de lista
local function Pretty(text)
  local out = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line:sub(1, 3) == "## " then
      out[#out + 1] = "\n|cffd9a638" .. line:sub(4) .. "|r"
    elseif line:sub(1, 4) == "\226\128\162 " then
      out[#out + 1] = "  |cff9fe0c8\226\128\162|r " .. line:sub(5)
    else
      out[#out + 1] = line
    end
  end
  return table.concat(out, "\n")
end

------------------------------------------------------------
-- Lista
------------------------------------------------------------
local function BuildList()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("patches", true)
  H.Header(scr, L["Parches de Forever"], "home")
  H.Scroll(scr, H.HEADER + 22)
  local upd = H.Text(scr, 9, 0.6, 0.62, 0.66, "CENTER")
  upd:SetPoint("TOP", 0, -(H.HEADER + 6))
  upd:SetWidth(SW - 20)
  local empty = H.EmptyText(scr, "")
  scr.rows = {}

  function scr:Refresh()
    local d = Data()
    for _, r in ipairs(self.rows) do r:Hide() end
    if not d or #d.list == 0 then
      upd:SetText("")
      empty:SetText(L["Aquí salen los últimos parches y hotfixes oficiales de WoW Forever.\n\nLos descarga el Companion de Forever Mobile desde los foros de Blizzard. Instálalo (github.com/Mysclaw/ForeverMobile) y entra de nuevo al juego."])
      empty:Show()
      return
    end
    empty:Hide()
    upd:SetText(L["Consultado: "] .. date("%d/%m %H:%M", d.at or 0) .. "  ·  " .. L["se actualiza al entrar o con /reload"])
    local y = 0
    for i, p in ipairs(d.list) do
      local r = self.rows[i]
      if not r then
        r = CreateFrame("Button", nil, self.scroll.child)
        r:SetSize(SW, 58)
        r.bg = H.Tex(r, "BACKGROUND", 0.12, 0.13, 0.16, 1)
        r.bg:SetPoint("TOPLEFT", 8, -2)
        r.bg:SetPoint("BOTTOMRIGHT", -8, 2)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(r.bg)
        hl:SetColorTexture(1, 1, 1, 0.07)
        r.ic = r:CreateTexture(nil, "ARTWORK")
        r.ic:SetSize(32, 32)
        r.ic:SetPoint("LEFT", 16, 0)
        r.ic:SetTexture("Interface\\Icons\\INV_Scroll_03")
        r.title = H.Text(r, 11, 1, 0.93, 0.8)
        r.title:SetPoint("TOPLEFT", 56, -10)
        r.title:SetWidth(SW - 90)
        r.title:SetWordWrap(true)
        r.title:SetMaxLines(2)
        r.date = H.Text(r, 9, 0.6, 0.62, 0.66)
        r.date:SetPoint("BOTTOMLEFT", 56, 8)
        r.new = H.Circle(r, 9, "OVERLAY")
        r.new:SetPoint("RIGHT", -18, 0)
        r.new:SetVertexColor(0.85, 0.65, 0.22)
        self.rows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -y)
      r.title:SetText(p.title)
      r.date:SetText(ShortDate(p.date) .. (IsNew(p) and ("  ·  |cffd9a638" .. L["Nuevo"] .. "|r") or ""))
      r.new:SetShown(IsNew(p))
      r:SetScript("OnClick", function() UI:Show("patch", p) end)
      r:Show()
      y = y + 60
    end
    self.scroll.child:SetHeight(y + 10)
  end
end

------------------------------------------------------------
-- Un parche entero
------------------------------------------------------------
local CHUNK = 3500

local function BuildDetail()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("patch", true)
  local h = H.Header(scr, "", "patches")
  scr.header = h
  H.Scroll(scr)
  local c = scr.scroll.child
  scr.title = H.Text(c, 13, 1, 0.93, 0.8)
  M:ApplyTitleFont(scr.title, 14, "")
  scr.title:SetPoint("TOPLEFT", 12, -10)
  scr.title:SetWidth(SW - 24)
  scr.meta = H.Text(c, 9, 0.6, 0.62, 0.66)
  scr.meta:SetPoint("TOPLEFT", scr.title, "BOTTOMLEFT", 0, -4)
  -- enlace para copiarlo y abrirlo fuera del juego
  local link = CreateFrame("EditBox", nil, c, "InputBoxTemplate")
  link:SetSize(SW - 30, 18)
  link:SetAutoFocus(false)
  link:SetFontObject("GameFontHighlightSmall")
  link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  link:SetScript("OnTextChanged", function(self, user) if user then self:SetText(self.url or ""); self:HighlightText() end end)
  scr.link = link
  scr.parts = {}

  function scr:OnOpen(p)
    self.p = p
  end

  function scr:Refresh()
    local p = self.p
    if not p then return end
    self.header.title:SetText(L["Parche"])
    self.title:SetText(p.title)
    self.meta:SetText(ShortDate(p.date) .. "  ·  " .. L["Texto oficial de Blizzard (en inglés)"])
    link.url = p.url
    link:SetText(p.url or "")
    link:ClearAllPoints()
    link:SetPoint("TOPLEFT", self.meta, "BOTTOMLEFT", 4, -6)
    -- el texto va en trozos: una sola línea de texto muy larga no se dibuja bien
    local text = Pretty(p.text or "")
    local pieces, pos = {}, 1
    while pos <= #text do
      local stop = math.min(#text, pos + CHUNK)
      if stop < #text then
        local nl = text:find("\n", stop, true)
        stop = nl or #text
      end
      pieces[#pieces + 1] = text:sub(pos, stop)
      pos = stop + 1
    end
    for _, f in ipairs(self.parts) do f:Hide() end
    local prev, total = link, 0
    for i, piece in ipairs(pieces) do
      local f = self.parts[i]
      if not f then
        f = H.Text(c, 10, 0.85, 0.87, 0.9)
        f:SetWidth(SW - 24)
        f:SetJustifyH("LEFT")
        f:SetSpacing(2)
        self.parts[i] = f
      end
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and -4 or 0, i == 1 and -10 or 0)
      f:SetText(piece)
      f:Show()
      total = total + f:GetStringHeight()
      prev = f
    end
    c:SetHeight(total + 120)
    self.scroll:SetVerticalScroll(0)
    Seen()[p.id] = p.stamp
  end
end

------------------------------------------------------------
-- Aviso al entrar si hay algo nuevo
------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  C_Timer.After(12, function()
    local d = Data()
    if not d or not M.db then return end
    local first = d.list[1]
    if first and IsNew(first) and M.Toast then
      M:Toast(L["Nuevo parche de WoW Forever: "] .. first.title)
    end
  end)
end)

table.insert(UI.extra, BuildList)
table.insert(UI.extra, BuildDetail)
