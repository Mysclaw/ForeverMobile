-- Forever Mobile - idiomas: español, inglés, francés, alemán, ruso y chino
-- Los textos del código están en español y sirven de clave: L["texto"] devuelve la traducción
-- del idioma elegido (o el propio texto si no hay traducción).
local ADDON, M = ...

M.LANGS = {
  { "es", "Español" },
  { "en", "English" },
  { "fr", "Français" },
  { "de", "Deutsch" },
  { "ru", "Русский" },
  { "zh", "中文" },
}
M.T = {}          -- M.T.en = { ["texto en español"] = "translation", ... } (archivos de Locales)
M.lang = "es"

M.L = setmetatable({}, {
  __index = function(_, k)
    if k == nil then return "" end
    local t = M.T[M.lang]
    return (t and t[k]) or k
  end,
})

-- Idioma del cliente de WoW, para proponerlo la primera vez
function M:DetectLang()
  local loc = GetLocale and GetLocale() or "enUS"
  if loc == "esES" or loc == "esMX" then return "es" end
  if loc == "frFR" then return "fr" end
  if loc == "deDE" then return "de" end
  if loc == "ruRU" then return "ru" end
  if loc == "zhCN" or loc == "zhTW" then return "zh" end
  return "en"
end

function M:InitLang()
  local l = M.db and M.db.lang
  local ok = false
  for _, e in ipairs(M.LANGS) do if e[1] == l then ok = true end end
  M.lang = ok and l or M:DetectLang()
end

function M:LangName(code)
  for _, e in ipairs(M.LANGS) do if e[1] == (code or M.lang) then return e[2] end end
  return code
end

-- Elegir idioma: los textos del móvil se crean al entrar al juego, así que al cambiarlo se recarga la interfaz
function M:SetLang(code)
  M.db.lang = code
  M.db.langChosen = true
  if code ~= M.lang then
    M:Print(M.L["Cambiando el idioma..."])
    C_Timer.After(0.3, ReloadUI)
    return true
  end
  return false
end

-- Fecha de la pantalla de inicio según el idioma
function M:FormatDate(dayName, day, monthName, month)
  local l = M.lang
  if l == "en" then return dayName .. ", " .. monthName .. " " .. day end
  if l == "fr" then return dayName .. " " .. day .. " " .. monthName end
  if l == "de" then return dayName .. ", " .. day .. ". " .. monthName end
  if l == "ru" then return dayName .. ", " .. day .. " " .. monthName end
  if l == "zh" then return (month or "") .. "月" .. day .. "日 " .. dayName end
  return dayName .. ", " .. day .. " de " .. monthName
end

------------------------------------------------------------
-- Fuentes: si eliges ruso o chino y tu WoW está en otro idioma, la letra normal del juego no
-- trae esas letras. El addon lleva las suyas (fuentes\cirilico.ttf y fuentes\chino.ttf).
------------------------------------------------------------
local BASE = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local OWN = "Interface\\AddOns\\ForeverMobile\\fuentes\\"
local FONTS = {
  ru = { OWN .. "cirilico.ttf", "Fonts\\FRIZQT___CYR.TTF" },
  zh = { OWN .. "chino.ttf", "Fonts\\ARKai_T.ttf" },
}
local NATIVE = { ru = { ruRU = true }, zh = { zhCN = true, zhTW = true } }

-- pone en fs la letra que sabe escribir el idioma lang (por defecto, el elegido)
function M:SetLangFont(fs, lang, size, flags)
  size, flags = size or 12, flags or ""
  local loc = GetLocale and GetLocale() or ""
  local list = FONTS[lang]
  if list and not (NATIVE[lang] and NATIVE[lang][loc]) then
    for _, path in ipairs(list) do
      if fs:SetFont(path, size, flags) then return end
    end
  end
  fs:SetFont(BASE, size, flags)
end

function M:ApplyFont(fs, size, flags)
  M:SetLangFont(fs, M.lang, size, flags)
end

-- letra de títulos con estilo WoW (Morpheus); ruso y chino usan la normal porque Morpheus no trae esas letras
local TITLE = "Fonts\\MORPHEUS.TTF"
function M:ApplyTitleFont(fs, size, flags)
  if M.lang == "ru" or M.lang == "zh" or not fs:SetFont(TITLE, size or 12, flags or "") then
    M:ApplyFont(fs, size, flags)
  end
end
