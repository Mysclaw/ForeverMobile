-- Forever Mobile - Estadísticas: pasos, tiempo de juego, oro, misiones, muertes y niveles (como la app Salud)
local ADDON, M = ...
local L = M.L
local UI = M.UI
local IsSecret = M.IsSecret or function() return false end

table.insert(UI.homeApps, { "Estadísticas", "Interface\\Icons\\Ability_Rogue_Sprint", "stats" })

local KEEP_DAYS = 35
local STEP_M = 0.75          -- metros por paso
local YARD_M = 0.9144

------------------------------------------------------------
-- Datos (por personaje)
------------------------------------------------------------
local function Today(offset)
  return date("%Y-%m-%d", time() - (offset or 0) * 86400)
end

local function SDB()
  M.db.stats = M.db.stats or {}
  local key = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
  local s = M.db.stats[key] or {}
  M.db.stats[key] = s
  for _, k in ipairs({ "foot", "ride", "played", "quests", "deaths", "levels", "money" }) do s[k] = s[k] or {} end
  return s
end

local function Add(tbl, n)
  local d = Today()
  tbl[d] = (tbl[d] or 0) + (n or 1)
end

local function Sum(tbl, days)
  local t = 0
  for i = 0, days - 1 do t = t + (tbl[Today(i)] or 0) end
  return t
end

local function Prune(s)
  local limit = Today(KEEP_DAYS)
  for _, k in ipairs({ "foot", "ride", "played", "quests", "deaths", "levels", "money" }) do
    for d in pairs(s[k]) do
      if d < limit then s[k][d] = nil end
    end
  end
end

local function SaveMoney()
  local m = GetMoney and GetMoney()
  if not m or IsSecret(m) then return end
  local s = SDB()
  local d = Today()
  s.money[d] = m
  s.money0 = s.money0 or {}
  if not s.money0[d] then s.money0[d] = m end
end

-- oro de hace 7 días (el primer valor que tengamos de esa semana)
local function MoneyWeekAgo(s)
  s.money0 = s.money0 or {}
  for i = 6, 0, -1 do
    local v = s.money0[Today(i)]
    if v then return v end
  end
  return nil
end

------------------------------------------------------------
-- Pasos: cada segundo se mira cuánto te has movido
------------------------------------------------------------
local last
local function Pos()
  if not UnitPosition then return nil end
  local ok, y, x, _, inst = pcall(UnitPosition, "player")
  if not ok or not y or IsSecret(y) or IsSecret(x) then return nil end
  return x, y, inst
end

local function Tick()
  local s = SDB()
  Add(s.played, 1)
  local x, y, inst = Pos()
  if not x then last = nil; return end
  if last and last.inst == inst then
    local dx, dy = x - last.x, y - last.y
    local dist = math.sqrt(dx * dx + dy * dy)
    -- más de 60 metros en un segundo es un viaje (piedra, portal, vuelo): no cuenta
    if dist > 0.3 and dist < 60 then
      local riding = (IsMounted and IsMounted()) or (UnitOnTaxi and UnitOnTaxi("player")) or (UnitInVehicle and UnitInVehicle("player"))
      if IsSecret(riding) then riding = false end
      if riding then Add(s.ride, dist) else Add(s.foot, dist) end
    end
  end
  last = { x = x, y = y, inst = inst }
end

------------------------------------------------------------
-- Tiempo jugado (/played) sin llenar el chat
------------------------------------------------------------
local quiet = false
local function WrapPlayed(name)
  local orig = _G[name]
  if type(orig) ~= "function" then return end
  _G[name] = function(...)
    if quiet then quiet = false; return end
    return orig(...)
  end
end

function M:StatsRequestPlayed()
  local s = SDB()
  if s.playedAt and time() - s.playedAt < 60 then return end
  if RequestTimePlayed then
    quiet = true
    C_Timer.After(5, function() quiet = false end)
    RequestTimePlayed()
  end
end

------------------------------------------------------------
-- Eventos
------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "QUEST_TURNED_IN", "PLAYER_DEAD", "PLAYER_LEVEL_UP", "TIME_PLAYED_MSG" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a, b)
  if not M.db then return end
  local s = SDB()
  if event == "PLAYER_LOGIN" then
    Prune(s)
    SaveMoney()
    WrapPlayed("ChatFrame_DisplayTimePlayed")
    C_Timer.NewTicker(1, Tick)
    C_Timer.After(10, function() M:StatsRequestPlayed() end)
  elseif event == "PLAYER_MONEY" then
    SaveMoney()
  elseif event == "QUEST_TURNED_IN" then
    Add(s.quests)
  elseif event == "PLAYER_DEAD" then
    Add(s.deaths)
  elseif event == "PLAYER_LEVEL_UP" then
    Add(s.levels)
  elseif event == "TIME_PLAYED_MSG" then
    if a and not IsSecret(a) then
      s.playedTotal, s.playedLevel, s.playedAt = a, b, time()
      if UI.current == "stats" and UI.screens.stats then UI.screens.stats:Refresh() end
    end
  end
end)

------------------------------------------------------------
-- Formatos
------------------------------------------------------------
local function Steps(yards) return math.floor((yards or 0) * YARD_M / STEP_M + 0.5) end

local function Thousands(n)
  local s = tostring(math.floor(n or 0))
  local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
  return (out:gsub("^%.", ""))
end

local function Km(yards)
  return string.format("%.1f km", (yards or 0) * YARD_M / 1000)
end

local function Dur(sec)
  sec = math.floor(sec or 0)
  local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
  if d > 0 then return d .. L["d "] .. h .. "h" end
  if h > 0 then return h .. "h " .. m .. "m" end
  return m .. " min"
end

local function Gold(copper)
  local neg = copper < 0
  copper = math.abs(copper)
  if copper >= 1000000 then copper = copper - copper % 10000 end   -- 100 de oro o más: sin plata ni cobre
  local fn = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  local txt
  if fn then
    local ok, r = pcall(fn, copper)
    if ok and type(r) == "string" then txt = r end
  end
  txt = txt or (Thousands(math.floor(copper / 10000)) .. "|cffffd100g|r")
  return (neg and "-" or "") .. txt
end

------------------------------------------------------------
-- Pantalla
------------------------------------------------------------
local function Card(parent, x, y, w, h)
  local H = UI.H
  local c = CreateFrame("Frame", nil, parent)
  c:SetPoint("TOPLEFT", x, y)
  c:SetSize(w, h)
  local bg = H.Tex(c, "BACKGROUND", 0.12, 0.13, 0.16, 1)
  bg:SetAllPoints()
  local edge = H.Tex(c, "BORDER", 0.85, 0.65, 0.22, 0.35)
  edge:SetPoint("TOPLEFT")
  edge:SetPoint("TOPRIGHT")
  edge:SetHeight(1)
  return c
end

local function Metric(parent, x, y, w, label, r, g, b)
  local H = UI.H
  local c = Card(parent, x, y, w, 60)
  c.label = H.Text(c, 10, 0.7, 0.72, 0.76)
  c.label:SetPoint("TOPLEFT", 10, -9)
  c.label:SetText(label)
  c.value = H.Text(c, 17, r or 1, g or 1, b or 1)
  c.value:SetPoint("TOPLEFT", 10, -24)
  c.sub = H.Text(c, 9, 0.6, 0.62, 0.66)
  c.sub:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -3)
  return c
end

local function BuildStats()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("stats", true)
  H.Header(scr, L["Estadísticas"], "home")
  H.Scroll(scr)
  local c = scr.scroll.child
  local PAD = 10
  local CW = SW - PAD * 2

  -- pasos de hoy con barras de la semana
  local hero = Card(c, PAD, -8, CW, 150)
  local ht = H.Text(hero, 10, 0.7, 0.72, 0.76)
  ht:SetPoint("TOPLEFT", 12, -10)
  ht:SetText(L["Pasos hoy"])
  scr.steps = H.Text(hero, 30, 0.35, 0.9, 0.6)
  scr.steps:SetPoint("TOPLEFT", 12, -26)
  scr.stepsSub = H.Text(hero, 10, 0.75, 0.77, 0.8)
  scr.stepsSub:SetPoint("TOPLEFT", scr.steps, "BOTTOMLEFT", 0, -4)
  scr.bars = {}
  local BW, BH, GAP = 22, 46, 10
  local x0 = (CW - (7 * BW + 6 * GAP)) / 2
  for i = 1, 7 do
    local back = H.Tex(hero, "ARTWORK", 1, 1, 1, 0.06)
    back:SetSize(BW, BH)
    back:SetPoint("BOTTOMLEFT", x0 + (i - 1) * (BW + GAP), 22)
    local bar = H.Tex(hero, "OVERLAY", 0.35, 0.9, 0.6, 1)
    bar:SetWidth(BW)
    bar:SetPoint("BOTTOM", back, "BOTTOM")
    local day = H.Text(hero, 9, 0.6, 0.62, 0.66, "CENTER")
    day:SetPoint("TOP", back, "BOTTOM", 0, -3)
    scr.bars[i] = { bar = bar, day = day, h = BH }
  end

  -- tarjetas
  local HW = (CW - 8) / 2
  local y = -166
  scr.today = Metric(c, PAD, y, HW, L["Jugado hoy"], 0.55, 0.8, 1)
  scr.total = Metric(c, PAD + HW + 8, y, HW, L["Tiempo total"], 0.55, 0.8, 1)
  y = y - 68
  scr.gold = Metric(c, PAD, y, HW, L["Oro"], 1, 0.82, 0.25)
  scr.level = Metric(c, PAD + HW + 8, y, HW, L["Nivel"], 1, 0.82, 0.25)
  y = y - 68
  scr.quests = Metric(c, PAD, y, HW, L["Misiones hoy"], 1, 1, 1)
  scr.deaths = Metric(c, PAD + HW + 8, y, HW, L["Muertes hoy"], 1, 0.45, 0.45)
  y = y - 68

  -- resumen de la semana
  local wk = Card(c, PAD, y, CW, 118)
  local wt = H.Text(wk, 11, 0.85, 0.65, 0.22)
  wt:SetPoint("TOPLEFT", 12, -10)
  wt:SetText(L["Últimos 7 días"])
  scr.week = {}
  local labels = { L["Pasos"], L["Distancia montado"], L["Tiempo jugado"], L["Misiones"], L["Niveles subidos"] }
  for i, lb in ipairs(labels) do
    local l = H.Text(wk, 10, 0.75, 0.77, 0.8)
    l:SetPoint("TOPLEFT", 12, -14 - i * 18)
    l:SetText(lb)
    local v = H.Text(wk, 10, 1, 1, 1, "RIGHT")
    v:SetPoint("TOPRIGHT", -12, -14 - i * 18)
    scr.week[i] = v
  end
  y = y - 126
  local note = H.Text(c, 9, 0.55, 0.57, 0.6, "CENTER")
  note:SetWidth(CW)
  note:SetPoint("TOPLEFT", PAD, y - 2)
  note:SetText(L["Se cuenta mientras juegas con el addon. Los pasos son a pie; en montura, transporte o vehículo cuenta como distancia montado."])
  c:SetHeight(-y + 40)

  function scr:OnOpen()
    M:StatsRequestPlayed()
  end

  function scr:Refresh()
    local s = SDB()
    -- pasos
    local today = s.foot[Today()] or 0
    self.steps:SetText(Thousands(Steps(today)))
    self.stepsSub:SetText(Km(today) .. L[" a pie"] .. "  ·  " .. Km(s.ride[Today()] or 0) .. L[" montado"])
    local maxv = 1
    for i = 0, 6 do maxv = math.max(maxv, s.foot[Today(i)] or 0) end
    for i = 1, 7 do
      local off = 7 - i
      local v = s.foot[Today(off)] or 0
      local b = self.bars[i]
      b.bar:SetHeight(math.max(2, b.h * v / maxv))
      b.bar:SetVertexColor(off == 0 and 0.35 or 0.25, off == 0 and 0.9 or 0.6, off == 0 and 0.6 or 0.45, 1)
      local wd = tonumber(date("%w", time() - off * 86400)) + 1
      local dn = L[({ "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado" })[wd]]
      b.day:SetText((dn:match("^[%z\1-\127\194-\244][\128-\191]*") or ""):upper())
    end
    -- tiempo
    self.today.value:SetText(Dur(s.played[Today()] or 0))
    self.today.sub:SetText(L["Esta semana: "] .. Dur(Sum(s.played, 7)))
    if s.playedTotal then
      local extra = s.playedAt and (time() - s.playedAt) or 0
      self.total.value:SetText(Dur(s.playedTotal + extra))
      self.total.sub:SetText(L["En este nivel: "] .. Dur((s.playedLevel or 0) + extra))
    else
      self.total.value:SetText("...")
      self.total.sub:SetText(L["Consultando..."])
    end
    -- oro
    local money = GetMoney and GetMoney() or 0
    if IsSecret(money) then money = 0 end
    self.gold.value:SetText(Gold(money))
    local ago = MoneyWeekAgo(s)
    if ago then
      local diff = money - ago
      local col = diff >= 0 and "|cff55dd88+" or "|cffff6666"
      self.gold.sub:SetText(L["Semana: "] .. col .. Gold(diff) .. "|r")
    else
      self.gold.sub:SetText("")
    end
    -- nivel
    local lvl = UnitLevel("player") or 0
    if IsSecret(lvl) then lvl = 0 end
    self.level.value:SetText(tostring(lvl))
    local xp, xpMax = UnitXP("player"), UnitXPMax("player")
    if xp and xpMax and not IsSecret(xp) and not IsSecret(xpMax) and xpMax > 0 then
      self.level.sub:SetText(math.floor(xp * 100 / xpMax) .. L["% hasta el siguiente"])
    else
      self.level.sub:SetText("")
    end
    -- hoy
    self.quests.value:SetText(tostring(s.quests[Today()] or 0))
    self.quests.sub:SetText(L["Semana: "] .. Sum(s.quests, 7))
    self.deaths.value:SetText(tostring(s.deaths[Today()] or 0))
    self.deaths.sub:SetText(L["Semana: "] .. Sum(s.deaths, 7))
    -- semana
    local footW = Sum(s.foot, 7)
    self.week[1]:SetText(Thousands(Steps(footW)) .. "  (" .. Km(footW) .. ")")
    self.week[2]:SetText(Km(Sum(s.ride, 7)))
    self.week[3]:SetText(Dur(Sum(s.played, 7)))
    self.week[4]:SetText(tostring(Sum(s.quests, 7)))
    self.week[5]:SetText(tostring(Sum(s.levels, 7)))
  end

  -- se actualiza sola mientras la miras
  local acc = 0
  scr:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc >= 2 then acc = 0; self:Refresh() end
  end)
end

table.insert(UI.extra, BuildStats)
