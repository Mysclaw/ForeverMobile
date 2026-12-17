-- Forever Mobile - LFL: conoce a otros jugadores con el addon (desliza, haz match y chatea)
local ADDON, M = ...
local L = M.L
local UI = M.UI
local Short = M.Short

local CHANNEL = "ForeverMobileLFL"
local NOPE_DAYS = 7
local CHUNK = 230

local fl = { profiles = {}, queue = {}, rx = {} }
M.fl = fl

table.insert(UI.homeApps, { "LFL", "Interface\\Icons\\INV_ValentinesCandy", "flechazo", "taberna" })

------------------------------------------------------------
-- Datos guardados
------------------------------------------------------------
local function FDB()
  M.db.flechazo = M.db.flechazo or {}
  local d = M.db.flechazo
  d.likes = d.likes or {}       -- a quién le diste "me gusta"
  d.nopes = d.nopes or {}       -- a quién pasaste (vuelven a salir a los 7 días)
  d.likedBy = d.likedBy or {}   -- quién te dio "me gusta" (no se enseña hasta que hay match)
  d.matches = d.matches or {}
  d.blocked = d.blocked or {}
  d.reports = d.reports or {}   -- denuncias pendientes de enviar (las envía el revelador)
  d.tokens = d.tokens or {}     -- código de LFL de cada jugador (para sus fotos reales)
  d.mprof = d.mprof or {}       -- copia del perfil de tus matches, para verlo aunque no estén conectados
  return d
end

-- guarda (o actualiza) la copia del perfil de un match
local function SaveMatchProfile(name)
  local d = FDB()
  if not d.matches[name] then return end
  local pr = fl.profiles[name]
  if not pr then return end
  local mp = d.mprof[name] or { px = {} }
  mp.av, mp.n, mp.bio, mp.token = pr.av, pr.n, pr.bio, pr.token or mp.token
  mp.px = mp.px or {}
  for i, v in pairs(pr.px or {}) do
    if type(v) == "string" then mp.px[i] = v end
  end
  d.mprof[name] = mp
end

-- perfil de alguien con quien hiciste match: el que está en línea o, si no, la copia guardada
function M:FlMatchProfile(name)
  local d = FDB()
  local live, saved = fl.profiles[name], d.mprof[name]
  if live then
    if saved and saved.px then
      for i, v in pairs(saved.px) do
        if live.px[i] == nil then live.px[i] = v end
      end
    end
    return live, true
  end
  if not saved then return nil end
  saved.token = saved.token or d.tokens[name]
  saved.px = saved.px or {}
  return saved, false
end

local function Published()
  local p = M:GetProfile()
  return p.published and p.adult
end

-- [0] = foto de perfil, [1..n] = fotos, en el orden que ven los demás
local function MyPhotoIds()
  local p = M:GetProfile()
  local ids = {}
  if p.avatar and M:IsGamePhoto(p.avatar) then ids[0] = p.avatar end
  for i = 1, 3 do
    local id = p.photos[i]
    if id and M:IsGamePhoto(id) then ids[#ids + 1] = id end
  end
  return ids
end

local function MyProfileMsg()
  local ids = MyPhotoIds()
  local bio = (M:GetProfile().bio or ""):gsub("|", "/"):gsub("[\r\n]", " ")
  if #bio > 150 then bio = bio:sub(1, 150):gsub("[\192-\255][\128-\191]*$", "") end
  local tok = ForeverMobile_Cuenta and ForeverMobile_Cuenta.id
  if type(tok) ~= "string" or not tok:match("^%x+$") or #tok ~= 16 then tok = "-" end
  return "FLPROF " .. (ids[0] and 1 or 0) .. " " .. #ids .. " " .. tok .. " " .. bio
end

------------------------------------------------------------
-- Canal oculto para encontrarse
------------------------------------------------------------
local function ChannelIndex()
  local id = GetChannelName(CHANNEL)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

local function HideChannelFromChat()
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local cf = _G["ChatFrame" .. i]
    if cf then
      if ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, cf, CHANNEL) end
      if ChatFrameUtil and ChatFrameUtil.RemoveChannel then pcall(ChatFrameUtil.RemoveChannel, cf, CHANNEL) end
    end
  end
end

function M:FlJoin()
  if ChannelIndex() then return end
  local join = JoinTemporaryChannel or JoinChannelByName
  if join then pcall(join, CHANNEL) end
  C_Timer.After(1, HideChannelFromChat)
end

local function Broadcast(msg)
  local id = ChannelIndex()
  if id then pcall(C_ChatInfo.SendAddonMessage, M.PREFIX, msg, "CHANNEL", tostring(id)) end
  if IsInGuild() then pcall(C_ChatInfo.SendAddonMessage, M.PREFIX, msg, "GUILD") end
end

local lastSearch = 0
function M:FlSearch(force)
  if not Published() then return end
  local now = GetTime()
  if not force and now - lastSearch < 15 then return end
  lastSearch = now
  M:FlJoin()
  C_Timer.After(1.5, function() Broadcast("FLHI") end)
end

function M:FlProfileChanged()
  if Published() then
    M:FlSearch(true)
  end
end

------------------------------------------------------------
-- Envío de fotos en trocitos, sin pasarse del límite de mensajes
------------------------------------------------------------
local function Queue(target, msg) M:QueueSend(target, msg) end

local sentRecently = {}
local function SendPhoto(target, idx)
  local key = target .. ":" .. idx
  if sentRecently[key] and GetTime() - sentRecently[key] < 60 then return end
  sentRecently[key] = GetTime()
  local id = MyPhotoIds()[idx]
  local e = id and M.imageById[id]
  if not (e and e.px) then return Queue(target, "FLPXN " .. idx) end
  local px = e.px
  local total = math.ceil(#px / CHUNK)
  for k = 1, total do
    Queue(target, "FLPX " .. idx .. " " .. k .. " " .. total .. " " .. px:sub((k - 1) * CHUNK + 1, k * CHUNK))
  end
end

function M:FlRequestPhoto(name, idx)
  local pr = fl.profiles[name]
  if not pr or pr.px[idx] then return end
  pr.req = pr.req or {}
  if pr.req[idx] and GetTime() - pr.req[idx] < 30 then return end
  pr.req[idx] = GetTime()
  M:Send(name, "FLGET " .. idx)
end

------------------------------------------------------------
-- Me gusta, paso, bloqueo y match
------------------------------------------------------------
local function Changed(kind, name, extra)
  if M.OnLFLChanged then M:OnLFLChanged(kind, name, extra) end
end

local function Match(name)
  local d = FDB()
  if M:IsMe(name) or d.matches[name] then return end
  d.matches[name] = time()
  SaveMatchProfile(name)
  local key = M:KeyForChar(name)
  M:AddEvent(key, name, false, "match")
  pcall(PlaySound, 888, "Master")
  M:ShowToast(L["¡Es un match!"], L["A ti y a %s os gustáis. ¡Escríbele!"]:format(name), key)
  Changed("match", name)
end

function M:FlCurrent()
  local d = FDB()
  local now = time()
  while #fl.queue > 0 do
    local n = fl.queue[1]
    local nope = d.nopes[n]
    if M:IsMe(n) or d.likes[n] or d.blocked[n] or d.matches[n] or (nope and now - nope < NOPE_DAYS * 86400) or not fl.profiles[n] then
      table.remove(fl.queue, 1)
      if fl.profiles[n] then fl.profiles[n].queued = nil end
    else
      return n, fl.profiles[n]
    end
  end
  return nil
end

function M:FlLike(name)
  local d = FDB()
  d.likes[name] = time()
  M:Send(name, "FLLIKE")
  if d.likedBy[name] then
    M:Send(name, "FLMATCH")
    Match(name)
  end
  Changed("queue")
end

function M:FlNope(name)
  FDB().nopes[name] = time()
  Changed("queue")
end

function M:FlReport(name)
  local d = FDB()
  local pr = fl.profiles[name]
  d.reports[name] = { token = (pr and pr.token) or d.tokens[name] or "", motivo = "Denuncia desde LFL", t = time() }
  M:FlBlock(name)
  M:Toast(L["Denuncia guardada: se enviará al servidor al recargar o salir del juego"])
end

function M:FlBlock(name)
  local d = FDB()
  d.blocked[name] = true
  d.nopes[name] = time()
  d.mprof[name] = nil
  fl.profiles[name] = nil
  M:Toast(name .. L[" bloqueado en LFL"])
  Changed("queue")
end

------------------------------------------------------------
-- Mensajes recibidos
------------------------------------------------------------
function M:OnLFL(cmd, sender, rest, channel)
  local d = FDB()
  if d.blocked[sender] or M:IsMe(sender) then return end

  if cmd == "FLHI" then
    if Published() then
      M:Send(sender, MyProfileMsg())
      if not fl.profiles[sender] then M:Send(sender, "FLASK") end
    end

  elseif cmd == "FLASK" then
    if Published() then M:Send(sender, MyProfileMsg()) end

  elseif cmd == "FLPROF" then
    if not Published() then return end
    local av, n, tok, bio = (rest or ""):match("^(%d) (%d) ([%x%-]+) ?(.*)$")
    if not av or (tok ~= "-" and #tok ~= 16) then
      av, n, bio = (rest or ""):match("^(%d) (%d) ?(.*)$")
      tok = "-"
    end
    if not av then return end
    local pr = fl.profiles[sender] or { px = {} }
    pr.name, pr.av, pr.n, pr.bio = sender, (av == "1"), tonumber(n) or 0, bio or ""
    pr.token = (tok ~= "-") and tok:lower() or nil
    local mine = ForeverMobile_Cuenta and ForeverMobile_Cuenta.id
    if pr.token and mine and pr.token == mine then return end   -- soy yo con otro personaje
    if pr.token then d.tokens[sender] = pr.token end
    fl.profiles[sender] = pr
    SaveMatchProfile(sender)
    local nope = d.nopes[sender]
    local fresh = not (d.likes[sender] or d.matches[sender] or (nope and time() - nope < NOPE_DAYS * 86400))
    if fresh and not pr.queued then
      pr.queued = true
      table.insert(fl.queue, sender)
    end
    Changed("profile", sender)

  elseif cmd == "FLBYE" then
    if fl.profiles[sender] then fl.profiles[sender] = nil end
    Changed("queue")

  elseif cmd == "FLGET" then
    if not Published() then return end
    local idx = tonumber(rest)
    if idx and idx >= 0 and idx <= 3 then SendPhoto(sender, idx) end

  elseif cmd == "FLPX" then
    local idx, k, total, data = (rest or ""):match("^(%d+) (%d+) (%d+) (.+)$")
    local pr = fl.profiles[sender]
    if not (idx and pr) then return end
    idx, k, total = tonumber(idx), tonumber(k), tonumber(total)
    if total > 30 then return end
    local bufKey = sender .. ":" .. idx
    local buf = fl.rx[bufKey]
    if not buf or buf.total ~= total then buf = { total = total, parts = {}, got = 0 }; fl.rx[bufKey] = buf end
    if not buf.parts[k] then
      buf.parts[k] = data
      buf.got = buf.got + 1
    end
    if buf.got == total then
      pr.px[idx] = table.concat(buf.parts)
      if pr.partial then pr.partial[idx] = nil end
      SaveMatchProfile(sender)
      fl.rx[bufKey] = nil
      Changed("photo", sender, idx)
    else
      -- lo que ya ha llegado seguido, para ir dibujándolo
      local pre = {}
      for j = 1, total do
        if buf.parts[j] then pre[#pre + 1] = buf.parts[j] else break end
      end
      if #pre > 0 then
        pr.partial = pr.partial or {}
        pr.partial[idx] = table.concat(pre)
        pr.progress = pr.progress or {}
        pr.progress[idx] = math.floor(buf.got * 100 / total)
        Changed("photo", sender, idx)
      end
    end

  elseif cmd == "FLPXN" then
    local pr = fl.profiles[sender]
    local idx = tonumber(rest)
    if pr and idx then pr.px[idx] = false; Changed("photo", sender, idx) end

  elseif cmd == "FLLIKE" then
    d.likedBy[sender] = time()
    if d.likes[sender] then
      M:Send(sender, "FLMATCH")
      Match(sender)
    end

  elseif cmd == "FLMATCH" then
    if d.likes[sender] then Match(sender) end
  end
end

------------------------------------------------------------
-- Pantallas
------------------------------------------------------------
local function PhotoList(pr)
  -- índices de fotos disponibles de un perfil, en orden
  -- 0 = foto de perfil (si tiene), 1..n = sus otras fotos
  local list = {}
  if pr.av then list[#list + 1] = 0 end
  for i = 1, (pr.n or 0) do list[#list + 1] = i end
  return list
end

local function BuildLFL()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("flechazo", true)
  local h = H.Header(scr, "LFL", function() UI:Show(scr.viewName and "flmatches" or "home") end)
  scr.header = h
  local prof = H.Button(h, 50, 26, L["Perfil"], 0.55, 0.12, 0.32, 10)
  prof:SetPoint("RIGHT", -6, 0)
  prof:SetScript("OnClick", function() UI:Show("flprofile") end)
  local mat = H.Button(h, 60, 26, L["Matches"], 0.55, 0.12, 0.32, 10)
  mat:SetPoint("RIGHT", prof, "LEFT", -3, 0)
  mat:SetScript("OnClick", function() UI:Show("flmatches") end)
  scr.topButtons = { prof, mat }

  -- a quién se enseña: el perfil de un match que abriste, o el siguiente para deslizar
  function scr:Target()
    if self.viewName then
      local pr, online = M:FlMatchProfile(self.viewName)
      return self.viewName, pr, online
    end
    local n, pr = M:FlCurrent()
    return n, pr, true
  end

  -- sin perfil todavía
  local intro = CreateFrame("Frame", nil, scr)
  intro:SetPoint("TOPLEFT", 0, -H.HEADER)
  intro:SetPoint("BOTTOMRIGHT")
  local it = H.Text(intro, 13, 1, 1, 1, "CENTER")
  it:SetWidth(SW - 40)
  it:SetPoint("CENTER", 0, 40)
  it:SetText(L["|cffff80c0LFL · Looking For Love|r\n\nConoce a otros jugadores que usan Forever Mobile.\n\nCrea tu perfil con una foto y una frase, "] ..
    L["desliza y, si os gustáis los dos, ¡match! Entonces podréis hablar."])
  local go = H.Button(intro, 160, 32, L["Crear mi perfil"], 0.55, 0.12, 0.32, 12)
  go:SetPoint("TOP", it, "BOTTOM", 0, -20)
  go:SetScript("OnClick", function() UI:Show("flprofile") end)
  scr.intro = intro

  -- tarjeta
  local card = CreateFrame("Frame", nil, scr)
  card:SetPoint("TOPLEFT", 0, -H.HEADER)
  card:SetPoint("BOTTOMRIGHT")
  scr.card = card

  local PS = 256
  local frame = H.Tex(card, "BACKGROUND", 0.13, 0.13, 0.16, 1)
  frame:SetSize(PS + 8, PS + 8)
  frame:SetPoint("TOP", 0, -6)
  scr.photo = M:CreatePixelFrame(card, PS)
  scr.photo:SetPoint("TOP", 0, -10)
  -- foto real (descargada por el revelador), por encima del pixel art
  scr.realF = CreateFrame("Frame", nil, card)
  scr.realF:SetAllPoints(scr.photo)
  scr.realF:SetFrameLevel(scr.photo:GetFrameLevel() + 2)
  scr.realTex = scr.realF:CreateTexture(nil, "ARTWORK")
  scr.realTex:SetAllPoints()
  scr.realF:Hide()
  -- aviso sobre el pixel art: la foto real llega con Forever Mobile Companion
  scr.prev = CreateFrame("Frame", nil, card)
  scr.prev:SetPoint("BOTTOMLEFT", scr.photo, "BOTTOMLEFT")
  scr.prev:SetPoint("BOTTOMRIGHT", scr.photo, "BOTTOMRIGHT")
  scr.prev:SetHeight(30)
  scr.prev:SetFrameLevel(scr.photo:GetFrameLevel() + 3)
  H.Tex(scr.prev, "BACKGROUND", 0, 0, 0, 0.55):SetAllPoints()
  scr.prevText = H.Text(scr.prev, 9, 1, 1, 1, "CENTER")
  scr.prevText:SetPoint("LEFT", 6, 0)
  scr.prevText:SetPoint("RIGHT", -6, 0)
  scr.prev:Hide()
  scr.loading = H.Text(card, 11, 0.7, 0.7, 0.75, "CENTER")
  scr.loading:SetPoint("CENTER", scr.photo, "CENTER")
  scr.big = H.Avatar(card, 120)
  scr.big:SetPoint("CENTER", scr.photo, "CENTER")
  scr.dots = H.Text(card, 10, 1, 1, 1, "CENTER", "OUTLINE")
  scr.dots:SetPoint("TOP", scr.photo, "TOP", 0, -4)

  -- tocar la foto: izquierda = anterior, derecha = siguiente
  for side = -1, 1, 2 do
    local tap = CreateFrame("Button", nil, card)
    tap:SetSize(PS / 2, PS)
    tap:SetPoint(side < 0 and "TOPLEFT" or "TOPRIGHT", scr.photo, side < 0 and "TOPLEFT" or "TOPRIGHT")
    tap:SetFrameLevel(scr.photo:GetFrameLevel() + 5)
    tap:SetScript("OnClick", function()
      local name, pr = scr:Target()
      if not pr then return end
      local list = PhotoList(pr)
      if #list == 0 then return end
      scr.pi = ((scr.pi or 1) - 1 + side) % #list + 1
      scr:ShowPhoto(name, pr)
    end)
  end

  scr.name = H.Text(card, 17, 1, 1, 1, "CENTER")
  scr.name:SetPoint("TOP", scr.photo, "BOTTOM", 0, -8)
  scr.bio = H.Text(card, 11, 0.82, 0.84, 0.88, "CENTER")
  scr.bio:SetWidth(SW - 30)
  scr.bio:SetPoint("TOP", scr.name, "BOTTOM", 0, -6)
  scr.bio:SetMaxLines(3)

  scr.nope = H.RoundButton(card, 60, 0.8, 0.22, 0.25, "Interface\\RAIDFRAME\\ReadyCheck-NotReady", L["Paso"])
  scr.nope:SetPoint("BOTTOM", -60, 34)
  scr.nope:SetScript("OnClick", function()
    local name = M:FlCurrent()
    if name then M:FlNope(name) end
  end)
  scr.like = H.RoundButton(card, 60, 0.2, 0.75, 0.45, "Interface\\RAIDFRAME\\ReadyCheck-Ready", L["Me gusta"])
  scr.like:SetPoint("BOTTOM", 60, 34)
  scr.like:SetScript("OnClick", function()
    local name = M:FlCurrent()
    if name then M:FlLike(name) end
  end)
  -- viendo un match: en vez de "paso / me gusta", escribirle
  scr.write = H.Button(card, 150, 32, L["Escribir"], 0.55, 0.12, 0.32, 12)
  scr.write:SetPoint("BOTTOM", 0, 40)
  scr.write:SetScript("OnClick", function()
    if scr.viewName then UI:Show("chat", M:KeyForChar(scr.viewName)) end
  end)
  scr.write:Hide()

  local block = H.Button(card, 70, 20, L["Bloquear"], 0, 0, 0, 9)
  block.bg:SetColorTexture(0, 0, 0, 0)
  block.text:SetTextColor(0.7, 0.5, 0.5)
  block:SetPoint("BOTTOM", -42, 4)
  block:SetScript("OnClick", function()
    local name = scr:Target()
    if name then
      M:FlBlock(name)
      if scr.viewName then UI:Show("flmatches") end
    end
  end)
  scr.blockBtn = block
  local report = H.ConfirmButton(card, 76, 20, L["Denunciar"], 0, 0, 0, function()
    local name = scr:Target()
    if name then
      M:FlReport(name)
      if scr.viewName then UI:Show("flmatches") end
    end
  end)
  report.bg:SetColorTexture(0, 0, 0, 0)
  report.text:SetTextColor(0.85, 0.45, 0.45)
  report:SetPoint("BOTTOM", 42, 4)
  scr.reportBtn = report

  scr.empty = H.Text(card, 12, 0.75, 0.75, 0.8, "CENTER")
  scr.empty:SetWidth(SW - 40)
  scr.empty:SetPoint("CENTER", 0, 40)
  scr.empty:SetText(L["No hay nadie nuevo por aquí ahora mismo.\n\nSolo salen jugadores de tu facción que tengan "] ..
    L["Forever Mobile y su perfil visible. Vuelve a buscar en un rato."])
  scr.search = H.Button(card, 120, 30, L["Buscar"], 0.55, 0.12, 0.32, 12)
  scr.search:SetPoint("TOP", scr.empty, "BOTTOM", 0, -16)
  scr.search:SetScript("OnClick", function() M:FlSearch(true); M:Toast(L["Buscando gente con LFL..."]) end)

  function scr:ShowPhoto(name, pr)
    local list = PhotoList(pr)
    local idx = list[self.pi or 1]
    self.dots:SetText(#list > 1 and ((self.pi or 1) .. " / " .. #list) or "")
    self.big:Hide()
    self.loading:SetText("")
    self.prev:Hide()
    if idx == nil then
      self.realF:Hide()
      self.photo:Clear()
      self.big:Set(name)
      self.big:Show()
      return
    end
    -- ¿tenemos su foto real descargada?
    local tok = pr.token
    local srv = tok and ForeverMobile_LFL and ForeverMobile_LFL[tok]
    if srv and srv.nombre == name and srv.fotos and srv.fotos[idx] then
      self.realTex:SetTexture(M.PHOTO_DIR .. "fl_" .. tok .. "_" .. idx .. ".png")
      self.realF:Show()
      self.photo:Clear()
      return
    end
    self.realF:Hide()
    local px = pr.px[idx]
    if px then
      self.photo:SetPixels(px)
      self.prevText:SetText(M:CompanionVersion() and L["Vista previa: la foto real aparecerá al reiniciar WoW, si su Companion la ha subido."]
        or L["Vista previa: para ver las fotos reales instala Forever Mobile Companion."])
      self.prev:Show()
    else
      self.photo:Clear()
      if px == false then
        self.big:Set(name); self.big:Show()
      else
        local part = pr.partial and pr.partial[idx]
        if part and self.photo:SetPixels(part) then
          self.loading:SetText("")
          self.dots:SetText(L["Cargando "] .. ((pr.progress and pr.progress[idx]) or 0) .. "%")
        else
          self.loading:SetText(L["Cargando foto..."])
        end
        if fl.profiles[name] then
          M:FlRequestPhoto(name, idx)
        else
          self.loading:SetText(L["Su foto se cargará cuando esté conectado."])
        end
      end
    end
  end

  function scr:OnOpen(arg)
    self.viewName = type(arg) == "table" and arg.view or nil
    self.header.title:SetText(self.viewName and L["Perfil de LFL"] or "LFL")
    for _, b in ipairs(self.topButtons) do b:SetShown(not self.viewName) end
    if not self.viewName then M:FlSearch() end
  end

  function scr:Refresh()
    local pub = Published()
    self.intro:SetShown(not pub)
    self.card:SetShown(pub and true or false)
    if not pub then return end
    local name, pr = self:Target()
    local has = name ~= nil and pr ~= nil
    local view = self.viewName ~= nil
    for _, w in ipairs({ self.photo, self.name, self.bio, self.blockBtn, self.reportBtn, self.dots }) do w:SetShown(has) end
    self.nope:SetShown(has and not view)
    self.like:SetShown(has and not view)
    self.write:SetShown(has and view)
    self.empty:SetShown(not has)
    self.empty:SetText(view and L["Aún no tenemos su perfil guardado. Aparecerá cuando coincidáis conectados."]
      or (L["No hay nadie nuevo por aquí ahora mismo.\n\nSolo salen jugadores de tu facción que tengan "] ..
        L["Forever Mobile y su perfil visible. Vuelve a buscar en un rato."]))
    self.search:SetShown(not has and not view)
    if not has then
      self.big:Hide(); self.loading:SetText(""); self.photo:Clear(); self.realF:Hide()
      self.shownName = nil
      return
    end
    if self.shownName ~= name then
      self.shownName = name
      self.pi = 1
    end
    self.name:SetText(name)
    self.bio:SetText((pr.bio and pr.bio ~= "") and pr.bio or L["|cff888888(Sin descripción)|r"])
    self:ShowPhoto(name, pr)
  end
end

local function BuildProfile()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("flprofile", true)
  H.Header(scr, L["Mi perfil de LFL"], "flechazo")
  H.Scroll(scr)
  local c = scr.scroll.child
  c:SetHeight(560)

  local av = CreateFrame("Button", nil, c)
  av:SetSize(76, 76)
  av:SetPoint("TOPLEFT", 14, -12)
  av.tex = H.Circle(av, 76)
  av.tex:SetPoint("CENTER")
  av.letter = H.Text(av, 30, 1, 1, 1, "CENTER")
  av.letter:SetPoint("CENTER", 1, 0)
  av:SetScript("OnClick", function() UI:Show("imgpicker", { mode = "avatar", back = "flprofile" }) end)
  scr.av = av

  local name = H.Text(c, 16, 1, 1, 1)
  name:SetPoint("TOPLEFT", 102, -22)
  scr.nameText = name
  local change = H.Button(c, 110, 24, L["Cambiar foto"], 0.25, 0.25, 0.3, 10)
  change:SetPoint("TOPLEFT", 102, -50)
  change:SetScript("OnClick", function() UI:Show("imgpicker", { mode = "avatar", back = "flprofile" }) end)

  local bl = H.Text(c, 10, 0.6, 0.62, 0.66)
  bl:SetPoint("TOPLEFT", 14, -100)
  bl:SetText(L["Sobre ti (máx. 150 letras):"])
  local bio = CreateFrame("EditBox", nil, c, "BackdropTemplate")
  bio:SetSize(SW - 28, 28)
  bio:SetPoint("TOPLEFT", 14, -114)
  bio:SetBackdrop({ bgFile = H.WHITE })
  bio:SetBackdropColor(0.17, 0.17, 0.2, 1)
  bio:SetFontObject(ChatFontNormal)
  bio:SetTextInsets(8, 8, 0, 0)
  bio:SetAutoFocus(false)
  bio:SetMaxLetters(150)
  bio:SetScript("OnTextChanged", function(self, user)
    if user then M:GetProfile().bio = self:GetText() end
  end)
  bio:SetScript("OnEnterPressed", function(self) self:ClearFocus(); M:FlProfileChanged() end)
  bio:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  scr.bioBox = bio

  local pl = H.Text(c, 10, 0.6, 0.62, 0.66)
  pl:SetPoint("TOPLEFT", 14, -154)
  pl:SetText(L["Fotos (de tu galería o tus imágenes). Clic derecho para quitar:"])
  scr.slots = {}
  local TS = math.floor((SW - 28 - 2 * 10) / 3)
  for i = 1, 3 do
    local s = CreateFrame("Button", nil, c)
    s:SetSize(TS, TS)
    s:SetPoint("TOPLEFT", 14 + (i - 1) * (TS + 10), -170)
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    s.bg = H.Tex(s, "BACKGROUND", 0.17, 0.17, 0.2, 1)
    s.bg:SetAllPoints()
    s.img = s:CreateTexture(nil, "ARTWORK")
    s.img:SetAllPoints()
    s.plus = H.Text(s, 28, 0.6, 0.6, 0.65, "CENTER")
    s.plus:SetPoint("CENTER")
    s.plus:SetText("+")
    local hl = s:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    s:SetScript("OnClick", function(_, button)
      if button == "RightButton" then
        M:GetProfile().photos[i] = nil
        scr:Refresh()
        M:FlProfileChanged()
      else
        UI:Show("imgpicker", { mode = "photo", slot = i, back = "flprofile" })
      end
    end)
    scr.slots[i] = s
  end

  local y = -170 - TS - 14
  scr.adult = H.Toggle(c, y, L["Confirmo que tengo 18 años o más"],
    function() return M:GetProfile().adult end,
    function(v)
      local p = M:GetProfile()
      p.adult = v
      if not v and p.published then
        p.published = false
        Broadcast("FLBYE")
        scr.visible:Update()
      end
    end)
  scr.visible = H.Toggle(c, y - 46, L["Perfil visible en LFL"],
    function() return M:GetProfile().published end,
    function(v)
      local p = M:GetProfile()
      if v and not p.adult then
        M:Toast(L["Para usar LFL tienes que confirmar que tienes 18 años o más"])
        return
      end
      p.published = v
      if v then M:FlSearch(true) else Broadcast("FLBYE") end
    end)

  local note = H.Text(c, 10, 0.62, 0.64, 0.68)
  note:SetWidth(SW - 28)
  note:SetPoint("TOPLEFT", 14, y - 100)
  note:SetSpacing(3)
  note:SetText(L["En LFL solo se usan fotos hechas con la Cámara del móvil dentro del juego (también la de perfil). "] ..
    L["Tu nombre de personaje, tu frase y tus fotos los verán otros jugadores de tu facción "] ..
    L["que usen el addon. No pongas datos personales. Nadie sabe que le has dado \"me gusta\" salvo que os guste a los dos. "] ..
    L["Puedes bloquear a cualquiera desde su tarjeta."])

  function scr:Refresh()
    local p = M:GetProfile()
    self.nameText:SetText(UnitName("player") or "")
    if M:SetAvatarTexture(self.av.tex) then
      self.av.letter:SetText("")
    else
      self.av.tex:SetTexture(H.WHITE)
      self.av.tex:SetVertexColor(H.ColorFor(UnitName("player")))
      self.av.letter:SetText((UnitName("player") or "?"):sub(1, 1))
    end
    if not self.bioBox:HasFocus() then self.bioBox:SetText(p.bio or "") end
    for i, s in ipairs(self.slots) do
      local id = p.photos[i]
      if id and M:IsGamePhoto(id) then
        s.img:SetTexture(M:ImagePath(id, "a")); s.img:Show(); s.plus:Hide()
      else
        s.img:Hide(); s.plus:Show()
      end
    end
    self.adult:Update()
    self.visible:Update()
  end
  scr:SetScript("OnHide", function() scr.bioBox:ClearFocus() end)
end

local function BuildMatches()
  local H = UI.H
  local scr = H.NewScreen("flmatches", true)
  H.Header(scr, L["Tus matches"], "flechazo")
  H.Scroll(scr)
  scr.empty = H.EmptyText(scr, L["Todavía no tienes matches.\n\nDa \"me gusta\" a gente en LFL: si os gustáis los dos, aparecerá aquí."])
  scr.rows = {}
  local RH = 52
  function scr:Refresh()
    local list = {}
    for name, t in pairs(FDB().matches) do list[#list + 1] = { name = name, t = t } end
    table.sort(list, function(a, b) return a.t > b.t end)
    for i, m in ipairs(list) do
      local r = self.rows[i]
      if not r then
        r = CreateFrame("Button", nil, self.scroll.child)
        r:SetSize(H.SW, RH)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        r.av = H.Avatar(r, 38)
        r.av:SetPoint("LEFT", 10, 0)
        r.title = H.Text(r, 13, 1, 1, 1)
        r.title:SetPoint("TOPLEFT", 58, -10)
        r.sub = H.Text(r, 10, 1, 0.6, 0.8)
        r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
        r.go = H.Button(r, 62, 24, L["Escribir"], 0.55, 0.12, 0.32, 10)
        r.go:SetPoint("RIGHT", -8, 0)
        self.rows[i] = r
      end
      r.av:Set(m.name)
      local tok = FDB().tokens[m.name]
      local srv = tok and ForeverMobile_LFL and ForeverMobile_LFL[tok]
      if srv and srv.fotos and srv.fotos[0] then
        r.av.bg:SetTexture(M.PHOTO_DIR .. "fl_" .. tok .. "_0.png")
        r.av.bg:SetVertexColor(1, 1, 1)
        r.av.letter:SetText("")
      else
        r.av.bg:SetTexture(H.WHITE)
        r.av:Set(m.name)
      end
      r.title:SetText(m.name)
      local mp = FDB().mprof[m.name]
      local bio = mp and mp.bio ~= "" and mp.bio or nil
      if bio and #bio > 34 then bio = bio:sub(1, 32):gsub("[\192-\255][\128-\191]*$", "") .. "..." end
      r.sub:SetText(bio or (L["Match el "] .. date("%d/%m/%Y", m.t)))
      local key = M:KeyForChar(m.name)
      r:SetScript("OnClick", function() UI:Show("flechazo", { view = m.name }) end)
      r.go:SetScript("OnClick", function() UI:Show("chat", key) end)
      r:Show()
    end
    for i = #list + 1, #self.rows do self.rows[i]:Hide() end
    self.scroll.child:SetHeight(#list * RH + 4)
    self.empty:SetShown(#list == 0)
  end
end

function M:OnLFLChanged(kind, name, extra)
  if not (UI.phone and UI.phone:IsShown()) then return end
  local cur = UI.current
  if cur == "flechazo" then
    local scr = UI.screens.flechazo
    if kind == "photo" then
      local current, pr = scr:Target()
      if current == name and pr then scr:ShowPhoto(name, pr) end
    else
      scr:Refresh()
    end
  elseif cur == "flmatches" and kind == "match" then
    UI.screens.flmatches:Refresh()
  end
end

table.insert(UI.extra, function()
  BuildLFL()
  BuildProfile()
  BuildMatches()
  -- limpieza: nunca contigo mismo
  local d, me = FDB(), M.Short(UnitName("player"))
  if me then d.matches[me], d.likes[me], d.likedBy[me], d.nopes[me] = nil, nil, nil, nil end
  -- si ya tenías el perfil visible, te unes al canal al entrar al juego
  if Published() then C_Timer.After(8, function() M:FlJoin() end) end
end)
