-- Forever Mobile - imágenes, foto de perfil y fondos de pantalla
local ADDON, M = ...
local L = M.L
local UI = M.UI

------------------------------------------------------------
-- Imágenes reveladas (las prepara el revelador en fotos\ForeverMobileDatos.lua)
------------------------------------------------------------
M.images, M.imageById = {}, {}
for _, e in ipairs(ForeverMobile_Imagenes or {}) do
  if type(e) == "table" and e.id then
    M.images[#M.images + 1] = e
    M.imageById[e.id] = e
  end
end

function M:ImagePath(id, variant)
  local suf = (variant == "v" and "_v") or (variant == "a" and "_a") or ""
  return M.PHOTO_DIR .. id .. suf .. ".png"
end

function M:ImageLabel(e)
  if not e then return "" end
  local f = e.fecha or ""
  local d = (#f >= 8) and (f:sub(7, 8) .. "/" .. f:sub(5, 6) .. "/" .. f:sub(1, 4)) or ""
  if e.tipo == "imagen" then return (e.id:gsub("^img_", ""):gsub("_", " ")) end
  return L["Foto del "] .. d
end

-- ¿Es una captura del juego hecha con la cámara del móvil? (solo estas van a LFL)
function M:IsGamePhoto(id)
  local e = id and M.imageById[id]
  if not e or e.tipo ~= "captura" then return false end
  for _, g in ipairs(M.db.gallery or {}) do
    local base = g.file and g.file:gsub("%.%w+$", "")
    if base == id then return true end
    if g.t and ("WoWScrnShot_" .. date("%m%d%y_%H%M%S", g.t + 1)) == id then return true end
  end
  return false
end

-- id de la imagen revelada que corresponde a una foto de la galería
function M:ImageIdForEntry(e)
  if not (e and e.file) then return nil end
  local base = e.file:gsub("%.%w+$", "")
  if M.imageById[base] then return base end
  if e.t then
    local alt = "WoWScrnShot_" .. date("%m%d%y_%H%M%S", e.t + 1)
    if M.imageById[alt] then return alt end
  end
  return nil
end

function M:GetProfile()
  M.db.profile = M.db.profile or {}
  local p = M.db.profile
  p.bio = p.bio or ""
  p.photos = p.photos or {}
  return p
end

------------------------------------------------------------
-- Imagen en "pixel art" (lo que viaja a otros jugadores)
--  · formato nuevo: "!" + paleta de 64 colores (4 letras cada uno) + 64x64 índices (1 letra cada uno)
--  · formato antiguo: 32x32, 2 letras por píxel
-- Admite datos a medias: la imagen se va dibujando mientras llega.
------------------------------------------------------------
local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DEC = {}
for i = 1, #ALPHA do DEC[ALPHA:byte(i)] = i - 1 end
local NEW_HEAD = 1 + 64 * 4   -- "!" + paleta
M.PIX_NEW_LEN = NEW_HEAD + 64 * 64

function M:CreatePixelFrame(parent, size)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f.pools = {}

  function f:Use(N)
    if self.N == N then return end
    if self.px then for _, t in pairs(self.px) do t:Hide() end end
    self.N = N
    self.pools[N] = self.pools[N] or {}
    self.px = self.pools[N]
    self.cur = nil
  end

  function f:Cell(i)
    local t = self.px[i]
    if not t then
      local N = self.N
      local cell = size / N
      t = self:CreateTexture(nil, "ARTWORK")
      t:SetSize(cell + 0.4, cell + 0.4)
      t:SetPoint("TOPLEFT", (i % N) * cell, -math.floor(i / N) * cell)
      self.px[i] = t
    end
    return t
  end

  function f:Clear()
    if self.px then for _, t in pairs(self.px) do t:Hide() end end
    self.cur = nil
  end

  function f:SetPixels(str)
    if type(str) ~= "string" or #str < 8 then self:Clear(); return false end

    if str:byte(1) == 33 then -- "!": formato nuevo
      if #str < NEW_HEAD + 1 then self:Clear(); return false end
      self:Use(64)
      local start = 0
      if self.cur and #str >= #self.cur and str:sub(1, #self.cur) == self.cur then
        start = #self.cur - NEW_HEAD          -- seguimos dibujando lo que acaba de llegar
      else
        for _, t in pairs(self.px) do t:Hide() end
        local pal = {}
        for k = 0, 63 do
          local p = 2 + k * 4
          local v = (DEC[str:byte(p)] or 0) * 262144 + (DEC[str:byte(p + 1)] or 0) * 4096
                  + (DEC[str:byte(p + 2)] or 0) * 64 + (DEC[str:byte(p + 3)] or 0)
          pal[k] = { math.floor(v / 65536) / 255, (math.floor(v / 256) % 256) / 255, (v % 256) / 255 }
        end
        self.pal = pal
      end
      local pal = self.pal
      local count = math.min(#str - NEW_HEAD, 4096)
      for i = start, count - 1 do
        local c = pal[DEC[str:byte(NEW_HEAD + 1 + i)] or 0]
        local t = self:Cell(i)
        t:SetColorTexture(c[1], c[2], c[3], 1)
        t:Show()
      end
      self.cur = str
      return true
    end

    -- formato antiguo 32x32
    if #str < 2048 then self:Clear(); return false end
    self:Use(32)
    for i = 0, 1023 do
      local v1 = DEC[str:byte(i * 2 + 1)] or 0
      local v2 = DEC[str:byte(i * 2 + 2)] or 0
      local t = self:Cell(i)
      t:SetColorTexture(math.floor(v1 / 4) / 15, ((v1 % 4) * 4 + math.floor(v2 / 16)) / 15, (v2 % 16) / 15, 1)
      t:Show()
    end
    self.cur = nil
    return true
  end

  return f
end

------------------------------------------------------------
-- Fotos de perfil de amigos en miniatura (círculo de 16x16 o 32x32 puntos)
------------------------------------------------------------
local function DecodeFull(px)
  if type(px) ~= "string" then return nil end
  local R, G, B = {}, {}, {}
  if px:byte(1) == 33 then
    if #px < NEW_HEAD + 4096 then return nil end
    local pal = {}
    for k = 0, 63 do
      local p = 2 + k * 4
      local v = (DEC[px:byte(p)] or 0) * 262144 + (DEC[px:byte(p + 1)] or 0) * 4096
              + (DEC[px:byte(p + 2)] or 0) * 64 + (DEC[px:byte(p + 3)] or 0)
      pal[k] = { math.floor(v / 65536) / 255, (math.floor(v / 256) % 256) / 255, (v % 256) / 255 }
    end
    for i = 0, 4095 do
      local c = pal[DEC[px:byte(NEW_HEAD + 1 + i)] or 0]
      R[i], G[i], B[i] = c[1], c[2], c[3]
    end
    return R, G, B, 64
  end
  if #px < 2048 then return nil end
  for i = 0, 1023 do
    local v1 = DEC[px:byte(i * 2 + 1)] or 0
    local v2 = DEC[px:byte(i * 2 + 2)] or 0
    R[i], G[i], B[i] = math.floor(v1 / 4) / 15, ((v1 % 4) * 4 + math.floor(v2 / 16)) / 15, (v2 % 16) / 15
  end
  return R, G, B, 32
end

local miniCache = {}
function M:AvatarColors(key, px, N)
  local ck = key .. ":" .. N .. ":" .. #px .. ":" .. px:sub(-12)
  if miniCache[ck] then return miniCache[ck] end
  local R, G, B, S = DecodeFull(px)
  if not R then return nil end
  local f = S / N
  local out = {}
  for by = 0, N - 1 do
    for bx = 0, N - 1 do
      local r, g, b, n = 0, 0, 0, 0
      for yy = math.floor(by * f), math.max(math.floor(by * f), math.floor((by + 1) * f) - 1) do
        for xx = math.floor(bx * f), math.max(math.floor(bx * f), math.floor((bx + 1) * f) - 1) do
          local i = yy * S + xx
          r, g, b, n = r + R[i], g + G[i], b + B[i], n + 1
        end
      end
      out[by * N + bx] = { r / n, g / n, b / n }
    end
  end
  miniCache[ck] = out
  return out
end

function M:CreateMiniPix(parent, size, N)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  local mask = f:CreateMaskTexture()
  mask:SetTexture(UI.H.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints()
  f.t = {}
  local cell = size / N
  for i = 0, N * N - 1 do
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetSize(cell + 0.4, cell + 0.4)
    t:SetPoint("TOPLEFT", (i % N) * cell, -math.floor(i / N) * cell)
    t:AddMaskTexture(mask)
    f.t[i] = t
  end
  function f:SetColors(cols)
    for i = 0, N * N - 1 do
      local c = cols[i]
      self.t[i]:SetColorTexture(c[1], c[2], c[3], 1)
    end
  end
  return f
end

------------------------------------------------------------
-- Foto de perfil
------------------------------------------------------------
function M:SetAvatarTexture(tex, id)
  id = id or M:GetProfile().avatar
  if id and M.imageById[id] then
    tex:SetTexture(M:ImagePath(id, "a"))
    tex:SetVertexColor(1, 1, 1)
    return true
  end
  return false
end

------------------------------------------------------------
-- Fondos de pantalla
------------------------------------------------------------
M.WALLPAPERS = {
  { key = "dalaran", name = "Dalaran", tex = "Interface\\AddOns\\ForeverMobile\\skin\\fondo", h = 987 / 1024 },
  { key = "noche",  name = "Noche",  a = { 0.04, 0.12, 0.20 }, b = { 0.16, 0.08, 0.24 } },
  { key = "bosque", name = "Bosque", a = { 0.02, 0.10, 0.05 }, b = { 0.10, 0.30, 0.14 } },
  { key = "fuego",  name = "Fuego",  a = { 0.15, 0.02, 0.02 }, b = { 0.55, 0.22, 0.05 } },
  { key = "arcano", name = "Arcano", a = { 0.05, 0.03, 0.16 }, b = { 0.35, 0.12, 0.55 } },
  { key = "mar",    name = "Mar",    a = { 0.01, 0.08, 0.14 }, b = { 0.05, 0.38, 0.48 } },
  { key = "rosa",   name = "Rosa",   a = { 0.20, 0.04, 0.12 }, b = { 0.60, 0.25, 0.45 } },
  { key = "carbon", name = "Carbón", a = { 0.03, 0.03, 0.04 }, b = { 0.16, 0.16, 0.18 } },
}

local function PaintPreset(tex, w)
  if w.tex then
    tex:SetTexture(w.tex)
    tex:SetTexCoord(0, 1, 0, w.h or 1)
    tex:SetVertexColor(1, 1, 1, 1)
    tex:SetGradient("VERTICAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1))
    return
  end
  tex:SetTexCoord(0, 1, 0, 1)
  tex:SetTexture(UI.H.WHITE)
  tex:SetGradient("VERTICAL", CreateColor(w.a[1], w.a[2], w.a[3], 1), CreateColor(w.b[1], w.b[2], w.b[3], 1))
end

local function PresetByKey(key)
  for _, w in ipairs(M.WALLPAPERS) do if w.key == key then return w end end
  return M.WALLPAPERS[1]
end

function M:ApplyWallpaper()
  local wp = UI.wallpaper
  if not wp then return end
  -- 0.23: la carcasa nueva trae el fondo de Dalaran; los fondos de color antiguos pasan a él una vez
  if not M.db.skinV then
    M.db.skinV = 1
    if type(M.db.wallpaper) ~= "string" or M.db.wallpaper:sub(1, 4) ~= "img:" then M.db.wallpaper = "dalaran" end
  end
  local w = M.db.wallpaper
  if type(w) == "string" and w:sub(1, 4) == "img:" and M.imageById[w:sub(5)] then
    wp:SetTexture(M:ImagePath(w:sub(5), "v"))
    wp:SetTexCoord(0, 1, 0, 1)
    -- un poco más oscuro abajo para que se lean los textos
    wp:SetGradient("VERTICAL", CreateColor(0.55, 0.55, 0.55, 1), CreateColor(0.85, 0.85, 0.85, 1))
  else
    PaintPreset(wp, PresetByKey(w))
  end
end

function M:SetWallpaperThumb(tex)
  local w = M.db.wallpaper
  if type(w) == "string" and w:sub(1, 4) == "img:" and M.imageById[w:sub(5)] then
    tex:SetTexture(M:ImagePath(w:sub(5), "a"))
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor(1, 1, 1)
  else
    PaintPreset(tex, PresetByKey(w))
  end
end

------------------------------------------------------------
-- Pantalla: selector de imágenes (perfil, fondo, fotos de LFL)
------------------------------------------------------------
local function BuildImagePicker()
  local H = UI.H
  local scr = H.NewScreen("imgpicker", true)
  local h = H.Header(scr, "", function() UI:Show(scr.back or "home") end)
  local dev = H.Button(h, 64, 26, L["Revelar"], 0.55, 0.42, 0.05, 11)
  dev:SetPoint("RIGHT", -8, 0)
  dev:SetScript("OnClick", function() ReloadUI() end)
  dev:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Cargar imágenes nuevas"])
    GameTooltip:AddLine(L["Recarga la interfaz para ver las fotos nuevas y las imágenes que hayas metido en la carpeta \"Imagenes Forever Mobile\" del escritorio."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  dev:SetScript("OnLeave", function() GameTooltip:Hide() end)

  H.Scroll(scr)
  scr.tiles = {}
  local COLS, GAP = 3, 9
  local TS = math.floor((H.SW - (COLS + 1) * GAP) / COLS)

  local function Tile(i)
    local t = scr.tiles[i]
    if not t then
      t = CreateFrame("Button", nil, scr.scroll.child)
      t:SetSize(TS, TS + 16)
      t.img = t:CreateTexture(nil, "ARTWORK")
      t.img:SetSize(TS, TS)
      t.img:SetPoint("TOP")
      t.sel = H.Tex(t, "BACKGROUND", 0.0, 0.75, 0.55, 1)
      t.sel:SetPoint("TOPLEFT", t.img, "TOPLEFT", -3, 3)
      t.sel:SetPoint("BOTTOMRIGHT", t.img, "BOTTOMRIGHT", 3, -3)
      t.label = H.Text(t, 9, 0.75, 0.77, 0.8, "CENTER")
      t.label:SetPoint("TOP", t.img, "BOTTOM", 0, -3)
      t.label:SetWidth(TS)
      t.label:SetWordWrap(false)
      t.big = H.Text(t, 26, 1, 1, 1, "CENTER")
      t.big:SetPoint("CENTER", t.img, "CENTER")
      local hl = t:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(t.img)
      hl:SetColorTexture(1, 1, 1, 0.15)
      scr.tiles[i] = t
    end
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", GAP + col * (TS + GAP), -GAP - row * (TS + 26))
    t.img:SetVertexColor(1, 1, 1)
    t.big:SetText("")
    t.sel:Hide()
    t:Show()
    return t
  end

  local function Done()
    if scr.mode == "avatar" and M.AvatarChanged then M:AvatarChanged() end
    if M.ApplyWallpaper then M:ApplyWallpaper() end
    if M.FlProfileChanged then M:FlProfileChanged() end
    UI:Show(scr.back or "home")
  end

  function scr:Refresh(arg)
    if arg then
      self.mode, self.back, self.slot = arg.mode, arg.back, arg.slot
      self.scroll:SetVerticalScroll(0)
    end
    local mode = self.mode
    local p = M:GetProfile()
    local current
    if mode == "avatar" then
      self.header.title:SetText(L["Foto de perfil"])
      current = p.avatar
    elseif mode == "wallpaper" then
      self.header.title:SetText(L["Fondo de pantalla"])
      current = M.db.wallpaper
    else
      self.header.title:SetText(L["Foto "] .. (self.slot or 1) .. L[" de LFL"])
      current = p.photos[self.slot or 1]
    end

    local n = 0
    -- "ninguna" (perfil y fotos) o fondos predefinidos
    if mode == "wallpaper" then
      for _, w in ipairs(M.WALLPAPERS) do
        n = n + 1
        local t = Tile(n)
        PaintPreset(t.img, w)
        t.label:SetText(L[w.name])
        t.sel:SetShown(current == w.key or (current == nil and n == 1))
        t:SetScript("OnClick", function() M.db.wallpaper = w.key; Done() end)
      end
    else
      n = n + 1
      local t = Tile(n)
      t.img:SetTexture(H.WHITE)
      t.img:SetVertexColor(0.2, 0.2, 0.24)
      t.big:SetText("x")
      t.label:SetText(L["Ninguna"])
      t.sel:SetShown(current == nil)
      t:SetScript("OnClick", function()
        if mode == "avatar" then p.avatar = nil else p.photos[self.slot or 1] = nil end
        Done()
      end)
    end

    for _, e in ipairs(M.images) do
      if mode ~= "photo" or M:IsGamePhoto(e.id) then
      n = n + 1
      local t = Tile(n)
      t.img:SetTexture(M:ImagePath(e.id, "a"))
      t.label:SetText(M:ImageLabel(e))
      local value = (mode == "wallpaper") and ("img:" .. e.id) or e.id
      t.sel:SetShown(current == value)
      t:SetScript("OnClick", function()
        if mode == "avatar" then
          p.avatar = e.id
        elseif mode == "wallpaper" then
          M.db.wallpaper = "img:" .. e.id
        else
          p.photos[self.slot or 1] = e.id
        end
        Done()
      end)
      end
    end
    for i = n + 1, #self.tiles do self.tiles[i]:Hide() end
    self.scroll.child:SetHeight(math.ceil(n / COLS) * (TS + 26) + GAP + 70)

    if not self.help then
      self.help = H.Text(self.scroll.child, 10, 0.6, 0.62, 0.66, "CENTER")
      self.help:SetWidth(H.SW - 30)
    end
    self.help:ClearAllPoints()
    self.help:SetPoint("TOP", 0, -(math.ceil(n / COLS) * (TS + 26) + GAP + 6))
    if mode == "photo" then
      self.help:SetText(L["Para LFL solo valen las fotos hechas con la Cámara del móvil dentro del juego."])
      return
    end
    self.help:SetText(#M.images == 0
      and L["Aún no hay imágenes. Haz fotos con la Cámara o mete imágenes en la carpeta \"Imagenes Forever Mobile\" del escritorio y pulsa Revelar."]
      or L["¿Falta alguna? Mete imágenes en la carpeta \"Imagenes Forever Mobile\" del escritorio y pulsa Revelar."])
  end
end

------------------------------------------------------------
-- Inicio: tu foto de perfil arriba a la izquierda
------------------------------------------------------------
local function DecorateHome()
  local H = UI.H
  local home = UI.screens.home
  local av = CreateFrame("Button", nil, home)
  av:SetSize(34, 34)
  av:SetPoint("TOPLEFT", 10, -8)
  av.tex = H.Circle(av, 34)
  av.tex:SetPoint("CENTER")
  av.letter = H.Text(av, 15, 1, 1, 1, "CENTER")
  av.letter:SetPoint("CENTER", 1, 0)
  av:SetScript("OnClick", function() UI:Show("imgpicker", { mode = "avatar", back = "home" }) end)
  local name = H.Text(home, 11, 1, 1, 1)
  name:SetPoint("LEFT", av, "RIGHT", 6, 0)
  name:SetShadowOffset(1, -1)

  local orig = home.Refresh
  function home:Refresh(...)
    orig(self, ...)
    name:SetText(UnitName("player") or "")
    if M:SetAvatarTexture(av.tex) then
      av.letter:SetText("")
    else
      av.tex:SetTexture(H.WHITE)
      av.tex:SetVertexColor(H.ColorFor(UnitName("player")))
      av.letter:SetText((UnitName("player") or "?"):sub(1, 1))
    end
  end
  home.clock:SetShadowOffset(1, -1)
  home.date:SetShadowOffset(1, -1)
end

table.insert(UI.extra, function()
  BuildImagePicker()
  DecorateHome()
  M:ApplyWallpaper()
end)
