--[[
    UltimatePointer - Profiles.lua  (perfiles)

    - Un perfil guarda toda la configuración del puntero (no el botón del minimapa ni el
      interruptor general).
    - Perfiles propios: se guardan en UltimatePointerDB.profiles (compartidos por toda la cuenta).
    - Perfiles preinstalados: uno por clase y función (tanque, sanador, DPS cuerpo a cuerpo,
      DPS a distancia) con una configuración recomendada. Son de solo lectura.
    - Exportar / importar en texto plano, una línea por ajuste:
          !UltimatePointer 1.0.0.4
          name = Mi perfil
          rings.inner = gcd
          pingOut.size = 300
      Al importar solo se aceptan claves y valores conocidos; lo que falte toma el valor por
      defecto y lo que esté fuera de rango se corrige.
]]

local ADDON_NAME, ns = ...
local L = ns.L

local PR = {}
ns.Profiles = PR

-- Ajustes que forman parte de un perfil.
ns.PROFILE_KEYS = {
    "scale", "alpha", "strata", "position", "combatOnly", "hideMouselook", "visibility",
    "rings", "mainTexture", "barTexture", "gcdFill", "castFill", "gcdClock", "castClock", "contrast",
    "reticle", "reticleScale", "colors", "combatColor", "healthLock", "season",
    "trail", "keys", "shake", "pingIn", "pingOut", "cross",
}

local HEADER = "!UltimatePointer"
local MAX_NAME = 40

------------------------------------------------------------------------
-- Esquema: lista ordenada de todas las hojas (ruta = valor por defecto)
------------------------------------------------------------------------
local schema, schemaIndex

local function SortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

local function CollectLeaves(tbl, prefix, out)
    for _, k in ipairs(SortedKeys(tbl)) do
        local v = tbl[k]
        local path = prefix and (prefix .. "." .. k) or k
        if type(v) == "table" then CollectLeaves(v, path, out)
        else out[#out + 1] = { path = path, def = v } end
    end
end

local function Schema()
    if schema then return schema end
    schema, schemaIndex = {}, {}
    for _, key in ipairs(ns.PROFILE_KEYS) do
        local v = ns.defaults[key]
        if type(v) == "table" then CollectLeaves(v, key, schema)
        else schema[#schema + 1] = { path = key, def = v } end
    end
    for _, leaf in ipairs(schema) do schemaIndex[leaf.path] = leaf.def end
    return schema
end

local function GetPath(t, path)
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end

local function SetPath(t, path, value)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
        t = t[parts[i]]
    end
    t[parts[#parts]] = value
end

------------------------------------------------------------------------
-- Validación: valores permitidos y rangos
------------------------------------------------------------------------
local enums, ranges

local function Set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

local function BuildRules()
    if enums then return end
    local tex = Set(ns.RING_TEXTURE_ORDER)
    local rings = Set(ns.RING_TYPES)
    local keys = Set(ns.KEY_ACTIONS)
    enums = {
        strata = Set(ns.STRATAS), ["position.mode"] = Set(ns.POSITION_MODES),
        ["rings.inner"] = rings, ["rings.main"] = rings, ["rings.outer"] = rings,
        mainTexture = tex, barTexture = tex, ["contrast.outerTexture"] = tex, ["contrast.innerTexture"] = tex,
        gcdFill = Set({ "fill", "drain" }), castFill = Set({ "fill", "drain" }),
        reticle = Set(ns.RETICLE_ORDER),
        ["season.style"] = Set(ns.SEASON_ORDER), ["season.particles"] = Set(ns.PARTICLE_ORDER),
        ["keys.shift"] = keys, ["keys.ctrl"] = keys, ["keys.alt"] = keys,
        shake = Set(ns.SHAKE_ACTIONS),
        ["colors.trail.mode"] = Set(ns.TRAIL_COLOR_MODES),
    }
    for _, target in ipairs(ns.COLOR_TARGETS) do
        enums["colors." .. target.key .. ".mode"] = Set(target.modes)
    end
    ranges = {
        scale = { 0.5, 2.5 }, alpha = { 0.1, 1 },
        ["position.x"] = { -1200, 1200 }, ["position.y"] = { -800, 800 },
        gcdClock = { 1, 12 }, castClock = { 1, 12 }, reticleScale = { 0.5, 3 },
        ["contrast.outer"] = { -10, 10 }, ["contrast.inner"] = { -10, 10 },
        ["trail.duration"] = { 0.1, 2 }, ["trail.scale"] = { 0.3, 3 },
        ["trail.density"] = { 0.001, 0.05 }, ["trail.minMove"] = { 0, 50 },
        ["pingIn.size"] = { 60, 800 }, ["pingIn.duration"] = { 100, 3000 },
        ["pingOut.size"] = { 60, 800 }, ["pingOut.duration"] = { 100, 3000 },
        ["cross.size"] = { 1, 10 }, ["cross.gap"] = { 0, 150 }, ["cross.duration"] = { 200, 5000 },
    }
end

local function Valid(path, value, def)
    if type(value) ~= type(def) then return false end
    if type(value) == "string" then
        local e = enums[path]
        return not e or e[value] == true
    end
    return true
end

local function Clamp(path, v)
    local r = ranges[path]
    if not r and (path:match("%.r$") or path:match("%.g$") or path:match("%.b$")) then r = { 0, 1 } end
    if r then v = math.max(r[1], math.min(r[2], v)) end
    return v
end

-- Devuelve una copia completa y válida de los ajustes de perfil de `src`.
function PR:Normalize(src)
    Schema(); BuildRules()
    src = ns.DeepCopy(src or {})
    ns:MigrateSettings(src)
    local out = {}
    for _, leaf in ipairs(schema) do
        local v = GetPath(src, leaf.path)
        if v == nil or not Valid(leaf.path, v, leaf.def) then v = leaf.def end
        if type(v) == "number" then v = Clamp(leaf.path, v) end
        SetPath(out, leaf.path, v)
    end
    return out
end

------------------------------------------------------------------------
-- Texto plano
------------------------------------------------------------------------
local function FormatValue(v)
    if type(v) == "number" then
        local s = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "")
        if s == "-0" then s = "0" end
        return s
    end
    return tostring(v)
end

local function Lines(settings)
    local n = PR:Normalize(settings)
    local lines = {}
    for _, leaf in ipairs(schema) do
        lines[#lines + 1] = leaf.path .. " = " .. FormatValue(GetPath(n, leaf.path))
    end
    return lines
end

-- Firma para comparar dos configuraciones (iguales = misma firma).
function PR:Signature(settings)
    return table.concat(Lines(settings), "\n")
end

function PR:Export(settings, name)
    local lines = Lines(settings)
    table.insert(lines, 1, "name = " .. (name or ""))
    table.insert(lines, 1, HEADER .. " " .. ns.version)
    return table.concat(lines, "\n")
end

-- Devuelve ajustes, nombre  (o nil si el texto no contiene ningún ajuste válido).
function PR:Import(text)
    Schema()
    if type(text) ~= "string" then return nil end
    text = text:gsub(";", "\n") .. "\n"
    local found, name = 0, nil
    local t = {}
    for line in text:gmatch("(.-)\r?\n") do
        line = line:match("^%s*(.-)%s*$")
        local first = line:sub(1, 1)
        if line ~= "" and first ~= "#" and first ~= "!" and line:sub(1, 2) ~= "--" then
            local k, v = line:match("^([%w_%.]+)%s*=%s*(.-)$")
            if k == "name" then
                name = v
            elseif k and schemaIndex[k] ~= nil then
                local def, val = schemaIndex[k], nil
                if type(def) == "number" then
                    val = tonumber(v)
                elseif type(def) == "boolean" then
                    if v == "true" or v == "1" then val = true elseif v == "false" or v == "0" then val = false end
                else
                    val = v
                end
                if val ~= nil then SetPath(t, k, val); found = found + 1 end
            end
        end
    end
    if found == 0 then return nil end
    if name and name ~= "" then name = PR:CleanName(name) else name = nil end
    return PR:Normalize(t), name
end

function PR:CleanName(name)
    name = tostring(name or ""):gsub("[\r\n|]", ""):match("^%s*(.-)%s*$")
    if #name > MAX_NAME then name = name:sub(1, MAX_NAME) end
    return name
end

------------------------------------------------------------------------
-- Perfiles preinstalados
------------------------------------------------------------------------
-- Funciones disponibles por clase (5.4.8).
local CLASS_ROLES = {
    { "WARRIOR",     { "tank", "melee" } },
    { "PALADIN",     { "tank", "healer", "melee" } },
    { "HUNTER",      { "ranged" } },
    { "ROGUE",       { "melee" } },
    { "PRIEST",      { "healer", "ranged" } },
    { "DEATHKNIGHT", { "tank", "melee" } },
    { "SHAMAN",      { "healer", "ranged", "melee" } },
    { "MAGE",        { "ranged" } },
    { "WARLOCK",     { "ranged" } },
    { "MONK",        { "tank", "healer", "melee" } },
    { "DRUID",       { "tank", "healer", "ranged", "melee" } },
}
PR.CLASS_ROLES = CLASS_ROLES

-- Tema de la estela que encaja con cada clase.
local CLASS_THEME = {
    WARRIOR = "axes", PALADIN = "hammers", HUNTER = "arrows", ROGUE = "daggers", PRIEST = "lights",
    DEATHKNIGHT = "swords", SHAMAN = "summer", MAGE = "winter", WARLOCK = "halloween",
    MONK = "lunar", DRUID = "harvest",
}

-- Configuración recomendada por función.
local ROLE_TEMPLATES = {
    -- Tanque: GCD, anillo y salud a la vista; ping out y mira para marcar o encontrar el cursor.
    tank = {
        rings = { inner = "gcd", main = "main", outer = "health" },
        reticle = "cross", reticleScale = 1.5, hideMouselook = true,
        colors = { main = { mode = "class" }, power = { mode = "power" } },
        keys = { shift = "ping_out", ctrl = "crosshair", alt = "none" }, shake = "ping_out",
        pingOut = { size = 320, duration = 600 },
        trail = { enabled = false }, season = { style = "shields", particles = "theme" },
    },
    -- Sanador: lanzamientos y maná, retícula pequeña para apuntar a marcos y aliados.
    healer = {
        rings = { inner = "gcd", main = "main_cast", outer = "power" },
        reticle = "dot", reticleScale = 1.5,
        colors = { main = { mode = "class" }, power = { mode = "power" } },
        keys = { shift = "ping_out", ctrl = "none", alt = "ping_in" }, shake = "ping_in",
        pingIn = { size = 220, duration = 450 },
        trail = { enabled = false, duration = 0.3 }, season = { particles = "none" },
    },
    -- DPS cuerpo a cuerpo: GCD y recurso (ira, energía, poder rúnico), estela corta.
    melee = {
        rings = { inner = "gcd", main = "main", outer = "power" },
        reticle = "x", reticleScale = 1.4, hideMouselook = true,
        colors = { main = { mode = "class" }, power = { mode = "power" }, trail = { mode = "seasonal" } },
        keys = { shift = "ping_in", ctrl = "crosshair", alt = "none" }, shake = "ping_out",
        trail = { enabled = true, duration = 0.3, scale = 0.8 }, season = { particles = "theme" },
    },
    -- DPS a distancia: barra de lanzamiento en el anillo principal y mira para apuntar áreas.
    ranged = {
        rings = { inner = "gcd", main = "main_cast", outer = "power" },
        reticle = "circle", reticleScale = 1.3,
        colors = { main = { mode = "class" }, power = { mode = "power" }, trail = { mode = "seasonal" } },
        keys = { shift = "crosshair", ctrl = "ping_out", alt = "none" }, shake = "ping_out",
        cross = { size = 2, gap = 40, duration = 1200 },
        trail = { enabled = true, duration = 0.3, scale = 0.8 }, season = { particles = "theme" },
    },
}
PR.ROLE_ORDER = { "tank", "healer", "melee", "ranged" }

local function Overlay(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            Overlay(dst[k], v)
        else
            dst[k] = v
        end
    end
end

function PR:ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or L["CLASS_" .. class]
end

function PR:ClassColorCode(class)
    local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if not c then return "|cffffffff" end
    local function B(v) return math.floor(v * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x", B(c.r), B(c.g), B(c.b))
end

local presets, presetById
function PR:GetPresets()
    if presets then return presets end
    presets, presetById = {}, {}
    for _, entry in ipairs(CLASS_ROLES) do
        local class, roles = entry[1], entry[2]
        for _, role in ipairs(roles) do
            local s = {}
            for _, k in ipairs(ns.PROFILE_KEYS) do s[k] = ns.DeepCopy(ns.defaults[k]) end
            s.season.style = CLASS_THEME[class] or "none"
            Overlay(s, ROLE_TEMPLATES[role])
            local p = {
                kind = "preset", id = class .. ":" .. role, class = class, role = role,
                name = PR:ClassName(class) .. " - " .. L["ROLE_" .. role],
                settings = PR:Normalize(s),
            }
            presets[#presets + 1] = p
            presetById[p.id] = p
        end
    end
    return presets
end

function PR:GetPreset(id)
    PR:GetPresets()
    return presetById[id]
end

------------------------------------------------------------------------
-- Perfiles propios
------------------------------------------------------------------------
local function db() return ns.db end

function PR:Snapshot()
    return PR:Normalize(db())
end

function PR:Exists(name) return db().profiles[name] ~= nil end

function PR:UserNames()
    local names = SortedKeys(db().profiles)
    return names
end

function PR:Save(name, settings)
    name = PR:CleanName(name)
    if name == "" then return false end
    db().profiles[name] = settings and PR:Normalize(settings) or PR:Snapshot()
    return true, name
end

-- Guarda la configuración actual en `name` y lo deja como perfil activo.
function PR:SaveCurrent(name)
    local ok
    ok, name = PR:Save(name)
    if ok then db().activeProfile = { kind = "user", id = name } end
    return ok, name
end

function PR:Delete(name)
    db().profiles[name] = nil
    local a = db().activeProfile
    if a and a.kind == "user" and a.id == name then db().activeProfile = nil end
end

function PR:Rename(old, new)
    new = PR:CleanName(new)
    if new == "" or not db().profiles[old] then return false end
    if new == old then return true, new end
    db().profiles[new] = db().profiles[old]
    db().profiles[old] = nil
    local a = db().activeProfile
    if a and a.kind == "user" and a.id == old then a.id = new end
    return true, new
end

-- entry = { kind = "user", id = nombre } o un preset de GetPresets().
function PR:SettingsOf(entry)
    if not entry then return nil end
    if entry.kind == "preset" then
        local p = PR:GetPreset(entry.id)
        return p and p.settings
    end
    return db().profiles[entry.id]
end

function PR:NameOf(entry)
    if not entry then return nil end
    if entry.kind == "preset" then
        local p = PR:GetPreset(entry.id)
        return p and p.name
    end
    return entry.id
end

-- Aplica un perfil a la configuración actual.
function PR:Load(entry)
    local settings = PR:SettingsOf(entry)
    if not settings then return false end
    local n = PR:Normalize(settings)
    for _, k in ipairs(ns.PROFILE_KEYS) do db()[k] = ns.DeepCopy(n[k]) end
    db().activeProfile = { kind = entry.kind, id = entry.id }
    return true
end

function PR:GetActive()
    local a = db().activeProfile
    if not a or not PR:SettingsOf(a) then return nil end
    return a
end

-- true si la configuración actual no coincide con la del perfil activo (o no hay perfil activo).
function PR:IsDirty()
    local a = PR:GetActive()
    if not a then return true end
    return PR:Signature(PR:SettingsOf(a)) ~= PR:Signature(db())
end

-- Nombre libre a partir de una base: "Base", "Base (2)", "Base (3)"...
function PR:FreeName(base)
    base = PR:CleanName(base)
    if base == "" then base = L["PROFILE_NEW_NAME"] end
    if not PR:Exists(base) then return base end
    for i = 2, 99 do
        local n = PR:CleanName(base:sub(1, MAX_NAME - 5) .. " (" .. i .. ")")
        if not PR:Exists(n) then return n end
    end
    return base
end

-- Resumen legible de un perfil (se muestra bajo la lista).
function PR:Summary(settings)
    local s = PR:Normalize(settings)
    local keys = s.keys
    return L["SUM_RINGS"]:format(L["RING_" .. s.rings.inner], L["RING_" .. s.rings.main], L["RING_" .. s.rings.outer],
            L["RET_" .. s.reticle]) .. "\n"
        .. L["SUM_KEYS"]:format(L["ACT_" .. keys.shift], L["ACT_" .. keys.ctrl], L["ACT_" .. keys.alt], L["ACT_" .. s.shake]) .. "\n"
        .. L["SUM_TRAIL"]:format(s.trail.enabled and (s.colors.trail.mode == "seasonal"
            and L["SEASON_" .. s.season.style] or L["MODE_" .. s.colors.trail.mode]) or L["SUM_OFF"])
end

------------------------------------------------------------------------
-- Inicio: la primera vez guarda la configuración que ya tenías como perfil propio.
------------------------------------------------------------------------
function PR:Init()
    local d = db()
    if type(d.profiles) ~= "table" then
        d.profiles = {}
        local name = L["PROFILE_DEFAULT_NAME"]
        d.profiles[name] = PR:Snapshot()
        d.activeProfile = { kind = "user", id = name }
    end
    for name, settings in pairs(d.profiles) do
        if type(settings) ~= "table" then d.profiles[name] = nil else ns:MigrateSettings(settings) end
    end
    PR:GetPresets()
end
