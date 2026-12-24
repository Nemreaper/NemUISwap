--[[
    Nem: UI Swap — NemAddonManagerUI.lua
    Floating Addon Manager window for NemUISwap.

    Cascading Profiles menu, category multi-select sidebar with Select All/None, searchable
    addon list with author, live status column, lock toggles, dependency tooltips, and
    bulk/mode assignment controls.
]]

local ADDON_NAME, ns = ...
local Mgr = ns.NemAddonManager
local L = ns.L

local string_format = string.format
local string_lower = string.lower
local string_find = string.find
local pairs = pairs
local ipairs = ipairs
local tinsert = table.insert
local tsort = table.sort
local math_max = math.max
local math_min = math.min
local math_floor = math.floor
local type = type
local tostring = tostring

local UI = {}
ns.NemAddonManagerUI = UI

-- Consolidated layout & texture tables keep UI:CreateFrame() well under WoW Lua 5.1's 60-upvalue limit.
local LAYOUT = {
    ROW_HEIGHT                = 26,
    CAT_ROW_HEIGHT            = 22,
    SIDEBAR_WIDTH             = 190,
    -- Row pools are a ceiling, not a layout. How many rows actually fit is measured from the
    -- live container height in UI:MeasureRows() -- a hard-coded count silently overran the
    -- sidebar footer, drawing category rows on top of the option checkboxes.
    MAX_ROWS                  = 24,
    MAX_CAT_ROWS              = 28,
    -- Reserved bands inside each container that rows must not enter.
    CAT_TOP_INSET             = 74, -- header, New Category, Select All / None (bottom at -66) + 8px gap (M3)
    CAT_BOTTOM_INSET          = 8,  -- the list now runs to the bottom edge
    LIST_INSET                = 6,  -- symmetric top/bottom padding in the addon list
    CPU_BAR_HEIGHT            = 26, -- summary strip at the top of the list + 1px divider, when profiling is on
    FRAME_WIDTH               = 820,
    FRAME_HEIGHT              = 600,
    -- E4 / R4-7: Crisp 1px inset borders for S3 recessed wells (search field & set dropdown) and checkboxes
    WELL_BORDER_INPUT         = { 0.63, 0.75, 0.92, 0.22 },
    CHECKBOX_BORDER_UNCHECKED = { 0.60, 0.72, 0.88, 0.16 },
}

local TEX = {
    EMBLEM_FRAME     = "Interface\\AddOns\\NemUISwap\\Media\\emblem-frame",
    EMBLEM_ADDONS    = "Interface\\AddOns\\NemUISwap\\Media\\emblem-addons",
    KIT              = "Interface\\AddOns\\NemUISwap\\Media\\nem-kit",
    SHADOW           = "Interface\\AddOns\\NemUISwap\\Media\\nem-shadow",
    GRAIN            = "Interface\\AddOns\\NemUISwap\\Media\\nem-grain",
    PLATE            = "Interface\\AddOns\\NemUISwap\\Media\\nem-plate",
    WELL             = "Interface\\AddOns\\NemUISwap\\Media\\nem-well",
    GLOW             = "Interface\\AddOns\\NemUISwap\\Media\\nem-glow",
    SEAT             = "Interface\\AddOns\\NemUISwap\\Media\\nem-seat",
    MILLED           = "Interface\\AddOns\\NemUISwap\\Media\\nem-milled-seam",
    HEADER_HEX       = "Interface\\AddOns\\NemUISwap\\Media\\nem-header-hex",
    BAYGLOW          = "Interface\\AddOns\\NemUISwap\\Media\\nem-bayglow",
    WATERMARK_ADDONS = "Interface\\AddOns\\NemUISwap\\Media\\emblem-watermark-addons",
}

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
    ["search"]        = { 1, 2 },
}

local FLAT_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile     = false,
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local activeProfileName = nil
local currentSearchText = ""
local filteredAddons = {}
local categoryRows = {}
local rowPool = {}
local catRowPool = {}

local PREFIX = "|cff26d1ffNem: UI Swap|r: "

local function GetPalette()
    return (ns.UI and ns.UI.PALETTE) or FALLBACK_PALETTE
end

local function Clamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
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

-- M3: Strip third-party |cAARRGGBB and |r color escapes so addon display names render cleanly in pure white
local function StripColorCodes(str)
    if type(str) ~= "string" then return "" end
    local clean = str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return clean
end
UI.StripColorCodes = StripColorCodes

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
        strokeAlpha     = strokeAlpha,
        fillAlpha       = fillAlpha,
        glowAlpha       = glowAlpha,
        topLineAlpha    = Clamp(0.55 * k, 0.48, 0.92),
        traceAlpha      = Clamp(0.85 * k, 0.55, 1.00),
        pipeIdleA       = Clamp(0.28 * k, 0.18, 0.42),
        pipeHoverA      = Clamp(0.42 * k, 0.26, 0.56),
        navGlowA        = Clamp(0.18 * k, 0.12, 0.26),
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
    if ns.UI and ns.UI.SetKitCell then return ns.UI.SetKitCell(tex, cellName) end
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
    if tex.SetTexture then tex:SetTexture(TEX.KIT) end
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
    if grain.SetTexture then grain:SetTexture(TEX.GRAIN, "REPEAT", "REPEAT") end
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
        if plate.SetTexture then plate:SetTexture(TEX.PLATE) end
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
        if well.SetTexture then well:SetTexture(TEX.WELL) end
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
        if glow.SetTexture then glow:SetTexture(TEX.GLOW) end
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
    if shadow.SetTexture then shadow:SetTexture(TEX.SHADOW) end
    ApplySlice9(shadow, 20)
    return shadow
end

local function ApplyBackdrop(frame, bg, br, bgc, bb, ba)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(FLAT_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if br then frame:SetBackdropBorderColor(br, bgc, bb, ba or 1) end
end

local NUS_UI_FONT = "Interface\\AddOns\\NemUISwap\\Fonts\\Prototype.ttf"
local LOCALE_UI_FONTS = {
    ruRU = "Interface\\AddOns\\NemUISwap\\Fonts\\DejaVuSans.ttf",
    koKR = "Interface\\AddOns\\NemUISwap\\Fonts\\NanumGothic-Regular.ttf",
    zhCN = false,
    zhTW = false,
}
local function LocaleUIFont()
    local font = LOCALE_UI_FONTS[L:GetLocale()]
    if font == false then return nil end
    return font or NUS_UI_FONT
end

local function Reface(fs, size, flags)
    local path = LocaleUIFont()
    if not fs then return fs end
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

-------------------------------------------------------------------------------
-- 1. Cascading Context Menu System
--
-- Blizzard's EasyMenu was removed and the replacement API has churned across patches.
-- This builds a lightweight, self-disarming cascading menu system supporting multi-level
-- submenus, screen bounds clamping, and click-outside dismissal.
-------------------------------------------------------------------------------

local menuFrames = {}

local function CloseAllMenus()
    for _, f in ipairs(menuFrames) do
        f:Hide()
        f:SetScript("OnUpdate", nil)
    end
end

local function CloseSubmenus(fromLevel)
    for i = fromLevel, #menuFrames do
        if menuFrames[i] then
            menuFrames[i]:Hide()
            menuFrames[i]:SetScript("OnUpdate", nil)
        end
    end
end

local function IsMouseOverAnyMenu()
    for _, f in ipairs(menuFrames) do
        if f:IsShown() and f:IsMouseOver() then
            return true
        end
    end
    return false
end

local function GetMenuFrame(level)
    if menuFrames[level] then return menuFrames[level] end

    local PAL = GetPalette()
    local t = ComputeTiers()
    local mf = CreateFrame("Frame", "NemAddonManagerMenu" .. level, UIParent, "BackdropTemplate")
    mf:SetFrameStrata("TOOLTIP")
    mf:SetFrameLevel(100 + level * 10)
    AttachDropShadow(mf, 12)
    ApplyBackdrop(mf, { 0, 0, 0, 0 }, t.lr, t.lg, t.lb, t.strokeAlpha * 0.85)
    ApplyMachinedPlate(mf, PAL.BG_RAISED)
    mf:EnableMouse(true)
    mf:SetClampedToScreen(true)
    mf.buttons = {}
    mf.level = level

    menuFrames[level] = mf
    return mf
end

local ShowMenu

local function OpenEntrySubmenu(anchorBtn, entry, level)
    local sub = entry.submenu or entry.submenuFunc
    local subEntries = type(sub) == "function" and sub() or sub
    if subEntries and #subEntries > 0 then
        ShowMenu(anchorBtn, subEntries, level + 1)
    end
end

ShowMenu = function(anchor, entries, level)
    level = level or 1
    CloseSubmenus(level)

    local PAL = GetPalette()
    local menu = GetMenuFrame(level)
    local t = ComputeTiers()
    if menu.SetBackdropBorderColor then
        menu:SetBackdropBorderColor(t.r, t.g, t.b, t.strokeAlpha)
    end

    for _, btn in ipairs(menu.buttons) do btn:Hide() end

    local width, y = 148, -6
    for i, entry in ipairs(entries) do
        local btn = menu.buttons[i]
        if not btn then
            btn = CreateFrame("Button", nil, menu)
            btn:SetHeight(22)

            btn.checkIcon = MakeKitIcon(btn, "check", 10, "OVERLAY")
            btn.checkIcon:SetPoint("LEFT", btn, "LEFT", 8, 0)
            btn.checkIcon:Hide()

            btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            btn.text:SetPoint("LEFT", btn, "LEFT", 8, 0)
            btn.text:SetJustifyH("LEFT")
            Reface(btn.text, 11, "")

            btn.sepLine = btn:CreateTexture(nil, "ARTWORK")
            btn.sepLine:SetHeight(1)
            btn.sepLine:SetPoint("LEFT", btn, "LEFT", 6, 0)
            btn.sepLine:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
            btn.sepLine:SetColorTexture(1, 1, 1, 0.08)
            btn.sepLine:Hide()

            btn.arrowBtn = CreateFrame("Button", nil, btn)
            btn.arrowBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
            btn.arrowBtn:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
            btn.arrowBtn:SetWidth(22)

            btn.arrowBtn.hl = btn.arrowBtn:CreateTexture(nil, "HIGHLIGHT")
            btn.arrowBtn.hl:SetAllPoints()
            btn.arrowBtn.hl:SetColorTexture(1, 1, 1, 0.08)

            btn.arrow = MakeKitIcon(btn.arrowBtn, "chevron-right", 10, "OVERLAY")
            btn.arrow:SetPoint("CENTER", btn.arrowBtn, "CENTER", 0, 0)

            btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
            btn.hl:SetAllPoints()
            btn.hl:SetColorTexture(1, 1, 1, 0.06)

            menu.buttons[i] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, y)
        btn:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, y)
        btn.sepLine:Hide()
        btn.checkIcon:Hide()
        btn.text:ClearAllPoints()

        if entry.checked ~= nil then
            btn.text:SetPoint("LEFT", btn, "LEFT", 22, 0)
            btn.text:SetText(entry.text or "")
            if entry.checked then
                btn.checkIcon:SetVertexColor(t.r, t.g, t.b, 1)
                btn.checkIcon:Show()
            end
        else
            btn.text:SetPoint("LEFT", btn, "LEFT", 8, 0)
            btn.text:SetText(entry.text or "")
        end
        btn.entry = entry

        if entry.isTitle then
            btn:SetHeight(20)
            btn.text:SetFontObject("GameFontNormalSmall")
            Reface(btn.text, 10, "")
            btn.text:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
            btn:EnableMouse(false)
            btn:SetScript("OnClick", nil)
            btn:SetScript("OnEnter", nil)
            btn.hl:Hide()
            btn.arrowBtn:Hide()
            btn.arrowBtn:SetScript("OnClick", nil)
            btn.arrowBtn:SetScript("OnEnter", nil)
            btn.arrow:Hide()
            y = y - 20
        elseif entry.isSeparator then
            btn:SetHeight(9)
            btn.text:SetText("")
            btn.sepLine:Show()
            btn:EnableMouse(false)
            btn:SetScript("OnClick", nil)
            btn:SetScript("OnEnter", nil)
            btn.hl:Hide()
            btn.arrowBtn:Hide()
            btn.arrowBtn:SetScript("OnClick", nil)
            btn.arrowBtn:SetScript("OnEnter", nil)
            btn.arrow:Hide()
            y = y - 9
        elseif entry.disabled then
            btn:SetHeight(22)
            btn.text:SetFontObject("GameFontDisableSmall")
            Reface(btn.text, 11, "")
            btn.text:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            btn:EnableMouse(false)
            btn:SetScript("OnClick", nil)
            btn:SetScript("OnEnter", nil)
            btn.hl:Hide()
            btn.arrowBtn:Hide()
            btn.arrowBtn:SetScript("OnClick", nil)
            btn.arrowBtn:SetScript("OnEnter", nil)
            btn.arrow:Hide()
            y = y - 22
        else
            btn:SetHeight(22)
            btn.text:SetFontObject("GameFontHighlightSmall")
            Reface(btn.text, 11, "")
            if entry.color then
                btn.text:SetTextColor(entry.color[1], entry.color[2], entry.color[3], 1)
            else
                btn.text:SetTextColor(0.92, 0.94, 0.98, 1)
            end
            local hasSub = entry.hasSubmenu and true or false
            btn:EnableMouse(true)
            btn.hl:Show()
            btn.arrow:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            btn.arrowBtn:SetShown(hasSub)
            btn.arrow:SetShown(hasSub)

            btn:SetScript("OnClick", function()
                if entry.func then
                    CloseAllMenus()
                    entry.func()
                elseif entry.hasSubmenu then
                    OpenEntrySubmenu(btn, entry, level)
                end
            end)

            btn:SetScript("OnEnter", function(self)
                if entry.hasSubmenu then
                    OpenEntrySubmenu(self, entry, level)
                else
                    CloseSubmenus(level + 1)
                end
            end)

            if hasSub then
                btn.arrowBtn:SetScript("OnClick", function()
                    OpenEntrySubmenu(btn, entry, level)
                end)
                btn.arrowBtn:SetScript("OnEnter", function()
                    OpenEntrySubmenu(btn, entry, level)
                end)
            else
                btn.arrowBtn:SetScript("OnClick", nil)
                btn.arrowBtn:SetScript("OnEnter", nil)
            end
            y = y - 22
        end

        btn:Show()
        local padW = (entry.checked ~= nil and 38 or 24) + (entry.hasSubmenu and 18 or 0)
        local strW = btn.text:GetStringWidth() + padW
        width = math_max(width, strW)
    end

    menu:SetSize(width, -y + 6)
    menu:ClearAllPoints()

    menu.anchor = anchor

    if level == 1 then
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
        -- lint:allow: menu click-outside watcher
        menu:SetScript("OnUpdate", function(self)
            if not self:IsShown() then return end
            if IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton") then
                if not IsMouseOverAnyMenu() and not (self.anchor and self.anchor:IsMouseOver()) then
                    CloseAllMenus()
                end
            end
        end)
    else
        menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 2, 0)
        local screenW = UIParent:GetWidth() or 1024
        local right = anchor:GetRight() or 0
        if (right + width) > screenW then
            menu:ClearAllPoints()
            menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -2, 0)
        end
    end

    menu:Show()
end

--- Widens a button when its label does not fit. Translations run much longer than
--- the English text (German and Russian especially), so the hard-coded width is a
--- minimum, not the final size.
--- For a button whose width is fixed by the layout around it. FitButton cannot help
--- these two: they sit side by side in the sidebar, so growing one would overlap the
--- other. A label longer than the button draws straight past its edge, so constrain the
--- fontstring instead and let it ellipsize -- a translation should never be able to
--- spill out of the frame, however short we get the current wording.
local function ClampLabel(b, width)
    local fs = b:GetFontString()
    if not fs then return end
    fs:SetWidth(width)
    fs:SetWordWrap(false)
end

local function FitButton(b, minWidth)
    local fs = b:GetFontString()
    local needed = fs and (fs:GetStringWidth() + 20) or 0
    b:SetWidth(math_max(minWidth, needed))
end

-------------------------------------------------------------------------------
-- 1b. Addon CPU telemetry
-------------------------------------------------------------------------------

-- G9: DiagLog helper (routes through ns.DiagLog / "nus" source tag so /nemdiag only nus captures it)
local function DiagLog(category, fmt, ...)
    if ns and type(ns.DiagLog) == "function" then
        ns.DiagLog(category, fmt, ...)
        return
    end
    local diag = _G.NemDiagnostics
    if diag and type(diag.GetLogger) == "function" then
        local logger = diag:GetLogger("nus")
        if logger and type(logger.Log) == "function" then
            logger:Log(category, fmt, ...)
            return
        end
    end
    if diag and diag.Log then
        diag:Log(category, fmt, ...)
    end
end

--- `C_AddOnProfiler` is not in the pinned WoW evidence dataset, so nothing below assumes
--- a name: the namespace, each function on it, and each Enum.AddOnProfilerMetric member
--- are probed once at runtime and the whole feature switches itself off if any part is
--- missing. A number we cannot read is UNKNOWN, and a blank cell says that honestly where
--- a fabricated "0.00%" would not. `/nemdiag only nus` shows what the probe found.
local CPU = { probed = false, ok = false }

-- Preference order; the first member this client actually defines wins. A rolling average
-- is what you want for the per-row column -- LastTime swings too hard to read at a glance.
local CPU_METRIC_NAMES = { "RecentAverageTime", "SessionAverageTime", "AverageTime", "LastTime" }

-- The summary bar. Labels are stored as locale keys and resolved lazily at frame build /
-- refresh time because this file loads before PLAYER_LOGIN runs L:ApplyLocale().
local CPU_BAR_FIELDS = {
    { key = "current",   labelKey = "Current CPU",
      names = { "LastTime", "RecentAverageTime" } },
    { key = "average",   labelKey = "Average CPU",
      names = { "RecentAverageTime", "SessionAverageTime", "AverageTime" } },
    { key = "peak",      labelKey = "Peak CPU",
      names = { "PeakTime", "EncounterPeakTime" } },
}

local CPU_INTERVAL = 1.0        -- seconds between repaints while the window is open

local function CPUProbe()
    if CPU.probed then return CPU.ok end
    CPU.probed = true

    local api = _G.C_AddOnProfiler
    if type(api) ~= "table" or type(api.GetAddOnMetric) ~= "function" then
        DiagLog("addon_mgr", "cpu: C_AddOnProfiler.GetAddOnMetric unavailable")
        return false
    end

    local enum = _G.Enum and _G.Enum.AddOnProfilerMetric
    if type(enum) ~= "table" then
        DiagLog("addon_mgr", "cpu: Enum.AddOnProfilerMetric unavailable")
        return false
    end

    for _, name in ipairs(CPU_METRIC_NAMES) do
        if enum[name] ~= nil then
            CPU.metric, CPU.metricName = enum[name], name
            break
        end
    end
    if CPU.metric == nil then
        DiagLog("addon_mgr", "cpu: no known member on Enum.AddOnProfilerMetric")
        return false
    end

    CPU.bar = {}
    for _, field in ipairs(CPU_BAR_FIELDS) do
        for _, name in ipairs(field.names) do
            if enum[name] ~= nil then
                CPU.bar[field.key] = enum[name]
                break
            end
        end
    end

    CPU.api, CPU.ok = api, true
    DiagLog("addon_mgr", "cpu: profiler present, metric %s", CPU.metricName)
    return true
end

--- Present is not the same as collecting: the profiler is behind the `scriptProfile` CVar
--- and only starts after a reload, so a client can have the whole API and still measure
--- nothing.
local function CPUEnabled()
    if not CPUProbe() then return false end
    if type(CPU.api.IsEnabled) ~= "function" then return true end
    local ok, on = pcall(CPU.api.IsEnabled)
    if not ok then return false end
    return on and true or false
end

local function CPURead(name)
    local ok, value = pcall(CPU.api.GetAddOnMetric, name, CPU.metric)
    if not ok or type(value) ~= "number" then return nil end
    return value
end

-- Denominator for the per-addon share. Recomputed once per repaint, never per row.
local cpuTotal, cpuTotalAt = nil, 0

--- `force` skips the throttle. Without it this is safe to call from row painting, which
--- happens on every scroll notch: the fallback path walks every installed addon, and
--- recomputing that per notch would be felt.
local function CPURefreshTotal(force)
    local now = GetTime()
    if not force and cpuTotalAt > 0 and (now - cpuTotalAt) < 0.25 then return end
    cpuTotalAt = now

    cpuTotal = nil
    if not CPUEnabled() then return end

    if type(CPU.api.GetApplicationMetric) == "function" then
        local ok, value = pcall(CPU.api.GetApplicationMetric, CPU.metric)
        if ok and type(value) == "number" and value > 0 then
            cpuTotal = value
            return
        end
    end

    -- No application-wide figure on this client. Fall back to the share of total addon
    -- time, which still answers "which of mine is the expensive one" even though it is a
    -- share of the addons rather than of the frame.
    local sum = 0
    for i = 1, Mgr:GetNumAddOns() do
        local n = Mgr:GetAddOnName(i)
        if n then sum = sum + (CPURead(n) or 0) end
    end
    if sum > 0 then cpuTotal = sum end
end

--- Calm CPU colour bands: neutral unless genuinely elevated (higher threshold for Peak CPU).
local function CPUColour(pct, isPeak)
    if isPeak then
        if pct >= 35 then return "fff87171" end
        if pct >= 20 then return "fffbbf24" end
        return "ffd1d8e0"
    end
    if pct >= 15 then return "fff87171" end
    if pct >= 5 then return "fffbbf24" end
    return "ff94a3b8"
end

--- All addons together as a share of application time, for one metric. Returns nil when
--- this client has no such metric, or no application figure to divide by -- and the bar
--- then shows "--" rather than a fabricated zero.
---
--- Deliberately does not fall back to summing every addon. That would be 150 guarded calls
--- per field per second for a number that is a share of the addons rather than of the
--- frame, which is both more expensive and less true than saying nothing.
local function CPUOverall(metric)
    if metric == nil or not CPU.ok then return nil end
    local api = CPU.api
    if type(api.GetOverallMetric) ~= "function"
        or type(api.GetApplicationMetric) ~= "function" then
        return nil
    end

    local okTotal, total = pcall(api.GetOverallMetric, metric)
    if not okTotal or type(total) ~= "number" then return nil end

    local okFrame, frame = pcall(api.GetApplicationMetric, metric)
    if not okFrame or type(frame) ~= "number" or frame <= 0 then return nil end

    return total / frame * 100
end

--- One addon's share, already coloured, or nil when there is no number to show.
local function CPUText(name)
    if not cpuTotal then return nil end
    local value = CPURead(name)
    if not value then return nil end
    local pct = value / cpuTotal * 100
    return string_format("|c%s%.2f%%|r", CPUColour(pct), pct)
end

-------------------------------------------------------------------------------
-- 2. Static Popups
-------------------------------------------------------------------------------

local function AddTip(frame, title, body)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title, 1, 1, 1)
        if body then GameTooltip:AddLine(body, 0.85, 0.88, 0.94, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Say(msg)
    print(PREFIX .. msg)
end

local function GuardCombat()
    if InCombatLockdown() then
        Say("|cffff5555" .. L["Cannot modify addons or reload in combat."] .. "|r")
        return true
    end
    return false
end

--- 12.1's Blizzard_StaticPopup_Game rebuilt the dialog frame. The edit box is now a
--- `EditBox` field behind a `GetEditBox()` accessor, and the buttons moved into a
--- `Buttons` table, so the old `editBox` and `button1` fields read nil and every handler
--- that touched them threw the moment Accept or Enter was pressed. The older field names
--- stay as fallbacks so this keeps working on clients that predate the rewrite.
local function PopupText(dialog)
    if not dialog then return "" end
    local box = dialog.EditBox or dialog.editBox
    if not box and dialog.GetEditBox then box = dialog:GetEditBox() end
    return box and box:GetText() or ""
end

--- Enter inside a popup edit box must do exactly what Accept does. Reaching for the
--- accept button is what broke, so run the dialog's own OnAccept instead -- that stays
--- correct however Blizzard rearranges the frame next.
local function PopupAcceptOnEnter(which)
    return function(self)
        local dialog = self:GetParent()
        local handler = StaticPopupDialogs[which] and StaticPopupDialogs[which].OnAccept
        if handler then handler(dialog, dialog.data) end
        dialog:Hide()
    end
end

--- The manager window sits in FULLSCREEN_DIALOG and calls SetToplevel, so the click that
--- opens a popup raises the window over the popup that is about to appear -- which is how
--- the delete confirmation ended up behind it. Lift the dialog while it is showing one of
--- ours and put the strata back on hide, so popups belonging to other addons are untouched.
local function PopupLift(self)
    if self.nemPrevStrata == nil then self.nemPrevStrata = self:GetFrameStrata() end
    self:SetFrameStrata("FULLSCREEN_DIALOG")
    self:Raise()
end

local function PopupDrop(self)
    if self.nemPrevStrata then
        self:SetFrameStrata(self.nemPrevStrata)
        self.nemPrevStrata = nil
    end
end

local function EnableAddonWithDeps(name, updateActiveProfile)
    Mgr:EnableAddOn(name)
    if updateActiveProfile and activeProfileName then
        Mgr:SetAddonInProfile(activeProfileName, name, true)
    end
    if Mgr.GetTransitiveDependencies then
        for _, depName in ipairs(Mgr:GetTransitiveDependencies(name)) do
            if Mgr:IsAddonInstalled(depName) and not Mgr:IsAddonHardLocked(depName) then
                Mgr:EnableAddOn(depName)
                if updateActiveProfile and activeProfileName then
                    Mgr:SetAddonInProfile(activeProfileName, depName, true)
                end
            end
        end
    end
end

StaticPopupDialogs["NEMADDON_NEW_PROFILE"] = {
    text = "",
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = true, maxLetters = 64,
    OnAccept = function(self)
        local name = PopupText(self)
        local ok, err = Mgr:CreateProfile(name, {})
        if ok then activeProfileName = name; UI:Refresh() else Say(tostring(err)) end
    end,
    EditBoxOnEnterPressed = PopupAcceptOnEnter("NEMADDON_NEW_PROFILE"),
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_RENAME_PROFILE"] = {
    text = "",
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = true, maxLetters = 64,
    OnAccept = function(self, data)
        local newName = PopupText(self)
        local ok, err = Mgr:RenameProfile(data, newName)
        if ok then activeProfileName = newName; UI:Refresh() else Say(tostring(err)) end
    end,
    EditBoxOnEnterPressed = PopupAcceptOnEnter("NEMADDON_RENAME_PROFILE"),
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_DUPLICATE_PROFILE"] = {
    text = "",
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = true, maxLetters = 64,
    OnAccept = function(self, data)
        local newName = PopupText(self)
        local ok, err = Mgr:DuplicateProfile(data, newName)
        if ok then activeProfileName = newName; UI:Refresh() else Say(tostring(err)) end
    end,
    EditBoxOnEnterPressed = PopupAcceptOnEnter("NEMADDON_DUPLICATE_PROFILE"),
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_DELETE"] = {
    text = "",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data)
        if Mgr:DeleteProfile(data) then
            -- Clear rather than pick: Refresh re-seeds from the set assigned to the
            -- current mode, which is the same rule the window opens under.
            activeProfileName = nil
            UI:Refresh()
        end
    end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_SNAPSHOT"] = {
    text = "",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data)
        Mgr:SnapshotCurrentAddons(data)
        UI:Refresh()
    end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_BULK"] = {
    text = "",
    button1 = ACCEPT,
    button2 = CANCEL,
    OnAccept = function(self)
        if GuardCombat() then return end
        local d = self.data
        if not (d and d.names) then return end
        for _, name in ipairs(d.names) do
            if d.enable then
                EnableAddonWithDeps(name, true)
            else
                Mgr:DisableAddOn(name)
                if activeProfileName then
                    Mgr:SetAddonInProfile(activeProfileName, name, false)
                end
            end
        end
        Mgr:SaveAddOns()
        UI:Refresh()
    end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_IMPORT"] = {
    text = "",
    button1 = ACCEPT,
    button2 = CANCEL,
    OnAccept = function(self)
        local d = self.data
        if not (d and d.sets) then return end
        local overwrite = {}
        for _, name in ipairs(d.collisions) do overwrite[name] = true end
        local added = Mgr:ApplyProfileString(d.sets, overwrite)
        if d.box then
            d.box.status:SetText(string_format("|cff00ccff" .. L["Imported %d sets."] .. "|r", added))
        end
        UI:Refresh()
    end,
    OnCancel = function(self)
        local d = self.data
        if d and d.box and d.box.status then
            d.box.status:SetText("|cff94a3b8" .. (L["Import cancelled."] or "Import cancelled.") .. "|r")
        end
    end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_APPLY"] = {
    text = "",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data) UI:ApplyProfile(data, false) end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_APPLY_FORCE"] = {
    text = "",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data) UI:ApplyProfile(data, true) end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_NEW_CATEGORY"] = {
    text = "",
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = true, maxLetters = 64,
    OnAccept = function(self)
        local ok, err = Mgr:CreateCategory(PopupText(self))
        if not ok then Say(tostring(err)) end
        UI:Refresh()
    end,
    EditBoxOnEnterPressed = PopupAcceptOnEnter("NEMADDON_NEW_CATEGORY"),
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_RENAME_CATEGORY"] = {
    text = "",
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = true, maxLetters = 64,
    OnAccept = function(self, data)
        local ok, err = Mgr:RenameCategory(data, PopupText(self))
        if not ok then Say(tostring(err)) end
        UI:Refresh()
    end,
    EditBoxOnEnterPressed = PopupAcceptOnEnter("NEMADDON_RENAME_CATEGORY"),
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["NEMADDON_CONFIRM_DELETE_CATEGORY"] = {
    text = "",
    button1 = YES, button2 = NO,
    OnAccept = function(_, data)
        Mgr:DeleteCategory(data)
        UI:Refresh()
    end,
    OnShow = PopupLift, OnHide = PopupDrop,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

--- Populates all Addon Manager StaticPopupDialogs (and any live CPU bar labels) from the
--- active locale. Called at load time for defaults and again by ns.LocalizePopups() once
--- PLAYER_LOGIN selects the user's locale or when the language changes.
function ns.LocalizeAddonManagerPopups()
    StaticPopupDialogs["NEMADDON_NEW_PROFILE"].text = L["Name for the new addon set:"] or "Name for the new addon set:"
    StaticPopupDialogs["NEMADDON_RENAME_PROFILE"].text = L["New name for '%s':"] or "New name for '%s':"
    StaticPopupDialogs["NEMADDON_DUPLICATE_PROFILE"].text = L["Name for the copy of '%s':"] or "Name for the copy of '%s':"
    StaticPopupDialogs["NEMADDON_CONFIRM_DELETE"].text = L["Delete the addon set '%s'? This cannot be undone."] or "Delete the addon set '%s'? This cannot be undone."
    StaticPopupDialogs["NEMADDON_CONFIRM_SNAPSHOT"].text = L["Overwrite '%s' with the addons enabled right now?"]
    StaticPopupDialogs["NEMADDON_CONFIRM_BULK"].text = "|cff26d1ffNem: UI Swap|r\n\n"
        .. L["Change %s addons in the current view, and update the set '%s'?\n\nThis takes effect after a reload."]
    StaticPopupDialogs["NEMADDON_CONFIRM_IMPORT"].text = "|cff26d1ffNem: UI Swap|r\n\n"
        .. L["These sets already exist:\n\n%s\n\nOverwrite them?"]
    StaticPopupDialogs["NEMADDON_CONFIRM_APPLY"].text = L["Apply addon set '%s' and reload the UI?"]
    StaticPopupDialogs["NEMADDON_CONFIRM_APPLY_FORCE"].text = L["Some required dependencies are missing. Apply anyway and reload?"]
    StaticPopupDialogs["NEMADDON_NEW_CATEGORY"].text = L["Name for the new category:"]
    StaticPopupDialogs["NEMADDON_RENAME_CATEGORY"].text = L["New name for category '%s':"]
    StaticPopupDialogs["NEMADDON_CONFIRM_DELETE_CATEGORY"].text = L["Delete the category '%s'? The addons themselves are not touched."]

    if UI.frame and UI.frame.cpuBar and UI.frame.cpuBar.cells then
        for i, field in ipairs(CPU_BAR_FIELDS) do
            local cell = UI.frame.cpuBar.cells[i]
            if cell and cell.label then
                cell.label:SetText(L[field.labelKey])
            end
        end
    end
end
ns.LocalizeAddonManagerPopups()

-------------------------------------------------------------------------------
-- 3. Apply
-------------------------------------------------------------------------------

function UI:ApplyProfile(profileName, force)
    if not profileName then return end
    if GuardCombat() then return end
    local ok, msg, report = Mgr:StageProfile(profileName, force)
    if not ok then
        Say("|cffff5555" .. tostring(msg) .. "|r")
        if report and #report.missingRequired > 0 and not force then
            local dialog = StaticPopup_Show("NEMADDON_CONFIRM_APPLY_FORCE")
            if dialog then dialog.data = profileName end
        end
        return
    end
    if report and #report.missingOptional > 0 then
        Say(string_format(L["optional dependencies not installed: %s"],
            table.concat(report.missingOptional, ", ")))
    end
    self.reopenParent = false
    self._sessionProfilesSnapshot = nil
    Mgr:SaveAddOns()
    Say(msg .. " " .. L["Reloading UI..."])
    ReloadUI()
end

-------------------------------------------------------------------------------
-- 4. Main Window (NemFramework v3 Unified Shell)
-------------------------------------------------------------------------------

local function StyleBox(frame, r, g, b, a, borderAlpha)
    local PAL = GetPalette()
    ApplyBackdrop(frame,
        { r or PAL.BG_CARD[1], g or PAL.BG_CARD[2], b or PAL.BG_CARD[3], a or PAL.BG_CARD[4] },
        1, 1, 1, borderAlpha or PAL.BORDER_CARD[4])
end

local function CreateFlatButton(parent, width, height, text, fontSize, fontFlags, variant)
    local PAL = GetPalette()
    local btnVariant = variant or "default"
    local bw, bh = width or 90, height or 26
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
    Reface(fs, fontSize or 11, fontFlags or "")
    btn:SetFontString(fs)
    btn.label = fs
    if text then btn:SetText(text) end

    local hovered = false
    local isActive = false
    local function Paint()
        local r, g, b = GetClassTheme()
        local t = ComputeTiers(r, g, b)
        local enabled = (not btn.IsEnabled) or btn:IsEnabled()
        if not enabled then
            if plateFill then plateFill:SetColorTexture(0.06, 0.08, 0.12, 0.85); plateFill:Show() end
            if plateTex then plateTex:Show() end
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.05) end
            if pipe then pipe:Paint(r, g, b, (btnVariant == "primary" or isActive) and "disabled" or "hidden") end
            topWash:Hide()
            topSpec:Hide()
            fs:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
            return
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

-- E3 / R4-4: Suite checkbox delegating to NemFramework UI.CreateCheckbox (#060910 recessed well, class ADD fill + crisp tick + lock state)
local function MakeFlatCheckBox(parent, size)
    local PAL = GetPalette()
    size = size or 15
    if ns.UI and ns.UI.CreateCheckbox then
        local cb = ns.UI.CreateCheckbox(parent, {
            size   = size,
            width  = size,
            height = size,
            theme  = GetClassTheme,
        })
        cb.isSuiteCheckbox = true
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
        return cb
    end
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(size, size)
    ApplyBackdrop(cb, { 0, 0, 0, 0 }, LAYOUT.CHECKBOX_BORDER_UNCHECKED[1], LAYOUT.CHECKBOX_BORDER_UNCHECKED[2],
        LAYOUT.CHECKBOX_BORDER_UNCHECKED[3], LAYOUT.CHECKBOX_BORDER_UNCHECKED[4])
    ApplyRecessedWell(cb, { wellLayer = "BACKGROUND", wellSubLevel = 2 })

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
            if cb.SetBackdropBorderColor then cb:SetBackdropBorderColor(1, 1, 1, 0.14) end
            if cb.isLocked then
                glyph:SetCell("lock")
                glyph:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 0.85)
                glyph:Show()
            else
                glyph:SetCell("check")
                glyph:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.75)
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
                    cb:SetBackdropBorderColor(LAYOUT.CHECKBOX_BORDER_UNCHECKED[1], LAYOUT.CHECKBOX_BORDER_UNCHECKED[2],
                        LAYOUT.CHECKBOX_BORDER_UNCHECKED[3], LAYOUT.CHECKBOX_BORDER_UNCHECKED[4])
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

local function CreateFlatScrollBar(name, parent)
    local PAL = GetPalette()
    local sb = CreateFrame("Slider", name, parent)
    sb:SetOrientation("VERTICAL")
    sb:SetWidth(6)
    sb:SetMinMaxValues(0, 0)
    sb:SetValueStep(1)
    sb:SetObeyStepOnDrag(true)
    sb:SetValue(0)

    local rail = sb:CreateTexture(nil, "BACKGROUND")
    rail:SetPoint("TOPLEFT", sb, "TOPLEFT", 1, 0)
    rail:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -1, 0)
    rail:SetColorTexture(PAL.SCROLL_TRACK[1], PAL.SCROLL_TRACK[2], PAL.SCROLL_TRACK[3], PAL.SCROLL_TRACK[4])
    sb.rail = rail

    local thumb = sb:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(4, 36)
    thumb:SetColorTexture(PAL.SCROLL_THUMB[1], PAL.SCROLL_THUMB[2], PAL.SCROLL_THUMB[3], PAL.SCROLL_THUMB[4])
    sb:SetThumbTexture(thumb)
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
    local copied = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    -- Anchor in top-right header area so it never collides with box.status at BOTTOMLEFT.
    copied:SetPoint("TOPRIGHT", box, "TOPRIGHT", -16, -16)
    copied:SetText("|cff33ff66" .. L["Copied!"] .. "|r")
    Reface(copied, 11, "OUTLINE")
    copied:Hide()
    box.copiedFS = copied

    local ag = copied:CreateAnimationGroup()
    local fade = ag:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(0.6)
    fade:SetDuration(0.8)
    ag:SetScript("OnFinished", function()
        copied:Hide()
        copied:SetAlpha(1)
    end)

    editBox:HookScript("OnKeyDown", function(_, key)
        local ctrlDown = _G.IsControlKeyDown and _G.IsControlKeyDown()
        if box.mode == "export" and ctrlDown and (key == "C" or key == "c") then
            ag:Stop()
            copied:SetAlpha(1)
            copied:Show()
            ag:Play()
        end
    end)
end

--- One box, both directions. Export fills it and selects it; import reads whatever is in
--- it. Sharing the frame keeps the two flows from drifting apart visually.
function UI:ShowTransferBox(mode, presetText, onImport)
    local box = self.transferFrame
    if not box then
        box = CreateFrame("Frame", "NemAddonTransferFrame", UIParent, "BackdropTemplate")
        box:SetSize(460, 220)
        box:SetPoint("CENTER")
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        box:SetToplevel(true)
        box:EnableMouse(true)
        box:SetMovable(true)
        box:RegisterForDrag("LeftButton")
        box:SetScript("OnDragStart", box.StartMoving)
        box:SetScript("OnDragStop", box.StopMovingOrSizing)
        StyleBox(box, 0.031, 0.047, 0.078, 1.00, 0.65)
        tinsert(UISpecialFrames, "NemAddonTransferFrame")

        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -14)
        Reface(box.title, 14, "OUTLINE")

        box.help = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        box.help:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -6)
        box.help:SetWidth(420)
        box.help:SetJustifyH("LEFT")
        Reface(box.help, 11)

        local sf = CreateFrame("ScrollFrame", nil, box, "InputScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", 0, -8)
        sf:SetSize(424, 108)
        if sf.CharCount then sf.CharCount:Hide() end
        box.edit = sf.EditBox
        box.edit:SetMaxLetters(0)
        box.edit:SetWidth(414)
        box.edit:SetFontObject("ChatFontSmall")
        AttachCopiedFeedback(box, box.edit)

        box.status = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        box.status:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 16, 20)
        Reface(box.status, 11)

        box.action = CreateFlatButton(box, 110, 24, "", 11)
        box.action:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -16, 14)

        box.close = CreateFlatButton(box, 84, 24, L["Close"], 11)
        box.close:SetPoint("RIGHT", box.action, "LEFT", -6, 0)
        box.close:SetScript("OnClick", function() box:Hide() end)

        self.transferFrame = box
    end

    box.mode = mode
    if box.copiedFS then box.copiedFS:Hide() end
    box.status:SetText("")
    if mode == "export" then
        box.title:SetText(L["Export Addon Set"])
        box.help:SetText(L["This string works in SimpleAddonManager too. Press Ctrl+C to copy it."])
        box.edit:SetText(presetText or "")
        box.edit:HighlightText()
        box.action:SetText(L["Select all text"])
        box.action:SetScript("OnClick", function()
            box.edit:HighlightText()
            box.edit:SetFocus()
        end)
    else
        box.title:SetText(L["Import Addon Set"])
        box.help:SetText(L["Paste a set string from this addon or from SimpleAddonManager, then press Import."])
        box.edit:SetText("")
        box.action:SetText(L["Import"])
        box.action:SetScript("OnClick", function() onImport(box) end)
    end

    box:Show()
    -- The manager window shares this strata and is toplevel, so it wins the tie and the
    -- box opens behind it. Raise puts the box at the top of the strata on every open.
    -- Staying in FULLSCREEN_DIALOG rather than climbing to TOOLTIP is deliberate: the
    -- collision StaticPopup has to be able to appear over this box.
    box:Raise()
    box.edit:SetFocus()
end

local function GetProfileAddonsSubmenu(pName)
    local p = Mgr:GetProfile(pName)
    local entries = {
        { text = string.upper(pName .. " " .. L["Addons"]), isTitle = true },
    }
    if not (p and p.addons and next(p.addons)) then
        tinsert(entries, { text = L["No addons in set"] or "No addons in set", disabled = true })
        return entries
    end

    local names = {}
    for name in pairs(p.addons) do
        tinsert(names, name)
    end
    tsort(names)

    local limit = 25
    for i = 1, math_min(#names, limit) do
        local aName = names[i]
        local info = Mgr:GetAddOnInfo(aName)
        local title = info and info.plainTitle or aName
        local enabled = Mgr:IsAddOnEnabled(aName)
        tinsert(entries, {
            text = (enabled and "|cffffffff" or "|cff777777") .. title .. "|r",
            func = function()
                if GuardCombat() then return end
                if Mgr:IsAddonHardLocked(aName) or Mgr:IsAddonLocked(aName) then return end
                if enabled then
                    Mgr:DisableAddOn(aName)
                else
                    EnableAddonWithDeps(aName, false)
                end
                UI:Refresh()
            end,
        })
    end

    if #names > limit then
        tinsert(entries, {
            text = string_format(L["... and %d more"], #names - limit),
            disabled = true,
        })
    end

    return entries
end

local function GetProfileSubmenu(pName)
    local p = Mgr:GetProfile(pName)
    local count = p and p.addons and Mgr:CountTable(p.addons) or 0

    return {
        { text = string.upper(pName), isTitle = true },
        {
            text = string_format(L["%d AddOns"], count),
            hasSubmenu = true,
            submenu = function() return GetProfileAddonsSubmenu(pName) end,
        },
        { isSeparator = true },
        {
            text = L["Snapshot (Save)"],
            func = function()
                local dialog = StaticPopup_Show("NEMADDON_CONFIRM_SNAPSHOT", pName)
                if dialog then dialog.data = pName end
            end,
        },
        {
            text = L["Load Set"],
            func = function()
                if GuardCombat() then return end
                activeProfileName = pName
                local dialog = StaticPopup_Show("NEMADDON_CONFIRM_APPLY", pName)
                if dialog then dialog.data = pName end
            end,
        },
        {
            text = L["Enable Addons"],
            func = function()
                if GuardCombat() then return end
                if p and p.addons then
                    for name in pairs(p.addons) do EnableAddonWithDeps(name, false) end
                    UI:Refresh()
                end
            end,
        },
        {
            text = L["Disable Addons"],
            func = function()
                if GuardCombat() then return end
                if p and p.addons then
                    for name in pairs(p.addons) do
                        if not Mgr:IsAddonLocked(name) then Mgr:DisableAddOn(name) end
                    end
                    UI:Refresh()
                end
            end,
        },
        { isSeparator = true },
        {
            text = L["Duplicate"],
            func = function()
                local dialog = StaticPopup_Show("NEMADDON_DUPLICATE_PROFILE", pName)
                if dialog then dialog.data = pName end
            end,
        },
        {
            text = L["Rename"],
            func = function()
                local dialog = StaticPopup_Show("NEMADDON_RENAME_PROFILE", pName)
                if dialog then dialog.data = pName end
            end,
        },
        {
            text = L["Export to string..."],
            func = function()
                local str, err = Mgr:ExportProfileString(pName)
                if not str then
                    Say(string_format(L["Could not export '%s': %s"], pName, tostring(err)))
                    return
                end
                CloseAllMenus()
                UI:ShowTransferBox("export", str)
            end,
        },
        {
            text = L["Delete"],
            func = function()
                local dialog = StaticPopup_Show("NEMADDON_CONFIRM_DELETE", pName)
                if dialog then dialog.data = pName end
            end,
        },
    }
end

local function ShowProfilesMenu(anchor)
    local m1 = menuFrames[1]
    if m1 and m1:IsShown() and m1.anchor == anchor then
        CloseAllMenus()
        return
    end

    local list = Mgr:GetProfileList()
    local entries = {
        { text = string.upper(L["Addon Sets"] or "Addon Sets"), isTitle = true },
    }

    if #list == 0 then
        tinsert(entries, { text = L["No addon sets yet"] or "No addon sets yet", disabled = true })
    else
        for _, name in ipairs(list) do
            local pName = name
            local isCur = (pName == activeProfileName)
            tinsert(entries, {
                text = pName,
                checked = isCur,
                hasSubmenu = true,
                submenu = function() return GetProfileSubmenu(pName) end,
                func = function()
                    activeProfileName = pName
                    UI:Refresh()
                end,
            })
        end
    end

    tinsert(entries, { isSeparator = true })
    tinsert(entries, {
        text = L["Create new addon set"] or "Create new addon set",
        func = function() StaticPopup_Show("NEMADDON_NEW_PROFILE") end,
    })
    tinsert(entries, {
        text = L["Import from string..."],
        func = function()
            CloseAllMenus()
            UI:ShowTransferBox("import", nil, function(box)
                local sets, _, collisions = Mgr:ReadProfileString(box.edit:GetText())
                if not sets then
                    box.status:SetText("|cffff5555" .. L["That does not look like an addon set string."] .. "|r")
                    return
                end
                if #collisions > 0 then
                    local dialog = StaticPopup_Show("NEMADDON_CONFIRM_IMPORT",
                        table.concat(collisions, ", "))
                    if dialog then dialog.data = { sets = sets, collisions = collisions, box = box } end
                    return
                end
                local added = Mgr:ApplyProfileString(sets, nil)
                box.status:SetText(string_format("|cff00ccff" .. L["Imported %d sets."] .. "|r", added))
                UI:Refresh()
            end)
        end,
    })
    tinsert(entries, {
        text = L["Cancel"],
        func = function() CloseAllMenus() end,
    })

    ShowMenu(anchor, entries, 1)
end

local SMART_FILTERS = {
    { key = nil,          labelKey = "All" },
    { key = "*enabled",   labelKey = "Enabled" },
    { key = "*disabled",  labelKey = "Disabled" },
    { key = "*locked",    labelKey = "Locked" },
}

local SMART_FILTER_KEYS = {
    ["*enabled"]  = true,
    ["*disabled"] = true,
    ["*locked"]   = true,
}

-- Retired from the UI (overlaps Enabled) while kept in NemAddonManager for compat.
local HIDDEN_FIXED_KEYS = {
    ["*active"] = true,
}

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
    if not self.reopenParent then return end
    self.reopenParent = false
    local parentFrame = GetNemUIParentFrame()
    if type(parentFrame) == "table" and type(parentFrame.Show) == "function" then
        parentFrame:Show()
        if type(parentFrame.Raise) == "function" then parentFrame:Raise() end
    end
end

-- Consolidated upvalue table for UI:CreateFrame() so it stays far below WoW Lua 5.1's 60-upvalue hard limit.
local AM = {
    AddTip               = AddTip,
    ApplyBackdrop        = ApplyBackdrop,
    ApplyBrushedGrain    = ApplyBrushedGrain,
    ApplyMachinedPlate   = ApplyMachinedPlate,
    ApplyRecessedWell    = ApplyRecessedWell,
    AttachDropShadow     = AttachDropShadow,
    ClampLabel           = ClampLabel,
    CloseAllMenus        = CloseAllMenus,
    ComputeTiers         = ComputeTiers,
    CreateFlatButton     = CreateFlatButton,
    CreateFlatScrollBar  = CreateFlatScrollBar,
    DisablePixelSnap     = DisablePixelSnap,
    EnableAddonWithDeps  = EnableAddonWithDeps,
    FitButton            = FitButton,
    GetPalette           = GetPalette,
    MakeFlatCheckBox     = MakeFlatCheckBox,
    MakeKitIcon          = MakeKitIcon,
    Reface               = Reface,
    SetAdditiveSafe      = SetAdditiveSafe,
    SetGradientSafe      = SetGradientSafe,
    ShowProfilesMenu     = ShowProfilesMenu,
    SMART_FILTERS        = SMART_FILTERS,
    SMART_FILTER_KEYS    = SMART_FILTER_KEYS,
    HIDDEN_FIXED_KEYS    = HIDDEN_FIXED_KEYS,
    CPU_BAR_FIELDS       = CPU_BAR_FIELDS,
    LAYOUT               = LAYOUT,
    TEX                  = TEX,
}

function UI:CreateFrame()
    if self.frame then return self.frame end

    local PAL = AM.GetPalette()
    local t = AM.ComputeTiers()

    local f = CreateFrame("Frame", "NemAddonManagerFrame", UIParent, "BackdropTemplate")
    f:SetSize(AM.LAYOUT.FRAME_WIDTH, AM.LAYOUT.FRAME_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    -- R3-1: FULLSCREEN sits strictly above scrim + /nemui (DIALOG) and strictly below
    -- transferFrame/StaticPopups (FULLSCREEN_DIALOG) and context menus (TOOLTIP).
    f:SetFrameStrata("FULLSCREEN")
    f:SetToplevel(true)
    if f.SetFrameLevel then f:SetFrameLevel(200) end
    tinsert(UISpecialFrames, "NemAddonManagerFrame")

    -- R3-1: Matching full-screen dark modal scrim parented to f so Escape auto-hides it cleanly
    local scrim = CreateFrame("Frame", "NemAddonManagerScrim", f)
    scrim:SetAllPoints(UIParent)
    scrim:SetFrameStrata("DIALOG")
    if scrim.SetFixedFrameStrata then scrim:SetFixedFrameStrata(true) end
    if scrim.SetFixedFrameLevel then scrim:SetFixedFrameLevel(true) end
    if scrim.SetFrameLevel then scrim:SetFrameLevel(190) end
    scrim:EnableMouse(true)
    local scrimTex = scrim:CreateTexture(nil, "BACKGROUND")
    scrimTex:SetAllPoints(true)
    scrimTex:SetColorTexture(0.016, 0.024, 0.039, 0.62)
    f.scrim = scrim
    self.scrim = scrim

    -- 9-slice boosted outer drop shadow (18px) + 1.00-opaque matte S1 root canvas (NO grain on root canvas!)
    f.shadowTex = AM.AttachDropShadow(f, 18)
    AM.ApplyBackdrop(f, PAL.BG_CANVAS, 1, 1, 1, 0.11)

    -- B2: Keep canvasBay strictly above root f's opaque BackdropTemplate (+1) and strictly below
    -- chrome, controls, listContainer, and sidebar (+2) so bayGlowTex + etched watermark render visibly.
    local baseLvl = (f.GetFrameLevel and f:GetFrameLevel()) or 200
    if type(baseLvl) ~= "number" then baseLvl = 200 end

    -- E1 + E2: De-crushed S1 bay (#0B101A -> #090D16, ZERO dark bottom/right vignette)
    -- + 460x380 pure-class nem-bayglow.tga + 2-pass etched emblem-watermark-addons.tga + 8px top/left shadows
    local canvasBay = CreateFrame("Frame", nil, f, "BackdropTemplate")
    canvasBay:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -45)
    canvasBay:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 45)
    if canvasBay.SetFrameLevel then canvasBay:SetFrameLevel(baseLvl + 1) end
    if canvasBay.SetClipsChildren then canvasBay:SetClipsChildren(true) end
    AM.ApplyBackdrop(canvasBay, PAL.BG_CANVAS, 0, 0, 0, 0)
    local bayBot = PAL.BG_CANVAS_BOT or { 0.035, 0.051, 0.086, 1.00 }
    local baySatinGrad = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 0)
    baySatinGrad:SetAllPoints(true)
    AM.SetGradientSafe(baySatinGrad, "VERTICAL",
        bayBot[1],        bayBot[2],        bayBot[3],        1.00,
        PAL.BG_CANVAS[1], PAL.BG_CANVAS[2], PAL.BG_CANVAS[3], 1.00)
    f.canvasBay = canvasBay
    f.baySatinGrad = baySatinGrad

    local bayGlowTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 1)
    bayGlowTex:SetSize(460, 380)
    bayGlowTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 24, -24)
    if bayGlowTex.SetTexture then bayGlowTex:SetTexture(AM.TEX.BAYGLOW, "CLAMP", "CLAMP") end
    AM.SetAdditiveSafe(bayGlowTex)
    AM.DisablePixelSnap(bayGlowTex)
    f.bayGlowTex = bayGlowTex

    -- E2: 2-pass Laser-Etched Addon Manager Emblem Watermark (256x256, BOTTOMRIGHT +28,-26; visible on sparse Locked tab)
    local watermarkShadowTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 2)
    watermarkShadowTex:SetSize(256, 256)
    watermarkShadowTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 29.5, -27.5)
    if watermarkShadowTex.SetTexture then watermarkShadowTex:SetTexture(AM.TEX.WATERMARK_ADDONS, "CLAMP", "CLAMP") end
    if watermarkShadowTex.SetBlendMode then watermarkShadowTex:SetBlendMode("BLEND") end
    if watermarkShadowTex.SetVertexColor then watermarkShadowTex:SetVertexColor(0, 0, 0, 0.40) end
    AM.DisablePixelSnap(watermarkShadowTex)
    f.watermarkShadowTex = watermarkShadowTex

    local watermarkRimTex = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 3)
    watermarkRimTex:SetSize(256, 256)
    watermarkRimTex:SetPoint("BOTTOMRIGHT", canvasBay, "BOTTOMRIGHT", 28, -26)
    if watermarkRimTex.SetTexture then watermarkRimTex:SetTexture(AM.TEX.WATERMARK_ADDONS, "CLAMP", "CLAMP") end
    AM.SetAdditiveSafe(watermarkRimTex)
    AM.DisablePixelSnap(watermarkRimTex)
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
    AM.SetGradientSafe(bayTopShadow, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.44)
    f.bayTopShadow = bayTopShadow

    local bayLeftShadow = canvasBay:CreateTexture(nil, "BACKGROUND", nil, 5)
    bayLeftShadow:SetWidth(8)
    bayLeftShadow:SetPoint("TOPLEFT", canvasBay, "TOPLEFT", 0, 0)
    bayLeftShadow:SetPoint("BOTTOMLEFT", canvasBay, "BOTTOMLEFT", 0, 0)
    AM.SetGradientSafe(bayLeftShadow, "HORIZONTAL", 0, 0, 0, 0.44, 0, 0, 0, 0)
    f.bayLeftShadow = bayLeftShadow

    -- Unified NemFramework v3.7 titlebar (44px): CNC #101724 + hairline grain + 260x44 H1 hex + 360px spotlight + E3 speculars
    local titleBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    titleBar:SetHeight(44)
    titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    if titleBar.SetFrameLevel then titleBar:SetFrameLevel(baseLvl + 2) end
    if titleBar.SetClipsChildren then titleBar:SetClipsChildren(true) end
    AM.ApplyBackdrop(titleBar, PAL.BG_CHROME, 0, 0, 0, 0)
    AM.ApplyBrushedGrain(titleBar, 0.055, 1)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f.titleBar = titleBar

    -- H1: Upgraded 2x single-layer flat-top 2D emblem hex collar (260x44, POT 512x128 crop 88/128, ADD, pure class color)
    local headerHex = titleBar:CreateTexture(nil, "BACKGROUND", nil, 2)
    headerHex:SetSize(260, 44)
    headerHex:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, 0)
    if headerHex.SetTexture then headerHex:SetTexture(AM.TEX.HEADER_HEX, "CLAMP", "CLAMP") end
    if headerHex.SetTexCoord then headerHex:SetTexCoord(0, 1, 0, 88 / 128) end
    AM.SetAdditiveSafe(headerHex)
    AM.DisablePixelSnap(headerHex)
    f.headerHexTex = headerHex

    -- E2: Widened 360px top-left radial additive studio spotlight
    local studioGlow = titleBar:CreateTexture(nil, "ARTWORK", nil, -1)
    studioGlow:SetSize(360, 46)
    studioGlow:SetPoint("TOPLEFT", titleBar, "TOPLEFT", -48, 0)
    if studioGlow.SetTexture then studioGlow:SetTexture(AM.TEX.GLOW) end
    if studioGlow.SetTexCoord then studioGlow:SetTexCoord(0, 1, 1, 0) end
    AM.SetAdditiveSafe(studioGlow)
    AM.DisablePixelSnap(studioGlow)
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
    AM.SetAdditiveSafe(titleSpecular)
    f.titleSpecular = titleSpecular

    local titleSheen = titleBar:CreateTexture(nil, "ARTWORK", nil, 0)
    titleSheen:SetHeight(14)
    titleSheen:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, -2)
    titleSheen:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, -2)
    AM.SetGradientSafe(titleSheen, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.045)
    AM.SetAdditiveSafe(titleSheen)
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
    if seatTex.SetTexture then seatTex:SetTexture(AM.TEX.SEAT) end
    AM.DisablePixelSnap(seatTex)
    f.emblemSeat = seatTex

    local emblemBox = CreateFrame("Frame", nil, seatBox)
    emblemBox:SetSize(26, 26)
    emblemBox:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
    local emblemFrameTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 0)
    emblemFrameTex:SetAllPoints(true)
    emblemFrameTex:SetTexture(AM.TEX.EMBLEM_FRAME, nil, nil, "TRILINEAR")
    AM.DisablePixelSnap(emblemFrameTex)
    local emblemMarkTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 1)
    emblemMarkTex:SetAllPoints(true)
    emblemMarkTex:SetTexture(AM.TEX.EMBLEM_ADDONS, nil, nil, "TRILINEAR")
    AM.DisablePixelSnap(emblemMarkTex)
    emblemMarkTex:SetVertexColor(t.lr, t.lg, t.lb, 1)
    f.emblemFrameTex = emblemFrameTex
    f.emblemMarkTex = emblemMarkTex
    f.logo = seatBox

    -- Pure-white title + R3-8 full-title milled seam (65% solid core + 35%+24px right taper)
    local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("LEFT", seatBox, "RIGHT", 8, 3)
    title:SetText("Nem: " .. (L["Addon Manager"] or "Addon Manager"))
    title:SetTextColor(1, 1, 1, 1)
    AM.Reface(title, 15, "")
    f.title = title

    -- R4-6: End glowing title underline trace at titleWidth + 8px so it never underlines /nemaddons
    local tw = title.GetUnboundedStringWidth and title:GetUnboundedStringWidth()
    if type(tw) ~= "number" then
        tw = title.GetStringWidth and title:GetStringWidth()
    end
    if type(tw) ~= "number" then tw = 140 end
    local totalTraceW = math_max(60, math.ceil(tw + 8))
    local coreW = math_max(36, math.ceil(totalTraceW * 0.65))
    local fadeW = math_max(20, totalTraceW - coreW)

    local milledSeam = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
    milledSeam:SetSize(math_max(68, totalTraceW + 4), 12)
    milledSeam:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, 3)
    if milledSeam.SetTexture then milledSeam:SetTexture(AM.TEX.MILLED) end
    AM.DisablePixelSnap(milledSeam)
    f.milledSeam = milledSeam

    local lightTrace = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
    lightTrace:SetSize(coreW, 2)
    lightTrace:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    AM.SetAdditiveSafe(lightTrace)
    lightTrace:SetColorTexture(t.lr, t.lg, t.lb, t.traceAlpha)
    f.lightTrace = lightTrace
    f.lightTraceCore = lightTrace

    local lightTraceFade = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
    lightTraceFade:SetSize(fadeW, 2)
    lightTraceFade:SetPoint("TOPLEFT", lightTrace, "TOPRIGHT", 0, 0)
    AM.SetAdditiveSafe(lightTraceFade)
    AM.SetGradientSafe(lightTraceFade, "HORIZONTAL", t.lr, t.lg, t.lb, t.traceAlpha, t.lr, t.lg, t.lb, 0)
    f.lightTraceFade = lightTraceFade

    local slashCol = PAL.TEXT_SLASH or { 0.54, 0.59, 0.69, 1.00 }
    local slashHint = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slashHint:SetPoint("LEFT", title, "RIGHT", 8, -1)
    slashHint:SetText("/nemaddons")
    slashHint:SetTextColor(slashCol[1], slashCol[2], slashCol[3], 1)
    AM.Reface(slashHint, 11, "")
    f.slashHint = slashHint

    -- Flat 26x26 nem-kit close-x button (zero legacy Blizzard UIPanelCloseButton)
    local closeBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -9, 0)
    AM.ApplyBackdrop(closeBtn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local closeIcon = AM.MakeKitIcon(closeBtn, "close-x", 11, "OVERLAY")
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
    closeBtn:SetScript("OnClick", function()
        AM.CloseAllMenus()
        f:Hide()
    end)
    closeBtn.icon = closeIcon
    f.closeBtn = closeBtn

    local scope = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scope:SetPoint("RIGHT", closeBtn, "LEFT", -12, 0)
    scope:SetText(L["Applies to: all characters"])
    scope:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
    AM.Reface(scope, 10.5, "")

    ---------------------------------------------------------------------------
    -- Top Control Bar (E4 recessed #060910 S3 wells with 1px (0.63,0.75,0.92,0.22) borders)
    ---------------------------------------------------------------------------
    local profBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    profBtn:SetSize(184, 24)
    profBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -54)
    if profBtn.SetFrameLevel then profBtn:SetFrameLevel(baseLvl + 2) end
    AM.ApplyBackdrop(profBtn, PAL.BG_WELL, AM.LAYOUT.WELL_BORDER_INPUT[1], AM.LAYOUT.WELL_BORDER_INPUT[2],
        AM.LAYOUT.WELL_BORDER_INPUT[3], AM.LAYOUT.WELL_BORDER_INPUT[4])
    AM.ApplyRecessedWell(profBtn, { fillColor = PAL.BG_WELL })
    do
        local chev = AM.MakeKitIcon(profBtn, "chevron-down", 11, "OVERLAY")
        chev:SetPoint("RIGHT", profBtn, "RIGHT", -8, 0)
        chev:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        profBtn.caret = chev

        profBtn.label = profBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        profBtn.label:SetPoint("LEFT", profBtn, "LEFT", 8, 0)
        profBtn.label:SetPoint("RIGHT", chev, "LEFT", -6, 0)
        profBtn.label:SetJustifyH("LEFT")
        profBtn.label:SetWordWrap(false)
        profBtn.label:SetText(activeProfileName or L["Select Addon Set"] or "Select Addon Set")
        profBtn.label:SetTextColor(1, 1, 1, 1)
        AM.Reface(profBtn.label, 11.5, "")

        profBtn:SetScript("OnEnter", function()
            local ti = AM.ComputeTiers()
            if profBtn.SetBackdropBorderColor then profBtn:SetBackdropBorderColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha) end
            chev:SetVertexColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
        end)
        profBtn:SetScript("OnLeave", function()
            if profBtn.SetBackdropBorderColor then
                profBtn:SetBackdropBorderColor(AM.LAYOUT.WELL_BORDER_INPUT[1], AM.LAYOUT.WELL_BORDER_INPUT[2],
                    AM.LAYOUT.WELL_BORDER_INPUT[3], AM.LAYOUT.WELL_BORDER_INPUT[4])
            end
            chev:SetVertexColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        end)
    end
    profBtn:SetScript("OnClick", function(self)
        AM.ShowProfilesMenu(self)
    end)
    AM.AddTip(profBtn, L["Addon Sets"] or "Addon Sets",
        L["Click to switch, snapshot, load, duplicate, rename, or manage addon sets."]
            or "Click to switch, snapshot, load, duplicate, rename, or manage addon sets.")
    f.profBtn = profBtn

    -- Clean flat utility buttons with explicit labels & tooltips (M3: Categories highlights when open)
    local btnSidebar = AM.CreateFlatButton(f, 88, 24, L["Categories"] or "Categories", 11)
    btnSidebar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -54)
    if btnSidebar.SetFrameLevel then btnSidebar:SetFrameLevel(baseLvl + 2) end
    AM.FitButton(btnSidebar, 82)
    btnSidebar:SetScript("OnClick", function()
        local opts = Mgr.EnsureSV().managerOptions
        opts.sidebarVisible = not opts.sidebarVisible
        UI:ApplyLayout()
        UI:Refresh()
    end)
    AM.AddTip(btnSidebar, L["Categories"], L["Show or hide the category sidebar."])
    f.btnSidebar = btnSidebar

    local btnOptions = AM.CreateFlatButton(f, 72, 24, L["Options"] or "Options", 11)
    btnOptions:SetPoint("RIGHT", btnSidebar, "LEFT", -6, 0)
    if btnOptions.SetFrameLevel then btnOptions:SetFrameLevel(baseLvl + 2) end
    AM.FitButton(btnOptions, 68)
    btnOptions:SetScript("OnClick", function(self) UI:ShowOptionsMenu(self) end)
    AM.AddTip(btnOptions, L["Options"], L["What the list shows, and what the Escape menu's AddOns button opens."])
    f.btnOptions = btnOptions

    -- M3 / E4: Pure flat S3 recessed search well (#060910 + 1px (0.63,0.75,0.92,0.22) rim + 12x12 search glyph + clear x)
    local searchBox = CreateFrame("EditBox", nil, f, "BackdropTemplate")
    searchBox:SetHeight(24)
    searchBox:SetPoint("LEFT", profBtn, "RIGHT", 10, 0)
    searchBox:SetPoint("RIGHT", btnOptions, "LEFT", -10, 0)
    if searchBox.SetFrameLevel then searchBox:SetFrameLevel(baseLvl + 2) end
    searchBox:SetAutoFocus(false)
    searchBox:SetFontObject("GameFontHighlight")
    AM.Reface(searchBox, 11.5, "")
    searchBox:SetTextColor(1, 1, 1, 1)
    if searchBox.SetTextInsets then searchBox:SetTextInsets(22, 20, 0, 0) end
    AM.ApplyBackdrop(searchBox, PAL.BG_WELL, AM.LAYOUT.WELL_BORDER_INPUT[1], AM.LAYOUT.WELL_BORDER_INPUT[2],
        AM.LAYOUT.WELL_BORDER_INPUT[3], AM.LAYOUT.WELL_BORDER_INPUT[4])
    AM.ApplyRecessedWell(searchBox, { fillColor = PAL.BG_WELL })

    local searchGlyph = AM.MakeKitIcon(searchBox, "search", 12, "OVERLAY")
    searchGlyph:SetPoint("LEFT", searchBox, "LEFT", 6, 0)
    searchGlyph:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
    searchBox.searchIcon = searchGlyph

    local searchClear = CreateFrame("Button", nil, searchBox)
    searchClear:SetSize(16, 16)
    searchClear:SetPoint("RIGHT", searchBox, "RIGHT", -3, 0)
    local clearIcon = AM.MakeKitIcon(searchClear, "close-x", 9, "OVERLAY")
    clearIcon:SetPoint("CENTER", searchClear, "CENTER", 0, 0)
    clearIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
    searchClear:SetScript("OnEnter", function() clearIcon:SetVertexColor(1, 1, 1, 1) end)
    searchClear:SetScript("OnLeave", function()
        clearIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
    end)
    searchClear:SetScript("OnClick", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
        currentSearchText = ""
        UI:RefreshList()
    end)
    searchClear:Hide()
    searchBox.clearButton = searchClear

    local searchPH = searchBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchPH:SetPoint("LEFT", searchBox, "LEFT", 22, 0)
    searchPH:SetPoint("RIGHT", searchBox, "RIGHT", -20, 0)
    searchPH:SetJustifyH("LEFT")
    searchPH:SetText(L["Search addons..."])
    searchPH:SetTextColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.90)
    AM.Reface(searchPH, 11, "")
    searchBox.placeholderFS = searchPH
    searchBox.Instructions = searchPH

    local searchFocused, searchHovered = false, false
    local function PaintSearch()
        local ti = AM.ComputeTiers()
        if searchBox.SetBackdropBorderColor then
            if searchFocused or searchHovered then
                searchBox:SetBackdropBorderColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
            else
                searchBox:SetBackdropBorderColor(AM.LAYOUT.WELL_BORDER_INPUT[1], AM.LAYOUT.WELL_BORDER_INPUT[2],
                    AM.LAYOUT.WELL_BORDER_INPUT[3], AM.LAYOUT.WELL_BORDER_INPUT[4])
            end
        end
        if searchFocused then
            searchGlyph:SetVertexColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
        else
            searchGlyph:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 1)
        end
    end
    local function SyncSearchPlaceholder()
        local txt = searchBox:GetText() or ""
        local empty = (txt == "")
        searchPH:SetShown(empty)
        searchClear:SetShown(not empty)
    end
    searchBox:SetScript("OnEnter", function() searchHovered = true; PaintSearch() end)
    searchBox:SetScript("OnLeave", function() searchHovered = false; PaintSearch() end)
    searchBox:SetScript("OnEditFocusGained", function() searchFocused = true; PaintSearch() end)
    searchBox:SetScript("OnEditFocusLost", function() searchFocused = false; PaintSearch(); SyncSearchPlaceholder() end)
    searchBox:SetScript("OnTextChanged", function(self)
        currentSearchText = self:GetText() or ""
        SyncSearchPlaceholder()
        UI:RefreshList()
    end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    SyncSearchPlaceholder()
    f.searchBox = searchBox

    ---------------------------------------------------------------------------
    -- Segmented Smart View Filter Bar: All | Enabled | Disabled | Locked
    ---------------------------------------------------------------------------
    local filterBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    filterBar:SetHeight(24)
    filterBar:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -84)
    filterBar:SetWidth(370)
    if filterBar.SetFrameLevel then filterBar:SetFrameLevel(baseLvl + 2) end
    AM.ApplyBackdrop(filterBar, { 0, 0, 0, 0 }, PAL.BORDER_INPUT[1], PAL.BORDER_INPUT[2],
        PAL.BORDER_INPUT[3], PAL.BORDER_INPUT[4])
    AM.ApplyRecessedWell(filterBar)
    f.filterBar = filterBar
    f.filterSegs = {}

    local segW = math_floor((370 - 2) / #AM.SMART_FILTERS)
    for i, def in ipairs(AM.SMART_FILTERS) do
        local seg = CreateFrame("Button", nil, filterBar)
        local bw = (i == #AM.SMART_FILTERS) and (370 - 2 - segW * (#AM.SMART_FILTERS - 1)) or segW
        seg:SetSize(bw, 22)
        seg:SetPoint("LEFT", filterBar, "LEFT", 1 + (i - 1) * segW, 0)

        local bg = seg:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(true)
        local glow = seg:CreateTexture(nil, "ARTWORK", nil, 0)
        glow:SetHeight(14)
        glow:SetPoint("BOTTOMLEFT", seg, "BOTTOMLEFT", 0, 0)
        glow:SetPoint("BOTTOMRIGHT", seg, "BOTTOMRIGHT", 0, 0)
        if glow.SetTexture then glow:SetTexture(AM.TEX.GLOW) end
        AM.SetAdditiveSafe(glow)
        AM.DisablePixelSnap(glow)
        glow:Hide()
        local hl = seg:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(true)
        hl:SetColorTexture(1, 1, 1, 0.05)

        local indicator = seg:CreateTexture(nil, "ARTWORK", nil, 2)
        indicator:SetHeight(2)
        indicator:SetPoint("BOTTOMLEFT", seg, "BOTTOMLEFT", 0, 0)
        indicator:SetPoint("BOTTOMRIGHT", seg, "BOTTOMRIGHT", 0, 0)
        indicator:Hide()

        local fs = seg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER", 0, 1)
        AM.Reface(fs, 10.5, "")
        fs:SetText(L[def.labelKey] or def.labelKey)

        if i > 1 then
            local sep = seg:CreateTexture(nil, "ARTWORK", nil, 1)
            sep:SetWidth(1)
            sep:SetPoint("TOPLEFT", seg, "TOPLEFT", 0, 0)
            sep:SetPoint("BOTTOMLEFT", seg, "BOTTOMLEFT", 0, 0)
            sep:SetColorTexture(1, 1, 1, 0.08)
        end

        local filterKey = def.key
        seg:SetScript("OnClick", function()
            local sv = Mgr.EnsureSV()
            local selected = sv.managerOptions.selected
            for fk in pairs(AM.SMART_FILTER_KEYS) do selected[fk] = nil end
            for fk in pairs(AM.HIDDEN_FIXED_KEYS) do selected[fk] = nil end
            if filterKey then selected[filterKey] = true end
            UI.filterNotInSet = false
            UI:Refresh()
        end)

        f.filterSegs[i] = { button = seg, bg = bg, glow = glow, indicator = indicator, label = fs, key = filterKey }
    end

    -- M6: Dedicated "Not in set" quick-filter pill beside the 4-segment bar
    local notInSetBtn = AM.CreateFlatButton(f, 84, 24, L["Not in set"] or "Not in set", 10.5, "", "default")
    notInSetBtn:SetPoint("LEFT", filterBar, "RIGHT", 6, 0)
    if notInSetBtn.SetFrameLevel then notInSetBtn:SetFrameLevel(baseLvl + 2) end
    notInSetBtn:SetScript("OnClick", function()
        UI.filterNotInSet = not UI.filterNotInSet
        UI:Refresh()
    end)
    AM.AddTip(notInSetBtn, L["Not in set"] or "Not in set",
        L["Show enabled addons that are not included in the currently selected addon set."]
            or "Show enabled addons that are not included in the currently selected addon set.")
    f.notInSetFilterBtn = notInSetBtn

    ---------------------------------------------------------------------------
    -- Category Sidebar (E1/E3: 1.00-opaque S2 #141D2E card + 1px catchlight + 6px shadow + 28px machined header w/ class bleed)
    ---------------------------------------------------------------------------
    local sidebar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    sidebar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -84)
    sidebar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 76)
    sidebar:SetWidth(AM.LAYOUT.SIDEBAR_WIDTH)
    if sidebar.SetFrameLevel then sidebar:SetFrameLevel(baseLvl + 2) end
    AM.ApplyBackdrop(sidebar, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    AM.ApplyMachinedPlate(sidebar, PAL.BG_CARD)
    local sideShadow = AM.AttachDropShadow(sidebar, 6)
    if sideShadow and sideShadow.SetVertexColor then sideShadow:SetVertexColor(1, 1, 1, 0.50) end
    sidebar.dropShadow = sideShadow
    local hlCol = PAL.HIGHLIGHT_TOP or { 0.70, 0.82, 1.00, 0.20 }
    local sideCatch = sidebar:CreateTexture(nil, "ARTWORK", nil, 3)
    sideCatch:SetHeight(1)
    sideCatch:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 1, -1)
    sideCatch:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -1, -1)
    sideCatch:SetColorTexture(hlCol[1], hlCol[2], hlCol[3], hlCol[4] or 0.20)
    sidebar.topCatchlight = sideCatch
    sidebar:SetClipsChildren(true)
    f.sidebar = sidebar

    -- E3: 28px machined card header strip on CATEGORIES drawer + 170x28 class ADD bleed
    local catHead = CreateFrame("Frame", nil, sidebar)
    catHead:SetHeight(26)
    catHead:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 1, -1)
    catHead:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -1, -1)
    local hdrTop = PAL.BG_CARD_HEADER or { 0.102, 0.145, 0.231, 1.00 }
    local catHeadStrip = catHead:CreateTexture(nil, "BACKGROUND", nil, 1)
    catHeadStrip:SetAllPoints(true)
    AM.SetGradientSafe(catHeadStrip, "VERTICAL",
        PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 1.00,
        hdrTop[1],      hdrTop[2],      hdrTop[3],      1.00)
    local catHeadBleed = catHead:CreateTexture(nil, "ARTWORK", nil, 0)
    catHeadBleed:SetSize(170, 26)
    catHeadBleed:SetPoint("TOPLEFT", catHead, "TOPLEFT", 2, 0)
    AM.SetAdditiveSafe(catHeadBleed)
    f.catHeadBleed = catHeadBleed
    local catHeadDiv = catHead:CreateTexture(nil, "ARTWORK", nil, 2)
    catHeadDiv:SetHeight(1)
    catHeadDiv:SetPoint("BOTTOMLEFT", catHead, "BOTTOMLEFT", 0, 0)
    catHeadDiv:SetPoint("BOTTOMRIGHT", catHead, "BOTTOMRIGHT", 0, 0)
    catHeadDiv:SetColorTexture(1, 1, 1, 0.08)

    local catHeadTick = catHead:CreateTexture(nil, "ARTWORK", nil, 2)
    catHeadTick:SetWidth(2)
    catHeadTick:SetPoint("TOPLEFT", catHead, "TOPLEFT", 0, 0)
    catHeadTick:SetPoint("BOTTOMLEFT", catHead, "BOTTOMLEFT", 0, 1)
    catHeadTick:SetColorTexture(t.lr, t.lg, t.lb, 1)
    f.catHeadTick = catHeadTick
    local catHeadFS = catHead:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    catHeadFS:SetPoint("LEFT", catHeadTick, "RIGHT", 8, 0)
    catHeadFS:SetText(string.upper(L["Categories"] or "Categories"))
    catHeadFS:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
    AM.Reface(catHeadFS, 10, "")
    f.catHeadFS = catHeadFS

    local function SelectCategoryExclusive(key)
        local sv = Mgr.EnsureSV()
        local selected = sv.managerOptions.selected
        local isOnly = selected[key] and true or false
        if isOnly then
            for k, v in pairs(selected) do
                if v and k ~= key then
                    isOnly = false
                    break
                end
            end
        end
        wipe(selected)
        if not isOnly then
            selected[key] = true
        end
        UI:Refresh()
    end

    local btnNewCat = AM.CreateFlatButton(sidebar, 174, 18, L["New Category"], 10.5)
    btnNewCat:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -30)
    btnNewCat:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -8, -30)
    btnNewCat:SetScript("OnClick", function() StaticPopup_Show("NEMADDON_NEW_CATEGORY") end)

    local btnSelectAll = AM.CreateFlatButton(sidebar, 84, 16, L["Select All"], 10)
    btnSelectAll:SetPoint("TOPLEFT", btnNewCat, "BOTTOMLEFT", 0, -2)
    AM.ClampLabel(btnSelectAll, 80)
    btnSelectAll:SetScript("OnClick", function()
        local sv = Mgr.EnsureSV()
        for _, cat in ipairs(Mgr:GetCategoryList()) do
            if cat.type ~= "fixed" or (not AM.SMART_FILTER_KEYS[cat.key] and not AM.HIDDEN_FIXED_KEYS[cat.key]) then
                sv.managerOptions.selected[cat.key] = true
            end
        end
        UI:Refresh()
    end)

    local btnSelectNone = AM.CreateFlatButton(sidebar, 84, 16, L["Select None"], 10)
    btnSelectNone:SetPoint("TOPRIGHT", btnNewCat, "BOTTOMRIGHT", 0, -2)
    AM.ClampLabel(btnSelectNone, 80)
    btnSelectNone:SetScript("OnClick", function()
        Mgr:ClearCategorySelection()
        UI:Refresh()
    end)

    local catScroll = AM.CreateFlatScrollBar("NemAddonManagerCatScrollBar", sidebar)
    catScroll:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, -AM.LAYOUT.CAT_TOP_INSET)
    catScroll:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -4, AM.LAYOUT.CAT_BOTTOM_INSET)
    catScroll:SetScript("OnValueChanged", function(_, val) UI:UpdateCategoryRows(math_floor(val)) end)
    f.catScroll = catScroll

    sidebar:EnableMouseWheel(true)
    sidebar:SetScript("OnMouseWheel", function(_, delta)
        catScroll:SetValue(catScroll:GetValue() - delta * 3)
    end)

    for i = 1, AM.LAYOUT.MAX_CAT_ROWS do
        local row = CreateFrame("Button", nil, sidebar)
        row:SetHeight(AM.LAYOUT.CAT_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, -(AM.LAYOUT.CAT_TOP_INSET + (i - 1) * AM.LAYOUT.CAT_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -14, -(AM.LAYOUT.CAT_TOP_INSET + (i - 1) * AM.LAYOUT.CAT_ROW_HEIGHT))
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        -- M2: neutral raised slate + 2px left light core (zero khaki row fill)
        row.sel = row:CreateTexture(nil, "BACKGROUND")
        row.sel:SetAllPoints()
        row.sel:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2], PAL.BG_RAISED[3], 0.90)
        row.sel:Hide()

        row.selBar = row:CreateTexture(nil, "ARTWORK", nil, 2)
        row.selBar:SetWidth(2)
        row.selBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row.selBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
        row.selBar:SetColorTexture(t.lr, t.lg, t.lb, 1)
        row.selBar:Hide()

        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.05)

        row.check = AM.MakeFlatCheckBox(row, 14)
        row.check:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.check:SetScript("OnClick", function()
            if row.catKey then
                Mgr:ToggleCategorySelected(row.catKey)
                UI:Refresh()
            end
        end)

        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row.check, "RIGHT", 6, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        AM.Reface(row.label, 11, "")

        row:SetScript("OnClick", function(self, button)
            if not self.catKey then return end
            if button == "RightButton" then
                UI:ShowCategoryMenu(self)
            else
                SelectCategoryExclusive(self.catKey)
            end
        end)

        catRowPool[i] = row
        row:Hide()
    end

    ---------------------------------------------------------------------------
    -- Addon list (E1: 1.00-opaque S2 #141D2E card + 1px top catchlight + 6px shadow strictly above canvasBay)
    ---------------------------------------------------------------------------
    local listContainer = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listContainer:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -114)
    listContainer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 76)
    if listContainer.SetFrameLevel then listContainer:SetFrameLevel(baseLvl + 2) end
    AM.ApplyBackdrop(listContainer, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    AM.ApplyMachinedPlate(listContainer, PAL.BG_CARD)
    local listShadow = AM.AttachDropShadow(listContainer, 6)
    if listShadow and listShadow.SetVertexColor then listShadow:SetVertexColor(1, 1, 1, 0.50) end
    listContainer.dropShadow = listShadow
    local listCatch = listContainer:CreateTexture(nil, "ARTWORK", nil, 3)
    listCatch:SetHeight(1)
    listCatch:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 1, -1)
    listCatch:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -1, -1)
    listCatch:SetColorTexture(hlCol[1], hlCol[2], hlCol[3], hlCol[4] or 0.20)
    listContainer.topCatchlight = listCatch
    listContainer:SetClipsChildren(true)
    f.listContainer = listContainer

    -- F10: "Load out of date AddOns" toggle, right-aligned on the Smart Filter Bar row
    local outOfDateBtn = CreateFrame("Button", nil, f)
    outOfDateBtn:SetHeight(24)
    outOfDateBtn:SetPoint("BOTTOMRIGHT", listContainer, "TOPRIGHT", -2, 6)
    if outOfDateBtn.SetFrameLevel then outOfDateBtn:SetFrameLevel(baseLvl + 2) end

    local oodCheck = AM.MakeFlatCheckBox(outOfDateBtn, 14)
    oodCheck:SetPoint("LEFT", outOfDateBtn, "LEFT", 0, 0)
    if oodCheck.EnableMouse then oodCheck:EnableMouse(false) end

    local oodLabel = outOfDateBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oodLabel:SetPoint("LEFT", oodCheck, "RIGHT", 6, 0)
    AM.Reface(oodLabel, 11, "")
    oodLabel:SetTextColor(1, 1, 1, 1)
    oodLabel:SetText(L["Load out of date AddOns"] or _G.ADDON_LOAD_OUT_OF_DATE or "Load out of date AddOns")

    local labelW = (oodLabel.GetStringWidth and oodLabel:GetStringWidth()) or 140
    if type(labelW) ~= "number" or labelW < 60 then labelW = 140 end
    local maxOodW = math_max(80, (f:GetWidth() or 760) - 32 - 370 - 12)
    outOfDateBtn:SetWidth(math_min(maxOodW, math_floor(14 + 6 + labelW + 4 + 0.5)))

    outOfDateBtn:SetScript("OnEnter", function()
        local ti = ComputeTiers()
        local target = oodCheck.well or oodCheck
        if target and target.SetBackdropBorderColor then
            target:SetBackdropBorderColor(ti.lr, ti.lg, ti.lb, ti.strokeAlpha)
        end
    end)
    outOfDateBtn:SetScript("OnLeave", function()
        if oodCheck.Repaint then oodCheck:Repaint() end
    end)
    AM.AddTip(outOfDateBtn,
        L["Load out of date AddOns"] or _G.ADDON_LOAD_OUT_OF_DATE or "Load out of date AddOns",
        L["Allows addons marked for an older WoW interface version to load after a reload. If the client restricts changing this in-game, toggle it from Character Select -> AddOns."])

    outOfDateBtn:SetScript("OnClick", function()
        if GuardCombat() then return end
        local want = not Mgr:IsOutOfDateLoadingEnabled()
        local ok, changed = Mgr:SetOutOfDateLoadingEnabled(want)
        oodCheck:SetChecked(Mgr:IsOutOfDateLoadingEnabled())
        if not ok or not changed then
            Say(L["Could not toggle 'Load out of date AddOns' in-game. Enable it from Character Select -> AddOns."]
                or "Could not toggle 'Load out of date AddOns' in-game. Enable it from Character Select -> AddOns.")
        end
        UI:Refresh()
    end)

    outOfDateBtn.check = oodCheck
    outOfDateBtn.label = oodLabel
    f.outOfDateBtn = outOfDateBtn
    f.outOfDateCheck = oodCheck

    -- Calm CPU summary bar + crisp 1px neutral horizontal divider (M3)
    local cpuBar = CreateFrame("Frame", nil, listContainer)
    cpuBar:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 1, -2)
    cpuBar:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -1, -2)
    cpuBar:SetHeight(AM.LAYOUT.CPU_BAR_HEIGHT)
    cpuBar:Hide()
    f.cpuBar = cpuBar

    local barLine = cpuBar:CreateTexture(nil, "ARTWORK")
    barLine:SetHeight(1)
    barLine:SetPoint("BOTTOMLEFT", cpuBar, "BOTTOMLEFT", 0, 0)
    barLine:SetPoint("BOTTOMRIGHT", cpuBar, "BOTTOMRIGHT", 0, 0)
    barLine:SetColorTexture(1, 1, 1, 0.12)
    cpuBar.divider = barLine

    cpuBar.cells = {}
    for i, field in ipairs(AM.CPU_BAR_FIELDS) do
        local cell = CreateFrame("Frame", nil, cpuBar)
        cell:SetPoint("TOP", cpuBar, "TOP", 0, 0)
        cell:SetPoint("BOTTOM", cpuBar, "BOTTOM", 0, 2)

        cell.label = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.label:SetPoint("LEFT", cell, "LEFT", 8, 0)
        cell.label:SetText(L[field.labelKey])
        cell.label:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        AM.Reface(cell.label, 10.5, "")

        cell.value = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cell.value:SetPoint("LEFT", cell.label, "RIGHT", 6, 0)
        AM.Reface(cell.value, 10.5, "")

        cpuBar.cells[i] = cell
    end

    cpuBar:SetScript("OnSizeChanged", function(self, width)
        if not width or width <= 0 then return end
        local cellWidth = width / #self.cells
        for i, cell in ipairs(self.cells) do
            cell:SetWidth(cellWidth)
            cell:ClearAllPoints()
            cell:SetPoint("TOP", self, "TOP", 0, 0)
            cell:SetPoint("BOTTOM", self, "BOTTOM", 0, 1)
            cell:SetPoint("LEFT", self, "LEFT", (i - 1) * cellWidth, 0)
        end
    end)

    local emptyText = listContainer:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    emptyText:SetPoint("CENTER", listContainer, "CENTER", 0, 0)
    emptyText:SetWidth(320)
    emptyText:SetText(L["No addons match. Clear the category selection or the search box."])
    emptyText:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    emptyText:Hide()
    AM.Reface(emptyText, 12, "")
    f.emptyText = emptyText

    local scrollBar = AM.CreateFlatScrollBar("NemAddonManagerScrollBar", listContainer)
    scrollBar:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -4, -AM.LAYOUT.LIST_INSET)
    scrollBar:SetPoint("BOTTOMRIGHT", listContainer, "BOTTOMRIGHT", -4, AM.LAYOUT.LIST_INSET)
    scrollBar:SetScript("OnValueChanged", function(_, val) UI:UpdateRowContent(math_floor(val)) end)
    f.scrollBar = scrollBar

    listContainer:EnableMouseWheel(true)
    listContainer:SetScript("OnMouseWheel", function(_, delta)
        scrollBar:SetValue(scrollBar:GetValue() - delta * 3)
    end)

    local function ToggleRowAddon(row, newState)
        local name = row.addonName
        if not name then return end
        if GuardCombat() then
            row.check:SetChecked(Mgr:IsAddOnEnabled(name))
            return
        end
        if Mgr:IsAddonHardLocked(name) or Mgr:IsAddonLocked(name) then
            row.check:SetChecked(Mgr:IsAddOnEnabled(name))
            return
        end
        if newState then
            AM.EnableAddonWithDeps(name, true)
        else
            Mgr:DisableAddOn(name)
            if activeProfileName then
                Mgr:SetAddonInProfile(activeProfileName, name, false)
            end
        end
        UI:Refresh()
    end

    for i = 1, AM.LAYOUT.MAX_ROWS do
        local row = CreateFrame("Button", nil, listContainer)
        row:SetHeight(AM.LAYOUT.ROW_HEIGHT)
        row:SetPoint("TOPLEFT", listContainer, "TOPLEFT", 6, -((i - 1) * AM.LAYOUT.ROW_HEIGHT + AM.LAYOUT.LIST_INSET))
        row:SetPoint("TOPRIGHT", listContainer, "TOPRIGHT", -14, -((i - 1) * AM.LAYOUT.ROW_HEIGHT + AM.LAYOUT.LIST_INSET))
        row:RegisterForClicks("RightButtonUp")

        row.stripe = row:CreateTexture(nil, "BACKGROUND")
        row.stripe:SetAllPoints()
        row.stripe:SetColorTexture(1, 1, 1, 0.02)
        row.stripe:Hide()

        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.05)

        -- Clean 2px class bar for active-set membership (NO muddy olive full-row wash)
        row.setBar = row:CreateTexture(nil, "ARTWORK")
        row.setBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
        row.setBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 3)
        row.setBar:SetWidth(2)
        row.setBar:SetColorTexture(t.r, t.g, t.b, 1)
        row.setBar:Hide()

        row.check = AM.MakeFlatCheckBox(row, 15)
        row.check:SetPoint("LEFT", row, "LEFT", 7, 0)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row.check, "RIGHT", 6, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        -- Crisp neutral LoD pill badge (replaces illegible dark royal-blue "Only loadable on demand")
        local lodBadge = CreateFrame("Frame", nil, row, "BackdropTemplate")
        lodBadge:SetSize(36, 16)
        lodBadge:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        AM.ApplyBackdrop(lodBadge, { 0.14, 0.18, 0.25, 0.90 }, 1, 1, 1, 0.12)
        local lodFS = lodBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lodFS:SetPoint("CENTER", lodBadge, "CENTER", 0, 0)
        lodFS:SetText("LoD")
        lodFS:SetTextColor(0.78, 0.84, 0.92, 1)
        AM.Reface(lodFS, 9.5, "")
        lodBadge.label = lodFS
        lodBadge:Hide()
        row.lodBadge = lodBadge

        -- M6: Subtle amber "Not in set" pill on enabled rows missing from the active set
        local notInSetBadge = CreateFrame("Frame", nil, row, "BackdropTemplate")
        notInSetBadge:SetSize(64, 16)
        notInSetBadge:SetPoint("RIGHT", row, "RIGHT", -120, 0)
        AM.ApplyBackdrop(notInSetBadge, { 0.24, 0.16, 0.05, 0.90 }, 1.0, 0.72, 0.20, 0.50)
        local nisFS = notInSetBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nisFS:SetPoint("CENTER", notInSetBadge, "CENTER", 0, 0)
        nisFS:SetText(L["Not in set"] or "Not in set")
        nisFS:SetTextColor(1.0, 0.80, 0.32, 1)
        AM.Reface(nisFS, 9.0, "")
        notInSetBadge.label = nisFS
        notInSetBadge:Hide()
        row.notInSetBadge = notInSetBadge

        row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.status:SetWidth(110)
        row.status:SetJustifyH("RIGHT")
        row.status:SetWordWrap(false)
        row.status:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        AM.Reface(row.status, 10.5, "")

        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.title:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        row.title:SetPoint("RIGHT", row.status, "LEFT", -8, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetWordWrap(false)
        AM.Reface(row.title, 12, "")

        row.check:SetScript("OnClick", function(self)
            ToggleRowAddon(row, self:GetChecked() and true or false)
        end)

        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then UI:ShowAddonMenu(self) end
        end)

        row:SetScript("OnEnter", function(self)
            if not self.addonName then return end
            local info = Mgr:GetAddOnInfo(self.addonName)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.addonName, 1, 1, 1)
            local author = Mgr:GetAddOnMetadata(self.addonName, "Author")
            if author and author ~= "" then
                GameTooltip:AddLine(author, 0.58, 0.64, 0.72)
            end
            local version = Mgr:GetAddOnMetadata(self.addonName, "Version")
            if version and version ~= "" then
                GameTooltip:AddLine(version, 0.45, 0.50, 0.58)
            end
            if info then
                if info.notes ~= "" then GameTooltip:AddLine(info.notes, 0.90, 0.93, 0.97, true) end
                if info.isMissing then
                    GameTooltip:AddLine(L["Not installed"], 0.94, 0.45, 0.45)
                end
                if info.isLoD then
                    GameTooltip:AddLine(L["Loads on demand"], 0.65, 0.75, 0.92)
                end
            end

            local deps = Mgr:GetAddOnDependencies(self.addonName)
            if #deps > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L["Required Dependencies:"], 0.75, 0.82, 0.90)
                for _, d in ipairs(deps) do
                    local installed = Mgr:IsAddonInstalled(d)
                    GameTooltip:AddLine("  " .. d .. (installed and "" or " |cffff5555(" .. L["missing"] .. ")|r"),
                        1, 1, 1)
                end
            end

            local opt = Mgr:GetAddOnOptionalDependencies(self.addonName)
            if #opt > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L["Optional Dependencies:"], 0.58, 0.64, 0.72)
                for _, d in ipairs(opt) do
                    local installed = Mgr:IsAddonInstalled(d)
                    GameTooltip:AddLine("  " .. d .. (installed and (" |cff94a3b8(" .. L["installed"] .. ")|r")
                        or (" |cff64748b(" .. L["not installed"] .. ")|r")), 1, 1, 1)
                end
            end

            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Right-click to change categories."], 0.48, 0.54, 0.62)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        rowPool[i] = row
        row:Hide()
    end

    -- P2 / E5: Non-interactive 32px bottom scroll-fade overlay strictly above addon row child frames
    local listBottomFadeFrame = CreateFrame("Frame", nil, listContainer)
    listBottomFadeFrame:SetHeight(32)
    listBottomFadeFrame:SetPoint("BOTTOMLEFT", listContainer, "BOTTOMLEFT", 1, 1)
    listBottomFadeFrame:SetPoint("BOTTOMRIGHT", listContainer, "BOTTOMRIGHT", -12, 1)
    if listBottomFadeFrame.EnableMouse then listBottomFadeFrame:EnableMouse(false) end
    if listBottomFadeFrame.SetFrameLevel then
        local listLvl = listContainer.GetFrameLevel and listContainer:GetFrameLevel()
        if type(listLvl) ~= "number" then listLvl = baseLvl + 2 end
        listBottomFadeFrame:SetFrameLevel(listLvl + 5)
    end
    local listBottomFade = listBottomFadeFrame:CreateTexture(nil, "OVERLAY", nil, 2)
    listBottomFade:SetHeight(32)
    listBottomFade:SetPoint("BOTTOMLEFT", listBottomFadeFrame, "BOTTOMLEFT", 0, 0)
    listBottomFade:SetPoint("BOTTOMRIGHT", listBottomFadeFrame, "BOTTOMRIGHT", 0, 0)
    AM.SetGradientSafe(listBottomFade, "VERTICAL",
        PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 0.94,
        PAL.BG_CARD[1], PAL.BG_CARD[2], PAL.BG_CARD[3], 0)
    listBottomFadeFrame:Hide()
    listBottomFade:Hide()
    f.listBottomFadeFrame = listBottomFadeFrame
    f.listBottomFade = listBottomFade

    ---------------------------------------------------------------------------
    -- Status line and Footer Bar (S0-CNC #101724 + E3 speculars + right class glow echo + version + Apply CTA)
    ---------------------------------------------------------------------------
    -- Parented to canvasBay (OVERLAY) so statusText & pendingText stay above canvasBay's BACKGROUND baySatinGrad
    local statusText = canvasBay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 52)
    statusText:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    AM.Reface(statusText, 10.5, "")
    f.statusText = statusText

    local pendingText = canvasBay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pendingText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 52)
    pendingText:Hide()
    AM.Reface(pendingText, 10.5, "")
    f.pendingText = pendingText

    local footerBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    footerBar:SetHeight(44)
    footerBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    footerBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    if footerBar.SetFrameLevel then footerBar:SetFrameLevel(baseLvl + 2) end
    AM.ApplyBackdrop(footerBar, PAL.BG_CHROME, 0, 0, 0, 0)
    AM.ApplyBrushedGrain(footerBar, 0.038, 1, 0.37)
    local footerGrooveDark = footerBar:CreateTexture(nil, "ARTWORK", nil, 1)
    footerGrooveDark:SetHeight(1)
    footerGrooveDark:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, 0)
    footerGrooveDark:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, 0)
    footerGrooveDark:SetColorTexture(0, 0, 0, 0.65)
    f.footerGrooveDark = footerGrooveDark
    local footerSpecular = footerBar:CreateTexture(nil, "ARTWORK", nil, 2)
    footerSpecular:SetHeight(1)
    footerSpecular:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, -1)
    footerSpecular:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, -1)
    footerSpecular:SetColorTexture(1, 1, 1, 0.07)
    AM.SetAdditiveSafe(footerSpecular)
    f.footerSpecular = footerSpecular
    local footerBottomShadow = footerBar:CreateTexture(nil, "ARTWORK", nil, 0)
    footerBottomShadow:SetHeight(10)
    footerBottomShadow:SetPoint("BOTTOMLEFT", footerBar, "BOTTOMLEFT", 0, 0)
    footerBottomShadow:SetPoint("BOTTOMRIGHT", footerBar, "BOTTOMRIGHT", 0, 0)
    AM.SetGradientSafe(footerBottomShadow, "VERTICAL", 0, 0, 0, 0.30, 0, 0, 0, 0)
    f.footerBottomShadow = footerBottomShadow
    local footerGlow = footerBar:CreateTexture(nil, "BACKGROUND", nil, 2)
    footerGlow:SetSize(320, 44)
    footerGlow:SetPoint("BOTTOMRIGHT", footerBar, "BOTTOMRIGHT", 0, 0)
    if footerGlow.SetTexture then footerGlow:SetTexture(AM.TEX.GLOW) end
    if footerGlow.SetTexCoord then footerGlow:SetTexCoord(0, 0.5, 0, 1) end
    AM.SetAdditiveSafe(footerGlow)
    AM.DisablePixelSnap(footerGlow)
    f.footerGlow = footerGlow
    local footerDiv = footerBar:CreateTexture(nil, "ARTWORK", nil, 1)
    footerDiv:SetHeight(1)
    footerDiv:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, -1)
    footerDiv:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, -1)
    footerDiv:SetColorTexture(1, 1, 1, 0.08)
    f.footerBar = footerBar

    local vStr = tostring(ns.version or "v12.1.32")
    if vStr ~= "" and not vStr:match("^[vV]") then vStr = "v" .. vStr end
    local verCol = PAL.TEXT_VERSION or { 0.58, 0.65, 0.76, 1.00 }
    local versionFS = footerBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    versionFS:SetPoint("CENTER", footerBar, "CENTER", 0, 0)
    versionFS:SetText(vStr)
    versionFS:SetTextColor(verCol[1], verCol[2], verCol[3], 1)
    AM.Reface(versionFS, 11, "")
    f.versionFS = versionFS

    local function BulkToggle(enable)
        if GuardCombat() then return end
        local names = {}
        for _, data in ipairs(filteredAddons) do
            local blocked = enable and Mgr:IsAddonHardLocked(data.name)
                or (not enable and Mgr:IsAddonLocked(data.name))
            if not blocked and data.enabled ~= enable then
                names[#names + 1] = data.name
            end
        end
        if #names == 0 then
            Say(L["Nothing to change in the current view."])
            return
        end
        local dialog = StaticPopup_Show("NEMADDON_CONFIRM_BULK",
            tostring(#names),
            activeProfileName or L["no set selected"])
        if dialog then dialog.data = { enable = enable, names = names } end
    end

    local btnEnableAll = AM.CreateFlatButton(footerBar, 88, 26, L["Enable All"], 11, "", "default")
    btnEnableAll:SetPoint("LEFT", footerBar, "LEFT", 14, 0)
    AM.FitButton(btnEnableAll, 88)
    btnEnableAll:SetScript("OnClick", function() BulkToggle(true) end)
    AM.AddTip(btnEnableAll, L["Enable All"],
        L["Switches on every addon shown in the list right now, and adds them to this set. Narrow the list with a category or the search box first. Asks before it changes anything."])

    local btnDisableAll = AM.CreateFlatButton(footerBar, 88, 26, L["Disable All"], 11, "", "default")
    btnDisableAll:SetPoint("LEFT", btnEnableAll, "RIGHT", 8, 0)
    AM.FitButton(btnDisableAll, 88)
    btnDisableAll:SetScript("OnClick", function() BulkToggle(false) end)
    AM.AddTip(btnDisableAll, L["Disable All"],
        L["Switches off every addon shown in the list right now, and removes them from this set. Locked addons are left alone. Asks before it changes anything."])

    -- E4 / R4-7: Primary Apply CTA (switches to Reload when changes are pending)
    local btnSave = AM.CreateFlatButton(footerBar, 112, 26, L["Apply"] or "Apply", 11.5, "", "primary")
    btnSave:SetPoint("RIGHT", footerBar, "RIGHT", -14, 0)
    AM.FitButton(btnSave, 112)
    AM.AddTip(btnSave, L["Apply"] or "Apply",
        L["Closes the window. If you switched addons on or off, this reloads the interface so the change takes effect."])
    btnSave:SetScript("OnClick", function()
        if Mgr:GetCategoryCount("*changing") > 0 then
            if GuardCombat() then return end
            UI.reopenParent = false
            UI._sessionProfilesSnapshot = nil
            Mgr:SaveAddOns()
            ReloadUI()
        else
            UI._sessionProfilesSnapshot = nil
            UI:Toggle()
        end
    end)
    f.btnSave = btnSave

    local btnClose = AM.CreateFlatButton(footerBar, 84, 26, L["Cancel"], 11.5, "", "default")
    btnClose:SetPoint("RIGHT", btnSave, "LEFT", -8, 0)
    AM.FitButton(btnClose, 84)
    AM.AddTip(btnClose, L["Cancel"],
        L["Discards every addon you have switched on or off since logging in, then closes."])
    btnClose:SetScript("OnClick", function()
        if GuardCombat() then return end
        Mgr:ResetAddOns()
        if UI._sessionProfilesSnapshot then
            Mgr:RestoreProfilesSnapshot(UI._sessionProfilesSnapshot)
            UI._sessionProfilesSnapshot = nil
        end
        UI:Toggle()
    end)
    f.btnClose = btnClose

    f:SetScript("OnShow", function()
        UI:SetCPUTicker(true)
        if f.outOfDateCheck and Mgr.IsOutOfDateLoadingEnabled then
            f.outOfDateCheck:SetChecked(Mgr:IsOutOfDateLoadingEnabled())
        end
    end)
    f:SetScript("OnHide", function()
        AM.CloseAllMenus()
        UI:SetCPUTicker(false)
        if not f:IsShown() then
            UI:RestoreParent()
        end
    end)

    self.frame = f
    f.RefreshTheme = function() UI:RefreshTheme() end
    self:RefreshTheme()
    self:ApplyLayout()
    f:Hide()
    return f
end

--- Where the first row starts inside the list box. Not a constant: the CPU summary bar
--- sits above the rows when profiling is on and takes its height back when it is off.
function UI:ListTopInset()
    local f = self.frame
    if f and f.cpuBar and f.cpuBar:IsShown() then
        return LAYOUT.LIST_INSET + LAYOUT.CPU_BAR_HEIGHT
    end
    return LAYOUT.LIST_INSET
end

--- Re-pins the rows and the scroll bar to the current top inset.
function UI:AnchorRows()
    local f = self.frame
    if not f then return end
    local top = self:ListTopInset()

    for i = 1, LAYOUT.MAX_ROWS do
        local row = rowPool[i]
        if not row then break end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.listContainer, "TOPLEFT", 6, -((i - 1) * LAYOUT.ROW_HEIGHT + top))
        row:SetPoint("TOPRIGHT", f.listContainer, "TOPRIGHT", -14, -((i - 1) * LAYOUT.ROW_HEIGHT + top))
    end

    f.scrollBar:ClearAllPoints()
    f.scrollBar:SetPoint("TOPRIGHT", f.listContainer, "TOPRIGHT", -4, -top)
    f.scrollBar:SetPoint("BOTTOMRIGHT", f.listContainer, "BOTTOMRIGHT", -4, LAYOUT.LIST_INSET)
end

--- Shows or hides the sidebar and re-anchors the addon list to match.
function UI:MeasureRows()
    local f = self.frame
    if not f then return end

    local catHeight = f.sidebar:GetHeight() or 0
    local catBand = catHeight - LAYOUT.CAT_TOP_INSET - LAYOUT.CAT_BOTTOM_INSET
    self.catVisibleRows = math_max(1, math_min(LAYOUT.MAX_CAT_ROWS,
        math_floor(catBand / LAYOUT.CAT_ROW_HEIGHT)))

    local listHeight = f.listContainer:GetHeight() or 0
    local listBand = listHeight - self:ListTopInset() - LAYOUT.LIST_INSET
    self.visibleRows = math_max(1, math_min(LAYOUT.MAX_ROWS,
        math_floor(listBand / LAYOUT.ROW_HEIGHT)))
end

function UI:ApplyLayout()
    local f = self.frame
    if not f then return end
    local visible = Mgr.EnsureSV().managerOptions.sidebarVisible

    f.sidebar:SetShown(visible)
    -- M3: highlight Categories toggle button (active light pipe + active border) while sidebar is open
    if f.btnSidebar and f.btnSidebar.SetActive then
        f.btnSidebar:SetActive(visible and true or false)
    end
    f.listContainer:ClearAllPoints()
    f.listContainer:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -114)
    f.listContainer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 76)
    if visible then
        f.listContainer:SetPoint("RIGHT", f.sidebar, "LEFT", -8, 0)
    else
        f.listContainer:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    end

    self:AnchorRows()
    self:MeasureRows()
end

-------------------------------------------------------------------------------
-- 5. Context menus
-------------------------------------------------------------------------------

function UI:ShowCategoryMenu(row)
    local key = row.catKey
    local entries = { { text = string.upper(row.label:GetText() or key), isTitle = true } }

    if row.catType == "user" then
        tinsert(entries, { text = L["Rename"], func = function()
            local dialog = StaticPopup_Show("NEMADDON_RENAME_CATEGORY", key)
            if dialog then dialog.data = key end
        end })
        tinsert(entries, { text = L["Delete"], func = function()
            local dialog = StaticPopup_Show("NEMADDON_CONFIRM_DELETE_CATEGORY", key)
            if dialog then dialog.data = key end
        end })
        tinsert(entries, { isSeparator = true })
    end

    tinsert(entries, { text = L["Enable all in category"], func = function()
        if GuardCombat() then return end
        Mgr:SetCategoryEnabled(key, true, activeProfileName)
        UI:Refresh()
    end })
    tinsert(entries, { text = L["Disable all in category"], func = function()
        if GuardCombat() then return end
        Mgr:SetCategoryEnabled(key, false, activeProfileName)
        UI:Refresh()
    end })

    ShowMenu(row, entries, 1)
end

--- The two display toggles that used to crowd the sidebar footer. They change what the
--- list contains, not what any one addon does, which is why they belong behind Options
--- rather than in the category column.
function UI:ShowOptionsMenu(anchor)
    local opts = Mgr.EnsureSV().managerOptions
    local entries = {
        { text = string.upper(L["Options"] or "Options"), isTitle = true },
        {
            text = L["Blizzard addons"],
            checked = opts.showSecureAddons and true or false,
            func = function()
                opts.showSecureAddons = not opts.showSecureAddons
                UI:Refresh()
            end,
        },
        {
            text = L["Escape menu AddOns button"],
            checked = opts.hookGameMenu and true or false,
            func = function()
                opts.hookGameMenu = not opts.hookGameMenu
                if not opts.hookGameMenu and UI.RestoreGameMenuButtons then
                    UI:RestoreGameMenuButtons()
                end
            end,
        },
        {
            text = L["Addon CPU usage"],
            checked = GetCVar("scriptProfile") == "1",
            disabled = not CPUProbe(),
            func = function()
                local on = GetCVar("scriptProfile") ~= "1"
                SetCVar("scriptProfile", on and "1" or "0")
                DiagLog("addon_mgr", "cpu: scriptProfile set to %s, reads back %s",
                    on and "1" or "0", tostring(GetCVar("scriptProfile")))
                Say(on and L["Addon CPU usage is on. Reload to start measuring."]
                    or L["Addon CPU usage is off after the next reload."])
                UI:Refresh()
            end,
        },
        {
            text = L["Addon-declared"],
            checked = opts.showTocCategory and true or false,
            func = function()
                local on = not opts.showTocCategory
                opts.showTocCategory, opts.showTocXCategory = on, on
                Mgr:ClearTocCategoryCache()
                UI:Refresh()
            end,
        },
    }
    ShowMenu(anchor, entries, 1)
end

function UI:ShowAddonMenu(row)
    local addon = row.addonName
    local entries = { { text = string.upper(addon), isTitle = true } }

    tinsert(entries, {
        text = L["Locked"],
        checked = Mgr:IsAddonLocked(addon),
        disabled = Mgr:IsAddonHardLocked(addon),
        func = function()
            Mgr:SetAddonLocked(addon, not Mgr:IsAddonLocked(addon))
            UI:Refresh()
        end,
    })

    -- M6: Right-click "Sets" submenu for one-click multi-set assignment
    local setsList = Mgr:GetProfileList()
    if #setsList > 0 and not Mgr:IsAddonHardLocked(addon) then
        tinsert(entries, {
            text = L["Sets"] or "Sets",
            submenuFunc = function()
                local sub = {}
                for _, setName in ipairs(Mgr:GetProfileList()) do
                    local sn = setName
                    local prof = Mgr:GetProfile(sn)
                    local inSet = prof and prof.addons and prof.addons[addon] and true or false
                    tinsert(sub, {
                        text = sn,
                        checked = inSet,
                        func = function()
                            Mgr:SetAddonInProfile(sn, addon, not inSet)
                            UI:Refresh()
                        end,
                    })
                end
                tinsert(sub, { isSeparator = true })
                tinsert(sub, {
                    text = L["Add to all swap sets"] or "Add to all swap sets",
                    func = function()
                        for _, sn in ipairs(Mgr:GetProfileList()) do
                            Mgr:SetAddonInProfile(sn, addon, true)
                        end
                        UI:Refresh()
                    end,
                })
                return sub
            end,
        })
    end

    tinsert(entries, { isSeparator = true })

    local user = Mgr:GetUserCategories()
    local names = {}
    for name in pairs(user) do tinsert(names, name) end
    tsort(names)

    if #names == 0 then
        tinsert(entries, { text = L["No categories yet"], disabled = true })
    else
        for _, name in ipairs(names) do
            local catName = name
            local inCat = user[catName].addons and user[catName].addons[addon]
            tinsert(entries, {
                text = catName,
                checked = inCat and true or false,
                func = function()
                    Mgr:SetAddonCategory(addon, catName, not inCat)
                    UI:Refresh()
                end,
            })
        end
    end

    ShowMenu(row, entries, 1)
end

-------------------------------------------------------------------------------
-- 6. List building
-------------------------------------------------------------------------------

function UI:PaintFilterSegments()
    local f = self.frame
    if not (f and f.filterSegs) then return end
    local PAL = GetPalette()
    local t = ComputeTiers()
    local sv = Mgr.EnsureSV()
    local selected = sv.managerOptions.selected or {}
    for fk in pairs(HIDDEN_FIXED_KEYS) do
        if selected[fk] then selected[fk] = nil end
    end

    local activeSmart = nil
    for fk in pairs(SMART_FILTER_KEYS) do
        if selected[fk] then activeSmart = fk; break end
    end

    for _, seg in ipairs(f.filterSegs) do
        local isActive = (seg.key == activeSmart)
        if isActive then
            -- M2: neutral raised machined slate + 2px solid class core + ADD glow (zero khaki!)
            seg.bg:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2], PAL.BG_RAISED[3], 0.98)
            if seg.glow then
                if seg.glow.SetVertexColor then
                    seg.glow:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.20 * t.k, 0.12, 0.30))
                end
                seg.glow:Show()
            end
            seg.indicator:SetColorTexture(t.lr, t.lg, t.lb, 1)
            seg.indicator:Show()
            seg.label:SetTextColor(1, 1, 1, 1)
        else
            seg.bg:SetColorTexture(0, 0, 0, 0)
            if seg.glow then seg.glow:Hide() end
            seg.indicator:Hide()
            seg.label:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
        end
    end
    self.activeSmartFilter = activeSmart
    if f.notInSetFilterBtn and f.notInSetFilterBtn.SetActive then
        f.notInSetFilterBtn:SetActive(self.filterNotInSet and true or false)
    end
end

function UI:RefreshCategories()
    local f = self.frame
    if not f then return end

    -- Smart view filters (*enabled/*disabled/*locked) live cleanly in the segmented bar;
    -- *active is retired from the UI (overlaps Enabled) while kept in NemAddonManager for compat.
    -- Sidebar holds Categories (user + TOC + remaining special views like Uncategorized / Changing).
    local raw = Mgr:GetCategoryList()
    categoryRows = {}
    for _, cat in ipairs(raw) do
        if not SMART_FILTER_KEYS[cat.key] and not HIDDEN_FIXED_KEYS[cat.key] then
            categoryRows[#categoryRows + 1] = cat
        end
    end

    self:PaintFilterSegments()

    local maxScroll = math_max(0, #categoryRows - (self.catVisibleRows or 1))
    f.catScroll:SetMinMaxValues(0, maxScroll)
    f.catScroll:SetShown(maxScroll > 0)
    if f.catScroll:GetValue() > maxScroll then f.catScroll:SetValue(maxScroll) end
    self:UpdateCategoryRows(math_floor(f.catScroll:GetValue()))
end

function UI:UpdateCategoryRows(offset)
    local visible = self.catVisibleRows or 1
    for i = 1, LAYOUT.MAX_CAT_ROWS do
        local row = catRowPool[i]
        if not row then break end
        local data = i <= visible and categoryRows[i + offset] or nil
        if data then
            row.catKey = data.key
            row.catType = data.type
            local rawLabel = data.type == "fixed" and L[data.label] or data.label
            row.label:SetText(rawLabel)
            -- R4-7: Lift "Uncategorized Addons" and fixed categories to match sibling category brightness
            row.label:SetTextColor(0.92, 0.94, 0.98, 1)
            local isSel = Mgr:IsCategorySelected(data.key)
            row.check:SetChecked(isSel)
            row.sel:SetShown(isSel)
            if row.selBar then row.selBar:SetShown(isSel) end
            row:Show()
        else
            row.catKey = nil
            row:Hide()
        end
    end
end

local function MatchesSearch(info)
    if currentSearchText == "" then return true end
    local needle = string_lower(currentSearchText)
    -- The three scope checkboxes are gone; searching all three fields is what people meant
    -- by ticking all three anyway, and the author is now a permanent column.
    if string_find(string_lower(info.name), needle, 1, true) then return true end
    if string_find(string_lower(info.plainTitle), needle, 1, true) then return true end
    local author = Mgr:GetAddOnMetadata(info.name, "Author")
    if author and string_find(string_lower(author), needle, 1, true) then return true end
    return false
end

function UI:RefreshList()
    local f = self.frame
    if not f then return end

    local inSelection = Mgr:GetSelectionFilter()
    local profile = activeProfileName and Mgr:GetProfile(activeProfileName) or nil
    local profileAddons = (profile and profile.addons) or {}

    wipe(filteredAddons)

    for i = 1, Mgr:GetNumAddOns() do
        local name = Mgr:GetAddOnName(i)
        local info = name and Mgr:IsAddonVisible(name) and Mgr:GetAddOnInfo(name)
        if info and inSelection(name) and MatchesSearch(info) then
            local enabled = Mgr:IsAddOnEnabled(name)
            local hardLocked = Mgr:IsAddonHardLocked(name)
            local inProf = profileAddons[name] and true or false
            if (not self.filterNotInSet) or (enabled and not inProf and not hardLocked) then
                tinsert(filteredAddons, {
                    name = name,
                    title = info.plainTitle,
                    displayTitle = info.title,
                    icon = Mgr:GetAddOnMetadata(name, "IconTexture"),
                    iconAtlas = Mgr:GetAddOnMetadata(name, "IconAtlas"),
                    version = Mgr:GetAddOnMetadata(name, "Version"),
                    isLoD = info.isLoD,
                    isLoaded = info.isLoaded,
                    enabled = enabled,
                    locked = Mgr:IsAddonLocked(name),
                    hardLocked = hardLocked,
                    inProfile = inProf,
                })
            end
        end
    end

    tsort(filteredAddons, function(a, b) return a.name < b.name end)

    f.emptyText:SetShown(#filteredAddons == 0)

    local maxScroll = math_max(0, #filteredAddons - (self.visibleRows or 1))
    f.scrollBar:SetMinMaxValues(0, maxScroll)
    f.scrollBar:SetShown(maxScroll > 0)
    if f.scrollBar:GetValue() > maxScroll then f.scrollBar:SetValue(maxScroll) end

    -- O1: Keep laser-etched addons watermark always on behind 100% opaque S2 cards across all filter tabs
    if f.watermarkShadowTex then f.watermarkShadowTex:SetShown(true) end
    if f.watermarkRimTex then f.watermarkRimTex:SetShown(true) end

    self:UpdateRowContent(math_floor(f.scrollBar:GetValue()))
end

function UI:UpdateRowContent(offset)
    local visible = self.visibleRows or 1
    CPURefreshTotal()

    for i = 1, LAYOUT.MAX_ROWS do
        local row = rowPool[i]
        if not row then break end
        local index = i + offset
        local data = i <= visible and filteredAddons[index] or nil
        if data then
            row.addonName = data.name
            row.stripe:SetShown((index % 2) == 0)
            local isLocked = (data.hardLocked or data.locked) and true or false
            row.check.isLocked = isLocked
            row.check:SetChecked(data.enabled)
            row.check:SetEnabled(not isLocked)

            -- M3 / R4-7: strip third-party color escapes; dim disabled rows consistently across All & Disabled tabs
            local cleanTitle = StripColorCodes(data.title or data.displayTitle or data.name)
            if cleanTitle == "" then cleanTitle = data.name or "" end
            row.title:SetText(cleanTitle)
            if data.enabled then
                row.title:SetTextColor(1, 1, 1, 1)
                if row.title.SetAlpha then row.title:SetAlpha(1) end
            else
                row.title:SetTextColor(0.54, 0.60, 0.69, 1)
                if row.title.SetAlpha then row.title:SetAlpha(0.78) end
            end
            row.setBar:SetShown(data.inProfile and true or false)
            if row.notInSetBadge then
                local showNotInSet = data.enabled and (not data.inProfile) and (not data.hardLocked)
                    and activeProfileName ~= nil
                row.notInSetBadge:SetShown(showNotInSet)
            end

            local statusStr = ""
            row.cpuOwned = false
            local showLoD = false
            if not data.enabled then
                statusStr = "|cff64748b" .. L["Disabled"] .. "|r"
            elseif data.isLoD and not data.isLoaded then
                showLoD = true
            else
                statusStr = CPUText(data.name) or ""
                row.cpuOwned = true
            end
            if row.lodBadge then row.lodBadge:SetShown(showLoD) end
            row.status:SetText(statusStr)

            if data.iconAtlas and data.iconAtlas ~= "" then
                row.icon:SetAtlas(data.iconAtlas)
            else
                row.icon:SetTexture(data.icon and data.icon ~= "" and data.icon
                    or "Interface\\Icons\\INV_Misc_QuestionMark")
            end
            row.icon:SetDesaturated(not data.enabled)
            if row.icon.SetAlpha then row.icon:SetAlpha(data.enabled and 1 or 0.50) end
            row:Show()
        else
            row.addonName = nil
            row.cpuOwned = false
            if row.lodBadge then row.lodBadge:Hide() end
            if row.notInSetBadge then row.notInSetBadge:Hide() end
            row:Hide()
        end
    end
    local f = self.frame
    if f and (f.listBottomFade or f.listBottomFadeFrame) then
        local maxScroll = math_max(0, #filteredAddons - visible)
        local showFade = (maxScroll > 0 and offset < maxScroll)
        if f.listBottomFadeFrame then f.listBottomFadeFrame:SetShown(showFade) end
        if f.listBottomFade then f.listBottomFade:SetShown(showFade) end
    end
end

--- Matches the summary bar to the profiler and repaints its three figures. Returns true
--- when the bar appeared or vanished, which changes how many rows fit.
function UI:UpdateCPUBar()
    local f = self.frame
    if not (f and f.cpuBar) then return false end

    local show = CPUEnabled() and CPU.bar ~= nil
    local changed = (f.cpuBar:IsShown() and true or false) ~= show
    f.cpuBar:SetShown(show)
    if changed then self:AnchorRows() end
    if not show then return changed end

    for i, field in ipairs(CPU_BAR_FIELDS) do
        local cell = f.cpuBar.cells[i]
        local pct = CPUOverall(CPU.bar[field.key])
        if pct then
            cell.value:SetText(string_format("|c%s%.2f%%|r", CPUColour(pct, field.key == "peak"), pct))
        else
            cell.value:SetText("|cff64748b--|r")
        end
    end
    return changed
end

--- Repaints only the CPU cells. Cheap enough to run on a timer because it touches at
--- most one FontString per visible row and never rebuilds the list.
function UI:RefreshCPU()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    CPURefreshTotal(true)
    if self:UpdateCPUBar() then
        -- The bar came or went, so the row count changed. A full pass is the only honest
        -- answer; it happens at most once per reload, when the CVar is picked up.
        self:Refresh()
        return
    end
    for i = 1, LAYOUT.MAX_ROWS do
        local row = rowPool[i]
        if not row then break end
        if row.cpuOwned and row.addonName and row:IsShown() then
            row.status:SetText(CPUText(row.addonName) or "")
        end
    end
end

--- Starts and stops the CPU repaint with the window.
---
--- This is the one OnUpdate in the addon and it is deliberate. It discovers no gameplay
--- state -- the client's own profiler has already computed every number it shows -- it
--- only presents them, and it disarms itself the moment the window is hidden.
-- lint:allow: presentation-only repaint of numbers the client profiler already computed;
-- self-disarming, and armed only while the manager window is on screen.
function UI:SetCPUTicker(on)
    local f = self.frame
    if not f then return end
    if on and CPUEnabled() then
        f.cpuElapsed = 0
        f:SetScript("OnUpdate", function(self, elapsed)
            self.cpuElapsed = (self.cpuElapsed or 0) + elapsed
            if self.cpuElapsed < CPU_INTERVAL then return end
            self.cpuElapsed = 0
            UI:RefreshCPU()
        end)
    else
        f:SetScript("OnUpdate", nil)
    end
end

function UI:RefreshTheme()
    local f = self.frame
    if not f then return end
    local t = ComputeTiers()
    local Y = t.Y or ClassLuminance(t.r, t.g, t.b)
    local bayGlowA      = t.bayGlowA or Clamp(0.036 / Y, 0.068, 0.145)
    local watermarkRimA = t.watermarkRimA or Clamp(0.062 / Y, 0.09, 0.24)
    local headerHexA    = t.headerHexV37A or Clamp(0.065 / Y, 0.11, 0.28)
    local footerGlowA   = t.footerGlowA or Clamp(0.038 / Y, 0.055, 0.12)
    local cardBleedA    = t.cardBleedA or Clamp(0.045 / Y, 0.065, 0.13)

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
    if f.catHeadTick then
        f.catHeadTick:SetColorTexture(t.lr, t.lg, t.lb, 1)
    end
    if f.catHeadFS then
        f.catHeadFS:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
    end
    if f.catHeadBleed then
        SetGradientSafe(f.catHeadBleed, "HORIZONTAL", t.r, t.g, t.b, cardBleedA, t.r, t.g, t.b, 0)
        SetAdditiveSafe(f.catHeadBleed)
    end
    if f.btnSave and f.btnSave.Repaint then f.btnSave:Repaint() end
    if f.outOfDateCheck and f.outOfDateCheck.Repaint then f.outOfDateCheck:Repaint() end
end

function UI:Refresh()
    local f = self.frame
    if not f then return end

    self:RefreshTheme()
    if f.outOfDateCheck and Mgr.IsOutOfDateLoadingEnabled then
        f.outOfDateCheck:SetChecked(Mgr:IsOutOfDateLoadingEnabled())
    end
    self:UpdateCPUBar()
    self:MeasureRows()

    local list = Mgr:GetProfileList()
    if not activeProfileName or not Mgr:GetProfile(activeProfileName) then
        -- Open on the set this character is actually running. Seeding from list[1] alone
        -- meant the window opened on the alphabetically first set, so a character in PvP
        -- saw NemPvE named in the dropdown and NemPvE's membership marks on the rows.
        local assigned = _G.NemUISwap and _G.NemUISwap.GetProfileForMode
            and _G.NemUISwap:GetProfileForMode()
        if assigned and Mgr:GetProfile(assigned) then
            activeProfileName = assigned
        else
            activeProfileName = list[1]
        end
    end
    f.profBtn.label:SetText(activeProfileName or L["Select Addon Set"] or "Select Addon Set")

    self:RefreshCategories()
    self:RefreshList()

    local total = 0
    for i = 1, Mgr:GetNumAddOns() do
        local name = Mgr:GetAddOnName(i)
        if name and Mgr:IsAddonVisible(name) then total = total + 1 end
    end
    -- R3-3: Reconcile Locked footer count with actual Locked tab row count (includes hard-locked NemUISwap)
    local locked = Mgr:GetLockedCount()
    local effectiveCount, picked = 0, 0
    if activeProfileName then
        local profile = Mgr:GetProfile(activeProfileName)
        picked = profile and Mgr:CountTable(profile.addons) or 0
        local effective = Mgr:ResolveEffectiveAddons(activeProfileName)
        effectiveCount = effective and Mgr:CountTable(effective) or 0
    end

    f.statusText:SetText(string_format(
        (L["Installed: |cffffffff%d|r  ·  In set: |cffffffff%d|r (+%d deps/locks)  ·  Locked: |cffffffff%d|r"]
            or "Installed: |cffffffff%d|r  ·  In set: |cffffffff%d|r (+%d deps/locks)  ·  Locked: |cffffffff%d|r"),
        total, picked, math_max(0, effectiveCount - picked), locked))

    local pending = Mgr:GetCategoryCount("*changing")
    f.btnSave:SetText(pending > 0 and L["Reload"] or (L["Apply"] or "Apply"))
    FitButton(f.btnSave, 112)
    f.pendingText:SetShown(pending > 0)
    if pending > 0 then
        f.pendingText:SetText(string_format("|cffffaa00" .. L["%d changes pending"] .. "|r", pending))
    end
end

function UI:Open()
    if InCombatLockdown() then
        Say("|cffff5555" .. (L["Cannot modify addons or reload in combat."] or "Cannot modify addons or reload in combat.") .. "|r")
        return false
    end
    local f = self:CreateFrame()
    self._sessionProfilesSnapshot = Mgr:SnapshotProfiles()
    -- R3-1: Temporarily hide parent /nemui panel while /nemaddons modal is open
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
    f:Raise()
    -- B2: Re-sync relative levels after Show/Raise (Toplevel can shift f's level) so canvasBay stays
    -- strictly above f (+1) and chrome, controls, listContainer, and sidebar stay strictly above canvasBay (+2).
    local baseLvl = (f.GetFrameLevel and f:GetFrameLevel()) or 200
    if type(baseLvl) ~= "number" then baseLvl = 200 end
    if f.canvasBay and f.canvasBay.SetFrameLevel then f.canvasBay:SetFrameLevel(baseLvl + 1) end
    if f.titleBar and f.titleBar.SetFrameLevel then f.titleBar:SetFrameLevel(baseLvl + 2) end
    if f.profBtn and f.profBtn.SetFrameLevel then f.profBtn:SetFrameLevel(baseLvl + 2) end
    if f.btnSidebar and f.btnSidebar.SetFrameLevel then f.btnSidebar:SetFrameLevel(baseLvl + 2) end
    if f.btnOptions and f.btnOptions.SetFrameLevel then f.btnOptions:SetFrameLevel(baseLvl + 2) end
    if f.searchBox and f.searchBox.SetFrameLevel then f.searchBox:SetFrameLevel(baseLvl + 2) end
    if f.filterBar and f.filterBar.SetFrameLevel then f.filterBar:SetFrameLevel(baseLvl + 2) end
    if f.outOfDateBtn and f.outOfDateBtn.SetFrameLevel then f.outOfDateBtn:SetFrameLevel(baseLvl + 2) end
    if f.listContainer and f.listContainer.SetFrameLevel then f.listContainer:SetFrameLevel(baseLvl + 2) end
    if f.sidebar and f.sidebar.SetFrameLevel then f.sidebar:SetFrameLevel(baseLvl + 2) end
    if f.footerBar and f.footerBar.SetFrameLevel then f.footerBar:SetFrameLevel(baseLvl + 2) end
    if f.listBottomFadeFrame and f.listBottomFadeFrame.SetFrameLevel then
        local listLvl = f.listContainer and f.listContainer.GetFrameLevel and f.listContainer:GetFrameLevel()
        if type(listLvl) ~= "number" then listLvl = baseLvl + 2 end
        f.listBottomFadeFrame:SetFrameLevel(listLvl + 5)
    end
    self:Refresh()
end

function UI:Toggle()
    local f = self:CreateFrame()
    if f:IsShown() then
        CloseAllMenus()
        f:Hide()
        self:RestoreParent()
    else
        self:Open()
    end
end

--- Escape -> AddOns opens this manager instead of Blizzard's list.
---
--- The Game Menu builds its buttons from a pool every time it opens, so the handler has
--- to be re-applied on each show rather than once at login. Blizzard's own AddonList
--- frame is left alone and still opens from anywhere else that calls it.
---
--- SimpleAddonManager claims the same button (its Core.lua:587), and with both addons
--- hooking, whichever OnShow handler runs last wins -- decided by load order, which
--- neither addon controls. Turning this off in the options menu hands the button back.
local menuOriginalClick = {}

--- The Game Menu labels its entries with GlobalStrings constants, and matching that text
--- is the only handle on the AddOns button. ADDONS is not in the FrameXML checkout the
--- luacheck allowlist derives from, so read it off _G: a missing constant then means we
--- claim no button at all, rather than guessing at the label and hijacking the wrong one.
local function IsAddonsButton(button)
    local label = _G.ADDONS
    return label ~= nil and button:GetText() == label
end

local function OnGameMenuAddonsClick(button, ...)
    -- The pool can hand this same button to a different entry later, so re-check what it
    -- says now instead of trusting that it is still the AddOns one.
    if IsAddonsButton(button) and Mgr.EnsureSV().managerOptions.hookGameMenu then
        if InCombatLockdown() then
            Say("|cffff5555" .. (L["Cannot modify addons or reload in combat."] or "Cannot modify addons or reload in combat.") .. "|r")
            return
        end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
        HideUIPanel(GameMenuFrame)
        UI:Open()
        return
    end
    local original = menuOriginalClick[button]
    if original then return original(button, ...) end
end

-- G3 / F2: Cleanly restore Blizzard's original GameMenuFrame button OnClick scripts when unhooked,
-- only when our wrapper is still the active handler (never clobbering a third-party handler).
function UI:RestoreGameMenuButtons()
    if InCombatLockdown() then return false end
    for button, original in pairs(menuOriginalClick) do
        if type(button) == "table"
            and type(button.GetScript) == "function"
            and type(button.SetScript) == "function"
            and button:GetScript("OnClick") == OnGameMenuAddonsClick then
            if original == false then
                button:SetScript("OnClick", nil)
            elseif type(original) == "function" then
                button:SetScript("OnClick", original)
            end
        end
        menuOriginalClick[button] = nil
    end
    return true
end

function UI:HookGameMenu()
    if self.gameMenuHooked or not GameMenuFrame then return end
    self.gameMenuHooked = true

    GameMenuFrame:HookScript("OnShow", function()
        if not Mgr.EnsureSV().managerOptions.hookGameMenu then
            UI:RestoreGameMenuButtons()
            return
        end
        if not GameMenuFrame.buttonPool then return end
        for button in GameMenuFrame.buttonPool:EnumerateActive() do
            if IsAddonsButton(button) then
                -- Assigning the same function every show is deliberate: wrapping the
                -- current handler instead would nest one wrapper per menu open.
                local currentClick = button:GetScript("OnClick")
                if currentClick ~= OnGameMenuAddonsClick then
                    menuOriginalClick[button] = currentClick or false
                    button:SetScript("OnClick", OnGameMenuAddonsClick)
                end
                break
            end
        end
    end)
end
