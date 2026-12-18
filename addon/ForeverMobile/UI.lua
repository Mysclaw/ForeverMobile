-- Forever Mobile - interfaz del móvil
local ADDON, M = ...
local L = M.L
local UI = { screens = {}, extra = {} }
M.UI = UI
UI.homeApps = {
  { "Mensajes", "Interface\\Icons\\INV_Misc_Note_01", "chats", "correo" },
  { "Contactos", "Interface\\Icons\\INV_Misc_GroupNeedMore", "contacts", "amigos" },
  { "Llamadas", "Interface\\Icons\\INV_Misc_PocketWatch_01", "recents" },
  { "Cámara", "Interface\\Icons\\INV_Misc_Spyglass_02", "camera" },
  { "Galería", "Interface\\Icons\\INV_Misc_Book_09", "gallery" },
  { "Ajustes", "Interface\\Icons\\INV_Misc_Gear_01", "settings", "ajustes" },
}

local W, H = 356, 658            -- cuerpo del móvil (carcasa gnómica)
local SW, SH = 276, 532          -- pantalla
local TOPBAR = 20                -- barra de estado
local HEADER = 38                -- cabecera de cada app
local ROW_H = 56
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local SKIN = "Interface\\AddOns\\ForeverMobile\\skin\\"
local SCREEN_X, SCREEN_Y = 28.5, -61.8    -- hueco de la pantalla dentro de la carcasa
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local DAYS = { "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado" }
local MONTHS = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio",
                 "agosto", "septiembre", "octubre", "noviembre", "diciembre" }
local PALETTE = {
  { 0.90, 0.36, 0.36 }, { 0.36, 0.62, 0.90 }, { 0.40, 0.78, 0.48 }, { 0.92, 0.66, 0.30 },
  { 0.70, 0.45, 0.88 }, { 0.30, 0.75, 0.78 }, { 0.88, 0.45, 0.66 },
}

------------------------------------------------------------
-- Piezas básicas
------------------------------------------------------------
local function ColorFor(s)
  s = tostring(s or "?")
  local h = 0
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 9973 end
  local c = PALETTE[(h % #PALETTE) + 1]
  return c[1], c[2], c[3]
end

local function Initial(s)
  s = tostring(s or "?")
  local ch = s:match("^[\1-\127\194-\244][\128-\191]*") or "?"
  return ch:upper()
end

local function ShortTime(t)
  if not t then return "" end
  if date("%d%m%Y", t) == date("%d%m%Y") then return date("%H:%M", t) end
  return date("%d/%m", t)
end

local function Duration(s)
  s = s or 0
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function Tex(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

local function Text(parent, size, r, g, b, justify, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if M.ApplyFont then M:ApplyFont(fs, size or 12, flags or "") else fs:SetFont(FONT, size or 12, flags or "") end
  fs:SetTextColor(r or 1, g or 1, b or 1)
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function Circle(parent, size, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetSize(size, size)
  t:SetTexture(WHITE)
  local m = parent:CreateMaskTexture()
  m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(t)
  t:AddMaskTexture(m)
  t.mask = m
  return t
end

local function Button(parent, w, h, label, r, g, b, size)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(w, h)
  btn.bg = Tex(btn, "BACKGROUND", r or 0.22, g or 0.22, b or 0.26, 1)
  btn.bg:SetAllPoints()
  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.12)
  btn.text = Text(btn, size or 12, 1, 1, 1, "CENTER")
  btn.text:SetPoint("CENTER")
  btn.text:SetText(label or "")
  return btn
end

local function RoundButton(parent, size, r, g, b, icon, caption)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  btn.bg = Circle(btn, size, "BACKGROUND")
  btn.bg:SetPoint("CENTER")
  btn.bg:SetVertexColor(r, g, b)
  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(btn.bg)
  hl:SetTexture(WHITE)
  hl:SetVertexColor(1, 1, 1, 0.2)
  hl:AddMaskTexture(btn.bg.mask)
  if icon then
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetSize(size * 0.5, size * 0.5)
    btn.icon:SetPoint("CENTER")
    btn.icon:SetTexture(icon)
  end
  btn.label = Text(btn, 14, 1, 1, 1, "CENTER")
  btn.label:SetPoint("CENTER")
  if caption then
    btn.caption = Text(btn, 11, 0.85, 0.85, 0.9, "CENTER")
    btn.caption:SetPoint("TOP", btn, "BOTTOM", 0, -6)
    btn.caption:SetText(caption)
  end
  return btn
end

local function Avatar(parent, size)
  local a = CreateFrame("Frame", nil, parent)
  a:SetSize(size, size)
  a.bg = Circle(a, size)
  a.bg:SetPoint("CENTER")
  a.letter = Text(a, math.floor(size * 0.45), 1, 1, 1, "CENTER")
  a.letter:SetPoint("CENTER", 1, 0)
  -- key: chat/contacto; si ese amigo te ha pasado su foto de perfil, se usa
  function a:Set(name, key)
    local av = key and M.db and M.db.avatars and M.db.avatars[key]
    local N = (size >= 80) and 32 or 16
    local cols = av and av.px and M.AvatarColors and M:AvatarColors(key, av.px, N)
    if cols then
      if not self.mini then
        self.mini = M:CreateMiniPix(self, size, N)
        self.mini:SetPoint("CENTER")
      end
      self.mini:SetColors(cols)
      self.mini:Show()
      self.bg:Hide()
      self.letter:SetText("")
      return
    end
    if self.mini then self.mini:Hide() end
    self.bg:Show()
    local r, g, b = ColorFor(name)
    self.bg:SetVertexColor(r, g, b)
    self.letter:SetText(Initial(name))
  end
  return a
end

local function Badge(parent, size)
  size = size or 18
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f:SetFrameLevel(parent:GetFrameLevel() + 5)
  local c = Circle(f, size)
  c:SetPoint("CENTER")
  c:SetVertexColor(0.78, 0.12, 0.10)
  f.circle = c
  f.text = Text(f, 10, 1, 1, 1, "CENTER")
  f.text:SetPoint("CENTER", 0, 0)
  function f:SetCount(n)
    if n and n > 0 then
      self.text:SetText(n > 99 and "99+" or tostring(n))
      self:Show()
    else
      self:Hide()
    end
  end
  f:Hide()
  return f
end

local function EmptyText(scr, msg)
  local fs = Text(scr, 12, 0.6, 0.62, 0.66, "CENTER")
  fs:SetWidth(SW - 50)
  fs:SetPoint("CENTER", 0, 20)
  fs:SetText(msg)
  fs:Hide()
  return fs
end

local function ConfirmButton(parent, w, h, label, r, g, b, fn)
  local btn = Button(parent, w, h, label, r, g, b, 11)
  btn:SetScript("OnClick", function(self)
    if self.armed then
      self.armed = false
      self.text:SetText(label)
      fn()
    else
      self.armed = true
      self.text:SetText(L["¿Seguro? Pulsa otra vez"])
      C_Timer.After(3, function()
        if self.armed then self.armed = false; self.text:SetText(label) end
      end)
    end
  end)
  return btn
end

------------------------------------------------------------
-- Pantallas, cabeceras, listas
------------------------------------------------------------
local function NewScreen(name, opaque)
  local f = CreateFrame("Frame", nil, UI.screen)
  f:SetPoint("TOPLEFT", 0, -TOPBAR)
  f:SetPoint("BOTTOMRIGHT")
  if opaque then
    local bg = Tex(f, "BACKGROUND", 0.07, 0.07, 0.09, 1)
    bg:SetAllPoints()
  end
  f:Hide()
  UI.screens[name] = f
  return f
end

local function Header(scr, title, back)
  local h = CreateFrame("Frame", nil, scr)
  h:SetPoint("TOPLEFT")
  h:SetPoint("TOPRIGHT")
  h:SetHeight(HEADER)
  local bg = Tex(h, "BACKGROUND", 0.04, 0.29, 0.25, 1)
  bg:SetAllPoints()
  h.x = back and 32 or 12
  h.title = Text(h, 15, 1, 1, 1)
  h.title:SetPoint("LEFT", h.x, 0)
  h.title:SetPoint("RIGHT", -70, 0)
  h.title:SetWordWrap(false)
  h.title:SetText(title and L[title] or "")
  if back then
    local b = CreateFrame("Button", nil, h)
    b:SetSize(30, HEADER)
    b:SetPoint("LEFT")
    local t = Text(b, 20, 1, 1, 1, "CENTER")
    t:SetPoint("CENTER")
    t:SetText("<")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.1)
    b:SetScript("OnClick", function()
      if type(back) == "function" then back() else UI:Show(back) end
    end)
  end
  scr.header = h
  return h
end

local function Scroll(scr, top, bottom)
  local sf = CreateFrame("ScrollFrame", nil, scr)
  sf:SetPoint("TOPLEFT", 0, -(top or HEADER))
  sf:SetPoint("BOTTOMRIGHT", 0, bottom or 0)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(SW, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange()
    local v = self:GetVerticalScroll() - delta * 45
    if v < 0 then v = 0 elseif v > range then v = range end
    self:SetVerticalScroll(v)
  end)
  sf.child = child
  scr.scroll = sf
  return sf
end

local function Row(scr, i)
  scr.rows = scr.rows or {}
  local r = scr.rows[i]
  if not r then
    r = CreateFrame("Button", nil, scr.scroll.child)
    r:SetSize(SW, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    local line = Tex(r, "ARTWORK", 1, 1, 1, 0.06)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 60, 0)
    line:SetPoint("BOTTOMRIGHT")
    r.avatar = Avatar(r, 40)
    r.avatar:SetPoint("LEFT", 10, 0)
    r.dot = Circle(r, 12, "OVERLAY")
    r.dot:SetPoint("BOTTOMRIGHT", r.avatar, "BOTTOMRIGHT", 1, -1)
    r.title = Text(r, 13, 1, 1, 1)
    r.title:SetPoint("TOPLEFT", 60, -11)
    r.title:SetPoint("RIGHT", -62, 0)
    r.title:SetWordWrap(false)
    r.sub = Text(r, 11, 0.62, 0.65, 0.7)
    r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -5)
    r.sub:SetPoint("RIGHT", -36, 0)
    r.sub:SetWordWrap(false)
    r.right = Text(r, 10, 0.6, 0.62, 0.66, "RIGHT")
    r.right:SetPoint("TOPRIGHT", -10, -11)
    r.badge = Badge(r)
    r.badge:SetPoint("BOTTOMRIGHT", -10, 9)
    r.action = Button(r, 52, 24, L["Llamar"], 0.0, 0.45, 0.36, 10)
    r.action:SetPoint("RIGHT", -8, 0)
    r.action:Hide()
    r.action2 = Button(r, 50, 24, L["Grupo"], 0.25, 0.3, 0.55, 10)
    r.action2:SetPoint("RIGHT", r.action, "LEFT", -4, 0)
    r.action2:Hide()
    scr.rows[i] = r
  end
  r.dot:Hide()
  r.action:Hide()
  r.action2:Hide()
  r.title:SetPoint("RIGHT", -62, 0)
  r.sub:SetPoint("RIGHT", -36, 0)
  r.badge:Hide()
  r.right:SetText("")
  r:Show()
  return r
end

local function HideRows(scr, from)
  if not scr.rows then return end
  for i = from, #scr.rows do scr.rows[i]:Hide() end
end

------------------------------------------------------------
-- Inicio
------------------------------------------------------------
local function BuildHome()
  local scr = NewScreen("home")
  scr.clock = Text(scr, 46, 0.98, 0.93, 0.80, "CENTER", "OUTLINE")
  M:ApplyTitleFont(scr.clock, 46, "OUTLINE")
  scr.clock:SetPoint("TOP", 0, -30)
  scr.clock:SetShadowOffset(2, -2)
  scr.date = Text(scr, 14, 0.98, 0.93, 0.80, "CENTER")
  M:ApplyTitleFont(scr.date, 14, "")
  scr.date:SetShadowOffset(1, -1)
  scr.date:SetPoint("TOP", scr.clock, "BOTTOM", 0, -4)

  -- Ajustes al final de la primera página
  local PER = 12
  local apps, last = {}, nil
  for _, app in ipairs(UI.homeApps) do
    if app[3] == "settings" then last = app else apps[#apps + 1] = app end
  end
  if last then table.insert(apps, math.min(#apps + 1, PER), last) end

  local COLS, size, step = 3, 66, 82
  local gap = (SW - COLS * size) / (COLS + 1)
  local npages = math.max(1, math.ceil(#apps / PER))
  local SCREEN_H = SH - TOPBAR

  -- páginas que se pasan deslizando
  local holder = CreateFrame("Frame", nil, scr)
  holder:SetPoint("TOPLEFT", 0, -140)
  holder:SetPoint("BOTTOMRIGHT")
  holder:SetClipsChildren(true)
  local pages = {}
  for n = 1, npages do
    local pg = CreateFrame("Frame", nil, holder)
    pg:SetSize(SW, SCREEN_H - 140)
    pages[n] = pg
  end
  scr.page, scr.npages, scr.drag = 1, npages, 0

  local dots = {}
  for n = 1, npages do
    local d = Circle(scr, 7, "OVERLAY")
    d:SetPoint("BOTTOM", scr, "BOTTOM", (n - (npages + 1) / 2) * 14, 8)
    dots[n] = d
  end
  local function Layout()
    for n, pg in ipairs(pages) do
      pg:ClearAllPoints()
      pg:SetPoint("TOPLEFT", holder, "TOPLEFT", (n - scr.page) * SW + scr.drag, 0)
      -- solo la página que se ve (y la vecina mientras arrastras): así ningún icono escondido recibe clics
      pg:SetShown(n == scr.page or (scr.drag ~= 0 and math.abs(n - scr.page) == 1))
    end
    for n, d in ipairs(dots) do
      d:SetVertexColor(1, 0.9, 0.7, n == scr.page and 1 or 0.35)
      d:SetShown(npages > 1)
    end
  end
  function scr:GoPage(n)
    self.page = math.max(1, math.min(npages, n))
    self.drag = 0
    Layout()
  end

  -- deslizar: se sigue el ratón mientras está pulsado sobre la pantalla de inicio
  local track
  local function CursorX()
    local x = GetCursorPosition()
    return x / scr:GetEffectiveScale()
  end
  local function EndSwipe()
    if not track then return false end
    local dx = CursorX() - track
    track = nil
    if math.abs(dx) > 40 and npages > 1 then
      scr:GoPage(scr.page + (dx < 0 and 1 or -1))
      return true
    end
    scr.drag = 0
    Layout()
    return math.abs(dx) > 12      -- un arrastre corto tampoco abre la app
  end
  scr:EnableMouse(true)
  scr:EnableMouseWheel(true)
  scr:SetScript("OnMouseWheel", function(self, delta) self:GoPage(self.page - delta) end)
  scr:SetScript("OnMouseDown", function() track = CursorX() end)
  scr:SetScript("OnMouseUp", function() EndSwipe() end)
  scr:SetScript("OnUpdate", function()
    if track then
      if not IsMouseButtonDown("LeftButton") then
        EndSwipe()
      elseif npages > 1 then
        local dx = CursorX() - track
        if (scr.page == 1 and dx > 0) or (scr.page == npages and dx < 0) then dx = dx / 3 end
        scr.drag = dx
        Layout()
      end
    end
  end)

  for i, app in ipairs(apps) do
    local pn = math.floor((i - 1) / PER) + 1
    local k = (i - 1) % PER
    local col, row = k % COLS, math.floor(k / COLS)
    local b = CreateFrame("Button", nil, pages[pn])
    b:SetSize(size, size + 16)
    b:SetPoint("TOPLEFT", gap + col * (size + gap), -16 - row * step)
    local ic
    if app[4] then
      -- icono pintado a juego con la carcasa
      ic = b:CreateTexture(nil, "ARTWORK")
      ic:SetSize(size, size)
      ic:SetPoint("TOP")
      ic:SetTexture(SKIN .. "ic_" .. app[4])
    else
      -- icono de WoW dentro del mismo marco dorado
      ic = b:CreateTexture(nil, "ARTWORK", nil, 2)
      ic:SetSize(size, size)
      ic:SetPoint("TOP")
      ic:SetTexture(SKIN .. "ic_marco")
      local art = b:CreateTexture(nil, "ARTWORK", nil, 1)
      art:SetPoint("TOPLEFT", ic, "TOPLEFT", size * 7 / 128, -size * 15 / 128)
      art:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", -size * 7 / 128, size * 15 / 128)
      art:SetTexture(app[2])
      art:SetTexCoord(0.08, 0.92, 0.12, 0.88)
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", ic, "TOPLEFT", 4, -8)
    hl:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", -4, 8)
    hl:SetTexture(WHITE)
    hl:SetVertexColor(1, 0.9, 0.6, 0.18)
    hl:SetBlendMode("ADD")
    local lb = Text(b, 13, 0.98, 0.93, 0.80, "CENTER")
    M:ApplyTitleFont(lb, 13, "")
    lb:SetShadowOffset(1, -1)
    lb:SetShadowColor(0, 0, 0, 1)
    lb:SetPoint("TOP", ic, "BOTTOM", 0, 2)
    lb:SetText(L[app[1]])
    b:SetScript("OnMouseDown", function() track = CursorX() end)
    b:SetScript("OnClick", function()
      if EndSwipe() then return end
      UI:Show(app[3])
    end)
    if app[3] == "chats" then
      scr.badge = Badge(b, 20)
      scr.badge:SetPoint("CENTER", ic, "TOPRIGHT", -6, -8)
    end
  end
  Layout()

  function scr:Refresh()
    self.clock:SetText(date("%H:%M"))
    local d = date("*t")
    self.date:SetText(M:FormatDate(L[DAYS[d.wday]], d.day, L[MONTHS[d.month]]))
    self.badge:SetCount(M:TotalUnread())
  end
end

------------------------------------------------------------
-- Lista de chats
------------------------------------------------------------
local function BuildChats()
  local scr = NewScreen("chats", true)
  local h = Header(scr, L["Chats"], "home")
  local plus = Button(h, 30, 26, "+", 0.1, 0.45, 0.38, 16)
  plus:SetPoint("RIGHT", -8, 0)
  plus:SetScript("OnClick", function() UI:Show("contacts") end)
  Scroll(scr)
  scr.empty = EmptyText(scr, L["Aún no tienes chats.\n\nPulsa + para escribir a un amigo."])

  function scr:Refresh()
    local list = {}
    for key, c in pairs(M.db.chats) do
      if #c.msgs > 0 then list[#list + 1] = { key = key, c = c } end
    end
    table.sort(list, function(a, b) return (a.c.last or 0) > (b.c.last or 0) end)
    for i, it in ipairs(list) do
      local r = Row(self, i)
      local c = it.c
      local last = c.msgs[#c.msgs]
      r.avatar:Set(c.display, it.key)
      r.title:SetText(c.display)
      if last.kind == "match" then
        r.sub:SetText(L["|cffff80c0¡Match en LFL! Escríbele|r"])
      elseif last.kind == "buzz" then
        r.sub:SetText(last.me and L["Has enviado un zumbido"] or L["|cffffd040¡Te ha enviado un zumbido!|r"])
      else
        local txt = last.text:gsub("^%[Foto %x+%] ", L["Foto: "]):gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        r.sub:SetText((last.me and L["Tú: "] or "") .. txt)
      end
      r.right:SetText(ShortTime(last.t))
      r.badge:SetCount(c.unread)
      r:SetScript("OnClick", function() UI:Show("chat", it.key) end)
    end
    HideRows(self, #list + 1)
    self.scroll.child:SetHeight(#list * ROW_H + 4)
    self.empty:SetShown(#list == 0)
  end
end

------------------------------------------------------------
-- Contactos
------------------------------------------------------------
local function BuildContacts()
  local scr = NewScreen("contacts", true)
  local h = Header(scr, "Contactos", "home")
  h.count = Text(h, 11, 0.8, 0.9, 0.85, "RIGHT")
  h.count:SetPoint("RIGHT", -10, 0)
  Scroll(scr)
  scr.empty = EmptyText(scr, L["No tienes amigos agregados.\n\nAñádelos desde la lista de amigos del juego."])

  function scr:OnOpen()
    M:RefreshContacts()
    M:PingContacts()
    if C_FriendList and C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
  end

  function scr:Refresh()
    local online = 0
    for i, c in ipairs(M.contacts) do
      local r = Row(self, i)
      r.avatar:Set(c.display, c.key)
      r.title:SetText(c.display)
      local st = M:StatusText(c)
      if M:HasAddon(c) then st = L["|cff40e0a0[Móvil]|r "] .. st end
      r.sub:SetText(st)
      r.dot:Show()
      if c.char and c.online then
        r.dot:SetVertexColor(0.2, 0.85, 0.4)
        online = online + 1
      elseif c.online then
        r.dot:SetVertexColor(0.3, 0.6, 1)
      else
        r.dot:SetVertexColor(0.4, 0.4, 0.45)
      end
      if M:CanCall(c) then
        r.action:Show()
        r.action:SetScript("OnClick", function() M:StartCall(c.key) end)
        if c.online then
          r.action2:Show()
          r.action2:SetScript("OnClick", function() M:InviteToGroup(c.char) end)
          r.title:SetPoint("RIGHT", -118, 0)
          r.sub:SetPoint("RIGHT", -118, 0)
        end
      end
      r:SetScript("OnClick", function()
        M:GetChat(c.key, c.display)
        UI:Show("chat", c.key)
      end)
    end
    HideRows(self, #M.contacts + 1)
    self.scroll.child:SetHeight(#M.contacts * ROW_H + 4)
    self.empty:SetShown(#M.contacts == 0)
    self.header.count:SetText(online .. L[" en el juego"])
  end
end

------------------------------------------------------------
-- Conversación
------------------------------------------------------------
local MAXW = 188

local function Bubble(scr, i)
  local b = scr.bubbles[i]
  if not b then
    b = CreateFrame("Frame", nil, scr.scroll.child)
    b.bg = Tex(b, "BACKGROUND", 0.2, 0.2, 0.2, 1)
    b.bg:SetAllPoints()
    b.text = Text(b, 12, 1, 1, 1, "LEFT")
    b.text:SetPoint("TOPLEFT", 8, -6)
    b.text:SetWordWrap(true)
    b.text:SetNonSpaceWrap(true)
    b.time = Text(b, 9, 0.75, 0.8, 0.8, "RIGHT")
    b.time:SetPoint("BOTTOMRIGHT", -6, 4)
    -- objetos, hechizos, logros... enlazados: clic para verlos, ratón encima para el tooltip
    b:SetHyperlinksEnabled(true)
    b:SetScript("OnHyperlinkClick", function(self, link, text, button)
      SetItemRef(link, text, button, self)
    end)
    b:SetScript("OnHyperlinkEnter", function(self, link)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    b:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    scr.bubbles[i] = b
  end
  b:Show()
  return b
end

local function Sep(scr, i)
  local s = scr.seps[i]
  if not s then
    s = CreateFrame("Frame", nil, scr.scroll.child)
    s:SetSize(110, 18)
    s.bg = Tex(s, "BACKGROUND", 0.16, 0.17, 0.2, 1)
    s.bg:SetAllPoints()
    s.text = Text(s, 10, 0.75, 0.78, 0.82, "CENTER")
    s.text:SetPoint("CENTER")
    scr.seps[i] = s
  end
  s.bg:SetColorTexture(0.16, 0.17, 0.2, 1)
  s.text:SetTextColor(0.75, 0.78, 0.82)
  s:Show()
  return s
end

local function FitSep(s, h)
  s:SetSize(math.max(60, math.ceil(s.text:GetStringWidth()) + 18), h or 18)
end

local function PhotoBubble(scr, i)
  scr.photoPool = scr.photoPool or {}
  local b = scr.photoPool[i]
  if not b then
    b = CreateFrame("Frame", nil, scr.scroll.child)
    b:SetWidth(172)
    b.bg = Tex(b, "BACKGROUND", 0.17, 0.18, 0.21, 1)
    b.bg:SetAllPoints()
    b.holder = CreateFrame("Frame", nil, b)
    b.holder:SetSize(160, 160)
    b.holder:SetPoint("TOP", 0, -6)
    local hb = Tex(b.holder, "BACKGROUND", 0.08, 0.08, 0.1, 1)
    hb:SetAllPoints()
    b.tex = b.holder:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.pix = M:CreatePixelFrame(b.holder, 160)
    b.pix:SetPoint("TOPLEFT")
    b.state = Text(b.holder, 10, 0.8, 0.8, 0.85, "CENTER")
    b.state:SetWidth(150)
    b.state:SetPoint("CENTER")
    b.zoom = CreateFrame("Button", nil, b.holder)
    b.zoom:SetAllPoints()
    b.zoom:SetFrameLevel(b.pix:GetFrameLevel() + 5)
    b.cap = Text(b, 11, 1, 1, 1)
    b.cap:SetWidth(160)
    b.cap:SetPoint("TOPLEFT", b.holder, "BOTTOMLEFT", 0, -5)
    b.time = Text(b, 9, 0.75, 0.8, 0.8, "RIGHT")
    b.time:SetPoint("BOTTOMRIGHT", -6, 3)
    b:SetHyperlinksEnabled(true)
    b:SetScript("OnHyperlinkClick", function(self, link, text, button) SetItemRef(link, text, button, self) end)
    b:SetScript("OnHyperlinkEnter", function(self, link)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    b:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    scr.photoPool[i] = b
  end
  b:Show()
  return b
end

local function Card(scr, i)
  scr.cardPool = scr.cardPool or {}
  local c = scr.cardPool[i]
  if not c then
    c = CreateFrame("Frame", nil, scr.scroll.child)
    c:SetSize(196, 62)
    c.bg = Tex(c, "BACKGROUND", 0.17, 0.18, 0.21, 1)
    c.bg:SetAllPoints()
    c.head = Text(c, 9, 0.6, 0.85, 0.75)
    c.head:SetPoint("TOPLEFT", 8, -5)
    c.head:SetText(L["TARJETA DE CONTACTO"])
    c.av = Avatar(c, 30)
    c.av:SetPoint("TOPLEFT", 8, -18)
    c.name = Text(c, 12, 1, 1, 1)
    c.name:SetPoint("TOPLEFT", 44, -19)
    c.name:SetPoint("RIGHT", -60, 0)
    c.name:SetWordWrap(false)
    c.sub = Text(c, 10, 0.7, 0.72, 0.76)
    c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
    c.sub:SetPoint("RIGHT", -60, 0)
    c.sub:SetWordWrap(false)
    c.add = Button(c, 50, 22, L["Añadir"], 0.0, 0.45, 0.36, 10)
    c.add:SetPoint("RIGHT", -6, -6)
    c.time = Text(c, 9, 0.75, 0.8, 0.8, "RIGHT")
    c.time:SetPoint("BOTTOMRIGHT", -6, 3)
    scr.cardPool[i] = c
  end
  c:Show()
  return c
end

local function BuildChat()
  local scr = NewScreen("chat", true)
  local h = Header(scr, "", "chats")
  h.sub = Text(h, 10, 0.75, 0.9, 0.85)
  h.sub:SetPoint("TOPLEFT", h.title, "BOTTOMLEFT", 0, -1)
  h.sub:SetPoint("RIGHT", -70, 0)
  h.sub:SetWordWrap(false)
  local vidBtn = Button(h, 46, 26, L["Vídeo"], 0.1, 0.45, 0.38, 10)
  vidBtn:SetPoint("RIGHT", -6, 0)
  vidBtn:SetScript("OnClick", function() M:StartVideoCall(UI.currentArg) end)
  scr.vidBtn = vidBtn
  local callBtn = Button(h, 46, 26, L["Llamar"], 0.1, 0.45, 0.38, 10)
  callBtn:SetPoint("RIGHT", vidBtn, "LEFT", -3, 0)
  callBtn:SetScript("OnClick", function() M:StartCall(UI.currentArg) end)
  scr.callBtn = callBtn
  local buzzBtn = Button(h, 38, 26, L["Bzz!"], 0.55, 0.42, 0.05, 10)
  buzzBtn:SetPoint("RIGHT", callBtn, "LEFT", -3, 0)
  buzzBtn:SetScript("OnClick", function() M:SendBuzz(UI.currentArg) end)
  buzzBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Enviar un zumbido"])
    GameTooltip:AddLine(L["Si tiene Forever Mobile, su móvil vibrará y sonará."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  buzzBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  scr.buzzBtn = buzzBtn

  local bar = CreateFrame("Frame", nil, scr)
  bar:SetPoint("BOTTOMLEFT")
  bar:SetPoint("BOTTOMRIGHT")
  bar:SetHeight(42)
  Tex(bar, "BACKGROUND", 0.1, 0.1, 0.12, 1):SetAllPoints()
  local send = Button(bar, 56, 28, L["Enviar"], 0.0, 0.5, 0.4, 11)
  send:SetPoint("RIGHT", -6, 0)
  local eb = CreateFrame("EditBox", nil, bar, "BackdropTemplate")
  local attach = Button(bar, 28, 28, "+", 0.2, 0.2, 0.24, 16)
  attach:SetPoint("LEFT", 6, 0)
  eb:SetPoint("LEFT", attach, "RIGHT", 4, 0)
  eb:SetPoint("RIGHT", send, "LEFT", -6, 0)
  eb:SetHeight(28)
  eb:SetBackdrop({ bgFile = WHITE })
  eb:SetBackdropColor(0.17, 0.17, 0.2, 1)
  eb:SetFontObject(ChatFontNormal)
  eb:SetTextInsets(8, 8, 0, 0)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(255)
  local ph = Text(eb, 11, 0.5, 0.5, 0.55)
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText(L["Escribe un mensaje"])
  local function DoSend()
    local t = eb:GetText()
    if t and t:match("%S") then M:SendText(UI.currentArg, t) end
    eb:SetText("")
  end
  eb:SetScript("OnEnterPressed", DoSend)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == "") end)
  send:SetScript("OnClick", DoSend)
  scr.input = eb
  -- menú de adjuntar
  local menu = CreateFrame("Frame", nil, scr, "BackdropTemplate")
  menu:SetSize(150, 5 * 30 + 10)
  menu:SetPoint("BOTTOMLEFT", 6, 46)
  menu:SetFrameLevel(scr:GetFrameLevel() + 20)
  menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  menu:SetBackdropColor(0.1, 0.11, 0.13, 0.98)
  menu:SetBackdropBorderColor(0.0, 0.5, 0.4, 1)
  menu:Hide()
  local options = {
    { L["Objeto"], "Interface\\Icons\\INV_Misc_Bag_08", function() UI:Show("picker", { mode = "item", key = UI.currentArg }) end },
    { L["Misión"], "Interface\\Icons\\INV_Misc_Book_08", function() UI:Show("picker", { mode = "quest", key = UI.currentArg }) end },
    { L["Mi ubicación"], "Interface\\Icons\\INV_Misc_Map_01", function()
        local link = M:LocationLink()
        if link then eb:SetFocus(); eb:Insert(link) end
      end },
    { L["Contacto"], "Interface\\Icons\\INV_Misc_GroupNeedMore", function() UI:Show("picker", { mode = "contact", key = UI.currentArg }) end },
    { L["Foto de la galería"], "Interface\\Icons\\INV_Misc_Spyglass_02", function() UI:Show("gallery", { pickFor = UI.currentArg }) end },
  }
  for i, o in ipairs(options) do
    local b = CreateFrame("Button", nil, menu)
    b:SetSize(140, 28)
    b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 30)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.1)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetSize(22, 22)
    ic:SetPoint("LEFT", 4, 0)
    ic:SetTexture(o[2])
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local t = Text(b, 12, 1, 1, 1)
    t:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    t:SetText(o[1])
    b:SetScript("OnClick", function() menu:Hide(); o[3]() end)
  end
  attach:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
  scr.menu = menu

  scr:SetScript("OnHide", function() eb:ClearFocus(); menu:Hide() end)

  -- Mayús + clic en un objeto/hechizo/logro con la caja de texto del móvil activa = lo enlaza
  local lastLink, lastLinkTime
  local function InsertLink(link)
    if not link or not eb:IsVisible() or not eb:HasFocus() then return end
    local now = GetTime()
    if link == lastLink and lastLinkTime == now then return end -- evita duplicados
    lastLink, lastLinkTime = link, now
    eb:Insert(link)
  end
  if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
  if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end

  function scr:OnOpen(key)
    local c = key and M:GetContact(key)
    if c and c.char and c.online ~= false then M:PingChar(c.char) end
  end

  Scroll(scr, HEADER, 42)
  scr.bubbles, scr.seps = {}, {}

  function scr:Refresh(key)
    key = key or UI.currentArg
    if not key then return end
    local contact = M:GetContact(key)
    local chat = M:GetChat(key, contact.display)
    local status = M:StatusText(contact)
    self.header.title:SetText(chat.display)
    self.header.title:ClearAllPoints()
    self.header.title:SetPoint("LEFT", self.header.x, status ~= "" and 6 or 0)
    local can = M:CanCall(contact) and true or false
    local right = can and -144 or -10
    self.header.title:SetPoint("RIGHT", right, 0)
    self.header.sub:SetPoint("RIGHT", right, 0)
    self.header.sub:SetText(status)
    self.callBtn:SetShown(can)
    self.buzzBtn:SetShown(can)
    self.vidBtn:SetShown(can)

    local child = self.scroll.child
    local y, nb, ns, nc, lastDay = -8, 0, 0, 0, nil
    local nph, photoTotal, photoSeen = 0, 0, 0
    for _, m in ipairs(chat.msgs) do if m.photoTag then photoTotal = photoTotal + 1 end end
    for _, m in ipairs(chat.msgs) do
      local day = date("%d/%m/%Y", m.t)
      if day ~= lastDay then
        lastDay = day
        ns = ns + 1
        local s = Sep(self, ns)
        s.text:SetText(day == date("%d/%m/%Y") and L["Hoy"] or day)
        FitSep(s)
        s:ClearAllPoints()
        s:SetPoint("TOP", child, "TOP", 0, y)
        y = y - 26
      end
      if m.kind == "buzz" or m.kind == "match" then
        ns = ns + 1
        local s = Sep(self, ns)
        if m.kind == "match" then
          s.bg:SetColorTexture(0.55, 0.1, 0.3, 1)
          s.text:SetTextColor(1, 0.85, 0.92)
          s.text:SetText(L["¡Hicisteis match en LFL!  "] .. date("%d/%m %H:%M", m.t))
        else
        s.bg:SetColorTexture(0.45, 0.34, 0.03, 1)
        s.text:SetTextColor(1, 0.95, 0.75)
        s.text:SetText((m.me and L["Has enviado un zumbido"] or ("¡" .. chat.display .. L[" te ha enviado un zumbido!"])) ..
          "  " .. date("%H:%M", m.t))
        end
        FitSep(s, 22)
        s:ClearAllPoints()
        s:SetPoint("TOP", child, "TOP", 0, y)
        y = y - 30
      elseif m.photoTag then
        nph = nph + 1
        photoSeen = photoSeen + 1
        local pb = PhotoBubble(self, nph)
        local caption = m.text:gsub("^%[Foto %x+%] ", "")
        pb.cap:SetText(caption)
        pb.time:SetText(date("%H:%M", m.t))
        pb.tex:Hide(); pb.pix:Clear(); pb.state:SetText("")
        local recent = (photoTotal - photoSeen) < 4   -- solo las 4 últimas se dibujan en pixel art
        local hasLocal = m.imgId and M.imageById and M.imageById[m.imgId]
        if hasLocal then
          pb.tex:SetTexture(M:ImagePath(m.imgId, "a")); pb.tex:Show()
        elseif m.px and recent then
          pb.pix:SetPixels(m.px)
        elseif m.px then
          pb.state:SetText(L["Pulsa para ver la foto"])
        elseif m.pxGone then
          pb.state:SetText(L["Foto antigua\n(ya no se guarda)"])
        elseif m.me then
          pb.state:SetText(L["Foto enviada"])
        else
          pb.state:SetText(m.pxProgress and (L["Recibiendo foto... "] .. m.pxProgress .. "%") or L["Recibiendo foto..."])
        end
        local loc = M:LocFromText(m.text)
        pb.zoom:SetScript("OnClick", function()
          if hasLocal then
            M:OpenViewer({ path = M.PHOTO_DIR .. m.imgId .. ".png", caption = caption, loc = loc })
          elseif m.px then
            M:OpenViewer({ px = m.px, caption = caption, loc = loc })
          end
        end)
        local h = 6 + 160 + 5 + pb.cap:GetStringHeight() + 18
        pb:SetHeight(h)
        pb:ClearAllPoints()
        if m.me then
          pb:SetPoint("TOPRIGHT", child, "TOPRIGHT", -8, y)
          pb.bg:SetColorTexture(0.0, 0.36, 0.29, 1)
        else
          pb:SetPoint("TOPLEFT", child, "TOPLEFT", 8, y)
          pb.bg:SetColorTexture(0.17, 0.18, 0.21, 1)
        end
        y = y - h - 6
      elseif M:ParseContactCard(m.text) then
        local cname, cval, isTag = M:ParseContactCard(m.text)
        nc = nc + 1
        local cd = Card(self, nc)
        cd.av:Set(cname)
        cd.name:SetText(cname)
        cd.sub:SetText(isTag and (L["BattleTag: "] .. cval) or cval)
        cd.time:SetText(date("%H:%M", m.t))
        cd.add:SetShown(not m.me)
        cd.add:SetScript("OnClick", function() M:AddContactFromCard(cname, cval, isTag) end)
        cd:ClearAllPoints()
        if m.me then
          cd:SetPoint("TOPRIGHT", child, "TOPRIGHT", -8, y)
          cd.bg:SetColorTexture(0.0, 0.36, 0.29, 1)
        else
          cd:SetPoint("TOPLEFT", child, "TOPLEFT", 8, y)
          cd.bg:SetColorTexture(0.17, 0.18, 0.21, 1)
        end
        y = y - 68
      else
      nb = nb + 1
      local b = Bubble(self, nb)
      b.text:SetWidth(MAXW)
      local shown = m.text
      local qid = m.text:match("|Hquest:(%d+)")
      if qid then
        local zone, tag = M:QuestMeta(qid)
        if zone or tag then
          shown = shown .. "\n|cff9fe0c8" .. (zone or "") .. ((zone and tag) and " · " or "") ..
            (tag and ("|cffffd060" .. tag .. "|r") or "") .. "|r"
        end
      end
      b.text:SetText(shown)
      local tw = b.text:GetUnboundedStringWidth()
      if tw < MAXW then b.text:SetWidth(math.ceil(tw) + 1) end
      local w = math.min(math.ceil(tw) + 1, MAXW)
      local th = b.text:GetStringHeight()
      local bw = math.max(w, 34) + 16
      local bh = th + 22
      b:SetSize(bw, bh)
      b:ClearAllPoints()
      if m.me then
        b:SetPoint("TOPRIGHT", child, "TOPRIGHT", -8, y)
        b.bg:SetColorTexture(0.0, 0.36, 0.29, 1)
      else
        b:SetPoint("TOPLEFT", child, "TOPLEFT", 8, y)
        b.bg:SetColorTexture(0.17, 0.18, 0.21, 1)
      end
      b.time:SetText(date("%H:%M", m.t))
      y = y - bh - 6
      end
    end
    for i = nb + 1, #self.bubbles do self.bubbles[i]:Hide() end
    for i = ns + 1, #self.seps do self.seps[i]:Hide() end
    for i = nc + 1, #(self.cardPool or {}) do self.cardPool[i]:Hide() end
    for i = nph + 1, #(self.photoPool or {}) do self.photoPool[i]:Hide() end
    child:SetHeight(-y + 8)
    local sf = self.scroll
    C_Timer.After(0, function() sf:SetVerticalScroll(sf:GetVerticalScrollRange()) end)
    M:MarkRead(key)
  end
end

------------------------------------------------------------
-- Selector de adjuntos: objetos, misiones, contactos
------------------------------------------------------------
local function CollectItems()
  local list, seen = {}, {}
  local function add(link, icon, where, count)
    if not link or seen[link] then return end
    seen[link] = true
    list[#list + 1] = { link = link, icon = icon, sub = where .. ((count and count > 1) and (" · x" .. count) or ""),
                        search = (link:match("%[(.-)%]") or ""):lower() }
  end
  for slot = 1, 19 do
    add(GetInventoryItemLink("player", slot), GetInventoryItemTexture("player", slot), L["Equipado"])
  end
  if C_Container and C_Container.GetContainerNumSlots then
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, last do
      for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info and info.hyperlink then add(info.hyperlink, info.iconFileID, L["Bolsas"], info.stackCount) end
      end
    end
  end
  return list
end

local function CollectQuests()
  local list = {}
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return list end
  local header = ""
  for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
    local info = C_QuestLog.GetInfo(i)
    if info then
      if info.isHeader then
        header = info.title or ""
      elseif not info.isHidden and info.questID then
        local ok, link = pcall(GetQuestLink, info.questID)
        local title = info.title or "?"
        local tag = M:QuestTag(info.questID)
        list[#list + 1] = { link = (ok and link) or title, icon = "Interface\\GossipFrame\\AvailableQuestIcon",
                            sub = header .. (tag and ("  |cffffd060" .. tag .. "|r") or ""), search = title:lower(),
                            questID = info.questID }
      end
    end
  end
  return list
end

local function CollectContacts()
  local list = {}
  M:RefreshContacts()
  for _, c in ipairs(M.contacts) do
    list[#list + 1] = { contact = c, name = c.display,
                        sub = c.kind == "bn" and (L["BattleTag: "] .. c.key:sub(4)) or L["Personaje de WoW"],
                        search = c.display:lower() }
  end
  return list
end

local PICK_H = 40

local function BuildPicker()
  local scr = NewScreen("picker", true)
  local h = Header(scr, "", function()
    if scr.mode == "sendphoto" then UI:Show("photo", scr.photo) else UI:Show("chat", scr.chatKey) end
  end)
  scr.extra = Button(h, 74, 26, "", 0.1, 0.45, 0.38, 10)
  scr.extra:SetPoint("RIGHT", -8, 0)

  local search = CreateFrame("EditBox", nil, scr, "BackdropTemplate")
  search:SetPoint("TOPLEFT", 8, -HEADER - 6)
  search:SetPoint("TOPRIGHT", -8, -HEADER - 6)
  search:SetHeight(24)
  search:SetBackdrop({ bgFile = WHITE })
  search:SetBackdropColor(0.15, 0.15, 0.18, 1)
  search:SetFontObject(ChatFontNormal)
  search:SetTextInsets(8, 8, 0, 0)
  search:SetAutoFocus(false)
  local ph = Text(search, 11, 0.5, 0.5, 0.55)
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText(L["Buscar..."])
  search:SetScript("OnTextChanged", function(self)
    ph:SetShown(self:GetText() == "")
    scr:Fill()
  end)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  scr.search = search

  Scroll(scr, HEADER + 36, 0)
  scr.empty = EmptyText(scr, "")
  scr.prows = {}

  local function Choose(it)
    local key = scr.chatKey
    if scr.mode == "sendphoto" then
      M:SendPhotoTo(it.contact.key, scr.photo)
      M:GetChat(it.contact.key, it.contact.display)
      UI:Show("chat", it.contact.key)
    elseif scr.mode == "contact" then
      M:SendText(key, M:ContactCardText(it.contact))
      UI:Show("chat", key)
    else
      UI:Show("chat", key)
      local eb = UI.screens.chat.input
      eb:SetFocus()
      eb:Insert(it.link)
    end
  end

  function scr:Fill()
    local q = (self.search:GetText() or ""):lower()
    local shown = 0
    for _, it in ipairs(self.items or {}) do
      if q == "" or it.search:find(q, 1, true) then
        shown = shown + 1
        local r = self.prows[shown]
        if not r then
          r = CreateFrame("Button", nil, self.scroll.child)
          r:SetSize(SW, PICK_H)
          r:SetPoint("TOPLEFT", 0, -(shown - 1) * PICK_H)
          local hl = r:CreateTexture(nil, "HIGHLIGHT")
          hl:SetAllPoints()
          hl:SetColorTexture(1, 1, 1, 0.07)
          r.icon = r:CreateTexture(nil, "ARTWORK")
          r.icon:SetSize(30, 30)
          r.icon:SetPoint("LEFT", 10, 0)
          r.av = Avatar(r, 30)
          r.av:SetPoint("LEFT", 10, 0)
          r.title = Text(r, 12, 1, 1, 1)
          r.title:SetPoint("TOPLEFT", 50, -6)
          r.title:SetPoint("RIGHT", -10, 0)
          r.title:SetWordWrap(false)
          r.sub = Text(r, 10, 0.6, 0.62, 0.66)
          r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
          r.sub:SetPoint("RIGHT", -10, 0)
          r.sub:SetWordWrap(false)
          r:SetScript("OnEnter", function(self2)
            if self2.link and self2.link:find("|H") then
              GameTooltip:SetOwner(self2, "ANCHOR_LEFT")
              if pcall(GameTooltip.SetHyperlink, GameTooltip, self2.link) then GameTooltip:Show() end
            end
          end)
          r:SetScript("OnLeave", function() GameTooltip:Hide() end)
          r.share = Button(r, 70, 24, L["Compartir"], 0.1, 0.45, 0.38, 10)
          r.share:SetPoint("RIGHT", -8, 0)
          self.prows[shown] = r
        end
        if it.contact then
          r.icon:Hide(); r.av:Show(); r.av:Set(it.name, it.contact.key)
          r.title:SetText(it.name)
          r.link = nil
        else
          r.av:Hide(); r.icon:Show(); r.icon:SetTexture(it.icon)
          r.title:SetText(it.link)
          r.link = it.link
        end
        r.sub:SetText(it.sub or "")
        r.share:SetShown(it.questID ~= nil)
        r.title:SetPoint("RIGHT", it.questID and -84 or -10, 0)
        r.sub:SetPoint("RIGHT", it.questID and -84 or -10, 0)
        if it.questID then
          r.share:SetScript("OnClick", function() M:ShareQuest(it.questID, self.chatKey) end)
        end
        r:SetScript("OnClick", function() Choose(it) end)
        r:Show()
      end
    end
    for i = shown + 1, #self.prows do self.prows[i]:Hide() end
    self.scroll.child:SetHeight(shown * PICK_H + 4)
    self.empty:SetShown(shown == 0)
  end

  function scr:Refresh(arg)
    if arg then
      self.mode, self.chatKey, self.photo = arg.mode, arg.key, arg.photo
      self.search:SetText("")
      self.scroll:SetVerticalScroll(0)
    end
    local mode = self.mode
    if mode == "item" then
      self.header.title:SetText(L["Adjuntar objeto"])
      self.items = CollectItems()
      self.empty:SetText(L["No hay objetos."])
      self.extra.text:SetText(L["Mis bolsas"])
      self.extra:SetScript("OnClick", function()
        UI:Show("chat", self.chatKey)
        UI.screens.chat.input:SetFocus()
        if OpenAllBags then OpenAllBags() end
        M:Toast(L["Mayús + clic en un objeto para enlazarlo"])
      end)
    elseif mode == "quest" then
      self.header.title:SetText(L["Adjuntar misión"])
      self.items = CollectQuests()
      self.empty:SetText(L["No tienes misiones en el diario."])
      self.extra.text:SetText(L["Diario"])
      self.extra:SetScript("OnClick", function()
        UI:Show("chat", self.chatKey)
        UI.screens.chat.input:SetFocus()
        if ToggleQuestLog then pcall(ToggleQuestLog) end
        M:Toast(L["Mayús + clic en una misión para enlazarla"])
      end)
    elseif mode == "sendphoto" then
      self.header.title:SetText(L["Enviar foto a..."])
      self.items = CollectContacts()
      self.empty:SetText(L["No tienes amigos agregados."])
      self.extra:Hide()
    else
      self.header.title:SetText(L["Enviar contacto"])
      self.items = CollectContacts()
      self.empty:SetText(L["No tienes amigos agregados."])
      self.extra.text:SetText("")
      self.extra:Hide()
    end
    if mode ~= "contact" and mode ~= "sendphoto" then self.extra:Show() end
    self:Fill()
  end
end

------------------------------------------------------------
-- Llamada
------------------------------------------------------------
local function BuildCall()
  local scr = NewScreen("call")
  local bg = scr:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetTexture(WHITE)
  bg:SetGradient("VERTICAL", CreateColor(0.02, 0.05, 0.06, 1), CreateColor(0.03, 0.22, 0.19, 1))

  -- capa de vídeo: el personaje de tu amigo en 3D y tú en pequeño
  local v = CreateFrame("Frame", nil, scr)
  v:SetAllPoints()
  v:SetFrameLevel(scr:GetFrameLevel() + 2)
  v:Hide()
  scr.video = v
  local vbg = v:CreateTexture(nil, "BACKGROUND")
  vbg:SetAllPoints()
  vbg:SetTexture(WHITE)
  vbg:SetGradient("VERTICAL", CreateColor(0.05, 0.04, 0.08, 1), CreateColor(0.22, 0.18, 0.3, 1))

  scr.vModel = CreateFrame("DressUpModel", nil, v)
  scr.vModel:SetPoint("TOPLEFT", 0, -20)
  scr.vModel:SetPoint("BOTTOMRIGHT", 0, 120)

  scr.vAvatar = Avatar(v, 100)
  scr.vAvatar:SetPoint("CENTER", 0, 50)
  scr.vNote = Text(v, 10, 0.75, 0.75, 0.8, "CENTER")
  scr.vNote:SetWidth(SW - 40)
  scr.vNote:SetPoint("TOP", scr.vAvatar, "BOTTOM", 0, -12)
  scr.vNote:SetText(L["Cargando su personaje...\nSi estáis cerca le verás tal cual es."])

  local top = Tex(v, "BORDER", 0, 0, 0, 0.45)
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(38)
  scr.vName = Text(v, 14, 1, 1, 1, "LEFT", "OUTLINE")
  scr.vName:SetPoint("TOPLEFT", 10, -6)
  scr.vTime = Text(v, 11, 0.8, 0.95, 0.9, "LEFT", "OUTLINE")
  scr.vTime:SetPoint("TOPLEFT", scr.vName, "BOTTOMLEFT", 0, -2)

  scr.vEmote = Text(v, 16, 1, 0.9, 0.4, "CENTER", "OUTLINE")
  scr.vEmote:SetPoint("BOTTOM", 0, 200)

  -- tú, en la esquina
  local pip = CreateFrame("Frame", nil, v, "BackdropTemplate")
  pip:SetSize(80, 106)
  pip:SetPoint("TOPRIGHT", -8, -44)
  pip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
  pip:SetBackdropColor(0.1, 0.1, 0.14, 1)
  pip:SetBackdropBorderColor(0.8, 0.8, 0.85, 1)
  pip.model = CreateFrame("DressUpModel", nil, pip)
  pip.model:SetPoint("TOPLEFT", 2, -2)
  pip.model:SetPoint("BOTTOMRIGHT", -2, 2)
  scr.pip = pip

  -- gestos
  local bar = CreateFrame("Frame", nil, v)
  bar:SetPoint("BOTTOMLEFT", 6, 138)
  bar:SetPoint("BOTTOMRIGHT", -6, 138)
  bar:SetHeight(24)
  local bw = (SW - 12 - 5 * 3) / 6
  for i, e in ipairs(M.EMOTES) do
    local b = Button(bar, bw, 24, L[e[1]], 0, 0, 0, 9)
    b.bg:SetColorTexture(0, 0, 0, 0.55)
    b:SetPoint("LEFT", (i - 1) * (bw + 3), 0)
    b:SetScript("OnClick", function() M:SendEmote(e[2]) end)
  end

  local reVoice = Button(v, 46, 20, L["Voz"], 0, 0, 0, 9)
  reVoice.bg:SetColorTexture(0, 0, 0, 0.55)
  reVoice:SetPoint("TOPLEFT", 8, -44)
  reVoice:SetScript("OnClick", function() M:JoinVoice() end)

  scr.avatar = Avatar(scr, 110)
  scr.avatar:SetPoint("TOP", 0, -70)
  scr.name = Text(scr, 20, 1, 1, 1, "CENTER")
  scr.name:SetPoint("TOP", scr.avatar, "BOTTOM", 0, -18)
  scr.status = Text(scr, 13, 0.75, 0.85, 0.85, "CENTER")
  scr.status:SetPoint("TOP", scr.name, "BOTTOM", 0, -8)
  scr.hint = Text(scr, 10, 0.6, 0.65, 0.68, "CENTER")
  scr.hint:SetWidth(SW - 40)
  scr.hint:SetPoint("TOP", scr.status, "BOTTOM", 0, -12)

  scr.accept = RoundButton(scr, 62, 0.15, 0.72, 0.35, "Interface\\RAIDFRAME\\ReadyCheck-Ready", L["Aceptar"])
  scr.accept:SetPoint("BOTTOM", 60, 70)
  scr.accept:SetScript("OnClick", function() M:AcceptCall() end)

  scr.decline = RoundButton(scr, 62, 0.85, 0.22, 0.22, "Interface\\RAIDFRAME\\ReadyCheck-NotReady", L["Rechazar"])
  scr.decline:SetPoint("BOTTOM", -60, 70)
  scr.decline:SetScript("OnClick", function()
    if M.call and M.call.outgoing then M:HangUp() else M:DeclineCall() end
  end)

  scr.hang = RoundButton(scr, 62, 0.85, 0.22, 0.22, "Interface\\RAIDFRAME\\ReadyCheck-NotReady", L["Colgar"])
  scr.hang:SetPoint("BOTTOM", 0, 70)
  scr.hang:SetScript("OnClick", function() M:HangUp() end)

  scr.mute = RoundButton(scr, 48, 0.25, 0.27, 0.3, nil, L["Micro"])
  scr.mute:SetPoint("BOTTOM", -80, 77)
  scr.mute.label:SetText(L["Mic"])
  scr.mute:SetScript("OnClick", function() M:ToggleMute() end)

  scr.voice = RoundButton(scr, 48, 0.25, 0.27, 0.3, nil, L["Reconectar"])
  scr.voice:SetPoint("BOTTOM", 0, 165)
  scr.voice.label:SetText(L["Voz"])
  scr.voice:SetScript("OnClick", function() M:JoinVoice() end)

  scr.cam = RoundButton(scr, 48, 0.25, 0.27, 0.3, nil, L["Vídeo"])
  scr.cam:SetPoint("BOTTOM", 80, 77)
  scr.cam.label:SetText(L["Cam"])
  scr.cam:SetScript("OnClick", function()
    if M.call then M:SetVideo(not M.call.video) end
  end)

  -- los botones siempre por encima del vídeo
  for _, b in ipairs({ scr.accept, scr.decline, scr.hang, scr.mute, scr.voice, scr.cam }) do
    b:SetFrameLevel(v:GetFrameLevel() + 10)
  end

  function scr:Refresh()
    local call = M.call
    if not call then return end
    self.avatar:Set(call.display, call.key)
    self.name:SetText(call.display)
    self.accept:Hide(); self.decline:Hide(); self.hang:Hide(); self.mute:Hide(); self.voice:Hide(); self.cam:Hide()
    local videoOn = call.video and call.state == "active"
    self.video:SetShown(videoOn and true or false)
    self.avatar:SetShown(not videoOn)
    self.name:SetShown(not videoOn)
    self.status:SetShown(not videoOn)
    self.hint:SetShown(not videoOn)
    if not videoOn then self.vSource = nil; self.pip.ready = nil end
    if videoOn then
      self.vName:SetText(call.display)
      self.vAvatar:Set(call.display, call.key)
      UI:UpdateVideoModel()
    end
    self.hint:SetText("")
    self.accept.caption:SetText(L["Aceptar"])
    self.decline.caption:SetText(L["Rechazar"])
    if call.state == "calling" and call.noAddon then
      self.status:SetText(L["No le suena el móvil"])
      self.hint:SetText(L["Parece que no tiene Forever Mobile. Puedes llamarle igualmente: le invito a grupo, "] ..
        L["le aviso por susurro y él se une a la voz con el icono de auriculares."])
      self.accept.caption:SetText(L["Llamar igual"])
      self.decline.caption:SetText(L["Cancelar"])
      self.accept:Show(); self.decline:Show()
    elseif call.state == "calling" then
      local what = call.video and L["Videollamando"] or L["Llamando"]
      self.status:SetText(call.acked and L["Sonando..."] or (what .. "..."))
      self.hang:Show()
    elseif call.state == "ringing" then
      self.status:SetText(call.video and L["Videollamada entrante"] or L["Llamada entrante"])
      self.hint:SetText(L["Al aceptar entraréis en un grupo los dos y se activará la voz del grupo."])
      self.accept:Show(); self.decline:Show()
    elseif call.state == "connecting" then
      self.status:SetText(L["Conectando..."])
      self.hint:SetText(call.forced and L["Esperando a que acepte la invitación al grupo..."] or L["Formando el grupo y entrando en la voz..."])
      self.hang:Show()
    elseif call.state == "active" then
      self.status:SetText(Duration(math.floor(GetTime() - (call.start or GetTime()))))
      self.hint:SetText(L["Si no os oís, pulsa «Voz» para reconectar o el icono de auriculares del juego."])
      self.hang:Show(); self.mute:Show(); self.cam:Show()
      self.voice:SetShown(not call.video)
      self.cam.caption:SetText(call.video and L["Quitar vídeo"] or L["Vídeo"])
      self.cam.bg:SetVertexColor(call.video and 0.1 or 0.25, call.video and 0.5 or 0.27, call.video and 0.42 or 0.3)
      local muted = M:IsMuted()
      self.mute.bg:SetVertexColor(muted and 0.85 or 0.25, muted and 0.4 or 0.27, muted and 0.2 or 0.3)
      self.mute.caption:SetText(muted and L["Silenciado"] or L["Micro"])
    end
  end

  local acc = 0
  scr:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    local call = M.call
    if call and call.state == "active" then
      local d = Duration(math.floor(GetTime() - (call.start or GetTime())))
      self.status:SetText(d)
      self.vTime:SetText(d)
      self.vTick = (self.vTick or 0) + 1
      if call.video and self.vTick % 6 == 0 then UI:UpdateVideoModel() end  -- cada 3 s: ¿se ha acercado/alejado?
    end
  end)
end

------------------------------------------------------------
-- Videollamada: modelos y animaciones
------------------------------------------------------------
local function ApplyLook(m, look)
  if not (look and look.race) then return false end
  m:SetUnit("player")
  local ok = pcall(m.SetCustomRace, m, look.race, (look.sex == 3) and 1 or 0)
  if not ok then return false end
  pcall(m.Undress, m)
  for _, item in pairs(look.items) do pcall(m.TryOn, m, item) end
  return true
end

function UI:UpdateVideoModel(force)
  local scr = UI.screens.call
  local call = M.call
  if not (scr and call and call.video and call.state == "active") then return end

  -- tú
  if not scr.pip.ready then
    scr.pip.model:SetUnit("player")
    scr.pip.model:SetPortraitZoom(0.7)
    scr.pip.ready = true
  end

  -- tu amigo: en 3D real si está cerca; si no, con la raza y el equipo que nos ha enviado
  local unit = M:PartnerUnit()
  local src
  if unit and UnitIsVisible(unit) then
    src = "unit:" .. unit
  elseif call.look and call.look.race then
    src = "look"
  elseif unit then
    src = "far:" .. unit
  end
  if src == scr.vSource and not force then return end
  scr.vSource = src

  local m = scr.vModel
  local ok = false
  if src and src:sub(1, 5) == "unit:" then
    ok = pcall(m.SetUnit, m, unit)
  elseif src == "look" then
    ok = ApplyLook(m, call.look)
  end
  local function ShowFallback()
    m:Hide()
    scr.vAvatar:Show(); scr.vNote:Show()
    local race = unit and UnitRace(unit)
    local cls = unit and UnitClass(unit)
    local who = (race and not M.IsSecret(race) and race or "") .. ((cls and not M.IsSecret(cls)) and (" " .. cls) or "")
    scr.vNote:SetText((who ~= "" and (who .. "\n\n") or "") ..
      L["Está lejos de ti: cuando estéis cerca le verás en 3D y moviéndose como él."])
  end
  if ok then
    m:Show()
    m:SetPortraitZoom(0.55)
    m:SetAnimation(scr.partnerAnim or 0)
    scr.vAvatar:Hide(); scr.vNote:Hide()
    -- si el juego no llega a cargar el modelo (muy lejos), se enseña la tarjeta
    C_Timer.After(0.8, function()
      if scr.vSource == src and m.GetModelFileID then
        local okf, fid = pcall(m.GetModelFileID, m)
        if okf and (not fid or fid == 0) then ShowFallback() end
      end
    end)
  else
    ShowFallback()
  end
end

local function PlayAnim(m, anim, dur)
  m.emoteUntil = GetTime() + dur
  m:SetAnimation(anim)
  C_Timer.After(dur, function()
    if GetTime() >= (m.emoteUntil or 0) - 0.05 then m:SetAnimation(m.curState or 0) end
  end)
end

function M:OnVideoEvent(kind, a, mine)
  local scr = UI.screens.call
  if not scr then return end
  if kind == "look" then
    if scr.vSource == "look" or scr.vSource == nil then
      if scr.lookTimer then scr.lookTimer:Cancel() end
      scr.lookTimer = C_Timer.NewTimer(0.6, function() UI:UpdateVideoModel(true) end)
    end
  elseif kind == "emote" then
    local m = mine and scr.pip.model or scr.vModel
    PlayAnim(m, a, a == 66 and 6 or 3)
    if not mine then
      for _, e in ipairs(M.EMOTES) do
        if e[2] == a then scr.vEmote:SetText(L[e[1]] .. "!") end
      end
      if scr.emoteTimer then scr.emoteTimer:Cancel() end
      scr.emoteTimer = C_Timer.NewTimer(2.5, function() scr.vEmote:SetText("") end)
    end
  elseif kind == "state" then
    local m = mine and scr.pip.model or scr.vModel
    if not mine then scr.partnerAnim = a end
    if m.curState == a then return end
    m.curState = a
    if (m.emoteUntil or 0) > GetTime() then return end
    m:SetAnimation(a)
  elseif kind == "speak" then
    local m = mine and scr.pip.model or scr.vModel
    if mine then
      scr.pip:SetBackdropBorderColor(a and 0.2 or 0.8, a and 0.9 or 0.8, a and 0.5 or 0.85, 1)
    end
    if (m.emoteUntil or 0) > GetTime() then return end
    -- hablar solo se nota si está quieto; si está corriendo o saltando, manda eso
    if (m.curState or 0) ~= 0 then return end
    m:SetAnimation(a and 60 or 0)
  end
end

------------------------------------------------------------
-- Registro de llamadas
------------------------------------------------------------
local RESULT = {
  perdida = "|cffff6060Perdida|r", rechazada = "Rechazada", nocontesta = "Sin respuesta",
  ocupado = "Ocupado", cancelada = "Cancelada", fallida = "No conectada",
}

local function BuildRecents()
  local scr = NewScreen("recents", true)
  Header(scr, "Llamadas", "home")
  Scroll(scr)
  scr.empty = EmptyText(scr, L["Todavía no has hecho ni recibido llamadas.\n\nLlama desde Contactos o desde un chat."])

  function scr:Refresh()
    local calls = M.db.calls
    for i, c in ipairs(calls) do
      local r = Row(self, i)
      r.avatar:Set(c.display, c.key)
      r.title:SetText(c.display)
      local dir = c.out and L["Saliente"] or L["Entrante"]
      if c.result == "ok" then
        r.sub:SetText(dir .. " · " .. Duration(c.dur))
      else
        r.sub:SetText(dir .. " · " .. (RESULT[c.result] and L[RESULT[c.result]] or ""))
      end
      r.right:SetText(ShortTime(c.t))
      r.action:Show()
      r.action:SetScript("OnClick", function() M:StartCall(c.key) end)
      r:SetScript("OnClick", function() UI:Show("chat", c.key) end)
    end
    HideRows(self, #calls + 1)
    self.scroll.child:SetHeight(#calls * ROW_H + 4)
    self.empty:SetShown(#calls == 0)
  end
end

------------------------------------------------------------
-- Cámara (la pantalla se vuelve transparente: es el visor)
------------------------------------------------------------
local function BuildCamera()
  local scr = NewScreen("camera")
  for i = 1, 2 do
    local v = Tex(scr, "ARTWORK", 1, 1, 1, 0.18)
    v:SetWidth(1)
    v:SetPoint("TOP", scr, "TOPLEFT", SW * i / 3, -30)
    v:SetPoint("BOTTOM", scr, "BOTTOMLEFT", SW * i / 3, 110)
    local hz = Tex(scr, "ARTWORK", 1, 1, 1, 0.18)
    hz:SetHeight(1)
    local hgt = SH - TOPBAR - 140
    hz:SetPoint("LEFT", scr, "TOPLEFT", 0, -30 - hgt * i / 3)
    hz:SetPoint("RIGHT", scr, "TOPRIGHT", 0, -30 - hgt * i / 3)
  end

  local back = Button(scr, 60, 24, L["< Salir"], 0, 0, 0, 11)
  back.bg:SetColorTexture(0, 0, 0, 0.5)
  back:SetPoint("TOPLEFT", 6, -4)
  back:SetScript("OnClick", function() UI:Show("home") end)

  scr.uiToggle = Button(scr, 120, 24, "", 0, 0, 0, 10)
  scr.uiToggle.bg:SetColorTexture(0, 0, 0, 0.5)
  scr.uiToggle:SetPoint("TOPRIGHT", -6, -4)
  scr.uiToggle:SetScript("OnClick", function()
    M.db.hideUI = not M.db.hideUI
    scr:Refresh()
  end)

  local panel = Tex(scr, "BACKGROUND", 0, 0, 0, 0.55)
  panel:SetPoint("BOTTOMLEFT")
  panel:SetPoint("BOTTOMRIGHT")
  panel:SetHeight(104)

  local shutter = RoundButton(scr, 66, 1, 1, 1)
  shutter:SetPoint("BOTTOM", 0, 22)
  local inner = Circle(shutter, 54, "ARTWORK")
  inner:SetPoint("CENTER")
  inner:SetVertexColor(0.85, 0.85, 0.88)
  shutter:SetScript("OnClick", function() M:TakePhoto() end)

  local gal = Button(scr, 60, 26, "Galería", 0.2, 0.2, 0.24, 10)
  gal:SetPoint("BOTTOMRIGHT", -12, 42)
  gal:SetScript("OnClick", function() UI:Show("gallery") end)

  local hint = Text(scr, 10, 1, 1, 1, "CENTER")
  hint:SetPoint("BOTTOM", 0, 6)
  hint:SetText(L["Mueve la cámara del juego y dispara"])

  function scr:Refresh()
    self.uiToggle.text:SetText(M.db.hideUI and L["Interfaz: se oculta"] or L["Interfaz: visible"])
  end
end

------------------------------------------------------------
-- Galería y foto
------------------------------------------------------------
local CARD_W, CARD_H = (SW - 30) / 2, 156

local function PhotoArt(parent, w, h)
  local art = CreateFrame("Frame", nil, parent)
  art:SetSize(w, h)
  art.bg = art:CreateTexture(nil, "ARTWORK")
  art.bg:SetAllPoints()
  art.bg:SetTexture(WHITE)
  art.icon = art:CreateTexture(nil, "OVERLAY")
  art.icon:SetSize(h * 0.35, h * 0.35)
  art.icon:SetPoint("CENTER", 0, 8)
  art.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_02")
  art.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  art.icon:SetAlpha(0.35)
  -- mapa del sitio donde se hizo la foto (recortado a la "foto")
  art.clip = CreateFrame("Frame", nil, art)
  art.clip:SetAllPoints()
  art.clip:SetClipsChildren(true)
  art.mapf = CreateFrame("Frame", nil, art.clip)
  art.mapf:SetPoint("TOPLEFT")
  art.mapf:SetSize(w, h)
  art.tiles = {}
  -- capa superior: sombra, chincheta y nombre del lugar
  -- la foto de verdad (la copia el revelador a la carpeta fotos del addon)
  art.photoF = CreateFrame("Frame", nil, art)
  art.photoF:SetAllPoints()
  art.photoF:SetFrameLevel(art.clip:GetFrameLevel() + 2)
  art.photo = art.photoF:CreateTexture(nil, "ARTWORK")
  art.photo:SetAllPoints()
  local frac = math.min(1, (w / h) / 2)   -- las fotos reveladas son 2:1, recorte centrado
  art.photo:SetTexCoord(0.5 - frac / 2, 0.5 + frac / 2, 0, 1)
  art.photo:Hide()
  art.top = CreateFrame("Frame", nil, art)
  art.top:SetAllPoints()
  art.top:SetFrameLevel(art.clip:GetFrameLevel() + 5)
  art.shade = art.top:CreateTexture(nil, "BACKGROUND")
  art.shade:SetPoint("BOTTOMLEFT")
  art.shade:SetPoint("BOTTOMRIGHT")
  art.shade:SetHeight(h > 120 and 34 or 26)
  art.shade:SetTexture(WHITE)
  art.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.75), CreateColor(0, 0, 0, 0))
  art.pin = Circle(art.top, h > 120 and 14 or 10, "ARTWORK")
  art.pin:SetVertexColor(1, 1, 1)
  art.pinIn = Circle(art.top, h > 120 and 10 or 7, "OVERLAY")
  art.pinIn:SetPoint("CENTER", art.pin, "CENTER")
  art.pinIn:SetVertexColor(0.9, 0.15, 0.15)
  art.zone = Text(art.top, h > 120 and 16 or 12, 1, 1, 1, "CENTER", "OUTLINE")
  art.zone:SetPoint("BOTTOMLEFT", 6, 8)
  art.zone:SetPoint("BOTTOMRIGHT", -6, 8)
  art.zone:SetWordWrap(true)
  art.pending = Text(art.top, h > 120 and 12 or 9, 1, 0.85, 0.4, "CENTER", "OUTLINE")
  art.pending:SetPoint("TOP", 0, -6)
  art.pending:SetText(L["SIN REVELAR"])
  art.pending:Hide()

  function art:DrawMap(e)
    for _, t in ipairs(self.tiles) do t:Hide() end
    self.pin:Hide(); self.pinIn:Hide()
    if not (e.map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return false end
    local ok, layers = pcall(C_Map.GetMapArtLayers, e.map)
    if not ok or type(layers) ~= "table" or not layers[1] then return false end
    local L = layers[1]
    local ok2, files = pcall(C_Map.GetMapArtLayerTextures, e.map, 1)
    if not ok2 or type(files) ~= "table" or #files == 0 or not L.layerWidth or L.layerWidth == 0 then return false end
    local fw, fh = self:GetSize()
    -- encuadre "de foto": algo de zoom y centrado en donde estabas
    local scale = math.max(fw / L.layerWidth, fh / L.layerHeight) * (e.x and 1.8 or 1)
    local mw, mh = L.layerWidth * scale, L.layerHeight * scale
    local px, py = (e.x or 0.5) * mw, (e.y or 0.5) * mh
    local ox = math.min(0, math.max(fw - mw, fw / 2 - px))
    local oy = math.min(0, math.max(fh - mh, fh / 2 - py))
    local cols = math.max(1, math.ceil(L.layerWidth / L.tileWidth))
    local tw, th = L.tileWidth * scale, L.tileHeight * scale
    self.mapf:SetSize(mw, mh)
    for i, fid in ipairs(files) do
      local t = self.tiles[i]
      if not t then
        t = self.mapf:CreateTexture(nil, "ARTWORK")
        self.tiles[i] = t
      end
      local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
      t:SetTexture(fid)
      t:SetSize(tw, th)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", self.clip, "TOPLEFT", ox + col * tw, -(oy + row * th))
      t:Show()
    end
    if e.x then
      self.pin:ClearAllPoints()
      self.pin:SetPoint("CENTER", self.clip, "TOPLEFT", ox + px, -(oy + py))
      self.pin:Show(); self.pinIn:Show()
    end
    return true
  end

  function art:Set(e)
    local r, g, b = ColorFor(e.zone)
    self.bg:SetGradient("VERTICAL", CreateColor(r * 0.35, g * 0.35, b * 0.35, 1), CreateColor(r, g, b, 1))
    self.zone:SetText(e.sub and e.sub ~= "" and e.sub or e.zone)
    local hasMap = self:DrawMap(e)
    self.icon:SetShown(not hasMap)
    -- ¿está revelada?
    local shown = false
    self.photo:Hide()
    if e.file and not M.pendingPhotos[e] then
      local path = M.PHOTO_DIR .. e.file:gsub("%.%w+$", "") .. ".png"
      local ok, res = pcall(self.photo.SetTexture, self.photo, path)
      shown = ok and res ~= false and self.photo:GetTexture() ~= nil
    end
    self.photo:SetShown(shown)
    if shown then self.pin:Hide(); self.pinIn:Hide() end
    self.pending:SetShown(M.pendingPhotos[e] and true or false)
    self.hasPhoto = shown
  end
  return art
end

local function BuildGallery()
  local scr = NewScreen("gallery", true)
  local h = Header(scr, "Galería", function()
    if scr.pickFor then UI:Show("chat", scr.pickFor) else UI:Show("home") end
  end)
  local cam = Button(h, 64, 26, "Cámara", 0.1, 0.45, 0.38, 11)
  cam:SetPoint("RIGHT", -8, 0)
  cam:SetScript("OnClick", function() UI:Show("camera") end)
  local dev = Button(h, 64, 26, L["Revelar"], 0.55, 0.42, 0.05, 11)
  dev:SetPoint("RIGHT", cam, "LEFT", -4, 0)
  dev:SetScript("OnClick", function() ReloadUI() end)
  dev:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Revelar fotos nuevas"])
    GameTooltip:AddLine(L["Recarga la interfaz para que el juego cargue las fotos nuevas. Las prepara Forever Mobile Companion."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  dev:SetScript("OnLeave", function() GameTooltip:Hide() end)
  scr.devBtn = dev
  Scroll(scr)
  scr.empty = EmptyText(scr, L["No hay fotos todavía.\n\nAbre la Cámara y haz tu primera foto."])
  scr.cards = {}

  function scr:OnOpen(arg)
    self.pickFor = arg and arg.pickFor or nil
    self.header.title:SetText(self.pickFor and L["Elige una foto"] or "Galería")
  end

  function scr:Refresh()
    self.devBtn:SetShown(M:PendingCount() > 0)
    local g = M.db.gallery
    for i, e in ipairs(g) do
      local c = self.cards[i]
      if not c then
        c = CreateFrame("Button", nil, self.scroll.child)
        c:SetSize(CARD_W, CARD_H)
        local pb = Tex(c, "BACKGROUND", 0.93, 0.92, 0.88, 1)
        pb:SetAllPoints()
        c.art = PhotoArt(c, CARD_W - 12, 104)
        c.art:SetPoint("TOP", 0, -6)
        c.date = Text(c, 10, 0.25, 0.25, 0.28, "CENTER")
        c.date:SetPoint("TOP", c.art, "BOTTOM", 0, -8)
        c.note = Text(c, 10, 0.35, 0.35, 0.4, "CENTER")
        c.note:SetPoint("TOP", c.date, "BOTTOM", 0, -4)
        c.note:SetWidth(CARD_W - 12)
        c.note:SetWordWrap(false)
        local hl = c:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        self.cards[i] = c
      end
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", 10 + col * (CARD_W + 10), -10 - row * (CARD_H + 10))
      c.art:Set(e)
      c.date:SetText(date("%d/%m/%Y %H:%M", e.t))
      c.note:SetText((e.note and e.note ~= "") and e.note or (e.with and (L["con "] .. e.with) or ""))
      c:SetScript("OnClick", function()
        if self.pickFor then
          local key = self.pickFor
          M:SendPhotoTo(key, e)
          UI:Show("chat", key)
        else
          UI:Show("photo", e)
        end
      end)
      c:Show()
    end
    for i = #g + 1, #self.cards do self.cards[i]:Hide() end
    self.scroll.child:SetHeight(math.ceil(#g / 2) * (CARD_H + 10) + 10)
    self.empty:SetShown(#g == 0)
  end
end

local function BuildPhoto()
  local scr = NewScreen("photo", true)
  Header(scr, L["Foto"], "gallery")
  Scroll(scr)
  local c = scr.scroll.child
  c:SetHeight(630)

  local frame = Tex(c, "BACKGROUND", 0.93, 0.92, 0.88, 1)
  frame:SetSize(SW - 24, 176)
  frame:SetPoint("TOP", 0, -12)
  scr.art = PhotoArt(c, SW - 40, 160)
  scr.art:SetPoint("TOP", 0, -20)
  -- clic en la foto = verla en grande
  local zoom = CreateFrame("Button", nil, c)
  zoom:SetAllPoints(scr.art)
  zoom:SetFrameLevel(scr.art:GetFrameLevel() + 10)
  local zhint = Text(zoom, 9, 1, 1, 1, "RIGHT", "OUTLINE")
  zhint:SetPoint("TOPRIGHT", -6, -6)
  zhint:SetText(L["Clic para ampliar"])
  zoom:SetScript("OnClick", function()
    local e = scr.entry
    if not e then return end
    if M.pendingPhotos[e] then return M:Toast(L["Revela la foto primero para verla en grande"]) end
    local base = e.file and e.file:gsub("%.%w+$", "")
    local place = ((e.sub and e.sub ~= "") and (e.sub .. ", ") or "") .. (e.zone or "")
    M:OpenViewer({ path = base and (M.PHOTO_DIR .. base .. ".png"), caption = place .. "  ·  " .. date("%d/%m/%Y %H:%M", e.t),
                   loc = e.x and { map = e.map, x = e.x, y = e.y } or nil })
  end)

  scr.info = Text(c, 11, 0.85, 0.87, 0.9)
  scr.info:SetPoint("TOPLEFT", 14, -202)
  scr.info:SetWidth(SW - 28)
  scr.info:SetSpacing(4)

  local fl = Text(c, 10, 0.6, 0.62, 0.66)
  fl:SetPoint("TOPLEFT", 14, -292)
  fl:SetText(L["Archivo (en la carpeta Screenshots):"])
  local fileBox = CreateFrame("EditBox", nil, c, "BackdropTemplate")
  fileBox:SetSize(SW - 28, 24)
  fileBox:SetPoint("TOPLEFT", 14, -306)
  fileBox:SetBackdrop({ bgFile = WHITE })
  fileBox:SetBackdropColor(0.15, 0.15, 0.18, 1)
  fileBox:SetFontObject(ChatFontNormal)
  fileBox:SetTextInsets(6, 6, 0, 0)
  fileBox:SetAutoFocus(false)
  fileBox:SetScript("OnTextChanged", function(self, user) if user then self:SetText(self.value or "") end end)
  fileBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  fileBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  scr.fileBox = fileBox

  local nl = Text(c, 10, 0.6, 0.62, 0.66)
  nl:SetPoint("TOPLEFT", 14, -342)
  nl:SetText(L["Nota:"])
  local note = CreateFrame("EditBox", nil, c, "BackdropTemplate")
  note:SetSize(SW - 28, 26)
  note:SetPoint("TOPLEFT", 14, -356)
  note:SetBackdrop({ bgFile = WHITE })
  note:SetBackdropColor(0.17, 0.17, 0.2, 1)
  note:SetFontObject(ChatFontNormal)
  note:SetTextInsets(6, 6, 0, 0)
  note:SetAutoFocus(false)
  note:SetMaxLetters(80)
  note:SetScript("OnTextChanged", function(self, user)
    if user and scr.entry then scr.entry.note = self:GetText() end
  end)
  note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  scr.note = note

  local map = Button(c, (SW - 38) / 2, 30, L["Ver en el mapa"], 0.0, 0.45, 0.36, 11)
  map:SetPoint("TOPLEFT", 14, -400)
  map:SetScript("OnClick", function() M:ShowPhotoOnMap(scr.entry) end)
  scr.mapBtn = map

  local del = ConfirmButton(c, (SW - 38) / 2, 30, L["Borrar"], 0.6, 0.18, 0.18, function()
    for i, e in ipairs(M.db.gallery) do
      if e == scr.entry then table.remove(M.db.gallery, i) break end
    end
    UI:Show("gallery")
  end)
  del:SetPoint("TOPRIGHT", -14, -400)

  local route = Button(c, (SW - 38) / 2, 30, L["Ir allí (ruta)"], 0.0, 0.45, 0.36, 11)
  route:SetPoint("TOPLEFT", 14, -438)
  route:SetScript("OnClick", function()
    local e = scr.entry
    if e then M:RouteTo(e.map, e.x, e.y) end
  end)
  scr.routeBtn = route

  local send = Button(c, (SW - 38) / 2, 30, L["Enviar a..."], 0.25, 0.3, 0.6, 11)
  send:SetPoint("TOPRIGHT", -14, -438)
  send:SetScript("OnClick", function()
    if scr.entry then UI:Show("picker", { mode = "sendphoto", photo = scr.entry }) end
  end)

  local dev = Button(c, SW - 28, 30, L["Revelar fotos (recarga la interfaz)"], 0.55, 0.42, 0.05, 11)
  dev:SetPoint("TOPLEFT", 14, -476)
  dev:SetScript("OnClick", function() ReloadUI() end)
  scr.devBtn = dev

  local tip = Text(c, 10, 0.55, 0.57, 0.6, "CENTER")
  tip:SetWidth(SW - 30)
  tip:SetPoint("TOP", 0, -520)
  scr.tip = tip

  function scr:Refresh(e)
    e = e or self.entry
    if not e then return end
    self.entry = e
    self.scroll:SetVerticalScroll(0)
    self.art:Set(e)
    local lines = {}
    lines[#lines + 1] = L["|cff9fe0c8Lugar:|r "] .. ((e.sub and e.sub ~= "") and (e.sub .. ", ") or "") .. (e.zone or "")
    if e.x then
      lines[#lines + 1] = string.format(L["|cff9fe0c8Coordenadas:|r %.1f, %.1f  |cff888888(pulsa \"Ir allí\")|r"], e.x * 100, e.y * 100)
    end
    lines[#lines + 1] = L["|cff9fe0c8Fecha:|r "] .. date(L["%d/%m/%Y a las %H:%M"], e.t)
    if e.with then lines[#lines + 1] = L["|cff9fe0c8Con:|r "] .. e.with end
    if e.char then lines[#lines + 1] = L["|cff9fe0c8Personaje:|r "] .. e.char end
    self.info:SetText(table.concat(lines, "\n"))
    self.fileBox.value = e.file or ""
    self.fileBox:SetText(e.file or "")
    self.fileBox:SetCursorPosition(0)
    self.note:SetText(e.note or "")
    self.mapBtn:SetEnabled(e.x ~= nil)
    self.mapBtn:SetAlpha(e.x and 1 or 0.4)
    self.routeBtn:SetEnabled(e.x ~= nil)
    self.routeBtn:SetAlpha(e.x and 1 or 0.4)
    local pending = M.pendingPhotos[e] and true or false
    self.devBtn:SetShown(pending)
    if pending then
      self.tip:SetText(L["Foto sin revelar: pulsa «Revelar» y la verás."])
    elseif self.art.hasPhoto then
      self.tip:SetText(L["La foto original, a tamaño completo, está en la carpeta Screenshots de WoW."])
    else
      self.tip:SetText(L["No encuentro esta foto revelada. Necesitas Forever Mobile Companion funcionando; después reinicia el juego."])
    end
  end
end

------------------------------------------------------------
-- Ajustes
------------------------------------------------------------
local function Toggle(parent, y, label, getter, setter)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(SW, 46)
  row:SetPoint("TOPLEFT", 0, y)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.05)
  local t = Text(row, 12, 1, 1, 1)
  t:SetPoint("LEFT", 14, 0)
  t:SetPoint("RIGHT", -70, 0)
  t:SetText(label)
  local pill = CreateFrame("Frame", nil, row)
  pill:SetSize(44, 22)
  pill:SetPoint("RIGHT", -14, 0)
  pill.bg = Tex(pill, "ARTWORK", 0.3, 0.3, 0.33, 1)
  pill.bg:SetAllPoints()
  pill.knob = Tex(pill, "OVERLAY", 1, 1, 1, 1)
  pill.knob:SetSize(18, 18)
  function row:Update()
    local on = getter()
    if on then pill.bg:SetColorTexture(0.0, 0.55, 0.43, 1) else pill.bg:SetColorTexture(0.3, 0.3, 0.33, 1) end
    pill.knob:ClearAllPoints()
    pill.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
  end
  row:SetScript("OnClick", function(self) setter(not getter()); self:Update() end)
  row:Update()
  return row
end

local function NavRow(parent, y, label, fn)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(SW, 44)
  row:SetPoint("TOPLEFT", 0, y)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.05)
  row.label = Text(row, 12, 1, 1, 1)
  row.label:SetPoint("LEFT", 60, 0)
  row.label:SetText(label)
  row.thumb = Circle(row, 36)
  row.thumb:SetPoint("LEFT", 14, 0)
  local arrow = Text(row, 14, 0.6, 0.6, 0.65, "RIGHT")
  arrow:SetPoint("RIGHT", -14, 0)
  arrow:SetText(">")
  row:SetScript("OnClick", fn)
  return row
end

local function BuildSettings()
  local scr = NewScreen("settings", true)
  Header(scr, "Ajustes", "home")
  scr.avatarRow = NavRow(scr, -HEADER - 4, L["Foto de perfil"], function() UI:Show("imgpicker", { mode = "avatar", back = "settings" }) end)
  scr.wallRow = NavRow(scr, -HEADER - 48, L["Fondo de pantalla"], function() UI:Show("imgpicker", { mode = "wallpaper", back = "settings" }) end)
  scr.voiceRow = NavRow(scr, -HEADER - 92, L["Chat de voz (micro y sonido)"], function() UI:Show("voice") end)
  scr.voiceRow.thumb:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout")
  scr.voiceRow.thumb:SetVertexColor(1, 1, 1)
  scr.friendsRow = NavRow(scr, -HEADER - 136, L["Lista de amigos del juego"], function() M:OpenGameFriends() end)
  scr.friendsRow.thumb:SetTexture("Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend")
  scr.friendsRow.thumb:SetVertexColor(1, 1, 1)
  scr.langRow = NavRow(scr, -HEADER - 180, L["Idioma"], function() UI:Show("lang") end)
  scr.langRow.thumb:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
  scr.langRow.thumb:SetVertexColor(1, 1, 1)
  scr.langRow.value = Text(scr.langRow, 11, 0.6, 0.62, 0.66, "RIGHT")
  scr.langRow.value:SetPoint("RIGHT", -30, 0)
  scr.toggles = {
    Toggle(scr, -HEADER - 228, L["Abrir el móvil con la tecla de Amigos (O)"],
      function() return M.db.replaceSocial ~= false end,
      function(v) M.db.replaceSocial = v; M:ApplySocialKey() end),
    Toggle(scr, -HEADER - 272, L["Ocultar la interfaz al hacer fotos"],
      function() return M.db.hideUI end, function(v) M.db.hideUI = v end),
    Toggle(scr, -HEADER - 316, L["Abrir el móvil al recibir un mensaje"],
      function() return M.db.openOnMsg end, function(v) M.db.openOnMsg = v end),
  }
  local HB = (SW - 34) / 2
  local clearChats = ConfirmButton(scr, HB, 30, L["Borrar chats"], 0.35, 0.18, 0.18, function()
    wipe(M.db.chats)
    UI:UpdateBadges()
  end)
  clearChats:SetPoint("TOPLEFT", 14, -HEADER - 368)
  local clearCalls = ConfirmButton(scr, HB, 30, L["Borrar llamadas"], 0.35, 0.18, 0.18, function()
    wipe(M.db.calls)
  end)
  clearCalls:SetPoint("TOPRIGHT", -14, -HEADER - 368)

  local help = Text(scr, 10, 0.62, 0.65, 0.7)
  help:SetWidth(SW - 28)
  help:SetPoint("TOP", 0, -HEADER - 412)
  help:SetSpacing(3)
  help:SetText(M:CompanionText() .. "\n" ..
    L["Comandos: /movil, /movil amigos, /movil musica, /movil foto, /movil colgar, /movil reset, /movil borrarpin."])

  function scr:Refresh()
    self.langRow.value:SetText(M:LangName())
    for _, t in ipairs(self.toggles) do t:Update() end
    if M.SetAvatarTexture then
      if not M:SetAvatarTexture(self.avatarRow.thumb) then
        self.avatarRow.thumb:SetTexture(WHITE)
        local r, g, b = ColorFor(UnitName("player"))
        self.avatarRow.thumb:SetVertexColor(r, g, b)
      end
      M:SetWallpaperThumb(self.wallRow.thumb)
    end
  end
end

------------------------------------------------------------
-- Aviso emergente
------------------------------------------------------------
local function BuildToast()
  local t = CreateFrame("Button", "ForeverMobileToast", UIParent, "BackdropTemplate")
  t:SetSize(290, 56)
  t:SetPoint("TOP", 0, -100)
  t:SetFrameStrata("DIALOG")
  t:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  t:SetBackdropColor(0.04, 0.12, 0.15, 0.96)
  t:SetBackdropBorderColor(0.85, 0.65, 0.22, 1)
  t.av = Avatar(t, 36)
  t.av:SetPoint("LEFT", 10, 0)
  t.title = Text(t, 12, 1, 1, 1)
  t.title:SetPoint("TOPLEFT", 56, -11)
  t.title:SetPoint("RIGHT", -10, 0)
  t.title:SetWordWrap(false)
  t.body = Text(t, 11, 0.8, 0.82, 0.86)
  t.body:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -5)
  t.body:SetPoint("RIGHT", -10, 0)
  t.body:SetWordWrap(false)
  t:Hide()
  t:SetScript("OnClick", function(self)
    self:Hide()
    if self.key then M:OpenPhone("chat", self.key) else M:OpenPhone() end
  end)
  UI.toast = t
end

function M:ShowToast(title, body, key)
  local t = UI.toast
  if not t then return M:Print(body) end
  t.key = key
  t.av:Set(title, key)
  t.title:SetText(title)
  t.body:SetText(body)
  t:Show()
  if t.timer then t.timer:Cancel() end
  t.timer = C_Timer.NewTimer(5, function() t:Hide() end)
end

------------------------------------------------------------
-- Botón flotante
------------------------------------------------------------
local function BuildButton()
  local b = CreateFrame("Button", "ForeverMobileButton", UIParent, "BackdropTemplate")
  b:SetSize(40, 40)
  b:SetFrameStrata("MEDIUM")
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  b:RegisterForDrag("LeftButton")
  b:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  b:SetBackdropBorderColor(0.85, 0.65, 0.22, 1)   -- borde dorado, a juego con el icono
  local ic = b:CreateTexture(nil, "ARTWORK")
  ic:SetPoint("TOPLEFT", 2, -2)
  ic:SetPoint("BOTTOMRIGHT", -2, 2)
  ic:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\icono")
  ic:SetTexCoord(0.04, 0.96, 0.04, 0.96)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(ic)
  hl:SetColorTexture(1, 1, 1, 0.2)
  b.badge = Badge(b, 18)
  b.badge:SetPoint("TOPRIGHT", 6, 6)
  b.badge.circle:SetVertexColor(0.9, 0.2, 0.2)

  if M.db.btnPos then
    b:SetPoint(M.db.btnPos[1], UIParent, M.db.btnPos[2], M.db.btnPos[3], M.db.btnPos[4])
  else
    b:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -20)
  end
  b:SetScript("OnDragStart", b.StartMoving)
  b:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local a, _, r, x, y = self:GetPoint()
    M.db.btnPos = { a, r, x, y }
  end)
  b:SetScript("OnClick", function() M:TogglePhone() end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L["Forever Mobile"])
    GameTooltip:AddLine(L["Clic: abrir o cerrar el móvil"], 1, 1, 1)
    GameTooltip:AddLine(L["Arrastra para moverlo"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.button = b
end

------------------------------------------------------------
-- El móvil
------------------------------------------------------------
local function BuildViewer()
  local v = CreateFrame("Frame", "ForeverMobileViewer", UIParent)
  v:SetAllPoints(UIParent)
  v:SetFrameStrata("FULLSCREEN_DIALOG")
  v:EnableMouse(true)
  v:Hide()
  local bg = Tex(v, "BACKGROUND", 0, 0, 0, 0.9)
  bg:SetAllPoints()
  v:SetScript("OnMouseUp", function(self) self:Hide() end)
  v.img = v:CreateTexture(nil, "ARTWORK")
  v.img:SetPoint("CENTER", 0, 30)
  v.pixHolder = CreateFrame("Frame", nil, v)
  v.pixHolder:SetSize(512, 512)
  v.pixHolder:SetPoint("CENTER", 0, 30)
  v.caption = Text(v, 15, 1, 1, 1, "CENTER")
  v.route = Button(v, 150, 32, L["Ir allí (ruta)"], 0.0, 0.45, 0.36, 13)
  v.close = Button(v, 110, 32, L["Cerrar"], 0.3, 0.3, 0.34, 13)
  v.close:SetScript("OnClick", function() v:Hide() end)
  v.hint = Text(v, 11, 0.7, 0.7, 0.75, "CENTER")
  v.hint:SetPoint("BOTTOM", 0, 30)
  v.hint:SetText(L["Clic fuera de la foto o Esc para cerrar"])
  tinsert(UISpecialFrames, "ForeverMobileViewer")
  UI.viewer = v
end

function M:OpenViewer(o)
  local v = UI.viewer
  if not v or not o then return end
  v.img:Hide()
  if v.pix then v.pix:Clear(); v.pixHolder:Hide() end
  local anchor
  if o.path then
    local W = math.min(UIParent:GetWidth() * 0.8, (UIParent:GetHeight() * 0.7) * 2)
    v.img:SetTexture(o.path)
    v.img:SetSize(W, W / 2)
    v.img:Show()
    anchor = v.img
  elseif o.px then
    if not v.pix then
      v.pix = M:CreatePixelFrame(v.pixHolder, 512)
      v.pix:SetPoint("TOPLEFT")
    end
    v.pixHolder:SetScale(math.min(1, (UIParent:GetHeight() * 0.7) / 512))
    v.pixHolder:Show()
    v.pix:SetPixels(o.px)
    anchor = v.pixHolder
  else
    return
  end
  v.caption:ClearAllPoints()
  v.caption:SetPoint("TOP", anchor, "BOTTOM", 0, -14)
  v.caption:SetText(o.caption or "")
  v.close:ClearAllPoints()
  v.route:ClearAllPoints()
  if o.loc and o.loc.map then
    v.route:SetPoint("TOPRIGHT", v.caption, "BOTTOM", -6, -12)
    v.close:SetPoint("TOPLEFT", v.caption, "BOTTOM", 6, -12)
    v.route:SetScript("OnClick", function() v:Hide(); M:RouteTo(o.loc.map, o.loc.x, o.loc.y) end)
    v.route:Show()
  else
    v.close:SetPoint("TOP", v.caption, "BOTTOM", 0, -12)
    v.route:Hide()
  end
  v:Show()
end

UI.H = {
  Row = Row, HideRows = HideRows, ROW_H = ROW_H,
  W = W, H = H, SW = SW, SH = SH, TOPBAR = TOPBAR, HEADER = HEADER, WHITE = WHITE, MASK = MASK,
  Tex = Tex, Text = Text, Circle = Circle, Button = Button, RoundButton = RoundButton, Avatar = Avatar,
  Badge = Badge, EmptyText = EmptyText, ConfirmButton = ConfirmButton, NewScreen = NewScreen,
  Header = Header, Scroll = Scroll, Toggle = Toggle, ColorFor = ColorFor, ShortTime = ShortTime,
}

function M:BuildUI()
  if UI.phone then return end

  local p = CreateFrame("Frame", "ForeverMobilePhone", UIParent, "BackdropTemplate")
  p:SetSize(W, H)
  p:SetScale(M.db.scale or 0.9)
  p:SetFrameStrata("HIGH")
  p:SetClampedToScreen(true)
  p:SetMovable(true)
  p:EnableMouse(true)
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", p.StartMoving)
  p:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local a, _, r, x, y = self:GetPoint()
    M.db.pos = { a, r, x, y }
  end)
  if M.db.pos then
    p:SetPoint(M.db.pos[1], UIParent, M.db.pos[2], M.db.pos[3], M.db.pos[4])
  else
    p:SetPoint("RIGHT", UIParent, "RIGHT", -90, 0)
  end
  p:Hide()
  tinsert(UISpecialFrames, "ForeverMobilePhone")
  UI.phone = p

  -- botón de inicio: el engranaje azul de la carcasa
  local home = CreateFrame("Button", nil, p)
  home:SetSize(38, 38)
  home:SetPoint("CENTER", p, "BOTTOMLEFT", 171.3, 32.3)
  local hglow = home:CreateTexture(nil, "HIGHLIGHT")
  hglow:SetTexture(MASK)
  hglow:SetAllPoints()
  hglow:SetVertexColor(0.3, 1, 1, 0.35)
  hglow:SetBlendMode("ADD")
  home:SetScript("OnClick", function()
    if UI.current == "home" and UI.screens.home.GoPage then UI.screens.home:GoPage(1) end
    UI:Show(M.call and "call" or "home")
  end)
  UI.homeButton = home

  -- pantalla
  local s = CreateFrame("Frame", nil, p)
  s:SetPoint("TOPLEFT", SCREEN_X, SCREEN_Y)
  s:SetSize(SW, SH)
  s:SetClipsChildren(true)
  s:EnableMouse(true)      -- dentro de la pantalla no se arrastra el móvil: solo por la carcasa
  UI.screen = s
  local wp = s:CreateTexture(nil, "BACKGROUND", nil, -8)
  wp:SetAllPoints()
  wp:SetTexture(WHITE)
  wp:SetGradient("VERTICAL", CreateColor(0.16, 0.08, 0.24, 1), CreateColor(0.04, 0.12, 0.2, 1))
  UI.wallpaper = wp

  -- barra de estado
  local sb = CreateFrame("Frame", nil, s)
  sb:SetPoint("TOPLEFT")
  sb:SetPoint("TOPRIGHT")
  sb:SetHeight(TOPBAR)
  sb:SetFrameLevel(s:GetFrameLevel() + 20)
  local sbbg = Tex(sb, "BACKGROUND", 0, 0, 0, 0.35)
  sbbg:SetAllPoints()
  sbbg:SetAlpha(0.4)
  UI.clock = Text(sb, 11, 1, 1, 1)
  UI.clock:SetPoint("LEFT", 8, 0)
  local carrier = Text(sb, 10, 1, 1, 1, "RIGHT")
  carrier:SetPoint("RIGHT", -8, 0)
  carrier:SetText(L["Forever 5G   100%"])
  UI.clock:SetText(date("%H:%M"))
  C_Timer.NewTicker(10, function()
    UI.clock:SetText(date("%H:%M"))
    if p:IsShown() and UI.current == "home" then UI.screens.home:Refresh() end
  end)

  -- destello al hacer foto
  local flash = CreateFrame("Frame", nil, s)
  flash:SetAllPoints()
  flash:SetFrameLevel(s:GetFrameLevel() + 30)
  Tex(flash, "OVERLAY", 1, 1, 1, 1):SetAllPoints()
  flash:Hide()
  flash:SetScript("OnUpdate", function(self, el)
    local a = self:GetAlpha() - el * 2.5
    if a <= 0 then self:Hide() else self:SetAlpha(a) end
  end)
  UI.flash = flash

  local skin = CreateFrame("Frame", nil, p)
  skin:SetAllPoints()
  skin:SetFrameLevel(s:GetFrameLevel() + 40)
  local body = skin:CreateTexture(nil, "ARTWORK")
  body:SetAllPoints()
  body:SetTexture(SKIN .. "marco")
  body:SetTexCoord(0, 1, 0, 947 / 1024)
  UI.skin = skin
  home:SetFrameLevel(skin:GetFrameLevel() + 2)

  -- cerrar: el tornillo de arriba a la derecha
  local close = CreateFrame("Button", nil, skin)
  close:SetSize(24, 24)
  close:SetPoint("CENTER", p, "TOPLEFT", 300, -59)
  local cglow = close:CreateTexture(nil, "HIGHLIGHT")
  cglow:SetTexture(MASK)
  cglow:SetAllPoints()
  cglow:SetVertexColor(1, 0.85, 0.4, 0.45)
  cglow:SetBlendMode("ADD")
  close:SetScript("OnClick", function() p:Hide() end)
  close:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Cerrar"])
    GameTooltip:Show()
  end)
  close:SetScript("OnLeave", GameTooltip_Hide)

  -- la bola de la antena brilla si tienes mensajes sin leer
  local orb = skin:CreateTexture(nil, "OVERLAY")
  orb:SetTexture(MASK)
  orb:SetSize(26, 26)
  orb:SetPoint("CENTER", p, "TOPLEFT", 31, -10)
  orb:SetVertexColor(0.3, 1, 1, 1)
  orb:SetBlendMode("ADD")
  orb:Hide()
  local pulse = orb:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local fa = pulse:CreateAnimation("Alpha")
  fa:SetFromAlpha(0.15)
  fa:SetToAlpha(0.9)
  fa:SetDuration(0.8)
  UI.orb, UI.orbPulse = orb, pulse

  BuildHome()
  BuildChats()
  BuildContacts()
  BuildChat()
  BuildPicker()
  BuildCall()
  BuildRecents()
  BuildCamera()
  BuildGallery()
  BuildPhoto()
  BuildSettings()
  BuildToast()
  BuildViewer()
  BuildButton()
  for _, build in ipairs(UI.extra) do build() end

  UI.current = "home"
  UI:UpdateBadges()
end

function UI:Show(name, arg)
  if not UI.phone then return end
  local scr = UI.screens[name]
  if not scr then return end
  for n, f in pairs(UI.screens) do
    if n ~= name then f:Hide() end
  end
  UI.current, UI.currentArg = name, arg
  local camera = (name == "camera")
  UI.phone:EnableMouse(not camera)   -- en modo cámara puedes girar la cámara a través del visor
  UI.wallpaper:SetShown(not camera)
  scr:Show()
  if scr.OnOpen then scr:OnOpen(arg) end
  if scr.Refresh then scr:Refresh(arg) end
end

function UI:UpdateBadges()
  local n = M:TotalUnread()
  if UI.button then UI.button.badge:SetCount(n) end
  if UI.screens.home and UI.screens.home.badge then UI.screens.home.badge:SetCount(n) end
  if UI.orb then
    UI.orb:SetShown(n > 0)
    if n > 0 then UI.orbPulse:Play() else UI.orbPulse:Stop() end
  end
end

------------------------------------------------------------
-- Conexión con la lógica
------------------------------------------------------------
function M:OpenPhone(screen, arg)
  if not UI.phone then return end
  UI.phone:Show()
  if screen then
    UI:Show(screen, arg)
  else
    UI:Show(UI.current or "home", UI.currentArg)
  end
end

function M:TogglePhone()
  if not UI.phone then return end
  if UI.phone:IsShown() then UI.phone:Hide() else M:OpenPhone() end
end

function M:IsChatOpen(key)
  return UI.phone and UI.phone:IsShown() and UI.current == "chat" and UI.currentArg == key
end

function M:Notify(key, display, text)
  if M.db.openOnMsg and not M.call then
    M:OpenPhone("chat", key)
    return
  end
  M:ShowToast(display, text, key)
  UI:UpdateBadges()
end

function M:OnDataChanged(kind, key)
  UI:UpdateBadges()
  if not (UI.phone and UI.phone:IsShown()) then return end
  local cur = UI.current
  if kind == "chat" then
    if cur == "chat" and UI.currentArg == key then
      UI.screens.chat:Refresh(key)
    elseif cur == "chats" or cur == "home" then
      UI.screens[cur]:Refresh()
    end
  elseif kind == "contacts" then
    if cur == "contacts" then
      UI.screens.contacts:Refresh()
    elseif cur == "chat" then
      UI.screens.chat:Refresh(UI.currentArg)
    end
  elseif kind == "avatars" then
    if cur == "chats" or cur == "contacts" or cur == "recents" or cur == "call" then UI.screens[cur]:Refresh() end
  elseif kind == "gallery" and cur == "gallery" then
    UI.screens.gallery:Refresh()
  elseif kind == "calls" and cur == "recents" then
    UI.screens.recents:Refresh()
  end
end

function M:OnCallChanged()
  if not UI.phone then return end
  if M.call then
    if UI.current ~= "call" then
      UI.beforeCall, UI.beforeCallArg = UI.current, UI.currentArg
    end
    UI.phone:Show()
    UI:Show("call")
  elseif UI.current == "call" then
    local back = UI.beforeCall
    if not back or back == "call" or back == "camera" then back = "home" end
    UI:Show(back, UI.beforeCallArg)
  end
  UI:UpdateBadges()
end

function M:HidePhoneForPhoto()
  UI.wasShown = UI.phone:IsShown()
  UI.phone:Hide()
  UI.button:Hide()
  UI.toast:Hide()
end

function M:ShowPhoneAfterPhoto(entry)
  UI.button:Show()
  UI.phone:Show()
  if entry then
    UI:Show("photo", entry)
    UI.flash:SetAlpha(1)
    UI.flash:Show()
  else
    UI:Show("camera")
    M:Toast(L["No se pudo hacer la foto"])
  end
end

------------------------------------------------------------
-- Zumbido: el móvil vibra
------------------------------------------------------------
local function Shake(frame, duration, strength)
  if not frame or frame.isShaking then return end
  local a, rel, r, x, y = frame:GetPoint()
  if not a then return end
  frame.isShaking = true
  frame.shaker = frame.shaker or CreateFrame("Frame")
  local t = 0
  frame.shaker:SetScript("OnUpdate", function(self, el)
    t = t + el
    frame:ClearAllPoints()
    if t >= duration then
      frame:SetPoint(a, rel, r, x, y)
      frame.isShaking = nil
      self:SetScript("OnUpdate", nil)
      return
    end
    frame:SetPoint(a, rel, r, x + math.random(-strength, strength), y + math.random(-strength, strength))
  end)
end

function M:OnBuzz(key, sentByMe)
  if not UI.phone then return end
  if sentByMe then
    Shake(UI.phone, 0.35, 3)
    return
  end
  if not M.call then
    M:OpenPhone("chat", key)
  else
    UI.phone:Show()
  end
  Shake(UI.phone, 0.9, 9)
  Shake(UI.button, 0.9, 5)
end
