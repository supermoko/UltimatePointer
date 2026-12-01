--[[
    UltimatePointer - Pointer.lua  (motor del puntero)

    Qué dibuja, alrededor del cursor:
      - Retícula central (punto, cruz, aspa, rombo, estrella...)
      - Tres huecos de anillo: interior (50), principal (70) y exterior (90). Cada uno puede
        ser: anillo principal, GCD, lanzamiento, salud, poder, salud+poder o alto contraste.
      - Estela, partículas de temporada, ping in / ping out, mira a pantalla completa y
        "agitar el ratón".

    Diferencias con UltimateMouseCursor (Retail) por la API de 5.4.8:
      - En 5.4.8 los Cooldown no admiten SetSwipeTexture/SetSwipeColor, así que los anillos
        de progreso (GCD, lanzamiento, salud, poder) se dibujan con segmentos propios
        repartidos sobre el anillo: el color, el grosor y el punto de inicio son libres.
      - Las retículas de Retail eran "atlas"; aquí son texturas propias (media\Reticle_*).
      - C_Spell / C_ClassColor / SetColorTexture no existen: GetSpellCooldown(61304),
        RAID_CLASS_COLORS y SetTexture(r, g, b, a).
      - "Fija al volar" sustituye a la opción de dracoequitación; "Gestas" a las profundidades.
      - Salud y poder funcionan (en Retail estaban desactivados por las restricciones de la 12.0).
]]

local ADDON_NAME, ns = ...

local P = {}
ns.Pointer = P

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\media\\"
local GCD_SPELL = 61304          -- hechizo "Tiempo de reutilización global"
local SLOT_SIZE = { inner = 50, main = 70, outer = 90 }
local SLOT_ORDER = { "inner", "main", "outer" }
local TWO_PI = math.pi * 2

------------------------------------------------------------------------
-- Catálogos (los usa también Options.lua)
------------------------------------------------------------------------
-- Texturas de anillo. i/o = borde interior/exterior de la banda visible, en píxeles
-- sobre 128 (medido en los TGA): sirve para colocar los segmentos de progreso encima.
ns.RING_TEXTURES = {
    main        = { file = "Ring_Main",        i = 74, o = 90 },
    main_thick  = { file = "Ring_Main_Thick",  i = 69, o = 108 },
    dark        = { file = "Ring_Dark",        i = 70, o = 75 },
    dark_l      = { file = "Ring_Dark_L",      i = 93, o = 99 },
    glass       = { file = "Ring_Glass",       i = 70, o = 94 },
    glass_thick = { file = "Ring_Glass_Thick", i = 70, o = 108 },
    rune        = { file = "Ring_Rune",        i = 93, o = 115 },
}
ns.RING_TEXTURE_ORDER = { "main", "main_thick", "dark", "dark_l", "glass", "glass_thick", "rune" }

ns.RING_TYPES = { "none", "main", "main_gcd", "main_cast", "gcd", "cast", "health", "power", "health_power", "contrast" }

ns.RETICLES = {
    dot      = { file = "Reticle_Dot",      scale = 0.5 },
    circle   = { file = "Reticle_Circle",   scale = 1.0 },
    cross    = { file = "Reticle_Cross",    scale = 1.0 },
    x        = { file = "Reticle_X",        scale = 0.9 },
    diamond  = { file = "Reticle_Diamond",  scale = 1.0 },
    chevron  = { file = "Reticle_Chevron",  scale = 1.0 },
    flatline = { file = "Reticle_Flatline", scale = 1.0 },
    star     = { file = "Reticle_Star",     scale = 1.1 },
    arrow    = { file = "Reticle_Arrow",    scale = 1.0 },
    none     = {},
}
ns.RETICLE_ORDER = { "dot", "circle", "cross", "x", "diamond", "chevron", "flatline", "star", "arrow", "none" }

-- Temas de temporada para la estela: paleta de colores de los puntos y partículas propias.
ns.SEASONS = {
    candy     = { colors = { { 1, 0, 0 }, { 1, 1, 1 } },                                        particles = { "snow" } },
    lights    = { colors = { { 1, 0, 0 }, { 0, 1, 0 }, { 1, 0.84, 0 }, { 1, 1, 1 }, { 0.3, 0.7, 1 } }, particles = { "lights" } },
    halloween = { colors = { { 1, 0.5, 0 }, { 0.6, 0.2, 0.9 }, { 0.5, 1, 0.2 } },              particles = { "pumpkin", "bat" } },
    summer    = { colors = { { 1, 0.85, 0.2 }, { 1, 0.5, 0.05 }, { 1, 0.2, 0.05 } },           particles = { "ember" } },
    winter    = { colors = { { 1, 1, 1 }, { 0.6, 0.85, 1 }, { 0.3, 0.6, 1 } },                  particles = { "flake" } },
    carnival  = { colors = { { 1, 0.2, 0.4 }, { 1, 0.85, 0 }, { 0.2, 0.9, 0.3 }, { 0.2, 0.6, 1 }, { 0.8, 0.3, 1 } }, particles = { "confetti" } },
    spring    = { colors = { { 1, 0.6, 0.8 }, { 1, 1, 1 }, { 0.7, 1, 0.5 }, { 1, 0.95, 0.4 } }, particles = { "flower" } },
    valentine = { colors = { { 1, 0.2, 0.4 }, { 1, 0.5, 0.7 }, { 1, 0.8, 0.9 } },              particles = { "heart" } },
    lunar     = { colors = { { 1, 0.15, 0.1 }, { 1, 0.8, 0.2 } },                               particles = { "lantern", "firework" } },
    harvest   = { colors = { { 0.9, 0.45, 0.1 }, { 0.85, 0.2, 0.05 }, { 1, 0.75, 0.2 }, { 0.6, 0.35, 0.1 } }, particles = { "leaf" } },
    -- v1.0.0.4: temas de armas (las partículas llevan su propio color, la paleta tiñe la estela)
    axes      = { colors = { { 0.75, 0.78, 0.82 }, { 0.8, 0.12, 0.1 }, { 0.45, 0.45, 0.5 } },        particles = { "axe" } },
    daggers   = { colors = { { 0.85, 0.9, 1 }, { 0.3, 0.9, 0.35 }, { 0.55, 0.55, 0.65 } },          particles = { "dagger" } },
    swords    = { colors = { { 0.9, 0.92, 1 }, { 1, 0.84, 0.3 }, { 0.5, 0.7, 1 } },                 particles = { "sword" } },
    hammers   = { colors = { { 1, 0.85, 0.4 }, { 0.75, 0.6, 0.35 }, { 1, 1, 0.8 } },               particles = { "hammer", "sparkle" } },
    shields   = { colors = { { 0.3, 0.5, 1 }, { 1, 0.84, 0.3 }, { 0.8, 0.8, 0.85 } },              particles = { "shield" } },
    arrows    = { colors = { { 0.55, 0.85, 0.35 }, { 0.8, 0.65, 0.4 }, { 1, 1, 1 } },              particles = { "arrow" } },
    none      = { particles = { "snow" } },
}
ns.SEASON_ORDER   = { "candy", "lights", "halloween", "summer", "winter", "carnival", "spring", "valentine", "lunar", "harvest",
                      "axes", "daggers", "swords", "hammers", "shields", "arrows", "none" }
ns.PARTICLE_ORDER = { "theme", "snow", "sparkle", "both", "none" }
ns.TRAIL_COLOR_MODES = { "default", "class", "custom", "seasonal" }

-- Partículas: textura, tamaño, vida, movimiento, giro, probabilidad por paso y si se tiñen
-- con la paleta del tema. "BLEND" para las que llevan su propio color (calabaza, farolillo...).
ns.PARTICLES = {
    snow     = { tex = "Spark",     size = 24, life = 2.5, motion = "drift",    spin = 1.6, count = 2 },
    sparkle  = { tex = "Spark",     size = 20, life = 1.5, motion = "burst",    spin = 3.2, count = 2 },
    lights   = { tex = "Spark",     size = 18, life = 1.3, motion = "burst",    palette = true, speed = 25, count = 2 },
    pumpkin  = { tex = "Pumpkin",   size = 24, life = 2.2, motion = "float",    spin = 0.8, chance = 0.25, blend = "BLEND" },
    bat      = { tex = "Bat",       size = 24, life = 1.8, motion = "flutter",  chance = 0.12, blend = "BLEND" },
    ember    = { tex = "Spark",     size = 14, life = 1.2, motion = "rise",     palette = true, shrink = true, count = 2 },
    flake    = { tex = "Snowflake", size = 18, life = 2.8, motion = "drift",    palette = true, spin = 1.2, chance = 0.6 },
    confetti = { tex = "Confetti",  size = 12, life = 2.0, motion = "confetti", palette = true, spin = 8, count = 2, blend = "BLEND" },
    flower   = { tex = "Flower",    size = 18, life = 2.6, motion = "drift",    palette = true, spin = 1.5, chance = 0.4, blend = "BLEND" },
    heart    = { tex = "Heart",     size = 18, life = 2.0, motion = "float",    palette = true, chance = 0.4 },
    lantern  = { tex = "Lantern",   size = 22, life = 2.6, motion = "float",    chance = 0.15, blend = "BLEND" },
    firework = { tex = "Spark",     size = 14, life = 0.9, motion = "burst",    palette = true, speed = 60, chance = 0.5, count = 3 },
    leaf     = { tex = "Leaf",      size = 20, life = 2.8, motion = "drift",    palette = true, spin = 2.5, chance = 0.45, blend = "BLEND" },
    -- Armas. align = la punta mira hacia donde se mueve la partícula.
    axe      = { tex = "Axe",       size = 24, life = 1.6, motion = "throw",    spin = 9,   chance = 0.25, blend = "BLEND" },
    dagger   = { tex = "Dagger",    size = 20, life = 0.9, motion = "burst",    speed = 90, align = true, chance = 0.35, blend = "BLEND" },
    sword    = { tex = "Sword",     size = 26, life = 1.4, motion = "fall",     align = true, chance = 0.25, blend = "BLEND" },
    hammer   = { tex = "Hammer",    size = 22, life = 1.6, motion = "throw",    spin = 7,   chance = 0.22, blend = "BLEND" },
    shield   = { tex = "Shield",    size = 22, life = 2.0, motion = "float",    chance = 0.18, blend = "BLEND" },
    arrow    = { tex = "Arrow",     size = 22, life = 0.8, motion = "burst",    speed = 130, align = true, chance = 0.4, blend = "BLEND" },
}

-- v1.0.0.4: "ping_ring" pasa a ser "ping_in" (se cierra) y se añade "ping_out" (se abre).
ns.KEY_ACTIONS   = { "none", "show", "ping_in", "ping_out", "ping_area", "ping_cross", "crosshair" }
ns.SHAKE_ACTIONS = { "none", "ping_in", "ping_out", "ping_area", "ping_cross", "show_hidden" }
ns.STRATAS       = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
ns.POSITION_MODES = { "cursor", "fixed", "flying" }
ns.ACTIVITIES    = { "world", "dungeon", "raid", "scenario", "battleground", "arena" }

-- Modos de color disponibles por elemento.
ns.COLOR_TARGETS = {
    { key = "reticle",       modes = { "default", "class", "custom" } },
    { key = "main",          modes = { "default", "class", "custom" } },
    { key = "gcd",           modes = { "default", "class", "custom" } },
    { key = "cast",          modes = { "default", "class", "custom" } },
    { key = "health",        modes = { "default", "class", "custom" } },
    { key = "power",         modes = { "default", "power", "class", "custom" } },
    { key = "contrastOuter", modes = { "default", "class", "custom" } },
    { key = "contrastInner", modes = { "default", "class", "custom" } },
}

local DEFAULT_COLORS = {
    power = { 0, 0.5, 1 }, contrastOuter = { 0, 0, 0 },
}

-- Colores de poder por si PowerBarColor no estuviera disponible.
local POWER_FALLBACK = {
    [0] = { 0, 0, 1 }, [1] = { 1, 0, 0 }, [2] = { 1, 0.5, 0.25 }, [3] = { 1, 1, 0 },
    [6] = { 0, 0.82, 1 }, [8] = { 0.3, 0.52, 0.9 }, [9] = { 0.95, 0.9, 0.6 }, [12] = { 0.71, 1, 0.92 },
}

------------------------------------------------------------------------
-- Estado interno
------------------------------------------------------------------------
local root          -- marco que sigue al cursor
local reticleFrame  -- capa superior con la retícula
local mainRing      -- textura del anillo principal
local gcdRing, castRing, healthRing, powerRing   -- anillos de progreso
local contrastOuter, contrastInner
local pingTex, crosshair, trailFrame
local tracker = CreateFrame("Frame")

local inCombat = false
local gcd  = { active = false, start = 0, duration = 0 }
local cast = { active = false, start = 0, finish = 0, channel = false }
local enabled = { gcd = false, cast = false, health = false, power = false }

local lastMod = { shift = false, ctrl = false, alt = false }
local ping = { active = false, t = 0, duration = 0.5, from = 250, to = 70 }
local cross = { animating = false, holding = false, t = 0 }
local shake = { timer = 0, cooldown = 0, reversals = 0, dist = 0, dirX = 0, dirY = 0, showTimer = 0 }

local trailPool, trailActive, trailTimer, trailLastX, trailLastY = {}, {}, 0, 0, 0
local particlePool, particles = {}, {}
local seasonToggle, seasonIndex = false, 0

local function db() return ns.db end

------------------------------------------------------------------------
-- Colores
------------------------------------------------------------------------
local function ClassColor()
    local _, class = UnitClass("player")
    local t = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if t then return t.r, t.g, t.b end
    return 1, 1, 1
end

local function PowerTypeColor()
    local ptype, token = UnitPowerType("player")
    local c = PowerBarColor and (PowerBarColor[token] or PowerBarColor[ptype])
    if c and c.r then return c.r, c.g, c.b end
    c = POWER_FALLBACK[ptype] or POWER_FALLBACK[0]
    return c[1], c[2], c[3]
end

-- Color de un elemento según su modo (predeterminado / clase / personalizado / poder).
function P:GetColor(key)
    local c = db().colors[key]
    if key == "main" and db().combatColor.enabled and inCombat then
        local cc = db().combatColor
        return cc.r, cc.g, cc.b
    end
    local mode = c and c.mode or "default"
    if mode == "custom" then return c.r, c.g, c.b end
    if mode == "class" then return ClassColor() end
    if mode == "power" then return PowerTypeColor() end
    local d = DEFAULT_COLORS[key]
    if d then return d[1], d[2], d[3] end
    return 1, 1, 1
end

------------------------------------------------------------------------
-- Anillo de progreso (segmentos sobre una textura de fondo)
------------------------------------------------------------------------
local function NewProgressRing(level)
    local f = CreateFrame("Frame", nil, root)
    f:SetPoint("CENTER")
    f:SetWidth(1); f:SetHeight(1)
    f:SetFrameLevel(root:GetFrameLevel() + level)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetPoint("CENTER", f, "CENTER")
    f.bg:SetVertexColor(0.5, 0.5, 0.5, 0.7)
    f.dots, f.count, f.lit = {}, 0, 0
    f.r, f.g, f.b, f.a = 1, 1, 1, 1
    return f
end

-- Coloca los segmentos sobre la banda de la textura elegida, empezando en la hora `clock`.
local function LayoutRing(ring, size, texKey, clock)
    local t = ns.RING_TEXTURES[texKey] or ns.RING_TEXTURES.main
    local half = size / 2
    local radius = half * (t.i + t.o) / 256
    local thick = math.max(2, half * (t.o - t.i) / 128)
    ring.bg:SetTexture(MEDIA .. t.file)
    ring.bg:SetWidth(size); ring.bg:SetHeight(size)
    ring:SetWidth(size); ring:SetHeight(size)

    local n = math.floor(TWO_PI * radius / (thick * 0.4) + 0.5)
    n = math.max(24, math.min(240, n))
    local start = ((clock or 12) % 12) * math.pi / 6           -- 12 en punto = arriba
    for i = 1, n do
        local d = ring.dots[i]
        if not d then
            d = ring:CreateTexture(nil, "ARTWORK")
            d:SetTexture(MEDIA .. "Seg")
            ring.dots[i] = d
        end
        local a = start + (i - 0.5) / n * TWO_PI               -- sentido horario
        d:ClearAllPoints()
        d:SetPoint("CENTER", ring, "CENTER", radius * math.sin(a), radius * math.cos(a))
        d:SetWidth(thick); d:SetHeight(thick)
        d:SetVertexColor(ring.r, ring.g, ring.b, ring.a)
        d:Hide()
    end
    for i = n + 1, #ring.dots do ring.dots[i]:Hide() end
    ring.count, ring.lit = n, 0
end

local function SetRingColor(ring, r, g, b, a)
    a = a or 1
    if ring.r == r and ring.g == g and ring.b == b and ring.a == a then return end
    ring.r, ring.g, ring.b, ring.a = r, g, b, a
    for i = 1, ring.count do ring.dots[i]:SetVertexColor(r, g, b, a) end
end

-- p = fracción visible (0..1) desde el punto de inicio.
local function SetRingProgress(ring, p)
    local k = math.floor(math.max(0, math.min(1, p)) * ring.count + 0.5)
    if k == ring.lit then return end
    if k > ring.lit then
        for i = ring.lit + 1, k do ring.dots[i]:Show() end
    else
        for i = k + 1, ring.lit do ring.dots[i]:Hide() end
    end
    ring.lit = k
end

------------------------------------------------------------------------
-- Creación de los marcos
------------------------------------------------------------------------
local function CreateFrames()
    root = CreateFrame("Frame", "UltimatePointerFrame", UIParent)
    root:SetWidth(40); root:SetHeight(40)
    root:SetPoint("CENTER")
    root:EnableMouse(false)
    root:SetFrameLevel(10)
    P.root = root

    mainRing = root:CreateTexture(nil, "ARTWORK")
    mainRing:SetPoint("CENTER")

    contrastOuter = root:CreateTexture(nil, "ARTWORK")
    contrastOuter:SetPoint("CENTER")
    contrastInner = root:CreateTexture(nil, "OVERLAY")
    contrastInner:SetPoint("CENTER")

    powerRing  = NewProgressRing(1)
    healthRing = NewProgressRing(2)
    gcdRing    = NewProgressRing(3)
    castRing   = NewProgressRing(3)

    reticleFrame = CreateFrame("Frame", nil, root)
    reticleFrame:SetAllPoints(root)
    reticleFrame:SetFrameLevel(root:GetFrameLevel() + 8)
    reticleFrame.tex = reticleFrame:CreateTexture(nil, "OVERLAY")
    reticleFrame.tex:SetPoint("CENTER")

    local pingFrame = CreateFrame("Frame", nil, root)
    pingFrame:SetAllPoints(root)
    pingFrame:SetFrameLevel(root:GetFrameLevel() + 9)
    pingTex = pingFrame:CreateTexture(nil, "OVERLAY")
    pingTex:SetPoint("CENTER")
    pingTex:SetBlendMode("ADD")
    pingTex:SetVertexColor(1, 1, 1, 0.5)
    pingTex:Hide()

    -- Mira a pantalla completa (4 líneas que dejan un hueco alrededor del cursor)
    crosshair = CreateFrame("Frame", "UltimatePointerCrosshair", UIParent)
    crosshair:SetFrameStrata("BACKGROUND")
    crosshair:SetAllPoints(UIParent)
    crosshair:EnableMouse(false)
    crosshair:Hide()
    for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
        local line = crosshair:CreateTexture(nil, "OVERLAY")
        line:SetTexture(1, 1, 1, 0.5)
        crosshair[side] = line
    end
    crosshair.Top:SetWidth(2); crosshair.Bottom:SetWidth(2)
    crosshair.Left:SetHeight(2); crosshair.Right:SetHeight(2)

    -- Capa de la estela y las partículas (a pantalla completa, sin ratón)
    trailFrame = CreateFrame("Frame", nil, UIParent)
    trailFrame:SetAllPoints(UIParent)
    trailFrame:EnableMouse(false)
end

------------------------------------------------------------------------
-- Retícula, anillos y texturas
------------------------------------------------------------------------
local function UpdateReticle()
    local info = ns.RETICLES[db().reticle] or ns.RETICLES.dot
    local tex = reticleFrame.tex
    if not info.file then tex:Hide(); return end
    tex:SetTexture(MEDIA .. info.file)
    local size = 20 * info.scale * (db().reticleScale or 1)
    tex:SetWidth(size); tex:SetHeight(size)
    tex:SetVertexColor(P:GetColor("reticle"))
    tex:Show()
end

local function ContrastColor(key)
    local r, g, b = P:GetColor(key)
    return r, g, b, 1
end

local function ShowContrast(size)
    local c = db().contrast
    local outer = ns.RING_TEXTURES[c.outerTexture] or ns.RING_TEXTURES.main
    local inner = ns.RING_TEXTURES[c.innerTexture] or ns.RING_TEXTURES.main
    local so, si = size + c.outer * 2, size + c.inner * 2
    contrastOuter:SetTexture(MEDIA .. outer.file)
    contrastOuter:SetWidth(so); contrastOuter:SetHeight(so)
    contrastOuter:SetVertexColor(ContrastColor("contrastOuter"))
    contrastOuter:Show()
    contrastInner:SetTexture(MEDIA .. inner.file)
    contrastInner:SetWidth(si); contrastInner:SetHeight(si)
    contrastInner:SetVertexColor(ContrastColor("contrastInner"))
    contrastInner:Show()
end

-- Colores de los anillos (también se llama al entrar/salir de combate).
local combo = { gcd = false, cast = false }
local function UpdateRingColors()
    mainRing:SetVertexColor(P:GetColor("main"))
    -- Con "Principal + GCD/lanzamiento" y color predeterminado, gris para contrastar con el blanco.
    if combo.gcd and db().colors.gcd.mode == "default" then
        SetRingColor(gcdRing, 0.4, 0.4, 0.4, 1)
    else
        SetRingColor(gcdRing, P:GetColor("gcd"))
    end
    if combo.cast and db().colors.cast.mode == "default" then
        SetRingColor(castRing, 0.4, 0.4, 0.4, 1)
    else
        SetRingColor(castRing, P:GetColor("cast"))
    end
    SetRingColor(powerRing, P:GetColor("power"))
    if contrastOuter:IsShown() then
        contrastOuter:SetVertexColor(ContrastColor("contrastOuter"))
        contrastInner:SetVertexColor(ContrastColor("contrastInner"))
    end
end

local function UpdateHealth()
    if not enabled.health then return end
    local maxHP = UnitHealthMax("player")
    if not maxHP or maxHP <= 0 then return end
    local pct = UnitHealth("player") / maxHP
    local r, g, b
    if db().healthLock or pct > 0.70 then
        r, g, b = P:GetColor("health")
    elseif pct > 0.50 then r, g, b = 1.0, 0.788, 0.302
    elseif pct > 0.35 then r, g, b = 1.0, 0.451, 0.184
    else r, g, b = 0.8, 0.0, 0.02 end
    SetRingColor(healthRing, r, g, b, 0.8)
    SetRingProgress(healthRing, pct)
end

local function UpdatePower()
    if not enabled.power then return end
    local maxP = UnitPowerMax("player")
    if not maxP or maxP <= 0 then SetRingProgress(powerRing, 0); return end
    SetRingColor(powerRing, P:GetColor("power"))
    SetRingProgress(powerRing, UnitPower("player") / maxP)
end

-- Reparte los tipos de anillo elegidos en los tres huecos.
local function ApplyRings()
    mainRing:Hide(); contrastOuter:Hide(); contrastInner:Hide()
    for _, ring in ipairs({ gcdRing, castRing, healthRing, powerRing }) do
        ring:Hide(); ring.bg:Hide()
    end
    enabled.gcd, enabled.cast, enabled.health, enabled.power = false, false, false, false
    combo.gcd, combo.cast = false, false

    local d = db()
    local mainTex = ns.RING_TEXTURES[d.mainTexture] or ns.RING_TEXTURES.main

    local function ShowMain(size)
        mainRing:SetTexture(MEDIA .. mainTex.file)
        mainRing:SetWidth(size); mainRing:SetHeight(size)
        mainRing:Show()
    end
    -- Anillo de progreso: en un combinado usa la textura del anillo principal (encaja encima).
    local function ShowBar(ring, size, withBg, texKey, clock)
        LayoutRing(ring, size, texKey or d.barTexture, clock)
        ring:Show()
        if withBg then ring.bg:Show() end
    end

    for _, slot in ipairs(SLOT_ORDER) do
        local kind, size = d.rings[slot], SLOT_SIZE[slot]
        if kind == "main" then
            ShowMain(size)
        elseif kind == "gcd" then
            ShowBar(gcdRing, size, size == 70, nil, d.gcdClock); enabled.gcd = true
        elseif kind == "cast" then
            ShowBar(castRing, size, size == 70, nil, d.castClock); enabled.cast = true
        elseif kind == "main_gcd" then
            ShowMain(size); ShowBar(gcdRing, size, false, d.mainTexture, d.gcdClock)
            enabled.gcd, combo.gcd = true, true
        elseif kind == "main_cast" then
            ShowMain(size); ShowBar(castRing, size, false, d.mainTexture, d.castClock)
            enabled.cast, combo.cast = true, true
        elseif kind == "health" then
            ShowBar(healthRing, size, true); enabled.health = true
        elseif kind == "power" then
            ShowBar(powerRing, size, true); enabled.power = true
        elseif kind == "health_power" then
            ShowBar(healthRing, size, true); enabled.health = true
            ShowBar(powerRing, size + 14, true); enabled.power = true
        elseif kind == "contrast" then
            ShowContrast(size)
        end
    end

    -- Estado inicial de cada barra
    SetRingProgress(gcdRing, 0); SetRingProgress(castRing, 0)
    gcd.active = false
    if enabled.cast then P:CheckCast() end
    UpdateRingColors()
    UpdateHealth()
    UpdatePower()
end

------------------------------------------------------------------------
-- Visibilidad
------------------------------------------------------------------------
local function CurrentActivity()
    local inInstance, itype = IsInInstance()
    if not inInstance then return "world" end
    if itype == "party" then return "dungeon" end
    if itype == "raid" then return "raid" end
    if itype == "scenario" then return "scenario" end
    if itype == "pvp" then return "battleground" end
    if itype == "arena" then return "arena" end
    return "world"
end

local function AnyKeyIs(action)
    local k = db().keys
    return k.shift == action or k.ctrl == action or k.alt == action
end

local function ModifierHeld(action)
    local k = db().keys
    return (IsShiftKeyDown() and k.shift == action) or (IsControlKeyDown() and k.ctrl == action)
        or (IsAltKeyDown() and k.alt == action)
end

function P:UpdateVisibility()
    if not root then return end
    local d = db()
    local show
    if not d.enabled then
        show = false
    elseif d.visibility[CurrentActivity()] == false then
        show = false
    elseif shake.showTimer > 0 or ModifierHeld("show") then
        show = true
    elseif d.hideMouselook and IsMouselooking and IsMouselooking() then
        show = false
    elseif d.combatOnly then
        show = inCombat
    else
        -- Con una tecla en "Mostrar anillos", el puntero está oculto salvo al pulsarla.
        show = not AnyKeyIs("show")
    end
    if show then root:Show() else root:Hide() end
end

------------------------------------------------------------------------
-- GCD y lanzamientos
------------------------------------------------------------------------
function P:CheckGCD()
    if not enabled.gcd then return end
    local start, duration = GetSpellCooldown(GCD_SPELL)
    if start and duration and duration > 0 and duration <= 2 then
        if not gcd.active or start ~= gcd.start then
            gcd.active, gcd.start, gcd.duration = true, start, duration
        end
    end
end

function P:CheckCast()
    if not enabled.cast then return end
    local _, _, _, _, startMS, endMS = UnitCastingInfo("player")
    local channel = false
    if not startMS then
        _, _, _, _, startMS, endMS = UnitChannelInfo("player")
        channel = startMS ~= nil
    end
    if startMS and endMS and endMS - startMS > 100 then
        cast.active, cast.start, cast.finish, cast.channel = true, startMS / 1000, endMS / 1000, channel
    else
        cast.active = false
        SetRingProgress(castRing, 0)
    end
end

local function UpdateTimers()
    local now = GetTime()
    if gcd.active then
        local f = (now - gcd.start) / gcd.duration
        if f >= 1 then
            gcd.active = false
            SetRingProgress(gcdRing, 0)
        else
            SetRingProgress(gcdRing, db().gcdFill == "fill" and f or 1 - f)
        end
    end
    if cast.active then
        local total = cast.finish - cast.start
        local f = (now - cast.start) / total
        if f >= 1 then
            cast.active = false
            SetRingProgress(castRing, 0)
        else
            local fill = db().castFill == "fill"
            if cast.channel then fill = not fill end    -- los canalizados van al revés
            SetRingProgress(castRing, fill and f or 1 - f)
        end
    end
end

------------------------------------------------------------------------
-- Ping y mira
------------------------------------------------------------------------
-- kind: "in" (se cierra hacia el cursor), "out" (se abre desde el cursor) o "area".
-- Tamaño (px) y duración (ms) salen de las opciones pingIn / pingOut.
function P:PlayPing(kind)
    if not pingTex then return end
    local d = db()
    pingTex:SetTexture(MEDIA .. (kind == "area" and "Reticle_Dot" or "Ring_Main"))
    if kind == "out" then
        ping.from, ping.to = 30, d.pingOut.size
        ping.duration = d.pingOut.duration / 1000
    else
        ping.from, ping.to = d.pingIn.size, 70
        ping.duration = d.pingIn.duration / 1000
    end
    ping.duration = math.max(0.05, ping.duration)
    ping.active, ping.t = true, 0
    pingTex:SetWidth(ping.from); pingTex:SetHeight(ping.from)
    pingTex:SetAlpha(1)
    pingTex:Show()
end

local function UpdateCrosshairPosition()
    local s = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / s, cy / s
    local gap = (db().cross.gap or 35) * (db().scale or 1)
    local c = crosshair
    c.Top:ClearAllPoints()
    c.Top:SetPoint("TOP", UIParent, "TOPLEFT", cx, 0)
    c.Top:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", cx, cy + gap)
    c.Bottom:ClearAllPoints()
    c.Bottom:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", cx, 0)
    c.Bottom:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, cy - gap)
    c.Left:ClearAllPoints()
    c.Left:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, cy)
    c.Left:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", cx - gap, cy)
    c.Right:ClearAllPoints()
    c.Right:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, cy)
    c.Right:SetPoint("LEFT", UIParent, "BOTTOMLEFT", cx + gap, cy)
end

function P:PlayCrosshair()
    if not crosshair then return end
    cross.animating, cross.t = true, 0
    crosshair:SetAlpha(1)
    crosshair:Show()
    UpdateCrosshairPosition()
end

local function RunAction(action)
    if action == "ping_in" or action == "ping_ring" then P:PlayPing("in")
    elseif action == "ping_out" then P:PlayPing("out")
    elseif action == "ping_area" then P:PlayPing("area")
    elseif action == "ping_cross" then P:PlayCrosshair()
    elseif action == "show_hidden" then
        shake.showTimer = 2.0
        P:UpdateVisibility()
    end
end

local function UpdateAnimations(elapsed)
    if ping.active then
        ping.t = ping.t + elapsed
        if ping.t >= ping.duration then
            ping.active = false
            pingTex:Hide()
        else
            local p = ping.t / ping.duration
            local size = ping.from - (ping.from - ping.to) * p
            pingTex:SetWidth(size); pingTex:SetHeight(size)
            pingTex:SetAlpha(1 - p)
        end
    end

    if cross.holding then
        crosshair:SetAlpha(1)
        UpdateCrosshairPosition()
    elseif cross.animating then
        cross.t = cross.t + elapsed
        local duration = math.max(0.1, (db().cross.duration or 1500) / 1000)
        if cross.t >= duration then
            cross.animating = false
            crosshair:Hide()
        else
            local p = cross.t / duration
            crosshair:SetAlpha(p > 0.7 and 1 - (p - 0.7) / 0.3 or 1)
            UpdateCrosshairPosition()
        end
    end
end

------------------------------------------------------------------------
-- Teclas modificadoras
------------------------------------------------------------------------
local function UpdateModifiers()
    local k = db().keys
    local now = { shift = IsShiftKeyDown() and true or false, ctrl = IsControlKeyDown() and true or false,
                  alt = IsAltKeyDown() and true or false }
    local changed = false
    local holdCross = false
    for _, key in ipairs({ "shift", "ctrl", "alt" }) do
        local action = k[key]
        if now[key] ~= lastMod[key] then
            changed = true
            if now[key] then RunAction(action) end                     -- al pulsar
            if not now[key] and action == "crosshair" then             -- al soltar: se desvanece
                cross.holding = false
                P:PlayCrosshair()
            end
        end
        if now[key] and action == "crosshair" then holdCross = true end
    end
    if holdCross then
        cross.holding, cross.animating = true, false
        crosshair:Show()
    end
    lastMod.shift, lastMod.ctrl, lastMod.alt = now.shift, now.ctrl, now.alt
    if changed and AnyKeyIs("show") then P:UpdateVisibility() end
end

------------------------------------------------------------------------
-- Agitar el ratón: 3 cambios de dirección y >= 250 px en menos de 0,45 s
------------------------------------------------------------------------
local function ResetShake()
    shake.reversals, shake.dist, shake.timer, shake.dirX, shake.dirY = 0, 0, 0, 0, 0
end

local function UpdateShake(elapsed)
    if shake.cooldown > 0 then shake.cooldown = shake.cooldown - elapsed end
    if shake.showTimer > 0 then
        shake.showTimer = shake.showTimer - elapsed
        if shake.showTimer <= 0 then shake.showTimer = 0; P:UpdateVisibility() end
    end

    local action = db().shake
    if action == "none" or (IsMouselooking and IsMouselooking()) then
        ResetShake(); shake.lastX = nil
        return
    end

    local cx, cy = GetCursorPosition()
    if not shake.lastX then shake.lastX, shake.lastY = cx, cy; return end
    local dx, dy = cx - shake.lastX, cy - shake.lastY
    shake.lastX, shake.lastY = cx, cy

    local dist = math.sqrt(dx * dx + dy * dy)
    if dist > 8 then
        local dirX = math.abs(dx) > 6 and (dx > 0 and 1 or -1) or 0
        local dirY = math.abs(dy) > 6 and (dy > 0 and 1 or -1) or 0
        local reversed = false
        if dirX ~= 0 then
            if shake.dirX ~= 0 and dirX ~= shake.dirX then reversed = true end
            shake.dirX = dirX
        end
        if dirY ~= 0 then
            if shake.dirY ~= 0 and dirY ~= shake.dirY then reversed = true end
            shake.dirY = dirY
        end
        if reversed then shake.reversals = shake.reversals + 1 end
        shake.dist = shake.dist + dist
        shake.timer = shake.timer + elapsed
        if shake.reversals >= 3 and shake.dist >= 250 and shake.cooldown <= 0 then
            RunAction(action)
            ResetShake()
            shake.cooldown = 1.0
        end
    else
        shake.timer = shake.timer + elapsed
    end
    if shake.timer > 0.45 then ResetShake() end
end

------------------------------------------------------------------------
-- Estela y partículas de temporada
------------------------------------------------------------------------
local function GetTrailTexture()
    local t = table.remove(trailPool)
    if not t then
        t = trailFrame:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "Reticle_Dot")
        t:SetBlendMode("ADD")
    end
    return t
end

-- Color del siguiente punto de la estela: recorre la paleta del tema en orden.
local function SeasonColor(style)
    local theme = ns.SEASONS[style]
    local colors = theme and theme.colors
    if not colors then return 1, 1, 1 end
    seasonIndex = seasonIndex % #colors + 1
    local c = colors[seasonIndex]
    return c[1], c[2], c[3]
end

local function PaletteColor(style)
    local theme = ns.SEASONS[style]
    local colors = theme and theme.colors
    if not colors then return 1, 1, 1 end
    local c = colors[math.random(#colors)]
    return c[1], c[2], c[3]
end

local MAX_PARTICLES = 120

-- Gira una textura. Si el cliente no tiene SetRotation, gira las coordenadas de la textura
-- (las partículas tienen el dibujo dentro del círculo inscrito, así que no se recorta).
local function Rotate(t, a)
    if t.SetRotation then t:SetRotation(a); return end
    local c, s = math.cos(-a), math.sin(-a)
    local function C(x, y)
        x, y = x - 0.5, y - 0.5
        return 0.5 + x * c - y * s, 0.5 + x * s + y * c
    end
    local ulx, uly = C(0, 0); local llx, lly = C(0, 1)
    local urx, ury = C(1, 0); local lrx, lry = C(1, 1)
    t:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

local function SpawnParticle(x, y, def, style)
    if #particles >= MAX_PARTICLES then return end
    local p = table.remove(particlePool)
    if not p then p = trailFrame:CreateTexture(nil, "ARTWORK") end
    particles[#particles + 1] = p
    p:SetTexture(MEDIA .. def.tex)
    p:SetBlendMode(def.blend or "ADD")
    if def.palette then p:SetVertexColor(PaletteColor(style)) else p:SetVertexColor(1, 1, 1) end

    p.size = def.size * (0.7 + math.random() * 0.6)
    p:SetWidth(p.size); p:SetHeight(p.size)
    p.x, p.y = x, y
    p.life = def.life * (0.85 + math.random() * 0.3)
    p.maxLife = p.life
    p.gy, p.wobAmp, p.wobSpeed, p.wobPhase = 0, 0, 0, math.random() * TWO_PI
    p.shrink = def.shrink
    p.align = def.align

    local r = math.random
    local m = def.motion
    if m == "drift" then                     -- cae despacio, balanceándose (nieve, flores)
        p.vx, p.vy = (r() - 0.5) * 20, -30 - r() * 20
        p.wobAmp, p.wobSpeed = 6, 2 + r() * 2
    elseif m == "float" then                 -- sube despacio (calabazas, corazones, farolillos)
        p.vx, p.vy = (r() - 0.5) * 16, 20 + r() * 20
        p.wobAmp, p.wobSpeed = 5, 1.5 + r() * 1.5
    elseif m == "rise" then                  -- sube rápido y se apaga (brasas)
        p.vx, p.vy = (r() - 0.5) * 14, 40 + r() * 40
        p.wobAmp, p.wobSpeed = 3, 5 + r() * 4
    elseif m == "flutter" then               -- vuelo errático (murciélagos)
        p.vx, p.vy = (r() - 0.5) * 80, 15 + r() * 25
        p.wobAmp, p.wobSpeed = 10, 8 + r() * 4
    elseif m == "confetti" then              -- salta hacia arriba y cae con gravedad
        p.vx, p.vy = (r() - 0.5) * 120, 40 + r() * 60
        p.gy = -140
    elseif m == "throw" then                 -- lanzada en arco girando (hachas, martillos)
        p.vx, p.vy = (r() - 0.5) * 160, 70 + r() * 60
        p.gy = -220
    elseif m == "fall" then                  -- cae de punta (espadas)
        p.vx, p.vy = (r() - 0.5) * 30, -50 - r() * 50
        p.gy = -60
    else                                     -- "burst": sale hacia fuera (destellos, fuegos)
        local a = r() * TWO_PI
        local speed = (def.speed or 20) * (0.5 + r())
        p.vx, p.vy = math.cos(a) * speed, math.sin(a) * speed
    end
    p.rot, p.rotSpeed = r() * TWO_PI, (r() - 0.5) * (def.spin or 0)
    if p.align then p.rot, p.rotSpeed = math.atan2(p.vy, p.vx) - math.pi / 2, 0 end

    p:ClearAllPoints()
    p:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    p:SetTexCoord(0, 1, 0, 1)
    Rotate(p, p.rot)
    p:SetAlpha(1)
    p:Show()
end

-- Lanza las partículas que tocan en este paso según el tema y la opción elegida.
local function SpawnSeasonParticles(x, y, season)
    local kind = season.particles
    local list
    if kind == "theme" then
        local theme = ns.SEASONS[season.style] or ns.SEASONS.none
        list = theme.particles
    elseif kind == "both" then
        list = { "snow", "sparkle" }
    elseif kind == "snow" or kind == "sparkle" then
        list = { kind }
    end
    if not list then return end
    for _, name in ipairs(list) do
        local def = ns.PARTICLES[name]
        if def then
            for _ = 1, def.count or 1 do
                if math.random() <= (def.chance or 1) then SpawnParticle(x, y, def, season.style) end
            end
        end
    end
end

local function ClearTrail()
    for i = #trailActive, 1, -1 do
        trailActive[i]:Hide()
        trailPool[#trailPool + 1] = table.remove(trailActive, i)
    end
    for i = #particles, 1, -1 do
        particles[i]:Hide()
        particlePool[#particlePool + 1] = table.remove(particles, i)
    end
end

local function UpdateTrail(elapsed)
    local t = db().trail
    if not t.enabled or not root:IsShown() then
        if #trailActive > 0 or #particles > 0 then ClearTrail() end
        return
    end

    local s = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local dx, dy = cx - trailLastX, cy - trailLastY
    trailTimer = trailTimer + elapsed

    if trailTimer >= (t.density or 0.005) and math.sqrt(dx * dx + dy * dy) >= (t.minMove or 0.5)
        and #trailActive < 300 then
        trailTimer = 0
        local x, y = cx / s, cy / s
        local seasonal = db().colors.trail.mode == "seasonal"
        local r, g, b, alpha = 1, 1, 1, 1
        local spawnDot = true
        if seasonal then
            local season = db().season
            SpawnSeasonParticles(x, y, season)
            if season.style == "none" then spawnDot = false end
            r, g, b = SeasonColor(season.style)
            alpha = 0.5
        else
            r, g, b = P:GetColor("trail")
        end
        if spawnDot then
            local e = GetTrailTexture()
            trailActive[#trailActive + 1] = e
            e.life, e.x, e.y, e.alpha0 = t.duration or 0.5, x, y, alpha
            e:SetVertexColor(r, g, b, 1)
            local size = 50 * (t.scale or 1)
            e:SetWidth(size); e:SetHeight(size)
            e:ClearAllPoints()
            e:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
            e:SetAlpha(alpha)
            e:Show()
        end
        trailLastX, trailLastY = cx, cy
    end

    local duration = t.duration or 0.5
    local base = 50 * (t.scale or 1)
    for i = #trailActive, 1, -1 do
        local e = trailActive[i]
        e.life = e.life - elapsed
        if e.life <= 0 then
            e:Hide()
            trailPool[#trailPool + 1] = table.remove(trailActive, i)
        else
            local p = math.min(1, math.max(0, e.life / duration))
            local size = math.max(5, base * p)
            e:SetWidth(size); e:SetHeight(size)
            e:SetAlpha(p * (e.alpha0 or 1))
        end
    end

    for i = #particles, 1, -1 do
        local p = particles[i]
        p.life = p.life - elapsed
        if p.life <= 0 then
            p:Hide()
            particlePool[#particlePool + 1] = table.remove(particles, i)
        else
            p.vy = p.vy + p.gy * elapsed
            p.x, p.y = p.x + p.vx * elapsed, p.y + p.vy * elapsed
            p.wobPhase = p.wobPhase + p.wobSpeed * elapsed
            local frac = p.life / p.maxLife
            p:ClearAllPoints()
            p:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p.x + math.sin(p.wobPhase) * p.wobAmp, p.y)
            if p.align and p.gy ~= 0 then
                Rotate(p, math.atan2(p.vy, p.vx) - math.pi / 2)
            elseif p.rotSpeed ~= 0 then
                p.rot = p.rot + p.rotSpeed * elapsed
                Rotate(p, p.rot)
            end
            if p.shrink then
                local sz = math.max(2, p.size * frac)
                p:SetWidth(sz); p:SetHeight(sz)
            end
            p:SetAlpha(math.min(1, frac * 1.5))   -- se mantiene visible y se desvanece al final
        end
    end
end

------------------------------------------------------------------------
-- Bucle principal
------------------------------------------------------------------------
local lastFixedX, lastFixedY
local wasMouselook = false

local function OnUpdate(_, elapsed)
    local d = db()

    -- Posición: siguiendo al cursor o fija en pantalla
    local pos = d.position
    local fixed = pos.mode == "fixed" or (pos.mode == "flying" and IsFlying and IsFlying())
    if fixed then
        if lastFixedX ~= pos.x or lastFixedY ~= pos.y then
            root:ClearAllPoints()
            root:SetPoint("CENTER", UIParent, "CENTER", pos.x / (d.scale or 1), pos.y / (d.scale or 1))
            lastFixedX, lastFixedY = pos.x, pos.y
        end
    else
        lastFixedX = nil
        local x, y = GetCursorPosition()
        local s = root:GetEffectiveScale()
        root:ClearAllPoints()
        root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end

    if d.hideMouselook and IsMouselooking then
        local ml = IsMouselooking() and true or false
        if ml ~= wasMouselook then wasMouselook = ml; P:UpdateVisibility() end
    end

    UpdateModifiers()
    UpdateShake(elapsed)
    UpdateTimers()
    UpdateAnimations(elapsed)
    UpdateTrail(elapsed)
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local function OnEvent(_, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        P:UpdateVisibility(); UpdateRingColors()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        P:UpdateVisibility(); UpdateRingColors()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        inCombat = InCombatLockdown() and true or false
        P:UpdateVisibility(); UpdateHealth(); UpdatePower()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        P:CheckGCD()
    elseif event:find("^UNIT_SPELLCAST") then
        if unit ~= "player" then return end
        if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then P:CheckGCD() end
        -- Cualquier cambio de lanzamiento: se vuelve a consultar el estado real. Así un
        -- FAILED de un hechizo en cola no corta la barra de un lanzamiento en curso.
        P:CheckCast()
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if unit == "player" then UpdateHealth() end
    elseif event == "UNIT_POWER" or event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER"
        or event == "UNIT_DISPLAYPOWER" then
        if unit == "player" then UpdatePower() end
    end
end

local EVENTS = {
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "SPELL_UPDATE_COOLDOWN",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
}

------------------------------------------------------------------------
-- API pública
------------------------------------------------------------------------
-- Reaplica todos los ajustes (se llama al cambiar cualquier opción).
function P:Refresh()
    if not root then return end
    local d = db()
    if not d.enabled then
        tracker:SetScript("OnUpdate", nil)
        tracker:SetScript("OnEvent", nil)
        tracker:UnregisterAllEvents()
        root:Hide(); crosshair:Hide(); ClearTrail()
        return
    end

    root:SetScale(d.scale or 1)
    root:SetAlpha(d.alpha or 1)
    root:SetFrameStrata(d.strata or "HIGH")
    trailFrame:SetFrameStrata(d.strata or "HIGH")
    lastFixedX = nil

    -- Mira: grosor de las líneas
    local th = d.cross.size or 2
    crosshair.Top:SetWidth(th); crosshair.Bottom:SetWidth(th)
    crosshair.Left:SetHeight(th); crosshair.Right:SetHeight(th)

    UpdateReticle()
    ApplyRings()

    for _, ev in ipairs(EVENTS) do tracker:RegisterEvent(ev) end
    tracker:SetScript("OnEvent", OnEvent)
    tracker:SetScript("OnUpdate", OnUpdate)
    inCombat = InCombatLockdown() and true or false
    P:UpdateVisibility()
end

function P:Init()
    if root then return end
    CreateFrames()
    P:Refresh()
end
