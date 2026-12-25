-- NemUIChrome.lua
-- Addon-local visual chrome shared across NemAddonManagerUI, NemUISetupUI, and NemUISwap.
-- Delegates directly to NemFramework's ns.UI toolkit (PALETTE, ComputeAccentTiers,
-- ApplyBrushedGrain, ApplyMachinedPlate, ApplyRecessedWell, ApplyLightPipe, SetKitCell,
-- ApplyFont, CreateCheckbox) without duplicating or altering NemFramework.lua.

local _, ns = ...
local L = ns.L

local type = type
local tonumber = tonumber
local pcall = pcall
local rawget = rawget
local math_max = math.max
local math_min = math.min
local math_floor = math.floor
local tinsert = table.insert

local Chrome = {}
ns.Chrome = Chrome

local MEDIA_PREFIX = "Interface\\AddOns\\NemUISwap\\Media\\"

Chrome.TEX = {
    EMBLEM_FRAME     = MEDIA_PREFIX .. "emblem-frame",
    EMBLEM_ADDONS    = MEDIA_PREFIX .. "emblem-addons",
    EMBLEM_SETUP     = MEDIA_PREFIX .. "emblem-setup",
    KIT              = MEDIA_PREFIX .. "nem-kit",
    SHADOW           = MEDIA_PREFIX .. "nem-shadow",
    GRAIN            = MEDIA_PREFIX .. "nem-grain",
    PLATE            = MEDIA_PREFIX .. "nem-plate",
    WELL             = MEDIA_PREFIX .. "nem-well",
    GLOW             = MEDIA_PREFIX .. "nem-glow",
    SEAT             = MEDIA_PREFIX .. "nem-seat",
    MILLED           = MEDIA_PREFIX .. "nem-milled-seam",
    HEADER_HEX       = MEDIA_PREFIX .. "nem-header-hex",
    BAYGLOW          = MEDIA_PREFIX .. "nem-bayglow",
    WATERMARK_ADDONS = MEDIA_PREFIX .. "emblem-watermark-addons",
    WATERMARK_SETUP  = MEDIA_PREFIX .. "emblem-watermark-setup",
    HEX_DOT          = MEDIA_PREFIX .. "nem-hex-dot",
    HEALER_ICON      = MEDIA_PREFIX .. "healer-icon",
    LOGO_NEUTRAL     = MEDIA_PREFIX .. "logo",
}

Chrome.FLAT_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile     = false,
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

Chrome.MODAL_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
}

Chrome.CHECKBOX_BORDER_UNCHECKED = { 0.60, 0.72, 0.88, 0.16 }

-- Minimal fallback palette used only in minimal headless tests that omit NemFramework.lua.
-- At runtime NemFramework.lua loads first and Chrome.GetPalette() returns ns.UI.PALETTE directly.
local FALLBACK_PALETTE = {
    BG_WELL        = { 0.024, 0.035, 0.063, 1.00 },
    BG_CHROME      = { 0.063, 0.090, 0.141, 1.00 },
    BG_CANVAS      = { 0.043, 0.063, 0.102, 1.00 },
    BG_CANVAS_BOT  = { 0.035, 0.051, 0.086, 1.00 },
    BG_CARD        = { 0.078, 0.114, 0.180, 1.00 },
    BG_CARD_HEADER = { 0.102, 0.145, 0.231, 1.00 },
    BG_RAISED      = { 0.106, 0.141, 0.208, 1.00 },
    BG_RAISED_HOV  = { 0.137, 0.184, 0.267, 1.00 },
    BG_CTA         = { 0.115, 0.152, 0.220, 1.00 },
    BG_CTA_HOV     = { 0.145, 0.192, 0.275, 1.00 },
    BORDER_NEUTRAL = { 1.0,   1.0,   1.0,   0.08 },
    BORDER_CARD    = { 1.0,   1.0,   1.0,   0.07 },
    BORDER_INPUT   = { 0.60,  0.72,  0.88,  0.16 },
    HIGHLIGHT_TOP  = { 0.70,  0.82,  1.00,  0.20 },
    TEXT_LABEL     = { 1.0,   1.0,   1.0,   1.00 },
    TEXT_SECONDARY = { 0.58,  0.64,  0.72,  1.00 },
    TEXT_MUTED     = { 0.40,  0.45,  0.54,  1.00 },
    TEXT_SLASH     = { 0.54,  0.59,  0.69,  1.00 },
    TEXT_VERSION   = { 0.58,  0.65,  0.76,  1.00 },
    SCROLL_TRACK   = { 0.0,   0.0,   0.0,   0.34 },
    SCROLL_THUMB   = { 0.58,  0.64,  0.72,  0.40 },
    BG_ROOT        = { 0.043, 0.063, 0.102, 1.00 },
    BG_MAIN        = { 0.043, 0.063, 0.102, 1.00 },
    BG_ROW         = { 0.106, 0.141, 0.208, 1.00 },
    BG_ROW_ALT     = { 0.094, 0.125, 0.184, 1.00 },
    BG_INPUT       = { 0.024, 0.035, 0.063, 1.00 },
    BG_BTN         = { 0.106, 0.141, 0.208, 1.00 },
    BORDER_SUBTLE  = { 1.0,   1.0,   1.0,   0.08 },
}

local FALLBACK_KIT_CELLS = {
    ["chevron-down"]  = { 0, 0 },
    ["chevron-right"] = { 1, 0 },
    ["close-x"]       = { 2, 0 },
    ["check"]         = { 3, 0 },
    ["lock"]          = { 0, 2 },
    ["search"]        = { 1, 2 },
    ["radio-dot"]     = { 2, 2 },
}

Chrome.NUS_UI_FONT = "Interface\\AddOns\\NemUISwap\\Fonts\\Prototype.ttf"
Chrome.LOCALE_UI_FONTS = {
    ruRU = "Interface\\AddOns\\NemUISwap\\Fonts\\DejaVuSans.ttf",
    koKR = "Interface\\AddOns\\NemUISwap\\Fonts\\NanumGothic-Regular.ttf",
    zhCN = false,
    zhTW = false,
}

-- ============================================================
-- Palette, Theme & Color Tiers
-- ============================================================
local function IsSecret(v)
    return ns.IsSecretValue and ns.IsSecretValue(v) or false
end

local function Clamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
Chrome.Clamp = Clamp

local function GetPalette()
    return (ns.UI and ns.UI.PALETTE) or FALLBACK_PALETTE
end
Chrome.GetPalette = GetPalette

local function GetClassTheme()
    local class
    if type(UnitClass) == "function" then
        local ok, _, c = pcall(UnitClass, "player")
        if ok and type(c) == "string" and c ~= "" and not IsSecret(c) then
            class = c
        end
    end
    if class then
        if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
            local ok, col = pcall(C_ClassColor.GetClassColor, class)
            if ok and type(col) == "table"
                and type(col.r) == "number" and not IsSecret(col.r)
                and type(col.g) == "number" and not IsSecret(col.g)
                and type(col.b) == "number" and not IsSecret(col.b) then
                return col.r, col.g, col.b
            end
        end
        local rcc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
        if type(rcc) == "table"
            and type(rcc.r) == "number" and not IsSecret(rcc.r)
            and type(rcc.g) == "number" and not IsSecret(rcc.g)
            and type(rcc.b) == "number" and not IsSecret(rcc.b) then
            return rcc.r, rcc.g, rcc.b
        end
    end
    return 1, 1, 1
end
Chrome.GetClassTheme = GetClassTheme
ns.GetClassTheme = ns.GetClassTheme or GetClassTheme

local function ResolveClassTheme()
    if ns.GetClassTheme then return ns.GetClassTheme() end
    return GetClassTheme()
end

local function ComputeLightColor(r, g, b)
    if ns.UI and ns.UI.ComputeLightColor then
        return ns.UI.ComputeLightColor(r, g, b)
    end
    r = Clamp(tonumber(r) or 1, 0, 1)
    g = Clamp(tonumber(g) or 1, 0, 1)
    b = Clamp(tonumber(b) or 1, 0, 1)
    local Llum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    local k = Clamp(0.55 / math_max(Llum, 0.20), 0.60, 1.60)
    local lr, lg, lb = r, g, b
    if r > 0.90 and g > 0.85 and b < 0.55 then
        lr = 1.00
        lg = math_max(0.76, g * 0.86)
        lb = math_max(0.24, b * 0.65)
    end
    return lr, lg, lb, k, Llum
end
Chrome.ComputeLightColor = ComputeLightColor

local function ClassLuminance(r, g, b)
    if ns.UI and ns.UI.ClassLuminance then
        return ns.UI.ClassLuminance(r, g, b)
    end
    return math_max(0.12, 0.2126 * (r or 1) + 0.7152 * (g or 1) + 0.0722 * (b or 1))
end
Chrome.ClassLuminance = ClassLuminance

local function ComputeTiers(r, g, b)
    if r == nil then r, g, b = ResolveClassTheme() end
    if ns.UI and ns.UI.ComputeAccentTiers then
        return ns.UI.ComputeAccentTiers(r, g, b)
    end
    local lr, lg, lb, k, Llum = ComputeLightColor(r, g, b)
    local Y = ClassLuminance(r, g, b)
    local ySafe = math_max(Llum, 0.22)
    local strokeAlpha = Clamp(0.36 / ySafe, 0.38, 0.82)
    local fillAlpha   = Clamp(0.12 / ySafe, 0.11, 0.28)
    local glowAlpha   = Clamp(0.11 / ySafe, 0.09, 0.22)
    local tr, tg, tb = r, g, b
    local isPriestWhite = (r >= 0.99 and g >= 0.99 and b >= 0.99)
    if Llum < 0.45 then
        local lift = math_min(0.42, (0.50 - Llum) / 0.55)
        tr = r + (1 - r) * lift
        tg = g + (1 - g) * lift
        tb = b + (1 - b) * lift
    elseif Llum > 0.85 and not isPriestWhite then
        tr, tg, tb = r * 0.88, g * 0.88, b * 0.88
    end
    local ar = 0.65 * 0.62 + 0.35 * lr
    local ag = 0.65 * 0.72 + 0.35 * lg
    local ab = 0.65 * 0.88 + 0.35 * lb
    return {
        r = r, g = g, b = b,
        lr = lr, lg = lg, lb = lb,
        ar = ar, ag = ag, ab = ab,
        k = k, L = Llum, Y = Y,
        strokeAlpha   = strokeAlpha,
        fillAlpha     = fillAlpha,
        glowAlpha     = glowAlpha,
        topLineAlpha  = Clamp(0.55 * k, 0.48, 0.92),
        traceAlpha    = Clamp(0.85 * k, 0.55, 1.00),
        pipeIdleA     = Clamp(0.28 * k, 0.18, 0.42),
        pipeHoverA    = Clamp(0.42 * k, 0.26, 0.56),
        navGlowA      = Clamp(0.18 * k, 0.12, 0.26),
        bayGlowA      = Clamp(0.036 / Y, 0.068, 0.145),
        watermarkRimA = Clamp(0.062 / Y, 0.09, 0.24),
        headerHexV37A = Clamp(0.065 / Y, 0.11, 0.28),
        footerGlowA   = Clamp(0.038 / Y, 0.055, 0.12),
        cardBleedA    = Clamp(0.045 / Y, 0.065, 0.13),
        headerHexA    = Clamp(0.062 * k, 0.042, 0.082),
        accentText    = { tr, tg, tb, 1 },
        accentLine    = { lr, lg, lb, strokeAlpha },
        accentFill    = { lr, lg, lb, fillAlpha },
        accentGlow    = { lr, lg, lb, glowAlpha },
    }
end
Chrome.ComputeTiers = ComputeTiers

-- ============================================================
-- Fonts
-- ============================================================
local function LocaleUIFont()
    local loc = (L and L.GetLocale and L:GetLocale()) or (GetLocale and GetLocale()) or "enUS"
    local font = Chrome.LOCALE_UI_FONTS[loc]
    if font == false then return nil end
    return font or Chrome.NUS_UI_FONT
end
Chrome.LocaleUIFont = LocaleUIFont

local function ApplyFont(fs, path, size, flags)
    if not fs then return fs end
    local apply = ns.UI and ns.UI.ApplyFont
    if apply then
        return apply(fs, path, size, flags)
    elseif fs.SetFont then
        fs:SetFont(path, size, flags)
    end
    return fs
end
Chrome.ApplyFont = ApplyFont

local function Reface(fs, size, flags)
    if not fs or not fs.GetFont or not fs.SetFont then return fs end
    local path = LocaleUIFont()
    if path then
        local _, curSize, curFlags = fs:GetFont()
        ApplyFont(fs, path, size or curSize or 12, flags ~= nil and flags or (curFlags or ""))
    end
    return fs
end
Chrome.Reface = Reface

-- ============================================================
-- Texture, Backdrop & Surface Delegation (to ns.UI)
-- ============================================================
local function SetGradientSafe(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if not tex then return end
    if tex.SetColorTexture then tex:SetColorTexture(1, 1, 1, 1) end
    if tex.SetGradient and CreateColor then
        tex:SetGradient(orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif tex.SetColorTexture then
        tex:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end
Chrome.SetGradientSafe = SetGradientSafe

local function DisablePixelSnap(tex)
    if not tex then return end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end
Chrome.DisablePixelSnap = DisablePixelSnap

local function SetAdditiveSafe(tex)
    if tex and tex.SetBlendMode then tex:SetBlendMode("ADD") end
end
Chrome.SetAdditiveSafe = SetAdditiveSafe

local function ApplySlice9(tex, margin)
    if not tex then return end
    margin = margin or 14
    if tex.SetTextureSliceMargins then tex:SetTextureSliceMargins(margin, margin, margin, margin) end
    if tex.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
        tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
end
Chrome.ApplySlice9 = ApplySlice9

local function SetKitCell(tex, cellName)
    if not tex then return tex end
    if ns.UI and ns.UI.SetKitCell then
        return ns.UI.SetKitCell(tex, cellName)
    end
    local cell = FALLBACK_KIT_CELLS[cellName] or FALLBACK_KIT_CELLS["chevron-down"]
    local pad = 0.002
    if tex.SetTexCoord then
        tex:SetTexCoord(cell[1] * 0.25 + pad, (cell[1] + 1) * 0.25 - pad,
            cell[2] * 0.25 + pad, (cell[2] + 1) * 0.25 - pad)
    end
    return tex
end
Chrome.SetKitCell = SetKitCell

local function MakeKitIcon(parent, cellName, size, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    if size then tex:SetSize(size, size) end
    if tex.SetTexture then tex:SetTexture(Chrome.TEX.KIT) end
    DisablePixelSnap(tex)
    SetKitCell(tex, cellName)
    tex.SetCell = function(s, nextCell) return SetKitCell(s, nextCell) end
    return tex
end
Chrome.MakeKitIcon = MakeKitIcon

local function ApplyBrushedGrain(frame, alpha, subLevel, uPhase)
    if ns.UI and ns.UI.ApplyBrushedGrain then
        return ns.UI.ApplyBrushedGrain(frame, alpha, subLevel, uPhase)
    end
    if not frame or not frame.CreateTexture then return nil end
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, subLevel or 1)
    grain:SetAllPoints(true)
    if grain.SetTexture then grain:SetTexture(Chrome.TEX.GRAIN, "REPEAT", "REPEAT") end
    if uPhase and uPhase ~= 0 then
        local function SyncGrainUV()
            if not grain.SetTexCoord then return end
            local fw = frame.GetWidth and frame:GetWidth()
            local fh = frame.GetHeight and frame:GetHeight()
            local uSpan = (type(fw) == "number" and fw > 1) and (fw / 512) or 1.60
            local vSpan = (type(fh) == "number" and fh > 1) and (fh / 128) or 0.35
            grain:SetTexCoord(uPhase, uPhase + uSpan, 0, vSpan)
        end
        SyncGrainUV()
        if frame.HookScript then frame:HookScript("OnSizeChanged", SyncGrainUV) end
        grain._uPhase = uPhase
    else
        if grain.SetHorizTile then grain:SetHorizTile(true) end
        if grain.SetVertTile then grain:SetVertTile(true) end
    end
    if grain.SetVertexColor then grain:SetVertexColor(0.80, 0.87, 0.96, alpha or 0.055) end
    DisablePixelSnap(grain)
    frame._grainTex = grain
    return grain
end
Chrome.ApplyBrushedGrain = ApplyBrushedGrain

local function ApplyMachinedPlate(frame, fillColor, opts)
    if ns.UI and ns.UI.ApplyMachinedPlate then
        return ns.UI.ApplyMachinedPlate(frame, fillColor, opts)
    end
    if not frame or not frame.CreateTexture then return nil, nil end
    local PAL = GetPalette()
    local bg = fillColor or PAL.BG_CARD
    local fill = rawget(frame, "_plateFill")
    if not fill then
        fill = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
        fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        frame._plateFill = fill
    end
    fill:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
    local plate = rawget(frame, "_plateTex")
    if not plate then
        plate = frame:CreateTexture(nil, "BORDER", nil, 2)
        plate:SetAllPoints(true)
        if plate.SetTexture then plate:SetTexture(Chrome.TEX.PLATE) end
        ApplySlice9(plate, 14)
        DisablePixelSnap(plate)
        frame._plateTex = plate
    end
    if plate.SetVertexColor then plate:SetVertexColor(1, 1, 1, 1) end
    return fill, plate
end
Chrome.ApplyMachinedPlate = ApplyMachinedPlate

local function ApplyRecessedWell(frame, opts)
    if ns.UI and ns.UI.ApplyRecessedWell then
        return ns.UI.ApplyRecessedWell(frame, opts)
    end
    if not frame or not frame.CreateTexture then return nil, nil end
    local PAL = GetPalette()
    local bg = (opts and opts.fillColor) or PAL.BG_WELL
    local fill = rawget(frame, "_wellFill")
    if not fill then
        fill = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
        fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        frame._wellFill = fill
    end
    fill:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
    local well = rawget(frame, "_wellTex")
    if not well then
        well = frame:CreateTexture(nil, "BORDER", nil, 2)
        well:SetAllPoints(true)
        if well.SetTexture then well:SetTexture(Chrome.TEX.WELL) end
        ApplySlice9(well, 14)
        DisablePixelSnap(well)
        frame._wellTex = well
    end
    if well.SetVertexColor then well:SetVertexColor(1, 1, 1, 1) end
    return fill, well
end
Chrome.ApplyRecessedWell = ApplyRecessedWell

local function ApplyLightPipe(frame, opts)
    if ns.UI and ns.UI.ApplyLightPipe then
        return ns.UI.ApplyLightPipe(frame, opts)
    end
    if not frame or not frame.CreateTexture then return nil end
    opts = opts or {}
    local pipe = rawget(frame, "_lightPipe")
    if not pipe then
        local core = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        core:SetHeight(opts.coreHeight or 2)
        core:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        core:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        local glow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetHeight(opts.glowHeight or 16)
        glow:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        glow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        if glow.SetTexture then glow:SetTexture(Chrome.TEX.GLOW) end
        SetAdditiveSafe(glow)
        DisablePixelSnap(glow)
        pipe = { core = core, glow = glow }
        frame._lightPipe = pipe
    end
    function pipe:Paint(r, g, b, state)
        local t = ComputeTiers(r, g, b)
        if state == "hidden" then
            self.core:Hide(); self.glow:Hide()
        elseif state == "disabled" then
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 0.18); self.core:Show(); self.glow:Hide()
        elseif state == "hover" then
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 1.0); self.core:Show()
            if self.glow.SetVertexColor then self.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeHoverA) end
            self.glow:Show()
        else
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 0.95); self.core:Show()
            if self.glow.SetVertexColor then self.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeIdleA) end
            self.glow:Show()
        end
    end
    return pipe
end
Chrome.ApplyLightPipe = ApplyLightPipe

local function AttachDropShadow(frame, outset)
    if not frame or not frame.CreateTexture then return nil end
    outset = outset or 18
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
    shadow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    if shadow.SetTexture then shadow:SetTexture(Chrome.TEX.SHADOW) end
    ApplySlice9(shadow, 20)
    return shadow
end
Chrome.AttachDropShadow = AttachDropShadow

local function ApplyBackdrop(frame, bg, br, bgc, bb, ba)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(Chrome.FLAT_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if br then frame:SetBackdropBorderColor(br, bgc, bb, ba or 1) end
end
Chrome.ApplyBackdrop = ApplyBackdrop

local function StyleBox(frame, r, g, b, a, borderAlpha)
    local PAL = GetPalette()
    ApplyBackdrop(frame,
        { r or PAL.BG_CARD[1], g or PAL.BG_CARD[2], b or PAL.BG_CARD[3], a or PAL.BG_CARD[4] },
        1, 1, 1, borderAlpha or PAL.BORDER_CARD[4])
end
Chrome.StyleBox = StyleBox

-- ============================================================
-- Shared Controls: Flat Button, Checkbox, Scrollbar, Copied Badge, Modal Shell
-- ============================================================
function Chrome.CreateFlatButton(parent, width, height, text, fontSize, fontFlags, variant, opts)
    opts = opts or {}
    local PAL = GetPalette()
    local btnVariant = variant or "default"
    local bw, bh = width or 120, height or 26
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(bw, bh)
    ApplyBackdrop(btn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local plateFill, plateTex = ApplyMachinedPlate(btn, PAL.BG_RAISED)

    local pipe = ApplyLightPipe(btn, {
        coreHeight = 2,
        glowHeight = math_max(12, math_floor(bh * 0.62)),
    })

    local topWash = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    topWash:SetHeight(math_max(12, math_floor(bh * 0.55)))
    topWash:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    topWash:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    SetAdditiveSafe(topWash)
    topWash:Hide()
    btn.topWash = topWash

    local topSpec = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    topSpec:SetHeight(1)
    topSpec:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    topSpec:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    topSpec:SetColorTexture(1, 1, 1, 0.07)
    SetAdditiveSafe(topSpec)
    topSpec:Hide()
    btn.topSpecular = topSpec

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    btn.hl = hl

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    Reface(fs, fontSize or 11.5, fontFlags or "")
    if btn.SetFontString then btn:SetFontString(fs) end
    btn.label = fs

    local lockIcon = nil
    if opts.withLockIcon then
        lockIcon = MakeKitIcon(btn, "lock", 11, "OVERLAY")
        lockIcon:SetPoint("RIGHT", fs, "LEFT", -6, 0)
        lockIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.90)
        lockIcon:Hide()
        btn.lockIcon = lockIcon
    end

    local hovered = false
    local isActive = false
    local function Paint()
        local r, g, b = ResolveClassTheme()
        local t = ComputeTiers(r, g, b)
        local enabled = (not btn.IsEnabled) or btn:IsEnabled()
        if not enabled then
            if plateFill then plateFill:SetColorTexture(0.06, 0.08, 0.12, 0.85); plateFill:Show() end
            if plateTex then plateTex:Show() end
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.05) end
            if pipe then pipe:Paint(r, g, b, (btnVariant == "primary" or isActive) and "disabled" or "hidden") end
            topWash:Hide()
            topSpec:Hide()
            if hl.SetColorTexture then hl:SetColorTexture(0, 0, 0, 0) end
            fs:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            if lockIcon then
                if btn.showLockWhenDisabled then
                    lockIcon:Show()
                    fs:ClearAllPoints()
                    fs:SetPoint("CENTER", btn, "CENTER", 8, 0)
                else
                    lockIcon:Hide()
                    fs:ClearAllPoints()
                    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
                end
            end
            return
        end
        if lockIcon then
            lockIcon:Hide()
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        end
        if btnVariant == "primary" or isActive then
            local ctaBg = hovered and (PAL.BG_CTA_HOV or { 0.145, 0.192, 0.275, 1.00 })
                or (PAL.BG_CTA or { 0.115, 0.152, 0.220, 0.98 })
            if plateFill then plateFill:SetColorTexture(ctaBg[1], ctaBg[2], ctaBg[3], ctaBg[4] or 0.98); plateFill:Show() end
            if plateTex then plateTex:Show() end
            if btn.SetBackdropBorderColor then
                if hovered or isActive then
                    btn:SetBackdropBorderColor(t.lr, t.lg, t.lb, Clamp(0.32 * t.k, 0.22, 0.48))
                else
                    btn:SetBackdropBorderColor(1, 1, 1, 0.12)
                end
            end
            if pipe then pipe:Paint(r, g, b, hovered and "hover" or "idle") end
            SetGradientSafe(topWash, "VERTICAL", t.r, t.g, t.b, 0, t.r, t.g, t.b, hovered and 0.14 or 0.10)
            SetAdditiveSafe(topWash)
            topWash:Show()
            topSpec:Show()
            hl:SetColorTexture(1, 1, 1, 0.05)
            fs:SetTextColor(1, 1, 1, 1)
        elseif btnVariant == "danger" then
            if pipe then pipe:Paint(r, g, b, "hidden") end
            topWash:Hide()
            topSpec:Hide()
            if hovered then
                if plateFill then plateFill:SetColorTexture(0.78, 0.18, 0.18, 0.28); plateFill:Show() end
                if plateTex then plateTex:Hide() end
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0.94, 0.27, 0.27, 0.60) end
                fs:SetTextColor(1.0, 0.86, 0.86, 1)
            else
                if plateFill then plateFill:Hide() end
                if plateTex then plateTex:Hide() end
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.08) end
                fs:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            end
            hl:SetColorTexture(0, 0, 0, 0)
        else
            if pipe then pipe:Paint(r, g, b, "hidden") end
            topWash:Hide()
            topSpec:Hide()
            if plateFill then plateFill:Show() end
            if plateTex then plateTex:Show() end
            if hovered then
                if plateFill then
                    plateFill:SetColorTexture(PAL.BG_RAISED_HOV[1], PAL.BG_RAISED_HOV[2],
                        PAL.BG_RAISED_HOV[3], PAL.BG_RAISED_HOV[4])
                end
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.18) end
            else
                if plateFill then
                    plateFill:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2],
                        PAL.BG_RAISED[3], PAL.BG_RAISED[4])
                end
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 0) end
            end
            hl:SetColorTexture(1, 1, 1, 0.04)
            fs:SetTextColor(1, 1, 1, 1)
        end
    end

    if text ~= nil then btn:SetText(text) end
    Paint()
    btn:SetScript("OnEnter", function() hovered = true; Paint() end)
    btn:SetScript("OnLeave", function() hovered = false; Paint() end)
    btn:SetScript("OnEnable", Paint)
    btn:SetScript("OnDisable", Paint)
    btn.SetVariant = function(_, v) btnVariant = v or "default"; Paint() end
    btn.SetActive = function(_, active) isActive = active and true or false; btn.isActive = isActive; Paint() end
    btn.IsActive = function() return isActive end
    btn.Repaint = Paint
    return btn
end

function Chrome.MakeCardButton(parent, width, height, text, isPrimary, onClick)
    local PAL = GetPalette()
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    local cr, cg, cb = ResolveClassTheme()
    local tiers = ComputeTiers(cr, cg, cb)
    local lr, lg, lb = tiers.lr or cr, tiers.lg or cg, tiers.lb or cb
    local idleBg = isPrimary and (PAL.BG_CTA or { 0.115, 0.152, 0.220, 0.98 })
        or (PAL.BG_RAISED or { 0.106, 0.141, 0.208, 0.98 })
    local hoverBg = isPrimary and (PAL.BG_CTA_HOV or { 0.145, 0.192, 0.275, 1.00 })
        or (PAL.BG_RAISED_HOV or { 0.137, 0.184, 0.267, 1.00 })

    local plateFill, pipe
    if btn.SetBackdrop then
        btn:SetBackdrop(Chrome.MODAL_BACKDROP)
        if ns.UI and ns.UI.ApplyMachinedPlate then
            btn:SetBackdropColor(0, 0, 0, 0)
            btn:SetBackdropBorderColor(1, 1, 1, isPrimary and 0.12 or 0.08)
            plateFill = ns.UI.ApplyMachinedPlate(btn, idleBg)
        else
            btn:SetBackdropColor(idleBg[1], idleBg[2], idleBg[3], idleBg[4] or 0.98)
            btn:SetBackdropBorderColor(1, 1, 1, isPrimary and 0.14 or 0.10)
        end
    end
    if isPrimary and ns.UI and ns.UI.ApplyLightPipe then
        pipe = ns.UI.ApplyLightPipe(btn, { coreHeight = 2, glowHeight = math_max(12, math_floor(height * 0.62)) })
        if pipe then pipe:Paint(cr, cg, cb, "idle") end
    end
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    fs:SetTextColor(1, 1, 1, 1)
    local font = LocaleUIFont()
    if font and fs.SetFont then ApplyFont(fs, font, 11, "") end
    btn.label = fs
    btn:SetScript("OnEnter", function(self)
        if self.IsEnabled and not self:IsEnabled() then return end
        if plateFill and plateFill.SetColorTexture then
            plateFill:SetColorTexture(hoverBg[1], hoverBg[2], hoverBg[3], hoverBg[4] or 1)
        elseif self.SetBackdropColor then
            self:SetBackdropColor(hoverBg[1], hoverBg[2], hoverBg[3], hoverBg[4] or 1)
        end
        if self.SetBackdropBorderColor then
            if isPrimary then
                self:SetBackdropBorderColor(lr, lg, lb, math_max(0.22, math_min(0.48, 0.32 * (tiers.k or 1))))
            else
                self:SetBackdropBorderColor(1, 1, 1, 0.20)
            end
        end
        if pipe then pipe:Paint(cr, cg, cb, "hover") end
    end)
    btn:SetScript("OnLeave", function(self)
        if plateFill and plateFill.SetColorTexture then
            plateFill:SetColorTexture(idleBg[1], idleBg[2], idleBg[3], idleBg[4] or 0.98)
        elseif self.SetBackdropColor then
            self:SetBackdropColor(idleBg[1], idleBg[2], idleBg[3], idleBg[4] or 0.98)
        end
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(1, 1, 1, isPrimary and 0.12 or 0.08)
        end
        if pipe then
            local enabled = (not self.IsEnabled) or self:IsEnabled()
            pipe:Paint(cr, cg, cb, enabled and "idle" or "disabled")
        end
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

function Chrome.MakeFlatCheckBox(parent, size, opts)
    opts = opts or {}
    local PAL = GetPalette()
    size = size or 16
    if ns.UI and ns.UI.CreateCheckbox then
        local cb = ns.UI.CreateCheckbox(parent, {
            size   = size,
            width  = size,
            height = size,
            theme  = ResolveClassTheme,
        })
        cb.isSuiteCheckbox = true
        if opts.lockOverlay then
            local function PaintLockOverlay()
                local enabled = (not cb.IsEnabled) or cb:IsEnabled()
                if not enabled and cb.isLocked then
                    if cb.checkFill then cb.checkFill:Hide() end
                    if cb.checkTick then
                        SetKitCell(cb.checkTick, "lock")
                        cb.checkTick:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 0.85)
                        cb.checkTick:Show()
                    end
                    if cb.well and cb.well.SetBackdropBorderColor then
                        cb.well:SetBackdropBorderColor(1, 1, 1, 0.14)
                    end
                else
                    if cb.checkTick then
                        SetKitCell(cb.checkTick, "check")
                        cb.checkTick:SetVertexColor(1, 1, 1, 1)
                    end
                    if cb.PaintTheme then cb:PaintTheme() end
                end
            end
            local origSetChecked = cb.SetChecked
            cb.SetChecked = function(s, v)
                if origSetChecked then origSetChecked(s, v and true or false) end
                PaintLockOverlay()
            end
            local origSetEnabled = cb.SetEnabled
            cb.SetEnabled = function(s, v)
                if origSetEnabled then origSetEnabled(s, v and true or false) end
                PaintLockOverlay()
            end
            cb.Repaint = PaintLockOverlay
            PaintLockOverlay()
        else
            local origSetChecked = cb.SetChecked
            cb.SetChecked = function(s, v)
                if origSetChecked then origSetChecked(s, v and true or false) end
                if s.PaintTheme then s:PaintTheme() end
            end
            local origSetEnabled = cb.SetEnabled
            cb.SetEnabled = function(s, v)
                local en = v and true or false
                if origSetEnabled then origSetEnabled(s, en) end
                if opts.dimDisabled and s.SetAlpha then s:SetAlpha(en and 1 or 0.45) end
                if s.PaintTheme then s:PaintTheme() end
            end
            cb.Repaint = function()
                if cb.PaintTheme then cb:PaintTheme() end
            end
        end
        return cb
    end

    local borderUnchecked = opts.borderUnchecked or PAL.BORDER_INPUT or Chrome.CHECKBOX_BORDER_UNCHECKED
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(size, size)
    ApplyBackdrop(cb, { 0, 0, 0, 0 }, borderUnchecked[1], borderUnchecked[2],
        borderUnchecked[3], borderUnchecked[4])
    ApplyRecessedWell(cb, opts.wellOpts)

    local glow = cb:CreateTexture(nil, "ARTWORK", nil, 0)
    glow:SetPoint("TOPLEFT", cb, "TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", -1, 1)
    SetAdditiveSafe(glow)
    glow:Hide()
    cb.checkFill = glow

    local glyph = MakeKitIcon(cb, "check", math_max(9, size - 5), "OVERLAY")
    glyph:SetPoint("CENTER", cb, "CENTER", 0, 0)
    glyph:Hide()
    cb.checkTick = glyph

    local hovered = false
    local function Paint()
        local t = ComputeTiers()
        local checked = cb:GetChecked() and true or false
        local enabled = (not cb.IsEnabled) or cb:IsEnabled()
        if not enabled then
            glow:Hide()
            if cb.SetBackdropBorderColor then
                cb:SetBackdropBorderColor(1, 1, 1, opts.lockOverlay and 0.14 or 0.06)
            end
            if opts.lockOverlay and cb.isLocked then
                glyph:SetCell("lock")
                glyph:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 0.85)
                glyph:Show()
            else
                glyph:SetCell("check")
                glyph:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3],
                    opts.lockOverlay and 0.75 or 0.65)
                glyph:SetShown(checked)
            end
            return
        end
        glyph:SetCell("check")
        if checked then
            if cb.SetBackdropBorderColor then cb:SetBackdropBorderColor(t.lr, t.lg, t.lb, 0.85) end
            glow:SetColorTexture(t.r, t.g, t.b, Clamp(0.18 / (t.Y or 0.5), 0.24, 0.44))
            glow:Show()
            glyph:SetVertexColor(1, 1, 1, 1)
            glyph:Show()
        else
            glow:Hide()
            if cb.SetBackdropBorderColor then
                if hovered then
                    cb:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha)
                else
                    cb:SetBackdropBorderColor(borderUnchecked[1], borderUnchecked[2],
                        borderUnchecked[3], borderUnchecked[4])
                end
            end
            glyph:Hide()
        end
    end

    local origSetChecked = cb.SetChecked
    cb.SetChecked = function(s, v)
        if origSetChecked then origSetChecked(s, v and true or false) end
        Paint()
    end
    local origSetEnabled = cb.SetEnabled
    cb.SetEnabled = function(s, v)
        if origSetEnabled then origSetEnabled(s, v and true or false) end
        Paint()
    end
    cb:SetScript("OnEnter", function() hovered = true; Paint() end)
    cb:SetScript("OnLeave", function() hovered = false; Paint() end)
    cb:HookScript("OnClick", Paint)
    cb.Repaint = Paint
    Paint()
    return cb
end

function Chrome.CreateFlatScrollBar(name, parent)
    local PAL = GetPalette()
    local sb = CreateFrame("Slider", name, parent)
    if sb.SetOrientation then sb:SetOrientation("VERTICAL") end
    sb:SetWidth(6)
    sb:SetMinMaxValues(0, 0)
    sb:SetValueStep(1)
    if sb.SetObeyStepOnDrag then sb:SetObeyStepOnDrag(true) end
    sb:SetValue(0)

    local rail = sb:CreateTexture(nil, "BACKGROUND")
    rail:SetPoint("TOPLEFT", sb, "TOPLEFT", 1, 0)
    rail:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -1, 0)
    rail:SetColorTexture(PAL.SCROLL_TRACK[1], PAL.SCROLL_TRACK[2], PAL.SCROLL_TRACK[3], PAL.SCROLL_TRACK[4])
    sb.rail = rail

    local thumb = sb:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(4, 36)
    thumb:SetColorTexture(PAL.SCROLL_THUMB[1], PAL.SCROLL_THUMB[2], PAL.SCROLL_THUMB[3], PAL.SCROLL_THUMB[4])
    if sb.SetThumbTexture then sb:SetThumbTexture(thumb) end
    sb.thumb = thumb

    local function PaintThumb(active)
        if active then
            local t = ComputeTiers()
            thumb:SetColorTexture(t.r, t.g, t.b, t.strokeAlpha)
        else
            thumb:SetColorTexture(PAL.SCROLL_THUMB[1], PAL.SCROLL_THUMB[2], PAL.SCROLL_THUMB[3], PAL.SCROLL_THUMB[4])
        end
    end
    sb:SetScript("OnEnter", function() PaintThumb(true) end)
    sb:SetScript("OnLeave", function() PaintThumb(false) end)
    return sb
end

function Chrome.AttachCopiedFeedback(box, editBox, opts)
    opts = opts or {}
    local copied = box.copiedFS
    local ag = box._copiedAnim
    if not copied then
        local pt = opts.point or "BOTTOMLEFT"
        local ox = opts.x ~= nil and opts.x or 16
        local oy = opts.y ~= nil and opts.y or 16
        copied = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        copied:SetPoint(pt, box, pt, ox, oy)
        copied:SetText("|cff33ff66" .. ((L and L["Copied!"]) or "Copied!") .. "|r")
        Reface(copied, 11, "OUTLINE")
        copied:Hide()
        box.copiedFS = copied

        if copied.CreateAnimationGroup then
            ag = copied:CreateAnimationGroup()
            local fade = ag:CreateAnimation("Alpha")
            if fade then
                fade:SetFromAlpha(1)
                fade:SetToAlpha(0)
                fade:SetStartDelay(0.6)
                fade:SetDuration(0.8)
            end
            ag:SetScript("OnFinished", function()
                copied:Hide()
                if copied.SetAlpha then copied:SetAlpha(1) end
            end)
        end
        box._copiedAnim = ag
    end

    if editBox and editBox.HookScript then
        editBox:HookScript("OnKeyDown", function(_, key)
            local ctrlDown = _G.IsControlKeyDown and _G.IsControlKeyDown()
            if opts.exportOnly and box.mode ~= "export" then return end
            if ctrlDown and (key == "C" or key == "c") then
                if ag then ag:Stop() end
                if copied.SetAlpha then copied:SetAlpha(1) end
                copied:Show()
                if ag then ag:Play() end
            end
        end)
    end
end

function Chrome.CreateModalShell(opts)
    local cr, cg, cb = ResolveClassTheme()
    local f = CreateFrame("Frame", opts.name, UIParent, "BackdropTemplate")
    f:SetSize(opts.width or 400, opts.height or 200)
    f:SetPoint("CENTER", UIParent, "CENTER", opts.offsetX or 0, opts.offsetY ~= nil and opts.offsetY or 40)
    f:SetFrameStrata(opts.strata or "DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if opts.name and UISpecialFrames then
        tinsert(UISpecialFrames, opts.name)
    end
    if opts.hideInCombat then
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_REGEN_DISABLED" and self:IsShown() then
                self:Hide()
            end
        end)
    end

    local bgColor = opts.bgColor or { 0.063, 0.090, 0.141, 0.97 }
    if f.SetBackdrop then
        f:SetBackdrop(Chrome.MODAL_BACKDROP)
        f:SetBackdropColor(bgColor[1], bgColor[2], bgColor[3], bgColor[4])
        f:SetBackdropBorderColor(1, 1, 1, 0.14)
    end
    if ns.UI and ns.UI.ApplyMachinedPlate then
        ns.UI.ApplyMachinedPlate(f, bgColor)
    end

    local topRail = f:CreateTexture(nil, "OVERLAY")
    topRail:SetHeight(2)
    topRail:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    topRail:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    topRail:SetColorTexture(cr, cg, cb, 0.85)
    f.topRail = topRail

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(24, 24)
    logo:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    logo:SetTexture(opts.logoTexture or Chrome.TEX.LOGO_NEUTRAL, nil, nil, "TRILINEAR")
    DisablePixelSnap(logo)
    f.logo = logo

    local font = LocaleUIFont()
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    if opts.title then title:SetText(opts.title) end
    title:SetTextColor(cr, cg, cb)
    if font and title.SetFont then ApplyFont(title, font, 13, "") end
    f.title = title

    if opts.withCloseButton then
        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", opts.onClose or function() f:Hide() end)
        f.closeBtn = closeBtn
    end

    return f, font, cr, cg, cb
end
