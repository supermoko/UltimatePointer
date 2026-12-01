--[[
    UltimatePointer - Core.lua
    Cliente objetivo: WoW 5.4.8 (Mists of Pandaria) - Interface 50400, Lua 5.1

    Basado en la idea de UltimateMouseCursor (Retail), reescrito para la API de 5.4.8.

    Créditos (ver CREDITS.txt):
      - Autor: warrinton (Discord: @warrinton).
      - Inspirado en "Ultimate Mouse Cursor" de Ultimate00 (CurseForge, Retail). Proyecto
        independiente: no es oficial ni está afiliado con ese autor.
      - World of Warcraft es una marca de Blizzard Entertainment. Addon no oficial.

    Contenido:
      1. Namespace y valores por defecto
      2. Utilidades (print, copia profunda, on/off)
      3. Base de datos (SavedVariables) con migración de claves nuevas
      4. Frame de eventos (carga / entrada al mundo)
      5. Comandos /up y /upointer

    Los perfiles (guardar, cargar, preinstalados, importar/exportar) están en Profiles.lua.
]]

local ADDON_NAME, ns = ...
local L = ns.L

ns.name    = ADDON_NAME
ns.version = "1.0.0.5"
ns.AUTHOR  = "warrinton"
ns.DISCORD = "@warrinton"

------------------------------------------------------------------------
-- 1. Valores por defecto
------------------------------------------------------------------------
local function Color(mode, r, g, b) return { mode = mode, r = r, g = g, b = b } end

ns.defaults = {
    enabled  = true,
    debug    = false,

    -- General
    scale    = 1.0,
    alpha    = 1.0,
    strata   = "HIGH",
    position = { mode = "cursor", x = 0, y = 0 },   -- cursor | fixed | flying
    combatOnly     = false,
    hideMouselook  = false,
    visibility = { world = true, dungeon = true, raid = true, scenario = true, battleground = true, arena = true },

    -- Anillos: interior (50 px), principal (70 px), exterior (90 px)
    rings = { inner = "gcd", main = "main", outer = "cast" },
    mainTexture = "main",
    barTexture  = "main",
    gcdFill   = "fill",  castFill  = "fill",          -- fill | drain
    gcdClock  = 12,      castClock = 12,               -- punto de inicio (posición del reloj)
    contrast = { outerTexture = "main", innerTexture = "main", outer = 2, inner = -4 },

    -- Retícula
    reticle      = "dot",
    reticleScale = 1.5,

    -- Colores: mode = default | class | custom (| power para poder, | seasonal para la estela)
    colors = {
        reticle       = Color("default", 1, 1, 1),
        main          = Color("default", 1, 1, 1),
        gcd           = Color("default", 1, 1, 1),
        cast          = Color("default", 1, 1, 1),
        health        = Color("default", 1, 1, 1),
        power         = Color("default", 0, 0.5, 1),
        trail         = Color("default", 1, 1, 1),
        contrastOuter = Color("default", 0, 0, 0),
        contrastInner = Color("default", 1, 1, 1),
    },
    combatColor = { enabled = false, r = 1, g = 0, b = 0 },
    healthLock  = false,
    season      = { style = "candy", particles = "theme" },   -- particles: theme | snow | sparkle | both | none

    -- Efectos
    trail = { enabled = false, duration = 0.5, density = 0.005, scale = 1.0, minMove = 0.5 },
    keys  = { shift = "none", ctrl = "none", alt = "none" },
    shake = "none",

    -- Ping y mira (tamaños en píxeles, duraciones en milisegundos)
    pingIn  = { size = 250, duration = 500 },     -- empieza grande y se cierra hacia el cursor
    pingOut = { size = 250, duration = 500 },     -- empieza en el cursor y se abre hasta "size"
    cross   = { size = 2, gap = 35, duration = 1500 },   -- grosor, hueco central y desvanecido

    -- Botón del minimapa (igual que en RuEnTranslator)
    minimap = { hide = false, angle = 215, locked = false, free = false },
}

------------------------------------------------------------------------
-- 2. Utilidades
------------------------------------------------------------------------
local PREFIX = "|cff33ccff[UltimatePointer]|r "

function ns:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

local function DeepCopy(src)
    if type(src) ~= "table" then return src end
    local dst = {}
    for k, v in pairs(src) do dst[k] = DeepCopy(v) end
    return dst
end
ns.DeepCopy = DeepCopy

local function MergeDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if db[k] == nil then
            db[k] = DeepCopy(v)
        elseif type(v) == "table" and type(db[k]) == "table" then
            MergeDefaults(db[k], v)
        end
    end
end

local function ParseBool(arg)
    arg = arg and arg:lower()
    if arg == "on" or arg == "1" or arg == "si" or arg == "sí" or arg == "true" then return true end
    if arg == "off" or arg == "0" or arg == "no" or arg == "false" then return false end
    return nil
end

local function YesNo(v) return v and L["ON"] or L["OFF"] end

ns.ParseBool = ParseBool
ns.YesNo     = YesNo

------------------------------------------------------------------------
-- 3. Base de datos
------------------------------------------------------------------------
-- Corrige valores de versiones anteriores dentro de una tabla de ajustes (también se usa
-- con los perfiles guardados o importados).
local RENAMED_ACTIONS = { ping_ring = "ping_in" }
function ns:MigrateSettings(t)
    if type(t) ~= "table" then return end
    if type(t.keys) == "table" then
        for k, v in pairs(t.keys) do t.keys[k] = RENAMED_ACTIONS[v] or v end
    end
    if t.shake then t.shake = RENAMED_ACTIONS[t.shake] or t.shake end
end

function ns:InitDB()
    if type(UltimatePointerDB) ~= "table" then UltimatePointerDB = {} end
    MergeDefaults(UltimatePointerDB, ns.defaults)
    ns.db = UltimatePointerDB
    ns:MigrateSettings(ns.db)
    if type(ns.db.profiles) ~= "table" then ns.db.profiles = nil end   -- Profiles.lua lo crea
end
ns.MergeDefaults = MergeDefaults

-- Restablece los ajustes. Los perfiles guardados se conservan.
function ns:ResetDB()
    local old = UltimatePointerDB or {}
    UltimatePointerDB = DeepCopy(ns.defaults)
    UltimatePointerDB.profiles = old.profiles or {}
    UltimatePointerDB.activeProfile = nil
    ns.db = UltimatePointerDB
end

-- Ejecuta fn protegida: un fallo al iniciar una parte no tumba el resto del addon.
function ns:SafeCall(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then ns:Print(L["INIT_ERROR"]:format(name, tostring(err))) end
    return ok
end

function ns:SetEnabled(state, silent)
    ns.db.enabled = state and true or false
    if ns.Pointer then ns.Pointer:Refresh() end
    if ns.RefreshOptions then ns:RefreshOptions() end
    if not silent then ns:Print(ns.db.enabled and L["ENABLED"] or L["DISABLED"]) end
end

-- Llamar tras cambiar cualquier ajuste: reaplica el puntero y refresca la ventana.
function ns:Apply()
    if ns.Pointer then ns.Pointer:Refresh() end
end

------------------------------------------------------------------------
-- 4. Eventos de carga
------------------------------------------------------------------------
local frame = CreateFrame("Frame", "UltimatePointerLoader", UIParent)
ns.frame = frame

frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ns:InitDB()
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        ns:Print("v" .. ns.version .. " " .. L["ADDON_LOADED"])
        ns:SafeCall("Perfiles", function() ns.Profiles:Init() end)  -- Profiles.lua
        ns:SafeCall("Puntero",  function() ns.Pointer:Init() end)   -- Pointer.lua
        ns:SafeCall("Opciones", function() ns:BuildOptions() end)   -- Options.lua
    end
end)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")

------------------------------------------------------------------------
-- 5. Comandos
------------------------------------------------------------------------
local commands = {}
ns.commands = commands

local function PrintHelp()
    ns:Print(L["HELP_HEADER"])
    for _, k in ipairs({ "HELP_CONFIG", "HELP_TOGGLE", "HELP_MINIMAP", "HELP_PING", "HELP_STATUS", "HELP_RESET", "HELP_DEBUG", "HELP_CREDITS" }) do
        ns:Print("  " .. L[k])
    end
end

function commands.help()   PrintHelp() end
function commands.on()     ns:SetEnabled(true)  end
function commands.off()    ns:SetEnabled(false) end
function commands.toggle() ns:SetEnabled(not ns.db.enabled) end

function commands.status()
    local db = ns.db
    ns:Print(L["STATUS_HEADER"])
    ns:Print("  " .. L["STATUS_ENABLED"] .. ": " .. YesNo(db.enabled))
    ns:Print("  " .. L["STATUS_RINGS"] .. ": " .. L["RING_" .. db.rings.inner] .. " / "
        .. L["RING_" .. db.rings.main] .. " / " .. L["RING_" .. db.rings.outer])
    ns:Print("  " .. L["STATUS_RETICLE"] .. ": " .. L["RET_" .. db.reticle])
    ns:Print("  " .. L["STATUS_POSITION"] .. ": " .. L["POS_" .. db.position.mode])
end

function commands.reset()
    ns:ResetDB()
    ns:Apply()
    if ns.RefreshOptions then ns:RefreshOptions() end
    ns:Print(L["RESET_DONE"])
end

function commands.debug(args)
    local state = ParseBool(args:match("^(%S+)"))
    if state == nil then state = not ns.db.debug end
    ns.db.debug = state
    ns:Print(L["DEBUG_SET"]:format(YesNo(state)))
end

-- /up ping [in|out|area]
function commands.ping(args)
    local kind = (args:match("^(%S+)") or "in"):lower()
    if kind ~= "out" and kind ~= "area" then kind = "in" end
    if ns.Pointer then ns.Pointer:PlayPing(kind) end
end
function commands.cross() if ns.Pointer then ns.Pointer:PlayCrosshair() end end

SLASH_ULTIMATEPOINTER1 = "/up"
SLASH_ULTIMATEPOINTER2 = "/upointer"
SlashCmdList["ULTIMATEPOINTER"] = function(input)
    if not ns.db then return end
    input = (input or ""):match("^%s*(.-)%s*$")
    local cmd, rest = input:match("^(%S+)%s*(.*)$")
    if not cmd then
        if commands.ui then commands.ui() else PrintHelp() end
        return
    end
    local fn = commands[cmd:lower()]
    if fn then fn(rest or "") else ns:Print(L["UNKNOWN_CMD"]) end
end
