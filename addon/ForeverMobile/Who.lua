-- Forever Mobile - Who?: busca jugadores por clase y zona (como /who) y escríbeles o invítalos
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "Who?", "Interface\\Icons\\INV_Misc_QuestionMark", "who", "mapa" })

local who = { class = nil, zone = nil, cont = 1, results = {}, searching = false }
M.who = who

------------------------------------------------------------
-- Clases y zonas
------------------------------------------------------------
local function Classes()
  local list = {}
  for i = 1, (GetNumClasses and GetNumClasses() or 0) do
    local name, file = GetClassInfo(i)
    if name and file then list[#list + 1] = { name = name, file = file } end
  end
  return list
end

-- Kalimdor (izquierda) y Reinos del Este (derecha): IDs de Forever/Classic o de retail
local function Continents()
  for _, pair in ipairs({ { 1414, 1415 }, { 12, 13 } }) do
    local a, b = C_Map.GetMapInfo(pair[1]), C_Map.GetMapInfo(pair[2])
    if a and b then return { { id = pair[1], name = a.name }, { id = pair[2], name = b.name } } end
  end
  return {}
end

local zoneCache = {}
local function Zones(contID)
  if zoneCache[contID] then return zoneCache[contID] end
  local list, seen = {}, {}
  local ok, kids = pcall(C_Map.GetMapChildrenInfo, contID, Enum.UIMapType.Zone, false)
  if ok and type(kids) == "table" then
    for _, k in ipairs(kids) do
      if k.name and not seen[k.name] then seen[k.name] = true; list[#list + 1] = k.name end
    end
  end
  table.sort(list)
  zoneCache[contID] = list
  return list
end

------------------------------------------------------------
-- Que la búsqueda no abra la ventana de /who del juego
------------------------------------------------------------
local ev = CreateFrame("Frame")
local suppressUntil = 0
local muted = {}

local function HideIfSuppressed(self)
  if GetTime() < suppressUntil then
    if not pcall(HideUIPanel, self) then self:Hide() end
  end
end

local function HookWhoWindows()
  for _, name in ipairs({ "FriendsFrame", "WhoFrame" }) do
    local f = _G[name]
    if f and not f.azmWhoHooked then
      f.azmWhoHooked = true
      f:HookScript("OnShow", HideIfSuppressed)
    end
  end
end

-- mientras dura nuestra búsqueda, las ventanas del juego no reciben el resultado
local function MuteGameWho()
  wipe(muted)
  if not GetFramesRegisteredForEvent then return end
  for _, f in ipairs({ GetFramesRegisteredForEvent("WHO_LIST_UPDATE") }) do
    if f ~= ev and pcall(f.UnregisterEvent, f, "WHO_LIST_UPDATE") then muted[#muted + 1] = f end
  end
end

local function UnmuteGameWho()
  for _, f in ipairs(muted) do pcall(f.RegisterEvent, f, "WHO_LIST_UPDATE") end
  wipe(muted)
end

------------------------------------------------------------
-- Búsqueda
------------------------------------------------------------
local function Query()
  local parts = {}
  if who.class then parts[#parts + 1] = 'c-"' .. who.class .. '"' end
  if who.zone then parts[#parts + 1] = 'z-"' .. who.zone .. '"' end
  if who.name and who.name ~= "" then parts[#parts + 1] = 'n-"' .. who.name .. '"' end
  return table.concat(parts, " ")
end

function M:WhoSearch()
  if not (C_FriendList and C_FriendList.SendWho) then return M:Toast(L["La búsqueda no está disponible"]) end
  who.results = {}
  who.searching = true
  who.wasFriendsShown = FriendsFrame and FriendsFrame:IsShown()
  who.sentAt = GetTime()
  HookWhoWindows()
  if not who.wasFriendsShown then
    suppressUntil = GetTime() + 10
    MuteGameWho()
  end
  if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end
  local q = Query()
  local origin = (Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social) or 2
  if not pcall(C_FriendList.SendWho, q, origin) then pcall(C_FriendList.SendWho, q) end
  C_Timer.After(8, function()
    if who.searching and who.sentAt and GetTime() - who.sentAt >= 7.5 then
      who.searching = false
      UnmuteGameWho()
      suppressUntil = GetTime() + 1
      if M.OnWhoChanged then M:OnWhoChanged(L["Sin respuesta del servidor. Espera unos segundos y vuelve a buscar."]) end
    end
  end)
  if M.OnWhoChanged then M:OnWhoChanged() end
end

ev:RegisterEvent("WHO_LIST_UPDATE")
ev:SetScript("OnEvent", function()
  if not who.searching then return end
  who.searching = false
  local list = {}
  for i = 1, (C_FriendList.GetNumWhoResults() or 0) do
    local info = C_FriendList.GetWhoInfo(i)
    if info and info.fullName and not M.IsSecret(info.fullName) then list[#list + 1] = info end
  end
  table.sort(list, function(a, b) return (a.level or 0) > (b.level or 0) end)
  who.results = list
  -- devolvemos el evento a las ventanas del juego; si alguna se intenta abrir justo ahora, se cierra
  UnmuteGameWho()
  suppressUntil = GetTime() + 1.5
  if not who.wasFriendsShown then
    for _, name in ipairs({ "FriendsFrame", "WhoFrame" }) do
      local f = _G[name]
      if f and f:IsShown() then HideIfSuppressed(f) end
    end
  end
  if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, false) end
  if M.OnWhoChanged then M:OnWhoChanged() end
end)

------------------------------------------------------------
-- Pantallas
------------------------------------------------------------
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local function BuildWho()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("who", true)
  H.Header(scr, "Who?", "home")

  local y = -H.HEADER - 8
  local l1 = H.Text(scr, 11, 0.6, 0.85, 0.75)
  l1:SetPoint("TOPLEFT", 10, y)
  l1:SetText("CLASE")

  -- clases
  scr.classBtns = {}
  local CS, COLS = 36, 6
  local CG = (SW - 20 - COLS * CS) / (COLS - 1)
  local classes = Classes()
  local entries = { { name = nil, file = nil } }
  for _, c in ipairs(classes) do entries[#entries + 1] = c end
  for i, c in ipairs(entries) do
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    local b = CreateFrame("Button", nil, scr)
    b:SetSize(CS, CS)
    b:SetPoint("TOPLEFT", 10 + col * (CS + CG), y - 16 - row * (CS + 6))
    b.sel = H.Tex(b, "BACKGROUND", 0, 0.8, 0.6, 1)
    b.sel:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    if c.file then
      local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c.file]
      if tc then
        b.icon:SetTexture(CLASS_TEX)
        b.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
      elseif not pcall(b.icon.SetAtlas, b.icon, "classicon-" .. c.file:lower()) then
        b.icon:SetColorTexture(0.3, 0.3, 0.35, 1)
      end
    else
      b.icon:SetColorTexture(0.18, 0.18, 0.22, 1)
      local t = H.Text(b, 10, 1, 1, 1, "CENTER")
      t:SetPoint("CENTER")
      t:SetText(L["Todas"])
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(c.name or L["Todas las clases"])
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function() who.class = c.name; scr:Refresh() end)
    b.className = c.name
    scr.classBtns[#scr.classBtns + 1] = b
  end
  local rows = math.ceil(#entries / COLS)
  y = y - 16 - rows * (CS + 6) - 6

  local l2 = H.Text(scr, 11, 0.6, 0.85, 0.75)
  l2:SetPoint("TOPLEFT", 10, y)
  l2:SetText("ZONA")
  y = y - 16

  -- continentes: izquierda y derecha
  scr.contBtns = {}
  local conts = Continents()
  local BW = (SW - 24) / 2
  for i, c in ipairs(conts) do
    local b = H.Button(scr, BW, 28, (i == 1 and "< " or "") .. c.name .. (i == 2 and " >" or ""), 0.2, 0.2, 0.24, 11)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * (BW + 8), y)
    b:SetScript("OnClick", function() who.cont = i; who.zone = nil; scr:Refresh() end)
    scr.contBtns[i] = b
  end
  scr.conts = conts
  y = y - 34

  -- zonas del continente elegido
  local listTop = y
  local sf = CreateFrame("ScrollFrame", nil, scr)
  sf:SetPoint("TOPLEFT", 8, listTop)
  sf:SetPoint("BOTTOMRIGHT", -8, 86)
  local bg = H.Tex(sf, "BACKGROUND", 0.1, 0.1, 0.12, 1)
  bg:SetAllPoints()
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(SW - 16, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 40)))
  end)
  scr.zsf, scr.zchild, scr.zrows = sf, child, {}

  -- nombre opcional
  local nb = CreateFrame("EditBox", nil, scr, "BackdropTemplate")
  nb:SetPoint("BOTTOMLEFT", 8, 52)
  nb:SetPoint("BOTTOMRIGHT", -8, 52)
  nb:SetHeight(26)
  nb:SetBackdrop({ bgFile = H.WHITE })
  nb:SetBackdropColor(0.15, 0.15, 0.18, 1)
  nb:SetFontObject(ChatFontNormal)
  nb:SetTextInsets(8, 8, 0, 0)
  nb:SetAutoFocus(false)
  nb:SetMaxLetters(24)
  local ph = H.Text(nb, 11, 0.5, 0.5, 0.55)
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText(L["Nombre (opcional)"])
  nb:SetScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == ""); who.name = self:GetText() end)
  nb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); M:WhoSearch(); UI:Show("whores") end)
  nb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  scr:SetScript("OnHide", function() nb:ClearFocus() end)

  local go = H.Button(scr, SW - 16, 34, L["Buscar"], 0.0, 0.5, 0.4, 13)
  go:SetPoint("BOTTOM", 0, 10)
  go:SetScript("OnClick", function() M:WhoSearch(); UI:Show("whores") end)
  scr.goBtn = go

  function scr:Refresh()
    for _, b in ipairs(self.classBtns) do b.sel:SetShown(b.className == who.class) end
    for i, b in ipairs(self.contBtns) do
      if i == who.cont then b.bg:SetColorTexture(0.0, 0.45, 0.36, 1) else b.bg:SetColorTexture(0.2, 0.2, 0.24, 1) end
    end
    local cont = self.conts[who.cont]
    local zones = cont and Zones(cont.id) or {}
    local items = { false }
    for _, z in ipairs(zones) do items[#items + 1] = z end
    local RH = 24
    for i, z in ipairs(items) do
      local r = self.zrows[i]
      if not r then
        r = CreateFrame("Button", nil, self.zchild)
        r:SetSize(SW - 16, RH)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
        r.sel = H.Tex(r, "BACKGROUND", 0.0, 0.45, 0.36, 1)
        r.sel:SetAllPoints()
        r.text = H.Text(r, 11, 1, 1, 1)
        r.text:SetPoint("LEFT", 10, 0)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        self.zrows[i] = r
      end
      r.text:SetText(z or L["|cffaaaaaaCualquier zona|r"])
      r.sel:SetShown((z or nil) == who.zone)
      r:SetScript("OnClick", function() who.zone = z or nil; self:Refresh() end)
      r:Show()
    end
    for i = #items + 1, #self.zrows do self.zrows[i]:Hide() end
    self.zchild:SetHeight(#items * RH)
    local what = (who.class or L["Cualquier clase"]) .. " · " .. (who.zone or L["cualquier zona"])
    self.goBtn.text:SetText(L["Buscar: "] .. what)
  end
end

local function BuildResults()
  local H = UI.H
  local scr = H.NewScreen("whores", true)
  local h = H.Header(scr, L["Resultados"], "who")
  local again = H.Button(h, 70, 26, L["Repetir"], 0.0, 0.45, 0.36, 10)
  again:SetPoint("RIGHT", -8, 0)
  again:SetScript("OnClick", function() M:WhoSearch() end)
  H.Scroll(scr)
  scr.empty = H.EmptyText(scr, "")

  function scr:Refresh(msg)
    local list = who.results or {}
    if who.searching then
      self.header.title:SetText(L["Buscando..."])
    else
      self.header.title:SetText(#list .. L[" encontrados"])
    end
    for i, info in ipairs(list) do
      local r = H.Row(self, i)
      local name = M.Short(info.fullName) or info.fullName
      r.avatar:Set(name)
      local cc = info.filename and RAID_CLASS_COLORS and RAID_CLASS_COLORS[info.filename]
      if cc then r.avatar.bg:SetVertexColor(cc.r, cc.g, cc.b) end
      r.title:SetText(cc and ("|c" .. (cc.colorStr or "ffffffff") .. name .. "|r") or name)
      local sub = L["Nv "] .. (info.level or "?") .. " " .. (info.classStr or "")
      if info.area and info.area ~= "" then sub = sub .. " · " .. info.area end
      if info.fullGuildName and info.fullGuildName ~= "" then sub = sub .. " · <" .. info.fullGuildName .. ">" end
      r.sub:SetText(sub)
      r.title:SetPoint("RIGHT", -118, 0)
      r.sub:SetPoint("RIGHT", -118, 0)
      local isMe = M:IsMe(name)
      r.action:SetShown(not isMe)
      r.action2:SetShown(not isMe)
      r.action.text:SetText(L["Escribir"])
      r.action:SetScript("OnClick", function()
        M:GetChat(name, name)
        UI:Show("chat", name)
      end)
      r.action2:SetScript("OnClick", function() M:InviteToGroup(name) end)
      r:SetScript("OnClick", function()
        if isMe then return end
        M:GetChat(name, name)
        UI:Show("chat", name)
      end)
    end
    H.HideRows(self, #list + 1)
    self.scroll.child:SetHeight(#list * H.ROW_H + 4)
    if who.searching then
      self.empty:SetText(L["Buscando jugadores..."])
    else
      self.empty:SetText(msg or L["No hay nadie conectado que coincida.\n\nPrueba con otra zona o con cualquier clase."])
    end
    self.empty:SetShown(#list == 0)
  end
end

function M:OnWhoChanged(msg)
  if UI.phone and UI.phone:IsShown() and UI.current == "whores" then UI.screens.whores:Refresh(msg) end
end

table.insert(UI.extra, function()
  BuildWho()
  BuildResults()
end)
