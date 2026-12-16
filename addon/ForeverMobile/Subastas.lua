-- Forever Mobile - WoWapop: últimos precios vistos en la casa de subastas, valor de tu bolsa y buscador
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "WoWapop", "Interface\\Icons\\INV_Misc_Bag_10", "ah", "subastas" })

------------------------------------------------------------
-- Datos (una tabla de precios por facción)
------------------------------------------------------------
local function ADB()
  M.db.ah = M.db.ah or {}
  local f = UnitFactionGroup("player") or "Neutral"
  M.db.ah[f] = M.db.ah[f] or { prices = {} }
  return M.db.ah[f]
end

-- p = precio unitario más barato (en cobre), t = cuándo se vio, n = nombre, q = calidad, c = unidades a la venta
local function Record(itemID, unit, name, quality, qty, when)
  if not itemID or not unit or unit <= 0 then return end
  local prices = ADB().prices
  local e = prices[itemID]
  if not e then e = {}; prices[itemID] = e end
  e.p = math.floor(unit)
  e.t = when or time()
  if name and name ~= "" then e.n = name end
  if quality then e.q = quality end
  if qty then e.c = qty end
end

function M:AHPrice(itemID)
  local e = itemID and ADB().prices[itemID]
  if e then return e.p, e.t end
  return nil
end

local function ItemIDFromLink(link)
  return link and tonumber(link:match("item:(%d+)"))
end

------------------------------------------------------------
-- Escaneo completo (WoW lo permite cada 15 minutos) y lo que vas viendo al navegar
------------------------------------------------------------
local scan = { state = "idle" }
M.ahScan = scan
local ahOpen = false

local function Changed()
  if M.OnAHChanged then M:OnAHChanged() end
end

local reader = CreateFrame("Frame")
reader:Hide()
reader:SetScript("OnUpdate", function(self)
  local CA = C_AuctionHouse
  local last = math.min(scan.i + 600, scan.n)
  for i = scan.i, last - 1 do
    local name, _, count, quality, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = CA.GetReplicateItemInfo(i)
    if itemID and buyout and buyout > 0 and count and count > 0 then
      local unit = buyout / count
      local e = scan.tmp[itemID]
      if not e then
        scan.tmp[itemID] = { p = unit, n = name, q = quality, c = count }
      else
        if unit < e.p then e.p = unit end
        e.c = e.c + count
        if not e.n and name then e.n = name end
      end
    end
  end
  scan.i = last
  scan.pct = scan.n > 0 and math.floor(scan.i * 100 / scan.n) or 100
  if scan.i >= scan.n then
    self:Hide()
    local now, k = time(), 0
    for id, e in pairs(scan.tmp) do
      Record(id, e.p, e.n, e.q, e.c, now)
      k = k + 1
    end
    scan.tmp = nil
    scan.state = "idle"
    ADB().lastFull = now
    ADB().lastFullCount = k
    M:Toast(L["Subasta escaneada: "] .. k .. L[" objetos con precio"])
  end
  Changed()
end)

function M:AHFullScan()
  local CA = C_AuctionHouse
  if not (CA and CA.ReplicateItems) then return M:Toast(L["Esta versión del juego no permite escanear la subasta"]) end
  if not ahOpen then return M:Toast(L["Abre la casa de subastas para escanear"]) end
  if scan.state ~= "idle" then return end
  scan.state = "waiting"
  scan.sentAt = GetTime()
  pcall(CA.ReplicateItems)
  C_Timer.After(12, function()
    if scan.state == "waiting" and GetTime() - scan.sentAt >= 11.5 then
      scan.state = "idle"
      M:Toast(L["La subasta no deja escanear todo ahora (solo cada 15 minutos). Lo que mires al navegar se guarda igual."])
      Changed()
    end
  end)
  Changed()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, a)
  if not M.db then return end
  local CA = C_AuctionHouse
  if event == "AUCTION_HOUSE_SHOW" then
    ahOpen = true
    local last = ADB().lastFull
    if M.db.ahAutoScan ~= false and (not last or time() - last > 15 * 60) then
      C_Timer.After(1.5, function() if ahOpen then M:AHFullScan() end end)
    end
    Changed()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ahOpen = false
    Changed()
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    if scan.state == "waiting" then
      scan.state = "reading"
      scan.i, scan.n, scan.tmp, scan.pct = 0, CA.GetNumReplicateItems() or 0, {}, 0
      reader:Show()
    end
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
    local ok, list = pcall(CA.GetBrowseResults)
    if ok and type(list) == "table" then
      for _, r in ipairs(list) do
        if r.itemKey and r.minPrice and r.minPrice > 0 then Record(r.itemKey.itemID, r.minPrice, nil, nil, r.totalQuantity) end
      end
      Changed()
    end
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    local ok, r = pcall(CA.GetCommoditySearchResultInfo, a, 1)
    if ok and r and r.unitPrice then Record(a, r.unitPrice) ; Changed() end
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    -- el primer resultado depende de cómo esté ordenada la lista: miramos todos y nos quedamos con el más barato
    if not (a and a.itemID) then return end
    local okN, n = pcall(CA.GetNumItemSearchResults, a)
    local best
    for i = 1, (okN and n or 1) do
      local ok, r = pcall(CA.GetItemSearchResultInfo, a, i)
      if ok and r and r.buyoutAmount and r.buyoutAmount > 0 then
        local unit = r.buyoutAmount / math.max(1, r.quantity or 1)
        if not best or unit < best then best = unit end
      end
    end
    if best then Record(a.itemID, best); Changed() end
  end
end)
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
  "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

------------------------------------------------------------
-- Precio en los tooltips de los objetos
------------------------------------------------------------
local function Ago(t)
  if not t then return "" end
  local d = time() - t
  if d < 3600 then return L["hace %d min"]:format(math.max(1, math.floor(d / 60))) end
  if d < 86400 then return L["hace %d h"]:format(math.floor(d / 3600)) end
  return L["hace %d d"]:format(math.floor(d / 86400))
end
M.AHAgo = Ago

local function Money(c)
  if not c then return "?" end
  if GetMoneyString then return GetMoneyString(c, true) end
  return tostring(c)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if not M.db or M.db.ahTooltip == false then return end
    local id = data and data.id
    if not id or M.IsSecret(id) then return end
    local p, t = M:AHPrice(id)
    if p then tooltip:AddDoubleLine(L["|cff40e0a0WoWapop|r más barato ("] .. Ago(t) .. ")", Money(p), 1, 1, 1, 1, 1, 1) end
  end)
end

------------------------------------------------------------
-- Pantalla
------------------------------------------------------------
local function BagItems()
  local byID, list = {}, {}
  for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.hyperlink and not info.isBound and not M.IsSecret(info.hyperlink) then
        local id = info.itemID or ItemIDFromLink(info.hyperlink)
        if id then
          local it = byID[id]
          if it then
            it.count = it.count + (info.stackCount or 1)
          else
            it = { id = id, link = info.hyperlink, icon = info.iconFileID, count = info.stackCount or 1 }
            byID[id] = it
            list[#list + 1] = it
          end
        end
      end
    end
  end
  for _, it in ipairs(list) do
    it.price, it.t = M:AHPrice(it.id)
    it.total = it.price and it.price * it.count or 0
  end
  table.sort(list, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  return list
end

local function SearchItems(q)
  local out = {}
  if not q or #q < 2 then return out end
  q = q:lower()
  for id, e in pairs(ADB().prices) do
    local name = e.n
    if not name and C_Item and C_Item.GetItemNameByID then
      name = C_Item.GetItemNameByID(id)
      if name then e.n = name elseif C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    end
    if name and name:lower():find(q, 1, true) then
      out[#out + 1] = { id = id, name = name, price = e.p, t = e.t, q = e.q, qty = e.c }
      if #out >= 150 then break end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function BuildAH()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("ah", true)
  local h = H.Header(scr, "WoWapop", "home")
  scr.scanBtn = H.Button(h, 70, 26, L["Escanear"], 0.0, 0.45, 0.36, 10)
  scr.scanBtn:SetPoint("RIGHT", -8, 0)
  scr.scanBtn:SetScript("OnClick", function() M:AHFullScan() end)

  scr.tab = "bag"
  local TW = (SW - 20) / 2
  scr.tabBag = H.Button(scr, TW, 26, L["Mi bolsa"], 0.2, 0.2, 0.24, 11)
  scr.tabBag:SetPoint("TOPLEFT", 8, -H.HEADER - 6)
  scr.tabBag:SetScript("OnClick", function() scr.tab = "bag"; scr:Refresh() end)
  scr.tabFind = H.Button(scr, TW, 26, L["Buscar objeto"], 0.2, 0.2, 0.24, 11)
  scr.tabFind:SetPoint("TOPRIGHT", -8, -H.HEADER - 6)
  scr.tabFind:SetScript("OnClick", function() scr.tab = "find"; scr:Refresh(); scr.search:SetFocus() end)

  scr.status = H.Text(scr, 10, 0.7, 0.72, 0.76)
  scr.status:SetPoint("TOPLEFT", 10, -H.HEADER - 38)
  scr.status:SetPoint("RIGHT", -10, 0)
  scr.status:SetWordWrap(false)

  local search = CreateFrame("EditBox", nil, scr, "BackdropTemplate")
  search:SetPoint("TOPLEFT", 8, -H.HEADER - 54)
  search:SetPoint("TOPRIGHT", -8, -H.HEADER - 54)
  search:SetHeight(26)
  search:SetBackdrop({ bgFile = H.WHITE })
  search:SetBackdropColor(0.15, 0.15, 0.18, 1)
  search:SetFontObject(ChatFontNormal)
  search:SetTextInsets(8, 8, 0, 0)
  search:SetAutoFocus(false)
  local ph = H.Text(search, 11, 0.5, 0.5, 0.55)
  ph:SetPoint("LEFT", 8, 0)
  ph:SetText(L["Nombre del objeto (mín. 2 letras)"])
  search:SetScript("OnTextChanged", function(self)
    ph:SetShown(self:GetText() == "")
    if scr.timer then scr.timer:Cancel() end
    scr.timer = C_Timer.NewTimer(0.3, function() scr:Fill() end)
  end)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  scr.search = search
  scr:SetScript("OnHide", function() search:ClearFocus() end)

  local sf = CreateFrame("ScrollFrame", nil, scr)
  sf:SetPoint("TOPLEFT", 0, -H.HEADER - 84)
  sf:SetPoint("BOTTOMRIGHT", 0, 30)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(SW, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 46)))
  end)
  scr.sf, scr.child, scr.rows = sf, child, {}

  scr.footer = H.Text(scr, 12, 1, 0.85, 0.3, "CENTER")
  scr.footer:SetPoint("BOTTOM", 0, 9)

  scr.empty = H.Text(scr, 12, 0.65, 0.67, 0.7, "CENTER")
  scr.empty:SetWidth(SW - 40)
  scr.empty:SetPoint("CENTER", 0, -10)

  local RH = 40
  local function Row(i)
    local r = scr.rows[i]
    if not r then
      r = CreateFrame("Button", nil, child)
      r:SetSize(SW, RH)
      r:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
      local hl = r:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints()
      hl:SetColorTexture(1, 1, 1, 0.06)
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.icon:SetSize(30, 30)
      r.icon:SetPoint("LEFT", 8, 0)
      r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      r.count = H.Text(r, 10, 1, 1, 1, "RIGHT", "OUTLINE")
      r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 0, 1)
      r.name = H.Text(r, 11, 1, 1, 1)
      r.name:SetPoint("TOPLEFT", 46, -5)
      r.name:SetPoint("RIGHT", -8, 0)
      r.name:SetWordWrap(false)
      r.price = H.Text(r, 11, 1, 1, 1, "RIGHT")
      r.price:SetPoint("BOTTOMRIGHT", -8, 5)
      r.sub = H.Text(r, 9, 0.6, 0.62, 0.66)
      r.sub:SetPoint("BOTTOMLEFT", 46, 6)
      r.sub:SetPoint("RIGHT", r.price, "LEFT", -6, 0)
      r.sub:SetWordWrap(false)
      r:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) then GameTooltip:Show() end
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      r:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end
      end)
      scr.rows[i] = r
    end
    r:Show()
    return r
  end

  function scr:Fill()
    local n = 0
    self.empty:Hide()
    if self.tab == "bag" then
      local list = BagItems()
      local total, priced = 0, 0
      for _, it in ipairs(list) do
        n = n + 1
        local r = Row(n)
        r.link = it.link
        r.icon:SetTexture(it.icon or 134400)
        r.count:SetText(it.count > 1 and it.count or "")
        r.name:SetText(it.link)
        if it.price then
          total, priced = total + it.total, priced + 1
          -- precio de la subasta más barata por unidad; el total de tu montón va aparte
          r.price:SetText(Money(it.price))
          r.sub:SetText((it.count > 1 and ("x" .. it.count .. " = " .. Money(it.total) .. " · ") or "") .. Ago(it.t))
        else
          r.price:SetText(L["|cff888888sin datos|r"])
          r.sub:SetText("")
        end
      end
      self.footer:SetText(L["Tu bolsa vale: "] .. Money(total))
      self.footer:Show()
      if n == 0 then self.empty:SetText(L["No hay objetos vendibles en tus bolsas."]); self.empty:Show() end
    else
      self.footer:Hide()
      local q = self.search:GetText()
      local list = SearchItems(q)
      for _, it in ipairs(list) do
        n = n + 1
        local r = Row(n)
        local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local _, link, _, _, _, _, _, _, _, icon = GII(it.id)
        r.link = link or ("item:" .. it.id)
        r.icon:SetTexture(icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id)) or 134400)
        r.count:SetText("")
        r.name:SetText(link or it.name)
        r.price:SetText(Money(it.price))
        r.sub:SetText(Ago(it.t) .. (it.qty and (" · " .. it.qty .. L[" a la venta"]) or ""))
      end
      if n == 0 then
        if not q or #q < 2 then
          self.empty:SetText(L["Escribe el nombre de un objeto para ver el último precio visto."])
        else
          self.empty:SetText(L["No hay precio guardado para \"%s\".\n\nAbre la casa de subastas para escanearla."]:format(q))
        end
        self.empty:Show()
      end
    end
    for i = n + 1, #self.rows do self.rows[i]:Hide() end
    self.child:SetHeight(n * RH + 4)
  end

  function scr:Refresh()
    local isBag = self.tab == "bag"
    self.tabBag.bg:SetColorTexture(isBag and 0 or 0.2, isBag and 0.45 or 0.2, isBag and 0.36 or 0.24, 1)
    self.tabFind.bg:SetColorTexture(isBag and 0.2 or 0, isBag and 0.2 or 0.45, isBag and 0.24 or 0.36, 1)
    self.search:SetShown(not isBag)
    self.sf:SetPoint("TOPLEFT", 0, -H.HEADER - (isBag and 54 or 84))
    self.sf:SetPoint("BOTTOMRIGHT", 0, isBag and 30 or 4)
    local d = ADB()
    local count = 0
    for _ in pairs(d.prices) do count = count + 1 end
    if scan.state == "reading" then
      self.status:SetText(L["|cffffd060Escaneando la subasta... "] .. (scan.pct or 0) .. "%|r")
    elseif scan.state == "waiting" then
      self.status:SetText(L["|cffffd060Pidiendo datos a la subasta...|r"])
    else
      self.status:SetText(count .. L[" precios guardados · escaneo completo "] .. (d.lastFull and Ago(d.lastFull) or "nunca") ..
        (ahOpen and "" or L[" · abre la subasta para actualizar"]))
    end
    self.scanBtn:SetShown(ahOpen and scan.state == "idle")
    self:Fill()
  end

  function scr:OnOpen()
    self.sf:SetVerticalScroll(0)
  end
end

function M:OnAHChanged()
  if UI.phone and UI.phone:IsShown() and UI.current == "ah" then
    local scr = UI.screens.ah
    if scan.state == "reading" then
      -- durante el escaneo solo refrescamos el texto de estado
      scr.status:SetText(L["|cffffd060Escaneando la subasta... "] .. (scan.pct or 0) .. "%|r")
    else
      scr:Refresh()
    end
  end
end

table.insert(UI.extra, BuildAH)
