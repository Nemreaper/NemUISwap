--[[
    Nem: UI Swap — NemUISetupUI.lua
    Floating Nem UI Setup wizard. Nem look, SkillCapped-style navigation:
    Back bottom-left, "Step n of N" bottom-centre, Next / Install bottom-right.

    Steps:
      1. Welcome  (what it does, backup promise, Nem UI or own setup, starting mode)
      2. Profiles (one checklist: Core, PvE, PvP, Extras, collapsed no-profile list)
      3. System   (CVars, Edit Mode layouts, Rogue Cooldown Manager)
      4. Review & Install (plain summary, Install & Reload)
    "own": the own-setup path, picks the user's own PvE / PvP profiles. Writes nothing to addons.
]]

local ADDON_NAME, ns = ...
local L = ns.L

local string_format = string.format
local math_floor    = math.floor
local math_max      = math.max
local tinsert       = table.insert
local pairs         = pairs
local ipairs        = ipairs
local type          = type
local next          = next

local UI = {}
ns.NemUISetupUI = UI
ns.UISetup = UI

local FRAME_WIDTH   = 820
local FRAME_HEIGHT  = 600
local ROW_HEIGHT    = 26
local MAX_ROWS      = 22
local LIST_INSET    = 6
local LIST_HEADER_H = 24
local ACTION_COL_W  = 120
local MODE_COL_W    = 84
local EMBLEM_FRAME        = "Interface\\AddOns\\NemUISwap\\Media\\emblem-frame"
local EMBLEM_SETUP        = "Interface\\AddOns\\NemUISwap\\Media\\emblem-setup"
local KIT_TEXTURE         = "Interface\\AddOns\\NemUISwap\\Media\\nem-kit"
local SHADOW_TEX          = "Interface\\AddOns\\NemUISwap\\Media\\nem-shadow"
local GRAIN_TEX           = "Interface\\AddOns\\NemUISwap\\Media\\nem-grain"
local PLATE_TEX           = "Interface\\AddOns\\NemUISwap\\Media\\nem-plate"
local WELL_TEX            = "Interface\\AddOns\\NemUISwap\\Media\\nem-well"
local GLOW_TEX            = "Interface\\AddOns\\NemUISwap\\Media\\nem-glow"
local SEAT_TEX            = "Interface\\AddOns\\NemUISwap\\Media\\nem-seat"
local MILLED_TEX          = "Interface\\AddOns\\NemUISwap\\Media\\nem-milled-seam"
local HEADER_HEX_TEX      = "Interface\\AddOns\\NemUISwap\\Media\\nem-header-hex"
local BAYGLOW_TEX         = "Interface\\AddOns\\NemUISwap\\Media\\nem-bayglow"
local WATERMARK_SETUP_TEX = "Interface\\AddOns\\NemUISwap\\Media\\emblem-watermark-setup"
local HEX_DOT_TEX         = "Interface\\AddOns\\NemUISwap\\Media\\nem-hex-dot"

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
}

local KIT_CELLS = {
    ["chevron-down"]  = { 0, 0 },
    ["chevron-right"] = { 1, 0 },
    ["close-x"]       = { 2, 0 },
    ["check"]         = { 3, 0 },
    ["lock"]          = { 0, 2 },
    ["radio-dot"]     = { 2, 2 },
}

local FLAT_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile     = false,
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local NUS_UI_FONT = "Interface\\AddOns\\NemUISwap\\Fonts\\Prototype.ttf"
local LOCALE_UI_FONTS = {
    ruRU = "Interface\\AddOns\\NemUISwap\\Fonts\\DejaVuSans.ttf",
    koKR = "Interface\\AddOns\\NemUISwap\\Fonts\\NanumGothic-Regular.ttf",
    zhCN = false,
    zhTW = false,
}

local function GetPalette()
    return (ns.UI and ns.UI.PALETTE) or FALLBACK_PALETTE
end

local function LocaleUIFont()
    local font = LOCALE_UI_FONTS[L:GetLocale()]
    if font == false then return nil end
    return font or NUS_UI_FONT
end

local function Reface(fs, size, flags)
    if not fs or not fs.GetFont or not fs.SetFont then return fs end
    local path = LocaleUIFont()
    if path then
        local _, curSize, curFlags = fs:GetFont()
        -- UI.ApplyFont adds the per-alphabet fallback so non-Latin names do not render as boxes.
        local applyFont = ns.UI and ns.UI.ApplyFont
        local fontSize, fontFlags = size or curSize or 12, flags ~= nil and flags or (curFlags or "")
        if applyFont then
            applyFont(fs, path, fontSize, fontFlags)
        else
            fs:SetFont(path, fontSize, fontFlags)
        end
    end
    return fs
end

local function GetClassTheme()
    if ns.GetClassTheme then return ns.GetClassTheme() end
    local _, class = UnitClass("player")
    if class and C_ClassColor and C_ClassColor.GetClassColor then
        local col = C_ClassColor.GetClassColor(class)
        if col then return col.r, col.g, col.b end
    end
    local rcc = _G.RAID_CLASS_COLORS and class and _G.RAID_CLASS_COLORS[class]
    if rcc then return rcc.r, rcc.g, rcc.b end
    return 1, 1, 1
end

local function Clamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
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

local function ClassLuminance(r, g, b)
    if ns.UI and ns.UI.ClassLuminance then
        return ns.UI.ClassLuminance(r, g, b)
    end
    return math_max(0.12, 0.2126 * (r or 1) + 0.7152 * (g or 1) + 0.0722 * (b or 1))
end

local function ComputeTiers(r, g, b)
    if r == nil then r, g, b = GetClassTheme() end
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
        local lift = math.min(0.42, (0.50 - Llum) / 0.55)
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
        strokeAlpha     = strokeAlpha,
        fillAlpha       = fillAlpha,
        glowAlpha       = glowAlpha,
        topLineAlpha    = Clamp(0.55 * k, 0.48, 0.92),
        traceAlpha      = Clamp(0.85 * k, 0.55, 1.00),
        pipeIdleA       = Clamp(0.28 * k, 0.18, 0.42),
        pipeHoverA      = Clamp(0.42 * k, 0.26, 0.56),
        bayGlowA        = Clamp(0.036 / Y, 0.068, 0.145),
        watermarkRimA   = Clamp(0.062 / Y, 0.09, 0.24),
        headerHexV37A   = Clamp(0.065 / Y, 0.11, 0.28),
        footerGlowA     = Clamp(0.038 / Y, 0.055, 0.12),
        cardBleedA      = Clamp(0.045 / Y, 0.065, 0.13),
        headerHexA      = Clamp(0.062 * k, 0.042, 0.082),
        accentText      = { tr, tg, tb, 1 },
        accentLine      = { lr, lg, lb, strokeAlpha },
        accentFill      = { lr, lg, lb, fillAlpha },
        accentGlow      = { lr, lg, lb, glowAlpha },
    }
end

local function SetGradientSafe(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if not tex then return end
    if tex.SetColorTexture then tex:SetColorTexture(1, 1, 1, 1) end
    if tex.SetGradient and CreateColor then
        tex:SetGradient(orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif tex.SetColorTexture then
        tex:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end

local function DisablePixelSnap(tex)
    if not tex then return end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

local function SetKitCell(tex, cellName)
    if not tex then return tex end
    if ns.UI and ns.UI.SetKitCell then
        return ns.UI.SetKitCell(tex, cellName)
    end
    local cell = KIT_CELLS[cellName] or KIT_CELLS["chevron-down"]
    local pad = 0.002
    if tex.SetTexCoord then
        tex:SetTexCoord(cell[1] * 0.25 + pad, (cell[1] + 1) * 0.25 - pad,
            cell[2] * 0.25 + pad, (cell[2] + 1) * 0.25 - pad)
    end
    return tex
end

local function MakeKitIcon(parent, cellName, size, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    if size then tex:SetSize(size, size) end
    if tex.SetTexture then tex:SetTexture(KIT_TEXTURE) end
    DisablePixelSnap(tex)
    SetKitCell(tex, cellName)
    tex.SetCell = function(s, nextCell) return SetKitCell(s, nextCell) end
    return tex
end

local function SetAdditiveSafe(tex)
    if tex and tex.SetBlendMode then tex:SetBlendMode("ADD") end
end

local function ApplySlice9(tex, margin)
    if not tex then return end
    margin = margin or 14
    if tex.SetTextureSliceMargins then tex:SetTextureSliceMargins(margin, margin, margin, margin) end
    if tex.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
        tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
end

local function ApplyBrushedGrain(frame, alpha, subLevel, uPhase)
    if ns.UI and ns.UI.ApplyBrushedGrain then
        return ns.UI.ApplyBrushedGrain(frame, alpha, subLevel, uPhase)
    end
    if not frame or not frame.CreateTexture then return nil end
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, subLevel or 1)
    grain:SetAllPoints(true)
    if grain.SetTexture then grain:SetTexture(GRAIN_TEX, "REPEAT", "REPEAT") end
    if uPhase and uPhase ~= 0 then
        local function SyncGrainUV()
            if not grain.SetTexCoord then return end
            local fw = frame.GetWidth and frame:GetWidth()
            local fh = frame.GetHeight and frame:GetHeight()
            local uSpan = (type(fw) == "number" and fw > 1) and (fw / 512) or 1.60
            local vSpan = (type(fh) == "number" and fh > 1) and (fh / 128) or 0.36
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
        if plate.SetTexture then plate:SetTexture(PLATE_TEX) end
        ApplySlice9(plate, 14)
        DisablePixelSnap(plate)
        frame._plateTex = plate
    end
    if plate.SetVertexColor then plate:SetVertexColor(1, 1, 1, 1) end
    return fill, plate
end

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
        if well.SetTexture then well:SetTexture(WELL_TEX) end
        ApplySlice9(well, 14)
        DisablePixelSnap(well)
        frame._wellTex = well
    end
    if well.SetVertexColor then well:SetVertexColor(1, 1, 1, 1) end
    return fill, well
end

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
        if glow.SetTexture then glow:SetTexture(GLOW_TEX) end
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

local function AttachDropShadow(frame, outset)
    if not frame or not frame.CreateTexture then return nil end
    outset = outset or 18
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
    shadow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    if shadow.SetTexture then shadow:SetTexture(SHADOW_TEX) end
    ApplySlice9(shadow, 20)
    return shadow
end

local function ApplyBackdrop(frame, bg, br, bgc, bb, ba)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(FLAT_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if br then frame:SetBackdropBorderColor(br, bgc, bb, ba or 1) end
end

local function CreateFlatButton(parent, width, height, text, fontSize, fontFlags, variant)
    local PAL = GetPalette()
    local btnVariant = variant or "default"
    local bw, bh = width or 120, height or 26
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(bw, bh)
    ApplyBackdrop(btn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local plateFill, plateTex = ApplyMachinedPlate(btn, PAL.BG_RAISED)

    -- M2 + E3: neutral machined slate + additive light pipe + primary top-down class ADD wash + 1px white specular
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

    local lockIcon = MakeKitIcon(btn, "lock", 11, "OVERLAY")
    lockIcon:SetPoint("RIGHT", fs, "LEFT", -6, 0)
    lockIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.90)
    lockIcon:Hide()
    btn.lockIcon = lockIcon

    local hovered = false
    local function Paint()
        local r, g, b = GetClassTheme()
        local t = ComputeTiers(r, g, b)
        local enabled = (not btn.IsEnabled) or btn:IsEnabled()
        if not enabled then
            if plateFill then plateFill:SetColorTexture(0.06, 0.08, 0.12, 0.85); plateFill:Show() end
            if plateTex then plateTex:Show() end
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.05) end
            if pipe then pipe:Paint(r, g, b, btnVariant == "primary" and "disabled" or "hidden") end
            topWash:Hide()
            topSpec:Hide()
            if hl.SetColorTexture then hl:SetColorTexture(0, 0, 0, 0) end
            fs:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            if btn.showLockWhenDisabled then
                lockIcon:Show()
                fs:ClearAllPoints()
                fs:SetPoint("CENTER", btn, "CENTER", 8, 0)
            else
                lockIcon:Hide()
                fs:ClearAllPoints()
                fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
            end
            return
        end
        lockIcon:Hide()
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        if btnVariant == "primary" then
            local ctaBg = hovered and (PAL.BG_CTA_HOV or { 0.145, 0.192, 0.275, 1.00 })
                or (PAL.BG_CTA or { 0.115, 0.152, 0.220, 0.98 })
            if plateFill then plateFill:SetColorTexture(ctaBg[1], ctaBg[2], ctaBg[3], ctaBg[4] or 0.98); plateFill:Show() end
            if plateTex then plateTex:Show() end
            if btn.SetBackdropBorderColor then
                if hovered then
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

    btn:SetText(text or "")
    Paint()
    btn:SetScript("OnEnter", function() hovered = true; Paint() end)
    btn:SetScript("OnLeave", function() hovered = false; Paint() end)
    btn:SetScript("OnEnable", Paint)
    btn:SetScript("OnDisable", Paint)
    btn.SetVariant = function(_, v) btnVariant = v or "default"; Paint() end
    btn.Repaint = Paint
    return btn
end

local function CreateFlatScrollBar(name, parent)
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

local function AttachCopiedFeedback(box, editBox)
    local copied = box.copiedFS
    local ag = box._copiedAnim
    if not copied then
        copied = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        copied:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 16, 16)
        copied:SetText("|cff33ff66" .. (L["Copied!"] or "Copied!") .. "|r")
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
            if ctrlDown and (key == "C" or key == "c") then
                if ag then ag:Stop() end
                if copied.SetAlpha then copied:SetAlpha(1) end
                copied:Show()
                if ag then ag:Play() end
            end
        end)
    end
end

local function IsPlayerRogue()
    if ns.PlayerClass then return ns.PlayerClass() == "ROGUE" end
    if UnitClass then return select(2, UnitClass("player")) == "ROGUE" end
    return false
end

local function IsForeverClient()
    if ns.IsForeverClient then return ns.IsForeverClient() end
    if _G.WOW_PROJECT_ID ~= nil and _G.WOW_PROJECT_CAMELOT ~= nil
        and _G.WOW_PROJECT_ID == _G.WOW_PROJECT_CAMELOT then
        return true
    end
    local meta = ns.Data and ns.Data.meta
    return type(meta) == "table" and meta.channel == "forever"
end

local TLX_CURSEFORGE_URL = "https://www.curseforge.com/projects/730873"

local function GetTalentLoadoutsMeta()
    local meta = ns.Data and ns.Data.meta and ns.Data.meta.talentLoadouts
    if type(meta) == "table" then
        return tostring(meta.patch or "12.1.7"), tonumber(meta.count) or 262, tonumber(meta.specs) or 40
    end
    return "12.1.7", 262, 40
end

local function GetMyslotClassPresetCount()
    local classToken = ns.PlayerClass and ns.PlayerClass() or nil
    local myslotData = ns.Data and ns.Data.addons and ns.Data.addons.Myslot
        and ns.Data.addons.Myslot.account and ns.Data.addons.Myslot.account.MyslotExports
        and ns.Data.addons.Myslot.account.MyslotExports.data
    if type(myslotData) == "table" and type(myslotData.classes) == "table" and classToken then
        local entry = myslotData.classes[classToken]
        if type(entry) == "table" and type(entry.count) == "number" then
            return entry.count
        end
    end
    return (classToken == "DRUID") and 8 or 6
end

local function MakeSegmentedControl(parent, opts)
    local PAL = GetPalette()
    opts = opts or {}
    local items = opts.items or {}
    local count = #items
    local h = opts.height or 26
    local totalW = opts.width or math_max(264, count * 88)

    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(totalW, h)
    ApplyBackdrop(frame, { 0, 0, 0, 0 }, PAL.BORDER_INPUT[1],
        PAL.BORDER_INPUT[2], PAL.BORDER_INPUT[3], PAL.BORDER_INPUT[4])
    ApplyRecessedWell(frame)

    local segBtns = {}
    local innerW = math_max(count, totalW - 2)
    local enabled = true

    local function Paint()
        local t = ComputeTiers()
        local cur = opts.get and opts.get() or nil
        if frame.SetAlpha then frame:SetAlpha(enabled and 1.0 or 0.45) end
        for _, entry in ipairs(segBtns) do
            local active = (entry.value == cur)
            if active then
                if entry.tone == "amber" then
                    entry.bg:SetColorTexture(0.24, 0.17, 0.04, 1.00)
                    entry.glow:Show()
                    if entry.glow.SetVertexColor then
                        entry.glow:SetVertexColor(0.96, 0.65, 0.14, 0.24)
                    end
                    entry.indicator:SetColorTexture(0.96, 0.65, 0.14, 1.0)
                    entry.indicator:Show()
                    entry.label:SetTextColor(1.0, 0.82, 0.32, 1.0)
                elseif entry.tone == "muted" then
                    entry.bg:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2], PAL.BG_RAISED[3], 1.00)
                    entry.glow:Hide()
                    entry.indicator:SetColorTexture(0.58, 0.64, 0.72, 0.65)
                    entry.indicator:Show()
                    entry.label:SetTextColor(0.85, 0.89, 0.94, 1.0)
                else
                    entry.bg:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2], PAL.BG_RAISED[3], 1.00)
                    entry.glow:Show()
                    if entry.glow.SetVertexColor then
                        entry.glow:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.20 * t.k, 0.12, 0.30))
                    end
                    entry.indicator:SetColorTexture(t.lr, t.lg, t.lb, 1)
                    entry.indicator:Show()
                    entry.label:SetTextColor(1, 1, 1, 1)
                end
            else
                entry.bg:SetColorTexture(0, 0, 0, 0)
                entry.glow:Hide()
                entry.indicator:Hide()
                entry.label:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            end
        end
    end

    for i, item in ipairs(items) do
        local btn = CreateFrame("Button", nil, frame)

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(true)
        local glow = btn:CreateTexture(nil, "ARTWORK", nil, 0)
        glow:SetHeight(math_max(10, math_floor((h - 2) * 0.60)))
        glow:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        if glow.SetTexture then glow:SetTexture(GLOW_TEX) end
        SetAdditiveSafe(glow)
        DisablePixelSnap(glow)
        glow:Hide()

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(true)
        hl:SetColorTexture(1, 1, 1, 0.05)

        local indicator = btn:CreateTexture(nil, "ARTWORK", nil, 2)
        indicator:SetHeight(2)
        indicator:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        indicator:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        indicator:Hide()

        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER", 0, 1)
        Reface(fs, 11, "")
        fs:SetText(item.text or "")

        if i > 1 then
            local sep = btn:CreateTexture(nil, "ARTWORK", nil, 1)
            sep:SetWidth(1)
            sep:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
            sep:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
            sep:SetColorTexture(1, 1, 1, 0.08)
        end

        local val = item.value
        btn:SetScript("OnClick", function()
            if not enabled then return end
            if opts.set then opts.set(val) end
            Paint()
        end)

        segBtns[i] = {
            button = btn,
            bg = bg,
            glow = glow,
            indicator = indicator,
            label = fs,
            value = val,
            text = item.text or "",
            tone = item.tone or "class",
        }
    end

    if count > 0 then
        local segWidths = {}
        if opts.equalWidths then
            local baseW = math_floor(innerW / count)
            for i = 1, count do
                segWidths[i] = (i == count) and (innerW - baseW * (count - 1)) or baseW
            end
        else
            local weights = {}
            local totalWeight = 0
            for i = 1, count do
                local fs = segBtns[i].label
                local tw = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth())
                    or (fs.GetStringWidth and fs:GetStringWidth()) or 0
                if not tw or tw <= 0 then tw = #segBtns[i].text * 6.5 end
                local w = tw + 24
                weights[i] = w
                totalWeight = totalWeight + w
            end
            local used = 0
            for i = 1, count do
                if i == count then
                    segWidths[i] = math_max(20, innerW - used)
                else
                    local bw = math_max(20, math_floor(innerW * (weights[i] / totalWeight) + 0.5))
                    segWidths[i] = bw
                    used = used + bw
                end
            end
        end

        local x = 1
        for i = 1, count do
            local btn = segBtns[i].button
            local bw = segWidths[i]
            btn:SetSize(bw, h - 2)
            btn:SetPoint("LEFT", frame, "LEFT", x, 0)
            x = x + bw
        end
    end

    frame.SetEnabled = function(_, v)
        enabled = v and true or false
        for _, entry in ipairs(segBtns) do
            if entry.button and entry.button.SetEnabled then
                entry.button:SetEnabled(enabled)
            end
        end
        Paint()
    end
    frame.IsEnabled = function() return enabled end
    frame.buttons = segBtns
    frame.Refresh = Paint
    frame.Repaint = Paint
    Paint()
    UI.segmentedControls = UI.segmentedControls or {}
    tinsert(UI.segmentedControls, frame)
    return frame
end

local function ReadCheck(cb, default)
    if cb and cb.GetChecked then
        return cb:GetChecked() and true or false
    end
    return default
end

-------------------------------------------------------------------------------
-- Master Addon Catalog (70 addons)
-------------------------------------------------------------------------------
UI.ALL_ADDONS = {
    -- Core UI & Nem: Alerts (Tab 2 & Tab 3 shared - 24 addons)
    { folder = "EnhanceQoL", title = "Enhance QoL Core", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1076354" },
    { folder = "Chattynator", title = "Chattynator", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1273281" },
    { folder = "MiniAuras", title = "MiniAuras", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1439482" },
    { folder = "NemDpsAlerts", title = "Nem: DPS Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1687081" },
    { folder = "NemHealerAlerts", title = "Nem: Healer Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1501031" },
    { folder = "NemPetAlerts", title = "Nem: Pet Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1480244" },
    { folder = "NemTankAlerts", title = "Nem: Tank Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1687083" },
    { folder = "FrameColor", title = "FrameColor", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/693720" },
    { folder = "HealthBarColor", title = "HealthBarColor", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/682398" },
    { folder = "Masque", title = "Masque", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/13592" },
    { folder = "Masque_RetinaReborn", title = "Masque: RetinaReborn", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/415741" },
    { folder = "Masque_Serenity", title = "Masque: Serenity", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/13601" },
    { folder = "MasqueBlizzBars", title = "Masque Blizzard Bars", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/694481" },
    { folder = "BlizzBuffsFacade", title = "Masque Skinner: Blizz Buffs", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/27778" },
    { folder = "SharedMedia", title = "SharedMedia", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/14638" },
    { folder = "MiniOvershields", title = "MiniOvershields", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/1429179" },
    { folder = "OPie", title = "OPie", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/19406" },
    { folder = "Baganator", title = "Baganator", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/914482" },
    { folder = "Syndicator", title = "Syndicator", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/988370" },
    { folder = "Myslot", title = "Myslot", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/48863" },
    { folder = "MacroToolkit", title = "Macro Toolkit", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/47117" },
    { folder = "TalentLoadoutsEx", title = "Talent Loadout Ex", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/730873" },
    { folder = "TalentTreeTweaks", title = "Talent Tree Tweaks", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/678792" },
    { folder = "AdvancedInterfaceOptions", title = "Advanced Interface Options", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/99982" },

    -- PvE Dungeons & Raids (Tab 2 specific - 9 addons)
    { folder = "BigWigs", title = "BigWigs", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/2382" },
    { folder = "LittleWigs", title = "LittleWigs", tab = "pve", section = "pve_dungeons", hasProfile = false, url = "https://www.curseforge.com/projects/4383" },
    { folder = "Platynator", title = "Platynator", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1361299" },
    { folder = "WarpDeplete", title = "WarpDeplete", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/460155" },
    { folder = "CooldownManagerCentered", title = "Cooldown Manager Centered", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1393605" },
    { folder = "!WilduTools", title = "!WilduTools", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1386859" },
    { folder = "KeystoneLoot", title = "KeystoneLoot", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/879797" },
    { folder = "RaiderIO", title = "Raider.IO", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/279257" },
    { folder = "PremadeGroupsFilter", title = "Premade Groups Filter", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/102896" },

    -- PvP Arenas & Battlegrounds (Tab 3 specific - 8 addons)
    { folder = "sArena_Reloaded", title = "sArena Reloaded", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1351104" },
    { folder = "BattleGroundEnemiesFixed", title = "BattleGroundEnemiesFixed", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1444858" },
    { folder = "BetterBlizzPlates", title = "BetterBlizzPlates", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/913377" },
    { folder = "BetterBlizzFrames", title = "BetterBlizzFrames", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/940950" },
    { folder = "FrameSort", title = "FrameSort", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/709847" },
    { folder = "Capping", title = "Capping", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/20143" },
    { folder = "BattlegroundWinConditions", title = "Battleground Win Conditions", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/932307" },
    { folder = "MiniTabTarget", title = "MiniTabTarget", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1418962" },

    -- Bonus: World & Quests (Tab 4 - 8 addons)
    { folder = "Plumber", title = "Plumber", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/888580" },
    { folder = "DialogueUI", title = "Dialogue UI", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/989270" },
    { folder = "WaypointUI", title = "Waypoint UI", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1275146" },
    { folder = "WorldQuestTracker", title = "World Quest Tracker", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/100610" },
    { folder = "Falcon", title = "Skyriding Falcon", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1403108" },
    { folder = "CityGuide", title = "City Guide", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1361657" },
    { folder = "TeleportMenu", title = "Teleport Menu", tab = "bonus", section = "bonus_world", hasProfile = false, url = "https://www.curseforge.com/projects/1087836" },
    { folder = "APR", title = "Azeroth Pilot Reloaded", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/618667" },

    -- Bonus: Interface & Tooltips (Tab 4 - 10 addons)
    { folder = "BetterCharacterPanel", title = "BetterCharacterPanel", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/419433" },
    { folder = "TrueStatValues", title = "True Stat Values", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/437378" },
    { folder = "HarreksAdvancedTooltips", title = "Harreks Advanced Tooltips", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/973046" },
    { folder = "idTip", title = "idTip", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/24541" },
    { folder = "MinimapButtonButton", title = "MinimapButtonButton", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/446096" },
    { folder = "MovableLFGEye", title = "Movable LFG Eye", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1397310" },
    { folder = "MiniHider", title = "MiniHider", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1420904" },
    { folder = "MiniRangeFader", title = "MiniRangeFader", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1447128" },
    { folder = "MiniCombatNotifier", title = "MiniCombatNotifier", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1421099" },
    { folder = "Simulationcraft", title = "Simulationcraft", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/82745" },

    -- Bonus: Economy & Professions (Tab 4 - 2 addons)
    { folder = "Auctionator", title = "Auctionator", tab = "bonus", section = "bonus_economy", hasProfile = true, url = "https://www.curseforge.com/projects/6124" },
    { folder = "VendorFilter", title = "Vendor Filter", tab = "bonus", section = "bonus_economy", hasProfile = true, url = "https://www.curseforge.com/projects/1366459" },

    -- Bonus: PvE & PvP Companions (Tab 4 - 8 addons)
    { folder = "PVPHUB", title = "PVPHUB", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1278845" },
    { folder = "RCT", title = "Hated Crate Tracker", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1346323" },
    { folder = "MiniHonorCapped", title = "MiniHonorCapped", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1418708" },
    { folder = "MiniWinLoss", title = "MiniWinLoss", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1419503" },
    { folder = "MiniSurrender", title = "MiniSurrender", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1419004" },
    { folder = "GladiatorShuffleBlitzWinsTracker", title = "GladiatorShuffleBlitzWinsTracker", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/453750" },
    { folder = "BugSack", title = "BugSack", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/6273" },
    { folder = "!BugGrabber", title = "!BugGrabber", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/13344" },
}

-------------------------------------------------------------------------------
-- Profile tiers (2026-11-22, .claude/specs/2026-11-22-fresh-install/profile-verdicts.md)
-- core: the profile is the Nem UI, ticked by default. optional: small visible changes, offered
-- unticked. personal: the author's own rings, bars and macros, offered unticked. archived: the
-- profile is the addon's defaults, so it is not offered. Archived profiles stay in Data/ so a
-- tier can be changed back here without regenerating anything.
-------------------------------------------------------------------------------
UI.PROFILE_TIERS = {
    EnhanceQoL = "core", MiniAuras = "core", Chattynator = "core", Platynator = "core",
    BetterBlizzPlates = "core", BetterBlizzFrames = "core", sArena_Reloaded = "core",
    CooldownManagerCentered = "core", BattleGroundEnemiesFixed = "core", Masque = "core",
    MiniHider = "core", BigWigs = "core", FrameColor = "core", Capping = "core",
    WarpDeplete = "core", FrameSort = "core", BattlegroundWinConditions = "core", RaiderIO = "core",
    KeystoneLoot = "core", APR = "core",

    Falcon = "optional", Plumber = "optional",
    DialogueUI = "optional", Baganator = "optional", ["!WilduTools"] = "optional",
    CityGuide = "optional", MinimapButtonButton = "optional", MovableLFGEye = "optional",
    HealthBarColor = "optional", Auctionator = "optional", MiniCombatNotifier = "optional",
    idTip = "optional", TalentLoadoutsEx = "optional",

    OPie = "personal", Myslot = "personal", MacroToolkit = "personal",
    TalentTreeTweaks = "personal",

    NemDpsAlerts = "archived", NemHealerAlerts = "archived",
    NemPetAlerts = "archived", NemTankAlerts = "archived", WorldQuestTracker = "archived",
    PremadeGroupsFilter = "archived", WaypointUI = "archived",
    HarreksAdvancedTooltips = "archived", MiniRangeFader = "archived", MiniTabTarget = "archived",
    VendorFilter = "archived", TrueStatValues = "archived",
}

local function Tier(addon)
    if not (addon and addon.hasProfile) then return nil end
    return UI.PROFILE_TIERS[addon.folder] or "core"
end
UI.Tier = Tier

--- True when the wizard offers this addon's profile for install.
local function Offered(addon)
    local t = Tier(addon)
    return t ~= nil and t ~= "archived"
end


-------------------------------------------------------------------------------
-- State Management
-------------------------------------------------------------------------------
UI.selectedAddons = {}
UI.talentLoadoutsMode = "optout"
UI.explicitTlxOptOut = false
UI.targetMode = "pve"
UI.step = 1
UI.rowPool = {}
UI.currentDisplayList = {}
UI.tabButtons = {}
UI.localStatus = nil
UI.dismissedStatusSig = nil
UI.dismissedEditModeSig = nil

-- R3-6: S-1 recessed well status banner with crisp 3px semantic left light rail and legible pale-rose/amber/green copy
local STATUS_STYLES = {
    error = {
        bg = { 0.024, 0.035, 0.063, 1.00 },
        bar = { 0.94, 0.27, 0.27, 1.0 },
        border = { 1.0, 1.0, 1.0, 0.08 },
        color = { 0.99, 0.65, 0.65, 1.0 },
        hex = "fffca5a5",
    },
    warn = {
        bg = { 0.024, 0.035, 0.063, 1.00 },
        bar = { 0.96, 0.65, 0.14, 1.0 },
        border = { 1.0, 1.0, 1.0, 0.08 },
        color = { 1.0, 0.72, 0.24, 1.0 },
        hex = "ffffaa00",
    },
    ok = {
        bg = { 0.024, 0.035, 0.063, 1.00 },
        bar = { 0.20, 0.85, 0.48, 1.0 },
        border = { 1.0, 1.0, 1.0, 0.08 },
        color = { 0.26, 0.94, 0.54, 1.0 },
        hex = "ff33ff66",
    },
}

local LEVEL_RANK = { ok = 1, warn = 2, error = 3 }

local function NormalizeStatusEntry(entry)
    if type(entry) == "table" and type(entry.msg) == "string" and entry.msg ~= "" then
        local lvl = STATUS_STYLES[entry.level] and entry.level or "warn"
        return entry.msg, lvl
    elseif type(entry) == "string" and entry ~= "" then
        return entry, "warn"
    end
    return nil, nil
end

local function IsAccountInstalled()
    local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
    local inst = sv and sv.installed
    if not inst then return false end
    if type(inst) == "table" then
        return next(inst) ~= nil
    end
    return true
end

local function HasProfileUpdate(folder)
    if ns.HasProfileUpdate then
        return ns.HasProfileUpdate(folder) and true or false
    end
    if not IsAccountInstalled() then return false end
    local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
    local inst = sv and sv.installed
    local meta = ns.Data and ns.Data.meta
    if type(inst) ~= "table" or type(meta) ~= "table" then return false end
    local shippedMap = meta.profileVersions
    local appliedMap = inst.profileVersions
    if type(shippedMap) == "table" and shippedMap[folder] ~= nil then
        local applied = type(appliedMap) == "table" and appliedMap[folder] or nil
        if applied ~= nil then return shippedMap[folder] ~= applied end
    end
    if meta.version and inst.version and meta.version ~= inst.version then
        return true
    end
    return false
end

local function GetDisabledBackedUpAddons()
    if ns.GetDisabledBackedUpAddons then
        return ns.GetDisabledBackedUpAddons() or {}
    end
    local disabled = {}
    local seen = {}
    local bRoot = (ns.GetBackupSV and ns.GetBackupSV()) or _G.NemUISwapBackupSV
    local backups = (type(bRoot) == "table" and (bRoot.backups or bRoot.backup))
        or (_G.NemUISwapSV and _G.NemUISwapSV.installer and _G.NemUISwapSV.installer.backups)
    if type(backups) ~= "table" then return disabled end

    local backedVars = {}
    if type(backups.account) == "table" and type(backups.account.vars) == "table" then
        for var in pairs(backups.account.vars) do backedVars[var] = true end
    end
    local key = ns.DashKey and ns.DashKey() or nil
    local charB = key and type(backups.chars) == "table" and backups.chars[key]
    if type(charB) == "table" and type(charB.vars) == "table" then
        for var in pairs(charB.vars) do backedVars[var] = true end
    end

    for addon, payload in pairs((ns.Data and ns.Data.addons) or {}) do
        if addon ~= "NemUISwap" and not seen[addon] then
            local hasBackedVar = false
            for _, scope in ipairs({ "account", "character" }) do
                for var in pairs(payload[scope] or {}) do
                    if backedVars[var] then hasBackedVar = true; break end
                end
                if hasBackedVar then break end
            end
            if hasBackedVar and not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(addon) == true) then
                seen[addon] = true
                disabled[#disabled + 1] = addon
            end
        end
    end
    table.sort(disabled)
    return disabled
end

local function IsSetupComplete()
    if ns.GetSetupComplete then
        return ns.GetSetupComplete() == true
    end
    local sv = _G.NemUISwapSV
    return type(sv) == "table" and type(sv.onboarding) == "table" and sv.onboarding.setupComplete == true
end

local function MarkOnboardingDismissed()
    if ns.SetOnboardingState and (not ns.GetOnboardingState or ns.GetOnboardingState() == "unseen") then
        ns.SetOnboardingState("dismissed")
    end
end

function UI:EnsureSelected()
    self = self or UI
    if self.selectedInitialized then return end
    self.selectedInitialized = true
    self.selectedAddons = self.selectedAddons or {}
    local key = ns.DashKey and ns.DashKey() or "default"
    local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
    local saved = sv and sv.selected and sv.selected[key] or nil
    local installedAccount = IsAccountInstalled()
    local isForever = IsForeverClient()
    local updatedSet = {}
    if ns.GetUpdatedProfiles then
        local upd = ns.GetUpdatedProfiles()
        if type(upd) == "table" then
            for i = 1, #upd do
                updatedSet[upd[i]] = true
            end
        end
    end

    for _, addon in ipairs(self.ALL_ADDONS) do
        if addon.hasProfile and not Offered(addon) then
            self.selectedAddons[addon.folder] = false
        elseif Offered(addon) then
            local isInstalled = ns.AddonState and (ns.AddonState(addon.folder) ~= "missing")
            if addon.folder == "TalentLoadoutsEx" and not isForever then
                if not isInstalled then
                    self.talentLoadoutsMode = "optout"
                    self.selectedAddons[addon.folder] = false
                elseif updatedSet[addon.folder] or (ns.HasTalentLoadoutsUpdate and ns.HasTalentLoadoutsUpdate()) then
                    local savedMode = sv and sv.installed and sv.installed.talentLoadoutsMode
                    if savedMode ~= "additive" and savedMode ~= "overwrite" then
                        savedMode = "additive"
                    end
                    self.talentLoadoutsMode = savedMode
                    self.selectedAddons[addon.folder] = true
                elseif installedAccount then
                    self.talentLoadoutsMode = "optout"
                    self.selectedAddons[addon.folder] = false
                else
                    self.talentLoadoutsMode = "additive"
                    self.selectedAddons[addon.folder] = true
                end
            elseif not isInstalled then
                self.selectedAddons[addon.folder] = false
            elseif updatedSet[addon.folder] then
                -- Updated previously-applied profile overrides stale saved[folder] so manual /nemsetup
                -- pre-ticks changed profiles automatically.
                self.selectedAddons[addon.folder] = true
            elseif saved and saved[addon.folder] ~= nil then
                self.selectedAddons[addon.folder] = saved[addon.folder] and true or false
            elseif installedAccount and HasProfileUpdate(addon.folder) and Tier(addon) ~= "personal"
                and (Tier(addon) == "core" or (ns.GetAddonStatus and ns.GetAddonStatus(addon.folder) == "applied")) then
                -- A pack update re-ticks core profiles and profiles already applied, never personal ones.
                self.selectedAddons[addon.folder] = true
            elseif installedAccount and ns.GetAddonStatus and ns.GetAddonStatus(addon.folder) == "applied" then
                -- Returning user with no explicit saved choice: leave already-applied profiles
                -- unchecked by default so re-running setup never silently overwrites local tweaks.
                self.selectedAddons[addon.folder] = false
            else
                self.selectedAddons[addon.folder] = (Tier(addon) == "core")
            end
        end
    end

    if isForever then
        self.talentLoadoutsMode = "optout"
        if self.selectedAddons["TalentLoadoutsEx"] ~= nil then
            self.selectedAddons["TalentLoadoutsEx"] = false
        end
    end
end

function UI:SetTalentLoadoutsMode(mode)
    if type(self) == "string" then mode = self self = UI end
    self = self or UI
    local isInstalled = (not IsForeverClient()) and ns.AddonState and (ns.AddonState("TalentLoadoutsEx") ~= "missing")
    if not isInstalled or (mode ~= "additive" and mode ~= "overwrite") then
        mode = "optout"
        if isInstalled then
            self.explicitTlxOptOut = true
        end
    else
        self.explicitTlxOptOut = false
    end
    self.talentLoadoutsMode = mode
    self.selectedAddons = self.selectedAddons or {}
    self.selectedAddons["TalentLoadoutsEx"] = (mode ~= "optout")
    if ns.GetPrefs then
        local prefs = ns.GetPrefs()
        if type(prefs) == "table" then
            prefs.talentLoadoutsMode = mode
        end
    end
    self:SaveSelections()
    if self.frame then
        self:Refresh()
    end
end

function UI:SaveSelections()
    self = self or UI
    local key = ns.DashKey and ns.DashKey() or "default"
    local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
    if sv then
        sv.selected = sv.selected or {}
        sv.selected[key] = sv.selected[key] or {}
        for k, v in pairs(self.selectedAddons) do
            sv.selected[key][k] = v
        end
    end
    if ns.ClearAddonStatusCache then
        ns.ClearAddonStatusCache()
    end
end

-------------------------------------------------------------------------------
-- Bulk Preset Selections
-------------------------------------------------------------------------------
function UI:SelectAllInstalled()
    self = self or UI
    self:EnsureSelected()
    for _, addon in ipairs(self.ALL_ADDONS) do
        if Offered(addon) then
            local isInstalled = ns.AddonState and (ns.AddonState(addon.folder) ~= "missing")
            self.selectedAddons[addon.folder] = (isInstalled and Tier(addon) ~= "personal") and true or false
        end
    end
    local tlxInstalled = (not IsForeverClient()) and ns.AddonState and (ns.AddonState("TalentLoadoutsEx") ~= "missing")
    self.talentLoadoutsMode = tlxInstalled and "additive" or "optout"
    self.selectedAddons["TalentLoadoutsEx"] = tlxInstalled and true or false
    self:SaveSelections()
    self:Refresh()
end

function UI:SelectNone()
    self = self or UI
    self:EnsureSelected()
    for _, addon in ipairs(self.ALL_ADDONS) do
        if Offered(addon) then
            self.selectedAddons[addon.folder] = false
        end
    end
    self:SetTalentLoadoutsMode("optout")
end

-- M7: Count and select strictly installed addons that have a newer shipped profile update.
function UI:CountAvailableUpdates()
    self = self or UI
    if type(ns.HasProfileUpdate) ~= "function" then return 0 end
    local count = 0
    for _, addon in ipairs(self.ALL_ADDONS or {}) do
        if Offered(addon) and ns.AddonState and ns.AddonState(addon.folder) ~= "missing"
            and ns.HasProfileUpdate(addon.folder) then
            count = count + 1
        end
    end
    return count
end

function UI:SelectUpdatesOnly()
    self = self or UI
    self:EnsureSelected()
    if type(ns.HasProfileUpdate) ~= "function" then return end
    for _, addon in ipairs(self.ALL_ADDONS or {}) do
        if Offered(addon) then
            local isInstalled = ns.AddonState and (ns.AddonState(addon.folder) ~= "missing")
            if addon.folder == "TalentLoadoutsEx" then
                if not IsForeverClient() and isInstalled and ns.HasTalentLoadoutsUpdate and ns.HasTalentLoadoutsUpdate() then
                    if self.talentLoadoutsMode ~= "additive" and self.talentLoadoutsMode ~= "overwrite" then
                        local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
                        local savedMode = sv and sv.installed and sv.installed.talentLoadoutsMode
                        if savedMode ~= "additive" and savedMode ~= "overwrite" then
                            savedMode = "additive"
                        end
                        self.talentLoadoutsMode = savedMode
                    end
                    self.selectedAddons[addon.folder] = true
                    self.explicitTlxOptOut = false
                else
                    self.talentLoadoutsMode = "optout"
                    self.selectedAddons[addon.folder] = false
                    self.explicitTlxOptOut = false
                end
            else
                self.selectedAddons[addon.folder] = (isInstalled and ns.HasProfileUpdate(addon.folder)) and true or false
            end
        end
    end
    self:SaveSelections()
    self:Refresh()
end

-------------------------------------------------------------------------------
-- In-Window Status Strip (S3: refusals & notices across all tabs)
-------------------------------------------------------------------------------
local function IsCombatRefusalMessage(msg)
    if type(msg) ~= "string" or msg == "" then return false end
    local loc = L["Leave combat first."]
    if type(loc) == "string" and loc ~= "" and msg == loc then return true end
    if msg == "Leave combat first." then return true end
    return string.find(string.lower(msg), "combat", 1, true) ~= nil
end

local function HasPendingCombatStatus(self)
    local rawShared = ns.GetSetupStatus and ns.GetSetupStatus() or nil
    if rawShared ~= nil and IsCombatRefusalMessage(NormalizeStatusEntry(rawShared)) then
        return true
    end
    if self.localStatus and (self.localStatus.isCombat or IsCombatRefusalMessage(self.localStatus.msg)) then
        return true
    end
    if self.dismissedStatusSig ~= nil and IsCombatRefusalMessage(self.dismissedStatusSig) then
        return true
    end
    return false
end

local function SyncCombatRegenEvent(self)
    local f = self.frame
    if not f then return end
    local needEvent = (f.IsShown and f:IsShown()) or HasPendingCombatStatus(self)
    if needEvent then
        if f.RegisterEvent then f:RegisterEvent("PLAYER_REGEN_ENABLED") end
    else
        if f.UnregisterEvent then f:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    end
end

function UI:SetStatus(msg, level)
    if type(self) == "string" then
        level = msg
        msg = self
        self = UI
    end
    self = self or UI
    if type(msg) == "string" and msg ~= "" then
        self.localStatus = {
            msg = msg,
            level = STATUS_STYLES[level] and level or "warn",
            isCombat = IsCombatRefusalMessage(msg),
        }
        self.dismissedStatusSig = nil
    else
        self.localStatus = nil
    end
    SyncCombatRegenEvent(self)
    self:UpdateStatusStrip()
end

local function ClearSharedSetupStatus()
    if ns.ClearSetupStatus then
        ns.ClearSetupStatus()
    elseif ns.SetSetupStatus then
        ns.SetSetupStatus(nil)
    end
end

local function GetEditModeNoticeInfo()
    local notices = ns.GetEditModeNotices and ns.GetEditModeNotices()
    if type(notices) ~= "table" or #notices == 0 then
        return nil, nil
    end
    if #notices == 1 then
        local first = notices[1]
        if type(first) == "string" and first ~= "" then
            return first, notices
        end
        return nil, nil
    end
    local valid = {}
    for i = 1, #notices do
        local n = notices[i]
        if type(n) == "string" and n ~= "" then
            valid[#valid + 1] = n
        end
    end
    if #valid == 0 then return nil, nil end
    return table.concat(valid, "\n"), valid
end

function UI:ClearStatus()
    self = self or UI
    self.localStatus = nil
    self.dismissedStatusSig = nil
    ClearSharedSetupStatus()
    self:UpdateStatusStrip()
end

function UI:DismissStatus()
    self = self or UI
    local strip = (self.frame and self.frame.statusStrip) or self.statusStrip
    if strip and strip.currentEditModeSig then
        self.dismissedEditModeSig = strip.currentEditModeSig
    end
    local primarySig = strip and strip.currentPrimarySig or nil
    self.localStatus = nil
    ClearSharedSetupStatus()
    self.dismissedStatusSig = primarySig
    self:UpdateStatusStrip()
end

function UI:OnCombatEnded()
    self = self or UI
    local clearedCombat = false
    local rawShared = ns.GetSetupStatus and ns.GetSetupStatus() or nil
    if rawShared ~= nil then
        local sharedMsg = NormalizeStatusEntry(rawShared)
        if IsCombatRefusalMessage(sharedMsg) then
            ClearSharedSetupStatus()
            clearedCombat = true
        end
    end
    if self.localStatus and (self.localStatus.isCombat or IsCombatRefusalMessage(self.localStatus.msg)) then
        self.localStatus = nil
        clearedCombat = true
    end
    if self.dismissedStatusSig ~= nil and IsCombatRefusalMessage(self.dismissedStatusSig) then
        self.dismissedStatusSig = nil
        clearedCombat = true
    end
    local f = self.frame
    if f then
        if f:IsShown() then
            self:UpdateCombatControls()
        else
            if f.UnregisterEvent then
                f:UnregisterEvent("PLAYER_REGEN_ENABLED")
            end
            if clearedCombat then
                self:UpdateStatusStrip()
            end
        end
    end
end

function UI:UpdateStatusStrip()
    self = self or UI
    local f = self.frame
    local strip = (f and f.statusStrip) or self.statusStrip
    if not (f and strip) then return end

    local msg, level
    local isHardLockout = false
    if ns.GetSetupStatus then
        msg, level = NormalizeStatusEntry(ns.GetSetupStatus())
    end
    if not msg and self.localStatus then
        msg, level = NormalizeStatusEntry(self.localStatus)
    end
    if not msg and ns.CanRun then
        local canOk, canWhy = ns.CanRun()
        if not canOk and type(canWhy) == "string" and canWhy ~= "" then
            msg, level = canWhy, "error"
            isHardLockout = true
        end
    end

    local primarySig = msg and ((level or "warn") .. "|" .. msg) or nil
    if primarySig and self.dismissedStatusSig and primarySig == self.dismissedStatusSig then
        msg, level, primarySig = nil, nil, nil
        isHardLockout = false
    end

    local editModeSig, editModeList = GetEditModeNoticeInfo()
    local showEditMode = (editModeSig ~= nil) and (editModeSig ~= self.dismissedEditModeSig)
    if showEditMode and editModeList then
        if not msg and #editModeList == 1 then
            msg, level = editModeList[1], "warn"
            isHardLockout = false
        else
            local extra = {}
            for i = 1, #editModeList do
                local n = editModeList[i]
                if not msg or not string.find(msg, n, 1, true) then
                    extra[#extra + 1] = n
                end
            end
            if #extra > 0 then
                local joined = (#extra == 1) and extra[1] or table.concat(extra, "\n")
                if msg then
                    msg = msg .. "\n" .. joined
                    if (LEVEL_RANK[level] or 0) < LEVEL_RANK.warn then
                        level = "warn"
                    end
                else
                    msg, level = joined, "warn"
                end
                isHardLockout = false
            end
        end
    end

    local sig
    if not msg then
        sig = nil
    elseif (level == nil or level == "warn") and strip.currentSig ~= nil
        and strip.level == "warn" and strip.rawMessage == msg then
        sig = strip.currentSig
    else
        sig = (level or "warn") .. "|" .. msg
    end
    if not msg then
        if strip.currentSig ~= nil or (strip.IsShown and strip:IsShown()) then
            strip.currentSig = nil
            strip.currentPrimarySig = nil
            strip.currentEditModeSig = nil
            strip.rawMessage = nil
            strip.level = nil
            strip._isHardLockout = nil
            if strip.text then strip.text:SetText("") end
            strip:Hide()
            UI:PlaceBody(0)
        end
        return
    end

    if strip.currentSig == sig and strip._isHardLockout == isHardLockout
        and strip.IsShown and strip:IsShown() then
        return
    end

    local style = STATUS_STYLES[level] or STATUS_STYLES.warn
    strip.currentSig = sig
    strip.currentPrimarySig = primarySig
    strip.currentEditModeSig = showEditMode and editModeSig or nil
    strip.rawMessage = msg
    strip.level = level
    strip._isHardLockout = isHardLockout

    local _, nlCount = msg:gsub("\n", "")
    local stripH = (nlCount > 0 or #msg > 95) and 42 or 28
    strip:SetHeight(stripH)
    local wellFill = rawget(strip, "_wellFill")
    if wellFill and wellFill.SetColorTexture then
        wellFill:SetColorTexture(style.bg[1], style.bg[2], style.bg[3], style.bg[4])
    end
    if strip.SetBackdropColor then
        strip:SetBackdropColor(0, 0, 0, 0)
    end
    if strip.SetBackdropBorderColor then
        strip:SetBackdropBorderColor(style.border[1], style.border[2], style.border[3], style.border[4])
    end
    if strip.accentBar then
        strip.accentBar:SetColorTexture(style.bar[1], style.bar[2], style.bar[3], style.bar[4])
    end
    if strip.dismissBtn then
        strip.dismissBtn:SetShown(not isHardLockout)
    end
    if strip.text then
        strip.text:SetText("|c" .. style.hex .. msg .. "|r")
        if strip.text.SetTextColor then
            strip.text:SetTextColor(style.color[1], style.color[2], style.color[3], style.color[4])
        end
    end
    strip:Show()
    UI:PlaceBody(stripH + 8)
end

ns.OnSetupStatusChanged = function()
    UI.dismissedStatusSig = nil
    if ns.GetSetupStatus and ns.GetSetupStatus() ~= nil then
        UI.localStatus = nil
    end
    if UI.frame then
        SyncCombatRegenEvent(UI)
        UI:UpdateStatusStrip()
    end
end

local function CaptureActionResult(self, ok, reason)
    local hasShared = (ns.GetSetupStatus and NormalizeStatusEntry(ns.GetSetupStatus()) ~= nil)
    if not hasShared then
        if ok == false and type(reason) == "string" and reason ~= "" then
            self.localStatus = {
                msg = reason,
                level = "error",
                isCombat = IsCombatRefusalMessage(reason),
            }
        elseif ok == true and reason == "reloading_to_load_addons" then
            self.localStatus = {
                msg = L["Enabling disabled addons and reloading to finish install..."]
                    or "Enabling disabled addons and reloading to finish install...",
                level = "ok",
            }
        elseif ok == true and type(reason) == "string" and reason ~= "" then
            self.localStatus = { msg = reason, level = "ok" }
        elseif ok == nil and ns.CanRun then
            local canOk, canWhy = ns.CanRun()
            if not canOk and type(canWhy) == "string" and canWhy ~= "" then
                self.localStatus = {
                    msg = canWhy,
                    level = "error",
                    isCombat = IsCombatRefusalMessage(canWhy),
                }
            end
        end
    end
    SyncCombatRegenEvent(self)
    self:UpdateStatusStrip()
end

-------------------------------------------------------------------------------
-- Action Dispatchers
-------------------------------------------------------------------------------
function UI:DoInstall()
    self = self or UI
    self.localStatus = nil
    self.dismissedStatusSig = nil
    ClearSharedSetupStatus()
    local tlxMode = IsForeverClient() and "optout" or (self.talentLoadoutsMode or "optout")
    if tlxMode ~= "additive" and tlxMode ~= "overwrite" then
        tlxMode = "optout"
    end
    if self.selectedAddons then
        self.selectedAddons["TalentLoadoutsEx"] = (tlxMode ~= "optout")
    end
    local isProfileUpdate = (self.isProfileUpdateFlow == true)
    local defaultSys = not isProfileUpdate
    local cvarsOn = ReadCheck(self.optCVars, defaultSys)
    local graphicsCVarsOn = ReadCheck(self.optGraphicsCVars, false)
    local soundCVarsOn = ReadCheck(self.optSoundCVars, false)
    local editModeOn = ReadCheck(self.optEditMode, defaultSys)
    local rogueOn = IsPlayerRogue() and ReadCheck(self.optRogue, false) or false
    local profileUpdateOnly = isProfileUpdate
        and (not cvarsOn) and (not graphicsCVarsOn) and (not soundCVarsOn)
        and (not editModeOn) and (not rogueOn)
    local explicitOptOut = (tlxMode == "optout") and (self.explicitTlxOptOut == true)
    local options = {
        cvars = cvarsOn,
        graphicsCVars = graphicsCVarsOn,
        soundCVars = soundCVarsOn,
        editMode = editModeOn,
        rogue = rogueOn,
        talentLoadoutsMode = (tlxMode ~= "optout" or explicitOptOut) and tlxMode or nil,
        explicitTalentLoadoutsOptOut = explicitOptOut and true or false,
        profileUpdateOnly = profileUpdateOnly or nil,
    }
    local targetMode = isProfileUpdate and "reload" or self.targetMode
    if ns.Install then
        local called, ok, reason = pcall(ns.Install, self.selectedAddons, options, targetMode)
        if not called then
            local err = tostring(ok)
            if ns.Log then ns.Log("install", "install errored: %s", err) end
            ok, reason = false, string_format(L["Install could not finish (%s)."], err)
        end
        if ok == true then
            self.reopenParent = false
            if ns.MarkCharacterSeen then
                ns.MarkCharacterSeen()
            end
        end
        if IsAccountInstalled() and ns.SetOnboardingState then
            ns.SetOnboardingState("pack_installed")
        end
        CaptureActionResult(self, ok, reason)
        return ok, reason
    end
    self:UpdateStatusStrip()
end

function UI:DoApply()
    self = self or UI
    self.localStatus = nil
    self.dismissedStatusSig = nil
    ClearSharedSetupStatus()
    local options = {
        cvars = ReadCheck(self.optCVars, true),
        graphicsCVars = ReadCheck(self.optGraphicsCVars, false),
        soundCVars = ReadCheck(self.optSoundCVars, false),
        editMode = ReadCheck(self.optEditMode, true),
        rogue = IsPlayerRogue() and ReadCheck(self.optRogue, true) or false,
    }
    if ns.ApplyCharacter then
        local called, ok, reason = pcall(ns.ApplyCharacter, self.selectedAddons, options, self.targetMode)
        if not called then
            local err = tostring(ok)
            if ns.Log then ns.Log("install", "apply errored: %s", err) end
            ok, reason = false, string_format(L["Apply could not finish (%s)."] or "Apply could not finish (%s).", err)
        end
        if ok == true then
            self.reopenParent = false
            if ns.MarkCharacterSeen then
                ns.MarkCharacterSeen()
            end
        end
        CaptureActionResult(self, ok, reason)
        return ok, reason
    end
    self:UpdateStatusStrip()
end

function UI:DoRestore()
    self = self or UI
    self.localStatus = nil
    self.dismissedStatusSig = nil
    ClearSharedSetupStatus()
    if ns.Restore then
        local called, ok, reason = pcall(ns.Restore)
        if not called then
            local err = tostring(ok)
            if ns.Log then ns.Log("install", "restore errored: %s", err) end
            ok, reason = false, string_format(L["Restore could not finish (%s)."] or "Restore could not finish (%s).", err)
        end
        if ok == true then
            self.reopenParent = false
        end
        CaptureActionResult(self, ok, reason)
        return ok, reason
    end
    self:UpdateStatusStrip()
end

-------------------------------------------------------------------------------
-- Identity, Install State & Confirmation Helpers
-------------------------------------------------------------------------------
local function CurrentCharKey()
    if ns.CharKey then return ns.CharKey() end
    if ns.DashKey then return ns.DashKey() end
    local name, realm
    if UnitFullName then
        name, realm = UnitFullName("player")
    end
    return (name or (UnitName and UnitName("player")) or "?") .. "-" .. (realm or (GetRealmName and GetRealmName()) or "?")
end

function UI:AskConfirm(text, onAccept, tall)
    if type(self) == "string" then
        tall = onAccept
        onAccept = text
        text = self
        self = UI
    end
    self = self or UI
    local f = self.frame
    local confirm = (f and f.confirm) or self.confirm
    if confirm and confirm.text then
        confirm:SetSize(460, tall and 190 or 145)
        confirm.text:SetText(text or "")
        confirm.onAccept = onAccept
        if confirm.SetFrameLevel then confirm:SetFrameLevel(220) end
        confirm:Show()
        if confirm.Raise then confirm:Raise() end
        return
    end
    if onAccept then onAccept() end
end

local function AskConfirm(text, onAccept, tall)
    return UI:AskConfirm(text, onAccept, tall)
end

-------------------------------------------------------------------------------
-- URL Dialog (Copyable Download Link Modal)
-------------------------------------------------------------------------------
function UI:ShowURLPopup(addonTitle, url, maybeUrl)
    if type(self) ~= "table" then
        if maybeUrl ~= nil then
            url = maybeUrl
        else
            url = addonTitle
            addonTitle = self
        end
        self = UI
    end
    self = self or UI

    local box = self.urlDialog or UI.urlDialog
    if not box and CreateFrame then
        local PAL = GetPalette()
        local t = ComputeTiers()

        box = CreateFrame("Frame", "NemUISetupURLDialog", UIParent, "BackdropTemplate")
        box:SetSize(480, 196)
        box:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        if box.SetToplevel then box:SetToplevel(true) end
        if box.SetFrameLevel then box:SetFrameLevel(220) end
        box:EnableMouse(true)
        box:SetMovable(true)
        if box.RegisterForDrag then
            box:RegisterForDrag("LeftButton")
            box:SetScript("OnDragStart", box.StartMoving)
            box:SetScript("OnDragStop", box.StopMovingOrSizing)
        end
        if box.SetClampedToScreen then box:SetClampedToScreen(true) end

        if box.SetBackdrop then
            box:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                tile = false, edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            box:SetBackdropColor(0.031, 0.047, 0.078, 1.00)
            box:SetBackdropBorderColor(t.r, t.g, t.b, 0.65)
        end
        if UISpecialFrames and type(UISpecialFrames) == "table" then
            tinsert(UISpecialFrames, "NemUISetupURLDialog")
        end

        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -14)
        box.title:SetTextColor(1, 1, 1, 1)
        Reface(box.title, 14, "OUTLINE")

        box.help = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.help:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -4)
        box.help:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        box.help:SetText(L["Press Ctrl+C to copy. Click either field to select all."] or "Press Ctrl+C to copy. Click either field to select all.")
        Reface(box.help, 10.5)

        local function MakeRecessedEdit(anchorTo, yOff)
            local eb = CreateFrame("EditBox", nil, box, "BackdropTemplate")
            eb:SetSize(448, 24)
            eb:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, yOff)
            eb:SetAutoFocus(false)
            if eb.SetTextInsets then eb:SetTextInsets(8, 8, 0, 0) end
            if eb.SetTextColor then eb:SetTextColor(1, 1, 1, 1) end
            Reface(eb, 11)
            ApplyBackdrop(eb, PAL.BG_WELL, 0.60, 0.72, 0.88, 0.16)
            eb._focused = false
            eb._hovered = false
            local function PaintBorder()
                if not eb.SetBackdropBorderColor then return end
                if eb._focused or eb._hovered then
                    local ti = ComputeTiers()
                    eb:SetBackdropBorderColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
                else
                    eb:SetBackdropBorderColor(0.60, 0.72, 0.88, 0.16)
                end
            end
            eb:SetScript("OnEditFocusGained", function(s)
                s._focused = true
                PaintBorder()
                if s.HighlightText then s:HighlightText() end
            end)
            eb:SetScript("OnEditFocusLost", function(s)
                s._focused = false
                PaintBorder()
            end)
            eb:SetScript("OnEnter", function(s)
                s._hovered = true
                PaintBorder()
            end)
            eb:SetScript("OnLeave", function(s)
                s._hovered = false
                PaintBorder()
            end)
            eb:SetScript("OnMouseUp", function(s)
                if s.HighlightText then s:HighlightText() end
            end)
            eb:SetScript("OnEscapePressed", function() box:Hide() end)
            return eb
        end

        box.nameLabel = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.nameLabel:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", 0, -12)
        box.nameLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        box.nameLabel:SetText(string.upper(L["Addon Name"] or "Addon Name"))
        Reface(box.nameLabel, 10)

        local nameEdit = MakeRecessedEdit(box.nameLabel, -4)
        box.nameEdit = nameEdit
        AttachCopiedFeedback(box, nameEdit)

        box.urlLabel = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.urlLabel:SetPoint("TOPLEFT", nameEdit, "BOTTOMLEFT", 0, -10)
        box.urlLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        box.urlLabel:SetText(string.upper(L["Download URL"] or "Download URL"))
        Reface(box.urlLabel, 10)

        local urlEdit = MakeRecessedEdit(box.urlLabel, -4)
        box.edit = urlEdit
        AttachCopiedFeedback(box, urlEdit)

        nameEdit:SetScript("OnTabPressed", function()
            if urlEdit.SetFocus then urlEdit:SetFocus() end
            if urlEdit.HighlightText then urlEdit:HighlightText() end
        end)
        urlEdit:SetScript("OnTabPressed", function()
            if nameEdit.SetFocus then nameEdit:SetFocus() end
            if nameEdit.HighlightText then nameEdit:HighlightText() end
        end)

        local close = CreateFlatButton(box, 84, 24, L["Close"] or "Close", 11)
        close:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -16, 12)
        close:SetScript("OnClick", function() box:Hide() end)
        box.closeBtn = close

        self.urlDialog = box
        UI.urlDialog = box
    end

    if box then
        local t = ComputeTiers()
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(t.r, t.g, t.b, 0.65)
        end
        if box.nameLabel and box.nameLabel.SetTextColor then
            box.nameLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        end
        if box.urlLabel and box.urlLabel.SetTextColor then
            box.urlLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        end
        local titleStr = addonTitle or ""
        if box.title then box.title:SetText(titleStr) end
        if box.nameEdit then box.nameEdit:SetText(titleStr) end
        if box.edit then box.edit:SetText(url or "") end
        box:Show()
        if box.Raise then box:Raise() end
        if titleStr ~= "" and box.nameEdit then
            if box.nameEdit.SetFocus then box.nameEdit:SetFocus() end
            if box.nameEdit.HighlightText then box.nameEdit:HighlightText() end
        elseif box.edit then
            if box.edit.SetFocus then box.edit:SetFocus() end
            if box.edit.HighlightText then box.edit:HighlightText() end
        end
    end
end

local function EscapeJsonString(str)
    return (tostring(str or ""):gsub("\\", "\\\\"):gsub('"', '\\"'))
end

--- Build a WowUp-CF compatible JSON import string for addons in UI.ALL_ADDONS.
--- @param onlyMissing boolean|nil When true (default), include only addons with state == "missing".
--- @return string|nil jsonStr, number count
function UI:BuildWowUpImportString(onlyMissing)
    if onlyMissing == nil then onlyMissing = true end
    local seen = {}
    local entries = {}
    for _, addon in ipairs(UI.ALL_ADDONS or {}) do
        local url = addon and addon.url
        local cfId = type(url) == "string" and url:match("curseforge%.com/projects/(%d+)")
        if cfId and not seen[cfId] then
            local include = true
            if onlyMissing then
                include = (ns.AddonState and ns.AddonState(addon.folder) == "missing") or false
            end
            if include then
                seen[cfId] = true
                local name = EscapeJsonString(addon.title or addon.folder or "")
                entries[#entries + 1] = string_format(
                    '{"id":"%s","name":"%s","provider_name":"Curse"}',
                    cfId, name
                )
            end
        end
    end
    local count = #entries
    if count == 0 then
        return nil, 0
    end
    local clientType = (ns.Data and ns.Data.meta and ns.Data.meta.channel == "forever")
        and "Forever" or "Retail"
    local jsonStr = '{"collection_name":"NemUI_Missing","client_type":"' .. clientType .. '","addons":['
        .. table.concat(entries, ",") .. "]}"
    return jsonStr, count
end

function UI:UpdateWowUpImportButton()
    self = self or UI
    local btn = self.btnWowUpImport
    local div = self.wowUpDivider
    if not btn then return 0 end
    local _, missingCount = self:BuildWowUpImportString(true)
    if missingCount > 0 then
        local label = string_format(L["Copy WowUp Import (%d)"] or "Copy WowUp Import (%d)", missingCount)
        if btn.SetText then btn:SetText(label) end
        local textW = (btn.label and btn.label.GetStringWidth and btn.label:GetStringWidth()) or 0
        btn:SetWidth(math_max(188, math_floor(textW + 24)))
        if div then div:Show() end
        btn:Show()
    else
        btn:Hide()
        if div then div:Hide() end
    end
    return missingCount
end

-------------------------------------------------------------------------------
-- WowUp-CF Import Dialog (Copyable Missing-Addon JSON Modal)
-------------------------------------------------------------------------------
function UI:ShowWowUpImportDialog()
    self = self or UI
    local jsonStr, missingCount = self:BuildWowUpImportString(true)
    if not jsonStr or missingCount == 0 then
        local existing = self.wowUpDialog or UI.wowUpDialog
        if existing and existing.Hide then existing:Hide() end
        return false
    end

    local box = self.wowUpDialog or UI.wowUpDialog
    if not box and CreateFrame then
        local PAL = GetPalette()
        local t = ComputeTiers()

        box = CreateFrame("Frame", "NemUISetupWowUpDialog", UIParent, "BackdropTemplate")
        box:SetSize(520, 244)
        box:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        if box.SetToplevel then box:SetToplevel(true) end
        if box.SetFrameLevel then box:SetFrameLevel(220) end
        box:EnableMouse(true)
        box:SetMovable(true)
        if box.RegisterForDrag then
            box:RegisterForDrag("LeftButton")
            box:SetScript("OnDragStart", box.StartMoving)
            box:SetScript("OnDragStop", box.StopMovingOrSizing)
        end
        if box.SetClampedToScreen then box:SetClampedToScreen(true) end

        if box.SetBackdrop then
            box:SetBackdrop(FLAT_BACKDROP)
            box:SetBackdropColor(0.031, 0.047, 0.078, 1.00)
            box:SetBackdropBorderColor(t.r, t.g, t.b, 0.65)
        end
        if UISpecialFrames and type(UISpecialFrames) == "table" then
            tinsert(UISpecialFrames, "NemUISetupWowUpDialog")
        end

        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -14)
        box.title:SetTextColor(1, 1, 1, 1)
        Reface(box.title, 14, "OUTLINE")

        box.help = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.help:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -6)
        box.help:SetWidth(488)
        if box.help.SetJustifyH then box.help:SetJustifyH("LEFT") end
        if box.help.SetWordWrap then box.help:SetWordWrap(true) end
        box.help:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        box.help:SetText(
            L["Press Ctrl+C to copy. In WowUp-CF, open My Addons -> ... -> Import/Export Addons -> Import, paste this string, and install all missing addons in parallel."]
            or "Press Ctrl+C to copy. In WowUp-CF, open My Addons -> ... -> Import/Export Addons -> Import, paste this string, and install all missing addons in parallel."
        )
        Reface(box.help, 10.5)

        box.fieldLabel = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.fieldLabel:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", 0, -10)
        box.fieldLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        box.fieldLabel:SetText(string.upper(L["IMPORT STRING (JSON)"] or "IMPORT STRING (JSON)"))
        Reface(box.fieldLabel, 10)

        local well = CreateFrame("Frame", nil, box, "BackdropTemplate")
        well:SetSize(488, 96)
        well:SetPoint("TOPLEFT", box.fieldLabel, "BOTTOMLEFT", 0, -4)
        ApplyBackdrop(well, PAL.BG_WELL, 0.60, 0.72, 0.88, 0.16)
        well._focused = false
        well._hovered = false
        local function PaintWellBorder()
            if not well.SetBackdropBorderColor then return end
            if well._focused or well._hovered then
                local ti = ComputeTiers()
                well:SetBackdropBorderColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
            else
                well:SetBackdropBorderColor(0.60, 0.72, 0.88, 0.16)
            end
        end
        well._paintBorder = PaintWellBorder

        local scroll = CreateFrame("ScrollFrame", nil, well)
        scroll:SetPoint("TOPLEFT", well, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -4, 4)

        local eb = CreateFrame("EditBox", nil, scroll)
        if eb.SetMultiLine then eb:SetMultiLine(true) end
        eb:SetAutoFocus(false)
        eb:SetWidth(464)
        if eb.SetTextInsets then eb:SetTextInsets(8, 8, 8, 8) end
        if eb.SetTextColor then eb:SetTextColor(1, 1, 1, 1) end
        Reface(eb, 10.5)
        if scroll.SetScrollChild then scroll:SetScrollChild(eb) end

        eb:SetScript("OnTextChanged", function(s, isUserInput)
            if isUserInput and box._payload ~= nil then
                s:SetText(box._payload)
                if s.HighlightText then s:HighlightText() end
            end
        end)
        eb:SetScript("OnEditFocusGained", function(s)
            well._focused = true
            PaintWellBorder()
            if s.HighlightText then s:HighlightText() end
        end)
        eb:SetScript("OnEditFocusLost", function()
            well._focused = false
            PaintWellBorder()
        end)
        eb:SetScript("OnEnter", function()
            well._hovered = true
            PaintWellBorder()
        end)
        eb:SetScript("OnLeave", function()
            well._hovered = false
            PaintWellBorder()
        end)
        eb:SetScript("OnMouseUp", function(s)
            if s.HighlightText then s:HighlightText() end
        end)
        eb:SetScript("OnEscapePressed", function() box:Hide() end)

        well:EnableMouse(true)
        well:SetScript("OnEnter", function()
            well._hovered = true
            PaintWellBorder()
        end)
        well:SetScript("OnLeave", function()
            well._hovered = false
            PaintWellBorder()
        end)
        well:SetScript("OnMouseDown", function()
            if eb.SetFocus then eb:SetFocus() end
            if eb.HighlightText then eb:HighlightText() end
        end)

        AttachCopiedFeedback(box, eb)

        local close = CreateFlatButton(box, 84, 24, L["Close"] or "Close", 11)
        close:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -16, 12)
        close:SetScript("OnClick", function() box:Hide() end)
        box.closeBtn = close

        local selectAll = CreateFlatButton(box, 96, 24, L["Select All"] or "Select All", 11)
        selectAll:SetPoint("RIGHT", close, "LEFT", -8, 0)
        selectAll:SetScript("OnClick", function()
            if eb.SetFocus then eb:SetFocus() end
            if eb.HighlightText then eb:HighlightText() end
        end)
        box.selectAllBtn = selectAll

        box.well = well
        box.scroll = scroll
        box.edit = eb

        self.wowUpDialog = box
        UI.wowUpDialog = box
    end

    if box then
        local t = ComputeTiers()
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(t.r, t.g, t.b, 0.65)
        end
        if box.fieldLabel and box.fieldLabel.SetTextColor then
            box.fieldLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        end
        if box.well and box.well._paintBorder then
            box.well._paintBorder()
        end
        box._payload = jsonStr
        if box.title then
            box.title:SetText(string_format(
                L["WowUp-CF Import String (%d Missing)"] or "WowUp-CF Import String (%d Missing)",
                missingCount
            ))
        end
        if box.edit then
            box.edit:SetText(jsonStr)
        end
        box:Show()
        if box.Raise then box:Raise() end
        if box.edit then
            if box.edit.SetFocus then box.edit:SetFocus() end
            if box.edit.HighlightText then box.edit:HighlightText() end
        end
    end
    return true
end

-------------------------------------------------------------------------------
-- Wizard Layout Constants
-------------------------------------------------------------------------------
local STEP_COUNT  = 4
local STEP_SHORT  = { "Welcome", "Profiles", "System", "Review" }
local BODY_TOP    = -92
local FOOTER_H    = 52
local NO_PROFILE_SECTION = "Also recommended (no profile)"

local function PackAddonSets()
    local pack = ns.Data and ns.Data.addons and ns.Data.addons.NemUISwap
    local entry = pack and pack.account and pack.account.NemUISwapSV
    if type(entry) ~= "table" then return nil end
    local data = entry.data
    if ns.Materialize then
        local ok, mat = pcall(ns.Materialize, data)
        if ok and type(mat) == "table" then data = mat end
    end
    local sets = type(data) == "table" and data.addonSets
    if type(sets) == "table" and type(sets.NemPvE) == "table" and type(sets.NemPvP) == "table" then
        return sets
    end
    return nil
end

--- Which mode turns this addon on: read from the pack's addon sets, else from its catalog tab.
local function ModeTag(d, sets)
    local inPvE, inPvP
    if sets then
        inPvE = sets.NemPvE[d.folder] == true
        inPvP = sets.NemPvP[d.folder] == true
    end
    if not inPvE and not inPvP then
        inPvE = d.tab ~= "pvp"
        inPvP = d.tab ~= "pve"
    end
    if inPvE and inPvP then return L["PvE + PvP"] end
    if inPvE then return L["PvE only"] end
    return L["PvP only"]
end

local function CountCVars()
    local cvars = ns.Data and ns.Data.meta and ns.Data.meta.cvars
    local n = 0
    if type(cvars) == "table" then
        for _ in pairs(cvars) do n = n + 1 end
    end
    return n
end

local function CountOrderedCVars(field)
    local list = ns.Data and ns.Data.meta and ns.Data.meta[field]
    if type(list) == "table" then
        return #list
    end
    return 0
end

local function CountGraphicsCVars()
    return CountOrderedCVars("graphicsCVars")
end

local function CountSoundCVars()
    return CountOrderedCVars("soundCVars")
end

local function EditModeReady()
    if ns.IsEditModeLayoutsReady then
        local ok, ready = pcall(ns.IsEditModeLayoutsReady)
        return ok and ready and true or false
    end
    return true
end

-- E3 / R4-4: Suite checkbox delegating to NemFramework UI.CreateCheckbox (#060910 recessed well, class ADD fill + crisp tick)
local function MakeFlatCheckBox(parent, size)
    size = size or 16
    if ns.UI and ns.UI.CreateCheckbox then
        local cb = ns.UI.CreateCheckbox(parent, {
            size   = size,
            width  = size,
            height = size,
            theme  = GetClassTheme,
        })
        cb.isSuiteCheckbox = true
        local origSetChecked = cb.SetChecked
        cb.SetChecked = function(s, v)
            if origSetChecked then origSetChecked(s, v and true or false) end
            if s.PaintTheme then s:PaintTheme() end
        end
        local origSetEnabled = cb.SetEnabled
        cb.SetEnabled = function(s, v)
            local en = v and true or false
            if origSetEnabled then origSetEnabled(s, en) end
            if s.SetAlpha then s:SetAlpha(en and 1 or 0.45) end
            if s.PaintTheme then s:PaintTheme() end
        end
        cb.Repaint = function()
            if cb.PaintTheme then cb:PaintTheme() end
        end
        return cb
    end
    local PAL = GetPalette()
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(size, size)
    ApplyBackdrop(cb, { 0, 0, 0, 0 }, PAL.BORDER_INPUT[1], PAL.BORDER_INPUT[2],
        PAL.BORDER_INPUT[3], PAL.BORDER_INPUT[4])
    ApplyRecessedWell(cb)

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
            if cb.SetBackdropBorderColor then cb:SetBackdropBorderColor(1, 1, 1, 0.06) end
            glyph:SetShown(checked)
            glyph:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.65)
            return
        end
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
                    cb:SetBackdropBorderColor(PAL.BORDER_INPUT[1], PAL.BORDER_INPUT[2],
                        PAL.BORDER_INPUT[3], PAL.BORDER_INPUT[4])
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

-- M4: Circular radio control using nem-kit (2,2) radio-dot ring + dark cavity + glowing class dot
-- Zero square checkbox border; matches NemFramework v3.5 PanelMixin:RadioButton.
local function MakeRadio(parent, label, fontSize)
    local PAL = GetPalette()
    local sz = 16
    local rb = CreateFrame("CheckButton", nil, parent)
    rb:SetSize(sz, sz)
    rb.isCircularRadio = true

    local halo = rb:CreateTexture(nil, "BACKGROUND", nil, 0)
    halo:SetSize(sz + 8, sz + 8)
    halo:SetPoint("CENTER", rb, "CENTER", 0, 0)
    if halo.SetTexture then halo:SetTexture(GLOW_TEX) end
    SetAdditiveSafe(halo)
    DisablePixelSnap(halo)
    halo:Hide()
    rb.halo = halo

    local outerRing = MakeKitIcon(rb, "radio-dot", sz, "ARTWORK")
    outerRing:SetPoint("CENTER", rb, "CENTER", 0, 0)
    rb.ring = outerRing

    local cavity = MakeKitIcon(rb, "radio-dot", math_max(8, sz - 3), "ARTWORK")
    if cavity.SetDrawLayer then cavity:SetDrawLayer("ARTWORK", 1) end
    cavity:SetPoint("CENTER", rb, "CENTER", 0, 0)
    cavity:SetVertexColor(PAL.BG_WELL[1], PAL.BG_WELL[2], PAL.BG_WELL[3], 1)
    rb.cavity = cavity

    local dot = MakeKitIcon(rb, "radio-dot", math_max(5, math_floor(sz * 0.44)), "OVERLAY")
    dot:SetPoint("CENTER", rb, "CENTER", 0, 0)
    dot:Hide()
    rb.dot = dot

    local hovered = false
    local function Paint()
        local t = ComputeTiers()
        local checked = rb:GetChecked() and true or false
        if checked then
            outerRing:SetVertexColor(t.lr, t.lg, t.lb, 0.95)
            dot:SetVertexColor(t.lr, t.lg, t.lb, 1.0)
            dot:Show()
            if halo.SetVertexColor then
                halo:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.30 * t.k, 0.18, 0.42))
            end
            halo:Show()
            if rb.text then rb.text:SetTextColor(1, 1, 1, 1) end
        else
            outerRing:SetVertexColor(1, 1, 1, hovered and 0.48 or 0.26)
            dot:Hide()
            halo:Hide()
            if rb.text then
                if hovered then
                    rb.text:SetTextColor(1, 1, 1, 1)
                else
                    rb.text:SetTextColor(0.88, 0.91, 0.96, 1)
                end
            end
        end
    end

    local origSetChecked = rb.SetChecked
    rb.SetChecked = function(s, v)
        if origSetChecked then origSetChecked(s, v and true or false) end
        Paint()
    end
    rb:SetScript("OnEnter", function() hovered = true; Paint() end)
    rb:SetScript("OnLeave", function() hovered = false; Paint() end)
    rb.Repaint = Paint

    rb.text = rb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    rb.text:SetPoint("LEFT", rb, "RIGHT", 8, 0)
    rb.text:SetText(label)
    rb.text:SetTextColor(1, 1, 1, 1)
    Reface(rb.text, fontSize or 12, "")
    Paint()
    return rb
end

local function MakeText(parent, size, flags, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    Reface(fs, size or 11, flags or "")
    return fs
end

-- E3: Machined 28px card header strip (#1A253B -> #141D2E + 1px divider + 2px left class bar + 170x28 class ADD bleed)
local function MakeSectionHeading(parent, text)
    local PAL = GetPalette()
    local head = CreateFrame("Frame", nil, parent)
    head:SetHeight(28)

    local bgTop = PAL.BG_CARD_HEADER or { 0.102, 0.145, 0.231, 1.00 }
    local bgBot = PAL.BG_CARD or { 0.078, 0.114, 0.180, 1.00 }
    local strip = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    strip:SetAllPoints(true)
    SetGradientSafe(strip, "VERTICAL",
        bgBot[1], bgBot[2], bgBot[3], 1.00,
        bgTop[1], bgTop[2], bgTop[3], 1.00)
    head.headerStrip = strip

    local bleed = head:CreateTexture(nil, "ARTWORK", nil, 0)
    bleed:SetSize(170, 28)
    bleed:SetPoint("TOPLEFT", head, "TOPLEFT", 2, 0)
    SetAdditiveSafe(bleed)
    head.headerBleed = bleed

    local tick = head:CreateTexture(nil, "ARTWORK", nil, 2)
    tick:SetWidth(2)
    tick:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
    tick:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 1)

    local fs = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("LEFT", tick, "RIGHT", 10, 0)
    Reface(fs, 11, "")
    fs:SetText(string.upper(text or ""))

    local div = head:CreateTexture(nil, "ARTWORK", nil, 2)
    div:SetHeight(1)
    div:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
    div:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)
    div:SetColorTexture(1, 1, 1, 0.08)
    head.divider = div

    local function PaintHeader()
        local t = ComputeTiers()
        local bleedA = t.cardBleedA or Clamp(0.045 / (t.Y or 0.5), 0.065, 0.13)
        tick:SetColorTexture(t.lr, t.lg, t.lb, 1)
        fs:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        SetGradientSafe(bleed, "HORIZONTAL", t.r, t.g, t.b, bleedA, t.r, t.g, t.b, 0)
        SetAdditiveSafe(bleed)
    end
    PaintHeader()
    head.tick = tick
    head.label = fs
    head.Repaint = PaintHeader
    UI.cardHeaders = UI.cardHeaders or {}
    tinsert(UI.cardHeaders, head)
    return head
end

-- E1: 100% opaque S2 card (#141D2E) + 6px 9-slice drop shadow (0.50) + 1px top specular catchlight
local function MakeCard(parent, leftBarColor)
    local PAL = GetPalette()
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    ApplyBackdrop(card, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    ApplyMachinedPlate(card, PAL.BG_CARD)

    local cardShadow = AttachDropShadow(card, 6)
    if cardShadow and cardShadow.SetVertexColor then
        cardShadow:SetVertexColor(1, 1, 1, 0.50)
    end
    card.dropShadow = cardShadow

    local hl = PAL.HIGHLIGHT_TOP or { 0.70, 0.82, 1.00, 0.20 }
    local topCatchlight = card:CreateTexture(nil, "ARTWORK", nil, 3)
    topCatchlight:SetHeight(1)
    topCatchlight:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    topCatchlight:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
    topCatchlight:SetColorTexture(hl[1], hl[2], hl[3], hl[4] or 0.20)
    card.topCatchlight = topCatchlight

    if leftBarColor then
        local bar = card:CreateTexture(nil, "ARTWORK", nil, 1)
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
        bar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 1, 1)
        bar:SetColorTexture(leftBarColor[1], leftBarColor[2], leftBarColor[3], leftBarColor[4] or 1)
        card.leftBar = bar
    end
    return card
end

-------------------------------------------------------------------------------
-- Profiles Checklist (step 2): one list, every row says which mode uses it
-------------------------------------------------------------------------------
function UI:BuildDisplayList()
    self = (type(self) == "table") and self or UI
    local list = {}
    local function AddSection(titleKey, items, collapsible)
        if #items == 0 then return end
        local expanded = (not collapsible) or self.noProfileExpanded == true
        list[#list + 1] = {
            isHeader = true,
            title = L[titleKey],
            count = #items,
            collapsible = collapsible and true or false,
            expanded = expanded,
        }
        if expanded then
            for _, it in ipairs(items) do
                list[#list + 1] = { isHeader = false, data = it }
            end
        end
    end

    local core, optional, personal, plain = {}, {}, {}, {}
    for _, it in ipairs(self.ALL_ADDONS) do
        local tier = Offered(it) and Tier(it) or nil
        if tier == "core" then core[#core + 1] = it
        elseif tier == "personal" then personal[#personal + 1] = it
        elseif tier then optional[#optional + 1] = it
        else plain[#plain + 1] = it end
    end
    AddSection("Nem UI profiles", core)
    AddSection("Optional profiles", optional)
    AddSection("Nemreaper's personal setup (rings, bars, macros, talent picks)", personal)
    AddSection(NO_PROFILE_SECTION, plain, true)

    self.currentDisplayList = list
    self.modeSets = PackAddonSets()
    local listH = (self.frame and self.frame.listContainer and self.frame.listContainer.GetHeight
        and self.frame.listContainer:GetHeight()) or 0
    local visibleRows = 13
    if type(listH) == "number" and listH > 0 then
        visibleRows = math_max(6, math_floor((listH - LIST_HEADER_H - LIST_INSET * 2) / ROW_HEIGHT))
        if visibleRows > MAX_ROWS then visibleRows = MAX_ROWS end
    end
    self.visibleRows = visibleRows
    local maxScroll = math_max(0, #list - visibleRows)
    if self.scrollBar then
        self.scrollBar:SetMinMaxValues(0, maxScroll)
        if (self.scrollBar:GetValue() or 0) > maxScroll then self.scrollBar:SetValue(maxScroll) end
        if self.scrollBar.SetShown then self.scrollBar:SetShown(maxScroll > 0) end
    end
end

function UI:ToggleNoProfileSection()
    self = (type(self) == "table") and self or UI
    self.noProfileExpanded = not self.noProfileExpanded
    self:BuildDisplayList()
    self:UpdateRowContent(math_floor((self.scrollBar and self.scrollBar:GetValue()) or 0))
end

function UI:BuildRowPool(parent)
    local PAL = GetPalette()
    local t = ComputeTiers()

    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, parent)
        row:SetHeight(ROW_HEIGHT)
        local yOff = LIST_HEADER_H + LIST_INSET + (i - 1) * ROW_HEIGHT
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -yOff)
        row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, -yOff)

        row.stripe = row:CreateTexture(nil, "BACKGROUND")
        row.stripe:SetAllPoints()
        row.stripe:SetColorTexture(1, 1, 1, 0.025)
        row.stripe:Hide()

        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.05)

        row.headerBg = row:CreateTexture(nil, "BACKGROUND")
        row.headerBg:SetAllPoints()
        row.headerBg:SetColorTexture(PAL.BG_CHROME[1], PAL.BG_CHROME[2], PAL.BG_CHROME[3], 0.90)
        row.headerBg:Hide()

        row.headerTick = row:CreateTexture(nil, "ARTWORK")
        row.headerTick:SetSize(2, 11)
        row.headerTick:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.headerTick:SetColorTexture(t.r, t.g, t.b, 1)
        row.headerTick:Hide()

        row.headerChevron = MakeKitIcon(row, "chevron-right", 10, "OVERLAY")
        row.headerChevron:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.headerChevron:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        row.headerChevron:Hide()

        row.headerLine = row:CreateTexture(nil, "ARTWORK")
        row.headerLine:SetHeight(1)
        row.headerLine:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        row.headerLine:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        row.headerLine:SetColorTexture(1, 1, 1, 0.06)
        row.headerLine:Hide()

        row.headerText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.headerText:SetPoint("LEFT", row, "LEFT", 16, 0)
        row.headerText:SetJustifyH("LEFT")
        Reface(row.headerText, 10.5, "")
        row.headerText:Hide()

        row.check = MakeFlatCheckBox(row, 15)
        row.check:SetPoint("LEFT", row, "LEFT", 6, 0)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 28, 0)
        if row.icon.SetTexCoord then row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end

        -- M5 / R4-4: Right-aligned fixed uniform-width (120px) Action cell; green statuses use calm H2 hex glyph + #93CFA7 text,
        -- amber exceptions keep bordered #F6C453 badge so warnings pop immediately.
        local statusChip = CreateFrame("Frame", nil, row, "BackdropTemplate")
        statusChip:SetSize(ACTION_COL_W, 18)
        statusChip:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        ApplyBackdrop(statusChip, { 0, 0, 0, 0 }, 0, 0, 0, 0)
        row.statusChip = statusChip

        local statusHex = statusChip:CreateTexture(nil, "ARTWORK", nil, 1)
        statusHex:SetSize(8, 8)
        statusHex:SetTexture(HEX_DOT_TEX)
        DisablePixelSnap(statusHex)
        statusHex:SetVertexColor(0.36, 0.86, 0.58, 1)
        statusHex:Hide()
        row.statusHex = statusHex

        row.status = statusChip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.status:SetPoint("CENTER", statusChip, "CENTER", 0, 0)
        row.status:SetJustifyH("CENTER")
        Reface(row.status, 10.5, "")

        row.modeTag = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.modeTag:SetPoint("RIGHT", statusChip, "LEFT", -12, 0)
        row.modeTag:SetWidth(MODE_COL_W)
        row.modeTag:SetJustifyH("RIGHT")
        Reface(row.modeTag, 11, "")

        row.btnURL = CreateFlatButton(row, 68, 20, L["Get it"], 10)
        row.btnURL:SetPoint("RIGHT", row.modeTag, "LEFT", -10, 0)
        row.btnURL:Hide()

        row.newBadge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.newBadge:SetPoint("RIGHT", row.modeTag, "LEFT", -10, 0)
        row.newBadge:SetJustifyH("RIGHT")
        row.newBadge:SetText("|cff33ff66[" .. L["NEW"] .. "]|r")
        Reface(row.newBadge, 10, "")
        row.newBadge:Hide()

        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.title:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        row.title:SetPoint("RIGHT", row.btnURL, "LEFT", -8, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetWordWrap(false)
        Reface(row.title, 12, "")

        row:SetScript("OnClick", function(self)
            if type(self.headerItem) == "table" then
                if self.headerItem.collapsible then UI:ToggleNoProfileSection() end
                return
            end
            local item = self.itemData
            if not item then return end
            if Offered(item) and self.check and self.check:IsEnabled() then
                local newChecked = not self.check:GetChecked()
                self.check:SetChecked(newChecked)
                if item.folder == "TalentLoadoutsEx" and not IsForeverClient() then
                    if newChecked then
                        local cur = UI.talentLoadoutsMode
                        UI:SetTalentLoadoutsMode((cur == "additive" or cur == "overwrite") and cur or "additive")
                    else
                        UI:SetTalentLoadoutsMode("optout")
                    end
                else
                    UI.selectedAddons[item.folder] = newChecked
                    UI:SaveSelections()
                    UI:Refresh()
                end
            elseif item.url then
                UI:ShowURLPopup(item.title, item.url)
            end
        end)

        row.check:SetScript("OnClick", function(self)
            local item = row.itemData
            if item and Offered(item) then
                local checked = self:GetChecked() and true or false
                if item.folder == "TalentLoadoutsEx" and not IsForeverClient() then
                    if checked then
                        local cur = UI.talentLoadoutsMode
                        UI:SetTalentLoadoutsMode((cur == "additive" or cur == "overwrite") and cur or "additive")
                    else
                        UI:SetTalentLoadoutsMode("optout")
                    end
                else
                    UI.selectedAddons[item.folder] = checked
                    UI:SaveSelections()
                    UI:Refresh()
                end
            end
        end)

        row.btnURL:SetScript("OnClick", function()
            local item = row.itemData
            if item and item.url then
                UI:ShowURLPopup(item.title, item.url)
            end
        end)

        row:SetScript("OnEnter", function(self)
            local item = self.itemData
            if not item or not _G.GameTooltip then return end
            local tip = _G.GameTooltip
            tip:SetOwner(self, "ANCHOR_RIGHT")
            tip:AddLine(item.title, 1, 1, 1)
            local state = ns.AddonState and ns.AddonState(item.folder) or "missing"
            if state == "missing" then
                tip:AddLine(L["Not installed. Click to get the download link."], 0.94, 0.45, 0.45, true)
            elseif Offered(item) then
                tip:AddLine(L["Ticked: Nemreaper's profile for this addon is installed."], 0.85, 0.88, 0.94, true)
                if state == "disabled" then
                    tip:AddLine(L["This addon is turned off. Install turns it on and reloads once."], 1, 0.72, 0.24, true)
                elseif state == "out_of_date" then
                    tip:AddLine(L["Out of date for this client. Enable 'Load out of date AddOns' and reload so it can load."], 1, 0.72, 0.24, true)
                end
                local status = ns.GetAddonStatus and ns.GetAddonStatus(item.folder)
                if status == "applied" then
                    tip:AddLine(L["Already installed. Ticking it again resets changes you made since."], 0.56, 0.72, 1.0, true)
                elseif status == "unknown" then
                    tip:AddLine(L["Could not be checked yet."], 1, 0.72, 0.24, true)
                end
                if HasProfileUpdate(item.folder) then
                    tip:AddLine(L["A newer version of this profile is available."], 0.26, 0.94, 0.54, true)
                end
                if item.folder == "TalentLoadoutsEx" and not IsForeverClient() then
                    local tipPal = GetPalette()
                    tip:AddLine(
                        L["Import mode (Additive / Overwrite / Opt Out) is configured in Step 3: System."],
                        tipPal.TEXT_SECONDARY[1], tipPal.TEXT_SECONDARY[2], tipPal.TEXT_SECONDARY[3], true)
                end
            else
                tip:AddLine(L["Recommended addon. Nem UI does not change its settings."], 0.58, 0.64, 0.72, true)
                if state == "out_of_date" then
                    tip:AddLine(L["Out of date for this client. Enable 'Load out of date AddOns' and reload so it can load."], 1, 0.72, 0.24, true)
                end
            end
            local bdate = ns.GetAddonBackupDate and ns.GetAddonBackupDate(item.folder)
            if type(bdate) == "string" and bdate ~= "" then
                tip:AddLine(string_format(L["Backed up %s"], bdate), 0.26, 0.94, 0.54)
            end
            tip:Show()
        end)
        row:SetScript("OnLeave", function()
            if _G.GameTooltip then _G.GameTooltip:Hide() end
        end)

        self.rowPool[i] = row
        row:Hide()
    end
end

local function SetStatusChip(row, text, kind)
    local chip = row.statusChip
    row.status:SetText(text)
    row.status:Show()
    if not chip then return end
    chip:Show()
    -- M5 / R4-4: fixed uniform ACTION_COL_W (120px) so MODE stays strictly aligned;
    -- calm H2 green hex glyph + #93CFA7 text for green rows, bordered #F6C453 badge for amber exceptions.
    chip:SetWidth(ACTION_COL_W)
    if row.statusHex then row.statusHex:Hide() end
    row.status:ClearAllPoints()
    if kind == "green" then
        if chip.SetBackdropColor then chip:SetBackdropColor(0, 0, 0, 0) end
        if chip.SetBackdropBorderColor then chip:SetBackdropBorderColor(0, 0, 0, 0) end
        row.status:SetPoint("CENTER", chip, "CENTER", 5, 0)
        if row.statusHex then
            row.statusHex:ClearAllPoints()
            row.statusHex:SetPoint("RIGHT", row.status, "LEFT", -5, 0)
            row.statusHex:SetVertexColor(0.36, 0.86, 0.58, 1)
            row.statusHex:Show()
        end
    elseif kind == "amber" then
        row.status:SetPoint("CENTER", chip, "CENTER", 0, 0)
        if chip.SetBackdropColor then chip:SetBackdropColor(0.24, 0.17, 0.05, 0.88) end
        if chip.SetBackdropBorderColor then chip:SetBackdropBorderColor(0.96, 0.77, 0.33, 0.55) end
    elseif kind == "blue" then
        row.status:SetPoint("CENTER", chip, "CENTER", 0, 0)
        if chip.SetBackdropColor then chip:SetBackdropColor(0.10, 0.16, 0.28, 0.85) end
        if chip.SetBackdropBorderColor then chip:SetBackdropBorderColor(0.48, 0.64, 0.99, 0.35) end
    else
        row.status:SetPoint("CENTER", chip, "CENTER", 0, 0)
        if chip.SetBackdropColor then chip:SetBackdropColor(0, 0, 0, 0) end
        if chip.SetBackdropBorderColor then chip:SetBackdropBorderColor(0, 0, 0, 0) end
    end
end

local function ShowHeaderRow(row, item)
    local t = ComputeTiers()
    row.itemData = nil
    row.headerItem = item
    row.stripe:Hide()
    row.check:Hide()
    row.newBadge:Hide()
    row.icon:Hide()
    row.title:Hide()
    row.status:Hide()
    if row.statusChip then row.statusChip:Hide() end
    row.modeTag:Hide()
    row.btnURL:Hide()
    row.headerBg:Show()
    row.headerLine:Show()
    row.headerText:ClearAllPoints()
    if item.collapsible then
        row.headerTick:Hide()
        row.headerChevron:SetCell(item.expanded and "chevron-down" or "chevron-right")
        row.headerChevron:Show()
        row.headerText:SetPoint("LEFT", row.headerChevron, "RIGHT", 6, 0)
        row.headerText:SetTextColor(0.84, 0.88, 0.94, 1)
        row.headerText:SetText(string_format("%s  |cff667385(%d)|r", string.upper(item.title or ""), item.count))
    else
        row.headerChevron:Hide()
        row.headerTick:SetColorTexture(t.r, t.g, t.b, 1)
        row.headerTick:Show()
        row.headerText:SetPoint("LEFT", row.headerTick, "RIGHT", 6, 0)
        row.headerText:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        row.headerText:SetText(string_format("%s  |cff667385(%d)|r", string.upper(item.title or ""), item.count))
    end
    row.headerText:Show()
end

local function ShowAddonRow(self, row, d, index)
    row.headerItem = nil
    row.itemData = d
    row.headerBg:Hide()
    row.headerTick:Hide()
    row.headerChevron:Hide()
    row.headerLine:Hide()
    row.headerText:Hide()
    row.stripe:SetShown((index % 2) == 0)

    local state = ns.AddonState and ns.AddonState(d.folder) or "missing"
    local status = ns.GetAddonStatus and ns.GetAddonStatus(d.folder) or "missing"
    local isInstalled = (state ~= "missing")
    local ticked = Offered(d) and isInstalled and self.selectedAddons[d.folder] and true or false
    local hasUpdate = Offered(d) and isInstalled and HasProfileUpdate(d.folder)

    local icon = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(d.folder, "IconTexture")
    if not icon or icon == "" then icon = "Interface\\Icons\\INV_Misc_QuestionMark" end
    row.icon:SetTexture(icon)
    if row.icon.SetDesaturated then row.icon:SetDesaturated(not isInstalled) end
    row.icon:Show()

    local titleHex, statusText, chipKind
    row.btnURL:Hide()
    if Offered(d) then
        local isTlxRow = (d.folder == "TalentLoadoutsEx" and not IsForeverClient())
        local tlxMode = isTlxRow and (self.talentLoadoutsMode or "optout") or nil
        if isTlxRow then
            ticked = isInstalled and (tlxMode == "additive" or tlxMode == "overwrite")
        end
        row.check:Show()
        row.check:SetChecked(ticked)
        row.check:SetEnabled(isInstalled)
        row.modeTag:SetText("|cff94a3b8" .. ModeTag(d, self.modeSets) .. "|r")
        row.modeTag:Show()
        if not isInstalled then
            local required = Tier(d) == "core"
            titleHex = required and "fff08a8a" or "ff8a96a8"
            statusText = (required and "|cffff6666" or "|cff7a8699") .. L["Not installed"] .. "|r"
            chipKind = "muted"
            row.btnURL:SetText(L["Get it"])
            row.btnURL:Show()
        elseif isTlxRow then
            if tlxMode == "overwrite" then
                titleHex = "ffffffff"
                if state == "out_of_date" then
                    statusText = "|cfff6c453" .. (L["Out of date"] or "Out of date") .. "|r"
                    chipKind = "amber"
                elseif state == "disabled" then
                    statusText = "|cfff6c453" .. L["Will be turned on"] .. "|r"
                    chipKind = "amber"
                else
                    statusText = "|cfff6c453" .. L["Will overwrite"] .. "|r"
                    chipKind = "amber"
                end
            elseif tlxMode == "additive" then
                titleHex = "ffffffff"
                if state == "out_of_date" then
                    statusText = "|cfff6c453" .. (L["Out of date"] or "Out of date") .. "|r"
                    chipKind = "amber"
                elseif state == "disabled" then
                    statusText = "|cfff6c453" .. L["Will be turned on"] .. "|r"
                    chipKind = "amber"
                else
                    statusText = "|cff93cfa7" .. L["Will merge"] .. "|r"
                    chipKind = "green"
                end
            else
                titleHex = "ff94a3b8"
                statusText = "|cff7a8699" .. L["Skipped"] .. "|r"
                chipKind = "muted"
            end
        elseif ticked then
            -- Pure white selectable addon names; calm #93CFA7 + H2 hex for normal installs, #F6C453 badge for exceptions
            titleHex = "ffffffff"
            if state == "out_of_date" then
                statusText = "|cfff6c453" .. (L["Out of date"] or "Out of date") .. "|r"
                chipKind = "amber"
            elseif state == "disabled" then
                statusText = "|cfff6c453" .. L["Will be turned on"] .. "|r"
                chipKind = "amber"
            elseif hasUpdate then
                statusText = "|cff93cfa7" .. L["Will update"] .. "|r"
                chipKind = "green"
            elseif status == "applied" then
                statusText = "|cff93cfa7" .. L["Will reinstall"] .. "|r"
                chipKind = "green"
            else
                statusText = "|cff93cfa7" .. L["Will install"] .. "|r"
                chipKind = "green"
            end
        elseif status == "applied" or status == "unknown" then
            titleHex = "ffffffff"
            statusText = "|cff7ba4fc" .. L["Installed"] .. "|r"
            chipKind = "blue"
        elseif state == "out_of_date" then
            titleHex = "ff94a3b8"
            statusText = "|cfff6c453" .. (L["Out of date"] or "Out of date") .. "|r"
            chipKind = "amber"
        elseif state == "disabled" then
            titleHex = "ff94a3b8"
            statusText = "|cff7a8699" .. L["Turned off"] .. "|r"
            chipKind = "muted"
        else
            titleHex = "ff94a3b8"
            statusText = "|cff7a8699" .. L["Skipped"] .. "|r"
            chipKind = "muted"
        end
    else
        row.check:Hide()
        row.modeTag:Hide()
        row.btnURL:SetText(isInstalled and L["Link"] or L["Get it"])
        row.btnURL:Show()
        if isInstalled then
            titleHex = "ffffffff"
            if state == "out_of_date" then
                statusText = "|cfff6c453" .. (L["Out of date"] or "Out of date") .. "|r"
                chipKind = "amber"
            else
                statusText = "|cff93cfa7" .. L["Installed"] .. "|r"
                chipKind = "green"
            end
        else
            titleHex = "ff8a96a8"
            statusText = "|cff7a8699" .. L["Not installed"] .. "|r"
            chipKind = "muted"
        end
    end
    row.newBadge:SetShown((hasUpdate and not row.btnURL:IsShown()) and true or false)
    row.title:SetText("|c" .. titleHex .. d.title .. "|r")
    row.title:Show()
    SetStatusChip(row, statusText, chipKind)
end

function UI:UpdateRowContent(offset)
    if type(self) == "number" then offset = self self = UI end
    self = self or UI
    offset = offset or 0
    local list = self.currentDisplayList or {}
    local visibleRows = self.visibleRows or 14
    for i = 1, MAX_ROWS do
        local row = self.rowPool[i]
        if row then
            local index = i + offset
            local item = (i <= visibleRows) and list[index] or nil
            if not item then
                row.itemData = nil
                row.headerItem = nil
                row:Hide()
            else
                row:Show()
                if item.isHeader then
                    ShowHeaderRow(row, item)
                else
                    ShowAddonRow(self, row, item.data, index)
                end
            end
        end
    end
    if self.listBottomFade or self.listBottomFadeFrame then
        local maxScroll = math_max(0, #list - visibleRows)
        local showFade = (maxScroll > 0 and offset < maxScroll)
        if self.listBottomFadeFrame then self.listBottomFadeFrame:SetShown(showFade) end
        if self.listBottomFade then self.listBottomFade:SetShown(showFade) end
    end
end

-------------------------------------------------------------------------------
-- Step 1: Welcome
-------------------------------------------------------------------------------
function UI:SetPath(path)
    if type(self) == "string" then path = self self = UI end
    self = self or UI
    self.path = (path == "own") and "own" or "nem"
    if self.pathRadios then
        for p, btn in pairs(self.pathRadios) do btn:SetChecked(p == self.path) end
    end
    self:Refresh()
end

function UI:SetTargetMode(mode)
    if type(self) == "string" then mode = self self = UI end
    self = self or UI
    self.targetMode = mode
    if mode == "pve" or mode == "pvp" then
        self.isProfileUpdateFlow = false
    end
    if self.modeRadios then
        for m, btn in pairs(self.modeRadios) do btn:SetChecked(m == mode) end
    end
    if self.frame then self:Refresh() end
end

function UI:BuildWelcomePage(page)
    local PAL = GetPalette()
    local heading = MakeText(page, 15, "", "GameFontHighlightLarge")
    heading:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -2)
    heading:SetText(L["Welcome to Nem UI"])
    heading:SetTextColor(1, 1, 1, 1)

    local intro = MakeText(page, 11.5)
    intro:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
    intro:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    intro:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    intro:SetText(L["Nem UI is Nemreaper's whole interface: addon profiles, game settings and Edit Mode layouts, with one switch between PvE and PvP. After setup, type /NemPvE or /NemPvP to swap at any time."])

    local ident = MakeCard(page)
    ident:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", -2, -12)
    ident:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    ident:SetHeight(56)
    self.identTitle = MakeText(ident, 13, "", "GameFontHighlightMedium")
    self.identTitle:SetPoint("TOPLEFT", ident, "TOPLEFT", 14, -10)
    self.identTitle:SetTextColor(1, 1, 1, 1)
    self.identSub = MakeText(ident, 11)
    self.identSub:SetPoint("TOPLEFT", self.identTitle, "BOTTOMLEFT", 0, -4)
    self.identSub:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)

    local identPill = CreateFrame("Frame", nil, ident, "BackdropTemplate")
    identPill:SetSize(134, 22)
    identPill:SetPoint("RIGHT", ident, "RIGHT", -12, 0)
    ApplyBackdrop(identPill, { 0.08, 0.24, 0.14, 0.85 }, 0.20, 0.82, 0.48, 0.40)
    self.identPill = identPill
    self.identStatus = identPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.identStatus:SetPoint("CENTER", identPill, "CENTER", 0, 0)
    self.identStatus:SetJustifyH("CENTER")
    Reface(self.identStatus, 10.5, "")

    -- How to set up (E3 machined 28px header strip)
    local pathCard = MakeCard(page)
    pathCard:SetPoint("TOPLEFT", ident, "BOTTOMLEFT", 0, -10)
    pathCard:SetPoint("RIGHT", page, "CENTER", -5, 0)
    pathCard:SetHeight(154)
    local pathHead = MakeSectionHeading(pathCard, L["How do you want to set up?"])
    pathHead:SetPoint("TOPLEFT", pathCard, "TOPLEFT", 1, -1)
    pathHead:SetPoint("TOPRIGHT", pathCard, "TOPRIGHT", -1, -1)

    self.pathRadios = {}
    local radNem = MakeRadio(pathCard, L["Install Nem's UI (recommended)"])
    radNem:SetPoint("TOPLEFT", pathHead, "BOTTOMLEFT", 11, -11)
    radNem:SetScript("OnClick", function() UI:SetPath("nem") end)
    local nemDesc = MakeText(pathCard, 10.5)
    nemDesc:SetPoint("TOPLEFT", radNem, "BOTTOMLEFT", 24, -3)
    nemDesc:SetPoint("RIGHT", pathCard, "RIGHT", -12, 0)
    nemDesc:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    nemDesc:SetText(L["Choose which addon profiles to install in the next steps."])
    self.pathRadios.nem = radNem

    local radOwn = MakeRadio(pathCard, L["Use my own PvE and PvP setup"])
    radOwn:SetPoint("TOPLEFT", nemDesc, "BOTTOMLEFT", -24, -12)
    radOwn:SetScript("OnClick", function() UI:SetPath("own") end)
    local ownDesc = MakeText(pathCard, 10.5)
    ownDesc:SetPoint("TOPLEFT", radOwn, "BOTTOMLEFT", 24, -3)
    ownDesc:SetPoint("RIGHT", pathCard, "RIGHT", -12, 0)
    ownDesc:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    ownDesc:SetText(L["Keep your addons as they are. Pick which of your own profiles to use in PvE and in PvP."])
    self.pathRadios.own = radOwn

    -- Starting mode (E3 machined 28px header strip)
    local modeCard = MakeCard(page)
    modeCard:SetPoint("TOPLEFT", pathCard, "TOPRIGHT", 10, 0)
    modeCard:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    modeCard:SetHeight(154)
    self.modeCard = modeCard
    local modeHead = MakeSectionHeading(modeCard, L["After install, start in"])
    modeHead:SetPoint("TOPLEFT", modeCard, "TOPLEFT", 1, -1)
    modeHead:SetPoint("TOPRIGHT", modeCard, "TOPRIGHT", -1, -1)

    self.modeRadios = {}
    local radPvE = MakeRadio(modeCard, L["PvE (dungeons and raids)"])
    radPvE:SetPoint("TOPLEFT", modeHead, "BOTTOMLEFT", 11, -11)
    radPvE:SetScript("OnClick", function() UI:SetTargetMode("pve") end)
    self.modeRadios.pve = radPvE
    local radPvP = MakeRadio(modeCard, L["PvP (arenas and battlegrounds)"])
    radPvP:SetPoint("TOPLEFT", radPvE, "BOTTOMLEFT", 0, -10)
    radPvP:SetScript("OnClick", function() UI:SetTargetMode("pvp") end)
    self.modeRadios.pvp = radPvP
    local radKeep = MakeRadio(modeCard, L["Don't switch, just reload"])
    radKeep:SetPoint("TOPLEFT", radPvP, "BOTTOMLEFT", 0, -10)
    radKeep:SetScript("OnClick", function() UI:SetTargetMode("reload") end)
    self.modeRadios.reload = radKeep
    local modeHint = MakeText(modeCard, 10.5)
    modeHint:SetPoint("TOPLEFT", radKeep, "BOTTOMLEFT", 0, -10)
    modeHint:SetPoint("RIGHT", modeCard, "RIGHT", -12, 0)
    modeHint:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    modeHint:SetText(L["Both PvE and PvP are installed either way."])

    -- R3-6 / R4-4: Calm backup promise & restore callout (soft emerald bar + #93CFA7 / #F6C453 palette, 14px symmetric padding)
    local backupCard = MakeCard(page, { 0.36, 0.78, 0.56, 1.0 })
    backupCard:SetPoint("TOPLEFT", pathCard, "BOTTOMLEFT", 0, -10)
    backupCard:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    self.backupCard = backupCard

    local promise = MakeText(backupCard, 11)
    promise:SetPoint("TOPLEFT", backupCard, "TOPLEFT", 14, -14)
    promise:SetPoint("RIGHT", backupCard, "RIGHT", -14, 0)
    promise:SetTextColor(0.88, 0.92, 0.96, 1)
    promise:SetText("|cff93cfa7" .. L["Safe to try."] .. "|r " .. L["Your current settings are backed up before anything changes. Restore puts them back at any time, and running setup again never overwrites that first backup."])
    self.backupPromise = promise

    self.backupStatus = MakeText(backupCard, 11)
    self.backupStatus:SetPoint("TOPLEFT", promise, "BOTTOMLEFT", 0, -6)
    self.backupStatus:SetPoint("RIGHT", backupCard, "RIGHT", -14, 0)
    self.verifyStatus = MakeText(backupCard, 11)
    self.verifyStatus:SetPoint("TOPLEFT", self.backupStatus, "BOTTOMLEFT", 0, -3)
    self.verifyStatus:SetPoint("RIGHT", backupCard, "RIGHT", -14, 0)

    local btnRestore = CreateFlatButton(backupCard, 176, 26, L["Restore my original settings"], 11)
    btnRestore:SetPoint("RIGHT", backupCard, "RIGHT", -12, 0)
    btnRestore:SetScript("OnClick", function() UI:ConfirmRestore() end)
    self.btnRestore = btnRestore
    self:LayoutBackupCard()

    -- G7: Compact escape hatch so standalone users can opt out of auto-opening on every login.
    -- Unticked state preserves the v12.1.21 X/Exit re-open behavior.
    local skipRow = CreateFrame("Frame", nil, page)
    skipRow:SetHeight(22)
    skipRow:SetPoint("TOPLEFT", backupCard, "BOTTOMLEFT", 2, -8)
    skipRow:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    local cbSkip = MakeFlatCheckBox(skipRow, 15)
    cbSkip:SetPoint("LEFT", skipRow, "LEFT", 0, 0)
    cbSkip:SetScript("OnClick", function(s)
        local checked = s:GetChecked() and true or false
        if ns.SetSkipSetup then
            ns.SetSkipSetup(checked)
        else
            local sv = _G.NemUISwapSV
            if type(sv) == "table" then
                sv.onboarding = sv.onboarding or {}
                sv.onboarding.skipSetup = checked
            end
        end
    end)
    local skipLbl = MakeText(skipRow, 11)
    skipLbl:SetPoint("LEFT", cbSkip, "RIGHT", 7, 0)
    skipLbl:SetText(L["Don't open automatically on login"] or "Don't open automatically on login")
    skipLbl:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    self.cbSkipSetup = cbSkip
    self.skipSetupRow = skipRow
end

-- R3-6: Size Step 1 Safe-to-try card tightly to its actual text lines (14px symmetric top/bottom padding)
function UI:LayoutBackupCard()
    self = self or UI
    local card = self.backupCard
    if not card then return end
    local hasBtn = self.btnRestore and (not self.btnRestore.IsShown or self.btnRestore:IsShown())
    local rightInset = hasBtn and -200 or -14
    for _, fs in ipairs({ self.backupPromise, self.backupStatus, self.verifyStatus }) do
        if fs and fs.SetPoint then
            fs:SetPoint("RIGHT", card, "RIGHT", rightInset, 0)
        end
    end
    local function TextH(fs, fallback)
        if not fs then return 0 end
        local txt = fs.GetText and fs:GetText() or ""
        if txt == "" then return 0 end
        local h = fs.GetStringHeight and fs:GetStringHeight() or 0
        if type(h) ~= "number" or h < 12 then return fallback or 14 end
        return math.ceil(h)
    end
    local pad = 14
    local h = pad + TextH(self.backupPromise, 28)
    local stH = TextH(self.backupStatus, 14)
    if stH > 0 then h = h + 6 + stH end
    local verH = TextH(self.verifyStatus, 14)
    if verH > 0 then h = h + 3 + verH end
    h = h + pad
    if hasBtn and h < 54 then h = 54 end
    card:SetHeight(h)
end

function UI:ConfirmRestore()
    local txt = L["Restore the settings you had before installing? The UI reloads."]
    local disabledBackedUp = GetDisabledBackedUpAddons()
    local tall = false
    if #disabledBackedUp > 0 then
        tall = true
        local cap = 5
        local shown = {}
        for i = 1, math.min(cap, #disabledBackedUp) do shown[i] = disabledBackedUp[i] end
        local listStr = table.concat(shown, ", ")
        if #disabledBackedUp > cap then
            listStr = listStr .. " " .. string_format(L["... and %d more"], #disabledBackedUp - cap)
        end
        txt = txt .. "\n\n|cffffaa00" .. string_format(
            L["Warning: %d backed-up addon(s) are not loaded and cannot save restored settings unless loaded first: %s"],
            #disabledBackedUp, listStr) .. "|r"
    end
    AskConfirm(txt, function() UI:DoRestore() end, tall)
end

-------------------------------------------------------------------------------
-- Step 2: Profiles
-------------------------------------------------------------------------------
function UI:BuildProfilesPage(page)
    local PAL = GetPalette()
    local hint = MakeText(page, 11)
    hint:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -2)
    hint:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    hint:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    hint:SetText(L["Ticked addons receive Nemreaper's profile. Mode shows where each addon loads; tick an installed row to reinstall."]
        or "Ticked addons receive Nemreaper's profile. Mode shows where each addon loads; tick an installed row to reinstall.")

    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
    bar:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    bar:SetHeight(26)
    local btnAll = CreateFlatButton(bar, 196, 24, L["Select All Except Personal"], 11)
    btnAll:SetPoint("LEFT", bar, "LEFT", 0, 0)
    btnAll:SetScript("OnClick", function() UI:SelectAllInstalled() end)
    local btnNone = CreateFlatButton(bar, 114, 24, L["Select None"], 11)
    btnNone:SetPoint("LEFT", btnAll, "RIGHT", 8, 0)
    btnNone:SetScript("OnClick", function() UI:SelectNone() end)
    -- M7: "Select Updates Only" button (shown only when newer shipped profiles exist)
    local btnUpdates = CreateFlatButton(bar, 156, 24, L["Select Updates Only"] or "Select Updates Only", 11)
    btnUpdates:SetPoint("LEFT", btnNone, "RIGHT", 8, 0)
    btnUpdates:SetScript("OnClick", function() UI:SelectUpdatesOnly() end)
    btnUpdates:Hide()
    self.btnSelectNone = btnNone
    self.btnUpdatesOnly = btnUpdates
    local wowUpDivider = bar:CreateTexture(nil, "ARTWORK")
    wowUpDivider:SetSize(1, 16)
    wowUpDivider:SetColorTexture(1, 1, 1, 0.10)
    wowUpDivider:SetPoint("LEFT", btnNone, "RIGHT", 10, 0)
    local btnWowUp = CreateFlatButton(
        bar, 196, 24,
        string_format(L["Copy WowUp Import (%d)"] or "Copy WowUp Import (%d)", 0),
        11
    )
    btnWowUp:SetPoint("LEFT", wowUpDivider, "RIGHT", 10, 0)
    btnWowUp:SetScript("OnClick", function() UI:ShowWowUpImportDialog() end)
    self.wowUpDivider = wowUpDivider
    self.btnWowUpImport = btnWowUp
    self:UpdateWowUpImportButton()
    self.cntSelected = MakeText(bar, 11)
    self.cntSelected:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    self.cntSelected:SetJustifyH("RIGHT")

    local listContainer = MakeCard(page)
    listContainer:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
    listContainer:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    if listContainer.SetClipsChildren then listContainer:SetClipsChildren(true) end
    listContainer:SetScript("OnSizeChanged", function()
        if UI.step ~= 2 then return end
        UI:BuildDisplayList()
        UI:UpdateRowContent(math_floor((UI.scrollBar and UI.scrollBar:GetValue()) or 0))
    end)
    self.frame.listContainer = listContainer

    -- Clean column header bar: Addon | Mode | Action
    local colHdr = CreateFrame("Frame", nil, listContainer, "BackdropTemplate")
    colHdr:SetHeight(LIST_HEADER_H)
    colHdr:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 1, -1)
    colHdr:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -1, -1)
    ApplyBackdrop(colHdr, PAL.BG_CHROME, 0, 0, 0, 0)
    local colDiv = colHdr:CreateTexture(nil, "ARTWORK")
    colDiv:SetHeight(1)
    colDiv:SetPoint("BOTTOMLEFT", colHdr, "BOTTOMLEFT", 0, 0)
    colDiv:SetPoint("BOTTOMRIGHT", colHdr, "BOTTOMRIGHT", 0, 0)
    colDiv:SetColorTexture(1, 1, 1, 0.08)

    local hAddon = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hAddon:SetPoint("LEFT", colHdr, "LEFT", 34, 0)
    hAddon:SetText(string.upper(L["Addon"] or "Addon"))
    hAddon:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    Reface(hAddon, 10, "")

    local hAction = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hAction:SetPoint("RIGHT", colHdr, "RIGHT", -21, 0)
    hAction:SetWidth(ACTION_COL_W)
    hAction:SetJustifyH("CENTER")
    hAction:SetText(string.upper(L["Action"] or "Action"))
    hAction:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    Reface(hAction, 10, "")
    colHdr.hAction = hAction

    local hMode = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hMode:SetPoint("RIGHT", hAction, "LEFT", -12, 0)
    hMode:SetWidth(MODE_COL_W)
    hMode:SetJustifyH("RIGHT")
    hMode:SetText(string.upper(L["Mode"] or "Mode"))
    hMode:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    Reface(hMode, 10, "")
    colHdr.hMode = hMode
    self.profilesColHeader = colHdr

    local scrollBar = CreateFlatScrollBar("NemUISetupScrollBar", listContainer)
    scrollBar:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -5, -(LIST_HEADER_H + LIST_INSET))
    scrollBar:SetPoint("BOTTOMRIGHT", listContainer, "BOTTOMRIGHT", -5, LIST_INSET)
    scrollBar:SetScript("OnValueChanged", function(_, val) UI:UpdateRowContent(math_floor(val)) end)
    self.scrollBar = scrollBar
    if listContainer.EnableMouseWheel then
        listContainer:EnableMouseWheel(true)
        listContainer:SetScript("OnMouseWheel", function(_, delta)
            scrollBar:SetValue(scrollBar:GetValue() - delta * 3)
        end)
    end
    self:BuildRowPool(listContainer)

    -- P2 / E5: 32px non-interactive bottom scroll-fade overlay strictly above Step 2 row child frames
    local listBottomFadeFrame = CreateFrame("Frame", nil, listContainer)
    listBottomFadeFrame:SetHeight(32)
    listBottomFadeFrame:SetPoint("BOTTOMLEFT", listContainer, "BOTTOMLEFT", 1, 1)
    listBottomFadeFrame:SetPoint("BOTTOMRIGHT", listContainer, "BOTTOMRIGHT", -12, 1)
    if listBottomFadeFrame.EnableMouse then listBottomFadeFrame:EnableMouse(false) end
    if listBottomFadeFrame.SetFrameLevel then
        local listLvl = listContainer.GetFrameLevel and listContainer:GetFrameLevel()
        if type(listLvl) ~= "number" then listLvl = 203 end
        listBottomFadeFrame:SetFrameLevel(listLvl + 5)
    end
    local listBottomFade = listBottomFadeFrame:CreateTexture(nil, "OVERLAY", nil, 2)
    listBottomFade:SetHeight(32)
    listBottomFade:SetPoint("BOTTOMLEFT", listBottomFadeFrame, "BOTTOMLEFT", 0, 0)
    listBottomFade:SetPoint("BOTTOMRIGHT", listBottomFadeFrame, "BOTTOMRIGHT", 0, 0)
    SetGradientSafe(listBottomFade, "VERTICAL",
        PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 0.94,
        PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 0)
    listBottomFadeFrame:Hide()
    listBottomFade:Hide()
    self.listBottomFadeFrame = listBottomFadeFrame
    self.listBottomFade = listBottomFade
    self.frame.listBottomFadeFrame = listBottomFadeFrame
    self.frame.listBottomFade = listBottomFade
end

-------------------------------------------------------------------------------
-- Step 3: System
-------------------------------------------------------------------------------
-- E4 / R4-4: Selectable KPI tile for Step 3 System (matches Step 4 Review KPI tiles; clickable to toggle selection)
local function MakeSelectableKPITile(parent, def)
    local PAL = GetPalette()
    local tile = CreateFrame("Button", nil, parent, "BackdropTemplate")
    ApplyBackdrop(tile, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local plateFill = ApplyMachinedPlate(tile, PAL.BG_CARD)

    local tileShadow = AttachDropShadow(tile, 6)
    if tileShadow and tileShadow.SetVertexColor then
        tileShadow:SetVertexColor(1, 1, 1, 0.50)
    end
    tile.dropShadow = tileShadow

    local topBar = tile:CreateTexture(nil, "ARTWORK", nil, 3)
    topBar:SetHeight(2)
    topBar:SetPoint("TOPLEFT", tile, "TOPLEFT", 1, -1)
    topBar:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -1, -1)
    tile.topBar = topBar

    local topWash = tile:CreateTexture(nil, "ARTWORK", nil, 0)
    topWash:SetHeight(34)
    topWash:SetPoint("TOPLEFT", tile, "TOPLEFT", 1, -3)
    topWash:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -1, -3)
    SetAdditiveSafe(topWash)
    tile.topWash = topWash

    local checkBadge = MakeFlatCheckBox(tile, 16)
    checkBadge:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -12, -12)
    checkBadge:EnableMouse(false)
    tile.checkBadge = checkBadge

    local valFS = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    valFS:SetPoint("TOPLEFT", tile, "TOPLEFT", 14, -12)
    valFS:SetText(tostring(def.value or "0"))
    Reface(valFS, def.compact and 16 or 24, "")
    tile.valFS = valFS

    local lblFS = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if def.compact then
        lblFS:SetPoint("LEFT", valFS, "RIGHT", 10, 0)
        lblFS:SetPoint("RIGHT", checkBadge, "LEFT", -8, 0)
    else
        lblFS:SetPoint("TOPLEFT", valFS, "BOTTOMLEFT", 0, -4)
        lblFS:SetPoint("RIGHT", tile, "RIGHT", -14, 0)
    end
    lblFS:SetJustifyH("LEFT")
    lblFS:SetWordWrap(false)
    lblFS:SetText(string.upper(def.title or ""))
    Reface(lblFS, 10.5, "")
    tile.lblFS = lblFS

    local descFS = MakeText(tile, 10.5)
    if def.compact then
        descFS:SetPoint("TOPLEFT", valFS, "BOTTOMLEFT", 0, -4)
        descFS:SetPoint("RIGHT", tile, "RIGHT", -14, 0)
    else
        descFS:SetPoint("TOPLEFT", lblFS, "BOTTOMLEFT", 0, -4)
        descFS:SetPoint("RIGHT", tile, "RIGHT", -14, 0)
    end
    descFS:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    tile.descFS = descFS

    local checked = def.checked ~= false
    local enabled = true
    local hovered = false

    local function Paint()
        local t = ComputeTiers()
        checkBadge:SetChecked(checked)
        if not enabled then
            if plateFill then plateFill:SetColorTexture(0.055, 0.075, 0.115, 0.85) end
            topBar:SetColorTexture(1, 1, 1, 0.06)
            topWash:Hide()
            valFS:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            lblFS:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            if tile.SetAlpha then tile:SetAlpha(0.60) end
            return
        end
        if tile.SetAlpha then tile:SetAlpha(checked and 1.0 or 0.72) end
        if checked then
            if plateFill then plateFill:SetColorTexture(PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 1.00) end
            topBar:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
            SetGradientSafe(topWash, "VERTICAL", t.r, t.g, t.b, 0, t.r, t.g, t.b, hovered and 0.14 or 0.10)
            SetAdditiveSafe(topWash)
            topWash:Show()
            valFS:SetTextColor(1, 1, 1, 1)
            lblFS:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        else
            if plateFill then plateFill:SetColorTexture(0.055, 0.078, 0.122, 1.00) end
            topBar:SetColorTexture(1, 1, 1, hovered and 0.22 or 0.08)
            topWash:Hide()
            valFS:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            lblFS:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
        end
    end

    tile.isKPITile = true
    tile.text = descFS
    tile.checked = checked
    tile.GetChecked = function() return checked end
    tile.SetChecked = function(_, v)
        checked = v and true or false
        tile.checked = checked
        Paint()
    end
    local origSetEnabled = tile.SetEnabled
    tile.SetEnabled = function(s, v)
        enabled = v and true or false
        if origSetEnabled then origSetEnabled(s, enabled) end
        checkBadge:SetEnabled(enabled)
        Paint()
    end
    tile.IsEnabled = function() return enabled end
    tile:SetScript("OnClick", function()
        if not enabled then return end
        checked = not checked
        tile.checked = checked
        Paint()
        if UI.Refresh then UI:Refresh() end
    end)
    tile:SetScript("OnEnter", function(s)
        hovered = true
        Paint()
        if def.onEnter then def.onEnter(s) end
    end)
    tile:SetScript("OnLeave", function(s)
        hovered = false
        Paint()
        if def.onLeave then def.onLeave(s) end
    end)
    tile.Repaint = Paint
    Paint()
    UI.systemTiles = UI.systemTiles or {}
    tinsert(UI.systemTiles, tile)
    return tile
end

-- E4 + F11 + T2: Size Step 3 System KPI tile grid + Myslot + TalentLoadoutsEx cards tightly
function UI:LayoutSystemCard()
    self = self or UI
    local card = self.systemCard
    if not card then return end
    local isRogue = IsPlayerRogue() and self.optRogue and (not self.optRogue.IsShown or self.optRogue:IsShown())
    local isForever = IsForeverClient()
    local row1H = 78
    local row2H = 74
    local gap = 8
    local y = row1H
    local prevAnchor = self.optCVars

    local hasPresetRow = not isForever
    if self.optGraphicsCVars then self.optGraphicsCVars:SetShown(hasPresetRow) end
    if self.optSoundCVars then self.optSoundCVars:SetShown(hasPresetRow) end
    if hasPresetRow and self.optGraphicsCVars then
        y = y + gap + row2H
        prevAnchor = self.optGraphicsCVars
    end

    if isRogue and self.optRogue then
        if self.optRogue.ClearAllPoints then self.optRogue:ClearAllPoints() end
        self.optRogue:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -gap)
        self.optRogue:SetPoint("RIGHT", card, "RIGHT", 0, 0)
        y = y + gap + 56
        prevAnchor = self.optRogue
    end

    local myslotCard = self.myslotCard
    if myslotCard then
        if isForever then
            myslotCard:Hide()
        else
            if myslotCard.ClearAllPoints then myslotCard:ClearAllPoints() end
            myslotCard:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -gap)
            myslotCard:SetPoint("RIGHT", card, "RIGHT", 0, 0)
            myslotCard:SetHeight(56)
            myslotCard:Show()
            y = y + gap + 56
            prevAnchor = myslotCard
        end
    end

    local tlxCard = self.tlxCard
    if tlxCard then
        if isForever then
            tlxCard:Hide()
        else
            if tlxCard.ClearAllPoints then tlxCard:ClearAllPoints() end
            tlxCard:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -gap)
            tlxCard:SetPoint("RIGHT", card, "RIGHT", 0, 0)

            local function MeasureH(fs, fallback)
                if not fs then return fallback end
                local h = fs.GetStringHeight and fs:GetStringHeight() or 0
                if type(h) ~= "number" or h < 12 then return fallback end
                return math.ceil(h)
            end

            -- 28px header (+1px top inset) + 8px gap + 26px control row + 6px gap + helper copy
            local bodyH = 29 + 8 + 26 + 6 + MeasureH(self.tlxHelperText, 16)
            local tlxPrev = self.tlxHelperText
            if self.tlxDisabledNotice and self.tlxDisabledNotice.IsShown and self.tlxDisabledNotice:IsShown() then
                if self.tlxDisabledNotice.ClearAllPoints then self.tlxDisabledNotice:ClearAllPoints() end
                self.tlxDisabledNotice:SetPoint("TOPLEFT", tlxPrev, "BOTTOMLEFT", 0, -4)
                self.tlxDisabledNotice:SetPoint("RIGHT", tlxCard.body, "RIGHT", -14, 0)
                bodyH = bodyH + 4 + MeasureH(self.tlxDisabledNotice, 14)
                tlxPrev = self.tlxDisabledNotice
            end
            if self.tlxWarnCallout and self.tlxWarnCallout.IsShown and self.tlxWarnCallout:IsShown() then
                local warnTextH = MeasureH(self.tlxWarnText, 26)
                local calloutH = math_max(32, warnTextH + 10)
                self.tlxWarnCallout:SetHeight(calloutH)
                if self.tlxWarnCallout.ClearAllPoints then self.tlxWarnCallout:ClearAllPoints() end
                self.tlxWarnCallout:SetPoint("TOPLEFT", tlxPrev, "BOTTOMLEFT", 0, -6)
                self.tlxWarnCallout:SetPoint("RIGHT", tlxCard.body, "RIGHT", -14, 0)
                bodyH = bodyH + 6 + calloutH
            end
            local tlxH = bodyH + 8
            tlxCard:SetHeight(tlxH)
            tlxCard:Show()
            y = y + gap + tlxH
        end
    end
    card:SetHeight(y)
end

function UI:UpdateMyslotCard()
    self = self or UI
    local card = self.myslotCard
    if not card then return end
    if IsForeverClient() then
        card:Hide()
        return
    end
    local state = ns.AddonState and ns.AddonState("Myslot") or "missing"
    local isInstalled = (state ~= "missing")
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Myslot") == true
    local nPresets = GetMyslotClassPresetCount()
    local className = (UnitClass and select(1, UnitClass("player"))) or "Class"
    if self.myslotTitle then
        self.myslotTitle:SetText(string_format(
            L["Myslot Class Keybinds & Macros (%d presets for %s)"],
            nPresets, tostring(className)))
    end
    if self.myslotDesc then
        if not isInstalled then
            self.myslotDesc:SetText(L["Install Myslot to inject class-filtered PvE/PvP keybinds and macros."])
        else
            self.myslotDesc:SetText(L["Opt-in. Injects only your class's presets into /myslot (Level-1 safe; re-import at Level 10/max level for newly learned spells)."])
        end
    end
    if self.optMyslot then
        local checked = isInstalled and self.selectedAddons and (self.selectedAddons["Myslot"] == true) or false
        self.optMyslot:SetEnabled(isInstalled)
        self.optMyslot:SetChecked(checked)
    end
    if self.btnOpenMyslot then
        self.btnOpenMyslot:SetShown(isInstalled)
        self.btnOpenMyslot:SetEnabled(isLoaded)
    end
end

function UI:UpdateTalentLoadoutsCard()
    self = self or UI
    local tlxCard = self.tlxCard
    if not tlxCard then return end
    if IsForeverClient() then
        tlxCard:Hide()
        self:LayoutSystemCard()
        return
    end

    local state = ns.AddonState and ns.AddonState("TalentLoadoutsEx") or "missing"
    local isInstalled = (state ~= "missing")
    local patch, count, specs = GetTalentLoadoutsMeta()
    local mode = isInstalled and (self.talentLoadoutsMode or "optout") or "optout"
    if not isInstalled then
        self.talentLoadoutsMode = "optout"
        if self.selectedAddons then self.selectedAddons["TalentLoadoutsEx"] = false end
    end

    if self.tlxMetaPill and self.tlxMetaPill.text then
        local metaStr = string_format(L["Patch %s · %d loadouts · %d specs"], patch, count, specs)
        self.tlxMetaPill.text:SetText(metaStr)
        local tw = (self.tlxMetaPill.text.GetStringWidth and self.tlxMetaPill.text:GetStringWidth()) or 0
        self.tlxMetaPill:SetWidth(math_max(148, math.ceil(tw + 16)))
        if self.tlxMetaPill.SetBackdropBorderColor then
            if isInstalled then
                local t = ComputeTiers()
                self.tlxMetaPill:SetBackdropBorderColor(t.lr, t.lg, t.lb, 0.35)
            else
                self.tlxMetaPill:SetBackdropBorderColor(1, 1, 1, 0.10)
            end
        end
    end

    if tlxCard.body and tlxCard.body.SetAlpha then
        tlxCard.body:SetAlpha(isInstalled and 1.0 or 0.65)
    end
    if self.tlxModeLabel then self.tlxModeLabel:SetShown(isInstalled) end
    if self.tlxMissingPill then self.tlxMissingPill:SetShown(not isInstalled) end
    if self.tlxGetItBtn then self.tlxGetItBtn:SetShown(not isInstalled) end
    if self.tlxSegmented then
        self.tlxSegmented:SetEnabled(isInstalled)
        self.tlxSegmented:Refresh()
    end

    if self.tlxHelperText then
        if not isInstalled then
            self.tlxHelperText:SetText(string_format(
                L["Install TalentLoadoutsEx from CurseForge, then reload to import the %d-loadout snapshot."],
                count))
        elseif mode == "additive" then
            self.tlxHelperText:SetText(string_format(
                L["Merges %d meta loadouts across all %d specs alongside your existing TalentLoadoutsEx loadouts."],
                count, specs))
        elseif mode == "overwrite" then
            self.tlxHelperText:SetText(string_format(
                L["Replaces your existing TalentLoadoutsEx loadouts with Nem's %d-loadout snapshot."],
                count))
        else
            self.tlxHelperText:SetText(
                L["Skips TalentLoadoutsEx completely. Your existing talent loadouts will not be touched."])
        end
    end

    if self.tlxDisabledNotice then
        local showDisabled = (state == "disabled" and mode ~= "optout")
        self.tlxDisabledNotice:SetShown(showDisabled)
    end
    if self.tlxWarnCallout then
        local showWarn = (isInstalled and mode == "overwrite")
        self.tlxWarnCallout:SetShown(showWarn)
    end

    self:LayoutSystemCard()
end

local function GetShippedEditModeLayouts()
    local names = {}
    local seen = {}
    local meta = ns.Data and ns.Data.meta
    local hasEditModeMeta = false
    if type(meta) == "table" then
        if type(meta.editMode) == "table" then
            hasEditModeMeta = true
            for k in pairs(meta.editMode) do
                if type(k) == "string" and k ~= "" and not seen[k] then
                    seen[k] = true
                    names[#names + 1] = k
                end
            end
        end
        if #names == 0 and type(meta.editModeCandidates) == "table" and meta.channel ~= "forever" then
            hasEditModeMeta = true
            for k in pairs(meta.editModeCandidates) do
                if type(k) == "string" and k ~= "" and not seen[k] then
                    seen[k] = true
                    names[#names + 1] = k
                end
            end
        end
    end
    if not hasEditModeMeta then
        return 2, { "NemPvE", "NemPvP" }
    end
    table.sort(names)
    return #names, names
end

function UI:BuildSystemPage(page)
    local PAL = GetPalette()
    local hint = MakeText(page, 11.5)
    hint:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -2)
    hint:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    hint:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    hint:SetText(L["These change the game itself, not just addons. Each one is backed up first."])

    local card = CreateFrame("Frame", nil, page)
    card:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", -2, -12)
    card:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    self.systemCard = card

    local optCVars = MakeSelectableKPITile(card, {
        value   = tostring(CountCVars()),
        title   = L["UI & Gameplay CVars"] or "UI & Gameplay CVars",
        checked = true,
        compact = true,
    })
    optCVars:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    optCVars:SetPoint("RIGHT", card, "CENTER", -5, 0)
    optCVars:SetHeight(78)
    self.optCVars = optCVars
    self.cvarsDesc = optCVars.descFS

    local emCount = GetShippedEditModeLayouts()
    local optEditMode = MakeSelectableKPITile(card, {
        value   = tostring(emCount),
        title   = L["Edit Mode Layouts"] or "Edit Mode Layouts",
        checked = emCount > 0,
        compact = true,
    })
    optEditMode:SetPoint("TOPLEFT", card, "TOP", 5, 0)
    optEditMode:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    optEditMode:SetHeight(78)
    self.optEditMode = optEditMode
    self.editModeDesc = optEditMode.descFS

    local gfxTip = L["Applies Nem's competitive FPS/clarity quality settings (Projected Textures ON, low shadows/clutter). Never touches resolution, monitor, FPS cap, or GPU settings."]
    local optGraphicsCVars = MakeSelectableKPITile(card, {
        value   = tostring(CountGraphicsCVars()),
        title   = L["Graphics Quality Preset"] or "Graphics Quality Preset",
        checked = false,
        compact = true,
        onEnter = function(selfBtn)
            if not _G.GameTooltip then return end
            _G.GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine(L["Graphics Quality Preset"], 1, 1, 1)
            _G.GameTooltip:AddLine(gfxTip, 0.85, 0.88, 0.94, true)
            _G.GameTooltip:Show()
        end,
        onLeave = function()
            if _G.GameTooltip then _G.GameTooltip:Hide() end
        end,
    })
    optGraphicsCVars:SetPoint("TOPLEFT", optCVars, "BOTTOMLEFT", 0, -8)
    optGraphicsCVars:SetPoint("RIGHT", card, "CENTER", -5, 0)
    optGraphicsCVars:SetHeight(74)
    self.optGraphicsCVars = optGraphicsCVars
    self.graphicsCVarsDesc = optGraphicsCVars.descFS
    self.graphicsCVarsDesc:SetText(L["Opt-in. Quality tiers only; never touches resolution, monitor, FPS cap, or GPU."])

    local sndTip = L["Master 80%, Dialog 50%, SFX 35%, Ambience 15%, Music 0%, Error Speech OFF, Background Sound ON. Never touches your audio device."]
    local optSoundCVars = MakeSelectableKPITile(card, {
        value   = tostring(CountSoundCVars()),
        title   = L["Sound Volume Preset"] or "Sound Volume Preset",
        checked = false,
        compact = true,
        onEnter = function(selfBtn)
            if not _G.GameTooltip then return end
            _G.GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine(L["Sound Volume Preset"], 1, 1, 1)
            _G.GameTooltip:AddLine(sndTip, 0.85, 0.88, 0.94, true)
            _G.GameTooltip:Show()
        end,
        onLeave = function()
            if _G.GameTooltip then _G.GameTooltip:Hide() end
        end,
    })
    optSoundCVars:SetPoint("TOPLEFT", optEditMode, "BOTTOMLEFT", 0, -8)
    optSoundCVars:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    optSoundCVars:SetHeight(74)
    self.optSoundCVars = optSoundCVars
    self.soundCVarsDesc = optSoundCVars.descFS
    self.soundCVarsDesc:SetText(L["Opt-in. Balanced volume levels; never touches your audio device."])

    local rogueLong = L["Replaces this character's Cooldown Manager layouts with Nemreaper's Rogue layouts. Your current layouts are backed up first and restored if you click Restore my original settings."]
    local optRogue = MakeSelectableKPITile(card, {
        value   = "3",
        title   = L["Rogue Cooldown Manager layouts"] or "Rogue Cooldown Manager layouts",
        checked = IsPlayerRogue(),
        compact = true,
        onEnter = function(selfBtn)
            if not _G.GameTooltip then return end
            _G.GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine(L["Rogue Cooldown Manager layouts (this character)"], 1, 1, 1)
            _G.GameTooltip:AddLine(rogueLong, 0.85, 0.88, 0.94, true)
            _G.GameTooltip:Show()
        end,
        onLeave = function()
            if _G.GameTooltip then _G.GameTooltip:Hide() end
        end,
    })
    optRogue:SetPoint("TOPLEFT", optGraphicsCVars, "BOTTOMLEFT", 0, -8)
    optRogue:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    optRogue:SetHeight(56)
    self.optRogue = optRogue
    self.rogueDesc = optRogue.descFS
    self.rogueDesc:SetText(rogueLong)

    local isRogue = IsPlayerRogue()
    optRogue:SetChecked(isRogue)
    optRogue:SetEnabled(isRogue)
    optRogue:SetShown(isRogue)

    -- Myslot Class Keybinds & Macros opt-in card (Retail only; hidden on WoW Forever)
    local myslotCard = MakeCard(card)
    myslotCard:SetPoint("TOPLEFT", isRogue and optRogue or optGraphicsCVars, "BOTTOMLEFT", 0, -8)
    myslotCard:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    myslotCard:SetHeight(56)
    self.myslotCard = myslotCard

    local optMyslot = MakeFlatCheckBox(myslotCard, 16)
    optMyslot:SetPoint("TOPLEFT", myslotCard, "TOPLEFT", 12, -12)
    optMyslot:SetChecked(false)
    optMyslot:SetScript("OnClick", function(cb)
        local checked = cb:GetChecked() and true or false
        UI.selectedAddons = UI.selectedAddons or {}
        UI.selectedAddons["Myslot"] = checked
        UI:SaveSelections()
        UI:Refresh()
    end)
    local myslotTip = L["Injects only your class's PvE and PvP presets into /myslot. Level-1 safe: macros and keybinds apply immediately; re-import in /myslot at Level 10 and max level for newly learned spells."]
    optMyslot:SetScript("OnEnter", function(selfBtn)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine(L["Myslot Class Keybinds & Macros"], 1, 1, 1)
        _G.GameTooltip:AddLine(myslotTip, 0.85, 0.88, 0.94, true)
        _G.GameTooltip:Show()
    end)
    optMyslot:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    self.optMyslot = optMyslot

    local btnOpenMyslot = CreateFlatButton(myslotCard, 110, 24, L["Open /myslot"] or "Open /myslot", 10.5)
    btnOpenMyslot:SetPoint("RIGHT", myslotCard, "RIGHT", -12, 0)
    btnOpenMyslot:SetScript("OnClick", function()
        if ns.OpenMyslotUI then ns.OpenMyslotUI() end
    end)
    self.btnOpenMyslot = btnOpenMyslot

    local myslotTitle = MakeText(myslotCard, 11.5, "", "GameFontHighlight")
    myslotTitle:SetPoint("TOPLEFT", optMyslot, "TOPRIGHT", 10, 2)
    myslotTitle:SetPoint("RIGHT", btnOpenMyslot, "LEFT", -10, 0)
    myslotTitle:SetTextColor(1, 1, 1, 1)
    self.myslotTitle = myslotTitle

    local myslotDesc = MakeText(myslotCard, 10)
    myslotDesc:SetPoint("TOPLEFT", myslotTitle, "BOTTOMLEFT", 0, -2)
    myslotDesc:SetPoint("RIGHT", btnOpenMyslot, "LEFT", -10, 0)
    myslotDesc:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    self.myslotDesc = myslotDesc

    -- TalentLoadoutsEx card (Retail only; hidden on WoW Forever)
    local tlxCard = MakeCard(card)
    tlxCard:SetPoint("TOPLEFT", myslotCard, "BOTTOMLEFT", 0, -8)
    tlxCard:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    tlxCard:SetHeight(112)
    self.tlxCard = tlxCard

    local tlxHead = MakeSectionHeading(tlxCard, L["Talent Loadouts (TalentLoadoutsEx)"])
    tlxHead:SetPoint("TOPLEFT", tlxCard, "TOPLEFT", 1, -1)
    tlxHead:SetPoint("TOPRIGHT", tlxCard, "TOPRIGHT", -1, -1)
    tlxCard.header = tlxHead

    local tlxMetaPill = CreateFrame("Frame", nil, tlxHead, "BackdropTemplate")
    tlxMetaPill:SetSize(186, 18)
    tlxMetaPill:SetPoint("RIGHT", tlxHead, "RIGHT", -10, 0)
    ApplyBackdrop(tlxMetaPill, PAL.BG_WELL, 1, 1, 1, 0.10)
    local metaFS = tlxMetaPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    metaFS:SetPoint("CENTER", tlxMetaPill, "CENTER", 0, 0)
    metaFS:SetJustifyH("CENTER")
    metaFS:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    Reface(metaFS, 10, "")
    tlxMetaPill.text = metaFS
    self.tlxMetaPill = tlxMetaPill

    local tlxBody = CreateFrame("Frame", nil, tlxCard)
    tlxBody:SetPoint("TOPLEFT", tlxHead, "BOTTOMLEFT", 0, 0)
    tlxBody:SetPoint("BOTTOMRIGHT", tlxCard, "BOTTOMRIGHT", 0, 0)
    tlxCard.body = tlxBody

    local ctrlRow = CreateFrame("Frame", nil, tlxBody)
    ctrlRow:SetPoint("TOPLEFT", tlxBody, "TOPLEFT", 0, -10)
    ctrlRow:SetPoint("TOPRIGHT", tlxBody, "TOPRIGHT", 0, -10)
    ctrlRow:SetHeight(26)

    local modeLabel = MakeText(ctrlRow, 12, "", "GameFontHighlight")
    modeLabel:SetPoint("LEFT", ctrlRow, "LEFT", 14, 0)
    modeLabel:SetTextColor(1, 1, 1, 1)
    modeLabel:SetText(L["Import Mode"])
    self.tlxModeLabel = modeLabel

    local missingPill = CreateFrame("Frame", nil, ctrlRow, "BackdropTemplate")
    missingPill:SetSize(188, 22)
    missingPill:SetPoint("LEFT", ctrlRow, "LEFT", 14, 0)
    ApplyBackdrop(missingPill, PAL.BG_WELL, 1, 1, 1, 0.12)
    local missingFS = missingPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    missingFS:SetPoint("CENTER", missingPill, "CENTER", 0, 0)
    missingFS:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    missingFS:SetText(L["TalentLoadoutsEx not detected"])
    Reface(missingFS, 10.5, "")
    missingPill.text = missingFS
    missingPill:Hide()
    self.tlxMissingPill = missingPill

    local getItBtn = CreateFlatButton(ctrlRow, 72, 22, L["Get it"], 10.5)
    getItBtn:SetPoint("LEFT", missingPill, "RIGHT", 8, 0)
    getItBtn:SetScript("OnClick", function()
        UI:ShowURLPopup("Talent Loadout Ex", TLX_CURSEFORGE_URL)
    end)
    getItBtn:Hide()
    self.tlxGetItBtn = getItBtn

    local seg = MakeSegmentedControl(ctrlRow, {
        width = 288,
        height = 26,
        equalWidths = true,
        items = {
            { text = L["Additive"], value = "additive", tone = "class" },
            { text = L["Overwrite"], value = "overwrite", tone = "amber" },
            { text = L["Opt Out"], value = "optout", tone = "muted" },
        },
        get = function() return UI.talentLoadoutsMode or "optout" end,
        set = function(val) UI:SetTalentLoadoutsMode(val) end,
    })
    seg:SetPoint("RIGHT", ctrlRow, "RIGHT", -14, 0)
    self.tlxSegmented = seg

    local helperText = MakeText(tlxBody, 10.5)
    helperText:SetPoint("TOPLEFT", ctrlRow, "BOTTOMLEFT", 14, -8)
    helperText:SetPoint("RIGHT", tlxBody, "RIGHT", -14, 0)
    helperText:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    self.tlxHelperText = helperText

    local disabledNotice = MakeText(tlxBody, 10.5)
    disabledNotice:SetPoint("TOPLEFT", helperText, "BOTTOMLEFT", 0, -6)
    disabledNotice:SetPoint("RIGHT", tlxBody, "RIGHT", -14, 0)
    disabledNotice:SetTextColor(0.96, 0.77, 0.33, 1)
    disabledNotice:SetText("|cfff6c453" .. L["TalentLoadoutsEx is disabled — Install will enable it and reload once."] .. "|r")
    disabledNotice:Hide()
    self.tlxDisabledNotice = disabledNotice

    local warnCallout = CreateFrame("Frame", nil, tlxBody, "BackdropTemplate")
    warnCallout:SetPoint("TOPLEFT", helperText, "BOTTOMLEFT", 0, -8)
    warnCallout:SetPoint("RIGHT", tlxBody, "RIGHT", -14, 0)
    warnCallout:SetHeight(40)
    ApplyBackdrop(warnCallout, { 0.24, 0.17, 0.04, 0.85 }, 1.0, 0.72, 0.20, 0.70)
    local warnRail = warnCallout:CreateTexture(nil, "ARTWORK", nil, 1)
    warnRail:SetWidth(3)
    warnRail:SetPoint("TOPLEFT", warnCallout, "TOPLEFT", 1, -1)
    warnRail:SetPoint("BOTTOMLEFT", warnCallout, "BOTTOMLEFT", 1, 1)
    warnRail:SetColorTexture(0.96, 0.65, 0.14, 1.0)
    warnCallout.rail = warnRail

    local warnText = MakeText(warnCallout, 10.5)
    warnText:SetPoint("TOPLEFT", warnCallout, "TOPLEFT", 12, -6)
    warnText:SetPoint("RIGHT", warnCallout, "RIGHT", -10, 0)
    warnText:SetTextColor(1.0, 0.82, 0.32, 1.0)
    warnText:SetText(L["Warning: Overwrite replaces your current TalentLoadoutsEx loadouts. Your existing loadouts are backed up automatically before anything changes and can be restored at any time."])
    warnCallout.text = warnText
    warnCallout:Hide()
    self.tlxWarnCallout = warnCallout
    self.tlxWarnText = warnText

    self:UpdateMyslotCard()
    self:UpdateTalentLoadoutsCard()
end

-------------------------------------------------------------------------------
-- Step 4: Review & Install
-------------------------------------------------------------------------------
--- Counts the ticked profile rows, split by the mode that uses them, and the ticked rows
--- whose addon is turned off and gets turned on.
function UI:SelectionSummary()
    self = (type(self) == "table") and self or UI
    local sets = self.modeSets or PackAddonSets()
    local total, byTag, disabled, outOfDate = 0, {}, {}, {}
    for _, d in ipairs(self.ALL_ADDONS) do
        if Offered(d) and self.selectedAddons[d.folder] then
            local state = ns.AddonState and ns.AddonState(d.folder) or "missing"
            if state ~= "missing" then
                total = total + 1
                local tag = ModeTag(d, sets)
                byTag[tag] = (byTag[tag] or 0) + 1
                if state == "disabled" then
                    disabled[#disabled + 1] = d.title
                elseif state == "out_of_date" then
                    outOfDate[#outOfDate + 1] = d.title
                end
            end
        end
    end
    return total, byTag, disabled, outOfDate
end

function UI:BuildReviewText()
    self = (type(self) == "table") and self or UI
    local total, byTag, disabled, outOfDate = self:SelectionSummary()
    local lines = {}
    local function Add(s) lines[#lines + 1] = s end

    local parts = {}
    for _, tag in ipairs({ L["PvE + PvP"], L["PvE only"], L["PvP only"] }) do
        if byTag[tag] then parts[#parts + 1] = string_format("%d %s", byTag[tag], tag) end
    end
    local partStr = (#parts > 0) and (" (" .. table.concat(parts, ", ") .. ")") or ""
    Add("• " .. string_format(L["Profiles for %d addons"], total) .. partStr)
    if ReadCheck(self.optCVars, true) then
        Add("• " .. string_format(L["%d game settings (CVars)"], CountCVars()))
    end
    if ReadCheck(self.optGraphicsCVars, false) and CountGraphicsCVars() > 0 then
        Add("• " .. string_format(L["Graphics Quality Preset (%d CVars, hardware-agnostic)"], CountGraphicsCVars()))
    end
    if ReadCheck(self.optSoundCVars, false) and CountSoundCVars() > 0 then
        Add("• " .. string_format(L["Sound Volume Preset (%d CVars)"], CountSoundCVars()))
    end
    if ReadCheck(self.optEditMode, true) then
        local emCount, emNames = GetShippedEditModeLayouts()
        if emCount == 2 and emNames[1] == "NemPvE" and emNames[2] == "NemPvP" then
            Add("• " .. L["Edit Mode layouts NemPvE and NemPvP"])
        elseif emCount > 0 then
            Add("• " .. string_format(
                L["Edit Mode layouts: %s"] or "Edit Mode layouts: %s",
                table.concat(emNames, ", ")))
        end
    end
    if IsPlayerRogue() and ReadCheck(self.optRogue, false) then
        Add("• " .. L["Rogue Cooldown Manager layouts for this character"])
    end
    if not IsForeverClient() and ns.AddonState and ns.AddonState("TalentLoadoutsEx") ~= "missing" then
        local tlxMode = self.talentLoadoutsMode or "optout"
        if tlxMode == "additive" then
            local tlxPatch, tlxCount, tlxSpecs = GetTalentLoadoutsMeta()
            Add("• " .. string_format(
                L["TalentLoadoutsEx: Additive — %d loadouts (Patch %s, %d specs)"],
                tlxCount, tlxPatch, tlxSpecs))
        elseif tlxMode == "overwrite" then
            local tlxPatch, tlxCount = GetTalentLoadoutsMeta()
            Add("|cfff6c453• " .. string_format(
                L["TalentLoadoutsEx: Overwrite — replaces existing loadouts with %d loadouts (Patch %s, backed up first)"],
                tlxCount, tlxPatch) .. "|r")
        end
    end
    Add("• " .. L["The PvE and PvP addon sets, so each mode turns on only the addons it uses"])
    if outOfDate and #outOfDate > 0 then
        Add("|cfff6c453" .. string_format(
            L["Out of date (%d): %s. Enable 'Load out of date AddOns' (Character Select -> AddOns or Addon Manager) and reload."],
            #outOfDate, table.concat(outOfDate, ", ")) .. "|r")
    end
    Add("")
    if self.targetMode == "pvp" then
        Add(L["Starts in PvP. Type /NemPvE to switch."])
    elseif self.targetMode == "reload" then
        Add(L["Keeps your current mode. Type /NemPvE or /NemPvP to switch."])
    else
        Add(L["Starts in PvE. Type /NemPvP to switch."])
    end
    return table.concat(lines, "\n"), total, #disabled, byTag, disabled, outOfDate
end

function UI:BuildReviewPage(page)
    local PAL = GetPalette()

    -- 4-stat-tile summary row across the top: Profiles | CVars | Edit Mode layouts | Addons turned on
    local tileRow = CreateFrame("Frame", nil, page)
    tileRow:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    tileRow:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
    tileRow:SetHeight(74)

    local tileW = math_floor((FRAME_WIDTH - 32 - 30) / 4)
    local tileDefs = {
        { key = "profiles", label = L["Profiles"] or "Profiles" },
        { key = "cvars",    label = L["CVars"] or "CVars" },
        { key = "editmode", label = L["Edit Mode layouts"] or "Edit Mode layouts" },
        { key = "disabled", label = L["Addons turned on"] or "Addons turned on" },
    }
    self.reviewTiles = {}
    for idx, def in ipairs(tileDefs) do
        local tile = MakeCard(tileRow)
        tile:SetSize(tileW, 74)
        tile:SetPoint("TOPLEFT", tileRow, "TOPLEFT", (idx - 1) * (tileW + 10), 0)

        local valFS = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        valFS:SetPoint("TOPLEFT", tile, "TOPLEFT", 12, -10)
        valFS:SetText("0")
        valFS:SetTextColor(1, 1, 1, 1)
        Reface(valFS, 22, "")

        local lblFS = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lblFS:SetPoint("TOPLEFT", valFS, "BOTTOMLEFT", 0, -2)
        lblFS:SetPoint("RIGHT", tile, "RIGHT", -10, 0)
        lblFS:SetJustifyH("LEFT")
        lblFS:SetWordWrap(false)
        lblFS:SetText(string.upper(def.label))
        lblFS:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        Reface(lblFS, 9.5, "")

        local subFS = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        subFS:SetPoint("TOPLEFT", lblFS, "BOTTOMLEFT", 0, -2)
        subFS:SetPoint("RIGHT", tile, "RIGHT", -10, 0)
        subFS:SetJustifyH("LEFT")
        subFS:SetWordWrap(false)
        subFS:SetText("")
        subFS:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
        Reface(subFS, 9.5, "")

        tile.valFS = valFS
        tile.lblFS = lblFS
        tile.subFS = subFS
        self.reviewTiles[def.key] = tile
    end

    -- Compact amber addon chips card for disabled addons being enabled
    local chipsCard = MakeCard(page, { 0.96, 0.65, 0.14, 1.0 })
    chipsCard:SetPoint("TOPLEFT", tileRow, "BOTTOMLEFT", 0, -10)
    chipsCard:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -84)
    chipsCard:SetHeight(64)
    local chipsHead = chipsCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chipsHead:SetPoint("TOPLEFT", chipsCard, "TOPLEFT", 14, -9)
    chipsHead:SetText(string.upper(L["Addons being turned on"] or "Addons being turned on"))
    chipsHead:SetTextColor(1.0, 0.76, 0.30, 1)
    Reface(chipsHead, 10, "")
    chipsCard.headFS = chipsHead
    chipsCard.pool = {}
    chipsCard:Hide()
    self.reviewChipsCard = chipsCard

    -- Details card (mode + install breakdown, E3 machined 28px header strip)
    local detailsCard = MakeCard(page)
    detailsCard:SetPoint("TOPLEFT", tileRow, "BOTTOMLEFT", 0, -10)
    detailsCard:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -84)
    detailsCard:SetHeight(148)
    local detHead = MakeSectionHeading(detailsCard, L["Install Summary"] or "Install Summary")
    detHead:SetPoint("TOPLEFT", detailsCard, "TOPLEFT", 1, -1)
    detHead:SetPoint("TOPRIGHT", detailsCard, "TOPRIGHT", -1, -1)
    self.reviewText = MakeText(detailsCard, 11.5, "", "GameFontHighlight")
    self.reviewText:SetPoint("TOPLEFT", detHead, "BOTTOMLEFT", 11, -8)
    self.reviewText:SetPoint("RIGHT", detailsCard, "RIGHT", -14, 0)
    self.reviewText:SetTextColor(0.90, 0.93, 0.97, 1)
    self.reviewDetailsCard = detailsCard

    -- Clean calm emerald-left-bar backup confirmation card
    local backupConfirm = MakeCard(page, { 0.36, 0.78, 0.56, 1.0 })
    backupConfirm:SetPoint("TOPLEFT", detailsCard, "BOTTOMLEFT", 0, -10)
    backupConfirm:SetPoint("TOPRIGHT", detailsCard, "BOTTOMRIGHT", 0, -10)
    backupConfirm:SetHeight(52)
    local bcLead = MakeText(backupConfirm, 11)
    bcLead:SetPoint("TOPLEFT", backupConfirm, "TOPLEFT", 14, -10)
    bcLead:SetPoint("RIGHT", backupConfirm, "RIGHT", -14, 0)
    bcLead:SetTextColor(0.88, 0.92, 0.96, 1)
    bcLead:SetText("|cff93cfa7" .. (L["Automatic backup before install."] or "Automatic backup before install.") .. "|r "
        .. L["Before anything changes, your current settings for these addons, talent loadouts, game settings, Edit Mode layouts and Cooldown Manager are saved. Restore puts them back at any time."])
    self.reviewBackupCard = backupConfirm

    -- M5: Anchor "Only link this character" inside a dedicated action card directly in the Step 4 stack
    local altCard = MakeCard(page)
    altCard:SetPoint("TOPLEFT", backupConfirm, "BOTTOMLEFT", 0, -10)
    altCard:SetPoint("TOPRIGHT", backupConfirm, "BOTTOMRIGHT", 0, -10)
    altCard:SetHeight(50)
    self.reviewAltCard = altCard

    local btnApply = CreateFlatButton(altCard, 200, 26, L["Only link this character"], 11)
    btnApply:SetPoint("RIGHT", altCard, "RIGHT", -12, 0)
    if btnApply.SetMotionScriptsWhileDisabled then btnApply:SetMotionScriptsWhileDisabled(true) end
    btnApply:SetScript("OnClick", function()
        if not IsAccountInstalled() then return end
        AskConfirm(L["Apply the per-character settings to this character? The UI reloads."], function() UI:DoApply() end)
    end)
    btnApply:SetScript("OnEnter", function(selfBtn)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        _G.GameTooltip:AddLine(L["Only link this character"], 1, 1, 1)
        _G.GameTooltip:AddLine(L["For alts after Nem UI is installed on this account. Points this character at the installed profiles without changing account-wide settings."], 0.85, 0.88, 0.94, true)
        _G.GameTooltip:Show()
    end)
    btnApply:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    self.btnApply = btnApply

    local altDesc = MakeText(altCard, 10.5)
    altDesc:SetPoint("LEFT", altCard, "LEFT", 14, 0)
    altDesc:SetPoint("RIGHT", btnApply, "LEFT", -12, 0)
    altDesc:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    altDesc:SetText(L["For alts after Nem UI is installed on this account. Points this character at the installed profiles without changing account-wide settings."])
    altCard.desc = altDesc
end

function UI:UpdateReviewWidgets(text, total, nDisabled, byTag, disabledList)
    if self.reviewText then
        self.reviewText:SetText(text or "")
    end
    if self.reviewTiles then
        local tp = self.reviewTiles.profiles
        if tp then
            tp.valFS:SetText(tostring(total or 0))
            local pveBoth = byTag and byTag[L["PvE + PvP"]] or 0
            local pveOnly = byTag and byTag[L["PvE only"]] or 0
            local pvpOnly = byTag and byTag[L["PvP only"]] or 0
            tp.subFS:SetText(string_format("%d both · %d PvE · %d PvP", pveBoth, pveOnly, pvpOnly))
        end
        local tc = self.reviewTiles.cvars
        if tc then
            local on = ReadCheck(self.optCVars, true)
            local gfxOn = ReadCheck(self.optGraphicsCVars, false)
            local sndOn = ReadCheck(self.optSoundCVars, false)
            local totalCVars = (on and CountCVars() or 0)
                + (gfxOn and CountGraphicsCVars() or 0)
                + (sndOn and CountSoundCVars() or 0)
            tc.valFS:SetText(tostring(totalCVars))
            tc.subFS:SetText(totalCVars > 0 and (L["Account settings"] or "Account settings") or (L["Skipped"] or "Skipped"))
        end
        local te = self.reviewTiles.editmode
        if te then
            local emCount, emNames = GetShippedEditModeLayouts()
            local on = ReadCheck(self.optEditMode, true) and emCount > 0
            te.valFS:SetText(on and tostring(emCount) or "0")
            if on then
                local subLabel = (#emNames > 0) and table.concat(emNames, " & ") or "NemPvE & NemPvP"
                te.subFS:SetText(subLabel)
            else
                te.subFS:SetText(L["Skipped"] or "Skipped")
            end
        end
        local td = self.reviewTiles.disabled
        if td then
            td.valFS:SetText(tostring(nDisabled or 0))
            if (nDisabled or 0) > 0 then
                td.valFS:SetTextColor(1.0, 0.72, 0.24, 1)
                td.subFS:SetText(L["Auto-enabled on reload"] or "Auto-enabled on reload")
            else
                td.valFS:SetTextColor(1, 1, 1, 1)
                td.subFS:SetText(L["All already enabled"] or "All already enabled")
            end
        end
    end

    local chipsCard = self.reviewChipsCard
    local detailsCard = self.reviewDetailsCard
    if chipsCard and detailsCard then
        for _, chip in ipairs(chipsCard.pool) do chip:Hide() end
        if disabledList and #disabledList > 0 then
            local maxShow = math.min(#disabledList, 10)
            local cx, cy = 14, -26
            local maxW = FRAME_WIDTH - 64
            local rowsUsed = 1
            for i = 1, maxShow do
                local name = (i == maxShow and #disabledList > maxShow)
                    and string_format("+%d more", #disabledList - maxShow + 1)
                    or disabledList[i]
                local chip = chipsCard.pool[i]
                if not chip then
                    chip = CreateFrame("Frame", nil, chipsCard, "BackdropTemplate")
                    chip:SetHeight(20)
                    ApplyBackdrop(chip, { 0.26, 0.17, 0.04, 0.90 }, 0.96, 0.65, 0.14, 0.45)
                    local fs = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    fs:SetPoint("CENTER", chip, "CENTER", 0, 0)
                    fs:SetTextColor(1.0, 0.78, 0.34, 1)
                    Reface(fs, 10, "")
                    chip.label = fs
                    chipsCard.pool[i] = chip
                end
                chip.label:SetText(name)
                local cw = math_max(54, (chip.label.GetStringWidth and chip.label:GetStringWidth() or 48) + 14)
                if cx + cw > maxW and cx > 14 then
                    cx = 14
                    cy = cy - 24
                    rowsUsed = rowsUsed + 1
                end
                chip:SetWidth(cw)
                chip:ClearAllPoints()
                chip:SetPoint("TOPLEFT", chipsCard, "TOPLEFT", cx, cy)
                chip:Show()
                cx = cx + cw + 6
            end
            local chipsH = 30 + rowsUsed * 24 + 4
            chipsCard:SetHeight(chipsH)
            chipsCard:Show()
            detailsCard:ClearAllPoints()
            detailsCard:SetPoint("TOPLEFT", chipsCard, "BOTTOMLEFT", 0, -10)
            detailsCard:SetPoint("TOPRIGHT", chipsCard, "BOTTOMRIGHT", 0, -10)
        else
            chipsCard:Hide()
            detailsCard:ClearAllPoints()
            detailsCard:SetPoint("TOPLEFT", self.reviewTiles.profiles, "BOTTOMLEFT", 0, -10)
            detailsCard:SetPoint("TOPRIGHT", self.reviewTiles.disabled, "BOTTOMRIGHT", 0, -10)
        end
        -- M5: size summary details card tightly to measured content height (14px symmetric padding)
        local lineCount = 1
        if type(text) == "string" then
            local _, n = text:gsub("\n", "")
            lineCount = n + 1
        end
        local measured = self.reviewText and self.reviewText.GetStringHeight and self.reviewText:GetStringHeight() or 0
        local textH = (type(measured) == "number" and measured > 14) and math.ceil(measured) or (lineCount * 15)
        -- 10 (top head) + 18 (head) + 8 (gap) + textH + 14 (symmetric bottom padding)
        detailsCard:SetHeight(math_max(96, math.min(152, 36 + textH + 14)))
    end
end

-------------------------------------------------------------------------------
-- Own-setup path: the user's own PvE / PvP profiles become swaps. Writes nothing to addons.
-------------------------------------------------------------------------------
local OWN_ROW_H = 30

local function ProfileDropdown(parent, width)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if not ok or not dd then
        dd = CreateFlatButton(parent, width, 22, L["(don't swap)"], 11)
    end
    dd:SetWidth(width)
    return dd
end

local function SetupChoiceMenu(dd, choices, getValue, setValue)
    if not dd.SetupMenu then
        if ns.DiagLog then ns.DiagLog("setup", "own dropdown fallback button, no menu (choices=%d)", #choices) end
        return
    end
    dd:SetupMenu(function(_, root)
        root:CreateRadio(L["(don't swap)"], function() return getValue() == nil end, function() setValue(nil) end)
        for _, name in ipairs(choices) do
            root:CreateRadio(name, function() return getValue() == name end, function() setValue(name) end)
        end
    end)
    local mixin = _G.DropdownButtonMixin
    local event = mixin and mixin.Event and mixin.Event.OnMenuOpen
    if event and dd.RegisterCallback then
        pcall(dd.RegisterCallback, dd, event, function()
            if not ns.DiagLog then return end
            pcall(function()
                local wiz, menu = UI.frame, dd.menu
                ns.DiagLog("setup", "own dropdown opened choices=%d wizard=%s/%s menu=%s/%s shown=%s",
                    #choices, wiz and wiz:GetFrameStrata() or "nil", wiz and tostring(wiz:GetFrameLevel()) or "nil",
                    menu and menu:GetFrameStrata() or "nil", menu and tostring(menu:GetFrameLevel()) or "nil",
                    tostring(menu and menu:IsVisible() or false))
            end)
        end, dd)
    end
end

local function EditModeLayoutNames()
    local names = {}
    local ok, info = pcall(function() return C_EditMode and C_EditMode.GetLayouts and C_EditMode.GetLayouts() end)
    if ok and type(info) == "table" and type(info.layouts) == "table" then
        for _, l in ipairs(info.layouts) do
            if type(l) == "table" and type(l.layoutName) == "string" then names[#names + 1] = l.layoutName end
        end
    end
    table.sort(names)
    return names
end

local KNOWN_SAFE_OWN_PATH_DBS = {
    CHATTYNATOR_CONFIG = "Chattynator",
    BAGANATOR_CONFIG   = "Baganator",
    PLATYNATOR_CONFIG  = "Platynator",
    EnhanceQoLDB       = "EnhanceQoL",
}

local function ProfileNamesFromContainer(container)
    local out = {}
    if type(container) ~= "table" then return out end
    for k in pairs(container) do
        if type(k) == "string" and k ~= "" then
            out[#out + 1] = k
        end
    end
    table.sort(out)
    return out
end

--- M3: Supercharged Own-Setup discovery — Addon Sets, Edit Mode, MiniAuras, known safe
--- path-profile addons (Chattynator, Baganator, Platynator, EnhanceQoL), and AceDB addons.
function UI:CollectOwnChoices()
    local entries = {}
    local mgr = ns.NemAddonManager
    if mgr and type(mgr.GetProfileList) == "function" then
        local sets = mgr:GetProfileList()
        if type(sets) == "table" and #sets > 0 then
            entries[#entries + 1] = {
                kind = "addonSet",
                label = L["Addon Set"] or "Addon Set",
                choices = sets,
            }
        end
    end
    local layouts = EditModeLayoutNames()
    if #layouts > 0 then
        entries[#entries + 1] = { kind = "editmode", label = L["Edit Mode layout"], choices = layouts }
    end
    local owners = (ns.SavedVariableOwners and ns.SavedVariableOwners()) or {}
    local detected = (ns.DetectProfileAddons and ns.DetectProfileAddons()) or {}
    for _, hit in ipairs(detected) do
        if hit.confidence == "acedb" and type(hit.profiles) == "table" and #hit.profiles > 0 then
            local info = owners[hit.db]
            local label = (info and (info.plainTitle or info.title)) or hit.db
            entries[#entries + 1] = { kind = "acedb", db = hit.db, label = label, choices = hit.profiles }
        elseif hit.confidence == "adapter" and hit.targetType == "miniauras" then
            local profiles = ProfileNamesFromContainer(hit.container)
            if #profiles > 0 then
                local info = owners[hit.db]
                local label = (info and (info.plainTitle or info.title)) or "MiniAuras"
                entries[#entries + 1] = {
                    kind = "miniauras",
                    db = hit.db,
                    label = label,
                    choices = profiles,
                }
            end
        elseif hit.targetType == "global" and type(hit.path) == "string" and hit.path ~= ""
            and KNOWN_SAFE_OWN_PATH_DBS[hit.db] then
            local profiles = ProfileNamesFromContainer(hit.container)
            if #profiles > 0 then
                local info = owners[hit.db]
                local label = (info and (info.plainTitle or info.title)) or KNOWN_SAFE_OWN_PATH_DBS[hit.db]
                entries[#entries + 1] = {
                    kind = "global",
                    db = hit.db,
                    path = hit.path,
                    label = label,
                    choices = profiles,
                }
            end
        end
    end
    -- Pre-fill from swaps the user already has.
    local targets = ns.NUS and ns.NUS.GetTargets and ns.NUS:GetTargets()
    for _, e in ipairs(entries) do
        for _, t in ipairs(type(targets) == "table" and targets or {}) do
            local matches = type(t) == "table" and t.type == e.kind and (
                e.kind == "editmode"
                or e.kind == "addonSet"
                or e.kind == "miniauras"
                or (e.kind == "acedb" and t.sv == e.db)
                or (e.kind == "global" and t.path == e.path)
            )
            if matches then
                if t.enabled ~= false then
                    e.pve = (t.pve ~= "" and t.pve) or nil
                    e.pvp = (t.pvp ~= "" and t.pvp) or nil
                    for _, v in ipairs({ e.pve, e.pvp }) do
                        local listed = false
                        for _, c in ipairs(e.choices) do
                            if c == v then listed = true break end
                        end
                        if not listed then e.choices[#e.choices + 1] = v end
                    end
                end
                break
            end
        end
    end
    return entries
end

function UI:BuildOwnPage(page)
    local PAL = GetPalette()
    local heading = MakeText(page, 15, "", "GameFontHighlightLarge")
    heading:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -2)
    heading:SetText(L["Your own PvE and PvP setup"])
    heading:SetTextColor(1, 1, 1, 1)

    local hint = MakeText(page, 11)
    hint:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
    hint:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    hint:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    hint:SetText(L["Pick which of your own profiles each addon uses in PvE and in PvP. Nothing changes in your addons now: a swap only switches between profiles you already have. Other addons and game settings can be added later in /nemui, Add Swap."])

    -- M3: Quick 1-click addon-set snapshot toolbar for Own Setup users
    local snapBar = CreateFrame("Frame", nil, page)
    snapBar:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
    snapBar:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    snapBar:SetHeight(24)
    local btnSnapPvE = CreateFlatButton(snapBar, 210, 22,
        L["Snapshot current addons as PvE"] or "Snapshot current addons as PvE", 10.5)
    btnSnapPvE:SetPoint("LEFT", snapBar, "LEFT", 0, 0)
    btnSnapPvE:SetScript("OnClick", function()
        if ns.NemAddonManager and ns.NemAddonManager.SnapshotCurrentAddons then
            ns.NemAddonManager:SnapshotCurrentAddons("MyPvE")
            UI:PopulateOwnPage()
            for _, e in ipairs(UI.ownEntries or {}) do
                if e.kind == "addonSet" then e.pve = "MyPvE"; break end
            end
        end
    end)
    local btnSnapPvP = CreateFlatButton(snapBar, 210, 22,
        L["Snapshot current addons as PvP"] or "Snapshot current addons as PvP", 10.5)
    btnSnapPvP:SetPoint("LEFT", btnSnapPvE, "RIGHT", 8, 0)
    btnSnapPvP:SetScript("OnClick", function()
        if ns.NemAddonManager and ns.NemAddonManager.SnapshotCurrentAddons then
            ns.NemAddonManager:SnapshotCurrentAddons("MyPvP")
            UI:PopulateOwnPage()
            for _, e in ipairs(UI.ownEntries or {}) do
                if e.kind == "addonSet" then e.pvp = "MyPvP"; break end
            end
        end
    end)
    self.btnOwnSnapPvE = btnSnapPvE
    self.btnOwnSnapPvP = btnSnapPvP

    local head = CreateFrame("Frame", nil, page)
    head:SetPoint("TOPLEFT", snapBar, "BOTTOMLEFT", 0, -8)
    head:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    head:SetHeight(18)
    local hName = MakeText(head, 10, "")
    hName:SetPoint("LEFT", head, "LEFT", 8, 0)
    hName:SetText(string.upper(L["Addon"] or "Addon"))
    hName:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    local hPvP = MakeText(head, 10, "")
    hPvP:SetPoint("RIGHT", head, "RIGHT", -150, 0)
    hPvP:SetText(string.upper(L["PvP profile"] or "PvP profile"))
    hPvP:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    local hPvE = MakeText(head, 10, "")
    hPvE:SetPoint("RIGHT", head, "RIGHT", -360, 0)
    hPvE:SetText(string.upper(L["PvE profile"] or "PvE profile"))
    hPvE:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)

    local box = MakeCard(page)
    box:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    box:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -28, 6)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(FRAME_WIDTH - 80, OWN_ROW_H)
    if scroll.SetScrollChild then scroll:SetScrollChild(child) end
    self.ownChild = child
    self.ownRows = {}

    self.ownEmpty = MakeText(box, 12)
    self.ownEmpty:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -14)
    self.ownEmpty:SetPoint("RIGHT", box, "RIGHT", -14, 0)
    self.ownEmpty:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    self.ownEmpty:SetText(L["No addons with profiles were found. Add swaps by hand in /nemui, Add Swap."])
    self.ownEmpty:Hide()
end

function UI:PopulateOwnPage()
    self = (type(self) == "table") and self or UI
    local child = self.ownChild
    if not child then return end
    self.ownEntries = self:CollectOwnChoices()
    for i, e in ipairs(self.ownEntries) do
        local row = self.ownRows[i]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(OWN_ROW_H)
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -((i - 1) * OWN_ROW_H))
            row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
            row.label = MakeText(row, 12, nil, "GameFontHighlight")
            row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
            row.label:SetWidth(300)
            if row.label.SetWordWrap then row.label:SetWordWrap(false) end
            row.pvp = ProfileDropdown(row, 190)
            row.pvp:SetPoint("RIGHT", row, "RIGHT", -10, 0)
            row.pve = ProfileDropdown(row, 190)
            row.pve:SetPoint("RIGHT", row.pvp, "LEFT", -20, 0)
            self.ownRows[i] = row
        end
        row.label:SetText(e.label)
        SetupChoiceMenu(row.pve, e.choices, function() return e.pve end, function(v) e.pve = v end)
        SetupChoiceMenu(row.pvp, e.choices, function() return e.pvp end, function(v) e.pvp = v end)
        row:Show()
    end
    for i = #self.ownEntries + 1, #self.ownRows do self.ownRows[i]:Hide() end
    child:SetHeight(math_max(OWN_ROW_H, #self.ownEntries * OWN_ROW_H))
    if self.ownEmpty then self.ownEmpty:SetShown(#self.ownEntries == 0) end
end

--- Saves the picks as swaps in the active swap profile. Refuses while the pack's own
--- "NemUI" profile is active, so the user's picks never land in a profile Install rewrites.
function UI:SaveOwnSetup()
    self = (type(self) == "table") and self or UI
    local nus = ns.NUS
    local targets = nus and nus.GetTargets and nus:GetTargets()
    if type(targets) ~= "table" then return false, "no targets" end
    local active = nus.profiles and nus.profiles.ActiveName and nus.profiles:ActiveName()
    if active == "NemUI" then
        local msg = L["The NemUI swap profile is active. Switch to Default in /nemui, Profiles, then try again."]
        self:SetStatus(msg, "error")
        return false, msg
    end

    local saved = 0
    for _, e in ipairs(self.ownEntries or {}) do
        local found
        for _, t in ipairs(targets) do
            local matches = type(t) == "table" and t.type == e.kind and (
                e.kind == "editmode"
                or e.kind == "addonSet"
                or e.kind == "miniauras"
                or (e.kind == "acedb" and t.sv == e.db)
                or (e.kind == "global" and t.path == e.path)
            )
            if matches then
                found = t
                break
            end
        end
        if not (e.pve or e.pvp) then
            if found then found.enabled = false end
        else
            if not found then
                found = { type = e.kind, label = e.label }
                if e.kind == "acedb" then
                    found.sv = e.db
                elseif e.kind == "global" then
                    found.path = e.path
                end
                targets[#targets + 1] = found
            end
            found.enabled = true
            found.pve = e.pve or ""
            found.pvp = e.pvp or ""
            saved = saved + 1
        end
    end
    if nus.MarkConfigurationDirty then nus:MarkConfigurationDirty() end
    if nus.RefreshOptions then nus:RefreshOptions() end
    if ns.SetOnboardingState then ns.SetOnboardingState("swapper") end
    if ns.MarkCharacterSeen then ns.MarkCharacterSeen() end
    if ns.SetSkipSetup then ns.SetSkipSetup(true) end
    print((ns.prefix or "Nem: UI Swap: ") .. string_format(
        L["Saved %d swaps. Type /NemPvE or /NemPvP to switch. Change them any time in /nemui."], saved))
    if self.frame then self.frame:Hide() end
    self:RestoreParent()
    return true, saved
end

-- R3-1: Locate /nemui parent panel root so child modals hide it while open and restore it cleanly on close
local function GetNemUIParentFrame()
    local nus = (ns and ns.NUS) or _G.NemUISwap
    if type(nus) == "table" and type(nus.uiPanel) == "table" and type(nus.uiPanel.root) == "table" then
        return nus.uiPanel.root
    end
    local p = _G.NemUISwapOptionsPanel or _G.NemUISwapOptionsFrame
    if type(p) == "table" then return p end
    return nil
end

function UI:RestoreParent()
    self = self or UI
    if not self.reopenParent then return end
    self.reopenParent = false
    local parentFrame = GetNemUIParentFrame()
    if type(parentFrame) == "table" and type(parentFrame.Show) == "function" then
        parentFrame:Show()
        if type(parentFrame.Raise) == "function" then parentFrame:Raise() end
    end
end

-------------------------------------------------------------------------------
-- Main Frame Construction
-------------------------------------------------------------------------------
function UI:PlaceBody(offsetY)
    local f = self.frame
    if not (f and f.body) then return end
    if f.body.ClearAllPoints then f.body:ClearAllPoints() end
    f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 16, BODY_TOP - (offsetY or 0))
    f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, FOOTER_H)
end

function UI:CreateFrame()
    self = self or UI
    if self.frame then return self.frame end

    self:EnsureSelected()
    self.path = self.path or "nem"
    local PAL = GetPalette()
    local t = ComputeTiers()

    local f = CreateFrame("Frame", "NemUISetupFrame", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.RegisterForDrag then
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
    end
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    -- FULLSCREEN sits strictly above scrim + /nemui (DIALOG) and strictly below
    -- Blizzard WowStyle1DropdownTemplate menus, confirm, and urlDialog (FULLSCREEN_DIALOG).
    f:SetFrameStrata("FULLSCREEN")
    if f.SetToplevel then f:SetToplevel(true) end
    if f.SetFrameLevel then f:SetFrameLevel(200) end
    if UISpecialFrames and type(UISpecialFrames) == "table" then
        tinsert(UISpecialFrames, "NemUISetupFrame")
    end

    -- Full-screen dark modal scrim directly beneath the wizard (parented to f so Escape hides it
    -- automatically with zero OnHide script on f, preserving A7). Placed on DIALOG at level 190
    -- so it always dims /nemui (DIALOG, default level) + the world, yet can NEVER cover or dim
    -- /nemsetup (FULLSCREEN) regardless of Toplevel frame-level changes.
    local scrim = CreateFrame("Frame", "NemUISetupScrim", f)
    scrim:SetAllPoints(UIParent)
    scrim:SetFrameStrata("DIALOG")
    if scrim.SetFixedFrameStrata then scrim:SetFixedFrameStrata(true) end
    if scrim.SetFixedFrameLevel then scrim:SetFixedFrameLevel(true) end
    if scrim.SetFrameLevel then scrim:SetFrameLevel(190) end
    scrim:EnableMouse(true)
    local scrimTex = scrim:CreateTexture(nil, "BACKGROUND")
    scrimTex:SetAllPoints(true)
    scrimTex:SetColorTexture(0.016, 0.024, 0.039, 0.62)
    -- R3-1: Restore hidden /nemui parent when /nemsetup closes via Escape (preserves A7: zero OnHide on f, never marks seen)
    scrim:SetScript("OnHide", function()
        if not f:IsShown() then
            UI:RestoreParent()
        end
    end)
    f.scrim = scrim
    self.scrim = scrim

    -- 9-slice boosted outer drop shadow (18px) + 1.00-opaque matte S1 root canvas (NO grain on root canvas!)
    f.shadowTex = AttachDropShadow(f, 18)
    ApplyBackdrop(f, PAL.BG_CANVAS, 1, 1, 1, 0.11)

    -- B2: Keep canvasBay strictly above root f's opaque BackdropTemplate (+1) and strictly below
    -- chrome & S2 card containers (+2) so bayGlowTex + etched watermark render visibly in open bay.
    local baseLvl = (f.GetFrameLevel and f:GetFrameLevel()) or 200
    if type(baseLvl) ~= "number" then baseLvl = 200 end

    -- E1 + E2: De-crushed S1 bay (#0B101A -> #090D16, ZERO dark bottom/right vignette)
    -- + 460x380 pure-class nem-bayglow.tga + 2-pass etched emblem-watermark-setup.tga + 8px top/left shadows
    local canvasBay = CreateFrame("Frame", nil, f, "BackdropTemplate")
    canvasBay:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -83)
    canvasBay:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 47)
    if canvasBay.SetFrameLevel then canvasBay:SetFrameLevel(baseLvl + 1) end
    if canvasBay.SetClipsChildren then canvasBay:SetClipsChildren(true) end
    ApplyBackdrop(canvasBay, PAL.BG_CANVAS, 0, 0, 0, 0)
    local bayBot = PAL.BG_CANVAS_BOT or { 0.035, 0.051, 0.086, 1.00 }
    local baySatinGrad = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 0)
    baySatinGrad:SetAllPoints(true)
    SetGradientSafe(baySatinGrad, "VERTICAL",
        bayBot[1],        bayBot[2],        bayBot[3],        1.00,
        PAL.BG_CANVAS[1], PAL.BG_CANVAS[2], PAL.BG_CANVAS[3], 1.00)
    f.canvasBay = canvasBay
    f.baySatinGrad = baySatinGrad

    local bayGlowTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 1)
    bayGlowTex:SetSize(460, 380)
    bayGlowTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 24, -24)
    if bayGlowTex.SetTexture then bayGlowTex:SetTexture(BAYGLOW_TEX, "CLAMP", "CLAMP") end
    SetAdditiveSafe(bayGlowTex)
    DisablePixelSnap(bayGlowTex)
    f.bayGlowTex = bayGlowTex

    -- E2: 2-pass Laser-Etched Setup Emblem Watermark (256x256, BOTTOMRIGHT +28,-26)
    local watermarkShadowTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 2)
    watermarkShadowTex:SetSize(256, 256)
    watermarkShadowTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 29.5, -27.5)
    if watermarkShadowTex.SetTexture then watermarkShadowTex:SetTexture(WATERMARK_SETUP_TEX, "CLAMP", "CLAMP") end
    if watermarkShadowTex.SetBlendMode then watermarkShadowTex:SetBlendMode("BLEND") end
    if watermarkShadowTex.SetVertexColor then watermarkShadowTex:SetVertexColor(0, 0, 0, 0.40) end
    DisablePixelSnap(watermarkShadowTex)
    f.watermarkShadowTex = watermarkShadowTex

    local watermarkRimTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 3)
    watermarkRimTex:SetSize(256, 256)
    watermarkRimTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 28, -26)
    if watermarkRimTex.SetTexture then watermarkRimTex:SetTexture(WATERMARK_SETUP_TEX, "CLAMP", "CLAMP") end
    SetAdditiveSafe(watermarkRimTex)
    DisablePixelSnap(watermarkRimTex)
    f.watermarkRimTex = watermarkRimTex
    f.watermarkTex = watermarkRimTex
    f.watermarkFrameTex = nil
    f.watermarkMarkTex = nil
    f.studioVignetteGlow = nil
    f.bayVignetteBottom = nil
    f.bayVignetteRight = nil
    f.latticeTex = nil

    local bayTopShadow = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 5)
    bayTopShadow:SetHeight(8)
    bayTopShadow:SetPoint("TOPLEFT", canvasBay, "TOPLEFT", 0, 0)
    bayTopShadow:SetPoint("TOPRIGHT", canvasBay, "TOPRIGHT", 0, 0)
    SetGradientSafe(bayTopShadow, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.44)
    f.bayTopShadow = bayTopShadow

    local bayLeftShadow = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 5)
    bayLeftShadow:SetWidth(8)
    bayLeftShadow:SetPoint("TOPLEFT", canvasBay, "TOPLEFT", 0, 0)
    bayLeftShadow:SetPoint("BOTTOMLEFT", canvasBay, "BOTTOMLEFT", 0, 0)
    SetGradientSafe(bayLeftShadow, "HORIZONTAL", 0, 0, 0, 0.44, 0, 0, 0, 0)
    f.bayLeftShadow = bayLeftShadow

    -- Unified NemFramework v3.7 titlebar (44px): CNC #101724 + hairline grain + 260x44 H1 hex + 360px spotlight + E3 speculars
    local titleBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    titleBar:SetHeight(44)
    titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    if titleBar.SetFrameLevel then titleBar:SetFrameLevel(baseLvl + 2) end
    if titleBar.SetClipsChildren then titleBar:SetClipsChildren(true) end
    ApplyBackdrop(titleBar, PAL.BG_CHROME, 0, 0, 0, 0)
    ApplyBrushedGrain(titleBar, 0.055, 1)
    titleBar:EnableMouse(true)
    if titleBar.RegisterForDrag then
        titleBar:RegisterForDrag("LeftButton")
        titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
        titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    end
    f.titleBar = titleBar

    -- H1: Upgraded 2x single-layer flat-top 2D emblem hex collar (260x44, POT 512x128 crop 88/128, ADD, pure class color)
    local headerHex = titleBar:CreateTexture(nil, "BACKGROUND", nil, 2)
    headerHex:SetSize(260, 44)
    headerHex:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, 0)
    if headerHex.SetTexture then headerHex:SetTexture(HEADER_HEX_TEX, "CLAMP", "CLAMP") end
    if headerHex.SetTexCoord then headerHex:SetTexCoord(0, 1, 0, 88 / 128) end
    SetAdditiveSafe(headerHex)
    DisablePixelSnap(headerHex)
    f.headerHexTex = headerHex

    -- E2: Widened 360px top-left radial additive studio spotlight
    local studioGlow = titleBar:CreateTexture(nil, "ARTWORK", nil, -1)
    studioGlow:SetSize(360, 46)
    studioGlow:SetPoint("TOPLEFT", titleBar, "TOPLEFT", -48, 0)
    if studioGlow.SetTexture then studioGlow:SetTexture(GLOW_TEX) end
    if studioGlow.SetTexCoord then studioGlow:SetTexCoord(0, 1, 1, 0) end
    SetAdditiveSafe(studioGlow)
    DisablePixelSnap(studioGlow)
    f.studioGlow = studioGlow

    -- E3: 2px top class pipe + 1px white ADD specular hairline (0.08) + 14px top sheen (0.045 -> 0)
    local topHairline = f:CreateTexture(nil, "OVERLAY", nil, 2)
    topHairline:SetHeight(2)
    topHairline:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    topHairline:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    topHairline:SetColorTexture(t.lr, t.lg, t.lb, t.topLineAlpha)
    f.topHairline = topHairline

    local titleSpecular = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
    titleSpecular:SetHeight(1)
    titleSpecular:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, -1)
    titleSpecular:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, -1)
    titleSpecular:SetColorTexture(1, 1, 1, 0.08)
    SetAdditiveSafe(titleSpecular)
    f.titleSpecular = titleSpecular

    local titleSheen = titleBar:CreateTexture(nil, "ARTWORK", nil, 0)
    titleSheen:SetHeight(14)
    titleSheen:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, -2)
    titleSheen:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, -2)
    SetGradientSafe(titleSheen, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.045)
    SetAdditiveSafe(titleSheen)
    f.titleSheen = titleSheen

    -- Milled bottom groove (1px dark cut + 1px specular edge)
    local titleGrooveDark = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
    titleGrooveDark:SetHeight(1)
    titleGrooveDark:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 1)
    titleGrooveDark:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 1)
    titleGrooveDark:SetColorTexture(0, 0, 0, 0.65)
    f.titleGrooveDark = titleGrooveDark

    local titleDiv = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
    titleDiv:SetHeight(1)
    titleDiv:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    titleDiv:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
    titleDiv:SetColorTexture(1, 1, 1, 0.08)

    -- Recessed hex emblem bezel socket (36x36 nem-seat.tga) + dual-layer emblem (26x26) (M6)
    local seatBox = CreateFrame("Frame", nil, titleBar)
    seatBox:SetSize(36, 36)
    seatBox:SetPoint("LEFT", titleBar, "LEFT", 10, 0)
    local seatTex = seatBox:CreateTexture(nil, "ARTWORK", nil, -1)
    seatTex:SetAllPoints(true)
    if seatTex.SetTexture then seatTex:SetTexture(SEAT_TEX) end
    DisablePixelSnap(seatTex)
    f.emblemSeat = seatTex

    local emblemBox = CreateFrame("Frame", nil, seatBox)
    emblemBox:SetSize(26, 26)
    emblemBox:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
    local emblemFrameTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 0)
    emblemFrameTex:SetAllPoints(true)
    emblemFrameTex:SetTexture(EMBLEM_FRAME, nil, nil, "TRILINEAR")
    DisablePixelSnap(emblemFrameTex)
    local emblemMarkTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 1)
    emblemMarkTex:SetAllPoints(true)
    emblemMarkTex:SetTexture(EMBLEM_SETUP, nil, nil, "TRILINEAR")
    DisablePixelSnap(emblemMarkTex)
    emblemMarkTex:SetVertexColor(t.lr, t.lg, t.lb, 1)
    f.emblemFrameTex = emblemFrameTex
    f.emblemMarkTex = emblemMarkTex
    f.logo = seatBox

    -- Pure-white title + R3-8 full-title milled seam (65% solid core + 35%+24px right taper)
    local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("LEFT", seatBox, "RIGHT", 8, 3)
    title:SetText("Nem: " .. (L["UI Setup"] or "UI Setup"))
    Reface(title, 15, "")
    title:SetTextColor(1, 1, 1, 1)
    f.title = title

    -- R4-6: End glowing title underline trace at titleWidth + 8px so it never underlines /nemsetup
    local tw = title.GetUnboundedStringWidth and title:GetUnboundedStringWidth()
    if type(tw) ~= "number" then
        tw = title.GetStringWidth and title:GetStringWidth()
    end
    if type(tw) ~= "number" then tw = 110 end
    local totalTraceW = math_max(60, math.ceil(tw + 8))
    local coreW = math_max(36, math.ceil(totalTraceW * 0.65))
    local fadeW = math_max(20, totalTraceW - coreW)

    local milledSeam = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
    milledSeam:SetSize(math_max(68, totalTraceW + 4), 12)
    milledSeam:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, 3)
    if milledSeam.SetTexture then milledSeam:SetTexture(MILLED_TEX) end
    DisablePixelSnap(milledSeam)
    f.milledSeam = milledSeam

    local lightTrace = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
    lightTrace:SetSize(coreW, 2)
    lightTrace:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    SetAdditiveSafe(lightTrace)
    lightTrace:SetColorTexture(t.lr, t.lg, t.lb, t.traceAlpha)
    f.lightTrace = lightTrace
    f.lightTraceCore = lightTrace

    local lightTraceFade = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
    lightTraceFade:SetSize(fadeW, 2)
    lightTraceFade:SetPoint("TOPLEFT", lightTrace, "TOPRIGHT", 0, 0)
    SetAdditiveSafe(lightTraceFade)
    SetGradientSafe(lightTraceFade, "HORIZONTAL", t.lr, t.lg, t.lb, t.traceAlpha, t.lr, t.lg, t.lb, 0)
    f.lightTraceFade = lightTraceFade

    local slashCol = PAL.TEXT_SLASH or { 0.54, 0.59, 0.69, 1.00 }
    local slashHint = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slashHint:SetPoint("LEFT", title, "RIGHT", 8, -1)
    slashHint:SetText("/nemsetup")
    slashHint:SetTextColor(slashCol[1], slashCol[2], slashCol[3], 1)
    Reface(slashHint, 11, "")
    f.slashHint = slashHint

    -- Flat 26x26 nem-kit close-x button (zero legacy Blizzard UIPanelCloseButton)
    -- A7 + F9: never mark seen on OnHide; while first-run setup is incomplete, closing with X / Exit
    -- only hides the frame so /reload after downloading missing addons re-opens Setup dynamically.
    local function DismissSetup()
        if IsSetupComplete() then
            MarkOnboardingDismissed()
            if ns.MarkCharacterSeen then ns.MarkCharacterSeen() end
        end
        f:Hide()
        UI:RestoreParent()
    end

    local closeBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -9, 0)
    ApplyBackdrop(closeBtn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local closeIcon = MakeKitIcon(closeBtn, "close-x", 11, "OVERLAY")
    closeIcon:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeIcon:SetVertexColor(0.78, 0.84, 0.92, 1)
    closeBtn:SetScript("OnEnter", function()
        if closeBtn.SetBackdropColor then closeBtn:SetBackdropColor(0.78, 0.18, 0.18, 0.30) end
        if closeBtn.SetBackdropBorderColor then closeBtn:SetBackdropBorderColor(0.94, 0.27, 0.27, 0.55) end
        closeIcon:SetVertexColor(1, 1, 1, 1)
    end)
    closeBtn:SetScript("OnLeave", function()
        if closeBtn.SetBackdropColor then closeBtn:SetBackdropColor(0, 0, 0, 0) end
        if closeBtn.SetBackdropBorderColor then closeBtn:SetBackdropBorderColor(0, 0, 0, 0) end
        closeIcon:SetVertexColor(0.78, 0.84, 0.92, 1)
    end)
    closeBtn:SetScript("OnClick", DismissSetup)
    closeBtn.icon = closeIcon
    f.closeBtn = closeBtn
    self.closeBtn = closeBtn

    -- 4-node horizontal stepper bar under header (smooth grain-free dark satin + recessed groove + 2px core + ADD bloom)
    local stepperBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    stepperBar:SetHeight(38)
    stepperBar:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    stepperBar:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
    if stepperBar.SetFrameLevel then stepperBar:SetFrameLevel(baseLvl + 2) end
    ApplyBackdrop(stepperBar, PAL.BG_CHROME, 0, 0, 0, 0)
    local stepperDiv = stepperBar:CreateTexture(nil, "ARTWORK")
    stepperDiv:SetHeight(1)
    stepperDiv:SetPoint("BOTTOMLEFT", stepperBar, "BOTTOMLEFT", 0, 0)
    stepperDiv:SetPoint("BOTTOMRIGHT", stepperBar, "BOTTOMRIGHT", 0, 0)
    stepperDiv:SetColorTexture(1, 1, 1, 0.08)

    local segGap = 10
    local segW = math_floor((FRAME_WIDTH - 32 - segGap * (STEP_COUNT - 1)) / STEP_COUNT)
    self.stepperNodes = {}
    for idx = 1, STEP_COUNT do
        local seg = CreateFrame("Frame", nil, stepperBar)
        seg:SetSize(segW, 30)
        seg:SetPoint("LEFT", stepperBar, "LEFT", 16 + (idx - 1) * (segW + segGap), 0)

        local topWash = seg:CreateTexture(nil, "BACKGROUND", nil, 1)
        topWash:SetHeight(20)
        topWash:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, -1)
        topWash:SetPoint("TOPRIGHT", seg, "TOPRIGHT", 0, -1)
        SetAdditiveSafe(topWash)
        topWash:Hide()

        local groove = CreateFrame("Frame", nil, seg, "BackdropTemplate")
        groove:SetHeight(4)
        groove:SetPoint("BOTTOMLEFT", seg, "BOTTOMLEFT", 0, 2)
        groove:SetPoint("BOTTOMRIGHT", seg, "BOTTOMRIGHT", 0, 2)
        ApplyBackdrop(groove, PAL.BG_WELL, 1, 1, 1, 0.08)

        local barGlow = seg:CreateTexture(nil, "ARTWORK", nil, 1)
        barGlow:SetHeight(10)
        barGlow:SetPoint("BOTTOMLEFT", groove, "BOTTOMLEFT", 0, 0)
        barGlow:SetPoint("BOTTOMRIGHT", groove, "BOTTOMRIGHT", 0, 0)
        if barGlow.SetTexture then barGlow:SetTexture(GLOW_TEX) end
        SetAdditiveSafe(barGlow)
        DisablePixelSnap(barGlow)
        barGlow:Hide()

        local barTex = groove:CreateTexture(nil, "ARTWORK", nil, 2)
        barTex:SetHeight(2)
        barTex:SetPoint("LEFT", groove, "LEFT", 1, 0)
        barTex:SetPoint("RIGHT", groove, "RIGHT", -1, 0)
        barTex:Hide()

        -- B1: Crisp 10x10 nem-kit checkmark texture for completed steps (replaces unsupported U+2713 glyph in Prototype.ttf)
        local checkIcon = MakeKitIcon(seg, "check", 10, "OVERLAY")
        checkIcon:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, -5)
        checkIcon:Hide()

        local lbl = seg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, -4)
        lbl:SetPoint("TOPRIGHT", seg, "TOPRIGHT", 0, -4)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(string_format("%d  %s", idx, L[STEP_SHORT[idx]] or STEP_SHORT[idx]))
        Reface(lbl, 10.5, "")

        seg.topWash = topWash
        seg.groove = groove
        seg.bar = barTex
        seg.glow = barGlow
        seg.checkIcon = checkIcon
        seg.label = lbl
        self.stepperNodes[idx] = seg
    end
    f.stepperBar = stepperBar

    if f.RegisterEvent then
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            UI:OnCombatEnded()
        end
    end)

    -- R3-6: S-1 recessed well status banner with crisp 3px semantic left light rail (matches Safe-to-try callout)
    local statusStrip = CreateFrame("Frame", nil, f, "BackdropTemplate")
    statusStrip:SetPoint("TOPLEFT", f, "TOPLEFT", 16, BODY_TOP)
    statusStrip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, BODY_TOP)
    statusStrip:SetHeight(28)
    if statusStrip.SetFrameLevel then statusStrip:SetFrameLevel(baseLvl + 2) end
    ApplyBackdrop(statusStrip, { 0, 0, 0, 0 }, 1, 1, 1, 0.08)
    ApplyRecessedWell(statusStrip, { fillColor = PAL.BG_WELL })
    local accentBar = statusStrip:CreateTexture(nil, "ARTWORK", nil, 1)
    accentBar:SetWidth(3)
    accentBar:SetPoint("TOPLEFT", statusStrip, "TOPLEFT", 1, -1)
    accentBar:SetPoint("BOTTOMLEFT", statusStrip, "BOTTOMLEFT", 1, 1)
    accentBar:SetColorTexture(STATUS_STYLES.warn.bar[1], STATUS_STYLES.warn.bar[2], STATUS_STYLES.warn.bar[3], 1)
    statusStrip.accentBar = accentBar

    local dismissBtn = CreateFrame("Button", nil, statusStrip, "BackdropTemplate")
    dismissBtn:SetSize(20, 20)
    dismissBtn:SetPoint("RIGHT", statusStrip, "RIGHT", -6, 0)
    ApplyBackdrop(dismissBtn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local disIcon = MakeKitIcon(dismissBtn, "close-x", 9, "OVERLAY")
    disIcon:SetPoint("CENTER", dismissBtn, "CENTER", 0, 0)
    disIcon:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    dismissBtn:SetScript("OnEnter", function() disIcon:SetVertexColor(1, 1, 1, 1) end)
    dismissBtn:SetScript("OnLeave", function()
        disIcon:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    end)
    dismissBtn:SetScript("OnClick", function() UI:DismissStatus() end)
    statusStrip.dismissBtn = dismissBtn

    local statusStripText = statusStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusStripText:SetPoint("LEFT", statusStrip, "LEFT", 12, 0)
    statusStripText:SetPoint("RIGHT", dismissBtn, "LEFT", -8, 0)
    statusStripText:SetJustifyH("LEFT")
    if statusStripText.SetWordWrap then statusStripText:SetWordWrap(true) end
    Reface(statusStripText, 11, "")
    statusStrip.text = statusStripText
    statusStrip:Hide()
    f.statusStrip = statusStrip
    self.statusStrip = statusStrip

    local body = CreateFrame("Frame", nil, f)
    if body.SetFrameLevel then body:SetFrameLevel(baseLvl + 2) end
    f.body = body
    self:PlaceBody(0)

    f.pages = {}
    local function NewPage(key)
        local p = CreateFrame("Frame", nil, body)
        p:SetAllPoints(body)
        p:Hide()
        f.pages[key] = p
        return p
    end
    self:BuildWelcomePage(NewPage(1))
    self:BuildProfilesPage(NewPage(2))
    self:BuildSystemPage(NewPage(3))
    self:BuildReviewPage(NewPage(4))
    self:BuildOwnPage(NewPage("own"))

    -- Footer bar (S0-CNC #101724 + grain + E3 specular hairline + 10px bottom shadow + 320x44 class glow echo + version)
    local footer = CreateFrame("Frame", nil, f, "BackdropTemplate")
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    footer:SetHeight(46)
    if footer.SetFrameLevel then footer:SetFrameLevel(baseLvl + 2) end
    ApplyBackdrop(footer, PAL.BG_CHROME, 0, 0, 0, 0)
    ApplyBrushedGrain(footer, 0.038, 1, 0.37)
    local footerGrooveDark = footer:CreateTexture(nil, "ARTWORK", nil, 1)
    footerGrooveDark:SetHeight(1)
    footerGrooveDark:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
    footerGrooveDark:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)
    footerGrooveDark:SetColorTexture(0, 0, 0, 0.65)
    f.footerGrooveDark = footerGrooveDark
    local footerSpecular = footer:CreateTexture(nil, "ARTWORK", nil, 2)
    footerSpecular:SetHeight(1)
    footerSpecular:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, -1)
    footerSpecular:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -1)
    footerSpecular:SetColorTexture(1, 1, 1, 0.07)
    SetAdditiveSafe(footerSpecular)
    f.footerSpecular = footerSpecular
    local footerBottomShadow = footer:CreateTexture(nil, "ARTWORK", nil, 0)
    footerBottomShadow:SetHeight(10)
    footerBottomShadow:SetPoint("BOTTOMLEFT", footer, "BOTTOMLEFT", 0, 0)
    footerBottomShadow:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", 0, 0)
    SetGradientSafe(footerBottomShadow, "VERTICAL", 0, 0, 0, 0.30, 0, 0, 0, 0)
    f.footerBottomShadow = footerBottomShadow
    local footerGlow = footer:CreateTexture(nil, "BACKGROUND", nil, 2)
    footerGlow:SetSize(320, 44)
    footerGlow:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", 0, 0)
    if footerGlow.SetTexture then footerGlow:SetTexture(GLOW_TEX) end
    if footerGlow.SetTexCoord then footerGlow:SetTexCoord(0, 0.5, 0, 1) end
    SetAdditiveSafe(footerGlow)
    DisablePixelSnap(footerGlow)
    f.footerGlow = footerGlow
    local footerDiv = footer:CreateTexture(nil, "ARTWORK", nil, 1)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, -1)
    footerDiv:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -1)
    footerDiv:SetColorTexture(1, 1, 1, 0.08)
    f.footer = footer

    local vStr = tostring(ns.version or "v12.1.32")
    if vStr ~= "" and not vStr:match("^[vV]") then vStr = "v" .. vStr end
    local verCol = PAL.TEXT_VERSION or { 0.58, 0.65, 0.76, 1.00 }
    local versionFS = footer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    versionFS:SetPoint("CENTER", footer, "CENTER", 0, 0)
    versionFS:SetText(vStr)
    versionFS:SetTextColor(verCol[1], verCol[2], verCol[3], 1)
    Reface(versionFS, 11, "")
    f.versionFS = versionFS

    local btnBack = CreateFlatButton(footer, 120, 28, L["Back"], 11.5, "", "default")
    btnBack:SetPoint("LEFT", footer, "LEFT", 14, 0)
    btnBack:SetScript("OnClick", function() UI:GoBack() end)
    self.btnBack = btnBack

    local btnExit = CreateFlatButton(footer, 100, 28, L["Exit"] or "Exit", 11.5, "", "default")
    btnExit:SetPoint("LEFT", footer, "LEFT", 14, 0)
    btnExit:SetScript("OnClick", DismissSetup)
    f.btnExit = btnExit
    self.btnExit = btnExit

    -- Subtle step caption kept for programmatic callers (stepper bar carries visual progress)
    local stepLabel = footer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepLabel:SetPoint("CENTER", footer, "CENTER", 0, 0)
    stepLabel:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
    Reface(stepLabel, 10.5, "")
    stepLabel:Hide()
    self.stepLabel = stepLabel

    local btnNext = CreateFlatButton(footer, 144, 28, L["Next"], 11.5, "", "primary")
    btnNext:SetPoint("RIGHT", footer, "RIGHT", -14, 0)
    btnNext:SetScript("OnClick", function() UI:GoNext() end)
    self.btnNext = btnNext

    local btnInstall = CreateFlatButton(footer, 224, 28, L["Install & Reload"], 11.5, "", "primary")
    btnInstall.showLockWhenDisabled = true
    btnInstall:SetPoint("RIGHT", footer, "RIGHT", -14, 0)
    if btnInstall.SetMotionScriptsWhileDisabled then btnInstall:SetMotionScriptsWhileDisabled(true) end
    btnInstall:SetScript("OnClick", function() UI:DoInstall() end)
    btnInstall:Hide()
    self.btnInstall = btnInstall

    local btnSaveOwn = CreateFlatButton(footer, 164, 28, L["Save & Finish"], 11.5, "", "primary")
    btnSaveOwn:SetPoint("RIGHT", footer, "RIGHT", -14, 0)
    btnSaveOwn:SetScript("OnClick", function() UI:SaveOwnSetup() end)
    btnSaveOwn:Hide()
    self.btnSaveOwn = btnSaveOwn

    -- In-frame confirmation overlay (above NemUISetupFrame level 200)
    local confirm = CreateFrame("Frame", nil, f, "BackdropTemplate")
    confirm:SetSize(460, 145)
    confirm:SetPoint("CENTER", f, "CENTER", 0, 0)
    confirm:SetFrameStrata("FULLSCREEN_DIALOG")
    if confirm.SetToplevel then confirm:SetToplevel(true) end
    if confirm.SetFrameLevel then confirm:SetFrameLevel(220) end
    confirm:EnableMouse(true)
    AttachDropShadow(confirm, 12)
    ApplyBackdrop(confirm, PAL.BG_CANVAS, t.r, t.g, t.b, t.strokeAlpha)
    confirm.text = confirm:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    confirm.text:SetPoint("TOPLEFT", confirm, "TOPLEFT", 20, -20)
    confirm.text:SetPoint("TOPRIGHT", confirm, "TOPRIGHT", -20, -20)
    confirm.text:SetJustifyH("CENTER")
    confirm.text:SetTextColor(1, 1, 1, 1)
    if confirm.text.SetWordWrap then confirm.text:SetWordWrap(true) end
    Reface(confirm.text, 12, "")
    local yesBtn = CreateFlatButton(confirm, 110, 26, YES or "Yes", 11, "", "primary")
    yesBtn:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -10, 14)
    yesBtn:SetScript("OnClick", function()
        local fn = confirm.onAccept
        confirm:Hide()
        if fn then fn() end
    end)
    confirm.yesBtn = yesBtn
    local noBtn = CreateFlatButton(confirm, 110, 26, NO or "No", 11, "", "default")
    noBtn:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 10, 14)
    noBtn:SetScript("OnClick", function() confirm:Hide() end)
    confirm.noBtn = noBtn
    confirm:Hide()
    f.confirm = confirm
    self.confirm = confirm

    f.RefreshTheme = function() UI:RefreshTheme() end
    self:RefreshTheme()
    self:SetTargetMode(self.targetMode or "pve")
    self:GoToStep(1)
    f:Hide()
    return f
end

function UI:RefreshTheme()
    self = self or UI
    local f = self.frame
    if not f then return end
    local t = ComputeTiers()
    local Y = t.Y or ClassLuminance(t.r, t.g, t.b)
    local bayGlowA      = t.bayGlowA or Clamp(0.036 / Y, 0.068, 0.145)
    local watermarkRimA = t.watermarkRimA or Clamp(0.062 / Y, 0.09, 0.24)
    local headerHexA    = t.headerHexV37A or Clamp(0.065 / Y, 0.11, 0.28)
    local footerGlowA   = t.footerGlowA or Clamp(0.038 / Y, 0.055, 0.12)

    if f.bayGlowTex and f.bayGlowTex.SetVertexColor then
        f.bayGlowTex:SetVertexColor(t.r, t.g, t.b, bayGlowA)
    end
    if f.watermarkRimTex and f.watermarkRimTex.SetVertexColor then
        local wr = 0.85 * t.r + 0.15
        local wg = 0.85 * t.g + 0.15
        local wb = 0.85 * t.b + 0.15
        f.watermarkRimTex:SetVertexColor(wr, wg, wb, watermarkRimA)
    end
    if f.headerHexTex and f.headerHexTex.SetVertexColor then
        f.headerHexTex:SetVertexColor(t.r, t.g, t.b, headerHexA)
    end
    if f.studioGlow and f.studioGlow.SetVertexColor then
        f.studioGlow:SetVertexColor(t.r, t.g, t.b, Clamp(0.095 / Y, 0.14, 0.30))
    end
    if f.footerGlow and f.footerGlow.SetVertexColor then
        f.footerGlow:SetVertexColor(t.r, t.g, t.b, footerGlowA)
    end
    if f.topHairline and f.topHairline.SetColorTexture then
        f.topHairline:SetColorTexture(t.lr, t.lg, t.lb, t.topLineAlpha)
    end
    if f.emblemMarkTex and f.emblemMarkTex.SetVertexColor then
        f.emblemMarkTex:SetVertexColor(t.lr, t.lg, t.lb, 1)
    end
    if f.lightTraceCore and f.lightTraceCore.SetColorTexture then
        f.lightTraceCore:SetColorTexture(t.lr, t.lg, t.lb, t.traceAlpha)
    end
    if f.lightTraceFade then
        SetGradientSafe(f.lightTraceFade, "HORIZONTAL", t.lr, t.lg, t.lb, t.traceAlpha, t.lr, t.lg, t.lb, 0)
    end
    if self.cardHeaders then
        for _, h in ipairs(self.cardHeaders) do
            if h.Repaint then h:Repaint() end
        end
    end
    if self.systemTiles then
        for _, tile in ipairs(self.systemTiles) do
            if tile.Repaint then tile:Repaint() end
        end
    end
    if self.segmentedControls then
        for _, sc in ipairs(self.segmentedControls) do
            if sc.Repaint then sc:Repaint() end
        end
    end
    if self.tlxMetaPill and self.tlxMetaPill.SetBackdropBorderColor then
        local tlxInstalled = (not IsForeverClient()) and ns.AddonState and (ns.AddonState("TalentLoadoutsEx") ~= "missing")
        if tlxInstalled then
            self.tlxMetaPill:SetBackdropBorderColor(t.lr, t.lg, t.lb, 0.35)
        else
            self.tlxMetaPill:SetBackdropBorderColor(1, 1, 1, 0.10)
        end
    end
    if self.btnNext and self.btnNext.Repaint then self.btnNext:Repaint() end
    if self.btnInstall and self.btnInstall.Repaint then self.btnInstall:Repaint() end
    if self.btnSaveOwn and self.btnSaveOwn.Repaint then self.btnSaveOwn:Repaint() end
    if self.btnWowUpImport and self.btnWowUpImport.Repaint then self.btnWowUpImport:Repaint() end
    local wowUpBox = self.wowUpDialog or UI.wowUpDialog
    if wowUpBox then
        if wowUpBox.SetBackdropBorderColor then
            wowUpBox:SetBackdropBorderColor(t.r, t.g, t.b, 0.65)
        end
        if wowUpBox.fieldLabel and wowUpBox.fieldLabel.SetTextColor then
            wowUpBox.fieldLabel:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        end
        if wowUpBox.well and wowUpBox.well._paintBorder then
            wowUpBox.well._paintBorder()
        end
        if wowUpBox.closeBtn and wowUpBox.closeBtn.Repaint then wowUpBox.closeBtn:Repaint() end
        if wowUpBox.selectAllBtn and wowUpBox.selectAllBtn.Repaint then wowUpBox.selectAllBtn:Repaint() end
    end
end

-------------------------------------------------------------------------------
-- Step Navigation
-------------------------------------------------------------------------------
function UI:GoToStep(step)
    if type(self) ~= "table" then step = self self = UI end
    self = self or UI
    if step ~= "own" then
        step = tonumber(step) or 1
        if step < 1 then step = 1 end
        if step > STEP_COUNT then step = STEP_COUNT end
    end
    self.step = step
    local f = self.frame
    if not f then return end
    local activePage
    for key, page in pairs(f.pages) do
        local show = (key == step)
        page:SetShown(show)
        if show then activePage = page end
    end
    -- Designer Spec: 0.16s pure C++ RiseFrame fade when stepping across wizard pages
    if activePage and ns.UI and type(ns.UI.RiseFrame) == "function" then
        ns.UI.RiseFrame(activePage, { fromAlpha = 0.20, toAlpha = 1.0, duration = 0.16, smoothing = "OUT" })
    end
    -- O1: Keep laser-etched setup watermark always on behind 100% opaque S2 cards across all steps
    if f.watermarkShadowTex then f.watermarkShadowTex:SetShown(true) end
    if f.watermarkRimTex then f.watermarkRimTex:SetShown(true) end
    if step == 2 then
        self:BuildDisplayList()
        self:UpdateRowContent(math_floor((self.scrollBar and self.scrollBar:GetValue()) or 0))
    elseif step == "own" then
        self:PopulateOwnPage()
    end
    self:Refresh()
end

function UI:GoNext()
    self = (type(self) == "table") and self or UI
    if self.step == 1 and self.path == "own" then
        self:GoToStep("own")
    elseif type(self.step) == "number" and self.step < STEP_COUNT then
        self:GoToStep(self.step + 1)
    end
end

function UI:GoBack()
    self = (type(self) == "table") and self or UI
    if self.step == "own" then
        self:GoToStep(1)
    elseif type(self.step) == "number" and self.step > 1 then
        self:GoToStep(self.step - 1)
    end
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
function UI:UpdateCounters()
    self = self or UI
    local selectedCount = 0
    for _, addon in ipairs(self.ALL_ADDONS) do
        local isInstalled = ns.AddonState and ns.AddonState(addon.folder) ~= "missing"
        if Offered(addon) and self.selectedAddons[addon.folder] and isInstalled then
            selectedCount = selectedCount + 1
        end
    end
    if self.cntSelected then
        self.cntSelected:SetText(string_format("|cff33ff66" .. L["%d profiles selected"] .. "|r", selectedCount))
    end
    return selectedCount
end

local function VerifyLine(v)
    if v.pending then
        return "|cffffaa00" .. L["Checking the last install after the reload..."] .. "|r"
    end
    local function Names(t)
        local out = {}
        for k, val in pairs(t) do
            out[#out + 1] = (type(k) == "string" and k) or (type(val) == "string" and val) or tostring(k)
        end
        table.sort(out)
        return table.concat(out, ", ")
    end
    if v.failed and next(v.failed) then
        return "|cffff4444" .. string_format(L["Last install: not applied: %s. Run Install again to retry."], Names(v.failed)) .. "|r"
    elseif v.unknown and next(v.unknown) then
        return "|cffffaa00" .. string_format(L["Last install: could not check %s yet."], Names(v.unknown)) .. "|r"
    end
    return "|cff33ff66" .. L["Last install verified."] .. "|r"
end

local function SafePlain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    local isSec = _G.issecretvalue
    if isSec and (isSec(a) or isSec(b)) then
        if isSec(a) then a = nil end
        if isSec(b) then b = nil end
    end
    return (type(a) == "string" and a ~= "" and a) or nil, (type(b) == "string" and b ~= "" and b) or nil
end

local function HasAnySelectedAddon(self)
    local allAddons = self.ALL_ADDONS
    local selected = self.selectedAddons
    if type(allAddons) ~= "table" or type(selected) ~= "table" then return false end
    local addonState = ns.AddonState
    for i = 1, #allAddons do
        local addon = allAddons[i]
        if selected[addon.folder] and Offered(addon)
            and addonState and addonState(addon.folder) ~= "missing" then
            return true
        end
    end
    return false
end

-- Lightweight combat-exit update for an open setup panel (zero theme/review rebuilds).
function UI:UpdateCombatControls()
    self = self or UI
    local isSource = (ns.IsSourceAccount and ns.IsSourceAccount())
    local inCombat = (InCombatLockdown and InCombatLockdown())
    local canRun = not isSource and not inCombat
    local isInstalled = IsAccountInstalled()
    local hasBackup = ns.HasBackup and ns.HasBackup()

    if self.identStatus then
        if isSource or inCombat then
            if self.identStatus.GetText == nil or self.identStatus:GetText() ~= "" then
                self.identStatus:SetText("")
            end
            if self.identPill then self.identPill:Hide() end
        else
            local readyText = self._readyInstallText
            if not readyText then
                readyText = "|cff93cfa7" .. (L["Ready to install"] or "Ready to install") .. "|r"
                self._readyInstallText = readyText
            end
            if self.identStatus.GetText == nil or self.identStatus:GetText() ~= readyText then
                self.identStatus:SetText(readyText)
            end
            if self.identPill then self.identPill:Show() end
        end
    end
    if self.btnRestore then
        self.btnRestore:SetEnabled(canRun and hasBackup and true or false)
    end
    if self.btnApply then
        self.btnApply:SetEnabled(canRun and isInstalled and true or false)
    end
    if self.btnInstall then
        local isRogue = IsPlayerRogue()
        local tlxActive = (not IsForeverClient())
            and (self.talentLoadoutsMode == "additive" or self.talentLoadoutsMode == "overwrite")
            and ns.AddonState and (ns.AddonState("TalentLoadoutsEx") ~= "missing")
        local hasWork = HasAnySelectedAddon(self) or ReadCheck(self.optCVars, true)
            or ReadCheck(self.optGraphicsCVars, false) or ReadCheck(self.optSoundCVars, false)
            or ReadCheck(self.optEditMode, true)
            or (isRogue and ReadCheck(self.optRogue, false)) or tlxActive
        local nextEnabled = (canRun and hasWork and true or false)
        local prevEnabled = self.btnInstall.IsEnabled and (self.btnInstall:IsEnabled() == true)
        self.btnInstall:SetEnabled(nextEnabled)
        if prevEnabled ~= nextEnabled and self.btnInstall.Repaint then
            self.btnInstall:Repaint()
        end
    end
    self:UpdateStatusStrip()
end

function UI:Refresh()
    self = self or UI
    self:EnsureSelected()
    self:RefreshTheme()
    local selectedCount = self:UpdateCounters()
    self:UpdateWowUpImportButton()
    local f = self.frame

    local name, surname = SafePlain(_G.UnitNameUnmodified or UnitName, "player")
    if not name then
        name, surname = SafePlain(UnitName, "player")
    end
    local realm = SafePlain(GetRealmName)
    local className = SafePlain(UnitClass, "player") or "Class"
    local isRogue = IsPlayerRogue()
    local isSource = (ns.IsSourceAccount and ns.IsSourceAccount())
    local inCombat = (InCombatLockdown and InCombatLockdown())
    local canRun = not isSource and not inCombat
    local isInstalled = IsAccountInstalled()
    local hasBackup = ns.HasBackup and ns.HasBackup()

    if self.identTitle then
        local t = ComputeTiers()
        local hex = string_format("%02x%02x%02x",
            math_floor(t.accentText[1] * 255),
            math_floor(t.accentText[2] * 255),
            math_floor(t.accentText[3] * 255))
        -- G4: Avoid trailing "Name - " on blank-realm regional Forever servers; guard secret values.
        local charLabel
        if name and realm then
            charLabel = string_format("%s - %s", name, realm)
        elseif name and surname then
            charLabel = string_format("%s %s", name, surname)
        elseif name then
            charLabel = name
        else
            charLabel = "Player"
        end
        self.identTitle:SetText(string_format("%s  (|cff%s%s|r)", charLabel, hex, className))
    end
    if self.identSub then
        local snapVer = (ns.Data and ns.Data.meta and ns.Data.meta.version) or "?"
        self.identSub:SetText(string_format(L["Snapshot %s  ·  Nem UI"], snapVer))
    end
    -- Remove duplicate source-account/combat banner from character card: top red left-bar banner owns lockouts.
    if self.identStatus then
        if isSource then
            self.identStatus:SetText("")
            if self.identPill then self.identPill:Hide() end
        elseif inCombat then
            self.identStatus:SetText("")
            if self.identPill then self.identPill:Hide() end
        else
            self.identStatus:SetText("|cff93cfa7" .. (L["Ready to install"] or "Ready to install") .. "|r")
            if self.identPill then self.identPill:Show() end
        end
    end

    if self.backupStatus then
        if hasBackup then
            local dt = (ns.BackupDate and ns.BackupDate()) or L["unknown date"]
            local line = "|cff93cfa7" .. string_format(L["Backup from %s."], dt) .. "|r"
            local disabledBackedUp = GetDisabledBackedUpAddons()
            if #disabledBackedUp > 0 then
                line = line .. " |cfff6c453(" .. string_format(L["%d not loaded before restore"], #disabledBackedUp) .. ")|r"
            end
            self.backupStatus:SetText(line)
        else
            self.backupStatus:SetText("|cff7a8699" .. L["No backup yet. Install takes one before changing anything."] .. "|r")
        end
    end
    if self.btnRestore then
        self.btnRestore:SetShown(hasBackup and true or false)
        self.btnRestore:SetEnabled(canRun and hasBackup and true or false)
    end
    if self.verifyStatus then
        local key = CurrentCharKey()
        local dashKey = ns.DashKey and ns.DashKey()
        local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
        local v = sv and sv.verify and ((key ~= nil and sv.verify[key]) or (dashKey ~= nil and sv.verify[dashKey]))
        self.verifyStatus:SetText(type(v) == "table" and VerifyLine(v) or "")
    end
    self:LayoutBackupCard()
    if self.cbSkipSetup then
        local skipVal = (ns.GetSkipSetup and ns.GetSkipSetup())
            or (_G.NemUISwapSV and _G.NemUISwapSV.onboarding and _G.NemUISwapSV.onboarding.skipSetup == true)
            or false
        self.cbSkipSetup:SetChecked(skipVal and true or false)
    end
    if self.btnUpdatesOnly then
        local updCount = self:CountAvailableUpdates()
        local showUpd = updCount > 0
        self.btnUpdatesOnly:SetShown(showUpd)
        if showUpd then
            self.btnUpdatesOnly:SetText(string_format(
                L["Select Updates Only (%d)"] or "Select Updates Only (%d)", updCount))
        end
        if self.wowUpDivider then
            self.wowUpDivider:ClearAllPoints()
            self.wowUpDivider:SetPoint("LEFT", showUpd and self.btnUpdatesOnly or self.btnSelectNone, "RIGHT", 10, 0)
        end
    end
    if self.modeCard then self.modeCard:SetShown(self.path ~= "own") end
    if self.pathRadios then
        for p, btn in pairs(self.pathRadios) do btn:SetChecked(p == (self.path or "nem")) end
    end

    -- System page (E4 selectable KPI tiles: sync dynamic count + descriptions)
    if self.optCVars and self.optCVars.valFS then
        self.optCVars.valFS:SetText(tostring(CountCVars()))
    end
    if self.optGraphicsCVars and self.optGraphicsCVars.valFS then
        self.optGraphicsCVars.valFS:SetText(tostring(CountGraphicsCVars()))
    end
    if self.optSoundCVars and self.optSoundCVars.valFS then
        self.optSoundCVars.valFS:SetText(tostring(CountSoundCVars()))
    end
    local emCount, emNames = GetShippedEditModeLayouts()
    if self.optEditMode then
        if self.optEditMode.valFS then
            self.optEditMode.valFS:SetText(tostring(emCount))
        end
        if emCount == 0 then
            self.optEditMode:SetChecked(false)
            self.optEditMode:SetEnabled(false)
        else
            self.optEditMode:SetEnabled(true)
        end
    end
    if self.optRogue then
        self.optRogue:SetEnabled(isRogue)
        if not isRogue then self.optRogue:SetChecked(false) end
        self.optRogue:SetShown(isRogue)
        if self.rogueDesc then self.rogueDesc:SetShown(isRogue) end
    end
    if self.cvarsDesc then
        self.cvarsDesc:SetText(string_format(
            L["%d account settings, such as UI scale, nameplates and chat."], CountCVars()))
    end
    if self.editModeDesc then
        local desc
        if emCount == 0 then
            desc = L["No compatible Edit Mode layouts are available for this client."]
                or "No compatible Edit Mode layouts are available for this client."
        elseif emCount == 2 then
            desc = L["Adds two Edit Mode layouts. Your own layouts are kept."]
        else
            desc = string_format(
                L["Adds %d Edit Mode layout(s) (%s). Your own layouts are kept."]
                    or "Adds %d Edit Mode layout(s) (%s). Your own layouts are kept.",
                emCount, table.concat(emNames, ", "))
        end
        if emCount > 0 and not EditModeReady() then
            desc = desc .. "\n|cffffaa00" .. L["Edit Mode is still loading. Install waits for it."] .. "|r"
        end
        self.editModeDesc:SetText(desc)
    end
    self:UpdateMyslotCard()
    self:UpdateTalentLoadoutsCard()

    -- Review page (4-stat tiles + compact amber chips + details + backup confirmation + alt action card)
    local disabledCount = 0
    if self.reviewText then
        local text, total, nDisabled, byTag, disabledList = self:BuildReviewText()
        disabledCount = nDisabled
        self:UpdateReviewWidgets(text, total, nDisabled, byTag, disabledList)
    end
    if self.reviewAltCard then
        self.reviewAltCard:SetShown(isInstalled and true or false)
    end
    if self.btnApply then
        self.btnApply:SetShown(isInstalled and true or false)
        self.btnApply:SetEnabled(canRun and isInstalled and true or false)
    end
    if self.btnInstall then
        if disabledCount > 0 then
            self.btnInstall:SetText(string_format(L["Turn on %d addons & Reload"], disabledCount))
        else
            self.btnInstall:SetText(L["Install & Reload"])
        end
        local tlxActive = (not IsForeverClient())
            and (self.talentLoadoutsMode == "additive" or self.talentLoadoutsMode == "overwrite")
            and ns.AddonState and (ns.AddonState("TalentLoadoutsEx") ~= "missing")
        local hasWork = selectedCount > 0 or ReadCheck(self.optCVars, true)
            or ReadCheck(self.optGraphicsCVars, false) or ReadCheck(self.optSoundCVars, false)
            or ReadCheck(self.optEditMode, true)
            or (isRogue and ReadCheck(self.optRogue, false)) or tlxActive
        self.btnInstall:SetEnabled(canRun and hasWork and true or false)
        if self.btnInstall.Repaint then self.btnInstall:Repaint() end
    end

    -- Stepper bar + footer state (E4 / R4-4 / B1: active=2px bright class underline + top class wash + white text;
    -- completed=1px 45% alpha underline + 10x10 nem-kit checkIcon + soft slate text)
    local step = self.step or 1
    if self.stepperNodes then
        local PAL = GetPalette()
        local t = ComputeTiers()
        local activeIdx = (step == "own") and 2 or (tonumber(step) or 1)
        for idx, seg in ipairs(self.stepperNodes) do
            if step == "own" and idx > 2 then
                seg:Hide()
            else
                seg:Show()
                local titleText = (step == "own" and idx == 2)
                    and (L["Your own setup"] or "Your own setup")
                    or (L[STEP_SHORT[idx]] or STEP_SHORT[idx])
                if idx < activeIdx then
                    if seg.checkIcon then
                        if seg.checkIcon.SetVertexColor then
                            seg.checkIcon:SetVertexColor(t.lr, t.lg, t.lb, 1)
                        end
                        seg.checkIcon:Show()
                    end
                    if seg.label.ClearAllPoints then seg.label:ClearAllPoints() end
                    seg.label:SetPoint("TOPLEFT", seg, "TOPLEFT", 14, -4)
                    seg.label:SetPoint("TOPRIGHT", seg, "TOPRIGHT", 0, -4)
                    seg.label:SetText(titleText)
                    seg.bar:SetHeight(1)
                    seg.bar:SetColorTexture(t.lr, t.lg, t.lb, 0.45)
                    seg.bar:Show()
                    if seg.topWash then seg.topWash:Hide() end
                    if seg.glow then
                        if seg.glow.SetVertexColor then
                            seg.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeIdleA * 0.45)
                        end
                        seg.glow:Show()
                    end
                    seg.label:SetTextColor(0.64, 0.71, 0.82, 1)
                elseif idx == activeIdx then
                    if seg.checkIcon then seg.checkIcon:Hide() end
                    if seg.label.ClearAllPoints then seg.label:ClearAllPoints() end
                    seg.label:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, -4)
                    seg.label:SetPoint("TOPRIGHT", seg, "TOPRIGHT", 0, -4)
                    seg.label:SetText(string_format("%d  %s", idx, titleText))
                    seg.bar:SetHeight(2)
                    seg.bar:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
                    seg.bar:Show()
                    if seg.topWash then
                        SetGradientSafe(seg.topWash, "VERTICAL", t.r, t.g, t.b, 0, t.r, t.g, t.b, 0.14)
                        SetAdditiveSafe(seg.topWash)
                        seg.topWash:Show()
                    end
                    if seg.glow then
                        if seg.glow.SetVertexColor then
                            seg.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeIdleA)
                        end
                        seg.glow:Show()
                    end
                    seg.label:SetTextColor(1, 1, 1, 1)
                else
                    if seg.checkIcon then seg.checkIcon:Hide() end
                    if seg.label.ClearAllPoints then seg.label:ClearAllPoints() end
                    seg.label:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, -4)
                    seg.label:SetPoint("TOPRIGHT", seg, "TOPRIGHT", 0, -4)
                    seg.label:SetText(string_format("%d  %s", idx, titleText))
                    seg.bar:Hide()
                    if seg.topWash then seg.topWash:Hide() end
                    if seg.glow then seg.glow:Hide() end
                    seg.label:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
                end
            end
        end
    end
    if self.stepLabel then
        if step == "own" then
            self.stepLabel:SetText(string_format(L["Step %d of %d"], 2, 2))
        else
            self.stepLabel:SetText(string_format(L["Step %d of %d"], step, STEP_COUNT))
        end
    end
    local showBack = (step ~= 1)
    if self.btnBack then self.btnBack:SetShown(showBack) end
    if self.btnExit then
        if self.btnExit.ClearAllPoints then self.btnExit:ClearAllPoints() end
        if showBack and self.btnBack then
            self.btnExit:SetPoint("LEFT", self.btnBack, "RIGHT", 8, 0)
        elseif f and f.footer then
            self.btnExit:SetPoint("LEFT", f.footer, "LEFT", 14, 0)
        end
        self.btnExit:Show()
    end
    if self.btnNext then self.btnNext:SetShown(step ~= "own" and step ~= STEP_COUNT) end
    if self.btnInstall then self.btnInstall:SetShown(step == STEP_COUNT) end
    if self.btnSaveOwn then self.btnSaveOwn:SetShown(step == "own") end

    self:UpdateStatusStrip()
    if step == 2 and self.scrollBar then
        self:UpdateRowContent(math_floor(self.scrollBar:GetValue() or 0))
    end
end

-------------------------------------------------------------------------------
-- Public Module API
-------------------------------------------------------------------------------
function UI:Open(isFirstTimeOnboarding)
    if type(self) ~= "table" then
        isFirstTimeOnboarding = self
        self = UI
    end
    self = self or UI
    -- G3: Never open fullscreen modal scrim over combat lockdown.
    if InCombatLockdown and InCombatLockdown() then
        print((ns.prefix or "|cff26d1ffNem: UI Swap|r: ") .. (L["Leave combat first."] or "Leave combat first."))
        return false
    end
    self.isProfileUpdateFlow = false
    self.explicitTlxOptOut = false
    if isFirstTimeOnboarding ~= nil then
        self.isFirstTimeOnboarding = isFirstTimeOnboarding and true or false
    end
    local f = self:CreateFrame()
    if self.systemDefaultsOverriddenByUpdate then
        self.systemDefaultsOverriddenByUpdate = false
        if self.optCVars then self.optCVars:SetChecked(true) end
        if self.optGraphicsCVars then self.optGraphicsCVars:SetChecked(false) end
        if self.optSoundCVars then self.optSoundCVars:SetChecked(false) end
        if self.optEditMode then self.optEditMode:SetChecked(true) end
        if self.optRogue then self.optRogue:SetChecked(IsPlayerRogue()) end
    end
    -- R3-1: Temporarily hide parent /nemui panel while /nemsetup modal is open
    local parentFrame = GetNemUIParentFrame()
    if parentFrame and parentFrame ~= f and parentFrame.IsShown and parentFrame:IsShown() then
        self.reopenParent = true
        parentFrame:Hide()
    end
    if self.scrim then
        if self.scrim.SetFrameStrata then self.scrim:SetFrameStrata("DIALOG") end
        if self.scrim.SetFixedFrameStrata then self.scrim:SetFixedFrameStrata(true) end
        if self.scrim.SetFixedFrameLevel then self.scrim:SetFixedFrameLevel(true) end
        if self.scrim.SetFrameLevel then self.scrim:SetFrameLevel(190) end
        self.scrim:Show()
    end
    if f.SetFrameStrata then f:SetFrameStrata("FULLSCREEN") end
    if f.SetFrameLevel then f:SetFrameLevel(200) end
    f:Show()
    if f.Raise then f:Raise() end
    -- B2: Re-sync relative levels after Show/Raise (Toplevel can shift f's level) so canvasBay stays
    -- strictly above f (+1) and chrome/cards stay strictly above canvasBay (+2), and refresh theme colors.
    local baseLvl = (f.GetFrameLevel and f:GetFrameLevel()) or 200
    if type(baseLvl) ~= "number" then baseLvl = 200 end
    if f.canvasBay and f.canvasBay.SetFrameLevel then f.canvasBay:SetFrameLevel(baseLvl + 1) end
    if f.titleBar and f.titleBar.SetFrameLevel then f.titleBar:SetFrameLevel(baseLvl + 2) end
    if f.stepperBar and f.stepperBar.SetFrameLevel then f.stepperBar:SetFrameLevel(baseLvl + 2) end
    if f.statusStrip and f.statusStrip.SetFrameLevel then f.statusStrip:SetFrameLevel(baseLvl + 2) end
    if f.body and f.body.SetFrameLevel then f.body:SetFrameLevel(baseLvl + 2) end
    if f.footer and f.footer.SetFrameLevel then f.footer:SetFrameLevel(baseLvl + 2) end
    if f.listBottomFadeFrame and f.listBottomFadeFrame.SetFrameLevel then
        local listLvl = f.listContainer and f.listContainer.GetFrameLevel and f.listContainer:GetFrameLevel()
        if type(listLvl) ~= "number" then listLvl = baseLvl + 3 end
        f.listBottomFadeFrame:SetFrameLevel(listLvl + 5)
    end
    if f.RegisterEvent then
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    self:RefreshTheme()
    self:GoToStep(1)
end

function UI:Show()
    self = self or UI
    self:Open()
end

function UI:Hide()
    self = self or UI
    if self.scrim then self.scrim:Hide() end
    if self.frame then self.frame:Hide() end
    SyncCombatRegenEvent(self)
    self:RestoreParent()
end

function UI:Toggle()
    self = self or UI
    local f = self:CreateFrame()
    if f:IsShown() then
        f:Hide()
        SyncCombatRegenEvent(self)
        self:RestoreParent()
    else
        self:Open()
    end
end

function UI:ResumePendingInstall()
    self = self or UI
    local pending = ns.GetPendingInstall and ns.GetPendingInstall() or nil
    if type(pending) ~= "table" then
        return false
    end

    -- Never call ns.Install() or ReloadUI() from login/timer context (F-T1/F-T2).
    if ns.ShowResumeInstallCard then
        local shown = ns.ShowResumeInstallCard(pending)
        return shown ~= false
    end

    -- Fallback without the resume card: restore the saved choices on the Review step and
    -- let the user's click on Install & Reload finish it.
    if ns.ConsumePendingInstall then ns.ConsumePendingInstall() end
    if ns.ClearPendingInstall then ns.ClearPendingInstall() end

    self:Open()
    if type(pending.selected) == "table" then
        self.selectedInitialized = true
        self.selectedAddons = {}
        for k, v in pairs(pending.selected) do
            self.selectedAddons[k] = v and true or false
        end
        self:SaveSelections()
    end
    if type(pending.options) == "table" then
        if self.optCVars and pending.options.cvars ~= nil then
            self.optCVars:SetChecked(pending.options.cvars and true or false)
        end
        if self.optGraphicsCVars and pending.options.graphicsCVars ~= nil then
            self.optGraphicsCVars:SetChecked(pending.options.graphicsCVars and true or false)
        end
        if self.optSoundCVars and pending.options.soundCVars ~= nil then
            self.optSoundCVars:SetChecked(pending.options.soundCVars and true or false)
        end
        if self.optEditMode and pending.options.editMode ~= nil then
            self.optEditMode:SetChecked(pending.options.editMode and true or false)
        end
        if self.optRogue and pending.options.rogue ~= nil then
            self.optRogue:SetChecked((IsPlayerRogue() and pending.options.rogue) and true or false)
        end
        if pending.options.talentLoadoutsMode ~= nil then
            local pm = pending.options.talentLoadoutsMode
            if not IsForeverClient() and (pm == "additive" or pm == "overwrite") then
                self.talentLoadoutsMode = pm
            else
                self.talentLoadoutsMode = "optout"
            end
        end
        if pending.options.profileUpdateOnly == true then
            self.isProfileUpdateFlow = true
            self.systemDefaultsOverriddenByUpdate = true
        end
        if pending.options.explicitTalentLoadoutsOptOut == true then
            self.explicitTlxOptOut = true
        end
    end
    if type(pending.targetMode) == "string" and pending.targetMode ~= "" then
        self:SetTargetMode(pending.targetMode)
    end
    self.path = "nem"
    self:GoToStep(STEP_COUNT)

    local count = (type(pending.enabledAddons) == "table") and #pending.enabledAddons or 0
    local promptMsg
    if count == 1 then
        promptMsg = L["1 addon is now loaded. Click Install & Reload to finish."]
    elseif count > 1 then
        promptMsg = string_format(L["%d addons are now loaded. Click Install & Reload to finish."], count)
    else
        promptMsg = L["Addons are now loaded. Click Install & Reload to finish."]
    end
    ClearSharedSetupStatus()
    self:SetStatus(promptMsg, "ok")
    return true
end

-------------------------------------------------------------------------------
-- Unified NemUI Snapshot Update Flow & Login Notification Toast
-------------------------------------------------------------------------------
local function DisplayNameForFolder(folder)
    for _, addon in ipairs(UI.ALL_ADDONS or {}) do
        if addon.folder == folder then
            return addon.title or folder
        end
    end
    return folder
end

function ns.FormatUpdatedProfilesSummary(updated)
    if type(updated) ~= "table" or #updated == 0 then return "" end
    if #updated == 1 and updated[1] == "TalentLoadoutsEx" then
        local patch, count = GetTalentLoadoutsMeta()
        return string_format(L["TalentLoadoutsEx (Patch %s, %d loadouts)"], patch, count)
    end
    local shown = {}
    local cap = math.min(#updated, 3)
    for i = 1, cap do
        shown[i] = DisplayNameForFolder(updated[i])
    end
    local summary = table.concat(shown, ", ")
    if #updated > 3 then
        summary = summary .. string_format(L[" +%d more"], #updated - 3)
    end
    return summary
end

function UI:OpenProfileUpdates(updated)
    if self ~= UI then
        updated = self
        self = UI
    end
    self = self or UI
    if type(updated) ~= "table" then
        updated = (ns.GetUpdatedProfiles and ns.GetUpdatedProfiles()) or {}
    end
    if ns.HideProfileUpdatesToast then
        ns.HideProfileUpdatesToast()
    end
    local updatedSet = {}
    for i = 1, #updated do
        if type(updated[i]) == "string" and updated[i] ~= "" then
            updatedSet[updated[i]] = true
        end
    end

    if self:Open() == false then return false end
    self.selectedInitialized = true
    self.selectedAddons = self.selectedAddons or {}
    for _, addon in ipairs(self.ALL_ADDONS) do
        if Offered(addon) then
            self.selectedAddons[addon.folder] = false
        end
    end

    local isForever = IsForeverClient()
    local sv = _G.NemUISwapSV and _G.NemUISwapSV.installer
    local savedMode = sv and sv.installed and sv.installed.talentLoadoutsMode
    if savedMode ~= "additive" and savedMode ~= "overwrite" then
        savedMode = "additive"
    end

    local tlxIncluded = false
    for folder in pairs(updatedSet) do
        local isInstalled = ns.AddonState and (ns.AddonState(folder) ~= "missing")
        if isInstalled then
            if folder == "TalentLoadoutsEx" then
                if not isForever then
                    self.talentLoadoutsMode = savedMode
                    self.selectedAddons[folder] = true
                    tlxIncluded = true
                end
            else
                self.selectedAddons[folder] = true
            end
        end
    end
    if not tlxIncluded then
        self.talentLoadoutsMode = "optout"
        self.selectedAddons["TalentLoadoutsEx"] = false
    end

    self.explicitTlxOptOut = false
    self.systemDefaultsOverriddenByUpdate = true
    if self.optCVars then self.optCVars:SetChecked(false) end
    if self.optGraphicsCVars then self.optGraphicsCVars:SetChecked(false) end
    if self.optSoundCVars then self.optSoundCVars:SetChecked(false) end
    if self.optEditMode then self.optEditMode:SetChecked(false) end
    if self.optRogue then self.optRogue:SetChecked(false) end
    self.isProfileUpdateFlow = true
    self:SetTargetMode("reload")
    self.path = "nem"
    self:SaveSelections()
    self:GoToStep(STEP_COUNT)
    return true
end

function ns.HideProfileUpdatesToast()
    local toast = UI.profileUpdatesToast
    if toast then
        if toast.UnregisterEvent then
            toast:UnregisterEvent("PLAYER_REGEN_DISABLED")
        end
        toast:Hide()
    end
end

function ns.ShowProfileUpdatesToast(updated)
    if InCombatLockdown and InCombatLockdown() then return nil end
    if not CreateFrame then return nil end
    if type(updated) ~= "table" or #updated == 0 then return nil end

    local summary = ns.FormatUpdatedProfilesSummary(updated)
    local PAL = GetPalette()
    local t = ComputeTiers()
    local toast = UI.profileUpdatesToast
    if not toast then
        toast = CreateFrame("Frame", "NemUISwapUpdateToast", UIParent, "BackdropTemplate")
        toast:SetSize(376, 116)
        toast:SetPoint("TOP", UIParent, "TOP", 0, -96)
        toast:SetFrameStrata("DIALOG")
        if toast.SetClampedToScreen then toast:SetClampedToScreen(true) end
        toast:EnableMouse(true)
        ApplyBackdrop(toast, PAL.BG_CARD, 1, 1, 1, 0.14)

        local leftBar = toast:CreateTexture(nil, "ARTWORK", nil, 1)
        leftBar:SetWidth(2)
        leftBar:SetPoint("TOPLEFT", toast, "TOPLEFT", 1, -1)
        leftBar:SetPoint("BOTTOMLEFT", toast, "BOTTOMLEFT", 1, 1)
        toast.leftBar = leftBar

        local title = MakeText(toast, 12.5, "", "GameFontHighlight")
        title:SetPoint("TOPLEFT", toast, "TOPLEFT", 14, -12)
        title:SetPoint("RIGHT", toast, "RIGHT", -14, 0)
        title:SetTextColor(1, 1, 1, 1)
        title:SetText(L["NemUI Update Available"])
        toast.title = title

        local body = MakeText(toast, 10.5)
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
        body:SetPoint("RIGHT", toast, "RIGHT", -14, 0)
        body:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        toast.body = body

        local btnUpdate = CreateFlatButton(toast, 160, 24, L["Update in Setup"], 11, "", "primary")
        btnUpdate:SetPoint("BOTTOMLEFT", toast, "BOTTOMLEFT", 14, 12)
        btnUpdate:SetScript("OnClick", function()
            local folders = toast.updatedFolders
            ns.HideProfileUpdatesToast()
            UI:OpenProfileUpdates(folders)
        end)
        toast.btnUpdate = btnUpdate

        local btnDismiss = CreateFlatButton(toast, 96, 24, L["Dismiss"], 11, "", "default")
        btnDismiss:SetPoint("LEFT", btnUpdate, "RIGHT", 8, 0)
        btnDismiss:SetScript("OnClick", function()
            if ns.DismissProfileUpdates then
                ns.DismissProfileUpdates()
            end
            ns.HideProfileUpdatesToast()
        end)
        toast.btnDismiss = btnDismiss

        toast:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                ns.HideProfileUpdatesToast()
            end
        end)
        UI.profileUpdatesToast = toast
    end

    toast.updatedFolders = ns.DeepCopy and ns.DeepCopy(updated) or updated
    if toast.leftBar then
        toast.leftBar:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
    end
    if toast.body then
        toast.body:SetText(string_format(L["Updated snapshots ready: %s."], summary))
    end
    if toast.btnUpdate and toast.btnUpdate.Repaint then toast.btnUpdate:Repaint() end
    if toast.btnDismiss and toast.btnDismiss.Repaint then toast.btnDismiss:Repaint() end
    if toast.RegisterEvent then
        toast:RegisterEvent("PLAYER_REGEN_DISABLED")
    end
    toast:Show()
    return toast
end
