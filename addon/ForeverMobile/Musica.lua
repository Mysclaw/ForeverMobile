-- Forever Mobile - Música: reproductor con estética tipo Spotify
--   * Música de WoW (los archivos del propio juego, por FileDataID)
--   * Alexander Nakarada (CC BY 4.0) y OpenGameArt (CC0): incluidas en el addon (carpeta musica, en OGG)
local ADDON, M = ...
local L = M.L
local UI = M.UI

table.insert(UI.homeApps, { "SpotiWow", "Interface\\Icons\\INV_Misc_Drum_01", "music" })

local MUSDIR = "Interface\\AddOns\\" .. ADDON .. "\\musica\\"
local GREEN = { 0.12, 0.84, 0.38 }
local GREY = { 0.70, 0.70, 0.70 }
local BGC = 0.07
local MINI_H = 50

------------------------------------------------------------
-- Catálogo
------------------------------------------------------------
-- { archivo, duración en segundos, título en español, título original, autor }
local PACKS = {
  {
    key = "nak", titulo = "Alexander Nakarada", sub = "Bandas sonoras épicas, celtas y de taberna",
    color = { 0.13, 0.38, 0.62 }, licencia = "CC BY 4.0", web = "creatorchords.com",
    pistas = {
      { "nak_adventure.ogg", 278, "Aventura", "Adventure" },
      { "nak_traversing-the-white-peaks.ogg", 242, "Atravesando los picos blancos", "Traversing the White Peaks" },
      { "nak_enchanted-forest.ogg", 371, "Bosque encantado", "Enchanted Forest" },
      { "nak_wayfarer.ogg", 284, "El caminante", "Wayfarer" },
      { "nak_towards-the-horizon.ogg", 226, "Hacia el horizonte", "Towards the Horizon" },
      { "nak_foreverlands.ogg", 282, "Tierras eternas", "Foreverlands" },
      { "nak_now-we-ride.ogg", 306, "Ahora cabalgamos", "Now We Ride" },
      { "nak_the-vikings.ogg", 160, "Los vikingos", "The Vikings" },
      { "nak_the-great-battle.ogg", 198, "La gran batalla", "The Great Battle" },
      { "nak_battle-of-the-creek.ogg", 167, "La batalla del arroyo", "Battle of the Creek" },
      { "nak_superepic.ogg", 44, "Superépico", "Superepic" },
      { "nak_megaepic.ogg", 64, "Megaépico", "Megaepic" },
      { "nak_tavern-loop-one.ogg", 143, "En la taberna", "Tavern Loop One" },
      { "nak_medieval-loop-one.ogg", 118, "Aldea medieval", "Medieval Loop One" },
      { "nak_rustic-ballad.ogg", 220, "Balada rústica", "Rustic Ballad" },
      { "nak_forest-walk.ogg", 218, "Paseo por el bosque", "Forest Walk" },
      { "nak_vetur-frosti.ogg", 203, "Vetur Frosti", "Vetur Frosti" },
      { "nak_the-wellerman.ogg", 121, "El Wellerman (canción marinera)", "The Wellerman" },
    },
  },
  {
    key = "oga", titulo = "OpenGameArt", sub = "Música de fantasía libre de la comunidad",
    color = { 0.52, 0.18, 0.50 }, licencia = "CC0", web = "opengameart.org",
    pistas = {
      { "oga_old_tower_inn.ogg", 105, "La vieja posada de la torre", "Medieval: The Old Tower Inn", "RandomMind" },
      { "oga_kings_feast.ogg", 130, "El festín del rey", "Medieval: King's Feast", "RandomMind" },
      { "oga_minstrel_dance.ogg", 139, "La danza del juglar", "Medieval: Minstrel Dance", "RandomMind" },
      { "oga_bards_tale.ogg", 159, "El cuento del bardo", "Medieval: The Bard's Tale", "RandomMind" },
      { "oga_market_day.ogg", 140, "Día de mercado", "Medieval: Market Day", "RandomMind" },
      { "oga_exploration.ogg", 236, "Exploración", "Medieval: Exploration", "RandomMind" },
      { "oga_victory.ogg", 32, "Tema de victoria", "Medieval: Victory Theme", "RandomMind" },
      { "oga_ancient_legend.ogg", 186, "La antigua leyenda", "The Ancient Legend", "vitalezzz" },
      { "oga_orchestral_theme.ogg", 192, "Tema orquestal de fantasía", "Fantasy Orchestral Theme", "Joth" },
      { "oga_battlegrounds.ogg", 94, "Campos de batalla", "Fantasy - Battlegrounds", "Doge" },
      { "oga_legend_will_rise.ogg", 70, "Una leyenda se alzará", "A Legend Will Rise", "CodeManu" },
      { "oga_crowded_pub.ogg", 34, "Taberna abarrotada", "Crowded Pub", "Bobjt" },
    },
  },
}

local SOURCES = {}       -- fuentes de la pantalla de inicio: wow, nak, oga
local ALBUMS = {}

local function PackData() return type(ForeverMobile_Musica) == "table" and ForeverMobile_Musica or {} end

local function BuildCatalog()
  local wow = { key = "wow", titulo = "Música de WoW", sub = "Las bandas sonoras del juego",
    color = { 0.75, 0.55, 0.12 }, albums = {} }
  for i, a in ipairs(M.MusicWoW or {}) do
    local alb = { key = "wow" .. i, titulo = a.titulo, sub = a.sub, color = a.color, fuente = wow, pistas = {} }
    for _, p in ipairs(a.pistas) do
      alb.pistas[#alb.pistas + 1] = { src = p[1], title = p[2], title_en = p[5] or p[2], dur = p[3], artist = p[4], album = alb }
    end
    wow.albums[#wow.albums + 1] = alb
    ALBUMS[alb.key] = alb
  end
  SOURCES[1] = wow
  for _, pk in ipairs(PACKS) do
    local alb = { key = pk.key, titulo = pk.titulo, sub = pk.sub, color = pk.color, fuente = pk, pistas = {}, pack = true }
    for _, p in ipairs(pk.pistas) do
      alb.pistas[#alb.pistas + 1] = { file = p[1], src = MUSDIR .. p[1], dur = p[2], title = p[3], title_en = p[4], original = p[4],
        artist = p[5] or pk.titulo, album = alb, pack = pk.key }
    end
    pk.albums = { alb }
    ALBUMS[alb.key] = alb
    SOURCES[#SOURCES + 1] = pk
  end
end
BuildCatalog()

local function Available(t) return true end

-- Nombres según el idioma: en español los títulos traducidos; en los demás, el título original (inglés)
local function TT(t) return (M.lang == "es") and t.title or (t.title_en or t.title) end
local function AN(a) return L[a.titulo] end
local function SB(a) return a.sub and L[a.sub] or "" end
local function LastTitle(last)
  local alb = last and ALBUMS[last.album]
  if alb then for _, t in ipairs(alb.pistas) do if t.title == last.title then return TT(t) end end end
  return alb and AN(alb) or ""
end

local function Duration(t) return t.dur end

local function Clock(s)
  s = math.max(0, math.floor(s or 0))
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

------------------------------------------------------------
-- Reproductor
------------------------------------------------------------
local P = { queue = nil, idx = 0, playing = false, start = 0, shuffle = false, rep = "off" }
M.music = P

local function Changed()
  if M.OnMusicChanged then M:OnMusicChanged() end
end

local function Current() return P.queue and P.queue[P.idx] end

local function Elapsed()
  if not P.playing then return 0 end
  return GetTime() - P.start
end

local function StartTrack()
  local t = Current()
  if not t then return end
  if M.db and not M.db.musicPrevCVars then
    -- guardamos cómo tenías la música del juego para poder dejarlo igual al volver a la normal
    M.db.musicPrevCVars = { enable = GetCVar("Sound_EnableMusic"), vol = GetCVar("Sound_MusicVolume") }
  end
  if GetCVar("Sound_EnableMusic") == "0" then
    SetCVar("Sound_EnableMusic", 1)
    M:Toast(L["He activado la música del juego para poder reproducir"])
  end
  if tonumber(GetCVar("Sound_MusicVolume") or 1) == 0 then SetCVar("Sound_MusicVolume", 0.5) end
  StopMusic()
  PlayMusic(t.src)
  P.playing, P.start = true, GetTime()
  if M.db then M.db.musicLast = { album = t.album.key, title = t.title } end
  Changed()
end

function M:MusicPlay(queue, idx)
  local list = {}
  for _, t in ipairs(queue) do if Available(t) then list[#list + 1] = t end end
  if #list == 0 then return M:Toast(L["Estas canciones aún se están descargando"]) end
  local want = queue[idx or 1]
  P.queue, P.idx = list, 1
  for i, t in ipairs(list) do if t == want then P.idx = i end end
  if not idx and P.shuffle then P.idx = math.random(#list) end
  StartTrack()
end

function M:MusicStop()
  if P.playing then StopMusic() end
  P.playing = false
  Changed()
end

-- Vuelve a la música normal del juego: para la app, vacía la cola y deja tus ajustes como estaban
function M:MusicReset()
  StopMusic()
  P.playing, P.queue, P.idx = false, nil, 0
  P.shuffle, P.rep = false, "off"
  local prev = M.db and M.db.musicPrevCVars
  if prev then
    if prev.enable then SetCVar("Sound_EnableMusic", prev.enable) end
    if prev.vol then SetCVar("Sound_MusicVolume", prev.vol) end
    M.db.musicPrevCVars = nil
  end
  if M.db then M.db.musicLast = nil end
  M:Toast(L["Vuelve a sonar la música normal del juego"])
  Changed()
end

function M:MusicToggle()
  if P.playing then return M:MusicStop() end
  if Current() then return StartTrack() end
  local last = M.db and M.db.musicLast
  local alb = (last and ALBUMS[last.album]) or SOURCES[1].albums[1]
  M:MusicPlay(alb.pistas)
end

function M:MusicNext(auto)
  if not P.queue then return end
  local n = #P.queue
  if P.shuffle and n > 1 then
    local i = P.idx
    while i == P.idx do i = math.random(n) end
    P.idx = i
  elseif P.idx < n then
    P.idx = P.idx + 1
  elseif auto and P.rep ~= "all" then
    P.idx = 1
    return M:MusicStop()
  else
    P.idx = 1
  end
  StartTrack()
end

function M:MusicPrev()
  if not P.queue then return end
  if Elapsed() > 3 then return StartTrack() end
  P.idx = P.idx > 1 and P.idx - 1 or #P.queue
  StartTrack()
end

-- Avance automático cuando acaba la canción (las de duración desconocida suenan en bucle)
C_Timer.NewTicker(0.5, function()
  if not P.playing then return end
  local t = Current()
  local d = t and Duration(t)
  if d and Elapsed() >= d + 0.5 then
    if P.rep == "one" then StartTrack() else M:MusicNext(true) end
  elseif M.OnMusicTick then
    M:OnMusicTick()
  end
end)

-- Tras una pantalla de carga el juego reinicia la música: volvemos a ponerla desde el principio
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function()
  if P.playing then C_Timer.After(0.5, StartTrack) end
end)

------------------------------------------------------------
-- Piezas visuales
------------------------------------------------------------
local H
local function Glyph(parent, kind, size, r, g, b)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f.tex = {}
  local function T()
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetTexture(H.WHITE)
    f.tex[#f.tex + 1] = t
    return t
  end
  if kind == "play" then
    local t = T()
    t:SetSize(size * 0.8, size)
    t:SetPoint("CENTER", size * 0.08, 0)
    t:SetVertexOffset(3, 0, -size / 2)
    t:SetVertexOffset(4, 0, size / 2)
  elseif kind == "stop" then
    local t = T()
    t:SetSize(size * 0.8, size * 0.8)
    t:SetPoint("CENTER")
  elseif kind == "next" or kind == "prev" then
    local t = T()
    t:SetSize(size * 0.7, size)
    local bar = T()
    bar:SetSize(size * 0.18, size)
    if kind == "next" then
      t:SetPoint("LEFT")
      t:SetVertexOffset(3, 0, -size / 2)
      t:SetVertexOffset(4, 0, size / 2)
      bar:SetPoint("RIGHT")
    else
      t:SetPoint("RIGHT")
      t:SetVertexOffset(1, 0, -size / 2)
      t:SetVertexOffset(2, 0, size / 2)
      bar:SetPoint("LEFT")
    end
  elseif kind == "bars" then   -- ecualizador de "sonando ahora"
    for i = 1, 3 do
      local t = T()
      t:SetWidth(size / 4)
      t:SetPoint("BOTTOMLEFT", (i - 1) * size * 0.36, 0)
      t.base = i
    end
    f:SetScript("OnUpdate", function(self)
      local now = GetTime()
      for _, t in ipairs(self.tex) do
        t:SetHeight(size * (0.35 + 0.65 * math.abs(math.sin(now * (3 + t.base) + t.base))))
      end
    end)
  end
  function f:SetColor(r2, g2, b2)
    for _, t in ipairs(self.tex) do t:SetVertexColor(r2, g2, b2) end
  end
  f:SetColor(r or 1, g or 1, b or 1)
  return f
end

local function Gradient(tex, r, g, b, k1, k2)
  tex:SetTexture(H.WHITE)
  if tex.SetGradient and CreateColor then
    tex:SetGradient("VERTICAL", CreateColor(r * k1, g * k1, b * k1, 1), CreateColor(r * k2, g * k2, b * k2, 1))
  else
    tex:SetVertexColor(r * k2, g * k2, b * k2)
  end
end

-- Portada al estilo de las listas de Spotify: degradado con el título encima
local function Cover(parent, size)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints()
  f.shine = f:CreateTexture(nil, "BORDER")
  f.shine:SetPoint("TOPLEFT")
  f.shine:SetSize(size, size * 0.45)
  f.shine:SetColorTexture(1, 1, 1, 0.07)
  f.label = H.Text(f, math.max(7, math.floor(size / 7)), 1, 1, 1, "LEFT", size > 60 and "" or "")
  f.label:SetPoint("BOTTOMLEFT", size * 0.08, size * 0.08)
  f.label:SetPoint("RIGHT", -size * 0.08, 0)
  f.label:SetSpacing(1)
  f.mark = f:CreateTexture(nil, "ARTWORK")
  f.mark:SetSize(size * 0.1, size * 0.1)
  f.mark:SetPoint("TOPLEFT", size * 0.08, -size * 0.08)
  f.mark:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 1)
  function f:SetAlbum(alb)
    local c = alb.color
    Gradient(self.bg, c[1], c[2], c[3], 0.35, 1)
    self.label:SetText(AN(alb))
    self.label:SetShown(size >= 50)
  end
  return f
end

local function Topbar(scr, title, back)
  local h = CreateFrame("Frame", nil, scr)
  h:SetPoint("TOPLEFT")
  h:SetPoint("TOPRIGHT")
  h:SetHeight(34)
  h:SetFrameLevel(scr:GetFrameLevel() + 20)
  h.bg = H.Tex(h, "BACKGROUND", BGC, BGC, BGC, 0)
  h.bg:SetAllPoints()
  local b = CreateFrame("Button", nil, h)
  b:SetSize(32, 34)
  b:SetPoint("LEFT")
  local t = H.Text(b, 18, 1, 1, 1, "CENTER")
  t:SetPoint("CENTER")
  t:SetText(back == "down" and "v" or "<")
  b:SetScript("OnClick", function() if type(back) == "function" then back() else UI:Show(back or "home") end end)
  h.back, h.backText = b, t
  h.title = H.Text(h, 12, 1, 1, 1, "CENTER")
  h.title:SetPoint("LEFT", 36, 0)
  h.title:SetPoint("RIGHT", -36, 0)
  h.title:SetWordWrap(false)
  h.title:SetText(title or "")
  return h
end

local function MusicScroll(scr, top)
  local sf = CreateFrame("ScrollFrame", nil, scr)
  sf:SetPoint("TOPLEFT", 0, -(top or 0))
  sf:SetPoint("BOTTOMRIGHT", 0, MINI_H)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(H.SW, 1)
  sf:SetScrollChild(child)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 46)))
  end)
  sf.child = child
  return sf
end

local function DarkScreen(name)
  local scr = H.NewScreen(name, false)
  local bg = H.Tex(scr, "BACKGROUND", BGC, BGC, BGC, 1)
  bg:SetAllPoints()
  return scr
end

local function Greeting()
  local h = tonumber(date("%H")) or 12
  if h < 6 or h >= 21 then return L["Buenas noches"] elseif h < 13 then return L["Buenos días"] end
  return L["Buenas tardes"]
end

local function PackStatus()
  do return nil end
  local d = PackData()
  local total, hechas = d._total, d._hechas
  if not total then
    return L["El pack de Nakarada y OpenGameArt lo descarga el revelador de fotos. Actívalo con Instalar.bat."]
  end
  if hechas < total then
    return L["Música libre: "] .. hechas .. L[" de "] .. total .. L[" canciones listas. OpenGameArt se descarga sola; "] ..
      L["las de Nakarada se añaden a mano (entra en su álbum para ver cómo). Las nuevas se oyen tras reiniciar WoW."]
  end
  return nil
end

------------------------------------------------------------
-- Pantallas
------------------------------------------------------------
local function BuildMusicHome()
  local scr = DarkScreen("music")
  local top = Topbar(scr, "", "home")
  local sf = MusicScroll(scr, 34)
  local c = sf.child
  local SW = H.SW

  scr.hello = H.Text(c, 19, 1, 1, 1)
  scr.hello:SetPoint("TOPLEFT", 14, -4)

  -- "Sigue escuchando"
  local resume = CreateFrame("Button", nil, c)
  resume:SetSize(SW - 28, 52)
  resume:SetPoint("TOPLEFT", 14, -38)
  H.Tex(resume, "BACKGROUND", 0.17, 0.17, 0.17, 1):SetAllPoints()
  local hl = resume:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.06)
  resume.cover = Cover(resume, 52)
  resume.cover:SetPoint("LEFT")
  resume.t1 = H.Text(resume, 11, 1, 1, 1)
  resume.t1:SetPoint("TOPLEFT", 62, -10)
  resume.t1:SetPoint("RIGHT", -50, 0)
  resume.t1:SetWordWrap(false)
  resume.t2 = H.Text(resume, 10, GREY[1], GREY[2], GREY[3])
  resume.t2:SetPoint("TOPLEFT", 62, -28)
  resume.t2:SetPoint("RIGHT", -50, 0)
  resume.t2:SetWordWrap(false)
  local playC = H.Circle(resume, 32)
  playC:SetPoint("RIGHT", -10, 0)
  playC:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
  resume.glyph = Glyph(resume, "play", 12, 0, 0, 0)
  resume.glyph:SetPoint("CENTER", playC, "CENTER")
  resume:SetScript("OnClick", function() M:MusicToggle(); UI:Show("musicnow") end)
  scr.resume = resume

  local sec = H.Text(c, 14, 1, 1, 1)
  sec:SetPoint("TOPLEFT", 14, -106)
  sec:SetText(L["Tu biblioteca"])

  scr.cards = {}
  for i, src in ipairs(SOURCES) do
    local card = CreateFrame("Button", nil, c)
    card:SetSize(SW - 28, 64)
    card:SetPoint("TOPLEFT", 14, -130 - (i - 1) * 72)
    local h2 = card:CreateTexture(nil, "HIGHLIGHT")
    h2:SetAllPoints()
    h2:SetColorTexture(1, 1, 1, 0.06)
    local cov = Cover(card, 64)
    cov:SetPoint("LEFT")
    cov:SetAlbum(src)
    local t1 = H.Text(card, 13, 1, 1, 1)
    t1:SetPoint("TOPLEFT", 76, -14)
    t1:SetPoint("RIGHT", -6, 0)
    t1:SetText(AN(src))
    card.t2 = H.Text(card, 10, GREY[1], GREY[2], GREY[3])
    card.t2:SetPoint("TOPLEFT", 76, -34)
    card.t2:SetPoint("RIGHT", -6, 0)
    card.t2:SetWordWrap(false)
    card:SetScript("OnClick", function()
      if src.key == "wow" then UI:Show("musicsrc", src) else UI:Show("musicalbum", src.albums[1]) end
    end)
    card.src = src
    scr.cards[i] = card
  end

  local y = -130 - #SOURCES * 72 - 6
  scr.status = H.Text(c, 10, GREY[1], GREY[2], GREY[3])
  scr.status:SetPoint("TOPLEFT", 14, y)
  scr.status:SetWidth(SW - 28)
  scr.status:SetSpacing(2)

  local reset = H.Button(c, SW - 28, 32, L["Volver a la música del juego"], 0.17, 0.17, 0.17, 11)
  reset:SetPoint("TOPLEFT", scr.status, "BOTTOMLEFT", 0, -10)
  reset:SetScript("OnClick", function() M:MusicReset() end)

  local credits = CreateFrame("Button", nil, c)
  credits:SetSize(150, 22)
  credits:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -10)
  local ct = H.Text(credits, 10, 1, 1, 1)
  ct:SetPoint("LEFT")
  ct:SetText(L["Créditos y licencias >"])
  credits:SetScript("OnClick", function() UI:Show("musiccredits") end)

  function scr:Refresh()
    self.hello:SetText(Greeting())
    local t = Current()
    local last = M.db and M.db.musicLast
    if t then
      self.resume.cover:SetAlbum(t.album)
      self.resume.t1:SetText(TT(t))
      self.resume.t2:SetText(t.artist .. " · " .. AN(t.album))
    elseif last and ALBUMS[last.album] then
      self.resume.cover:SetAlbum(ALBUMS[last.album])
      self.resume.t1:SetText(LastTitle(last))
      self.resume.t2:SetText(L["Sigue escuchando"])
    else
      self.resume.cover:SetAlbum(SOURCES[1].albums[1])
      self.resume.t1:SetText(L["Empieza a escuchar"])
      self.resume.t2:SetText(L["Temas principales de WoW"])
    end
    for _, card in ipairs(self.cards) do
      local n, ok = 0, 0
      for _, alb in ipairs(card.src.albums) do
        for _, p in ipairs(alb.pistas) do n = n + 1; if Available(p) then ok = ok + 1 end end
      end
      if card.src.key == "wow" then
        card.t2:SetText(#card.src.albums .. L[" álbumes · "] .. n .. L[" canciones"])
      elseif ok < n then
        card.t2:SetText(ok .. L[" de "] .. n .. (card.src.key == "nak" and L[" canciones añadidas"] or L[" canciones descargadas"]))
      else
        card.t2:SetText(n .. L[" canciones · "] .. card.src.licencia)
      end
    end
    local st = PackStatus()
    self.status:SetText(st or L["Música libre: Alexander Nakarada (CC BY 4.0) y OpenGameArt (CC0)."])
    c:SetHeight(-y + 120)
  end
  function scr:OnMusicChanged() self:Refresh() end
end

local function BuildSource()
  local scr = DarkScreen("musicsrc")
  local top = Topbar(scr, "Música de WoW", "music")
  local sf = MusicScroll(scr, 34)
  local c = sf.child
  local SW = H.SW
  local CS = math.floor((SW - 14 * 3) / 2)
  scr.items = {}
  function scr:Refresh(src)
    src = src or SOURCES[1]
    top.title:SetText(AN(src))
    for i, alb in ipairs(src.albums) do
      local it = self.items[i]
      if not it then
        it = CreateFrame("Button", nil, c)
        it:SetSize(CS, CS + 34)
        it.cover = Cover(it, CS)
        it.cover:SetPoint("TOP")
        it.t1 = H.Text(it, 11, 1, 1, 1)
        it.t1:SetPoint("TOPLEFT", it.cover, "BOTTOMLEFT", 0, -5)
        it.t1:SetPoint("RIGHT")
        it.t1:SetWordWrap(false)
        it.t2 = H.Text(it, 9, GREY[1], GREY[2], GREY[3])
        it.t2:SetPoint("TOPLEFT", it.t1, "BOTTOMLEFT", 0, -2)
        it.t2:SetPoint("RIGHT")
        it.t2:SetWordWrap(false)
        local hl = it:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(it.cover)
        hl:SetColorTexture(1, 1, 1, 0.08)
        it:SetScript("OnClick", function(self) UI:Show("musicalbum", self.alb) end)
        self.items[i] = it
      end
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      it:ClearAllPoints()
      it:SetPoint("TOPLEFT", 14 + col * (CS + 14), -4 - row * (CS + 46))
      it.alb = alb
      it.cover:SetAlbum(alb)
      it.t1:SetText(AN(alb))
      it.t2:SetText(#alb.pistas .. L[" canciones"])
      it:Show()
    end
    for i = #src.albums + 1, #self.items do self.items[i]:Hide() end
    c:SetHeight(math.ceil(#src.albums / 2) * (CS + 46) + 10)
  end
end

local function BuildAlbum()
  local scr = DarkScreen("musicalbum")
  local top = Topbar(scr, "", function()
    local alb = scr.alb
    if alb and alb.fuente and alb.fuente.key == "wow" then UI:Show("musicsrc", alb.fuente) else UI:Show("music") end
  end)
  local sf = MusicScroll(scr, 0)
  local c = sf.child
  local SW = H.SW

  local head = CreateFrame("Frame", nil, c)
  head:SetPoint("TOPLEFT")
  head:SetSize(SW, 262)
  scr.headBg = head:CreateTexture(nil, "BACKGROUND")
  scr.headBg:SetAllPoints()
  scr.cover = Cover(head, 128)
  scr.cover:SetPoint("TOP", 0, -36)
  scr.title = H.Text(head, 17, 1, 1, 1)
  scr.title:SetPoint("TOPLEFT", 14, -172)
  scr.title:SetPoint("RIGHT", -14, 0)
  scr.title:SetWordWrap(false)
  scr.sub = H.Text(head, 10, GREY[1], GREY[2], GREY[3])
  scr.sub:SetPoint("TOPLEFT", scr.title, "BOTTOMLEFT", 0, -4)
  scr.sub:SetPoint("RIGHT", -14, 0)
  scr.sub:SetWordWrap(false)
  scr.info = H.Text(head, 10, GREY[1], GREY[2], GREY[3])
  scr.info:SetPoint("TOPLEFT", 14, -228)
  scr.info:SetPoint("RIGHT", -150, 0)
  scr.info:SetWordWrap(false)

  local playB = CreateFrame("Button", nil, head)
  playB:SetSize(46, 46)
  playB:SetPoint("TOPRIGHT", -12, -210)
  local pc = H.Circle(playB, 46)
  pc:SetPoint("CENTER")
  pc:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
  scr.playG = Glyph(playB, "play", 16, 0, 0, 0)
  scr.playG:SetPoint("CENTER")
  scr.stopG = Glyph(playB, "stop", 14, 0, 0, 0)
  scr.stopG:SetPoint("CENTER")
  playB:SetScript("OnClick", function()
    local t = Current()
    if P.playing and t and t.album == scr.alb then M:MusicStop() else M:MusicPlay(scr.alb.pistas) end
  end)

  local shuf = CreateFrame("Button", nil, head)
  shuf:SetSize(70, 24)
  shuf:SetPoint("RIGHT", playB, "LEFT", -10, 0)
  scr.shufT = H.Text(shuf, 10, GREY[1], GREY[2], GREY[3], "RIGHT")
  scr.shufT:SetPoint("RIGHT")
  scr.shufT:SetText(L["Aleatorio"])
  shuf:SetScript("OnClick", function() P.shuffle = not P.shuffle; Changed() end)

  -- Nakarada: su web no deja descargar desde programas, así que se añaden a mano
  local HOWTO_H = 104
  local howto = CreateFrame("Frame", nil, c)
  howto:SetPoint("TOPLEFT", 12, -266)
  howto:SetSize(SW - 24, HOWTO_H - 8)
  H.Tex(howto, "BACKGROUND", 0.16, 0.16, 0.16, 1):SetAllPoints()
  local bar = H.Tex(howto, "ARTWORK", GREEN[1], GREEN[2], GREEN[3], 1)
  bar:SetPoint("TOPLEFT")
  bar:SetPoint("BOTTOMLEFT")
  bar:SetWidth(3)
  local ht = H.Text(howto, 11, 1, 1, 1)
  ht:SetPoint("TOPLEFT", 12, -9)
  ht:SetText(L["Cómo añadir estas canciones"])
  local hb = H.Text(howto, 10, GREY[1], GREY[2], GREY[3])
  hb:SetPoint("TOPLEFT", 12, -28)
  hb:SetPoint("RIGHT", -10, 0)
  hb:SetSpacing(3)
  hb:SetText(L["1. En free-stock-music.com busca Alexander Nakarada y pulsa \"Free Download\".\n"] ..
    L["2. Mete los mp3 en la carpeta \"Musica Forever Mobile\" del escritorio.\n"] ..
    L["3. Reinicia WoW."])
  howto:Hide()
  scr.howto, scr.HOWTO_H = howto, HOWTO_H

  scr.rows = {}
  local RH = 44
  local function Row(i)
    local r = scr.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, c)
    r:SetSize(SW, RH)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r.num = H.Text(r, 11, GREY[1], GREY[2], GREY[3], "CENTER")
    r.num:SetPoint("LEFT", 6, 0)
    r.num:SetWidth(22)
    r.eq = Glyph(r, "bars", 12, GREEN[1], GREEN[2], GREEN[3])
    r.eq:SetPoint("CENTER", r.num, "CENTER", 0, 0)
    r.t1 = H.Text(r, 12, 1, 1, 1)
    r.t1:SetPoint("TOPLEFT", 34, -8)
    r.t1:SetPoint("RIGHT", -46, 0)
    r.t1:SetWordWrap(false)
    r.t2 = H.Text(r, 10, GREY[1], GREY[2], GREY[3])
    r.t2:SetPoint("TOPLEFT", 34, -25)
    r.t2:SetPoint("RIGHT", -46, 0)
    r.t2:SetWordWrap(false)
    r.dur = H.Text(r, 10, GREY[1], GREY[2], GREY[3], "RIGHT")
    r.dur:SetPoint("RIGHT", -12, 0)
    r:SetScript("OnClick", function(self)
      if not Available(self.t) then
        return M:Toast(self.t.pack == "nak" and L["Esta canción aún no está en tu carpeta de música"] or L["Esta canción aún se está descargando"])
      end
      M:MusicPlay(scr.alb.pistas, self.i)
    end)
    scr.rows[i] = r
    return r
  end

  function scr:OnOpen(alb)
    self.alb = alb or self.alb
    sf:SetVerticalScroll(0)
  end

  function scr:Refresh()
    local alb = self.alb
    if not alb then return end
    local col = alb.color
    Gradient(self.headBg, col[1], col[2], col[3], 0.12, 0.7)
    self.cover:SetAlbum(alb)
    self.title:SetText(AN(alb))
    self.sub:SetText(SB(alb))
    top.title:SetText("")
    local total, ok, unknown = 0, 0, false
    local cur = Current()
    for i, t in ipairs(alb.pistas) do
      local r = Row(i)
      r.t, r.i = t, i
      local avail = Available(t)
      local d = Duration(t)
      if avail then ok = ok + 1 end
      if d then total = total + d else unknown = true end
      local isCur = cur == t
      r.num:SetText(i)
      r.num:SetShown(not (isCur and P.playing))
      r.eq:SetShown(isCur and P.playing)
      r.t1:SetText(TT(t))
      if isCur then r.t1:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
      elseif avail then r.t1:SetTextColor(1, 1, 1)
      else r.t1:SetTextColor(0.45, 0.45, 0.45) end
      r.t2:SetText(avail and t.artist or (t.pack == "nak" and L["Sin añadir: mira arriba cómo"] or L["Descargando…"]))
      r.dur:SetText(d and Clock(d) or (avail and "bucle" or ""))
      r:Show()
    end
    for i = #alb.pistas + 1, #self.rows do self.rows[i]:Hide() end
    local info = #alb.pistas .. L[" canciones"]
    if total > 0 then info = info .. " · " .. L["%d min"]:format(math.floor(total / 60)) .. (unknown and L[" aprox."] or "") end
    if ok < #alb.pistas then info = info .. " · " .. ok .. (alb.key == "nak" and L[" añadidas"] or L[" descargadas"]) end
    self.info:SetText(info)
    local showHow = false
    self.howto:SetShown(showHow)
    local rowTop = 266 + (showHow and self.HOWTO_H or 0)
    for i = 1, #alb.pistas do
      self.rows[i]:ClearAllPoints()
      self.rows[i]:SetPoint("TOPLEFT", 0, -rowTop - (i - 1) * RH)
    end
    local mine = cur and cur.album == alb and P.playing
    self.playG:SetShown(not mine)
    self.stopG:SetShown(mine)
    if P.shuffle then self.shufT:SetTextColor(GREEN[1], GREEN[2], GREEN[3]) else self.shufT:SetTextColor(GREY[1], GREY[2], GREY[3]) end
    c:SetHeight(rowTop + #alb.pistas * RH + 10)
  end
  function scr:OnMusicChanged() self:Refresh() end
end

local function BuildNowPlaying()
  local scr = DarkScreen("musicnow")
  local SW = H.SW
  scr.bg = scr:CreateTexture(nil, "BACKGROUND", nil, 1)
  scr.bg:SetAllPoints()
  local top = Topbar(scr, "", function() UI:Show(scr.backTo or "music", scr.backArg) end)
  top.backText:SetText("v")
  scr.from = H.Text(top, 9, 1, 1, 1, "CENTER")
  scr.from:SetPoint("TOP", 0, -6)
  scr.from:SetText(L["REPRODUCIENDO DESDE"])
  top.title:ClearAllPoints()
  top.title:SetPoint("TOP", 0, -18)
  top.title:SetWidth(SW - 80)
  M:ApplyFont(top.title, 11, "")

  local cs = SW - 56
  scr.cover = Cover(scr, cs)
  scr.cover:SetPoint("TOP", 0, -48)
  scr.title = H.Text(scr, 16, 1, 1, 1)
  scr.title:SetPoint("TOPLEFT", 28, -60 - cs)
  scr.title:SetPoint("RIGHT", -28, 0)
  scr.title:SetWordWrap(false)
  scr.artist = H.Text(scr, 11, GREY[1], GREY[2], GREY[3])
  scr.artist:SetPoint("TOPLEFT", scr.title, "BOTTOMLEFT", 0, -4)
  scr.artist:SetPoint("RIGHT", -28, 0)
  scr.artist:SetWordWrap(false)

  local barY = -106 - cs
  local track = H.Tex(scr, "ARTWORK", 0.35, 0.35, 0.35, 1)
  track:SetPoint("TOPLEFT", 28, barY)
  track:SetSize(SW - 56, 3)
  scr.fill = H.Tex(scr, "OVERLAY", 1, 1, 1, 1)
  scr.fill:SetPoint("TOPLEFT", track, "TOPLEFT")
  scr.fill:SetHeight(3)
  scr.fill:SetWidth(1)
  scr.knob = H.Circle(scr, 10, "OVERLAY")
  scr.knob:SetVertexColor(1, 1, 1)
  scr.tA = H.Text(scr, 9, GREY[1], GREY[2], GREY[3])
  scr.tA:SetPoint("TOPLEFT", track, "BOTTOMLEFT", 0, -6)
  scr.tB = H.Text(scr, 9, GREY[1], GREY[2], GREY[3], "RIGHT")
  scr.tB:SetPoint("TOPRIGHT", track, "BOTTOMRIGHT", 0, -6)
  scr.trackW = SW - 56

  local cy = barY - 52
  local playB = CreateFrame("Button", nil, scr)
  playB:SetSize(56, 56)
  playB:SetPoint("TOP", 0, cy + 18)
  local pc = H.Circle(playB, 56)
  pc:SetPoint("CENTER")
  pc:SetVertexColor(1, 1, 1)
  scr.playG = Glyph(playB, "play", 18, 0, 0, 0)
  scr.playG:SetPoint("CENTER")
  scr.stopG = Glyph(playB, "stop", 16, 0, 0, 0)
  scr.stopG:SetPoint("CENTER")
  playB:SetScript("OnClick", function() M:MusicToggle() end)

  local function Small(kind, x, fn)
    local b = CreateFrame("Button", nil, scr)
    b:SetSize(36, 36)
    b:SetPoint("CENTER", playB, "CENTER", x, 0)
    local g = Glyph(b, kind, 16, 1, 1, 1)
    g:SetPoint("CENTER")
    b:SetScript("OnClick", fn)
    return b
  end
  Small("prev", -64, function() M:MusicPrev() end)
  Small("next", 64, function() M:MusicNext() end)

  local function Pill(x, fn)
    local b = CreateFrame("Button", nil, scr)
    b:SetSize(56, 24)
    b:SetPoint("CENTER", playB, "CENTER", x, 0)
    b.t = H.Text(b, 9, GREY[1], GREY[2], GREY[3], "CENTER")
    b.t:SetPoint("CENTER")
    b.dot = H.Tex(b, "ARTWORK", GREEN[1], GREEN[2], GREEN[3], 1)
    b.dot:SetSize(4, 4)
    b.dot:SetPoint("TOP", b.t, "BOTTOM", 0, -2)
    b:SetScript("OnClick", fn)
    return b
  end
  scr.shuf = Pill(-112, function() P.shuffle = not P.shuffle; Changed() end)
  scr.rep = Pill(112, function()
    P.rep = (P.rep == "off" and "all") or (P.rep == "all" and "one") or "off"
    Changed()
  end)

  -- volumen de la música del juego
  local vy = cy - 46
  local vl = H.Text(scr, 9, GREY[1], GREY[2], GREY[3])
  vl:SetPoint("TOPLEFT", 28, vy)
  vl:SetText(L["Volumen"])
  local vol = CreateFrame("Button", nil, scr)
  vol:SetPoint("TOPLEFT", 80, vy + 4)
  vol:SetSize(SW - 108, 14)
  local vt = H.Tex(vol, "ARTWORK", 0.35, 0.35, 0.35, 1)
  vt:SetPoint("LEFT")
  vt:SetSize(SW - 108, 3)
  scr.vfill = H.Tex(vol, "OVERLAY", GREEN[1], GREEN[2], GREEN[3], 1)
  scr.vfill:SetPoint("LEFT")
  scr.vfill:SetHeight(3)
  local function SetVol(self)
    local x = (GetCursorPosition() / self:GetEffectiveScale()) - self:GetLeft()
    local v = math.max(0, math.min(1, x / self:GetWidth()))
    SetCVar("Sound_MusicVolume", string.format("%.2f", v))
    scr:UpdateVol()
  end
  vol:SetScript("OnMouseDown", function(self) self.drag = true; SetVol(self) end)
  vol:SetScript("OnMouseUp", function(self) self.drag = false end)
  vol:SetScript("OnUpdate", function(self)
    if not self.drag then return end
    if not IsMouseButtonDown("LeftButton") then self.drag = false; return end
    SetVol(self)
  end)
  function scr:UpdateVol()
    local v = tonumber(GetCVar("Sound_MusicVolume") or 1) or 1
    self.vfill:SetWidth(math.max(1, (SW - 108) * v))
  end

  local reset = CreateFrame("Button", nil, scr)
  reset:SetSize(SW - 56, 26)
  reset:SetPoint("TOP", 0, vy - 20)
  local rb = H.Tex(reset, "BACKGROUND", 1, 1, 1, 0.08)
  rb:SetAllPoints()
  local rt = H.Text(reset, 10, 1, 1, 1, "CENTER")
  rt:SetPoint("CENTER")
  rt:SetText(L["Volver a la música del juego"])
  reset:SetScript("OnClick", function() M:MusicReset() end)

  scr.note = H.Text(scr, 9, GREY[1], GREY[2], GREY[3], "CENTER")
  scr.note:SetPoint("TOP", reset, "BOTTOM", 0, -8)
  scr.note:SetWidth(SW - 40)

  function scr:OnOpen()
    local cur = UI.prevScreen
    if cur and cur ~= "musicnow" then self.backTo, self.backArg = cur, UI.prevArg end
  end

  function scr:Tick()
    local t = Current()
    local d = t and Duration(t)
    local e = Elapsed()
    if d then
      local f = math.min(1, e / d)
      self.fill:SetWidth(math.max(1, self.trackW * f))
      self.tA:SetText(Clock(e))
      self.tB:SetText(Clock(d))
    else
      self.fill:SetWidth(P.playing and self.trackW or 1)
      self.tA:SetText(P.playing and Clock(e) or "0:00")
      self.tB:SetText(t and "bucle" or "")
    end
    self.knob:ClearAllPoints()
    self.knob:SetPoint("CENTER", self.fill, "RIGHT", 0, 0)
  end

  function scr:Refresh()
    local t = Current()
    local last = M.db and M.db.musicLast
    local alb = (t and t.album) or (last and ALBUMS[last.album]) or SOURCES[1].albums[1]
    local col = alb.color
    Gradient(self.bg, col[1], col[2], col[3], 0.08, 0.55)
    self.cover:SetAlbum(alb)
    top.title:SetText(AN(alb))
    self.title:SetText(t and TT(t) or L["Nada sonando"])
    self.artist:SetText(t and t.artist or L["Elige una canción"])
    self.playG:SetShown(not P.playing)
    self.stopG:SetShown(P.playing)
    self.shuf.t:SetText(L["Aleatorio"])
    self.shuf.t:SetTextColor(P.shuffle and GREEN[1] or GREY[1], P.shuffle and GREEN[2] or GREY[2], P.shuffle and GREEN[3] or GREY[3])
    self.shuf.dot:SetShown(P.shuffle)
    local on = P.rep ~= "off"
    self.rep.t:SetText(P.rep == "one" and L["Repetir 1"] or L["Repetir"])
    self.rep.t:SetTextColor(on and GREEN[1] or GREY[1], on and GREEN[2] or GREY[2], on and GREEN[3] or GREY[3])
    self.rep.dot:SetShown(on)
    self.note:SetText((t and not Duration(t)) and L["Esta canción no tiene duración conocida: suena en bucle hasta que pases a la siguiente."] or "")
    self:UpdateVol()
    self:Tick()
  end
  function scr:OnMusicChanged() self:Refresh() end
end

local function BuildCredits()
  local scr = DarkScreen("musiccredits")
  Topbar(scr, L["Créditos y licencias"], "music")
  local sf = MusicScroll(scr, 34)
  local c = sf.child
  local txt = H.Text(c, 10, 0.85, 0.85, 0.85)
  txt:SetPoint("TOPLEFT", 14, -6)
  txt:SetWidth(H.SW - 28)
  txt:SetSpacing(3)
  local lines = {
    L["|cffffffffMúsica de WoW|r"],
    L["Bandas sonoras de World of Warcraft (c) Blizzard Entertainment. Se reproducen desde los archivos de tu propio juego: el addon no incluye ese audio."],
    "",
    "|cffffffffAlexander Nakarada|r - creatorchords.com",
    L["Licencia Creative Commons Atribución 4.0 (CC BY 4.0): creativecommons.org/licenses/by/4.0"],
  }
  for _, p in ipairs(PACKS[1].pistas) do
    lines[#lines + 1] = "- \"" .. p[4] .. L["\" de Alexander Nakarada (creatorchords.com), CC BY 4.0"]
  end
  lines[#lines + 1] = L["Cambios: convertidas de MP3 a OGG para que el addon pese menos."]
  lines[#lines + 1] = ""
  lines[#lines + 1] = "|cffffffffOpenGameArt|r - opengameart.org"
  lines[#lines + 1] = L["Dominio público (CC0). No piden crédito, pero se lo damos igual:"]
  for _, p in ipairs(PACKS[2].pistas) do
    lines[#lines + 1] = "- \"" .. p[4] .. L["\" de "] .. p[5]
  end
  txt:SetText(table.concat(lines, "\n"))
  function scr:Refresh() c:SetHeight(txt:GetStringHeight() + 20) end
end

-- Mini reproductor en la parte de abajo de las pantallas de música
local MUSIC_SCREENS = { music = true, musicsrc = true, musicalbum = true, musiccredits = true }
local mini

local function BuildMini()
  local SW = H.SW
  mini = CreateFrame("Button", nil, UI.screen)
  mini:SetSize(SW - 12, MINI_H - 6)
  mini:SetPoint("BOTTOM", 0, 4)
  mini:SetFrameLevel(UI.screen:GetFrameLevel() + 60)
  mini.bg = mini:CreateTexture(nil, "BACKGROUND")
  mini.bg:SetAllPoints()
  mini.cover = Cover(mini, 34)
  mini.cover:SetPoint("LEFT", 5, 1)
  mini.t1 = H.Text(mini, 11, 1, 1, 1)
  mini.t1:SetPoint("TOPLEFT", 46, -8)
  mini.t1:SetPoint("RIGHT", -44, 0)
  mini.t1:SetWordWrap(false)
  mini.t2 = H.Text(mini, 9, GREY[1], GREY[2], GREY[3])
  mini.t2:SetPoint("TOPLEFT", 46, -24)
  mini.t2:SetPoint("RIGHT", -44, 0)
  mini.t2:SetWordWrap(false)
  local pb = CreateFrame("Button", nil, mini)
  pb:SetSize(36, 36)
  pb:SetPoint("RIGHT", -4, 0)
  mini.playG = Glyph(pb, "play", 14, 1, 1, 1)
  mini.playG:SetPoint("CENTER")
  mini.stopG = Glyph(pb, "stop", 12, 1, 1, 1)
  mini.stopG:SetPoint("CENTER")
  pb:SetScript("OnClick", function() M:MusicToggle() end)
  mini.prog = H.Tex(mini, "OVERLAY", 1, 1, 1, 0.9)
  mini.prog:SetPoint("BOTTOMLEFT", 5, 0)
  mini.prog:SetHeight(2)
  mini:SetScript("OnClick", function() UI:Show("musicnow") end)
  mini:Hide()
end

local function UpdateMini()
  if not mini then return end
  local t = Current()
  local show = t and UI.phone and UI.phone:IsShown() and MUSIC_SCREENS[UI.current]
  mini:SetShown(show and true or false)
  if not show then return end
  local c = t.album.color
  mini.bg:SetColorTexture(c[1] * 0.45, c[2] * 0.45, c[3] * 0.45, 1)
  mini.cover:SetAlbum(t.album)
  mini.t1:SetText(TT(t))
  mini.t2:SetText(t.artist)
  mini.playG:SetShown(not P.playing)
  mini.stopG:SetShown(P.playing)
  local d = Duration(t)
  local w = H.SW - 22
  mini.prog:SetWidth(math.max(1, (P.playing and (d and math.min(1, Elapsed() / d) or 1) or 0) * w))
end

function M:OnMusicChanged()
  UpdateMini()
  if UI.phone and UI.phone:IsShown() then
    local scr = UI.screens[UI.current]
    if scr and scr.OnMusicChanged and (MUSIC_SCREENS[UI.current] or UI.current == "musicnow") then
      scr:OnMusicChanged()
    end
  end
end

function M:OnMusicTick()
  if not (UI.phone and UI.phone:IsShown()) then return end
  UpdateMini()
  if UI.current == "musicnow" then UI.screens.musicnow:Tick() end
end

table.insert(UI.extra, function()
  H = UI.H
  BuildMusicHome()
  BuildSource()
  BuildAlbum()
  BuildNowPlaying()
  BuildCredits()
  BuildMini()
  -- recordar de qué pantalla venimos (para la flecha de "Reproduciendo") y mostrar el mini reproductor
  local orig = UI.Show
  function UI:Show(name, arg)
    if name ~= UI.current then UI.prevScreen, UI.prevArg = UI.current, UI.currentArg end
    orig(self, name, arg)
    UpdateMini()
  end
end)
