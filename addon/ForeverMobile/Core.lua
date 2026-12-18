-- Forever Mobile - lógica (chats, contactos, llamadas, cámara)
local ADDON, M = ...
local L = M.L
_G.ForeverMobile = M

M.PREFIX = "AZMOVIL"
M.VERSION = "0.23.0"

local DEFAULTS = {
  chats = {},      -- [clave] = { display, msgs = { {me, text, t} }, unread, last }
  gallery = {},    -- fotos (la más reciente primero)
  calls = {},      -- registro de llamadas
  hideUI = true,   -- ocultar la interfaz al hacer fotos
  openOnMsg = false,
  avatars = {},    -- fotos de perfil de tus amigos con el addon (pixel art)
  scale = 0.9,
}

------------------------------------------------------------
-- Utilidades
------------------------------------------------------------
local function IsSecret(v)
  return issecretvalue ~= nil and v ~= nil and issecretvalue(v)
end
M.IsSecret = IsSecret

local function Short(name)
  if not name or IsSecret(name) or name == "" then return nil end
  local n = Ambiguate and Ambiguate(name, "none") or name
  return (n:gsub("%-.*$", ""))
end
M.Short = Short

function M:Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33dd99Forever Mobile:|r " .. tostring(msg))
end

-- Estado de Forever Mobile Companion (el programa de Windows que revela las fotos)
function M:CompanionVersion()
  return type(ForeverMobile_Companion) == "table" and ForeverMobile_Companion.version or nil
end

function M:CompanionText()
  local v = M:CompanionVersion()
  if v then return L["Companion %s: fotos reales activadas."]:format(v) end
  return L["Para ver tus capturas reales instala Forever Mobile Companion (búscalo en GitHub)."]
end

function M:Toast(msg)
  if M.ShowToast then M:ShowToast(L["Forever Mobile"], msg) else M:Print(msg) end
end

local function Changed(kind, key)
  if M.OnDataChanged then M:OnDataChanged(kind, key) end
end

------------------------------------------------------------
-- Contactos (amigos del juego + amigos de Battle.net)
------------------------------------------------------------
M.contacts, M.contactByKey, M.keyByChar = {}, {}, {}

function M:RefreshContacts()
  local list, byKey, byChar = {}, {}, {}
  local function add(c)
    if byKey[c.key] then return end
    byKey[c.key] = c
    list[#list + 1] = c
    if c.char then
      local s = Short(c.char)
      if s then byChar[s] = c.key end
    end
  end

  if C_FriendList and C_FriendList.GetNumFriends then
    for i = 1, (C_FriendList.GetNumFriends() or 0) do
      local info = C_FriendList.GetFriendInfoByIndex(i)
      if info and info.name and not IsSecret(info.name) then
        local key = Short(info.name)
        if key then
          add({ key = key, display = key, char = key, kind = "wow",
                online = info.connected and true or false,
                area = info.area, class = info.className, level = info.level })
        end
      end
    end
  end

  if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    for i = 1, (BNGetNumFriends() or 0) do
      local a = C_BattleNet.GetFriendAccountInfo(i)
      if a and a.battleTag and not IsSecret(a.battleTag) then
        local g = a.gameAccountInfo
        local char, inGame, area
        if g and g.isOnline and g.clientProgram == BNET_CLIENT_WOW and g.characterName and g.characterName ~= "" then
          if (not WOW_PROJECT_ID) or (not g.wowProjectID) or g.wowProjectID == WOW_PROJECT_ID then
            char = g.characterName
            inGame = true
            area = g.areaName
          end
        end
        add({ key = "bn:" .. a.battleTag, display = (a.battleTag:gsub("#%d+$", "")), kind = "bn",
              bnID = a.bnetAccountID, online = (g and g.isOnline) and true or false,
              inGame = inGame, char = char, area = area })
      end
    end
  end

  table.sort(list, function(a, b)
    local ao = a.char and a.online and 2 or (a.online and 1 or 0)
    local bo = b.char and b.online and 2 or (b.online and 1 or 0)
    if ao ~= bo then return ao > bo end
    return a.display:lower() < b.display:lower()
  end)
  M.contacts, M.contactByKey, M.keyByChar = list, byKey, byChar
end

function M:GetContact(key)
  local c = M.contactByKey[key]
  if c then return c end
  local chat = M.db.chats[key]
  if key:sub(1, 3) == "bn:" then
    return { key = key, display = chat and chat.display or (key:sub(4):gsub("#%d+$", "")), kind = "bn", online = false }
  end
  -- alguien que no está en tu lista (te escribió un susurro)
  return { key = key, display = chat and chat.display or key, char = key, kind = "wow" }
end

function M:KeyForChar(name)
  local s = Short(name)
  if not s then return nil end
  return M.keyByChar[s] or s
end

function M:StatusText(c)
  if c.kind == "bn" then
    if c.inGame then return L["En WoW Forever"] .. ((c.area and c.area ~= "") and (" · " .. c.area) or "") end
    if c.online then return L["En Battle.net"] end
    return L["Desconectado"]
  end
  if c.online == true then return (c.area and c.area ~= "") and c.area or L["Conectado"] end
  if c.online == false then return L["Desconectado"] end
  return ""
end

function M:CanCall(c)
  return c and c.char and c.online ~= false
end

------------------------------------------------------------
-- Chats
------------------------------------------------------------
function M:GetChat(key, display)
  local c = M.db.chats[key]
  if not c then
    c = { display = display or key, msgs = {}, unread = 0, last = 0 }
    M.db.chats[key] = c
  end
  if display and display ~= "" then c.display = display end
  return c
end

function M:AddMessage(key, display, fromMe, text)
  local c = M:GetChat(key, display)
  local now = time()
  local msg = { me = fromMe, text = text, t = now }
  if M.AttachPhoto then M:AttachPhoto(key, msg, fromMe) end
  c.msgs[#c.msgs + 1] = msg
  while #c.msgs > 300 do table.remove(c.msgs, 1) end
  c.last = now
  if not fromMe and not (M.IsChatOpen and M:IsChatOpen(key)) then
    c.unread = (c.unread or 0) + 1
    if M.Notify then M:Notify(key, c.display, text) end
  end
  Changed("chat", key)
end

function M:MarkRead(key)
  local c = M.db.chats[key]
  if c and (c.unread or 0) > 0 then
    c.unread = 0
    Changed("read", key)
  end
end

function M:TotalUnread()
  local n = 0
  for _, c in pairs(M.db.chats) do n = n + (c.unread or 0) end
  return n
end

local function SendWhisper(text, target)
  if C_ChatInfo and C_ChatInfo.SendChatMessage then
    C_ChatInfo.SendChatMessage(text, "WHISPER", nil, target)
  else
    SendChatMessage(text, "WHISPER", nil, target)
  end
end

-- Lo enviado se guarda cuando el juego lo confirma (eventos *_INFORM)
function M:SendText(key, text)
  text = text and (text:gsub("^%s+", ""):gsub("%s+$", ""))
  if not key or not text or text == "" then return end
  M:SendQuestMeta(key, text)
  if key:sub(1, 3) == "bn:" then
    M:RefreshContacts()
    local c = M.contactByKey[key]
    if c and c.bnID and c.online then
      BNSendWhisper(c.bnID, text)
    else
      M:Toast(L["Este contacto no está conectado a Battle.net"])
    end
  else
    SendWhisper(text, key)
  end
end

------------------------------------------------------------
-- Misiones: de qué zona son, si son de mazmorra/banda, y compartirlas con el grupo
------------------------------------------------------------
function M:QuestZoneFromLog(id)
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return nil end
  local header
  for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
    local info = C_QuestLog.GetInfo(i)
    if info then
      if info.isHeader then header = info.title elseif info.questID == id then return header end
    end
  end
  return nil
end

function M:QuestTag(id)
  if not (C_QuestLog and C_QuestLog.GetQuestTagInfo) then return nil end
  local ok, t = pcall(C_QuestLog.GetQuestTagInfo, id)
  if ok and type(t) == "table" and t.tagName and not IsSecret(t.tagName) and t.tagName ~= "" then return t.tagName end
  return nil
end

-- zona y tipo de una misión: de tu diario o de lo que te contó quien te la envió
function M:QuestMeta(id)
  id = tonumber(id)
  if not id then return nil end
  M.db.questMeta = M.db.questMeta or {}
  local e = M.db.questMeta[id]
  local zone = (e and e.z ~= "" and e.z) or M:QuestZoneFromLog(id)
  local tag = (e and e.t ~= "" and e.t) or M:QuestTag(id)
  if (zone or tag) and not e then M.db.questMeta[id] = { z = zone or "", t = tag or "" } end
  return zone, tag
end

-- si el mensaje lleva una misión y el otro tiene el addon, le decimos de dónde es antes del susurro
function M:SendQuestMeta(key, text)
  local c = M.contactByKey and M.contactByKey[key]
  local char = (c and c.char) or (key:sub(1, 3) ~= "bn:" and key) or nil
  for id in text:gmatch("|Hquest:(%d+)") do
    local zone, tag = M:QuestMeta(id)
    if char and (zone or tag) and M.hasAddon[Short(char)] then
      M:Send(Short(char), "QI " .. id .. " " .. (zone or ""):gsub("\t", " ") .. "\t" .. (tag or ""))
    end
  end
end

function M:OnQuestInfo(rest)
  local id, zone, tag = (rest or ""):match("^(%d+) ([^\t]*)\t(.*)$")
  if not id then return end
  M.db.questMeta = M.db.questMeta or {}
  M.db.questMeta[tonumber(id)] = { z = zone, t = tag }
end

-- Compartir una misión con el grupo (si la otra persona no está, se la invita y se comparte al entrar)
function M:ShareQuest(questID, key)
  if not (C_QuestLog and C_QuestLog.SetSelectedQuest and QuestLogPushQuest) then
    return M:Toast(L["Aquí no se pueden compartir misiones"])
  end
  if C_QuestLog.IsPushableQuest and not C_QuestLog.IsPushableQuest(questID) then
    return M:Toast(L["Esta misión no se puede compartir"])
  end
  local c = key and M.contactByKey and M.contactByKey[key]
  local char = (c and c.char) or (key and key:sub(1, 3) ~= "bn:" and key) or nil
  char = char and Short(char)
  local function push()
    C_QuestLog.SetSelectedQuest(questID)
    if pcall(QuestLogPushQuest) then M:Toast(L["Misión compartida con tu grupo"]) end
  end
  if IsInGroup() and (not char or UnitInParty(char) or UnitInRaid(char)) then return push() end
  if not char then return M:Toast(L["Para compartir una misión tenéis que estar en grupo"]) end
  M.pendingShare = { id = questID, char = char, t = GetTime() }
  M:InviteToGroup(char)
  M:Toast(L["Cuando entre en tu grupo, la misión se le compartirá sola"])
end

------------------------------------------------------------
-- Llamadas (voz de grupo de Blizzard)
------------------------------------------------------------
function M:Send(target, msg)
  if target and C_ChatInfo and C_ChatInfo.SendAddonMessage then
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, M.PREFIX, msg, "WHISPER", target)
    if M.debug then M:Print("-> " .. target .. ": " .. msg .. " (" .. tostring(ok and res or "error") .. ")") end
  end
end

-- Quién tiene el addon (se descubre con PING/PONG o con cualquier mensaje del addon)
M.hasAddon = {}
M.pendingPhotos = {}   -- fotos de esta sesión, aún sin revelar
M.PHOTO_DIR = "Interface\\AddOns\\ForeverMobile\\fotos\\"

function M:PendingCount()
  local n = 0
  for _ in pairs(M.pendingPhotos) do n = n + 1 end
  return n
end
local lastPing = {}

function M:PingChar(name)
  local s = Short(name)
  if not s then return end
  local now = GetTime()
  if lastPing[s] and now - lastPing[s] < 20 then return end
  lastPing[s] = now
  M:Send(s, "PING " .. M:MyAvatarVer())
end

function M:PingContacts()
  for _, c in ipairs(M.contacts) do
    if c.char and c.online then M:PingChar(c.char) end
  end
end

function M:HasAddon(c)
  return c and c.char and M.hasAddon[Short(c.char)] or false
end

------------------------------------------------------------
-- Zumbidos (como el Messenger de antes)
------------------------------------------------------------
local lastBuzzOut, lastBuzzIn = {}, {}

function M:AddEvent(key, display, fromMe, kind)
  local c = M:GetChat(key, display)
  local now = time()
  c.msgs[#c.msgs + 1] = { me = fromMe, kind = kind, text = "", t = now }
  while #c.msgs > 300 do table.remove(c.msgs, 1) end
  c.last = now
  Changed("chat", key)
end

function M:SendBuzz(key)
  M:RefreshContacts()
  local c = M:GetContact(key)
  if not M:CanCall(c) then return M:Toast(c.display .. L[" no está conectado en WoW Forever"]) end
  local now = GetTime()
  if lastBuzzOut[key] and now - lastBuzzOut[key] < 10 then
    return M:Toast(L["Espera un poco antes de enviar otro zumbido"])
  end
  lastBuzzOut[key] = now
  local target = Short(c.char)
  M:Send(target, "BUZZ")
  if not M.hasAddon[target] then
    SendWhisper(L["¡BZZZ! Te he enviado un zumbido (con el addon Forever Mobile te vibraría el móvil)."], target)
  end
  M:AddEvent(key, c.display, true, "buzz")
  if M.OnBuzz then M:OnBuzz(key, true) end
end

function M:ReceiveBuzz(sender)
  local now = GetTime()
  if lastBuzzIn[sender] and now - lastBuzzIn[sender] < 5 then return end
  lastBuzzIn[sender] = now
  local key = M:KeyForChar(sender)
  local c = M.contactByKey[key]
  M:AddEvent(key, c and c.display or sender, false, "buzz")
  pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
  if FlashClientIcon then FlashClientIcon() end
  if M.OnBuzz then M:OnBuzz(key, false) end
end

local function CallChanged()
  if M.OnCallChanged then M:OnCallChanged() end
end

local function CancelTimer()
  if M.callTimer then M.callTimer:Cancel(); M.callTimer = nil end
end

function M:StartRing(incoming)
  M:StopRing()
  local id
  if incoming then
    id = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
  else
    id = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
  end
  local function ring() pcall(PlaySound, id, "Master") end
  ring()
  M.ringTicker = C_Timer.NewTicker(incoming and 3 or 2.5, ring)
  if incoming and FlashClientIcon then FlashClientIcon() end
end

function M:StopRing()
  if M.ringTicker then M.ringTicker:Cancel(); M.ringTicker = nil end
end

function M:StartVideoCall(key)
  M:StartCall(key, true)
end

function M:StartCall(key, video)
  if not key then return end
  if M.call then return M:Toast(L["Ya tienes una llamada en curso"]) end
  M:RefreshContacts()
  local c = M:GetContact(key)
  if not M:CanCall(c) then
    return M:Toast(c.display .. L[" no está conectado en WoW Forever"])
  end
  local target = Short(c.char)
  if IsInGroup() and not UnitInParty(target) then
    return M:Toast(L["Sal de tu grupo para poder llamar"])
  end
  M.call = { state = "calling", partner = target, key = key, display = c.display, outgoing = true, video = video and true or nil }
  M:Send(target, video and "RINGV" or "RING")
  M:StartRing(false)
  CancelTimer()
  M.callTimer = C_Timer.NewTimer(30, function()
    if M.call and M.call.state == "calling" then
      M:Send(M.call.partner, "HANGUP")
      M:EndCall(L["Sin respuesta"], "nocontesta")
    end
  end)
  -- si en 6 s no confirma que le está sonando, seguramente no tiene el addon
  local thisCall = M.call
  C_Timer.After(6, function()
    if M.call == thisCall and thisCall.state == "calling" and not thisCall.acked then
      -- no tiene el addon (o no le llegó): ofrecemos llamar igualmente
      thisCall.noAddon = true
      M:StopRing()
      CancelTimer()
      M.callTimer = C_Timer.NewTimer(45, function()
        if M.call == thisCall and thisCall.state == "calling" then M:EndCall(L["Llamada cancelada"], "cancelada") end
      end)
      CallChanged()
    end
  end)
  CallChanged()
end

-- Llamar a alguien sin el addon: invitación a grupo + aviso por susurro.
-- Él tendrá que unirse a la voz con el icono de auriculares del juego.
function M:ForceCall()
  local call = M.call
  if not call or not call.outgoing or call.state ~= "calling" then return end
  CancelTimer()
  call.state = "connecting"
  call.forced = true
  SendWhisper(L["Te estoy llamando por la voz del grupo: acepta la invitación y pulsa el icono de auriculares para unirte."], call.partner)
  if UnitInParty(call.partner) then
    M:CallConnected()
  else
    call.madeGroup = true
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    invite(call.partner)
    M.callTimer = C_Timer.NewTimer(60, function()
      if M.call == call and call.state == "connecting" then M:EndCall(L["No ha aceptado el grupo"], "nocontesta") end
    end)
  end
  CallChanged()
end

function M:AcceptCall()
  local call = M.call
  if call and call.outgoing and call.noAddon then return M:ForceCall() end
  if not call or call.state ~= "ringing" then return end
  M:StopRing()
  CancelTimer()
  call.state = "connecting"
  M:Send(call.partner, "ACCEPT")
  if UnitInParty(call.partner) then
    M:CallConnected()
  else
    M.callTimer = C_Timer.NewTimer(20, function()
      if M.call == call and call.state == "connecting" then
        M:Send(call.partner, "HANGUP")
        M:EndCall(L["No se pudo conectar la llamada"], "fallida")
      end
    end)
  end
  CallChanged()
end

function M:DeclineCall()
  local call = M.call
  if call and call.state == "ringing" then
    M:Send(call.partner, "DECLINE")
    M:EndCall(L["Llamada rechazada"], "rechazada")
  end
end

function M:HangUp()
  local call = M.call
  if not call then return end
  M:Send(call.partner, "HANGUP")
  if call.state == "active" then
    M:EndCall(L["Llamada finalizada"], "ok")
  else
    M:EndCall(L["Llamada cancelada"], "cancelada")
  end
end

function M:JoinVoice()
  if not (C_VoiceChat and C_VoiceChat.RequestJoinChannelByChannelType) then
    return M:Toast(L["El chat de voz no está disponible"])
  end
  if C_VoiceChat.IsLoggedIn and not C_VoiceChat.IsLoggedIn() then
    M:Toast(L["Activa el chat de voz en Opciones > Audio > Chat de voz"])
  end
  local types = Enum and Enum.ChatChannelType or {}
  local ct = types.PrivateParty or 2
  if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
    ct = types.PublicParty or 3
  end
  local ok = pcall(C_VoiceChat.RequestJoinChannelByChannelType, ct, true)
  if not ok then
    M:Toast(L["No pude entrar en la voz del grupo: pulsa el icono de auriculares"])
  end
end

function M:LeaveVoice()
  if not (C_VoiceChat and C_VoiceChat.GetActiveChannelID) then return end
  local id = C_VoiceChat.GetActiveChannelID()
  if id and not IsSecret(id) then pcall(C_VoiceChat.DeactivateChannel, id) end
end

function M:CallConnected()
  local call = M.call
  if not call or call.state == "active" then return end
  CancelTimer()
  M:StopRing()
  call.state = "active"
  call.start = GetTime()
  M:JoinVoice()
  M:SendLook(call.partner)
  M:StartStateSync()
  -- el canal de voz del grupo a veces tarda en existir: segundo intento
  C_Timer.After(3, function()
    if M.call == call and call.state == "active" and C_VoiceChat and C_VoiceChat.GetActiveChannelID
       and not C_VoiceChat.GetActiveChannelID() then
      M:JoinVoice()
    end
  end)
  CallChanged()
end

function M:EndCall(reason, result)
  local call = M.call
  if not call then return end
  M.call = nil
  M:StopRing()
  CancelTimer()
  local dur = call.start and math.floor(GetTime() - call.start) or 0
  if call.state == "active" then M:LeaveVoice() end
  if call.madeGroup and IsInGroup() and GetNumGroupMembers() <= 2 then
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if leave then pcall(leave) end
  end
  table.insert(M.db.calls, 1, { key = call.key, display = call.display, out = call.outgoing,
                                t = time(), dur = dur, result = result })
  while #M.db.calls > 60 do table.remove(M.db.calls) end
  if reason then M:Toast(reason) end
  CallChanged()
  Changed("calls")
end

function M:IsMuted()
  return C_VoiceChat and C_VoiceChat.IsMuted and C_VoiceChat.IsMuted() or false
end

function M:ToggleMute()
  if C_VoiceChat and C_VoiceChat.ToggleMuted then pcall(C_VoiceChat.ToggleMuted) end
  C_Timer.After(0.3, CallChanged)
end

------------------------------------------------------------
-- Videollamadas: modelos 3D de los personajes
------------------------------------------------------------
-- ranuras visibles del equipo (cabeza, hombros, camisa, pecho, cintura, piernas, pies,
-- muñecas, manos, espalda, armas y tabardo)
local LOOK_SLOTS = { 1, 3, 4, 5, 6, 7, 8, 9, 10, 15, 16, 17, 19 }

-- Envía cómo es tu personaje, por si el otro no te tiene cerca para verte en 3D
function M:SendLook(target)
  if not target then return end
  local _, _, raceID = UnitRace("player")
  local sex = UnitSex("player")
  if raceID and sex and not IsSecret(raceID) then
    M:Send(target, "LOOK " .. raceID .. " " .. sex)
  end
  local n = 0
  for _, slot in ipairs(LOOK_SLOTS) do
    local link = GetInventoryItemLink("player", slot)
    if link and not IsSecret(link) then
      local item = link:match("|H(item:[^|]+)|h")
      if item then
        n = n + 1
        C_Timer.After(n * 0.15, function() M:Send(target, "ITEM " .. slot .. " " .. item) end)
      end
    end
  end
end

-- Lo que hace tu personaje (quieto, andando, corriendo, saltando, lanzando, montado, muerto),
-- para que en la videollamada tu modelo se mueva como tú, casi en tiempo real
local ANIM = { stand = 0, walk = 4, run = 5, jump = 38, cast = 52, mount = 91, dead = 6, swim = 41 }
function M:MyAnimState()
  if UnitIsDeadOrGhost("player") then return ANIM.dead end
  if IsMounted() then return ANIM.mount end
  if IsFalling() then return ANIM.jump end
  local ok, speed = pcall(GetUnitSpeed, "player")
  speed = (ok and type(speed) == "number" and not IsSecret(speed)) and speed or 0
  if IsSwimming() and speed > 0 then return ANIM.swim end
  if speed > 0 then return speed < 4 and ANIM.walk or ANIM.run end
  local okc, cast = pcall(UnitCastingInfo, "player")
  local okh, chan = pcall(UnitChannelInfo, "player")
  if (okc and cast) or (okh and chan) then return ANIM.cast end
  return ANIM.stand
end

function M:StartStateSync()
  if M.stateTicker then M.stateTicker:Cancel() end
  local last, lastSent = nil, 0
  M.stateTicker = C_Timer.NewTicker(0.25, function()
    local call = M.call
    if not call or call.state ~= "active" then M.stateTicker:Cancel(); M.stateTicker = nil; return end
    local a = M:MyAnimState()
    if M.OnVideoEvent then M:OnVideoEvent("state", a, true) end
    local now = GetTime()
    -- se avisa al otro solo cuando cambia (como mucho 3 veces por segundo) o cada 5 s por si se perdió algo
    if (a ~= last and now - lastSent > 0.33) or now - lastSent > 5 then
      last, lastSent = a, now
      M:Send(call.partner, "ST " .. a)
    end
  end)
end

-- la unidad de grupo de la otra persona ("party1"...), si está en tu grupo
function M:PartnerUnit()
  local call = M.call
  if not call then return nil end
  local raid = IsInRaid()
  local n = raid and 40 or 4
  for i = 1, n do
    local u = (raid and "raid" or "party") .. i
    local name = UnitName(u)
    if name and not IsSecret(name) and Short(name) == call.partner then return u end
  end
  local extra = { "target", "focus", "mouseover" }
  for i = 1, 40 do extra[#extra + 1] = "nameplate" .. i end
  for _, u in ipairs(extra) do
    if UnitExists(u) and UnitIsPlayer(u) then
      local name = UnitName(u)
      if name and not IsSecret(name) and Short(name) == call.partner then return u end
    end
  end
  return nil
end

function M:SetVideo(on, fromPartner)
  local call = M.call
  if not call then return end
  call.video = on and true or nil
  if not fromPartner then M:Send(call.partner, on and "VIDEO 1" or "VIDEO 0") end
  CallChanged()
end

M.EMOTES = {
  -- números de animación de WoW: 67 saludar, 70 reír, 80 aplaudir, 69 bailar, 77 llorar, 76 beso
  { "Saludar", 67 }, { "Reír", 70 }, { "Aplaudir", 80 }, { "Bailar", 69 }, { "Llorar", 77 }, { "Beso", 76 },
}

function M:SendEmote(anim)
  local call = M.call
  if not call or call.state ~= "active" then return end
  M:Send(call.partner, "EMOTE " .. anim)
  if M.OnVideoEvent then M:OnVideoEvent("emote", anim, true) end
end

function M:OnCallMessage(cmd, sender, rest)
  local call = M.call
  if cmd == "RINGV" then cmd = "RING"; rest = "video" end
  if cmd == "RING" then
    if call then
      if call.partner ~= sender then M:Send(sender, "BUSY") end
      return
    end
    if IsInGroup() and not UnitInParty(sender) then return M:Send(sender, "BUSY") end
    M:RefreshContacts()
    local key = M:KeyForChar(sender)
    local c = M.contactByKey[key]
    M.call = { state = "ringing", partner = sender, key = key, display = c and c.display or sender, outgoing = false,
               video = (rest == "video") or nil }
    M:Send(sender, "RINGING")
    M:StartRing(true)
    CancelTimer()
    local thisCall = M.call
    M.callTimer = C_Timer.NewTimer(30, function()
      if M.call == thisCall and thisCall.state == "ringing" then M:EndCall(L["Llamada perdida"], "perdida") end
    end)
    CallChanged()
    return
  end

  if not call or call.partner ~= sender then return end

  if cmd == "RINGING" then
    call.acked = true
    if call.noAddon and call.state == "calling" then
      call.noAddon = nil
      M:StartRing(false)
    end
    CallChanged()
  elseif cmd == "ACCEPT" and call.state == "calling" then
    M:StopRing()
    CancelTimer()
    call.state = "connecting"
    if UnitInParty(sender) then
      M:CallConnected()
    else
      call.madeGroup = true
      local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
      invite(sender)
      M.callTimer = C_Timer.NewTimer(20, function()
        if M.call == call and call.state == "connecting" then
          M:Send(sender, "HANGUP")
          M:EndCall(L["No se pudo conectar la llamada"], "fallida")
        end
      end)
    end
    CallChanged()
  elseif cmd == "DECLINE" then
    M:EndCall(L["Ha rechazado la llamada"], "rechazada")
  elseif cmd == "BUSY" then
    M:EndCall(L["Está ocupado"], "ocupado")
  elseif cmd == "HANGUP" then
    if call.state == "ringing" then
      M:EndCall(L["Llamada perdida"], "perdida")
    else
      M:EndCall(L["Llamada finalizada"], "ok")
    end
  elseif cmd == "VIDEO" then
    M:SetVideo(rest == "1", true)
  elseif cmd == "ST" then
    local anim = tonumber(rest)
    if anim and call.state == "active" and M.OnVideoEvent then M:OnVideoEvent("state", anim, false) end
  elseif cmd == "EMOTE" then
    local anim = tonumber(rest)
    if anim and call.state == "active" and M.OnVideoEvent then M:OnVideoEvent("emote", anim, false) end
  elseif cmd == "LOOK" then
    local race, sex = (rest or ""):match("^(%d+) (%d+)$")
    if race then
      call.look = call.look or { items = {} }
      call.look.race, call.look.sex = tonumber(race), tonumber(sex)
      if M.OnVideoEvent then M:OnVideoEvent("look") end
    end
  elseif cmd == "ITEM" then
    local slot, item = (rest or ""):match("^(%d+) (item:[%-%d:]+)$")
    if slot then
      call.look = call.look or { items = {} }
      call.look.items[tonumber(slot)] = item
      if M.OnVideoEvent then M:OnVideoEvent("look") end
    end
  end
end

------------------------------------------------------------
-- Cámara y galería
------------------------------------------------------------
function M:TakePhoto()
  if M.shooting then return end
  local shot = { t = time(), hid = false }
  M.shooting = shot
  if M.HidePhoneForPhoto then M:HidePhoneForPhoto() end
  if M.db.hideUI and not InCombatLockdown() and UIParent:IsShown() then
    UIParent:Hide()
    shot.hid = true
  end
  C_Timer.After(0.25, function()
    if M.shooting == shot then
      shot.t = time()
      shot.taken = pcall(Screenshot)
    end
  end)
  -- por si el juego no avisa con SCREENSHOT_SUCCEEDED: si se llamó a Screenshot, la guardamos
  C_Timer.After(2.5, function()
    if M.shooting == shot then M:FinishPhoto(shot.taken) end
  end)
end

function M:BuildPhotoEntry(t)
  local fmt = (GetCVar and GetCVar("screenshotFormat")) or "jpeg"
  local ext = (fmt == "png" and "png") or (fmt == "tga" and "tga") or "jpg"
  local zone, sub = GetZoneText(), GetSubZoneText()
  if IsSecret(zone) then zone = nil end
  if IsSecret(sub) then sub = nil end
  local e = { t = t, file = "WoWScrnShot_" .. date("%m%d%y_%H%M%S", t) .. "." .. ext,
              zone = zone or L["Lugar desconocido"], sub = sub, note = "", char = UnitName("player") }
  local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
  if ok and mapID and not IsSecret(mapID) then
    e.map = mapID
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if ok2 and pos then
      local x, y = pos:GetXY()
      if x and y and not IsSecret(x) then e.x, e.y = x, y end
    end
  end
  if IsInGroup() then
    local names, me = {}, UnitName("player")
    local raid = IsInRaid()
    local n = raid and GetNumGroupMembers() or (GetNumGroupMembers() - 1)
    for i = 1, n do
      local nm = UnitName((raid and "raid" or "party") .. i)
      if nm and not IsSecret(nm) and nm ~= me and #names < 6 then names[#names + 1] = nm end
    end
    if #names > 0 then e.with = table.concat(names, ", ") end
  end
  return e
end

function M:FinishPhoto(ok)
  local shot = M.shooting
  if not shot then return end
  M.shooting = nil
  if shot.hid then UIParent:Show() end
  local entry
  if ok then
    entry = M:BuildPhotoEntry(shot.t)
    table.insert(M.db.gallery, 1, entry)
    M.pendingPhotos[entry] = true   -- se podrá ver tras /reload (el revelador la copia al addon)
    Changed("gallery")
  end
  if M.ShowPhoneAfterPhoto then M:ShowPhoneAfterPhoto(entry) end
end

function M:ShowPhotoOnMap(e)
  if not (e and e.map and e.x) then return M:Toast(L["Esta foto no tiene ubicación"]) end
  local ok = pcall(function()
    if C_Map.CanSetUserWaypointOnMap(e.map) then
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(e.map, e.x, e.y))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
      end
    end
    OpenWorldMap(e.map)
  end)
  if not ok then M:Toast(L["No se pudo abrir el mapa ahora"]) end
end

------------------------------------------------------------
-- Eventos
------------------------------------------------------------
local handlers = {}

local function BNKey(bnID)
  if not bnID or IsSecret(bnID) or not C_BattleNet then return end
  local a = C_BattleNet.GetAccountInfoByID(bnID)
  if a and a.battleTag and not IsSecret(a.battleTag) then
    return "bn:" .. a.battleTag, (a.battleTag:gsub("#%d+$", ""))
  end
end

local function OnWhisper(text, name, fromMe)
  if not text or IsSecret(text) or IsSecret(name) then return end
  local s = Short(name)
  if not s then return end
  local key = M:KeyForChar(s)
  local c = M.contactByKey[key]
  M:AddMessage(key, c and c.display or s, fromMe, text)
end

function handlers.CHAT_MSG_WHISPER(text, sender) OnWhisper(text, sender, false) end
function handlers.CHAT_MSG_WHISPER_INFORM(text, target) OnWhisper(text, target, true) end

function handlers.CHAT_MSG_BN_WHISPER(text, ...)
  if not text or IsSecret(text) then return end
  local bnID = select(12, ...)
  local key, disp = BNKey(bnID)
  if key then M:AddMessage(key, disp, false, text) end
end

function handlers.CHAT_MSG_BN_WHISPER_INFORM(text, ...)
  if not text or IsSecret(text) then return end
  local bnID = select(12, ...)
  local key, disp = BNKey(bnID)
  if key then M:AddMessage(key, disp, true, text) end
end

function handlers.CHAT_MSG_ADDON(prefix, msg, channel, sender)
  if prefix ~= M.PREFIX or IsSecret(msg) or IsSecret(sender) then return end
  local s = Short(sender)
  if not s or s == Short(UnitName("player")) then return end
  if M.debug then M:Print("<- " .. s .. ": " .. msg) end
  local cmd = msg:match("^(%u+)")
  if not cmd then return end
  if not M.hasAddon[s] then
    M.hasAddon[s] = true
    Changed("contacts")
  end
  if cmd:sub(1, 2) == "FL" then
    if M.OnLFL then M:OnLFL(cmd, s, msg:match("^%u+%s+(.+)$"), channel) end
  elseif cmd == "PH" then
    M:OnPhotoChunk(s, msg:match("^%u+%s+(.+)$"))
  elseif cmd == "PING" then
    M:Send(s, "PONG " .. M:MyAvatarVer())
    M:OnAvatarVer(s, msg:match("^%u+%s+(%S+)"))
  elseif cmd == "PONG" or cmd == "AVVER" then
    M:OnAvatarVer(s, msg:match("^%u+%s+(%S+)"))
  elseif cmd == "AVREQ" then
    M:SendAvatar(s)
  elseif cmd == "AV" then
    M:OnAvatarChunk(s, msg:match("^%u+%s+(.+)$"))
  elseif cmd == "BUZZ" then
    M:ReceiveBuzz(s)
  elseif cmd == "QI" then
    M:OnQuestInfo(msg:match("^%u+%s+(.+)$"))
  else
    M:OnCallMessage(cmd, s, msg:match("^%u+%s+(.+)$"))
  end
end

function handlers.PARTY_INVITE_REQUEST(name)
  local call = M.call
  if call and call.state == "connecting" and not call.outgoing and not IsSecret(name) and Short(name) == call.partner then
    call.madeGroup = true
    AcceptGroup()
    StaticPopup_Hide("PARTY_INVITE")
  end
end

function handlers.GROUP_ROSTER_UPDATE()
  local ps = M.pendingShare
  if ps and GetTime() - ps.t < 120 and (UnitInParty(ps.char) or UnitInRaid(ps.char)) then
    M.pendingShare = nil
    C_Timer.After(1, function() M:ShareQuest(ps.id, ps.char) end)
  end
  local call = M.call
  if not call then return end
  if call.state == "connecting" and UnitInParty(call.partner) then
    M:CallConnected()
  elseif call.state == "active" and not UnitInParty(call.partner) then
    M:EndCall(L["Llamada finalizada"], "ok")
  end
end

function handlers.SCREENSHOT_SUCCEEDED()
  if M.shooting then C_Timer.After(0.05, function() M:FinishPhoto(true) end) end
end

function handlers.SCREENSHOT_FAILED()
  if M.shooting then M:FinishPhoto(false) end
end

local refreshPending
local function QueueContacts()
  if refreshPending then return end
  refreshPending = true
  C_Timer.After(1, function()
    refreshPending = false
    M:RefreshContacts()
    Changed("contacts")
  end)
end
handlers.FRIENDLIST_UPDATE = QueueContacts
handlers.BN_FRIEND_INFO_CHANGED = QueueContacts
handlers.BN_FRIEND_ACCOUNT_ONLINE = QueueContacts
handlers.BN_FRIEND_ACCOUNT_OFFLINE = QueueContacts

-- quién está hablando por voz (para mover la boca en la videollamada)
function handlers.VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED(memberID, channelID, isSpeaking)
  local call = M.call
  if not (call and call.state == "active" and call.video and M.OnVideoEvent) then return end
  if IsSecret(memberID) or IsSecret(isSpeaking) then return end
  local ok, me = pcall(C_VoiceChat.GetLocalPlayerMemberID, channelID)
  M:OnVideoEvent("speak", isSpeaking and true or false, ok and me == memberID)
end

function handlers.PLAYER_LOGIN()
  local faction = UnitFactionGroup("player")
  M.db.me = {
    name = UnitName("player"),
    region = GetCurrentRegionName and GetCurrentRegionName() or nil,
    faction = (faction == "Alliance" or faction == "Horde") and faction or nil,
  }
  M:RefreshContacts()
  if M.BuildUI then M:BuildUI() end
  if C_FriendList and C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
  -- al rato, preguntar a los amigos conectados si tienen el addon (y su foto de perfil)
  C_Timer.After(20, function() M:RefreshContacts(); M:PingContacts() end)
  M:ApplySocialKey()
end

------------------------------------------------------------
-- La tecla de Amigos (O por defecto) abre el móvil en vez de la ventana de amigos
------------------------------------------------------------
local keyBtn = CreateFrame("Button", "ForeverMobileKeyButton", UIParent)
keyBtn:RegisterForClicks("AnyDown", "AnyUp")
keyBtn:SetScript("OnClick", function()
  local now = GetTime()
  if keyBtn.last and now - keyBtn.last < 0.25 then return end -- pulsar y soltar cuenta como una vez
  keyBtn.last = now
  if M.TogglePhone then M:TogglePhone() end
end)

local keyOwner = CreateFrame("Frame")
keyOwner:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_REGEN_ENABLED" then
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    M:ApplySocialKey()
  end
end)

function M:ApplySocialKey()
  if not M.db then return end
  if InCombatLockdown() then
    keyOwner:RegisterEvent("PLAYER_REGEN_ENABLED") -- en combate no se pueden cambiar teclas: al salir
    return
  end
  ClearOverrideBindings(keyOwner)
  if M.db.replaceSocial == false then return end
  for _, action in ipairs({ "TOGGLESOCIAL", "TOGGLEFRIENDSTAB" }) do
    for _, key in ipairs({ GetBindingKey(action) }) do
      if key then SetOverrideBindingClick(keyOwner, false, key, "ForeverMobileKeyButton") end
    end
  end
end

-- Si cambias la tecla de Amigos en las opciones del juego, se vuelve a aplicar al cerrarlas
C_Timer.After(0, function()
  for _, name in ipairs({ "SettingsPanel", "KeyBindingFrame" }) do
    local f = _G[name]
    if f and f.HookScript then f:HookScript("OnHide", function() C_Timer.After(0.2, function() M:ApplySocialKey() end) end) end
  end
end)

-- La ventana de amigos de siempre sigue disponible desde Ajustes o con /movil amigos
function M:OpenGameFriends()
  local ui = M.UI
  if ui and ui.phone and ui.phone:IsShown() then ui.phone:Hide() end
  if ToggleFriendsFrame then
    if not (FriendsFrame and FriendsFrame:IsShown()) then ToggleFriendsFrame(1) end
  elseif FriendsFrame then
    ShowUIPanel(FriendsFrame)
  end
end

local function InitDB()
  -- datos de cuando el addon se llamaba Azeroth Móvil: se pasan al nombre nuevo una sola vez
  if ForeverMobileDB == nil and type(AzerothMovilDB) == "table" then ForeverMobileDB = AzerothMovilDB end
  AzerothMovilDB = nil
  ForeverMobileDB = ForeverMobileDB or {}
  for k, v in pairs(DEFAULTS) do
    if ForeverMobileDB[k] == nil then
      ForeverMobileDB[k] = (type(v) == "table") and {} or v
    end
  end
  M.db = ForeverMobileDB
  if M.InitLang then M:InitLang() end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    local name = ...
    if name == ADDON then
      InitDB()
      if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(M.PREFIX)
      end
    end
    return
  end
  if not M.db then return end
  local h = handlers[event]
  if h then h(...) end
end)

for _, e in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
  "CHAT_MSG_ADDON", "PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE",
  "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED", "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED",
  "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE",
}) do
  pcall(ev.RegisterEvent, ev, e)
end

------------------------------------------------------------
-- Comandos
------------------------------------------------------------
SLASH_AZEROTHMOVIL1 = "/movil"
SLASH_AZEROTHMOVIL2 = "/azm"
SlashCmdList.AZEROTHMOVIL = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "foto" then
    M:TakePhoto()
  elseif msg == "amigos" then
    M:OpenGameFriends()
  elseif msg == "musica" then
    if M.MusicReset then M:MusicReset() end
  elseif msg == "colgar" then
    M:HangUp()
  elseif msg == "borrarpin" then
    if M.BankResetPin then M:BankResetPin() end
  elseif msg == "debug" then
    M.debug = not M.debug
    M:Print(L["Modo depuración "] .. (M.debug and L["activado: verás los mensajes del addon en el chat"] or "desactivado"))
  elseif msg == "reset" then
    M.db.pos, M.db.btnPos = nil, nil
    ReloadUI()
  else
    if M.TogglePhone then M:TogglePhone() end
  end
end

------------------------------------------------------------
-- Adjuntos: contactos y ubicación
------------------------------------------------------------
-- Una tarjeta de contacto viaja como texto normal, así la entiende también quien no tiene el addon:
--   [Contacto] Wens - Wens#2924          (amigo de Battle.net: su BattleTag)
--   [Contacto] Mysclaw - personaje de WoW
function M:ContactCardText(c)
  if c.kind == "bn" then
    return "[Contacto] " .. c.display .. " - " .. c.key:sub(4)
  end
  return "[Contacto] " .. c.display .. " - personaje de WoW"
end

function M:ParseContactCard(text)
  if not text or IsSecret(text) then return nil end
  local name, value = text:match("^%[Contacto%] (.-) %- (.+)$")
  if not name then return nil end
  return name, value, value:match("^[^#%s]+#%d+$") ~= nil
end

function M:AddContactFromCard(name, value, isTag)
  if isTag then
    if BNSendFriendInvite and pcall(BNSendFriendInvite, value) then
      M:Toast(L["Solicitud de amistad enviada a "] .. value)
    else
      M:Toast(L["No pude enviarla. Añade a mano el BattleTag "] .. value)
    end
  else
    if C_FriendList and C_FriendList.AddFriend and pcall(C_FriendList.AddFriend, name) then
      M:Toast(name .. L[" añadido a tu lista de amigos"])
    else
      M:Toast(L["No pude añadir a "] .. name)
    end
  end
end

-- Enlace de chincheta del mapa con tu posición actual (clicable para quien lo recibe)
function M:LocationLink()
  local ok, link = pcall(function()
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID or IsSecret(mapID) then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not C_Map.CanSetUserWaypointOnMap(mapID) then return nil end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    return C_Map.GetUserWaypointHyperlink()
  end)
  if ok and link then return link end
  M:Toast(L["Aquí no se puede compartir la ubicación"])
  return nil
end

------------------------------------------------------------
-- Cola de envío de mensajes del addon (no pasarse del límite de WoW)
------------------------------------------------------------
local sendQ, pumping = {}, false
local tokens, lastRefill = 8, 0

local function Pump()
  local now = GetTime()
  tokens = math.min(8, tokens + (now - lastRefill))
  lastRefill = now
  while tokens >= 1 and #sendQ > 0 do
    local it = table.remove(sendQ, 1)
    M:Send(it[1], it[2])
    tokens = tokens - 1
  end
  if #sendQ > 0 then C_Timer.After(1, Pump) else pumping = false end
end

function M:QueueSend(target, msg)
  sendQ[#sendQ + 1] = { target, msg }
  if not pumping then
    pumping = true
    if lastRefill == 0 then lastRefill = GetTime() end
    Pump()
  end
end

function M:IsMe(name)
  local s = Short(name)
  return s ~= nil and s == Short(UnitName("player"))
end

------------------------------------------------------------
-- Ubicaciones: enlace de chincheta y ruta
------------------------------------------------------------
function M:PinLink(map, x, y)
  local ok, link = pcall(function()
    if not C_Map.CanSetUserWaypointOnMap(map) then return nil end
    local prev = C_Map.HasUserWaypoint() and C_Map.GetUserWaypoint() or nil
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
    local l = C_Map.GetUserWaypointHyperlink()
    if prev then C_Map.SetUserWaypoint(prev) else C_Map.ClearUserWaypoint() end
    return l
  end)
  return ok and link or nil
end

-- busca un mapa que admita marcas: el de la foto o, si no (ciudades, interiores), el de la zona que lo contiene
local function WaypointPoint(map, x, y)
  local m, px, py = map, x, y
  for _ = 1, 6 do
    if not m then return nil end
    local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, m)
    if ok and can then return m, px, py end
    local info = C_Map.GetMapInfo(m)
    local parent = info and info.parentMapID
    if not parent or parent == 0 then return nil end
    local okw, cont, world = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(px, py))
    if not okw or not world then return nil end
    local okp, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, parent)
    if not okp or not pos then return nil end
    px, py = pos:GetXY()
    m = parent
  end
  return nil
end

function M:RouteTo(map, x, y)
  if not (map and x and y) then return M:Toast(L["Esta foto no tiene ubicación"]) end
  local wm, wx, wy = WaypointPoint(map, x, y)
  local ok = wm and pcall(function()
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(wm, wx, wy))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
      C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
  end)
  -- abre el mapa en el sitio para que se vea dónde es
  pcall(function()
    if not InCombatLockdown() then
      if OpenWorldMap then OpenWorldMap(wm or map)
      elseif WorldMapFrame then ShowUIPanel(WorldMapFrame); WorldMapFrame:SetMapID(wm or map) end
    end
  end)
  M:Toast(ok and L["Ruta marcada: sigue la flecha y la distancia que salen en pantalla"]
             or L["No se puede marcar una ruta a ese sitio desde aquí"])
end

-- saca mapa y coordenadas de un enlace de chincheta del texto
function M:LocFromText(text)
  if not text or IsSecret(text) then return nil end
  local map, x, y = text:match("|Hworldmap:(%d+):(%d+):(%d+)")
  if map then return { map = tonumber(map), x = tonumber(x) / 10000, y = tonumber(y) / 10000 } end
  return nil
end

------------------------------------------------------------
-- Fotos por chat (pixel art 64x64 para quien tenga el addon)
------------------------------------------------------------
M.photoIn, M.photoOut, M.photoOutId, M.photoRx = {}, {}, {}, {}
local PH_CHUNK = 230

function M:PhotoTag(text)
  if not text or IsSecret(text) then return nil end
  return text:match("^%[Foto (%x%x%x%x)%]")
end

-- poda: como mucho 20 fotos con datos por chat (el resto se queda solo con el texto)
local function TrimPhotos(c)
  local n = 0
  for i = #c.msgs, 1, -1 do
    local m = c.msgs[i]
    if m.px then
      n = n + 1
      if n > 20 then m.px = nil; m.pxGone = true end
    end
  end
end

function M:AttachPhoto(key, msg, fromMe)
  local tag = M:PhotoTag(msg.text)
  if not tag then return end
  msg.photoTag = tag
  if fromMe then
    msg.px = M.photoOut[tag]
    msg.imgId = M.photoOutId[tag]
  else
    msg.px = M.photoIn[key .. ":" .. tag]
  end
end

function M:SendPhotoTo(key, e)
  if not key or not e then return end
  local id = M.ImageIdForEntry and M:ImageIdForEntry(e)
  local img = id and M.imageById and M.imageById[id]
  if not (img and img.px) then
    return M:Toast(L["Esta foto aún no está revelada: pulsa \"Revelar\" en la galería"])
  end
  local c = M:GetContact(key)
  local tag = string.format("%04x", math.random(0, 65535))
  M.photoOut[tag] = img.px
  M.photoOutId[tag] = id
  local place = ((e.sub and e.sub ~= "") and (e.sub .. ", ") or "") .. (e.zone or "")
  local text = "[Foto " .. tag .. "] " .. place
  if e.x then text = text .. string.format(" (%.1f, %.1f)", e.x * 100, e.y * 100) end
  local link = (e.map and e.x) and M:PinLink(e.map, e.x, e.y) or nil
  if link and #text + #link + 1 <= 250 then text = text .. " " .. link end
  if c.char and c.online ~= false then
    local target = Short(c.char)
    local px = img.px
    local total = math.ceil(#px / PH_CHUNK)
    for k = 1, total do
      M:QueueSend(target, "PH " .. tag .. " " .. k .. " " .. total .. " " .. px:sub((k - 1) * PH_CHUNK + 1, k * PH_CHUNK))
    end
  end
  M:SendText(key, text)
end

function M:OnPhotoChunk(sender, rest)
  local tag, k, total, data = (rest or ""):match("^(%x%x%x%x) (%d+) (%d+) (.+)$")
  if not tag then return end
  k, total = tonumber(k), tonumber(total)
  if total > 30 then return end
  local key = M:KeyForChar(sender)
  local bk = key .. ":" .. tag
  local buf = M.photoRx[bk]
  if not buf or buf.total ~= total then buf = { total = total, parts = {}, got = 0 }; M.photoRx[bk] = buf end
  if not buf.parts[k] then buf.parts[k] = data; buf.got = buf.got + 1 end
  local c = M.db.chats[key]
  if buf.got < total then
    if c then
      for i = #c.msgs, 1, -1 do
        local m = c.msgs[i]
        if not m.me and m.photoTag == tag then m.pxProgress = math.floor(buf.got * 100 / total); break end
      end
      if M.OnDataChanged then M:OnDataChanged("chat", key) end
    end
    return
  end
  local px = table.concat(buf.parts)
  M.photoRx[bk] = nil
  M.photoIn[bk] = px
  if c then
    for i = #c.msgs, 1, -1 do
      local m = c.msgs[i]
      if not m.me and m.photoTag == tag then m.px = px; m.pxProgress = nil; TrimPhotos(c); break end
    end
    if M.OnDataChanged then M:OnDataChanged("chat", key) end
  end
end

------------------------------------------------------------
-- Foto de perfil para tus amigos (pixel art, solo amigos agregados con el addon)
------------------------------------------------------------
local avReq, avSent, avRx = {}, {}, {}

local function MyAvatarPx()
  local id = M.db.profile and M.db.profile.avatar
  local img = id and M.imageById and M.imageById[id]
  return img and img.px or nil
end

function M:MyAvatarVer()
  local px = MyAvatarPx()
  if not px then return "-" end
  local h = 0
  for i = 1, #px, 5 do h = (h * 31 + px:byte(i)) % 1048573 end
  return string.format("%x", h)
end

local function IsFriendKey(key)
  return key and M.contactByKey[key] ~= nil
end

function M:OnAvatarVer(sender, ver)
  if not ver or IsSecret(ver) then return end
  local key = M:KeyForChar(sender)
  if not IsFriendKey(key) then return end
  if ver == "-" then
    if M.db.avatars[key] then
      M.db.avatars[key] = nil
      if M.OnDataChanged then M:OnDataChanged("avatars", key) end
    end
    return
  end
  local a = M.db.avatars[key]
  if a and a.ver == ver then return end
  if avReq[key] and GetTime() - avReq[key] < 60 then return end
  avReq[key] = GetTime()
  M:Send(sender, "AVREQ")
end

function M:SendAvatar(target)
  local key = M:KeyForChar(target)
  if not IsFriendKey(key) then return end           -- solo a gente que tienes agregada
  if avSent[key] and GetTime() - avSent[key] < 60 then return end
  avSent[key] = GetTime()
  local px = MyAvatarPx()
  local ver = M:MyAvatarVer()
  if not px then return M:Send(target, "AVVER -") end
  local CH = 225
  local total = math.ceil(#px / CH)
  for k = 1, total do
    M:QueueSend(target, "AV " .. ver .. " " .. k .. " " .. total .. " " .. px:sub((k - 1) * CH + 1, k * CH))
  end
end

function M:OnAvatarChunk(sender, rest)
  local ver, k, total, data = (rest or ""):match("^(%x+) (%d+) (%d+) (.+)$")
  if not ver then return end
  local key = M:KeyForChar(sender)
  if not IsFriendKey(key) then return end
  k, total = tonumber(k), tonumber(total)
  if total > 30 then return end
  local buf = avRx[key]
  if not buf or buf.ver ~= ver or buf.total ~= total then buf = { ver = ver, total = total, parts = {}, got = 0 }; avRx[key] = buf end
  if not buf.parts[k] then buf.parts[k] = data; buf.got = buf.got + 1 end
  if buf.got < total then return end
  avRx[key] = nil
  M.db.avatars[key] = { ver = ver, px = table.concat(buf.parts) }
  if M.OnDataChanged then M:OnDataChanged("avatars", key) end
end

-- al cambiar tu foto, avisas a tus amigos conectados que tienen el addon
function M:AvatarChanged()
  local ver = M:MyAvatarVer()
  wipe(avSent)
  for _, c in ipairs(M.contacts) do
    if c.char and c.online and M:HasAddon(c) then M:Send(Short(c.char), "AVVER " .. ver) end
  end
end

------------------------------------------------------------
-- Invitar a grupo
------------------------------------------------------------
function M:InviteToGroup(name)
  local s = Short(name)
  if not s then return end
  if UnitInParty(s) then return M:Toast(s .. L[" ya está en tu grupo"]) end
  local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if invite and pcall(invite, s) then
    M:Toast(L["Invitación de grupo enviada a "] .. s)
  else
    M:Toast(L["No se pudo invitar a "] .. s)
  end
end
