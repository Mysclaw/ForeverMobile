-- Forever Mobile - Juegos: Bloques (piezas que caen), Buscaminas y Serpiente
-- Se juegan con los botones de la pantalla o con el teclado (flechas / WASD) mientras el juego está abierto.
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "Juegos", "Interface\\Icons\\INV_Misc_Dice_02", "games" })

local function GDB()
  M.db.games = M.db.games or {}
  M.db.games.best = M.db.games.best or {}
  return M.db.games
end

local function Best(game, value, lowerIsBetter)
  local b = GDB().best
  local old = b[game]
  if value and (old == nil or (lowerIsBetter and value < old) or (not lowerIsBetter and value > old)) then
    b[game] = value
    return true
  end
  return false
end

------------------------------------------------------------
-- Teclado: solo se quedan las teclas del juego; el resto (moverse, Esc...) siguen yendo a WoW.
-- En combate WoW no deja tocar el teclado desde un addon: entonces se juega con los botones.
------------------------------------------------------------
local function KeyCatcher(scr, handler)
  scr:SetScript("OnKeyDown", function(self, key)
    local used = handler(key)
    pcall(self.SetPropagateKeyboardInput, self, not used)
  end)
  scr:HookScript("OnShow", function(self)
    if not InCombatLockdown() then
      pcall(self.SetPropagateKeyboardInput, self, true)
      self:EnableKeyboard(true)
    end
  end)
  scr:HookScript("OnHide", function(self)
    if not InCombatLockdown() then self:EnableKeyboard(false) end
  end)
end

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function(_, event)
  for _, n in ipairs({ "g_blocks", "g_snake" }) do
    local scr = UI.screens and UI.screens[n]
    if scr then
      if event == "PLAYER_REGEN_DISABLED" then
        scr:EnableKeyboard(false)
      elseif scr:IsShown() then
        pcall(scr.SetPropagateKeyboardInput, scr, true)
        scr:EnableKeyboard(true)
      end
    end
  end
end)

local function Key(key, ...)
  for i = 1, select("#", ...) do
    if key == select(i, ...) then return true end
  end
  return false
end

------------------------------------------------------------
-- Bloques
------------------------------------------------------------
local BCOLS, BROWS, BCELL = 10, 20, 16
local PIECES = {
  I = { color = { 0.2, 0.85, 0.95 }, cells = { { 0, 1 }, { 1, 1 }, { 2, 1 }, { 3, 1 } }, size = 4 },
  O = { color = { 0.95, 0.85, 0.2 }, cells = { { 1, 0 }, { 2, 0 }, { 1, 1 }, { 2, 1 } }, size = 4 },
  T = { color = { 0.7, 0.35, 0.9 }, cells = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, size = 3 },
  S = { color = { 0.35, 0.85, 0.35 }, cells = { { 1, 0 }, { 2, 0 }, { 0, 1 }, { 1, 1 } }, size = 3 },
  Z = { color = { 0.9, 0.3, 0.3 }, cells = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } }, size = 3 },
  J = { color = { 0.3, 0.45, 0.95 }, cells = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, size = 3 },
  L = { color = { 0.95, 0.6, 0.2 }, cells = { { 2, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, size = 3 },
}
local ORDER = { "I", "O", "T", "S", "Z", "J", "L" }

local function Rotate(cells, size)
  local out = {}
  for i, c in ipairs(cells) do out[i] = { size - 1 - c[2], c[1] } end
  return out
end

local function BuildBlocks()
  local H = UI.H
  local scr = H.NewScreen("g_blocks", true)
  H.Header(scr, L["Bloques"], "games")
  local top = -(H.HEADER + 6)
  local X0 = 8

  local frame = H.Tex(scr, "BACKGROUND", 0.85, 0.65, 0.22, 0.6)
  frame:SetPoint("TOPLEFT", X0 - 2, top + 2)
  frame:SetSize(BCOLS * BCELL + 4, BROWS * BCELL + 4)
  local cells = {}
  for r = 1, BROWS do
    cells[r] = {}
    for c = 1, BCOLS do
      local t = H.Tex(scr, "ARTWORK", 0.1, 0.1, 0.13, 1)
      t:SetSize(BCELL - 1, BCELL - 1)
      t:SetPoint("TOPLEFT", X0 + (c - 1) * BCELL, top - (r - 1) * BCELL)
      cells[r][c] = t
    end
  end

  -- panel derecho
  local PX = X0 + BCOLS * BCELL + 12
  local function Label(y, txt)
    local t = H.Text(scr, 10, 0.7, 0.72, 0.76)
    t:SetPoint("TOPLEFT", PX, y)
    t:SetText(txt)
    local v = H.Text(scr, 15, 1, 1, 1)
    v:SetPoint("TOPLEFT", PX, y - 13)
    return v
  end
  local nt = H.Text(scr, 10, 0.7, 0.72, 0.76)
  nt:SetPoint("TOPLEFT", PX, top)
  nt:SetText(L["Siguiente"])
  local prev = {}
  for r = 1, 4 do
    prev[r] = {}
    for c = 1, 4 do
      local t = H.Tex(scr, "ARTWORK", 0.1, 0.1, 0.13, 1)
      t:SetSize(13, 13)
      t:SetPoint("TOPLEFT", PX + (c - 1) * 14, top - 16 - (r - 1) * 14)
      prev[r][c] = t
    end
  end
  local scoreV = Label(top - 80, L["Puntos"])
  local linesV = Label(top - 116, L["Líneas"])
  local levelV = Label(top - 152, L["Nivel"])
  local bestV = Label(top - 188, L["Récord"])

  local pause = H.Button(scr, 80, 24, L["Pausa"], 0.25, 0.25, 0.3, 11)
  pause:SetPoint("TOPLEFT", PX, top - 236)
  local restart = H.Button(scr, 80, 24, L["Nueva"], 0.55, 0.12, 0.32, 11)
  restart:SetPoint("TOPLEFT", PX, top - 266)

  local msg = H.Text(scr, 14, 1, 0.85, 0.4, "CENTER")
  msg:SetPoint("CENTER", scr, "TOPLEFT", X0 + BCOLS * BCELL / 2, top - BROWS * BCELL / 2)
  msg:SetWidth(BCOLS * BCELL - 10)

  -- estado
  local g = {}
  local function Empty()
    g.board = {}
    for r = 1, BROWS do g.board[r] = {} end
  end

  local bag = {}
  local function NextKind()
    if #bag == 0 then
      for _, k in ipairs(ORDER) do bag[#bag + 1] = k end
      for i = #bag, 2, -1 do
        local j = math.random(i)
        bag[i], bag[j] = bag[j], bag[i]
      end
    end
    return table.remove(bag)
  end

  local function Fits(cellsList, px, py)
    for _, c in ipairs(cellsList) do
      local x, y = px + c[1], py + c[2]
      if x < 1 or x > BCOLS or y > BROWS then return false end
      if y >= 1 and g.board[y][x] then return false end
    end
    return true
  end

  local function Spawn()
    local kind = g.next or NextKind()
    g.next = NextKind()
    local p = PIECES[kind]
    g.piece = { kind = kind, cells = p.cells, size = p.size, x = 4, y = 0 }
    if not Fits(g.piece.cells, g.piece.x, g.piece.y) then
      g.over = true
      local rec = Best("blocks", g.score)
      msg:SetText(L["Fin de la partida"] .. "\n" .. g.score .. L[" puntos"] .. (rec and ("\n" .. L["¡Nuevo récord!"]) or ""))
    end
  end

  local function Interval()
    return math.max(0.08, 0.8 - (g.level - 1) * 0.07)
  end

  local function Lock()
    local p = PIECES[g.piece.kind]
    for _, c in ipairs(g.piece.cells) do
      local x, y = g.piece.x + c[1], g.piece.y + c[2]
      if y >= 1 then g.board[y][x] = p.color end
    end
    -- líneas completas
    local cleared, r = 0, BROWS
    while r >= 1 do
      local full = true
      for c = 1, BCOLS do if not g.board[r][c] then full = false; break end end
      if full then
        table.remove(g.board, r)
        table.insert(g.board, 1, {})
        cleared = cleared + 1
      else
        r = r - 1
      end
    end
    if cleared > 0 then
      g.lines = g.lines + cleared
      g.score = g.score + ({ 100, 300, 500, 800 })[cleared] * g.level
      g.level = math.floor(g.lines / 10) + 1
    end
    Spawn()
  end

  local function Draw()
    for r = 1, BROWS do
      for c = 1, BCOLS do
        local col = g.board[r][c]
        if col then cells[r][c]:SetColorTexture(col[1], col[2], col[3], 1)
        else cells[r][c]:SetColorTexture(0.1, 0.1, 0.13, 1) end
      end
    end
    if g.piece and not g.over then
      local p = PIECES[g.piece.kind]
      -- sombra: dónde caería
      local gy = g.piece.y
      while Fits(g.piece.cells, g.piece.x, gy + 1) do gy = gy + 1 end
      for _, c in ipairs(g.piece.cells) do
        local x, y = g.piece.x + c[1], gy + c[2]
        if y >= 1 then cells[y][x]:SetColorTexture(p.color[1], p.color[2], p.color[3], 0.25) end
      end
      for _, c in ipairs(g.piece.cells) do
        local x, y = g.piece.x + c[1], g.piece.y + c[2]
        if y >= 1 then cells[y][x]:SetColorTexture(p.color[1], p.color[2], p.color[3], 1) end
      end
    end
    for r = 1, 4 do for c = 1, 4 do prev[r][c]:SetColorTexture(0.1, 0.1, 0.13, 1) end end
    if g.next then
      local p = PIECES[g.next]
      for _, c in ipairs(p.cells) do
        prev[c[2] + 1][c[1] + 1]:SetColorTexture(p.color[1], p.color[2], p.color[3], 1)
      end
    end
    scoreV:SetText(g.score)
    linesV:SetText(g.lines)
    levelV:SetText(g.level)
    bestV:SetText(GDB().best.blocks or 0)
    if not g.over then msg:SetText(g.paused and L["Pausa"] or "") end
    pause.text:SetText(g.paused and L["Seguir"] or L["Pausa"])
  end

  local function New()
    Empty()
    bag = {}
    g.next = nil
    g.score, g.lines, g.level = 0, 0, 1
    g.over, g.paused, g.acc = false, false, 0
    Spawn()
    Draw()
  end

  local function Move(dx)
    if g.over or g.paused then return end
    if Fits(g.piece.cells, g.piece.x + dx, g.piece.y) then g.piece.x = g.piece.x + dx; Draw() end
  end
  local function Turn()
    if g.over or g.paused or g.piece.kind == "O" then return end
    local rc = Rotate(g.piece.cells, g.piece.size)
    for _, kick in ipairs({ 0, -1, 1, -2, 2 }) do
      if Fits(rc, g.piece.x + kick, g.piece.y) then
        g.piece.cells, g.piece.x = rc, g.piece.x + kick
        Draw()
        return
      end
    end
  end
  local function Down(points)
    if g.over or g.paused then return end
    if Fits(g.piece.cells, g.piece.x, g.piece.y + 1) then
      g.piece.y = g.piece.y + 1
      g.score = g.score + (points or 0)
    else
      Lock()
    end
    g.acc = 0
    Draw()
  end
  local function Drop()
    if g.over or g.paused then return end
    while Fits(g.piece.cells, g.piece.x, g.piece.y + 1) do
      g.piece.y = g.piece.y + 1
      g.score = g.score + 2
    end
    Lock()
    g.acc = 0
    Draw()
  end
  local function Pause()
    if g.over then return end
    g.paused = not g.paused
    Draw()
  end

  pause:SetScript("OnClick", Pause)
  restart:SetScript("OnClick", New)

  -- controles táctiles
  local by = top - BROWS * BCELL - 10
  local labels = { { "<", function() Move(-1) end }, { ">", function() Move(1) end }, { L["Girar"], Turn },
    { L["Bajar"], function() Down(1) end }, { L["Caer"], Drop } }
  local bw = (H.SW - 16 - 4 * 6) / 5
  for i, b in ipairs(labels) do
    local btn = H.Button(scr, bw, 38, b[1], 0.2, 0.22, 0.27, 12)
    btn:SetPoint("TOPLEFT", 8 + (i - 1) * (bw + 6), by)
    btn:SetScript("OnClick", b[2])
  end

  KeyCatcher(scr, function(key)
    if g.over then
      if Key(key, "ENTER", "SPACE") then New(); return true end
      return false
    end
    if Key(key, "LEFT", "A") then Move(-1)
    elseif Key(key, "RIGHT", "D") then Move(1)
    elseif Key(key, "UP", "W", "X") then Turn()
    elseif Key(key, "DOWN", "S") then Down(1)
    elseif Key(key, "SPACE") then Drop()
    elseif Key(key, "P") then Pause()
    else return false end
    return true
  end)

  scr:SetScript("OnUpdate", function(_, el)
    if g.over or g.paused or not g.piece then return end
    g.acc = (g.acc or 0) + el
    if g.acc >= Interval() then Down(0) end
  end)
  scr:HookScript("OnHide", function()
    if g.piece and not g.over then g.paused = true end
  end)

  function scr:Refresh()
    if not g.piece then New() else Draw() end
  end
end

------------------------------------------------------------
-- Serpiente
------------------------------------------------------------
local SCOLS, SROWS, SCELL = 17, 20, 16

local function BuildSnake()
  local H = UI.H
  local scr = H.NewScreen("g_snake", true)
  H.Header(scr, L["Serpiente"], "games")
  local X0 = (H.SW - SCOLS * SCELL) / 2
  local info = H.Text(scr, 11, 0.85, 0.87, 0.9)
  info:SetPoint("TOPLEFT", X0, -(H.HEADER + 6))
  local best = H.Text(scr, 11, 0.85, 0.65, 0.22, "RIGHT")
  best:SetPoint("TOPRIGHT", -X0, -(H.HEADER + 6))
  local top = -(H.HEADER + 24)

  local frame = H.Tex(scr, "BACKGROUND", 0.85, 0.65, 0.22, 0.6)
  frame:SetPoint("TOPLEFT", X0 - 2, top + 2)
  frame:SetSize(SCOLS * SCELL + 4, SROWS * SCELL + 4)
  local cells = {}
  for r = 1, SROWS do
    cells[r] = {}
    for c = 1, SCOLS do
      local t = H.Tex(scr, "ARTWORK", 0.09, 0.12, 0.1, 1)
      t:SetSize(SCELL - 1, SCELL - 1)
      t:SetPoint("TOPLEFT", X0 + (c - 1) * SCELL, top - (r - 1) * SCELL)
      cells[r][c] = t
    end
  end
  local msg = H.Text(scr, 14, 1, 0.85, 0.4, "CENTER")
  msg:SetPoint("CENTER", scr, "TOPLEFT", X0 + SCOLS * SCELL / 2, top - SROWS * SCELL / 2)
  msg:SetWidth(SCOLS * SCELL - 20)

  local s = {}
  local function Free(x, y)
    for _, b in ipairs(s.body) do if b[1] == x and b[2] == y then return false end end
    return true
  end
  local function Food()
    for _ = 1, 500 do
      local x, y = math.random(SCOLS), math.random(SROWS)
      if Free(x, y) then s.food = { x, y }; return end
    end
  end
  local function Draw()
    for r = 1, SROWS do for c = 1, SCOLS do cells[r][c]:SetColorTexture(0.09, 0.12, 0.1, 1) end end
    if s.food then cells[s.food[2]][s.food[1]]:SetColorTexture(0.95, 0.3, 0.3, 1) end
    for i, b in ipairs(s.body) do
      local k = i == 1 and 1 or 0.75
      cells[b[2]][b[1]]:SetColorTexture(0.35 * k, 0.9 * k, 0.45 * k, 1)
    end
    info:SetText(L["Puntos"] .. ": " .. s.score)
    best:SetText(L["Récord"] .. ": " .. (GDB().best.snake or 0))
    if s.over then
      -- el mensaje de fin ya está puesto
    elseif not s.started then
      msg:SetText(L["Pulsa una dirección para empezar"])
    else
      msg:SetText(s.paused and L["Pausa"] or "")
    end
  end
  local function New()
    s.body = { { 9, 10 }, { 8, 10 }, { 7, 10 } }
    s.dir, s.queue = { 1, 0 }, {}
    s.score, s.over, s.started, s.paused, s.acc = 0, false, false, false, 0
    Food()
    Draw()
  end
  local function Turn(dx, dy)
    if s.over then return end
    s.started = true
    s.paused = false
    local last = s.queue[#s.queue] or s.dir
    if (dx == -last[1] and dy == -last[2]) or (dx == last[1] and dy == last[2]) then return end
    if #s.queue < 2 then s.queue[#s.queue + 1] = { dx, dy } end
    Draw()
  end
  local function Step()
    if #s.queue > 0 then s.dir = table.remove(s.queue, 1) end
    local head = s.body[1]
    local nx, ny = head[1] + s.dir[1], head[2] + s.dir[2]
    local eating = s.food and nx == s.food[1] and ny == s.food[2]
    local tail = not eating and table.remove(s.body) or nil   -- la cola se mueve a la vez que la cabeza
    if nx < 1 or nx > SCOLS or ny < 1 or ny > SROWS or not Free(nx, ny) then
      if tail then table.insert(s.body, tail) end
      s.over = true
      local rec = Best("snake", s.score)
      msg:SetText(L["Fin de la partida"] .. "\n" .. s.score .. L[" puntos"] .. (rec and ("\n" .. L["¡Nuevo récord!"]) or "") .. "\n\n" .. L["Toca para jugar otra vez"])
      Draw()
      return
    end
    table.insert(s.body, 1, { nx, ny })
    if eating then
      s.score = s.score + 10
      Food()
    end
    Draw()
  end

  -- cruceta
  local by = top - SROWS * SCELL - 8
  local BW, BHt = 64, 32
  local cx = H.SW / 2
  local function DBtn(txt, x, y, fn)
    local b = H.Button(scr, BW, BHt, txt, 0.2, 0.22, 0.27, 13)
    b:SetPoint("TOPLEFT", x, y)
    b:SetScript("OnClick", fn)
  end
  DBtn("^", cx - BW / 2, by, function() Turn(0, -1) end)
  DBtn("<", cx - BW / 2 - BW - 6, by - BHt - 4, function() Turn(-1, 0) end)
  DBtn("v", cx - BW / 2, by - BHt - 4, function() Turn(0, 1) end)
  DBtn(">", cx + BW / 2 + 6, by - BHt - 4, function() Turn(1, 0) end)

  local again = CreateFrame("Button", nil, scr)
  again:SetPoint("TOPLEFT", X0, top)
  again:SetSize(SCOLS * SCELL, SROWS * SCELL)
  again:SetScript("OnClick", function() if s.over then New() end end)

  KeyCatcher(scr, function(key)
    if s.over then
      if Key(key, "ENTER", "SPACE") then New(); return true end
      return false
    end
    if Key(key, "UP", "W") then Turn(0, -1)
    elseif Key(key, "DOWN", "S") then Turn(0, 1)
    elseif Key(key, "LEFT", "A") then Turn(-1, 0)
    elseif Key(key, "RIGHT", "D") then Turn(1, 0)
    elseif Key(key, "P", "SPACE") then s.paused = not s.paused; Draw()
    else return false end
    return true
  end)

  scr:SetScript("OnUpdate", function(_, el)
    if s.over or not s.started or s.paused then return end
    s.acc = s.acc + el
    local speed = math.max(0.065, 0.15 - #s.body * 0.002)
    if s.acc >= speed then s.acc = 0; Step() end
  end)
  scr:HookScript("OnHide", function() if s.started and not s.over then s.paused = true end end)

  function scr:Refresh()
    if not s.body then New() else Draw() end
  end
end

------------------------------------------------------------
-- Buscaminas
------------------------------------------------------------
local LEVELS = {
  { n = 9, mines = 10, label = "Fácil" },
  { n = 12, mines = 22, label = "Medio" },
}
local NUMC = { { 0.4, 0.6, 1 }, { 0.4, 0.85, 0.4 }, { 1, 0.4, 0.4 }, { 0.65, 0.45, 1 }, { 1, 0.6, 0.2 }, { 0.3, 0.9, 0.9 }, { 1, 1, 1 }, { 0.7, 0.7, 0.7 } }

local function BuildMines()
  local H = UI.H
  local scr = H.NewScreen("g_mines", true)
  H.Header(scr, L["Buscaminas"], "games")
  local SIZE = 252
  local X0 = (H.SW - SIZE) / 2
  local top = -(H.HEADER + 8)

  local minesT = H.Text(scr, 14, 1, 0.4, 0.4)
  minesT:SetPoint("TOPLEFT", X0, top - 6)
  local timeT = H.Text(scr, 14, 0.55, 0.8, 1, "RIGHT")
  timeT:SetPoint("TOPRIGHT", -X0, top - 6)
  local face = H.Button(scr, 90, 26, L["Nueva"], 0.55, 0.12, 0.32, 11)
  face:SetPoint("TOP", 0, top)

  local btop = top - 36
  local frame = H.Tex(scr, "BACKGROUND", 0.85, 0.65, 0.22, 0.6)
  frame:SetPoint("TOPLEFT", X0 - 2, btop + 2)
  frame:SetSize(SIZE + 4, SIZE + 4)

  local msg = H.Text(scr, 13, 1, 0.85, 0.4, "CENTER")
  msg:SetPoint("TOP", 0, btop - SIZE - 10)
  msg:SetWidth(H.SW - 20)

  local m = { level = 1 }
  local btns = {}

  local function Cell(i)
    local b = btns[i]
    if not b then
      b = CreateFrame("Button", nil, scr)
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      b.bg = H.Tex(b, "BACKGROUND", 0.3, 0.32, 0.38, 1)
      b.bg:SetAllPoints()
      b.txt = H.Text(b, 12, 1, 1, 1, "CENTER")
      b.txt:SetPoint("CENTER", 0, 0)
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints()
      hl:SetColorTexture(1, 1, 1, 0.12)
      btns[i] = b
    end
    return b
  end

  local function Idx(x, y) return (y - 1) * m.n + x end
  local function Around(x, y, fn)
    for dy = -1, 1 do
      for dx = -1, 1 do
        local nx, ny = x + dx, y + dy
        if (dx ~= 0 or dy ~= 0) and nx >= 1 and ny >= 1 and nx <= m.n and ny <= m.n then fn(nx, ny) end
      end
    end
  end

  local function Draw()
    local flags = 0
    for i = 1, m.n * m.n do
      local c, b = m.cells[i], btns[i]
      if c.flag then flags = flags + 1 end
      if c.open then
        if c.mine then
          b.bg:SetColorTexture(0.75, 0.2, 0.2, 1)
          b.txt:SetText("*")
          b.txt:SetTextColor(1, 1, 1)
        else
          b.bg:SetColorTexture(0.14, 0.15, 0.18, 1)
          b.txt:SetText(c.count > 0 and c.count or "")
          local col = NUMC[c.count] or NUMC[1]
          b.txt:SetTextColor(col[1], col[2], col[3])
        end
      else
        b.bg:SetColorTexture(0.3, 0.32, 0.38, 1)
        if c.flag then
          b.txt:SetText("|cffff5555!|r")
        elseif m.over and c.mine then
          b.txt:SetText("|cffffcc66*|r")
        else
          b.txt:SetText("")
        end
      end
    end
    minesT:SetText(L["Minas"] .. ": " .. (m.mines - flags))
    timeT:SetText((m.start and math.floor((m.stop or GetTime()) - m.start) or 0) .. " s")
    m.modeBtn.text:SetText(m.flagMode and L["Modo: bandera"] or L["Modo: excavar"])
    m.modeBtn.bg:SetColorTexture(m.flagMode and 0.6 or 0.2, m.flagMode and 0.25 or 0.22, m.flagMode and 0.2 or 0.27, 1)
    local best = GDB().best["mines" .. m.level]
    if m.over then
      -- el mensaje de fin ya está puesto
    else
      msg:SetText(best and (L["Récord"] .. ": " .. best .. " s") or L["Clic derecho (o el modo bandera) para marcar una mina."])
    end
  end

  local function Place(safeX, safeY)
    local spots = {}
    for y = 1, m.n do
      for x = 1, m.n do
        if math.abs(x - safeX) > 1 or math.abs(y - safeY) > 1 then spots[#spots + 1] = Idx(x, y) end
      end
    end
    for i = 1, m.mines do
      local j = math.random(i, #spots)
      spots[i], spots[j] = spots[j], spots[i]
      m.cells[spots[i]].mine = true
    end
    for y = 1, m.n do
      for x = 1, m.n do
        local n = 0
        Around(x, y, function(ax, ay) if m.cells[Idx(ax, ay)].mine then n = n + 1 end end)
        m.cells[Idx(x, y)].count = n
      end
    end
    m.placed = true
    m.start = GetTime()
  end

  local function CheckWin()
    for i = 1, m.n * m.n do
      local c = m.cells[i]
      if not c.mine and not c.open then return end
    end
    m.over, m.stop = true, GetTime()
    local secs = math.floor(m.stop - m.start)
    local rec = Best("mines" .. m.level, secs, true)
    msg:SetText(L["¡Has ganado!"] .. " " .. secs .. " s" .. (rec and ("  ·  " .. L["¡Nuevo récord!"]) or ""))
  end

  local function Open(x, y)
    local stack = { { x, y } }
    while #stack > 0 do
      local p = table.remove(stack)
      local c = m.cells[Idx(p[1], p[2])]
      if not c.open and not c.flag then
        c.open = true
        if c.count == 0 and not c.mine then
          Around(p[1], p[2], function(ax, ay)
            if not m.cells[Idx(ax, ay)].open then stack[#stack + 1] = { ax, ay } end
          end)
        end
      end
    end
  end

  local function Click(x, y, flag)
    if m.over then return end
    local c = m.cells[Idx(x, y)]
    if flag then
      if not c.open then c.flag = not c.flag end
      Draw()
      return
    end
    if c.flag then return end
    if not m.placed then Place(x, y) end
    if c.open then
      -- en un número con sus banderas puestas: abre las de alrededor
      local f = 0
      Around(x, y, function(ax, ay) if m.cells[Idx(ax, ay)].flag then f = f + 1 end end)
      if f == c.count and c.count > 0 then
        Around(x, y, function(ax, ay)
          local o = m.cells[Idx(ax, ay)]
          if not o.flag and not o.open then
            if o.mine then o.open = true; m.lost = true else Open(ax, ay) end
          end
        end)
      end
    elseif c.mine then
      c.open = true
      m.lost = true
    else
      Open(x, y)
    end
    if m.lost then
      m.over, m.stop = true, GetTime()
      msg:SetText(L["¡Boom! Has pisado una mina."])
    else
      CheckWin()
    end
    Draw()
  end

  local function New()
    local lv = LEVELS[m.level]
    m.n, m.mines = lv.n, lv.mines
    m.cells, m.placed, m.over, m.lost, m.start, m.stop = {}, false, false, false, nil, nil
    local cs = SIZE / m.n
    for i = 1, #btns do btns[i]:Hide() end
    for y = 1, m.n do
      for x = 1, m.n do
        local i = Idx(x, y)
        m.cells[i] = { count = 0 }
        local b = Cell(i)
        b:SetSize(cs - 1, cs - 1)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", scr, "TOPLEFT", X0 + (x - 1) * cs, btop - (y - 1) * cs)
        b.txt:SetFont(b.txt:GetFont(), m.n > 9 and 11 or 13, "OUTLINE")
        b:SetScript("OnClick", function(_, button)
          Click(x, y, button == "RightButton" or m.flagMode)
        end)
        b:Show()
      end
    end
    Draw()
  end

  -- abajo: modo bandera y dificultad
  local yb = btop - SIZE - 34
  m.modeBtn = H.Button(scr, H.SW - 20, 30, "", 0.2, 0.22, 0.27, 12)
  m.modeBtn:SetPoint("TOPLEFT", 10, yb)
  m.modeBtn:SetScript("OnClick", function() m.flagMode = not m.flagMode; Draw() end)
  local lvBtns = {}
  for i, lv in ipairs(LEVELS) do
    local b = H.Button(scr, (H.SW - 26) / 2, 26, L[lv.label] .. " (" .. lv.n .. "x" .. lv.n .. ")", 0.2, 0.22, 0.27, 11)
    b:SetPoint("TOPLEFT", 10 + (i - 1) * ((H.SW - 26) / 2 + 6), yb - 36)
    b:SetScript("OnClick", function()
      m.level = i
      for j, o in ipairs(lvBtns) do o.bg:SetColorTexture(j == i and 0.55 or 0.2, j == i and 0.12 or 0.22, j == i and 0.32 or 0.27, 1) end
      New()
    end)
    lvBtns[i] = b
  end
  lvBtns[1].bg:SetColorTexture(0.55, 0.12, 0.32, 1)
  face:SetScript("OnClick", New)

  local acc = 0
  scr:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc > 0.5 then
      acc = 0
      if m.start and not m.over then timeT:SetText(math.floor(GetTime() - m.start) .. " s") end
    end
  end)

  function scr:Refresh()
    if not m.cells then New() else Draw() end
  end
end

------------------------------------------------------------
-- Menú de juegos
------------------------------------------------------------
local GAMES = {
  { id = "g_blocks", name = "Bloques", desc = "Encaja las piezas y haz líneas", icon = "Interface\\Icons\\INV_Misc_Gem_01",
    best = function(b) return b.blocks and (b.blocks .. L[" puntos"]) end },
  { id = "g_mines", name = "Buscaminas", desc = "Abre casillas sin pisar ninguna mina", icon = "Interface\\Icons\\INV_Misc_Bomb_02",
    best = function(b)
      local t = {}
      if b.mines1 then t[#t + 1] = L["Fácil"] .. " " .. b.mines1 .. " s" end
      if b.mines2 then t[#t + 1] = L["Medio"] .. " " .. b.mines2 .. " s" end
      return #t > 0 and table.concat(t, "  ·  ") or nil
    end },
  { id = "g_gnome", name = "Gnomeregan", desc = "Escapa de la ciudad gnoma en primera persona", icon = "Interface\\Icons\\INV_Gizmo_01",
    best = function(b) return b.gnome and string.format("%d:%02d", math.floor(b.gnome / 60), b.gnome % 60) end },
  { id = "g_snake", name = "Serpiente", desc = "Come y crece sin chocarte", icon = "Interface\\Icons\\Ability_Hunter_Pet_WindSerpent",
    best = function(b) return b.snake and (b.snake .. L[" puntos"]) end },
}

local function BuildMenu()
  local H = UI.H
  local scr = H.NewScreen("games", true)
  H.Header(scr, L["Juegos"], "home")
  local rows = {}
  for i, gm in ipairs(GAMES) do
    local r = CreateFrame("Button", nil, scr)
    r:SetSize(H.SW - 20, 70)
    r:SetPoint("TOPLEFT", 10, -(H.HEADER + 8) - (i - 1) * 76)
    local bg = H.Tex(r, "BACKGROUND", 0.12, 0.13, 0.16, 1)
    bg:SetAllPoints()
    local edge = H.Tex(r, "BORDER", 0.85, 0.65, 0.22, 0.45)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(2)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.07)
    local ic = r:CreateTexture(nil, "ARTWORK")
    ic:SetSize(50, 50)
    ic:SetPoint("LEFT", 12, 0)
    ic:SetTexture(gm.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local nm = H.Text(r, 15, 1, 0.93, 0.8)
    M:ApplyTitleFont(nm, 15, "")
    nm:SetPoint("TOPLEFT", ic, "TOPRIGHT", 12, -2)
    nm:SetText(L[gm.name])
    local ds = H.Text(r, 10, 0.75, 0.77, 0.8)
    ds:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -3)
    ds:SetWidth(H.SW - 110)
    ds:SetText(L[gm.desc])
    r.best = H.Text(r, 10, 0.85, 0.65, 0.22)
    r.best:SetPoint("TOPLEFT", ds, "BOTTOMLEFT", 0, -4)
    r:SetScript("OnClick", function() UI:Show(gm.id) end)
    rows[i] = r
  end
  local tip = H.Text(scr, 10, 0.55, 0.57, 0.6, "CENTER")
  tip:SetWidth(H.SW - 30)
  tip:SetPoint("TOP", 0, -(H.HEADER + 8) - #GAMES * 76 - 6)
  tip:SetText(L["Se juega con los botones o con el teclado (flechas o WASD). Mientras juegas, esas teclas no mueven a tu personaje; cierra el juego para volver a moverte."])

  function scr:Refresh()
    local b = GDB().best
    for i, gm in ipairs(GAMES) do
      local txt = gm.best(b)
      rows[i].best:SetText(txt and (L["Récord"] .. ": " .. txt) or L["Sin récord todavía"])
    end
  end
end

table.insert(UI.extra, BuildMenu)
table.insert(UI.extra, BuildBlocks)
table.insert(UI.extra, BuildSnake)
table.insert(UI.extra, BuildMines)
