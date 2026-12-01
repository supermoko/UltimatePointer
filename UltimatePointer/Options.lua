--[[
    UltimatePointer - Options.lua  (interfaz visual)

    Misma base que RuEnTranslator:
      - Ventana propia con pestañas (General / Anillos / Colores / Efectos / Ping y mira / Minimapa)
      - v1.0.0.4: perfiles (propios y preinstalados por clase y función) en la pestaña Minimapa,
        con importar/exportar en texto plano; diálogos propios con el mismo estilo.
      - Interruptor general ACTIVADO / DESACTIVADO en la cabecera
      - Botón del minimapa: clic izq. = ventana, clic der. = activar/desactivar, arrastrar = mover
        (con opciones de mostrar, bloquear y movimiento libre)
      - Acceso directo en Menú > Interfaz > AddOns

    Todo se aplica al instante: el propio cursor sirve de vista previa.
    Sin librerías externas: solo API de 5.4.8.
]]

local ADDON_NAME, ns = ...
local L = ns.L

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\media\\"
local win, footerFS, classFS, minimapBtn
local PR = ns.Profiles
local BuildClockHelp
local widgets = {}

------------------------------------------------------------------------
-- Estilo
------------------------------------------------------------------------
local FLAT = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
local C = {
    bg     = { 0.07, 0.08, 0.10, 0.97 },
    panel  = { 0.11, 0.13, 0.16, 1 },
    line   = { 0.27, 0.30, 0.36, 1 },
    on     = { 0.14, 0.42, 0.26, 1 },
    off    = { 0.16, 0.17, 0.21, 1 },
    accent = { 0.40, 0.80, 1.00, 1 },
}
local HINT = { 0.6, 0.62, 0.68 }

local function Paint(frame, bg, border)
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
end

local function Text(parent, str, x, y, font, r, g, b, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    fs:SetText(str)
    if r then fs:SetTextColor(r, g, b) end
    return fs
end

local function Tip(frame, title, body)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    if body then GameTooltip:AddLine(body, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

-- Tras cambiar un ajuste: reaplica el puntero y repinta la ventana.
local function Changed()
    ns:Apply()
    ns:RefreshOptions()
end

------------------------------------------------------------------------
-- Controles
------------------------------------------------------------------------
-- Interruptor tipo botón: punto verde + fondo verde cuando está activo.
local function NewToggle(parent, label, x, y, w, h, get, set, tipTitle, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(h)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)

    local dot = b:CreateTexture(nil, "ARTWORK")
    dot:SetWidth(10); dot:SetHeight(10)
    dot:SetPoint("LEFT", b, "LEFT", 10, 0)
    dot:SetTexture(1, 1, 1)

    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", b, "LEFT", 28, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)

    local hover = false
    local function Repaint()
        local on = get() and true or false
        Paint(b, on and C.on or C.off, hover and C.accent or C.line)
        if on then dot:SetTexture(0.35, 1, 0.55) else dot:SetTexture(0.45, 0.45, 0.50) end
    end

    b:SetScript("OnClick", function() set(not get()); Changed() end)
    b:SetScript("OnEnter", function(self)
        hover = true; Repaint()
        if tipTitle then Tip(self, tipTitle, tipBody) end
    end)
    b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
    b.refresh = Repaint
    widgets[#widgets + 1] = b
    return b
end

local function NewButton(parent, label, x, y, w, h, onclick)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(h)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)
    Paint(b, C.off, C.line)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    fs:SetText(label)
    b.label = fs
    b:SetScript("OnEnter", function(self)
        Paint(b, C.panel, C.accent)
        if self.tipTitle then Tip(self, self.tipTitle, self.tipBody) end
    end)
    b:SetScript("OnLeave", function() Paint(b, C.off, C.line); GameTooltip:Hide() end)
    b:SetScript("OnClick", onclick)
    -- Habilitar / inhabilitar con aspecto atenuado
    b.SetUsable = function(self, ok)
        self:SetAlpha(ok and 1 or 0.4)
        if ok then self:Enable() else self:Disable() end
    end
    return b
end

-- Selector cíclico: "< Etiqueta: valor >". Clic izq. = siguiente, clic der. = anterior.
local function NewCycle(parent, label, x, y, w, list, nameFn, get, set, tipBody)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(26)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop(FLAT)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local left = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    left:SetPoint("LEFT", b, "LEFT", 8, 0); left:SetText("<")
    local right = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    right:SetPoint("RIGHT", b, "RIGHT", -8, 0); right:SetText(">")
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 20, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -20, 0)

    local hover = false
    local function Repaint()
        Paint(b, hover and C.panel or C.off, hover and C.accent or C.line)
        fs:SetText("|cffffd100" .. label .. ":|r " .. nameFn(get()))
    end

    b:SetScript("OnClick", function(_, mouse)
        local cur, idx = get(), 1
        for i, v in ipairs(list) do if v == cur then idx = i end end
        local step = (mouse == "RightButton") and -1 or 1
        set(list[(idx - 1 + step) % #list + 1])
        Changed()
    end)
    b:SetScript("OnEnter", function(self)
        hover = true; Repaint()
        Tip(self, label, (tipBody and (tipBody .. "\n\n") or "") .. L["UI_CYCLE_TIP"])
    end)
    b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
    b.refresh = Repaint
    widgets[#widgets + 1] = b
    return b
end

local sliderCount = 0
local function NewSlider(parent, text, minV, maxV, step, fmt, x, y, w, get, set)
    sliderCount = sliderCount + 1
    local sname = "UltimatePointerSlider" .. sliderCount
    local s = CreateFrame("Slider", sname, parent, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    s:SetWidth(w)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    _G[sname .. "Low"]:SetText(fmt:format(minV))
    _G[sname .. "High"]:SetText(fmt:format(maxV))

    local function Round(v) return math.floor(v / step + 0.5) * step end
    local function UpdateText(v) _G[sname .. "Text"]:SetText(text .. ": " .. fmt:format(v)) end

    s:SetScript("OnValueChanged", function(self, v)
        v = Round(v)
        UpdateText(v)
        if not self.updating and v ~= self.last then
            self.last = v
            set(v)
            ns:Apply()
        end
    end)
    s.refresh = function()
        s.updating = true
        local v = get()
        s.last = v
        s:SetValue(v)
        UpdateText(v)
        s.updating = false
    end
    widgets[#widgets + 1] = s
    return s
end

-- Cuadro de color: abre el selector de Blizzard. `onPick` se llama al elegir un color.
local function NewSwatch(parent, x, y, getRGB, setRGB, tipTitle, tipBody)
    local sw = CreateFrame("Button", nil, parent)
    sw:SetWidth(26); sw:SetHeight(26)
    sw:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    sw:SetBackdrop(FLAT)

    local function Pick(r, g, b) setRGB(r, g, b); Changed() end
    sw:SetScript("OnClick", function()
        local r, g, b = getRGB()
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { r = r, g = g, b = b }
        ColorPickerFrame.func = function() Pick(ColorPickerFrame:GetColorRGB()) end
        ColorPickerFrame.cancelFunc = function(prev) Pick(prev.r, prev.g, prev.b) end
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Hide()   -- Hide+Show fuerza que el selector lea los valores nuevos
        ColorPickerFrame:Show()
    end)
    sw:SetScript("OnEnter", function(self) Tip(self, tipTitle, tipBody) end)
    sw:SetScript("OnLeave", function() GameTooltip:Hide() end)
    sw.refresh = function()
        local r, g, b = getRGB()
        sw:SetBackdropColor(r, g, b, 1)
        sw:SetBackdropBorderColor(1, 1, 1, 1)
    end
    widgets[#widgets + 1] = sw
    return sw
end

-- Atenúa e inhabilita un control cuando su condición previa no se cumple.
local function Dependent(control, isEnabled)
    local base = control.refresh
    control.refresh = function()
        base()
        local ok = isEnabled()
        control:SetAlpha(ok and 1 or 0.4)
        if ok then control:Enable() else control:Disable() end
    end
end

------------------------------------------------------------------------
-- Botón del minimapa (igual que en RuEnTranslator)
------------------------------------------------------------------------
local function PlaceMinimapButton()
    local mm = ns.db.minimap
    local btn = minimapBtn
    btn:ClearAllPoints()
    if mm.free and mm.x and mm.y then
        if btn:GetParent() ~= UIParent then btn:SetParent(UIParent) end
        local k = UIParent:GetEffectiveScale() / btn:GetEffectiveScale()
        btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", mm.x * k, mm.y * k)
    else
        if btn:GetParent() ~= Minimap then btn:SetParent(Minimap) end
        local a = math.rad(mm.angle or 215)
        btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
end

local function SaveFreePosition()
    local btn = minimapBtn
    if not btn then return end
    local left, bottom = btn:GetLeft(), btn:GetBottom()
    if not left or not bottom then return end
    local k = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    ns.db.minimap.x, ns.db.minimap.y = left * k, bottom * k
end

local function RefreshMinimapButton()
    if not minimapBtn or not ns.db then return end
    if ns.db.minimap.hide then minimapBtn:Hide() else minimapBtn:Show() end
    PlaceMinimapButton()
    minimapBtn.icon:SetDesaturated(not ns.db.enabled)
end

local function BuildMinimapButton()
    local btn = CreateFrame("Button", "UltimatePointerMinimapButton", Minimap)
    minimapBtn = btn
    btn:SetWidth(31); btn:SetHeight(31)
    btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetWidth(20); bg:SetHeight(20)
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -5)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(18); icon:SetHeight(18)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -6)
    icon:SetTexture(MEDIA .. "Cursor")          -- v1.0.0.4: cursor típico de Windows
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetWidth(53); border:SetHeight(53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)

    btn:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns:SetEnabled(not ns.db.enabled)
        else
            ns:ToggleWindow()
        end
    end)
    btn:SetScript("OnDragStart", function(self)
        if ns.db.minimap.locked then return end
        if ns.db.minimap.free then
            self.dragging = true
            self:StartMoving()
            return
        end
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            ns.db.minimap.angle = math.deg(math.atan2(py / s - my, px / s - mx))
            PlaceMinimapButton()
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if self.dragging then
            self.dragging = false
            self:StopMovingOrSizing()
            SaveFreePosition()
            PlaceMinimapButton()
        end
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("UltimatePointer", 0.4, 0.8, 1)
        GameTooltip:AddLine(ns.db.enabled and L["ENABLED"] or L["DISABLED"])
        GameTooltip:AddLine(L["UI_TIP_LEFT"], 0.8, 0.8, 0.8)
        GameTooltip:AddLine(L["UI_TIP_RIGHT"], 0.8, 0.8, 0.8)
        if not ns.db.minimap.locked then GameTooltip:AddLine(L["UI_TIP_DRAG"], 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    RefreshMinimapButton()
end

------------------------------------------------------------------------
-- Ventana principal
------------------------------------------------------------------------
local function Named(prefix) return function(v) return L[prefix .. v] end end

------------------------------------------------------------------------
-- Reloj de ejemplo (pestaña Anillos): un anillo pequeño que repite la animación
-- del GCD o del lanzamiento con los ajustes actuales.
--   punto verde     = inicio y fin (la hora elegida)
--   barra amarilla  = avanza en el sentido de las agujas del reloj
--   12 / 3 / 6 / 9  = referencia de las horas
------------------------------------------------------------------------
local DEMO_SEGMENTS, DEMO_RADIUS = 48, 24
local DEMO_PERIOD, DEMO_RUN = 2.6, 1.8     -- ciclo completo / tiempo que dura la barra

local function ClockPos(hour, radius)
    local a = (hour % 12) * math.pi / 6
    return radius * math.sin(a), radius * math.cos(a)
end

local function BuildClockDemo(parent, x, y, title, getClock, getFill, reverse)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(96); f:SetHeight(96)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(MEDIA .. "Ring_Main")
    bg:SetWidth(DEMO_RADIUS * 2 * 256 / 164); bg:SetHeight(DEMO_RADIUS * 2 * 256 / 164)
    bg:SetPoint("CENTER")
    bg:SetVertexColor(0.45, 0.45, 0.5, 0.6)

    for _, h in ipairs({ 12, 3, 6, 9 }) do
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        local dx, dy = ClockPos(h, DEMO_RADIUS + 15)
        fs:SetPoint("CENTER", f, "CENTER", dx, dy)
        fs:SetText(h)
    end

    local dots = {}
    for i = 1, DEMO_SEGMENTS do
        local d = f:CreateTexture(nil, "ARTWORK")
        d:SetTexture(MEDIA .. "Seg")
        d:SetWidth(5); d:SetHeight(5)
        d:SetVertexColor(1, 0.82, 0.2)
        d:Hide()
        dots[i] = d
    end

    local marker = f:CreateTexture(nil, "OVERLAY")
    marker:SetTexture(MEDIA .. "Seg")
    marker:SetWidth(11); marker:SetHeight(11)
    marker:SetVertexColor(0.3, 1, 0.45)

    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOP", f, "BOTTOM", 0, 2)
    label:SetText(title)

    local lastClock, lit, t = nil, 0, 0
    local function Layout()
        local clock = getClock()
        if clock == lastClock then return end
        lastClock = clock
        for i = 1, DEMO_SEGMENTS do
            local dx, dy = ClockPos(clock + (i - 0.5) / DEMO_SEGMENTS * 12, DEMO_RADIUS)
            dots[i]:ClearAllPoints()
            dots[i]:SetPoint("CENTER", f, "CENTER", dx, dy)
        end
        local mx, my = ClockPos(clock, DEMO_RADIUS)
        marker:ClearAllPoints()
        marker:SetPoint("CENTER", f, "CENTER", mx, my)
    end

    local function Show(k)
        if k == lit then return end
        for i = 1, DEMO_SEGMENTS do if i <= k then dots[i]:Show() else dots[i]:Hide() end end
        lit = k
    end

    -- Solo se anima mientras la pestaña está visible (OnUpdate no corre en marcos ocultos).
    f:SetScript("OnUpdate", function(_, elapsed)
        Layout()
        t = (t + elapsed) % DEMO_PERIOD
        local p = math.min(1, t / DEMO_RUN)
        local fill = getFill() == "fill"
        if reverse then fill = not fill end
        Show(math.floor((fill and p or 1 - p) * DEMO_SEGMENTS + 0.5))
    end)
    f.refresh = function() lastClock = nil; Layout() end
    widgets[#widgets + 1] = f
    return f
end

-- Recuadro con los dos relojes y la explicación entre ellos.
------------------------------------------------------------------------
-- Panel "Partes del puntero" (a la derecha de la ventana, solo en la pestaña Anillos):
-- dibujo a escala de la retícula y los tres anillos, cada uno con su color, y una
-- leyenda con lo que tiene puesto cada hueco ahora mismo.
------------------------------------------------------------------------
local ANATOMY_SCALE = 1.75
local ANATOMY_PARTS = {
    { key = "reticle", color = { 1, 1, 1 } },
    { key = "inner", size = 50, color = { 0.30, 0.85, 1.00 } },
    { key = "main",  size = 70, color = { 1.00, 0.82, 0.20 } },
    { key = "outer", size = 90, color = { 1.00, 0.45, 0.25 } },
}

local function BuildAnatomyPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetWidth(232); p:SetHeight(372)
    p:SetPoint("TOPLEFT", parent, "TOPRIGHT", 6, 0)
    p:SetBackdrop(FLAT)
    Paint(p, C.bg, C.line)
    p:Hide()

    Text(p, L["ANATOMY_TITLE"], 12, -12, "GameFontNormal", C.accent[1], C.accent[2], C.accent[3])

    -- Dibujo: los anillos con el mismo tamaño relativo que en el juego (50 / 70 / 90 px).
    local stage = CreateFrame("Frame", nil, p)
    stage:SetWidth(170); stage:SetHeight(170)
    stage:SetPoint("TOP", p, "TOP", 0, -34)
    local textures = {}
    for _, part in ipairs(ANATOMY_PARTS) do
        local t = stage:CreateTexture(nil, part.size and "ARTWORK" or "OVERLAY")
        t:SetPoint("CENTER")
        if part.size then
            t:SetTexture(MEDIA .. "Ring_Main")
            t:SetWidth(part.size * ANATOMY_SCALE); t:SetHeight(part.size * ANATOMY_SCALE)
        else
            t:SetTexture(MEDIA .. "Reticle_Dot")
            t:SetWidth(16); t:SetHeight(16)
        end
        t:SetVertexColor(part.color[1], part.color[2], part.color[3])
        textures[part.key] = t
    end

    -- Leyenda: color + nombre del hueco + lo que tiene puesto.
    local rows = {}
    for i, part in ipairs(ANATOMY_PARTS) do
        local y = -214 - (i - 1) * 34
        local sw = p:CreateTexture(nil, "ARTWORK")
        sw:SetTexture(part.color[1], part.color[2], part.color[3], 1)
        sw:SetWidth(10); sw:SetHeight(10)
        sw:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y - 2)
        local name = Text(p, L["ANATOMY_" .. part.key], 32, y, "GameFontNormalSmall")
        local value = Text(p, "", 32, y - 14, "GameFontHighlightSmall", 0.85, 0.85, 0.85, 190)
        rows[part.key] = value
    end
    Text(p, L["ANATOMY_HINT"], 12, -350, "GameFontDisableSmall", nil, nil, nil, 210)

    p.refresh = function()
        local db = ns.db
        rows.reticle:SetText(L["RET_" .. db.reticle])
        textures.reticle:SetAlpha(db.reticle == "none" and 0.25 or 1)
        for _, slot in ipairs({ "inner", "main", "outer" }) do
            local kind = db.rings[slot]
            rows[slot]:SetText(L["RING_" .. kind])
            textures[slot]:SetAlpha(kind == "none" and 0.15 or 1)
        end
    end
    widgets[#widgets + 1] = p
    return p
end

BuildClockHelp = function(parent, y)
    local box = CreateFrame("Frame", nil, parent)
    box:SetWidth(496); box:SetHeight(130)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    box:SetBackdrop(FLAT)
    Paint(box, C.panel, C.line)

    BuildClockDemo(box, 6, -8, L["OPT_GCD_FILL"],
        function() return ns.db.gcdClock end, function() return ns.db.gcdFill end)
    BuildClockDemo(box, 394, -8, L["OPT_CAST_FILL"],
        function() return ns.db.castClock end, function() return ns.db.castFill end)

    Text(box, L["HELP_CLOCK_TITLE"], 110, -8, "GameFontNormal")
    local body = Text(box, L["HELP_CLOCK_BODY"], 110, -26, "GameFontHighlightSmall", 0.85, 0.85, 0.85, 278)
    body:SetSpacing(2)
end

------------------------------------------------------------------------
-- Diálogo propio (confirmaciones, pedir nombre, exportar / importar texto)
--   ShowDialog{ title, text, edit = "texto inicial" (una línea), box = "texto" (varias líneas),
--               readOnly = true, buttons = { { label, fn(editText, boxText) }, ... } }
--   Al pulsar un botón el diálogo se cierra y luego se llama a fn (que puede abrir otro).
------------------------------------------------------------------------
local dlg
local DLG_W = 440

local function BuildDialog()
    dlg = CreateFrame("Frame", "UltimatePointerDialog", UIParent)
    dlg:SetWidth(DLG_W); dlg:SetHeight(200)
    dlg:SetFrameStrata("DIALOG"); dlg:SetToplevel(true)
    dlg:SetBackdrop(FLAT)
    Paint(dlg, C.bg, C.accent)
    dlg:EnableMouse(true); dlg:SetMovable(true); dlg:SetClampedToScreen(true)
    dlg:RegisterForDrag("LeftButton")
    dlg:SetScript("OnDragStart", function(self) self:StartMoving() end)
    dlg:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    dlg:Hide()
    tinsert(UISpecialFrames, "UltimatePointerDialog")

    dlg.title = Text(dlg, "", 14, -12, "GameFontNormal", C.accent[1], C.accent[2], C.accent[3], DLG_W - 28)
    dlg.text = Text(dlg, "", 14, -34, "GameFontHighlightSmall", 0.9, 0.9, 0.9, DLG_W - 28)
    dlg.text:SetSpacing(2)

    -- Campo de una línea (nombres)
    local edit = CreateFrame("EditBox", "UltimatePointerDialogEdit", dlg, "InputBoxTemplate")
    edit:SetWidth(DLG_W - 44); edit:SetHeight(20)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(40)
    edit:SetScript("OnEscapePressed", function() dlg:Hide() end)
    edit:SetScript("OnEnterPressed", function() if dlg.buttons[1]:IsShown() then dlg.buttons[1]:Click() end end)
    dlg.edit = edit

    -- Cuadro de varias líneas con barra de desplazamiento (exportar / importar)
    local bg = CreateFrame("Frame", nil, dlg)
    bg:SetWidth(DLG_W - 28); bg:SetHeight(176)
    bg:SetBackdrop(FLAT)
    Paint(bg, { 0.03, 0.04, 0.05, 1 }, C.line)
    dlg.boxBg = bg
    local scroll = CreateFrame("ScrollFrame", "UltimatePointerDialogScroll", bg, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", bg, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -26, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(DLG_W - 64); box:SetHeight(160)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function() dlg:Hide() end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if self.readOnly and userInput then          -- exportar: no se puede editar, solo copiar
            self:SetText(self.fixed or "")
            self:HighlightText()
        end
        if ScrollingEdit_OnTextChanged then ScrollingEdit_OnTextChanged(self, scroll) end
    end)
    box:SetScript("OnCursorChanged", function(self, ...)
        if ScrollingEdit_OnCursorChanged then ScrollingEdit_OnCursorChanged(self, ...) end
    end)
    box:SetScript("OnUpdate", function(self, elapsed)
        if ScrollingEdit_OnUpdate then ScrollingEdit_OnUpdate(self, elapsed, scroll) end
    end)
    scroll:SetScrollChild(box)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseDown", function() box:SetFocus() end)
    dlg.box = box

    dlg.buttons = {}
    for i = 1, 4 do
        local b = NewButton(dlg, "", 0, 0, 100, 24, function()
            local o = dlg.opts
            local fn = o and o.buttons[i] and o.buttons[i].fn
            local editText, boxText = dlg.edit:GetText(), dlg.box:GetText()
            dlg:Hide()
            if fn then fn(editText, boxText) end
        end)
        dlg.buttons[i] = b
    end
end

local function ShowDialog(o)
    if not dlg then BuildDialog() end
    dlg:Hide()
    dlg.opts = o
    dlg.title:SetText(o.title or "UltimatePointer")
    dlg.text:SetText(o.text or "")

    local y = -34 - (o.text and o.text ~= "" and (dlg.text:GetStringHeight() + 10) or 0)
    if o.edit ~= nil then
        dlg.edit:ClearAllPoints()
        dlg.edit:SetPoint("TOPLEFT", dlg, "TOPLEFT", 22, y)
        dlg.edit:SetText(o.edit)
        dlg.edit:Show()
        y = y - 30
    else
        dlg.edit:Hide()
    end
    if o.box ~= nil then
        dlg.boxBg:ClearAllPoints()
        dlg.boxBg:SetPoint("TOPLEFT", dlg, "TOPLEFT", 14, y)
        dlg.boxBg:Show()
        dlg.box.readOnly, dlg.box.fixed = o.readOnly, o.box
        dlg.box:SetText(o.box)
        dlg.box:SetCursorPosition(0)
        y = y - 186
    else
        dlg.boxBg:Hide()
    end

    local list = o.buttons or { { label = L["DLG_OK"] } }
    local n = #list
    local perRow = (n > 3) and 2 or n
    local w = (DLG_W - 28 - (perRow - 1) * 8) / perRow
    y = y - 4
    for i, b in ipairs(dlg.buttons) do
        local def = list[i]
        if def then
            local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", dlg, "TOPLEFT", 14 + col * (w + 8), y - row * 30)
            b.label:SetText(def.label)
            b:Show()
        else
            b:Hide()
        end
    end
    y = y - math.ceil(n / perRow) * 30
    dlg:SetHeight(-y + 10)

    dlg:ClearAllPoints()
    if win and win:IsShown() then dlg:SetPoint("CENTER", win, "CENTER", 0, 60) else dlg:SetPoint("CENTER") end
    dlg:Show(); dlg:Raise()
    if o.edit ~= nil then dlg.edit:SetFocus(); dlg.edit:HighlightText()
    elseif o.box ~= nil then dlg.box:SetFocus(); if o.readOnly then dlg.box:HighlightText() end end
end

-- Pide un nombre de perfil. Si ya existe (y no es `keep`), pregunta antes de sobrescribirlo.
--   alt = { label, fn } añade un segundo botón que también recibe el nombre.
local function AskName(title, text, default, onOk, keep, alt)
    local function Accept(fn)
        return function(raw)
            local name = PR:CleanName(raw)
            if name == "" then
                ShowDialog({ title = title, text = "|cffff6060" .. L["DLG_NAME_EMPTY"] .. "|r\n" .. (text or ""),
                    edit = raw, buttons = { { label = L["DLG_OK"], fn = Accept(fn) }, { label = L["DLG_CANCEL"] } } })
                return
            end
            if PR:Exists(name) and name ~= keep then
                ShowDialog({ title = L["DLG_OVERWRITE_TITLE"], text = L["DLG_OVERWRITE_TEXT"]:format(name),
                    buttons = { { label = L["DLG_OVERWRITE"], fn = function() fn(name) end }, { label = L["DLG_CANCEL"] } } })
                return
            end
            fn(name)
        end
    end
    local buttons = { { label = L["DLG_OK"], fn = Accept(onOk) } }
    if alt then buttons[#buttons + 1] = { label = alt.label, fn = Accept(alt.fn) } end
    buttons[#buttons + 1] = { label = L["DLG_CANCEL"] }
    ShowDialog({ title = title, text = text, edit = default or "", buttons = buttons })
end

------------------------------------------------------------------------
-- Recuadro "¿Qué es la capa de dibujo?" (pestaña General)
-- Un solo bloque a todo el ancho; en la línea del orden de capas se resalta la actual.
------------------------------------------------------------------------
local function BuildStrataHelp(parent, y)
    local box = CreateFrame("Frame", nil, parent)
    box:SetWidth(496); box:SetHeight(116)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    box:SetBackdrop(FLAT)
    Paint(box, C.panel, C.line)

    Text(box, L["HELP_STRATA_TITLE"], 10, -8, "GameFontNormal")
    local body = Text(box, "", 10, -26, "GameFontHighlightSmall", 0.85, 0.85, 0.85, 476)
    body:SetSpacing(3)

    box.refresh = function()
        local order = {}
        for _, strata in ipairs(ns.STRATAS) do
            local name = L["STRATA_" .. strata]
            if strata == ns.db.strata then name = "|cff66ccff[" .. name .. "]|r" end
            order[#order + 1] = name
        end
        body:SetText(L["HELP_STRATA_BODY"] .. "\n" .. L["HELP_STRATA_ORDER"] .. " " .. table.concat(order, " > ")
            .. "\n" .. L["HELP_STRATA_TIP"])
        -- El alto del recuadro se ajusta al texto para que la última línea no se salga.
        box:SetHeight(math.max(116, 26 + body:GetStringHeight() + 12))
    end
    widgets[#widgets + 1] = box
    return box
end

------------------------------------------------------------------------
-- Cuadrícula de temas de la estela (pestaña Efectos)
-- Cada casilla: icono de la partícula + nombre + paleta. Al elegir un tema se activa la
-- estela en modo "Temporada" para verlo al momento.
------------------------------------------------------------------------
local function ThemeIcon(style)
    local theme = ns.SEASONS[style] or ns.SEASONS.none
    local def = ns.PARTICLES[theme.particles and theme.particles[1] or "snow"] or ns.PARTICLES.snow
    local r, g, b = 1, 1, 1
    if def.palette and theme.colors then r, g, b = theme.colors[1][1], theme.colors[1][2], theme.colors[1][3] end
    return MEDIA .. def.tex, def.blend or "ADD", r, g, b
end

local function BuildThemeGrid(parent, y, isActive)
    for i, style in ipairs(ns.SEASON_ORDER) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local b = CreateFrame("Button", nil, parent)
        b:SetWidth(160); b:SetHeight(26)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", col * 168, y - row * 30)
        b:SetBackdrop(FLAT)

        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetWidth(20); icon:SetHeight(20)
        icon:SetPoint("LEFT", b, "LEFT", 4, 0)
        local tex, blend, ir, ig, ib = ThemeIcon(style)
        icon:SetTexture(tex); icon:SetBlendMode(blend); icon:SetVertexColor(ir, ig, ib)

        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", b, "LEFT", 28, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", -34, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText(L["SEASON_" .. style])

        local colors = ns.SEASONS[style].colors or {}
        for k = 1, math.min(5, #colors) do
            local chip = b:CreateTexture(nil, "ARTWORK")
            chip:SetTexture(colors[k][1], colors[k][2], colors[k][3], 1)
            chip:SetWidth(5); chip:SetHeight(12)
            chip:SetPoint("RIGHT", b, "RIGHT", -4 - (math.min(5, #colors) - k) * 6, 0)
        end

        local hover = false
        local function Repaint()
            local sel = ns.db.season.style == style
            Paint(b, sel and C.on or (hover and C.panel or C.off), (sel or hover) and C.accent or C.line)
            b:SetAlpha((isActive() or sel) and 1 or 0.55)
        end
        b:SetScript("OnClick", function()
            ns.db.season.style = style
            ns.db.colors.trail.mode = "seasonal"
            ns.db.trail.enabled = true
            Changed()
        end)
        b:SetScript("OnEnter", function(self)
            hover = true; Repaint()
            Tip(self, L["SEASON_" .. style], L["OPT_THEME_TIP"])
        end)
        b:SetScript("OnLeave", function() hover = false; Repaint(); GameTooltip:Hide() end)
        b.refresh = Repaint
        widgets[#widgets + 1] = b
    end
    return y - math.ceil(#ns.SEASON_ORDER / 3) * 30
end

------------------------------------------------------------------------
-- Perfiles (pestaña Minimapa)
------------------------------------------------------------------------
local PROFILE_ROWS = 8
local PROFILE_FILTERS = { "mine_class", "mine", "presets" }
local prof = { filter = "mine_class", offset = 0 }

local function SameEntry(a, b) return a and b and a.kind == b.kind and a.id == b.id end

local function ProfileEntries()
    local list = {}
    if prof.filter ~= "presets" then
        for _, name in ipairs(PR:UserNames()) do list[#list + 1] = { kind = "user", id = name, name = name } end
    end
    if prof.filter ~= "mine" then
        local _, myClass = UnitClass("player")
        for _, p in ipairs(PR:GetPresets()) do
            if prof.filter == "presets" or p.class == myClass then list[#list + 1] = p end
        end
    end
    return list
end

local function EntryLabel(e)
    if e.kind == "preset" then return PR:ClassColorCode(e.class) .. e.name .. "|r" end
    return e.name
end

-- Carga un perfil; si la configuración actual tiene cambios sin guardar, pregunta antes.
local function LoadProfile(entry)
    local name = PR:NameOf(entry)
    local function DoLoad()
        if PR:Load(entry) then
            prof.selected = { kind = entry.kind, id = entry.id }
            Changed()
            ns:Print(L["PROFILE_LOADED"]:format(name))
        end
    end
    if not PR:IsDirty() then DoLoad(); return end

    local active = PR:GetActive()
    local buttons = {}
    if active and active.kind == "user" then
        buttons[#buttons + 1] = { label = L["DLG_SAVE_ACTIVE"], fn = function() PR:Save(active.id); DoLoad() end }
    end
    buttons[#buttons + 1] = { label = L["DLG_SAVE_NEW"], fn = function()
        AskName(L["DLG_NEW_TITLE"], L["DLG_NEW_TEXT"], PR:FreeName(L["PROFILE_NEW_NAME"]),
            function(n) PR:Save(n); DoLoad() end)
    end }
    buttons[#buttons + 1] = { label = L["DLG_DONT_SAVE"], fn = DoLoad }
    buttons[#buttons + 1] = { label = L["DLG_CANCEL"] }

    local text
    if active then text = L["DLG_DIRTY_ACTIVE"]:format(PR:NameOf(active), name)
    else text = L["DLG_DIRTY_NONE"]:format(name) end
    ShowDialog({ title = L["DLG_LOAD_TITLE"], text = text, buttons = buttons })
end

local function BuildProfiles(parent, y)
    Text(parent, L["PROF_HDR"], 2, y, "GameFontNormal")
    local activeFS = Text(parent, "", 2, y - 18, "GameFontHighlightSmall", nil, nil, nil, 490)

    local filter = NewCycle(parent, L["PROF_FILTER"], 0, y - 38, 330, PROFILE_FILTERS, Named("PFILTER_"),
        function() return prof.filter end, function(v) prof.filter = v; prof.offset = 0 end)

    -- Lista con rueda del ratón y flechas
    local listY = y - 70
    local list = CreateFrame("Frame", nil, parent)
    list:SetWidth(330); list:SetHeight(PROFILE_ROWS * 23)
    list:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, listY)
    list:EnableMouseWheel(true)

    local rows = {}
    for i = 1, PROFILE_ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetWidth(308); r:SetHeight(21)
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * 23)
        r:SetBackdrop(FLAT)
        r:RegisterForClicks("LeftButtonUp")
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetWidth(8); r.dot:SetHeight(8)
        r.dot:SetPoint("LEFT", r, "LEFT", 7, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r, "LEFT", 22, 0)
        r.name:SetPoint("RIGHT", r, "RIGHT", -78, 0)
        r.name:SetJustifyH("LEFT")
        r.tag = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.tag:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r:SetScript("OnClick", function(self)
            if not self.entry then return end
            prof.selected = { kind = self.entry.kind, id = self.entry.id }
            ns:RefreshOptions()
        end)
        r:SetScript("OnDoubleClick", function(self) if self.entry then LoadProfile(self.entry) end end)
        r:SetScript("OnEnter", function(self)
            self.hover = true; if self.repaint then self.repaint() end
            if self.entry then Tip(self, self.entry.name, L["PROF_ROW_TIP"]) end
        end)
        r:SetScript("OnLeave", function(self)
            self.hover = false; if self.repaint then self.repaint() end
            GameTooltip:Hide()
        end)
        rows[i] = r
    end

    local function ArrowButton(dir, yy)
        local b = CreateFrame("Button", nil, list)
        b:SetWidth(20); b:SetHeight(20)
        b:SetPoint("TOPLEFT", list, "TOPLEFT", 310, yy)
        local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
        b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down")
        b:SetDisabledTexture(base .. "Disabled"); b:SetHighlightTexture(base .. "Highlight")
        return b
    end
    local up = ArrowButton("Up", 0)
    local down = ArrowButton("Down", -(PROFILE_ROWS * 23 - 22))
    local countFS = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    countFS:SetPoint("TOP", list, "TOPLEFT", 320, -(PROFILE_ROWS * 23) / 2 + 6)

    local function Scroll(delta)
        local total = #ProfileEntries()
        prof.offset = math.max(0, math.min(math.max(0, total - PROFILE_ROWS), prof.offset - delta))
        ns:RefreshOptions()
    end
    list:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    up:SetScript("OnClick", function() Scroll(1) end)
    down:SetScript("OnClick", function() Scroll(-1) end)

    -- Resumen del perfil seleccionado
    local sumY = listY - PROFILE_ROWS * 23 - 8
    local sumBox = CreateFrame("Frame", nil, parent)
    sumBox:SetWidth(496); sumBox:SetHeight(64)
    sumBox:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, sumY)
    sumBox:SetBackdrop(FLAT)
    Paint(sumBox, C.panel, C.line)
    local sumTitle = Text(sumBox, "", 8, -6, "GameFontNormalSmall", nil, nil, nil, 480)
    local sumBody = Text(sumBox, "", 8, -20, "GameFontHighlightSmall", 0.8, 0.8, 0.8, 480)
    sumBody:SetSpacing(1)
    Text(parent, L["PROF_HINT"], 2, sumY - 70, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 490)

    -- Botones de la derecha
    local BX, BW = 340, 156
    local function Sel() return prof.selected end
    local function SelUser() return prof.selected and prof.selected.kind == "user" and PR:Exists(prof.selected.id) end
    local buttons = {}
    local function Btn(i, label, tip, onclick, usable)
        local b = NewButton(parent, label, BX, listY - (i - 1) * 26, BW, 23, onclick)
        b.tipTitle, b.tipBody, b.usable = label, tip, usable
        buttons[#buttons + 1] = b
        return b
    end

    Btn(1, L["PROF_LOAD"], L["PROF_LOAD_TIP"], function()
        if Sel() and PR:SettingsOf(Sel()) then LoadProfile(Sel()) end
    end, function() return Sel() and PR:SettingsOf(Sel()) ~= nil end)

    Btn(2, L["PROF_SAVE"], L["PROF_SAVE_TIP"], function()
        if not SelUser() then return end
        local name = prof.selected.id
        ShowDialog({ title = L["PROF_SAVE"], text = L["DLG_SAVE_TEXT"]:format(name), buttons = {
            { label = L["DLG_SAVE"], fn = function()
                PR:SaveCurrent(name); Changed()
                ns:Print(L["PROFILE_SAVED"]:format(name))
            end },
            { label = L["DLG_CANCEL"] } } })
    end, SelUser)

    Btn(3, L["PROF_NEW"], L["PROF_NEW_TIP"], function()
        local active = PR:GetActive()
        local base = (active and active.kind == "user") and L["PROFILE_NEW_NAME"] or (active and PR:NameOf(active)) or L["PROFILE_NEW_NAME"]
        AskName(L["DLG_NEW_TITLE"], L["DLG_NEW_TEXT"], PR:FreeName(base), function(n)
            PR:SaveCurrent(n)
            prof.selected = { kind = "user", id = n }
            Changed()
            ns:Print(L["PROFILE_SAVED"]:format(n))
        end)
    end, function() return true end)

    Btn(4, L["PROF_RENAME"], L["PROF_RENAME_TIP"], function()
        if not SelUser() then return end
        local old = prof.selected.id
        AskName(L["PROF_RENAME"], L["DLG_RENAME_TEXT"]:format(old), old, function(n)
            local ok, final = PR:Rename(old, n)
            if ok then prof.selected = { kind = "user", id = final }; Changed() end
        end, old)
    end, SelUser)

    Btn(5, L["PROF_DELETE"], L["PROF_DELETE_TIP"], function()
        if not SelUser() then return end
        local name = prof.selected.id
        ShowDialog({ title = L["PROF_DELETE"], text = L["DLG_DELETE_TEXT"]:format(name), buttons = {
            { label = L["DLG_DELETE"], fn = function()
                PR:Delete(name); prof.selected = nil; Changed()
                ns:Print(L["PROFILE_DELETED"]:format(name))
            end },
            { label = L["DLG_CANCEL"] } } })
    end, SelUser)

    Btn(6, L["PROF_EXPORT"], L["PROF_EXPORT_TIP"], function()
        local settings, name
        if Sel() and PR:SettingsOf(Sel()) then
            settings, name = PR:SettingsOf(Sel()), PR:NameOf(Sel())
        else
            settings, name = ns.db, L["PROFILE_CURRENT"]
        end
        ShowDialog({ title = L["DLG_EXPORT_TITLE"]:format(name), text = L["DLG_EXPORT_TEXT"],
            box = PR:Export(settings, name), readOnly = true, buttons = { { label = L["DLG_CLOSE"] } } })
    end, function() return true end)

    Btn(7, L["PROF_IMPORT"], L["PROF_IMPORT_TIP"], function()
        ShowDialog({ title = L["PROF_IMPORT"], text = L["DLG_IMPORT_TEXT"], box = "", buttons = {
            { label = L["DLG_IMPORT_BTN"], fn = function(_, text)
                local settings, name = PR:Import(text)
                if not settings then
                    ShowDialog({ title = L["PROF_IMPORT"], text = "|cffff6060" .. L["DLG_IMPORT_FAIL"] .. "|r" })
                    return
                end
                local function Store(n)
                    PR:Save(n, settings)
                    prof.selected = { kind = "user", id = n }
                    prof.filter = (prof.filter == "presets") and "mine_class" or prof.filter
                    ns:Print(L["PROFILE_IMPORTED"]:format(n))
                end
                AskName(L["DLG_IMPORT_NAME"], L["DLG_IMPORT_NAME_TEXT"], PR:FreeName(name or L["PROFILE_IMPORTED_NAME"]),
                    function(n) Store(n); Changed() end, nil,
                    { label = L["DLG_SAVE_AND_LOAD"], fn = function(n)
                        Store(n)
                        LoadProfile({ kind = "user", id = n })
                        Changed()
                    end })
            end },
            { label = L["DLG_CANCEL"] } } })
    end, function() return true end)

    -- Repintado
    local holder = CreateFrame("Frame", nil, parent)
    holder.refresh = function()
        filter.refresh()
        -- Perfil activo
        local active = PR:GetActive()
        local dirty = PR:IsDirty()
        local txt = "|cffffd100" .. L["PROF_ACTIVE"] .. ":|r "
        if active then
            txt = txt .. (active.kind == "preset" and EntryLabel(PR:GetPreset(active.id)) or active.id)
            if dirty then txt = txt .. "  |cffff9040" .. L["PROF_DIRTY"] .. "|r" end
        else
            txt = txt .. "|cff999999" .. L["PROF_NONE"] .. "|r"
        end
        activeFS:SetText(txt)

        -- Si no hay nada seleccionado, se selecciona el activo
        if not prof.selected and active then prof.selected = { kind = active.kind, id = active.id } end
        if prof.selected and not PR:SettingsOf(prof.selected) then prof.selected = nil end

        local entries = ProfileEntries()
        local total = #entries
        prof.offset = math.max(0, math.min(math.max(0, total - PROFILE_ROWS), prof.offset))
        for i, r in ipairs(rows) do
            local e = entries[prof.offset + i]
            r.entry = e
            if e then
                r.name:SetText(EntryLabel(e))
                r.tag:SetText(e.kind == "preset" and L["PROF_TAG_PRESET"] or L["PROF_TAG_USER"])
                local isActive = SameEntry(e, active)
                if isActive then r.dot:SetTexture(0.35, 1, 0.55) else r.dot:SetTexture(0.3, 0.3, 0.34) end
                r.repaint = function()
                    local sel = SameEntry(e, prof.selected)
                    Paint(r, sel and C.on or (r.hover and C.panel or C.off), (sel or r.hover) and C.accent or C.line)
                end
                r.repaint()
                r:Show()
            else
                r:Hide()
            end
        end
        if total > PROFILE_ROWS then
            countFS:SetText((prof.offset + 1) .. "-" .. math.min(total, prof.offset + PROFILE_ROWS) .. "\n/" .. total)
            if prof.offset > 0 then up:Enable() else up:Disable() end
            if prof.offset + PROFILE_ROWS < total then down:Enable() else down:Disable() end
            up:Show(); down:Show()
        else
            countFS:SetText(total == 0 and L["PROF_EMPTY"] or "")
            up:Hide(); down:Hide()
        end

        -- Resumen
        local s = prof.selected and PR:SettingsOf(prof.selected)
        if s then
            sumTitle:SetText(EntryLabel(prof.selected.kind == "preset" and PR:GetPreset(prof.selected.id)
                or { kind = "user", name = prof.selected.id }))
            sumBody:SetText(PR:Summary(s))
        else
            sumTitle:SetText(L["PROF_NO_SELECTION"])
            sumBody:SetText("")
        end

        for _, b in ipairs(buttons) do b:SetUsable(b.usable() and true or false) end
    end
    widgets[#widgets + 1] = holder
end

------------------------------------------------------------------------
-- Ventana principal
------------------------------------------------------------------------
local function BuildWindow()
    win = CreateFrame("Frame", "UltimatePointerWindow", UIParent)
    win:SetWidth(520); win:SetHeight(660)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")                 -- por debajo del selector de color y de los diálogos
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    win:SetBackdrop(FLAT)
    Paint(win, C.bg, C.line)
    win:Hide()
    tinsert(UISpecialFrames, "UltimatePointerWindow")   -- se cierra con ESC

    -- Cabecera ---------------------------------------------------------
    Text(win, "UltimatePointer", 16, -12, "GameFontNormalLarge", C.accent[1], C.accent[2], C.accent[3])
    Text(win, "v" .. ns.version .. "  -  " .. L["UI_SUBTITLE"], 16, -34, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3])

    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetHeight(2)
    line:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -54)
    line:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -54)
    line:SetTexture(C.accent[1], C.accent[2], C.accent[3], 0.9)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, -2)

    -- Interruptor general
    local master = CreateFrame("Button", nil, win)
    master:SetWidth(120); master:SetHeight(26)
    master:SetPoint("TOPRIGHT", win, "TOPRIGHT", -40, -14)
    master:SetBackdrop(FLAT)
    local mfs = master:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mfs:SetPoint("CENTER")
    master:SetScript("OnClick", function() ns:SetEnabled(not ns.db.enabled, true) end)
    master.refresh = function()
        local on = ns.db.enabled
        Paint(master, on and C.on or { 0.45, 0.14, 0.14, 1 }, C.line)
        mfs:SetText(on and L["UI_ON"] or L["UI_OFF"])
    end
    widgets[#widgets + 1] = master

    -- Pestañas -----------------------------------------------------------
    local tabNames = { L["UI_TAB_GENERAL"], L["UI_TAB_RINGS"], L["UI_TAB_COLORS"], L["UI_TAB_EFFECTS"],
                       L["UI_TAB_PING"], L["UI_TAB_MINIMAP"] }
    local tabButtons, contents = {}, {}

    local anatomy = BuildAnatomyPanel(win)
    local function SelectTab(index)
        if index == 2 then anatomy:Show() else anatomy:Hide() end   -- guía solo en "Anillos"
        for i, content in ipairs(contents) do
            if i == index then content:Show() else content:Hide() end
            local sel = (i == index)
            Paint(tabButtons[i], sel and C.panel or C.off, sel and C.accent or C.line)
        end
        ns:RefreshOptions()
    end

    for i, name in ipairs(tabNames) do
        local tb = CreateFrame("Button", nil, win)
        tb:SetWidth(78); tb:SetHeight(26)
        tb:SetPoint("TOPLEFT", win, "TOPLEFT", 12 + (i - 1) * 83.6, -64)
        tb:SetBackdrop(FLAT)
        local fs = tb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText(name)
        tb:SetScript("OnClick", function() SelectTab(i) end)
        tabButtons[i] = tb

        local content = CreateFrame("Frame", nil, win)
        content:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -100)
        content:SetWidth(496); content:SetHeight(490)
        contents[i] = content
    end

    local COL2 = 252   -- x de la segunda columna
    local HALF = 244   -- ancho de un control en dos columnas

    -- Pestaña 1: General ----------------------------------------------------
    local g = contents[1]
    NewSlider(g, L["OPT_SCALE"], 0.5, 2.5, 0.05, "%.2f", 8, -18, 228,
        function() return ns.db.scale end, function(v) ns.db.scale = v end)
    NewSlider(g, L["OPT_ALPHA"], 0.1, 1, 0.05, "%.2f", COL2 + 8, -18, 228,
        function() return ns.db.alpha end, function(v) ns.db.alpha = v end)

    NewCycle(g, L["OPT_STRATA"], 0, -64, HALF, ns.STRATAS, Named("STRATA_"),
        function() return ns.db.strata end, function(v) ns.db.strata = v end, L["OPT_STRATA_TIP"])
    NewCycle(g, L["OPT_POSITION"], COL2, -64, HALF, ns.POSITION_MODES, Named("POS_"),
        function() return ns.db.position.mode end, function(v) ns.db.position.mode = v end)

    local fixedOK = function() return ns.db.position.mode ~= "cursor" end
    local sx = NewSlider(g, L["OPT_POS_X"], -1200, 1200, 5, "%d", 8, -116, 228,
        function() return ns.db.position.x end, function(v) ns.db.position.x = v end)
    local sy = NewSlider(g, L["OPT_POS_Y"], -800, 800, 5, "%d", COL2 + 8, -116, 228,
        function() return ns.db.position.y end, function(v) ns.db.position.y = v end)
    Dependent(sx, fixedOK); Dependent(sy, fixedOK)
    local center = NewButton(g, L["OPT_CENTER"], 0, -152, 120, 22, function()
        ns.db.position.x, ns.db.position.y = 0, 0
        Changed()
    end)
    center.refresh = function() center:SetAlpha(fixedOK() and 1 or 0.4) end
    widgets[#widgets + 1] = center

    NewToggle(g, L["OPT_COMBAT_ONLY"], 0, -190, 496, 28,
        function() return ns.db.combatOnly end, function(v) ns.db.combatOnly = v end)
    NewToggle(g, L["OPT_MOUSELOOK"], 0, -224, 496, 28,
        function() return ns.db.hideMouselook end, function(v) ns.db.hideMouselook = v end,
        L["OPT_MOUSELOOK"], L["OPT_MOUSELOOK_TIP"])

    Text(g, L["OPT_SHOW_IN"], 2, -266, "GameFontNormal")
    for i, act in ipairs(ns.ACTIVITIES) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        NewToggle(g, L["ACT_" .. act], col * 168, -286 - row * 36, 160, 30,
            function() return ns.db.visibility[act] end, function(v) ns.db.visibility[act] = v end)
    end

    -- v1.0.0.4: explicación de la capa de dibujo
    BuildStrataHelp(g, -362)

    -- Pestaña 2: Anillos ----------------------------------------------------
    local r = contents[2]
    local function SlotCycle(slot, x, y)
        NewCycle(r, L["OPT_SLOT_" .. slot], x, y, HALF, ns.RING_TYPES, Named("RING_"),
            function() return ns.db.rings[slot] end, function(v) ns.db.rings[slot] = v end)
    end
    SlotCycle("inner", 0, -4)
    SlotCycle("main", COL2, -4)
    SlotCycle("outer", 0, -36)
    NewCycle(r, L["OPT_RETICLE"], COL2, -36, HALF, ns.RETICLE_ORDER, Named("RET_"),
        function() return ns.db.reticle end, function(v) ns.db.reticle = v end)
    NewCycle(r, L["OPT_MAIN_TEX"], 0, -68, HALF, ns.RING_TEXTURE_ORDER, Named("TEX_"),
        function() return ns.db.mainTexture end, function(v) ns.db.mainTexture = v end)
    NewCycle(r, L["OPT_BAR_TEX"], COL2, -68, HALF, ns.RING_TEXTURE_ORDER, Named("TEX_"),
        function() return ns.db.barTexture end, function(v) ns.db.barTexture = v end, L["OPT_BAR_TEX_TIP"])
    NewCycle(r, L["OPT_GCD_FILL"], 0, -100, HALF, { "fill", "drain" }, Named("FILL_"),
        function() return ns.db.gcdFill end, function(v) ns.db.gcdFill = v end)
    NewCycle(r, L["OPT_CAST_FILL"], COL2, -100, HALF, { "fill", "drain" }, Named("FILL_"),
        function() return ns.db.castFill end, function(v) ns.db.castFill = v end)
    NewSlider(r, L["OPT_GCD_CLOCK"], 1, 12, 1, "%d", 8, -150, 228,
        function() return ns.db.gcdClock end, function(v) ns.db.gcdClock = v end)
    NewSlider(r, L["OPT_CAST_CLOCK"], 1, 12, 1, "%d", COL2 + 8, -150, 228,
        function() return ns.db.castClock end, function(v) ns.db.castClock = v end)
    NewSlider(r, L["OPT_RETICLE_SIZE"], 0.5, 3, 0.1, "%.1f", 8, -202, 228,
        function() return ns.db.reticleScale end, function(v) ns.db.reticleScale = v end)

    Text(r, L["OPT_CONTRAST_HDR"], 2, -246, "GameFontNormal")
    NewCycle(r, L["OPT_HC_OUTER_TEX"], 0, -266, HALF, ns.RING_TEXTURE_ORDER, Named("TEX_"),
        function() return ns.db.contrast.outerTexture end, function(v) ns.db.contrast.outerTexture = v end)
    NewCycle(r, L["OPT_HC_INNER_TEX"], COL2, -266, HALF, ns.RING_TEXTURE_ORDER, Named("TEX_"),
        function() return ns.db.contrast.innerTexture end, function(v) ns.db.contrast.innerTexture = v end)
    NewSlider(r, L["OPT_HC_OUTER"], -10, 10, 1, "%d", 8, -316, 228,
        function() return ns.db.contrast.outer end, function(v) ns.db.contrast.outer = v end)
    NewSlider(r, L["OPT_HC_INNER"], -10, 10, 1, "%d", COL2 + 8, -316, 228,
        function() return ns.db.contrast.inner end, function(v) ns.db.contrast.inner = v end)

    -- Recuadro explicativo: dónde empieza y termina la barra del GCD y del lanzamiento.
    BuildClockHelp(r, -354)

    -- Pestaña 3: Colores ----------------------------------------------------
    local c = contents[3]
    for i, target in ipairs(ns.COLOR_TARGETS) do
        local key, y = target.key, -4 - (i - 1) * 30
        Text(c, L["COL_" .. key], 4, y - 6, "GameFontHighlight")
        NewCycle(c, L["OPT_MODE"], 150, y, 280, target.modes, Named("MODE_"),
            function() return ns.db.colors[key].mode end, function(v) ns.db.colors[key].mode = v end)
        NewSwatch(c, 444, y, function() return ns.Pointer:GetColor(key) end,
            function(rr, gg, bb)
                local col = ns.db.colors[key]
                col.r, col.g, col.b, col.mode = rr, gg, bb, "custom"
            end, L["COL_" .. key], L["OPT_COLOR_TIP"])
    end
    local yc = -4 - #ns.COLOR_TARGETS * 30 - 6
    NewToggle(c, L["OPT_COMBAT_COLOR"], 0, yc, 430, 26,
        function() return ns.db.combatColor.enabled end, function(v) ns.db.combatColor.enabled = v end)
    NewSwatch(c, 444, yc, function() local cc = ns.db.combatColor; return cc.r, cc.g, cc.b end,
        function(rr, gg, bb) local cc = ns.db.combatColor; cc.r, cc.g, cc.b, cc.enabled = rr, gg, bb, true end,
        L["OPT_COMBAT_COLOR"])
    NewToggle(c, L["OPT_HEALTH_LOCK"], 0, yc - 32, 496, 26,
        function() return ns.db.healthLock end, function(v) ns.db.healthLock = v end,
        L["OPT_HEALTH_LOCK"], L["OPT_HEALTH_LOCK_TIP"])

    -- Pestaña 4: Efectos (estela y temas) ---------------------------------------
    local e = contents[4]
    Text(e, L["OPT_TRAIL_HDR"], 2, -2, "GameFontNormal")
    NewToggle(e, L["OPT_TRAIL"], 0, -20, 496, 28,
        function() return ns.db.trail.enabled end, function(v) ns.db.trail.enabled = v end)
    local trailOK = function() return ns.db.trail.enabled end
    local seasonOK = function() return ns.db.trail.enabled and ns.db.colors.trail.mode == "seasonal" end

    local tc = NewCycle(e, L["OPT_TRAIL_COLOR"], 0, -54, 456, ns.TRAIL_COLOR_MODES, Named("MODE_"),
        function() return ns.db.colors.trail.mode end, function(v) ns.db.colors.trail.mode = v end,
        L["OPT_TRAIL_COLOR_TIP"])
    local tsw = NewSwatch(e, 470, -54, function() return ns.Pointer:GetColor("trail") end,
        function(rr, gg, bb)
            local col = ns.db.colors.trail
            col.r, col.g, col.b, col.mode = rr, gg, bb, "custom"
        end, L["OPT_TRAIL_COLOR"], L["OPT_COLOR_TIP"])
    Dependent(tc, trailOK)
    local swRefresh = tsw.refresh
    tsw.refresh = function() swRefresh(); tsw:SetAlpha(trailOK() and 1 or 0.4) end

    local sp = NewCycle(e, L["OPT_SEASON_PARTICLES"], 0, -86, HALF, ns.PARTICLE_ORDER, Named("PART_"),
        function() return ns.db.season.particles end, function(v) ns.db.season.particles = v end, L["OPT_SEASON_TIP"])
    Dependent(sp, seasonOK)
    local t3 = NewSlider(e, L["OPT_TRAIL_DENSITY"], 0.001, 0.05, 0.001, "%.3f", COL2 + 8, -98, 228,
        function() return ns.db.trail.density end, function(v) ns.db.trail.density = v end)
    local t1 = NewSlider(e, L["OPT_TRAIL_DURATION"], 0.1, 2, 0.05, "%.2f", 8, -146, 228,
        function() return ns.db.trail.duration end, function(v) ns.db.trail.duration = v end)
    local t2 = NewSlider(e, L["OPT_TRAIL_SCALE"], 0.3, 3, 0.1, "%.1f", COL2 + 8, -146, 228,
        function() return ns.db.trail.scale end, function(v) ns.db.trail.scale = v end)
    Dependent(t1, trailOK); Dependent(t2, trailOK); Dependent(t3, trailOK)

    Text(e, L["OPT_THEMES_HDR"], 2, -190, "GameFontNormal")
    local gy = BuildThemeGrid(e, -210, seasonOK)
    Text(e, L["OPT_SEASON_TIP"], 2, gy - 6, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 490)

    -- Pestaña 5: Ping y mira -----------------------------------------------------
    -- v1.0.0.4: ping in (se cierra), ping out (se abre) y mira, con tamaño y milisegundos.
    local pg = contents[5]
    local function Section(y, title, desc, testLabel, testFn)
        Text(pg, title, 2, y, "GameFontNormal")
        Text(pg, desc, 2, y - 16, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 360)
        NewButton(pg, testLabel, 376, y + 2, 120, 22, testFn)
    end
    Section(-2, L["OPT_PING_IN_HDR"], L["OPT_PING_IN_DESC"], L["OPT_TEST_PING_IN"], function() ns.Pointer:PlayPing("in") end)
    NewSlider(pg, L["OPT_PING_SIZE_IN"], 60, 800, 10, "%d px", 8, -48, 228,
        function() return ns.db.pingIn.size end, function(v) ns.db.pingIn.size = v end)
    NewSlider(pg, L["OPT_PING_MS"], 100, 3000, 50, "%d ms", COL2 + 8, -48, 228,
        function() return ns.db.pingIn.duration end, function(v) ns.db.pingIn.duration = v end)

    Section(-84, L["OPT_PING_OUT_HDR"], L["OPT_PING_OUT_DESC"], L["OPT_TEST_PING_OUT"], function() ns.Pointer:PlayPing("out") end)
    NewSlider(pg, L["OPT_PING_SIZE_OUT"], 60, 800, 10, "%d px", 8, -130, 228,
        function() return ns.db.pingOut.size end, function(v) ns.db.pingOut.size = v end)
    NewSlider(pg, L["OPT_PING_MS"], 100, 3000, 50, "%d ms", COL2 + 8, -130, 228,
        function() return ns.db.pingOut.duration end, function(v) ns.db.pingOut.duration = v end)

    Section(-166, L["OPT_CROSS_HDR"], L["OPT_CROSS_DESC"], L["OPT_TEST_CROSS"], function() ns.Pointer:PlayCrosshair() end)
    NewSlider(pg, L["OPT_CROSS_SIZE"], 1, 10, 1, "%d px", 8, -212, 228,
        function() return ns.db.cross.size end, function(v) ns.db.cross.size = v end)
    NewSlider(pg, L["OPT_CROSS_MS"], 200, 5000, 100, "%d ms", COL2 + 8, -212, 228,
        function() return ns.db.cross.duration end, function(v) ns.db.cross.duration = v end)
    NewSlider(pg, L["OPT_CROSS_GAP"], 0, 150, 5, "%d px", 8, -258, 228,
        function() return ns.db.cross.gap end, function(v) ns.db.cross.gap = v end)

    Text(pg, L["OPT_KEYS_HDR"], 2, -300, "GameFontNormal")
    local function KeyCycle(key, x, y)
        NewCycle(pg, L["OPT_KEY_" .. key], x, y, HALF, ns.KEY_ACTIONS, Named("ACT_"),
            function() return ns.db.keys[key] end, function(v) ns.db.keys[key] = v end, L["OPT_KEYS_TIP"])
    end
    KeyCycle("shift", 0, -320)
    KeyCycle("ctrl", COL2, -320)
    KeyCycle("alt", 0, -352)
    NewCycle(pg, L["OPT_SHAKE"], COL2, -352, HALF, ns.SHAKE_ACTIONS, Named("ACT_"),
        function() return ns.db.shake end, function(v) ns.db.shake = v end, L["OPT_SHAKE_TIP"])
    local keysHelp = Text(pg, L["OPT_KEYS_HELP"], 2, -388, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 490)
    keysHelp:SetSpacing(2)

    -- Pestaña 6: Minimapa y perfiles ----------------------------------------------
    local m = contents[6]
    NewToggle(m, L["OPT_MINIMAP_SHOW"], 0, -4, 496, 26,
        function() return not ns.db.minimap.hide end, function(v) ns.db.minimap.hide = not v end,
        L["OPT_MINIMAP_SHOW"], L["OPT_MINIMAP_SHOW_TIP"])
    local moveToggle = NewToggle(m, L["OPT_MINIMAP_MOVE"], 0, -34, 496, 26,
        function() return not ns.db.minimap.locked end, function(v) ns.db.minimap.locked = not v end,
        L["OPT_MINIMAP_MOVE"], L["OPT_MINIMAP_MOVE_TIP"])
    Dependent(moveToggle, function() return not ns.db.minimap.hide end)
    local freeToggle = NewToggle(m, L["OPT_MINIMAP_FREE"], 0, -64, 496, 26,
        function() return ns.db.minimap.free end,
        function(v)
            local mm = ns.db.minimap
            if v and not (mm.x and mm.y) then SaveFreePosition() end   -- parte de donde está ahora
            mm.free = v
        end,
        L["OPT_MINIMAP_FREE"], L["OPT_MINIMAP_FREE_TIP"])
    Dependent(freeToggle, function() return not ns.db.minimap.hide and not ns.db.minimap.locked end)
    Text(m, L["OPT_MINIMAP_HINT"], 2, -96, "GameFontHighlightSmall", HINT[1], HINT[2], HINT[3], 490)

    local sep = m:CreateTexture(nil, "ARTWORK")
    sep:SetTexture(C.line[1], C.line[2], C.line[3], 1)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", m, "TOPLEFT", 0, -116)
    sep:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, -116)
    BuildProfiles(m, -124)

    -- Pie ------------------------------------------------------------------------------
    -- Izquierda: aviso + clase (en blanco) encima del botón de restablecer.
    -- Derecha: autor y Discord, con las etiquetas en dorado.
    local reset = NewButton(win, L["UI_RESET"], 12, 0, 160, 24, function()
        ShowDialog({ title = L["UI_RESET"], text = L["DLG_RESET_TEXT"], buttons = {
            { label = L["UI_RESET"], fn = function()
                ns:ResetDB()
                Changed()
                ns:Print(L["RESET_DONE"])
            end },
            { label = L["DLG_CANCEL"] } } })
    end)
    reset:ClearAllPoints()
    reset:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 12)

    footerFS = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerFS:SetPoint("BOTTOMLEFT", reset, "TOPLEFT", 2, 6)
    footerFS:SetTextColor(HINT[1], HINT[2], HINT[3])
    footerFS:SetText(L["UI_FOOTER"])
    classFS = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    classFS:SetPoint("LEFT", footerFS, "RIGHT", 4, 0)
    classFS:SetTextColor(1, 1, 1)

    local discordFS = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    discordFS:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -14, 14)
    discordFS:SetText("|cffffd100" .. L["UI_DISCORD"] .. ":|r " .. ns.DISCORD)
    local authorFS = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    authorFS:SetPoint("BOTTOMRIGHT", discordFS, "TOPRIGHT", 0, 6)
    authorFS:SetText("|cffffd100" .. L["UI_AUTHOR"] .. ":|r " .. ns.AUTHOR)

    win:SetScript("OnShow", function() ns:RefreshOptions() end)
    win:SetScript("OnHide", function() if dlg then dlg:Hide() end end)
    SelectTab(1)
end

------------------------------------------------------------------------
-- Panel de Opciones de Interfaz (acceso directo)
------------------------------------------------------------------------
local function BuildLauncher()
    local launcher = CreateFrame("Frame", "UltimatePointerOptions", UIParent)
    launcher.name = "UltimatePointer"

    local title = launcher:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -16)
    title:SetText("UltimatePointer")
    local desc = launcher:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -44)
    desc:SetText(L["UI_LAUNCHER_DESC"])

    -- v1.0.0.5: créditos
    local credits = launcher:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    credits:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -116)
    credits:SetWidth(560); credits:SetJustifyH("LEFT")
    credits:SetText(L["UI_CREDITS"]:format(ns.AUTHOR, ns.DISCORD))

    local btn = CreateFrame("Button", "UltimatePointerOptOpen", launcher, "UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT", launcher, "TOPLEFT", 16, -76)
    btn:SetWidth(240); btn:SetHeight(26)
    btn:SetText(L["UI_OPEN"])
    btn:SetScript("OnClick", function()
        if InterfaceOptionsFrame then InterfaceOptionsFrame:Hide() end
        if HideUIPanel and GameMenuFrame then HideUIPanel(GameMenuFrame) end
        ns:ShowWindow()
    end)

    launcher.refresh, launcher.okay, launcher.cancel, launcher.default = function() end, function() end, function() end, function() end
    InterfaceOptions_AddCategory(launcher)
end

------------------------------------------------------------------------
-- API pública
------------------------------------------------------------------------
function ns:RefreshOptions()
    if not ns.db then return end
    if win and win:IsShown() then
        for _, w in ipairs(widgets) do w.refresh() end
        local className = UnitClass("player")      -- nombre de la clase ya traducido (p. ej. "Chamán")
        classFS:SetText(className or "?")
    end
    RefreshMinimapButton()
end

function ns:ShowWindow()
    if win then win:Show(); win:Raise() end
end

function ns:ToggleWindow()
    if not win then return end
    if win:IsShown() then win:Hide() else win:Show(); win:Raise() end
end

function ns:BuildOptions()
    if win then return end
    ns:SafeCall("Ventana",     BuildWindow)
    ns:SafeCall("Minimapa",    BuildMinimapButton)
    ns:SafeCall("Opciones UI", BuildLauncher)
    ns:RefreshOptions()
end

------------------------------------------------------------------------
-- Comandos
------------------------------------------------------------------------
local commands = ns.commands

function commands.ui() ns:ToggleWindow() end
commands.config  = commands.ui
commands.options = commands.ui

-- /up minimap <on|off|reset>
function commands.minimap(args)
    local first = args:match("^(%S+)")
    if first and first:lower() == "reset" then
        local mm = ns.db.minimap
        mm.free, mm.x, mm.y, mm.angle = false, nil, nil, 215
        ns:RefreshOptions()
        ns:Print(L["MINIMAP_RESET"])
        return
    end
    local state = ns.ParseBool(first)
    if state == nil then state = ns.db.minimap.hide end   -- alterna
    ns.db.minimap.hide = not state
    ns:RefreshOptions()
    ns:Print(L["MINIMAP_SET"]:format(ns.YesNo(state)))
end
