-- Forever Mobile - Gnomeregan: juego en primera persona (motor de rayos, como los clásicos de los 90)
-- Gráficos propios en gnomeregan\ (paredes, enemigos, armas y objetos).
local ADDON, M = ...
local L = M.L
local UI = M.UI

local DIR = "Interface\\AddOns\\ForeverMobile\\gnomeregan\\"
local VIEW_W, VIEW_H = 276, 210
local COLS = 138                          -- tiras verticales de 2 píxeles
local COLW = VIEW_W / COLS
local FOV = math.rad(66)
local PLANE = math.tan(FOV / 2)

------------------------------------------------------------
-- Niveles: # metal  P tuberías  G engranajes  R rejilla  Y peligro  C cueva  D puerta  X salida
--          S salida del jugador  T trogg  B robot  L leproso  h botiquín  a munición  k llave  b barril  l lámpara
------------------------------------------------------------
local LEVELS = {
  {
    name = "Talleres",
    map = {
      "################",
      "#S....#.....a.T#",
      "#.PP..D..PPPP..#",
      "#.Ph..#..P..P..#",
      "#.PPPPP..P.kP..#",
      "#.l......P..D..#",
      "####D#####..####",
      "#..T.....G.....#",
      "#.L......G..B..#",
      "#..bb....G.....#",
      "#..bb.a..R..h..#",
      "#........R.....#",
      "#####D######D###",
      "#l.........T...X",
      "#..T.......b..l#",
      "################",
    },
  },
  {
    name = "Cuevas de los troggs",
    map = {
      "CCCCCCCCCCCCCCCC",
      "CS..C....T....aC",
      "C...C..CC..CC..C",
      "C.h.D..C....C..C",
      "CCCCC..C.T..C.TC",
      "C......CCDCCC..C",
      "C.T.CC.........C",
      "C...Ca...T..CC.C",
      "CC.CC....CC.Ch.C",
      "C........CkT...C",
      "C.CCCCDCCCCCCC.C",
      "C.C..........C.C",
      "C.C.T..b..T..C.C",
      "C.Ca.........D.C",
      "C.CCCCCCCCCCCC.X",
      "CCCCCCCCCCCCCCCC",
    },
  },
  {
    name = "Núcleo de la ciudad",
    map = {
      "YYYYYYYYYYYYYYYY",
      "YS..G...B...G.aY",
      "Y...G.......G..Y",
      "Y.l.GGGDGGGGG..Y",
      "Y..............Y",
      "YRRRDRR..RRDRRRY",
      "Y.B...R..R...L.Y",
      "Y..h..R..R..a..Y",
      "Y.L...R..R..B..Y",
      "YRRRRRR..RRRRRRY",
      "Y......BB......Y",
      "Y.bb........bb.Y",
      "Y.......k......Y",
      "YGGGGGGDGGGGGGGY",
      "Y.l....T.L....lX",
      "YYYYYYYYYYYYYYYY",
    },
  },
}

local WALLS = { ["#"] = 1, P = 2, D = 3, X = 4, G = 5, R = 6, Y = 7, C = 8 }
-- columnas del atlas de sprites: fila 0 trogg, 1 robot, 2 leproso, 3 objetos
local ENEMY = {
  T = { row = 0, hp = 100, speed = 1.35, range = 1.0, dmg = 12, melee = true },
  B = { row = 1, hp = 80, speed = 0.95, range = 6.0, dmg = 7, melee = false },
  L = { row = 2, hp = 50, speed = 1.75, range = 0.9, dmg = 8, melee = true },
}
local ITEM = { h = 0, a = 1, k = 2, b = 3, l = 4 }

------------------------------------------------------------
-- Estado
------------------------------------------------------------
local G = { held = {} }

local function Best()
  M.db.games = M.db.games or {}
  M.db.games.best = M.db.games.best or {}
  return M.db.games.best
end

local function Solid(x, y)
  local row = G.grid[math.floor(y)]
  local v = row and row[math.floor(x)]
  return v == nil or v > 0
end

local function SolidThing(x, y)
  for _, s in ipairs(G.things) do
    if s.kind == "b" and math.abs(s.x - x) < 0.45 and math.abs(s.y - y) < 0.45 then return true end
  end
  return false
end

local function LoadLevel(n)
  local lv = LEVELS[n]
  G.level, G.grid, G.things, G.enemies = n, {}, {}, {}
  G.key, G.msg, G.msgT = false, L[lv.name], 2.5
  G.shots = {}
  for y, row in ipairs(lv.map) do
    G.grid[y] = {}
    for x = 1, #row do
      local ch = row:sub(x, x)
      G.grid[y][x] = WALLS[ch] or 0
      local cx, cy = x + 0.5, y + 0.5
      if ch == "S" then
        G.px, G.py, G.ang = cx, cy, 0
        -- mira hacia el primer hueco libre
        for _, a in ipairs({ 0, math.pi / 2, math.pi, -math.pi / 2 }) do
          local nx, ny = math.floor(cx + math.cos(a)), math.floor(cy + math.sin(a))
          if lv.map[ny] and not WALLS[lv.map[ny]:sub(nx, nx)] then G.ang = a; break end
        end
      elseif ENEMY[ch] then
        local e = ENEMY[ch]
        G.enemies[#G.enemies + 1] = { kind = ch, x = cx, y = cy, hp = e.hp, state = "idle", cd = 0, anim = 0, hurt = 0, def = e }
      elseif ITEM[ch] then
        G.things[#G.things + 1] = { kind = ch, x = cx, y = cy }
      end
    end
  end
end

local function NewGame()
  G.hp, G.ammo, G.weapon = 100, 10, 2
  G.time, G.over, G.won, G.paused = 0, false, false, false
  G.cd, G.fireT, G.flash, G.bob = 0, 0, 0, 0
  LoadLevel(1)
end

------------------------------------------------------------
-- Rayos
------------------------------------------------------------
local depth = {}

local function CastRay(ra)
  local dx, dy = math.cos(ra), math.sin(ra)
  local mx, my = math.floor(G.px), math.floor(G.py)
  local ddx = dx ~= 0 and math.abs(1 / dx) or 1e9
  local ddy = dy ~= 0 and math.abs(1 / dy) or 1e9
  local sx, sy = dx > 0 and 1 or -1, dy > 0 and 1 or -1
  local tx = (dx > 0 and (mx + 1 - G.px) or (G.px - mx)) * ddx
  local ty = (dy > 0 and (my + 1 - G.py) or (G.py - my)) * ddy
  local side, wall = 0, 1
  for _ = 1, 64 do
    if tx < ty then tx = tx + ddx; mx = mx + sx; side = 0
    else ty = ty + ddy; my = my + sy; side = 1 end
    local row = G.grid[my]
    local v = row and row[mx]
    if v == nil then wall = 1; break end
    if v > 0 then wall = v; break end
  end
  local dist = side == 0 and (tx - ddx) or (ty - ddy)
  local hit = side == 0 and (G.py + dist * dy) or (G.px + dist * dx)
  local u = hit - math.floor(hit)
  if (side == 0 and dx < 0) or (side == 1 and dy > 0) then u = 1 - u end
  return dist, wall, side, u
end

-- ¿hay pared entre dos puntos?
local function Sight(x0, y0, x1, y1)
  local d = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  local n = math.ceil(d / 0.15)
  for i = 1, n - 1 do
    local t = i / n
    if Solid(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t) then return false end
  end
  return true
end

------------------------------------------------------------
-- Juego
------------------------------------------------------------
local function Say(txt, t)
  G.msg, G.msgT = txt, t or 2
end

local function Hurt(n)
  if G.over then return end
  G.hp = math.max(0, G.hp - n)
  G.flash = 0.35
  if G.hp <= 0 then
    G.over = true
    Say(L["Has caído en Gnomeregan"] .. "\n\n" .. L["Pulsa USAR para reintentar el nivel"], 999)
  end
end

local function TryMove(nx, ny)
  local r = 0.22
  if not Solid(nx + (nx > G.px and r or -r), G.py) and not SolidThing(nx, G.py) then G.px = nx end
  if not Solid(G.px, ny + (ny > G.py and r or -r)) and not SolidThing(G.px, ny) then G.py = ny end
end

local function Use()
  if G.over then
    if G.won then NewGame() return end
    local lv = G.level
    G.hp, G.ammo, G.over = 100, math.max(G.ammo, 12), false
    LoadLevel(lv)
    return
  end
  local cx, cy = G.px + math.cos(G.ang) * 0.9, G.py + math.sin(G.ang) * 0.9
  local gx, gy = math.floor(cx), math.floor(cy)
  local v = G.grid[gy] and G.grid[gy][gx]
  if v == 3 then
    G.grid[gy][gx] = 0
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPEN) end
  elseif v == 4 then
    if not G.key then
      Say(L["Necesitas la llave para salir"])
    elseif G.level < #LEVELS then
      LoadLevel(G.level + 1)
    else
      G.over, G.won = true, true
      local t = math.floor(G.time)
      local b = Best()
      local rec = not b.gnome or t < b.gnome
      if rec then b.gnome = t end
      Say(L["¡Has escapado de Gnomeregan!"] .. "\n" .. string.format("%d:%02d", math.floor(t / 60), t % 60) ..
        (rec and ("\n" .. L["¡Nuevo récord!"]) or "") .. "\n\n" .. L["Pulsa USAR para jugar otra vez"], 999)
    end
  end
end

-- el enemigo más cercano en la dirección 'ang' (sin pared delante) y su distancia
local function Target(ang, reach)
  local wall = CastRay(ang)
  local best, bestD
  for _, e in ipairs(G.enemies) do
    if e.state ~= "dead" then
      local dx, dy = e.x - G.px, e.y - G.py
      local d = math.sqrt(dx * dx + dy * dy)
      local rel = math.atan2(dy, dx) - ang
      rel = (rel + math.pi) % (2 * math.pi) - math.pi
      local half = math.atan(0.32 / math.max(d, 0.1))
      if math.abs(rel) < half and d < reach and d < wall + 0.3 and (not bestD or d < bestD) then best, bestD = e, d end
    end
  end
  return best, bestD
end

local function Damage(e, n)
  e.hp = e.hp - n
  e.hurt = 0.2
  e.state = e.hp <= 0 and "dead" or "chase"
end

local function Shoot()
  if G.over or G.cd > 0 then return end
  if G.weapon == 2 and G.ammo <= 0 then
    Say(L["No te quedan llaves para lanzar: pulsa 1 para golpear"], 1.5)
    G.cd = 0.4
    return
  end
  G.fireT = 0.15
  if G.weapon == 1 then
    -- llave inglesa: golpe cuerpo a cuerpo
    G.cd = 0.45
    local e = Target(G.ang, 1.35)
    if e then Damage(e, 34 + math.random(0, 10)) end
  else
    -- mano: lanza una llave inglesa que vuela girando
    G.cd = 0.5
    G.fireT = 0.25
    G.ammo = G.ammo - 1
    G.shots[#G.shots + 1] = { x = G.px + math.cos(G.ang) * 0.3, y = G.py + math.sin(G.ang) * 0.3,
      dx = math.cos(G.ang), dy = math.sin(G.ang), t = 0, shot = true }
  end
end

-- llaves en el aire: avanzan, chocan con paredes o enemigos
local function UpdateShots(dt)
  for i = #G.shots, 1, -1 do
    local sh = G.shots[i]
    local hit = false
    for _ = 1, 3 do                      -- en pasos cortos para no atravesar a nadie
      sh.x, sh.y = sh.x + sh.dx * 9 * dt / 3, sh.y + sh.dy * 9 * dt / 3
      if Solid(sh.x, sh.y) or SolidThing(sh.x, sh.y) then hit = true break end
      for _, e in ipairs(G.enemies) do
        if e.state ~= "dead" and math.abs(e.x - sh.x) < 0.35 and math.abs(e.y - sh.y) < 0.35 then
          Damage(e, 38 + math.random(0, 12))
          hit = true
          break
        end
      end
      if hit then break end
    end
    sh.t = sh.t + dt
    if hit or sh.t > 2.5 then table.remove(G.shots, i) end
  end
end

local function UpdateEnemies(dt)
  for _, e in ipairs(G.enemies) do
    if e.state ~= "dead" then
      e.anim = e.anim + dt
      e.hurt = math.max(0, e.hurt - dt)
      e.cd = math.max(0, e.cd - dt)
      local dx, dy = G.px - e.x, G.py - e.y
      local d = math.sqrt(dx * dx + dy * dy)
      local see = d < 10 and Sight(e.x, e.y, G.px, G.py)
      if e.state == "idle" and see then e.state = "chase" end
      if e.state == "chase" and not G.over then
        local def = e.def
        if d <= def.range and (def.melee or see) then
          if e.cd <= 0 then
            e.cd = 1.2
            e.attack = 0.3
            if def.melee or math.random() < 0.7 then Hurt(def.dmg) end
          end
        elseif e.hurt <= 0 then
          local step = def.speed * dt
          local nx, ny = e.x + dx / d * step, e.y + dy / d * step
          if not Solid(nx, e.y) then e.x = nx end
          if not Solid(e.x, ny) then e.y = ny end
        end
      end
      e.attack = math.max(0, (e.attack or 0) - dt)
    end
  end
end

local function PickUp()
  for i = #G.things, 1, -1 do
    local s = G.things[i]
    if s.kind ~= "b" and s.kind ~= "l" and math.abs(s.x - G.px) < 0.55 and math.abs(s.y - G.py) < 0.55 then
      local take = true
      if s.kind == "h" then
        if G.hp >= 100 then take = false else G.hp = math.min(100, G.hp + 25); Say(L["+25 de salud"], 1.2) end
      elseif s.kind == "a" then
        G.ammo = G.ammo + 6; Say(L["+6 llaves para lanzar"], 1.2)
      elseif s.kind == "k" then
        G.key = true; Say(L["¡Llave! Busca la puerta verde de salida"], 2)
      end
      if take then table.remove(G.things, i) end
    end
  end
end

local function Step(dt)
  if G.paused or not G.grid then return end
  G.msgT = math.max(0, (G.msgT or 0) - dt)
  G.flash = math.max(0, G.flash - dt)
  G.fireT = math.max(0, G.fireT - dt)
  G.cd = math.max(0, G.cd - dt)
  if G.over then return end
  G.time = G.time + dt
  local h = G.held
  local turn = ((h.right and 1 or 0) - (h.left and 1 or 0)) * 2.6 * dt
  G.ang = G.ang + turn
  local fwd = (h.fwd and 1 or 0) - (h.back and 1 or 0)
  local str = (h.sright and 1 or 0) - (h.sleft and 1 or 0)
  if fwd ~= 0 or str ~= 0 then
    local sp = 2.8 * dt
    local c, s = math.cos(G.ang), math.sin(G.ang)
    TryMove(G.px + (c * fwd - s * str) * sp, G.py + (s * fwd + c * str) * sp)
    G.bob = G.bob + dt * 9
  end
  if h.fire then Shoot() end
  PickUp()
  UpdateShots(dt)
  UpdateEnemies(dt)
end

------------------------------------------------------------
-- Pantalla
------------------------------------------------------------
local function BuildGnome()
  local H = UI.H
  local scr = H.NewScreen("g_gnome", true)
  H.Header(scr, L["Gnomeregan"], "games")
  local top = -H.HEADER

  local view = CreateFrame("Frame", nil, scr)
  view:SetPoint("TOPLEFT", 0, top)
  view:SetSize(VIEW_W, VIEW_H)
  view:SetClipsChildren(true)
  local bg = view:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  pcall(bg.SetTexture, bg, DIR .. "fondo", "CLAMP", "CLAMP", "NEAREST")

  local cols = {}
  for c = 1, COLS do
    local t = view:CreateTexture(nil, "BORDER")
    pcall(t.SetTexture, t, DIR .. "paredes", "CLAMP", "CLAMP", "NEAREST")
    t:SetWidth(COLW)
    cols[c] = t
  end

  local spr = {}
  for i = 1, 16 do
    local t = view:CreateTexture(nil, "ARTWORK")
    pcall(t.SetTexture, t, DIR .. "sprites", "CLAMP", "CLAMP", "NEAREST")
    t:Hide()
    spr[i] = t
  end

  local gun = view:CreateTexture(nil, "OVERLAY")
  pcall(gun.SetTexture, gun, DIR .. "armas", "CLAMP", "CLAMP", "NEAREST")
  gun:SetSize(128, 128)
  local cross = view:CreateTexture(nil, "OVERLAY")
  cross:SetColorTexture(1, 1, 1, 0.5)
  cross:SetSize(2, 2)
  cross:SetPoint("CENTER")
  local red = view:CreateTexture(nil, "OVERLAY", nil, 7)
  red:SetAllPoints()
  red:SetColorTexture(0.8, 0, 0, 0)
  local msg = H.Text(view, 13, 1, 0.9, 0.5, "CENTER", "OUTLINE")
  msg:SetPoint("CENTER", 0, 20)
  msg:SetWidth(VIEW_W - 20)

  -- marcador
  local hud = CreateFrame("Frame", nil, scr)
  hud:SetPoint("TOPLEFT", 0, top - VIEW_H)
  hud:SetSize(VIEW_W, 38)
  local hb = H.Tex(hud, "BACKGROUND", 0.16, 0.12, 0.08, 1)
  hb:SetAllPoints()
  local hl = H.Tex(hud, "BORDER", 0.85, 0.65, 0.22, 1)
  hl:SetPoint("TOPLEFT")
  hl:SetPoint("TOPRIGHT")
  hl:SetHeight(2)
  local function Field(i, label, r, g, b)
    local x = 8 + (i - 1) * 54
    local t = H.Text(hud, 8, 0.7, 0.66, 0.58)
    t:SetPoint("TOPLEFT", x, -5)
    t:SetText(label)
    local v = H.Text(hud, 14, r, g, b)
    v:SetPoint("TOPLEFT", x, -17)
    return v
  end
  local hpV = Field(1, L["SALUD"], 1, 0.35, 0.35)
  local amV = Field(2, L["MUNICIÓN"], 1, 0.85, 0.35)
  local kyV = Field(3, L["LLAVE"], 0.6, 0.85, 1)
  local lvV = Field(4, L["NIVEL"], 0.85, 0.85, 0.85)
  local tmV = Field(5, L["TIEMPO"], 0.85, 0.85, 0.85)

  -- botones (se mantienen pulsados)
  local function Hold(label, x, y, w, key, r, g, b)
    local btn = H.Button(scr, w, 34, label, r or 0.2, g or 0.22, b or 0.27, 12)
    btn:SetPoint("TOPLEFT", x, y)
    btn:SetScript("OnMouseDown", function() G.held[key] = true end)
    btn:SetScript("OnMouseUp", function() G.held[key] = nil end)
    btn:SetScript("OnHide", function() G.held[key] = nil end)
    return btn
  end
  local by = top - VIEW_H - 44
  local w3 = (VIEW_W - 24) / 3
  Hold(L["<< Girar"], 8, by, w3, "left")
  Hold("^", 12 + w3, by, w3, "fwd")
  Hold(L["Girar >>"], 16 + 2 * w3, by, w3, "right")
  Hold("<", 8, by - 38, w3, "sleft")
  Hold("v", 12 + w3, by - 38, w3, "back")
  Hold(">", 16 + 2 * w3, by - 38, w3, "sright")
  Hold(L["ATACAR"], 8, by - 76, w3, "fire", 0.55, 0.12, 0.32)
  local use = H.Button(scr, w3, 34, L["USAR"], 0.15, 0.4, 0.3, 12)
  use:SetPoint("TOPLEFT", 12 + w3, by - 76)
  use:SetScript("OnClick", Use)
  local wpn = H.Button(scr, w3, 34, L["ARMA"], 0.3, 0.26, 0.15, 12)
  wpn:SetPoint("TOPLEFT", 16 + 2 * w3, by - 76)
  wpn:SetScript("OnClick", function() G.weapon = G.weapon == 1 and 2 or 1 end)
  local tip = H.Text(scr, 9, 0.55, 0.57, 0.6, "CENTER")
  tip:SetPoint("TOP", 0, by - 116)
  tip:SetWidth(VIEW_W - 16)
  tip:SetText(L["W/S avanzar · A/D de lado · Q/E o flechas girar · espacio atacar · F usar · 1 golpear / 2 lanzar · P pausa"])

  -- teclado (las teclas del juego no mueven a tu personaje mientras juegas)
  local KEYS = { W = "fwd", UP = "fwd", S = "back", DOWN = "back", A = "sleft", D = "sright",
    Q = "left", LEFT = "left", E = "right", RIGHT = "right", SPACE = "fire" }
  scr:SetScript("OnKeyDown", function(self, key)
    local used = true
    if KEYS[key] then G.held[KEYS[key]] = true
    elseif key == "F" or key == "ENTER" then Use()
    elseif key == "1" then G.weapon = 1
    elseif key == "2" then G.weapon = 2
    elseif key == "P" then G.paused = not G.paused; Say(G.paused and L["Pausa"] or "", G.paused and 999 or 0)
    else used = false end
    pcall(self.SetPropagateKeyboardInput, self, not used)
  end)
  scr:SetScript("OnKeyUp", function(self, key)
    if KEYS[key] then G.held[KEYS[key]] = nil end
  end)
  scr:HookScript("OnShow", function(self)
    if not InCombatLockdown() then
      pcall(self.SetPropagateKeyboardInput, self, true)
      self:EnableKeyboard(true)
    end
  end)
  scr:HookScript("OnHide", function(self)
    wipe(G.held)
    if G.grid and not G.over then G.paused = true; Say(L["Pausa"], 999) end
    if not InCombatLockdown() then self:EnableKeyboard(false) end
  end)
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_REGEN_DISABLED")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then scr:EnableKeyboard(false); wipe(G.held)
    elseif scr:IsShown() then pcall(scr.SetPropagateKeyboardInput, scr, true); scr:EnableKeyboard(true) end
  end)

  -- dibujo
  local order = {}
  local function Draw()
    -- paredes
    for c = 1, COLS do
      local camx = 2 * (c - 0.5) / COLS - 1
      local ra = G.ang + math.atan(camx * PLANE)
      local dist, wall, side, u = CastRay(ra)
      dist = dist * math.cos(ra - G.ang)
      if dist < 0.05 then dist = 0.05 end
      depth[c] = dist
      local hgt = VIEW_H / dist
      local t = cols[c]
      local u0 = ((wall - 1) * 64 + math.min(63, math.floor(u * 64))) / 512
      local v0, v1, hh = 0, 1, hgt
      if hgt > VIEW_H then
        local f = VIEW_H / hgt
        v0, v1, hh = 0.5 - f / 2, 0.5 + f / 2, VIEW_H
      end
      t:SetTexCoord(u0, u0 + 1 / 512, v0, v1)
      t:SetHeight(hh)
      t:ClearAllPoints()
      t:SetPoint("LEFT", view, "LEFT", (c - 1) * COLW, 0)
      local k = math.max(0.22, 1 - dist / 11) * (side == 1 and 0.78 or 1)
      t:SetVertexColor(k, k, k)
    end
    -- sprites (enemigos y objetos), de lejos a cerca
    wipe(order)
    for _, e in ipairs(G.enemies) do order[#order + 1] = e end
    for _, s in ipairs(G.things) do order[#order + 1] = s end
    for _, s in ipairs(G.shots) do order[#order + 1] = s end
    for _, o in ipairs(order) do
      local dx, dy = o.x - G.px, o.y - G.py
      o.d = math.sqrt(dx * dx + dy * dy)
      local rel = math.atan2(dy, dx) - G.ang
      o.rel = (rel + math.pi) % (2 * math.pi) - math.pi
    end
    table.sort(order, function(a, b) return a.d > b.d end)
    local n = 0
    for _, o in ipairs(order) do
      if math.abs(o.rel) < FOV / 2 + 0.4 and o.d > 0.15 and n < #spr then
        local pd = o.d * math.cos(o.rel)
        if pd > 0.1 then
          local sx = (0.5 + math.tan(o.rel) / PLANE / 2) * VIEW_W
          local size = VIEW_H / pd * (o.def and 0.95 or (o.shot and 0.3 or 0.7))
          local floorY = VIEW_H / 2 + (VIEW_H / pd) / 2
          if o.shot then floorY = VIEW_H / 2 + size * 0.7 end      -- vuela a la altura de los ojos
          local x0, x1 = sx - size / 2, sx + size / 2
          -- recorte por paredes: primera y última tira visibles
          local c0, c1 = math.max(1, math.floor(x0 / COLW) + 1), math.min(COLS, math.floor(x1 / COLW) + 1)
          local first, last
          for c = c0, c1 do
            if (depth[c] or 0) > pd then first = first or c; last = c end
          end
          if first then
            n = n + 1
            local t = spr[n]
            local col, row
            if o.def then
              row = o.def.row
              if o.state == "dead" then col = 4
              elseif o.hurt > 0 then col = 3
              elseif (o.attack or 0) > 0 then col = 2
              else col = (math.floor(o.anim / 0.28) % 2) end
            elseif o.shot then
              row, col = 3, 5 + math.floor(o.t * 14) % 3
            else
              row, col = 3, ITEM[o.kind]
            end
            local vx0 = math.max(x0, (first - 1) * COLW)
            local vx1 = math.min(x1, last * COLW)
            local fu0 = (vx0 - x0) / size
            local fu1 = (vx1 - x0) / size
            local y0, y1 = floorY - size, floorY
            local fv0, fv1 = 0, 1
            if y0 < 0 then fv0 = -y0 / size; y0 = 0 end
            if y1 > VIEW_H then fv1 = 1 - (y1 - VIEW_H) / size; y1 = VIEW_H end
            t:SetTexCoord((col + fu0) * 64 / 512, (col + fu1) * 64 / 512, (row + fv0) * 64 / 256, (row + fv1) * 64 / 256)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", view, "TOPLEFT", vx0, -y0)
            t:SetSize(math.max(1, vx1 - vx0), math.max(1, y1 - y0))
            local k = math.max(0.3, 1 - o.d / 11)
            t:SetVertexColor(k, k, k)
            t:SetDrawLayer("ARTWORK", math.min(7, n - 9))
            t:Show()
          end
        end
      end
    end
    for i = n + 1, #spr do spr[i]:Hide() end
    -- arma
    local frame = (G.weapon - 1) * 2 + ((G.fireT > 0) and 1 or 0)
    gun:SetTexCoord(frame * 128 / 512, (frame + 1) * 128 / 512, 0, 1)
    gun:ClearAllPoints()
    gun:SetPoint("BOTTOM", view, "BOTTOM", 64 + math.sin(G.bob) * 4, -6 + math.abs(math.cos(G.bob)) * 4)
    red:SetColorTexture(0.8, 0, 0, G.flash * 1.2)
    msg:SetText((G.msgT or 0) > 0 and G.msg or "")
    -- marcador
    hpV:SetText(G.hp .. "%")
    amV:SetText(G.ammo)
    kyV:SetText(G.key and L["Sí"] or "-")
    lvV:SetText(G.level .. "/" .. #LEVELS)
    tmV:SetText(string.format("%d:%02d", math.floor(G.time / 60), math.floor(G.time % 60)))
  end

  scr:SetScript("OnUpdate", function(_, el)
    if not G.grid then return end
    Step(math.min(el, 0.05))
    Draw()
  end)

  function scr:Refresh()
    if not G.grid then NewGame() end
    if G.paused then G.paused = false; G.msgT = 0 end
    Draw()
  end
end

M.GnomeGame = G
table.insert(UI.extra, BuildGnome)
