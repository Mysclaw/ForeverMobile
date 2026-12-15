-- Forever Mobile - ajustes del chat de voz (micrófono, altavoces, volúmenes, modo y prueba)
local ADDON, M = ...
local L = M.L
local UI = M.UI
local VC = C_VoiceChat

------------------------------------------------------------
-- Ayudas sobre la API de voz (todo con pcall: cambia entre versiones)
------------------------------------------------------------
local function Call(fn, ...)
  if not (VC and VC[fn]) then return nil end
  local ok, a, b = pcall(VC[fn], ...)
  if ok then return a, b end
  return nil
end

local function Devices(input)
  local list = Call(input and "GetAvailableInputDevices" or "GetAvailableOutputDevices")
  return type(list) == "table" and list or {}
end

local function ActiveIndex(list)
  for i, d in ipairs(list) do if d.isActive then return i end end
  return nil
end

local function DefaultDevice(list)
  for _, d in ipairs(list) do if d.isSystemDefault then return d end end
  for _, d in ipairs(list) do if d.isCommsDefault then return d end end
  return list[1]
end

local function SetDevice(input, d)
  if d then Call(input and "SetInputDevice" or "SetOutputDevice", d.deviceID) end
end

local function Modes()
  local e = Enum and Enum.CommunicationMode or {}
  return e.PushToTalk or 0, e.OpenMic or 1
end

local function PttKeys()
  local keys = Call("GetPushToTalkBinding")
  if type(keys) == "table" and #keys > 0 then return keys end
  return nil
end

-- Configuración automática: los dispositivos predeterminados de Windows y valores razonables
function M:VoiceAutoSetup()
  if not VC then return M:Toast(L["El chat de voz no está disponible en este cliente"]) end
  local inD, outD = DefaultDevice(Devices(true)), DefaultDevice(Devices(false))
  SetDevice(true, inD)
  SetDevice(false, outD)
  Call("SetInputVolume", 80)
  Call("SetOutputVolume", 80)
  local ptt, open = Modes()
  if PttKeys() then
    Call("SetCommunicationMode", ptt)     -- ya tenías tecla para hablar: la respetamos
  else
    Call("SetCommunicationMode", open)    -- si no, micrófono abierto (habla y se oye)
  end
  Call("SetMuted", false)
  Call("SetDeafened", false)
  local msg = L["Voz configurada"]
  if inD then msg = msg .. L[" · Micro: "] .. (inD.displayName or "?") end
  if outD then msg = msg .. L[" · Sonido: "] .. (outD.displayName or "?") end
  M:Toast(msg)
end

------------------------------------------------------------
-- Pantalla
------------------------------------------------------------
local function Slider(parent, y, label, getter, setter)
  local H = UI.H
  local SW = H.SW
  local t = H.Text(parent, 11, 0.85, 0.87, 0.9)
  t:SetPoint("TOPLEFT", 14, y)
  t:SetText(label)
  local val = H.Text(parent, 11, 0.6, 0.85, 0.75, "RIGHT")
  val:SetPoint("TOPRIGHT", -14, y)
  local s = CreateFrame("Slider", nil, parent)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(SW - 28, 16)
  s:SetPoint("TOPLEFT", 14, y - 16)
  s:SetMinMaxValues(0, 100)
  s:SetValueStep(1)
  s:SetObeyStepOnDrag(true)
  local track = H.Tex(s, "BACKGROUND", 0.2, 0.2, 0.24, 1)
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(6)
  s.fill = H.Tex(s, "BORDER", 0.0, 0.55, 0.43, 1)
  s.fill:SetPoint("LEFT")
  s.fill:SetHeight(6)
  s:SetThumbTexture(H.WHITE)
  local th = s:GetThumbTexture()
  th:SetSize(10, 16)
  th:SetVertexColor(1, 1, 1)
  local busy = false
  s:SetScript("OnValueChanged", function(self, v)
    v = math.floor(v + 0.5)
    val:SetText(v .. "%")
    self.fill:SetWidth(math.max(1, (SW - 28) * v / 100))
    if not busy then setter(v) end
  end)
  function s:Update()
    busy = true
    local v = getter() or 0
    if v <= 1 then v = v * 100 end      -- por si la API da 0-1
    self:SetValue(v)
    val:SetText(math.floor(v + 0.5) .. "%")
    self.fill:SetWidth(math.max(1, (SW - 28) * v / 100))
    busy = false
  end
  return s
end

local function Chooser(parent, y, label, input)
  local H = UI.H
  local SW = H.SW
  local t = H.Text(parent, 11, 0.85, 0.87, 0.9)
  t:SetPoint("TOPLEFT", 14, y)
  t:SetText(label)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(SW - 28, 28)
  box:SetPoint("TOPLEFT", 14, y - 16)
  local bg = H.Tex(box, "BACKGROUND", 0.15, 0.15, 0.18, 1)
  bg:SetAllPoints()
  local name = H.Text(box, 11, 1, 1, 1, "CENTER")
  name:SetPoint("LEFT", 30, 0)
  name:SetPoint("RIGHT", -30, 0)
  name:SetWordWrap(false)
  local prev = H.Button(box, 26, 28, "<", 0.25, 0.25, 0.3, 14)
  prev:SetPoint("LEFT")
  local nxt = H.Button(box, 26, 28, ">", 0.25, 0.25, 0.3, 14)
  nxt:SetPoint("RIGHT")
  local function Step(dir)
    local list = Devices(input)
    if #list == 0 then return end
    local i = ActiveIndex(list) or 1
    i = (i - 1 + dir) % #list + 1
    SetDevice(input, list[i])
    C_Timer.After(0.2, function() box:Update() end)
  end
  prev:SetScript("OnClick", function() Step(-1) end)
  nxt:SetScript("OnClick", function() Step(1) end)
  function box:Update()
    local list = Devices(input)
    local i = ActiveIndex(list)
    local d = i and list[i]
    if d then
      name:SetText((d.displayName or "?") .. (d.isSystemDefault and L[" |cff888888(predeterminado)|r"] or ""))
    else
      name:SetText(#list == 0 and L["|cff888888No se encuentran dispositivos|r"] or L["|cff888888Predeterminado del sistema|r"])
    end
  end
  return box
end

local function BuildVoice()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("voice", true)
  H.Header(scr, L["Chat de voz"], "settings")
  H.Scroll(scr)
  local c = scr.scroll.child
  c:SetHeight(560)

  scr.status = H.Text(c, 11, 0.8, 0.82, 0.86, "CENTER")
  scr.status:SetWidth(SW - 28)
  scr.status:SetPoint("TOP", 0, -10)

  local auto = H.Button(c, SW - 28, 36, L["Configurar automáticamente"], 0.0, 0.5, 0.4, 13)
  auto:SetPoint("TOP", 0, -32)
  auto:SetScript("OnClick", function()
    M:VoiceAutoSetup()
    C_Timer.After(0.3, function() scr:Refresh() end)
  end)
  local autoNote = H.Text(c, 9, 0.6, 0.62, 0.66, "CENTER")
  autoNote:SetWidth(SW - 28)
  autoNote:SetPoint("TOP", auto, "BOTTOM", 0, -4)
  autoNote:SetText(L["Usa el micro y los altavoces predeterminados de Windows y pone volúmenes al 80%."])

  scr.inBox = Chooser(c, -96, L["Micrófono"], true)
  scr.outBox = Chooser(c, -148, L["Altavoces / auriculares"], false)
  scr.inVol = Slider(c, -204, L["Volumen del micrófono"],
    function() return Call("GetInputVolume") end, function(v) Call("SetInputVolume", v) end)
  scr.outVol = Slider(c, -246, L["Volumen de las voces"],
    function() return Call("GetOutputVolume") end, function(v) Call("SetOutputVolume", v) end)

  -- modo de hablar
  local ml = H.Text(c, 11, 0.85, 0.87, 0.9)
  ml:SetPoint("TOPLEFT", 14, -292)
  ml:SetText(L["Cómo hablar"])
  local BW = (SW - 34) / 2
  scr.openBtn = H.Button(c, BW, 28, L["Micro abierto"], 0.2, 0.2, 0.24, 11)
  scr.openBtn:SetPoint("TOPLEFT", 14, -308)
  scr.pttBtn = H.Button(c, BW, 28, L["Pulsar para hablar"], 0.2, 0.2, 0.24, 11)
  scr.pttBtn:SetPoint("TOPRIGHT", -14, -308)
  local ptt, open = Modes()
  scr.openBtn:SetScript("OnClick", function() Call("SetCommunicationMode", open); scr:Refresh() end)
  scr.pttBtn:SetScript("OnClick", function()
    Call("SetCommunicationMode", ptt)
    if not PttKeys() then M:Toast(L["Elige una tecla para hablar con \"Asignar tecla\""]) end
    scr:Refresh()
  end)

  -- tecla para hablar
  scr.keyBtn = H.Button(c, SW - 28, 28, "", 0.25, 0.25, 0.3, 11)
  scr.keyBtn:SetPoint("TOPLEFT", 14, -342)
  scr.keyBtn:EnableKeyboard(false)
  scr.keyBtn:SetScript("OnClick", function(self)
    self.capturing = true
    self.text:SetText(L["Pulsa la tecla que quieras... (Esc cancela)"])
    self:EnableKeyboard(true)
  end)
  scr.keyBtn:SetScript("OnKeyDown", function(self, key)
    if not self.capturing then return end
    self:SetPropagateKeyboardInput(false)
    self.capturing = false
    self:EnableKeyboard(false)
    if key ~= "ESCAPE" then
      Call("SetPushToTalkBinding", { key })
      Call("SetCommunicationMode", ptt)
      M:Toast(L["Tecla para hablar: "] .. (GetBindingText and GetBindingText(key) or key))
    end
    scr:Refresh()
  end)

  -- prueba de micrófono
  local tl = H.Text(c, 11, 0.85, 0.87, 0.9)
  tl:SetPoint("TOPLEFT", 14, -384)
  tl:SetText(L["Prueba de micrófono"])
  scr.testBtn = H.Button(c, 110, 28, L["Probar"], 0.25, 0.3, 0.6, 11)
  scr.testBtn:SetPoint("TOPLEFT", 14, -400)
  local meterBg = H.Tex(c, "BACKGROUND", 0.15, 0.15, 0.18, 1)
  meterBg:SetPoint("TOPLEFT", 132, -408)
  meterBg:SetSize(SW - 146, 12)
  scr.meter = H.Tex(c, "ARTWORK", 0.2, 0.85, 0.4, 1)
  scr.meter:SetPoint("LEFT", meterBg, "LEFT")
  scr.meter:SetSize(1, 12)
  scr.meterW = SW - 146
  scr.testNote = H.Text(c, 9, 0.6, 0.62, 0.66)
  scr.testNote:SetWidth(SW - 28)
  scr.testNote:SetPoint("TOPLEFT", 14, -432)
  scr.testNote:SetText(L["Habla: la barra se mueve si el micro te oye y te escucharás por los auriculares."])
  scr.testBtn:SetScript("OnClick", function()
    if scr.testing then
      Call("EndLocalCapture")
      scr.testing = false
    else
      Call("BeginLocalCapture", true)
      scr.testing = true
    end
    scr:Refresh()
  end)

  local open2 = H.Button(c, SW - 28, 28, L["Abrir los ajustes de voz del juego"], 0.2, 0.2, 0.24, 10)
  open2:SetPoint("TOPLEFT", 14, -470)
  open2:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel.Open then pcall(SettingsPanel.Open, SettingsPanel)
    elseif Settings and Settings.OpenToCategory then pcall(Settings.OpenToCategory) end
    M:Toast(L["Busca el apartado Audio > Chat de voz"])
  end)

  function scr:Refresh()
    if not VC then
      self.status:SetText(L["|cffff6060Este cliente no tiene chat de voz.|r"])
      return
    end
    local logged = Call("IsLoggedIn")
    local enabled = Call("IsEnabled")
    if enabled == false then
      self.status:SetText(L["|cffff6060El chat de voz está desactivado.|r Actívalo en los ajustes de voz del juego (botón de abajo)."])
    elseif logged == false then
      self.status:SetText(L["|cffffd060Chat de voz conectándose...|r"])
    else
      self.status:SetText(L["|cff60ff90Chat de voz listo|r"] .. (Call("IsMuted") and L[" · micro silenciado"] or ""))
    end
    self.inBox:Update()
    self.outBox:Update()
    self.inVol:Update()
    self.outVol:Update()
    local pttMode = Modes()
    local isPtt = Call("GetCommunicationMode") == pttMode
    self.pttBtn.bg:SetColorTexture(isPtt and 0 or 0.2, isPtt and 0.45 or 0.2, isPtt and 0.36 or 0.24, 1)
    self.openBtn.bg:SetColorTexture(isPtt and 0.2 or 0, isPtt and 0.2 or 0.45, isPtt and 0.24 or 0.36, 1)
    local keys = PttKeys()
    if not self.keyBtn.capturing then
      self.keyBtn.text:SetText(L["Tecla para hablar: "] .. (keys and table.concat(keys, " + ") or L["sin asignar"]) .. L["  ·  Asignar tecla"])
    end
    self.keyBtn:SetShown(isPtt)
    self.testBtn.text:SetText(self.testing and L["Parar prueba"] or L["Probar"])
  end

  scr:SetScript("OnHide", function()
    if scr.testing then Call("EndLocalCapture"); scr.testing = false end
    scr.keyBtn.capturing = false
    scr.keyBtn:EnableKeyboard(false)
  end)

  -- nivel del micro durante la prueba
  local ev = CreateFrame("Frame")
  pcall(ev.RegisterEvent, ev, "VOICE_CHAT_AUDIO_CAPTURE_ENERGY")
  pcall(ev.RegisterEvent, ev, "VOICE_CHAT_AUDIO_CAPTURE_STOPPED")
  pcall(ev.RegisterEvent, ev, "VOICE_CHAT_INPUT_DEVICES_UPDATED")
  pcall(ev.RegisterEvent, ev, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
  ev:SetScript("OnEvent", function(_, event, a, b)
    if event == "VOICE_CHAT_AUDIO_CAPTURE_ENERGY" then
      local energy = type(b) == "number" and b or (type(a) == "number" and a or 0)
      if M.IsSecret(energy) then return end
      scr.meter:SetWidth(math.max(1, scr.meterW * math.min(1, energy)))
    elseif event == "VOICE_CHAT_AUDIO_CAPTURE_STOPPED" then
      scr.testing = false
      scr.meter:SetWidth(1)
      if scr:IsVisible() then scr:Refresh() end
    elseif scr:IsVisible() then
      scr:Refresh()
    end
  end)
end

table.insert(UI.extra, BuildVoice)
