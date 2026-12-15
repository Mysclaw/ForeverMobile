-- Forever Mobile - WoWBank: tu banco, el de banda y el de hermandad, protegidos con PIN
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "WoWBank", "Interface\\Icons\\Achievement_GuildPerk_MobileBanking", "bank" })

------------------------------------------------------------
-- Datos guardados
------------------------------------------------------------
local function BDB()
  M.db.bank = M.db.bank or {}
  local b = M.db.bank
  b.chars = b.chars or {}     -- [personaje] = { t, money, items }
  b.guilds = b.guilds or {}   -- [hermandad] = { t, money, tabs = { { name, icon, items } } }
  return b
end

local function CharKey()
  return UnitName("player") or "?"
end

------------------------------------------------------------
-- PIN (ojo: es para que nadie cotillee tu móvil, no es seguridad de verdad)
------------------------------------------------------------
local function HashPin(pin)
  local h = 5381
  local salt = "AzerothMovil:" .. CharKey()  -- se mantiene para que el PIN guardado siga valiendo
  local s = salt .. pin .. salt
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return string.format("%x", h)
end

function M:BankHasPin() return BDB().pin ~= nil end
function M:BankSetPin(pin) BDB().pin = HashPin(pin) end
function M:BankCheckPin(pin) return BDB().pin == HashPin(pin) end

------------------------------------------------------------
-- Leer el banco (WoW solo deja leerlo con el banco abierto)
------------------------------------------------------------
local function BankBags(account)
  local list, seen = {}, {}
  if Enum and Enum.BagIndex then
    for k, v in pairs(Enum.BagIndex) do
      local lk = type(k) == "string" and k:lower() or ""
      if type(v) == "number" and lk:find("bank") then
        local isAcc = lk:find("account") ~= nil
        if isAcc == account and not seen[v] then seen[v] = true; list[#list + 1] = v end
      end
    end
  end
  if not account and #list == 0 then
    for _, v in ipairs({ -1, -3, 5, 6, 7, 8, 9, 10, 11, 12 }) do list[#list + 1] = v end
  end
  table.sort(list)
  return list
end

local function ReadBags(bags)
  local items, byLink, slots = {}, {}, 0
  for _, bag in ipairs(bags) do
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    n = ok and n or 0
    slots = slots + n
    for slot = 1, n do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.hyperlink and not M.IsSecret(info.hyperlink) then
        local it = byLink[info.hyperlink]
        if it then
          it.count = it.count + (info.stackCount or 1)
        else
          it = { link = info.hyperlink, icon = info.iconFileID, count = info.stackCount or 1, q = info.quality }
          byLink[info.hyperlink] = it
          items[#items + 1] = it
        end
      end
    end
  end
  return items, slots
end

local function SnapshotBank()
  local items, slots = ReadBags(BankBags(false))
  if slots > 0 then
    BDB().chars[CharKey()] = { t = time(), money = GetMoney(), items = items }
  end
  local wItems, wSlots = ReadBags(BankBags(true))
  if wSlots > 0 then
    BDB().warband = { t = time(), items = wItems }
  end
  if M.OnBankChanged then M:OnBankChanged() end
end

local function SnapshotGuild()
  local guild = GetGuildInfo("player")
  if not guild or not GetNumGuildBankTabs then return end
  local tabs = {}
  for tab = 1, (GetNumGuildBankTabs() or 0) do
    local name, icon, viewable = GetGuildBankTabInfo(tab)
    local items, byLink = {}, {}
    if viewable then
      for slot = 1, (MAX_GUILDBANK_SLOTS_PER_TAB or 98) do
        local link = GetGuildBankItemLink(tab, slot)
        if link and not M.IsSecret(link) then
          local tex, count = GetGuildBankItemInfo(tab, slot)
          local it = byLink[link]
          if it then
            it.count = it.count + (count or 1)
          else
            it = { link = link, icon = tex, count = count or 1 }
            byLink[link] = it
            items[#items + 1] = it
          end
        end
      end
    end
    tabs[#tabs + 1] = { name = name or (L["Pestaña "] .. tab), icon = icon, items = items, locked = not viewable }
  end
  BDB().guilds[guild] = { t = time(), money = GetGuildBankMoney and GetGuildBankMoney() or 0, tabs = tabs }
  if M.OnBankChanged then M:OnBankChanged() end
end

local pending = {}
local function Later(key, delay, fn)
  if pending[key] then return end
  pending[key] = true
  C_Timer.After(delay, function() pending[key] = nil; fn() end)
end

local bankOpen, guildOpen = false, false
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
  if not M.db then return end
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
    Later("bank", 0.6, SnapshotBank)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
  elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BAG_UPDATE_DELAYED" or event == "PLAYERREAGENTBANKSLOTS_CHANGED" then
    if bankOpen then Later("bank", 0.6, SnapshotBank) end
  elseif event == "GUILDBANKFRAME_OPENED" then
    guildOpen = true
    for tab = 1, (GetNumGuildBankTabs and GetNumGuildBankTabs() or 0) do
      C_Timer.After(tab * 0.3, function() if guildOpen then QueryGuildBankTab(tab) end end)
    end
    Later("guild", 3, SnapshotGuild)
  elseif event == "GUILDBANKFRAME_CLOSED" then
    guildOpen = false
  elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
    if guildOpen then Later("guild", 1, SnapshotGuild) end
  end
end)
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED",
  "BAG_UPDATE_DELAYED", "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

------------------------------------------------------------
-- Pantalla
------------------------------------------------------------
local function Ago(t)
  if not t then return "nunca" end
  local d = time() - t
  if d < 120 then return L["hace un momento"] end
  if d < 3600 then return L["hace %d min"]:format(math.floor(d / 60)) end
  if d < 86400 then return L["hace %d h"]:format(math.floor(d / 3600)) end
  return date(L["el %d/%m a las %H:%M"], t)
end

local function BuildBank()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("bank", true)
  local h = H.Header(scr, "WoWBank", "home")
  scr.unlocked = false

  ---------------- PIN ----------------
  local pinF = CreateFrame("Frame", nil, scr)
  pinF:SetPoint("TOPLEFT", 0, -H.HEADER)
  pinF:SetPoint("BOTTOMRIGHT")
  scr.pinF = pinF
  local logo = pinF:CreateTexture(nil, "ARTWORK")
  logo:SetSize(52, 52)
  logo:SetPoint("TOP", 0, -18)
  logo:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
  logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  scr.pinTitle = H.Text(pinF, 14, 1, 1, 1, "CENTER")
  scr.pinTitle:SetPoint("TOP", logo, "BOTTOM", 0, -10)
  scr.pinDots = H.Text(pinF, 26, 1, 0.85, 0.3, "CENTER")
  scr.pinDots:SetPoint("TOP", scr.pinTitle, "BOTTOM", 0, -10)
  scr.pinMsg = H.Text(pinF, 10, 1, 0.5, 0.5, "CENTER")
  scr.pinMsg:SetPoint("TOP", scr.pinDots, "BOTTOM", 0, -4)
  scr.pinMsg:SetWidth(SW - 40)
  scr.entry = ""

  local function ShowDots()
    scr.pinDots:SetText(scr.entry == "" and " " or string.rep("* ", #scr.entry))
  end

  local function Submit()
    local pin = scr.entry
    if #pin < 4 then scr.pinMsg:SetText(L["Mínimo 4 dígitos"]); return end
    if not M:BankHasPin() or scr.changing then
      if not scr.first then
        scr.first = pin
        scr.entry = ""
        scr.pinTitle:SetText(L["Repite el PIN"])
        scr.pinMsg:SetText("")
        ShowDots()
        return
      end
      if scr.first ~= pin then
        scr.first, scr.entry = nil, ""
        scr.pinTitle:SetText(scr.changing and L["Nuevo PIN"] or L["Crea tu PIN"])
        scr.pinMsg:SetText(L["No coinciden. Vuelve a empezar."])
        ShowDots()
        return
      end
      M:BankSetPin(pin)
      scr.first, scr.changing = nil, nil
      scr.unlocked = true
      M:Toast(L["PIN guardado"])
    elseif M:BankCheckPin(pin) then
      scr.unlocked = true
    else
      scr.entry = ""
      scr.pinMsg:SetText(L["PIN incorrecto"])
      ShowDots()
      return
    end
    scr.entry = ""
    scr:Refresh()
  end

  local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "<", "0", "OK" }
  local KW, KH, GAP = 64, 44, 10
  local x0 = (SW - (3 * KW + 2 * GAP)) / 2
  for i, k in ipairs(keys) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local r, g, b = 0.2, 0.2, 0.24
    if k == "OK" then r, g, b = 0.0, 0.5, 0.4 elseif k == "<" then r, g, b = 0.35, 0.2, 0.2 end
    local btn = H.Button(pinF, KW, KH, k == "<" and L["Borrar"] or k, r, g, b, k:match("%d") and 18 or 12)
    btn:SetPoint("TOPLEFT", x0 + col * (KW + GAP), -176 - row * (KH + GAP))
    btn:SetScript("OnClick", function()
      scr.pinMsg:SetText("")
      if k == "<" then
        scr.entry = scr.entry:sub(1, -2)
      elseif k == "OK" then
        return Submit()
      elseif #scr.entry < 8 then
        scr.entry = scr.entry .. k
      end
      ShowDots()
    end)
  end
  local note = H.Text(pinF, 9, 0.55, 0.57, 0.6, "CENTER")
  note:SetWidth(SW - 30)
  note:SetPoint("BOTTOM", 0, 10)
  note:SetText(L["El PIN evita que alguien mire tu banco desde tu móvil. ¿Lo olvidaste? Escribe /movil borrarpin."])

  ---------------- Contenido ----------------
  local content = CreateFrame("Frame", nil, scr)
  content:SetPoint("TOPLEFT", 0, -H.HEADER)
  content:SetPoint("BOTTOMRIGHT")
  scr.content = content

  local lock = H.Button(h, 58, 26, L["Bloquear"], 0.25, 0.25, 0.3, 10)
  lock:SetPoint("RIGHT", -6, 0)
  lock:SetScript("OnClick", function() scr.unlocked = false; scr:Refresh() end)
  scr.lockBtn = lock
  local chg = H.Button(h, 66, 26, L["Cambiar PIN"], 0.25, 0.25, 0.3, 9)
  chg:SetPoint("RIGHT", lock, "LEFT", -3, 0)
  chg:SetScript("OnClick", function()
    scr.changing, scr.first, scr.entry = true, nil, ""
    scr.unlocked = false
    scr:Refresh()
  end)
  scr.chgBtn = chg

  scr.tab = "personal"
  scr.tabBtns = {}
  local tabs = { { "personal", L["Personal"] }, { "warband", L["Banda"] }, { "guild", L["Hermandad"] } }
  local TW = (SW - 16 - 2 * 4) / 3
  for i, t in ipairs(tabs) do
    local b = H.Button(content, TW, 26, t[2], 0.2, 0.2, 0.24, 11)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * (TW + 4), -6)
    b:SetScript("OnClick", function() scr.tab = t[1]; scr.gtab = 1; scr:Refresh() end)
    b.key = t[1]
    scr.tabBtns[i] = b
  end

  local search = CreateFrame("EditBox", nil, content, "BackdropTemplate")
  search:SetPoint("TOPLEFT", 8, -38)
  search:SetPoint("TOPRIGHT", -8, -38)
  search:SetHeight(24)
  search:SetBackdrop({ bgFile = H.WHITE })
  search:SetBackdropColor(0.15, 0.15, 0.18, 1)
  search:SetFontObject(ChatFontNormal)
  search:SetTextInsets(8, 8, 0, 0)
  search:SetAutoFocus(false)
  local ph = H.Text(search, 11, 0.5, 0.5, 0.55)
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText(L["Buscar objeto..."])
  search:SetScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == ""); scr:Fill() end)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  scr.search = search

  scr.info = H.Text(content, 10, 0.7, 0.72, 0.76)
  scr.info:SetPoint("TOPLEFT", 10, -68)
  scr.info:SetPoint("RIGHT", -10, 0)
  scr.info:SetWordWrap(false)

  -- pestañas del banco de hermandad
  scr.gtabBar = CreateFrame("Frame", nil, content)
  scr.gtabBar:SetPoint("TOPLEFT", 8, -84)
  scr.gtabBar:SetSize(SW - 16, 30)
  scr.gtabBtns = {}

  local sf = CreateFrame("ScrollFrame", nil, content)
  sf:SetPoint("TOPLEFT", 0, -118)
  sf:SetPoint("BOTTOMRIGHT", 0, 4)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(SW, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d)
    local v = math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 45))
    self:SetVerticalScroll(v)
  end)
  scr.sf, scr.child = sf, child
  scr.empty = H.Text(content, 12, 0.65, 0.67, 0.7, "CENTER")
  scr.empty:SetWidth(SW - 40)
  scr.empty:SetPoint("CENTER", 0, -20)

  scr.cells = {}
  local COLS, CS = 6, 40
  local CG = (SW - COLS * CS) / (COLS + 1)
  local function Cell(i)
    local c = scr.cells[i]
    if not c then
      c = CreateFrame("Button", nil, child)
      c:SetSize(CS, CS)
      c.border = H.Tex(c, "BACKGROUND", 0.3, 0.3, 0.3, 1)
      c.border:SetAllPoints()
      c.icon = c:CreateTexture(nil, "ARTWORK")
      c.icon:SetPoint("TOPLEFT", 2, -2)
      c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
      c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      c.count = H.Text(c, 11, 1, 1, 1, "RIGHT", "OUTLINE")
      c.count:SetPoint("BOTTOMRIGHT", -2, 2)
      local hl = c:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints()
      hl:SetColorTexture(1, 1, 1, 0.2)
      c:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) then GameTooltip:Show() end
      end)
      c:SetScript("OnLeave", function() GameTooltip:Hide() end)
      c:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick("CHATLINK") then
          if ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end
        end
      end)
      scr.cells[i] = c
    end
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", CG + col * (CS + CG), -4 - row * (CS + CG))
    c:Show()
    return c
  end

  function scr:Fill()
    local q = (self.search:GetText() or ""):lower()
    local n = 0
    for _, it in ipairs(self.items or {}) do
      local name = (it.link:match("%[(.-)%]") or ""):lower()
      if q == "" or name:find(q, 1, true) then
        n = n + 1
        local c = Cell(n)
        c.link = it.link
        c.icon:SetTexture(it.icon or 134400)
        c.count:SetText((it.count or 1) > 1 and it.count or "")
        local r, g, b = 0.3, 0.3, 0.3
        local q2 = it.q or (C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(it.link))
        if q2 and C_Item and C_Item.GetItemQualityColor then
          local ok, cr, cg, cb = pcall(C_Item.GetItemQualityColor, q2)
          if ok and cr then r, g, b = cr, cg, cb end
        end
        c.border:SetColorTexture(r, g, b, 1)
      end
    end
    for i = n + 1, #self.cells do self.cells[i]:Hide() end
    self.child:SetHeight(math.ceil(n / COLS) * (CS + CG) + 10)
    if n == 0 and (self.items and #self.items > 0) then
      self.empty:SetText(L["No hay nada con ese nombre."])
      self.empty:Show()
    end
  end

  function scr:Refresh()
    local hasPin = M:BankHasPin()
    local showPin = (not self.unlocked) or not hasPin
    self.pinF:SetShown(showPin)
    self.content:SetShown(not showPin)
    self.lockBtn:SetShown(not showPin)
    self.chgBtn:SetShown(not showPin)
    if showPin then
      if not hasPin or self.changing then
        self.pinTitle:SetText(self.first and L["Repite el PIN"] or (self.changing and L["Nuevo PIN"] or L["Crea tu PIN (4 a 8 dígitos)"]))
      else
        self.pinTitle:SetText(L["Introduce tu PIN"])
      end
      self.pinDots:SetText(self.entry == "" and " " or string.rep("* ", #self.entry))
      return
    end

    local b = BDB()
    for _, tb in ipairs(self.tabBtns) do
      if tb.key == self.tab then tb.bg:SetColorTexture(0.0, 0.45, 0.36, 1) else tb.bg:SetColorTexture(0.2, 0.2, 0.24, 1) end
    end
    self.empty:Hide()
    for _, gb in ipairs(self.gtabBtns) do gb:Hide() end
    self.gtabBar:Hide()
    self.sf:SetPoint("TOPLEFT", 0, -86)
    self.items = {}

    if self.tab == "personal" then
      local d = b.chars[CharKey()]
      if d then
        self.items = d.items
        self.info:SetText(#d.items .. L[" objetos · visto "] .. Ago(d.t))
      else
        self.info:SetText("")
        self.empty:SetText(L["Todavía no he visto tu banco.\n\nVe a un banquero y abre el banco una vez: WoWBank lo guarda para que puedas mirarlo desde el móvil en cualquier sitio."])
        self.empty:Show()
      end
    elseif self.tab == "warband" then
      local d = b.warband
      if d then
        self.items = d.items
        self.info:SetText(#d.items .. L[" objetos · visto "] .. Ago(d.t))
      else
        self.info:SetText("")
        self.empty:SetText(L["No hay banco de banda guardado.\n\nSi tu versión del juego lo tiene, ábrelo una vez en un banquero."])
        self.empty:Show()
      end
    else
      local guild = GetGuildInfo("player")
      local d = guild and b.guilds[guild]
      if not guild then
        self.info:SetText("")
        self.empty:SetText(L["No estás en ninguna hermandad."])
        self.empty:Show()
      elseif not d then
        self.info:SetText(guild)
        self.empty:SetText(L["Todavía no he visto el banco de %s.\n\nÁbrelo una vez en un banquero de hermandad y pasa por sus pestañas."]:format(guild))
        self.empty:Show()
      else
        self.gtab = math.min(self.gtab or 1, math.max(1, #d.tabs))
        local money = (d.money and GetMoneyString) and GetMoneyString(d.money, true) or ""
        self.info:SetText(guild .. " · " .. money .. L[" · visto "] .. Ago(d.t))
        self.gtabBar:Show()
        self.sf:SetPoint("TOPLEFT", 0, -118)
        for i, t in ipairs(d.tabs) do
          local gb = self.gtabBtns[i]
          if not gb then
            gb = CreateFrame("Button", nil, self.gtabBar)
            gb:SetSize(28, 28)
            gb.sel = H.Tex(gb, "BACKGROUND", 0, 0.75, 0.55, 1)
            gb.sel:SetAllPoints()
            gb.icon = gb:CreateTexture(nil, "ARTWORK")
            gb.icon:SetPoint("TOPLEFT", 2, -2)
            gb.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            gb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            self.gtabBtns[i] = gb
          end
          gb:SetPoint("TOPLEFT", (i - 1) * 32, 0)
          gb.icon:SetTexture(t.icon or 134400)
          gb.icon:SetDesaturated(t.locked and true or false)
          gb.sel:SetShown(i == self.gtab)
          gb:SetScript("OnClick", function() self.gtab = i; self:Refresh() end)
          gb:SetScript("OnEnter", function(btn)
            GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(t.name)
            if t.locked then GameTooltip:AddLine(L["No tienes permiso para ver esta pestaña"], 1, 0.4, 0.4) end
            GameTooltip:Show()
          end)
          gb:Show()
        end
        local t = d.tabs[self.gtab]
        self.items = t and t.items or {}
        if t and #self.items == 0 then
          self.empty:SetText(t.locked and L["No tienes permiso para ver esta pestaña."] or L["Esta pestaña está vacía."])
          self.empty:Show()
        end
      end
    end
    self:Fill()
  end

  function scr:OnOpen()
    self.search:SetText("")
    self.sf:SetVerticalScroll(0)
  end
  -- al salir de la app (o cerrar el móvil) se vuelve a bloquear
  scr:SetScript("OnHide", function(self)
    self.unlocked = false
    self.entry, self.first, self.changing = "", nil, nil
    self.search:ClearFocus()
  end)
end

function M:OnBankChanged()
  if UI.phone and UI.phone:IsShown() and UI.current == "bank" then UI.screens.bank:Refresh() end
end

function M:BankResetPin()
  BDB().pin = nil
  M:Print(L["PIN de WoWBank borrado. La próxima vez que abras la app te pedirá uno nuevo."])
end

table.insert(UI.extra, BuildBank)
