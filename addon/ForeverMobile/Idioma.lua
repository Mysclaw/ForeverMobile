-- Forever Mobile - pantalla para elegir el idioma (la primera vez y desde Ajustes)
local ADDON, M = ...
local L = M.L
local UI = M.UI

local function BuildLang()
  local H = UI.H
  local SW = H.SW
  local scr = H.NewScreen("lang", true)
  local back = H.Header(scr, "Idioma · Language", "settings")
  scr.header = back

  local sub = H.Text(scr, 11, 0.75, 0.77, 0.8, "CENTER")
  sub:SetPoint("TOP", 0, -H.HEADER - 14)
  sub:SetWidth(SW - 30)
  scr.sub = sub

  scr.rows = {}
  for i, e in ipairs(M.LANGS) do
    local r = CreateFrame("Button", nil, scr)
    r:SetSize(SW - 28, 46)
    r:SetPoint("TOP", 0, -H.HEADER - 44 - (i - 1) * 52)
    r.bg = H.Tex(r, "BACKGROUND", 0.16, 0.17, 0.19, 1)
    r.bg:SetAllPoints()
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r.code = H.Text(r, 10, 0.55, 0.85, 0.75)
    r.code:SetPoint("LEFT", 14, 0)
    r.code:SetText(e[1]:upper())
    r.name = H.Text(r, 15, 1, 1, 1)
    r.name:SetPoint("LEFT", 48, 0)
    M:SetLangFont(r.name, e[1], 15, "")   -- "Русский" y "中文" se ven aunque tu WoW esté en español
    r.name:SetText(e[2])
    r.check = H.Text(r, 16, 0.3, 0.9, 0.6, "RIGHT")
    r.check:SetPoint("RIGHT", -14, 0)
    r.check:SetText("OK")
    r.code_ = e[1]
    r:SetScript("OnClick", function(self)
      if not M:SetLang(self.code_) then
        UI:Show(scr.first and "home" or "settings")
      end
    end)
    scr.rows[i] = r
  end

  local foot = H.Text(scr, 10, 0.6, 0.62, 0.66, "CENTER")
  foot:SetPoint("TOP", 0, -H.HEADER - 44 - #M.LANGS * 52 - 8)
  foot:SetWidth(SW - 30)
  foot:SetSpacing(2)
  scr.foot = foot

  function scr:OnOpen(arg)
    self.first = arg and arg.first
  end

  function scr:Refresh()
    self.sub:SetText(L["Elige tu idioma"])
    self.foot:SetText(L["Puedes cambiarlo cuando quieras en Ajustes. Al cambiarlo se recarga la interfaz."])
    for _, r in ipairs(self.rows) do
      local on = r.code_ == M.lang
      r.check:SetShown(on)
      if on then r.bg:SetColorTexture(0.05, 0.33, 0.28, 1) else r.bg:SetColorTexture(0.16, 0.17, 0.19, 1) end
    end
  end
end

table.insert(UI.extra, function()
  BuildLang()
  -- la primera vez que se abre el móvil, se elige el idioma
  local orig = UI.Show
  function UI:Show(name, arg)
    if name == "home" and M.db and not M.db.langChosen then
      return orig(self, "lang", { first = true })
    end
    return orig(self, name, arg)
  end
end)
