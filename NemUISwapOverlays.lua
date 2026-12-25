-- NemUISwapOverlays.lua
-- Toasts, minimap button, Addon Compartment, passive LDB launcher, and standalone modals
-- (Capture Confirmation, New Character Quick-Apply, and Resume Finish Install).
-- Loaded after NemUISwap.lua in both Retail and Forever TOCs.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local Chrome = ns.Chrome
local NUS = ns.NUS or _G.NemUISwap
local Core = ns._SwapCore

local pairs, ipairs, type, tostring, tonumber, pcall, rawget =
      pairs, ipairs, type, tostring, tonumber, pcall, rawget
local string_format = string.format
local math_max = math.max
local math_min = math.min

local InCombatLockdown = InCombatLockdown
local CreateFrame = CreateFrame

local MINIMAP_BORDER_OVERLAP = Core.MINIMAP_BORDER_OVERLAP
local ASPECT = Core.ASPECT
local LocaleUIFont = Chrome.LocaleUIFont
local IsHealerRole = Core.IsHealerRole
local HasEnabledHealerOverride = Core.HasEnabledHealerOverride
local CaptureEditMode = Core.CaptureEditMode
local CaptureCurrent = Core.CaptureCurrent
local DefaultAddonSetName = Core.DefaultAddonSetName
local BuildCaptureAddonSetWarning = Core.BuildCaptureAddonSetWarning
local EditModeLayoutsReady = Core.EditModeLayoutsReady
local SetEditModeReadyCallback = Core.SetEditModeReadyCallback

-- Post-reload Machined "Nem Hex" Mode-Signature Toast (pure C++ AnimationGroup, zero polling).
local swapToast
local TOAST_BASE_W = 296
local TOAST_BASE_H = 54
local TOAST_MODE_ACCENT = {
    pve = { 0.149, 0.820, 1.000 }, -- #26D1FF Nem Cyan
    pvp = { 1.000, 0.416, 0.000 }, -- #FF6A00 Nem Orange
}
local TOAST_MODE_SOUND = {
    pve = "IG_CHARACTER_INFO_TAB",
    pvp = "IG_MAINMENU_OPTION_CHECKBOX_ON",
}

local function PlayToastChime(mode)
    local kitKey = TOAST_MODE_SOUND[mode]
    if not kitKey then return false end
    local ui = ns.UI
    if ui and type(ui.PlayChromeSound) == "function" then
        return ui.PlayChromeSound(kitKey)
    end
    local playSound = rawget(_G, "PlaySound")
    local sk = rawget(_G, "SOUNDKIT")
    if type(playSound) == "function" and type(sk) == "table" and sk[kitKey] then
        local ok = pcall(playSound, sk[kitKey], "SFX")
        return ok and true or false
    end
    return false
end

local function FormatSwapSummary(summary)
    if type(summary) == "string" and summary ~= "" then
        return summary
    end
    if type(summary) ~= "table" then return "" end
    local applied = tonumber(summary.applied) or 0
    local skipped = tonumber(summary.skipped) or 0
    local layout = type(summary.layout) == "string" and summary.layout ~= "" and summary.layout or nil
    if applied > 0 and layout then
        return string_format(
            L["%d targets applied · %s"] or "%d targets applied · %s",
            applied, layout)
    elseif applied > 0 and skipped > 0 then
        return string_format(
            L["%d applied · %d skipped"] or "%d applied · %d skipped",
            applied, skipped)
    elseif applied > 0 then
        return string_format(
            L["%d targets applied"] or "%d targets applied",
            applied)
    elseif layout then
        return layout
    end
    return ""
end

local function EnsureSwapToast()
    if swapToast then return swapToast end
    if not CreateFrame then return nil end

    local f = CreateFrame("Frame", "NemUISwapToastFrame", UIParent, "BackdropTemplate")
    f:SetSize(TOAST_BASE_W, TOAST_BASE_H)
    f:SetPoint("TOP", UIParent, "TOP", 0, -90)
    f:SetFrameStrata("DIALOG")
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        -- Machined #101724 @ 0.96 dark slate
        f:SetBackdropColor(0.063, 0.090, 0.141, 0.96)
        f:SetBackdropBorderColor(1, 1, 1, 0.12)
    end

    -- 3px left mode-signature accent rail (#26D1FF PvE / #FF6A00 PvP)
    local leftRail = f:CreateTexture(nil, "OVERLAY")
    leftRail:SetWidth(3)
    leftRail:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    leftRail:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    leftRail:SetColorTexture(0.149, 0.820, 1.000, 1)
    f.leftRail = leftRail

    -- Subtle additive entrance bloom behind the icon/rail
    local bloom = f:CreateTexture(nil, "BACKGROUND")
    bloom:SetSize(84, 54)
    bloom:SetPoint("LEFT", f, "LEFT", 0, 0)
    bloom:SetTexture("Interface\\AddOns\\NemUISwap\\Media\\nem-glow", nil, nil, "TRILINEAR")
    if bloom.SetBlendMode then bloom:SetBlendMode("ADD") end
    if bloom.SetAlpha then bloom:SetAlpha(0.24) end
    f.bloom = bloom

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(28, 28)
    logo:SetPoint("LEFT", f, "LEFT", 14, 0)
    logo:SetTexture("Interface\\AddOns\\NemUISwap\\Media\\logo", nil, nil, "TRILINEAR")
    if logo.SetSnapToPixelGrid then logo:SetSnapToPixelGrid(false) end
    if logo.SetTexelSnappingBias then logo:SetTexelSnappingBias(0) end
    f.logo = logo

    local font = (NUS.GetLocaleUIFont and NUS.GetLocaleUIFont())
        or "Interface\\AddOns\\NemUISwap\\Fonts\\Prototype.ttf"

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 52, -7)
    title:SetText("Nem: UI Swap")
    title:SetTextColor(0.58, 0.65, 0.76)
    if font and title.SetFont then NUS.ApplyFont(title, font, 9.5, "") end
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    sub:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(true)
    if font and sub.SetFont then NUS.ApplyFont(sub, font, 12.5, "") end
    f.sub = sub

    local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
    summary:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    summary:SetJustifyH("LEFT")
    summary:SetWordWrap(true)
    summary:SetTextColor(0.76, 0.82, 0.90)
    if font and summary.SetFont then NUS.ApplyFont(summary, font, 10, "") end
    summary:Hide()
    f.summary = summary

    local verifyText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    verifyText:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -3)
    verifyText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    verifyText:SetJustifyH("LEFT")
    verifyText:SetWordWrap(true)
    if font and verifyText.SetFont then NUS.ApplyFont(verifyText, font, 10, "") end
    verifyText:Hide()
    f.verifyText = verifyText

    local ag = f:CreateAnimationGroup()
    local fadeIn = ag:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.22)
    if fadeIn.SetSmoothing then fadeIn:SetSmoothing("OUT") end
    fadeIn:SetOrder(1)

    local okTrans, slideIn = pcall(ag.CreateAnimation, ag, "Translation")
    if okTrans and slideIn and slideIn.SetOffset then
        slideIn:SetOffset(0, -10)
        slideIn:SetDuration(0.22)
        if slideIn.SetSmoothing then slideIn:SetSmoothing("OUT") end
        slideIn:SetOrder(1)
        f.slideAnim = slideIn
    end

    local hold = ag:CreateAnimation("Alpha")
    hold:SetFromAlpha(1)
    hold:SetToAlpha(1)
    hold:SetDuration(2.75)
    hold:SetOrder(2)

    local fadeOut = ag:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.45)
    if fadeOut.SetSmoothing then fadeOut:SetSmoothing("IN") end
    fadeOut:SetOrder(3)

    if bloom.CreateAnimationGroup then
        local bag = bloom:CreateAnimationGroup()
        local bIn = bag:CreateAnimation("Alpha")
        bIn:SetFromAlpha(0)
        bIn:SetToAlpha(0.32)
        bIn:SetDuration(0.22)
        if bIn.SetSmoothing then bIn:SetSmoothing("OUT") end
        bIn:SetOrder(1)
        local bOut = bag:CreateAnimation("Alpha")
        bOut:SetFromAlpha(0.32)
        bOut:SetToAlpha(0.14)
        bOut:SetDuration(0.60)
        bOut:SetOrder(2)
        f.bloomAnim = bag
    end

    ag:SetScript("OnFinished", function()
        f.swapMode = nil
        f.verifyState = nil
        f.verifyMessage = nil
        f.verifyColor = nil
        f.verifyText:SetText("")
        f.verifyText:Hide()
        f.summary:SetText("")
        f.summary:Hide()
        f:Hide()
    end)
    f.anim = ag
    f.fadeInAnim = fadeIn
    f.holdAnim = hold
    f:Hide()
    swapToast = f
    return f
end

local function LayoutToastHeight(f, hasSummary, hasVerify)
    local h = TOAST_BASE_H
    local w = hasVerify and 340 or TOAST_BASE_W
    if hasSummary and hasVerify then
        f.verifyText:ClearAllPoints()
        f.verifyText:SetPoint("TOPLEFT", f.summary, "BOTTOMLEFT", 0, -2)
        f.verifyText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
        h = 78
    elseif hasVerify then
        f.verifyText:ClearAllPoints()
        f.verifyText:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -3)
        f.verifyText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
        h = 68
    elseif hasSummary then
        local sumH = (f.summary.GetStringHeight and f.summary:GetStringHeight())
        if type(sumH) ~= "number" then sumH = 12 end
        h = math_max(TOAST_BASE_H, 42 + math.ceil(sumH))
    end
    f:SetSize(w, h)
    if f.bloom then f.bloom:SetHeight(h) end
end

function NUS:ShowSwapToast(mode, summary, opts)
    if mode ~= "pve" and mode ~= "pvp" then return end
    local f = EnsureSwapToast()
    if not f then return end

    local isPvP = (mode == "pvp")
    local accent = TOAST_MODE_ACCENT[mode] or TOAST_MODE_ACCENT.pve
    local r, g, b = accent[1], accent[2], accent[3]
    local keepVerify = f:IsShown() and (f.verifyText:IsShown() or (type(f.verifyMessage) == "string" and f.verifyMessage ~= ""))
    local summaryText = FormatSwapSummary(summary)
    local hasSummary = summaryText ~= ""

    if f.leftRail then
        f.leftRail:SetColorTexture(r, g, b, 1)
    end
    if f.bloom then
        f.bloom:SetVertexColor(r, g, b, 0.24)
    end

    if hasSummary then
        f.summary:SetText(summaryText)
        f.summary:Show()
    else
        f.summary:SetText("")
        f.summary:Hide()
    end

    if keepVerify then
        if not f.verifyText:IsShown() and type(f.verifyMessage) == "string" and f.verifyMessage ~= "" then
            f.verifyText:SetText(f.verifyMessage)
            if f.verifyColor then
                f.verifyText:SetTextColor(f.verifyColor[1], f.verifyColor[2], f.verifyColor[3])
            end
            f.verifyText:Show()
        end
        if f.SetBackdropBorderColor then
            if f.verifyState ~= "ok" and f.verifyColor then
                f:SetBackdropBorderColor(f.verifyColor[1], f.verifyColor[2], f.verifyColor[3], 0.85)
            else
                f:SetBackdropBorderColor(r, g, b, 0.35)
            end
        end
        f.holdAnim:SetDuration(3.25)
    else
        if f.SetBackdropBorderColor then
            f:SetBackdropBorderColor(r, g, b, 0.35)
        end
        f.verifyText:SetText("")
        f.verifyText:Hide()
        f.verifyState = nil
        f.verifyMessage = nil
        f.verifyColor = nil
        f.holdAnim:SetDuration(2.75)
    end

    LayoutToastHeight(f, hasSummary, keepVerify)

    local atlas = isPvP and "|A:countdown-swords:14:14|a " or "|A:Dungeon:16:16|a "
    local label = isPvP and (L["PvP Active"] or "PvP Active") or (L["PvE Active"] or "PvE Active")
    f.sub:SetText(atlas .. label)
    f.sub:SetTextColor(r, g, b)
    f.swapMode = mode

    if not (type(opts) == "table" and opts.silent == true) then
        PlayToastChime(mode)
    end

    if f.anim:IsPlaying() then f.anim:Stop() end
    if f.bloomAnim and f.bloomAnim.IsPlaying and f.bloomAnim:IsPlaying() then f.bloomAnim:Stop() end
    f:SetAlpha(1)
    f:Show()
    f.anim:Play()
    if f.bloomAnim and f.bloomAnim.Play then f.bloomAnim:Play() end
end

local VERIFY_TOAST_COLORS = {
    ok      = { 0.20, 0.92, 0.52 },
    partial = { 1.00, 0.72, 0.20 },
    failed  = { 1.00, 0.35, 0.35 },
}

function NUS:ShowVerifyToast(state, text)
    if type(text) ~= "string" or text == "" then return end
    local f = EnsureSwapToast()
    if not f then return end

    -- Rule #3: anything other than explicit "ok" or "failed" (including "partial"/"unknown") stays amber.
    local normState = "partial"
    if state == "ok" then
        normState = "ok"
    elseif state == "failed" then
        normState = "failed"
    end
    local col = VERIFY_TOAST_COLORS[normState]
    local r, g, b = col[1], col[2], col[3]

    if f:IsShown() and f.swapMode then
        local hasSummary = f.summary and f.summary:IsShown() and (f.summary:GetText() or "") ~= ""
        f.verifyText:SetText(text)
        f.verifyText:SetTextColor(r, g, b)
        f.verifyText:Show()
        LayoutToastHeight(f, hasSummary, true)
        if normState ~= "ok" and f.SetBackdropBorderColor then
            f:SetBackdropBorderColor(r, g, b, 0.90)
        end
    else
        f.swapMode = nil
        f.summary:SetText("")
        f.summary:Hide()
        f:SetSize(340, 56)
        if f.leftRail then f.leftRail:SetColorTexture(r, g, b, 1) end
        if f.SetBackdropBorderColor then
            f:SetBackdropBorderColor(r, g, b, 0.90)
        end
        f.sub:SetText(text)
        f.sub:SetTextColor(r, g, b)
        f.verifyText:SetText("")
        f.verifyText:Hide()
    end

    f.verifyState = normState
    f.verifyMessage = text
    f.verifyColor = { r, g, b }

    -- 0.22s fade-in + 3.25s hold + 0.45s fade-out native AnimationGroup toast.
    f.holdAnim:SetDuration(3.25)
    if f.anim:IsPlaying() then f.anim:Stop() end
    f:SetAlpha(1)
    f:Show()
    f.anim:Play()
end

function ns.ShowVerifyToast(state, text)
    NUS:ShowVerifyToast(state, text)
end

-- Minimap Button, Addon Compartment & Passive LibDataBroker
local minimap
local ldbObj
local MINIMAP_ICON_PVE     = [[Interface\AddOns\NemUISwap\Media\minimap-pve]]
local MINIMAP_ICON_PVP     = [[Interface\AddOns\NemUISwap\Media\minimap-pvp]]
local MINIMAP_ICON_NEUTRAL = [[Interface\AddOns\NemUISwap\Media\minimap-neutral]]
local MINIMAP_ATLAS        = [[Interface\AddOns\NemUISwap\Media\minimap-atlas]]

local MINIMAP_ATLAS_UV = {
    pve = {
        [128] = {   8/512, 136/512,   8/256, 136/256 },
        [64]  = {   8/512,  72/512, 144/256, 208/256 },
        [48]  = { 248/512, 296/512, 144/256, 192/256 },
        [32]  = {   8/512,  40/512, 216/256, 248/256 },
    },
    pvp = {
        [128] = { 152/512, 280/512,   8/256, 136/256 },
        [64]  = {  88/512, 152/512, 144/256, 208/256 },
        [48]  = { 312/512, 360/512, 144/256, 192/256 },
        [32]  = {  56/512,  88/512, 216/256, 248/256 },
    },
    neutral = {
        [128] = { 296/512, 424/512,   8/256, 136/256 },
        [64]  = { 168/512, 232/512, 144/256, 208/256 },
        [48]  = { 376/512, 424/512, 144/256, 192/256 },
        [32]  = { 104/512, 136/512, 216/256, 248/256 },
    },
}

local function ModeIcon(cur)
    if cur == "pve" then return MINIMAP_ICON_PVE end
    if cur == "pvp" then return MINIMAP_ICON_PVP end
    return MINIMAP_ICON_NEUTRAL
end

local function DisableSharpening(tex)
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
end

local function GetMinimapAtlasTier(icon)
    local getScreenSize = _G.GetPhysicalScreenSize
    local screenH
    if getScreenSize then
        local _, h = getScreenSize()
        screenH = h
    end
    local scale = icon and icon.GetEffectiveScale and icon:GetEffectiveScale()
    local w = icon and icon.GetWidth and icon:GetWidth()
    local pixel = (screenH and screenH > 0 and scale and scale > 0 and w and w > 0)
        and (w / ((768 / screenH) / scale)) or 48
    return (pixel > 64 and 128) or (pixel > 48 and 64) or (pixel > 32 and 48) or 32
end

local MINIMAP_SHAPES = {
    ["ROUND"]                 = { true,  true,  true,  true  },
    ["SQUARE"]                = { false, false, false, false },
    ["CORNER-TOPLEFT"]        = { false, false, false, true  },
    ["CORNER-TOPRIGHT"]       = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]    = { true,  false, false, false },
    ["SIDE-LEFT"]             = { false, true,  false, true  },
    ["SIDE-RIGHT"]            = { true,  false, true,  false },
    ["SIDE-TOP"]              = { false, false, true,  true  },
    ["SIDE-BOTTOM"]           = { true,  true,  false, false },
    ["TRICORNER-TOPLEFT"]     = { false, true,  true,  true  },
    ["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true  },
    ["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true  },
    ["TRICORNER-BOTTOMRIGHT"] = { true,  true,  true,  false },
}

local function MinimapUpdatePosition()
    if not (minimap and NUS.sv) then return end
    local angle = math.rad(NUS.sv.minimap.angle or 200)
    local x, y = math.cos(angle), math.sin(angle)
    local q = 1
    if x < 0 then q = q + 1 end
    if y > 0 then q = q + 2 end
    local shapeFn = _G.GetMinimapShape
    local shape = shapeFn and shapeFn() or "ROUND"
    local quad = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES["ROUND"]
    local w = (Minimap:GetWidth() or 140) / 2 + (minimap:GetWidth() or 32) / 2 - MINIMAP_BORDER_OVERLAP
    local h = (Minimap:GetHeight() or 140) / 2 + (minimap:GetHeight() or 32) / 2 - MINIMAP_BORDER_OVERLAP
    if quad[q] then
        x = x * w
        y = y * h
    else
        local diagW = math.sqrt(2 * w * w) - 10
        local diagH = math.sqrt(2 * h * h) - 10
        x = math.max(-w, math.min(x * diagW, w))
        y = math.max(-h, math.min(y * diagH, h))
    end
    minimap:ClearAllPoints()
    minimap:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function MinimapDragUpdate()
    local mx, my = Minimap:GetCenter()
    local scale  = Minimap:GetEffectiveScale()
    local px, py = GetCursorPosition()
    px, py = px / scale, py / scale
    NUS.sv.minimap.angle = math.deg(math.atan2(py - my, px - mx))
    MinimapUpdatePosition()
end

function NUS:UpdateMinimap()
    local cur = self.db and self.db.currentMode
    if minimap and minimap.icon then
        local modeKey = (cur == "pve" and "pve") or (cur == "pvp" and "pvp") or "neutral"
        local tier = GetMinimapAtlasTier(minimap.icon)
        local uv = MINIMAP_ATLAS_UV[modeKey][tier]
        minimap.icon:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
        minimap.icon:SetVertexColor(1, 1, 1, 1)
        if minimap.highlight then
            minimap.highlight:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
        end
    end
    if ldbObj then
        ldbObj.icon = ModeIcon(cur)
        ldbObj.iconR, ldbObj.iconG, ldbObj.iconB = 1, 1, 1
        ldbObj.text = cur and ("Nem: " .. cur:upper()) or "Nem: UI Swap"
    end
end

function NUS:SetMinimapHidden(hide)
    if not self.sv then return end
    local hidden = hide and true or false
    self.sv.minimap.hide = hidden
    ns.GetPrefs().showMinimap = not hidden
    if minimap then
        if hidden then minimap:Hide() else minimap:Show() end
    end
end

local function HasEnabledTarget()
    local targets = NUS:GetTargets()
    if type(targets) ~= "table" then return false end
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled then return true end
    end
    return false
end

local function HandleLauncherClick(button)
    if IsShiftKeyDown and IsShiftKeyDown() then
        if button == "RightButton" then
            local setupUI = ns.UISetup or ns.NemUISetupUI
            if setupUI and setupUI.Toggle then setupUI:Toggle() end
        else
            if ns.NemAddonManagerUI then ns.NemAddonManagerUI:Toggle() end
        end
    elseif button == "RightButton" then
        if ns.OpenOptions then ns.OpenOptions() end
    else
        if NUS.db and NUS.db.currentMode and HasEnabledTarget() then
            NUS:ToggleMode()
        elseif ns.OpenOptions then
            ns.OpenOptions()
        end
    end
end

local function PopulateLauncherTooltip(tooltip, _includeDrag)
    if not tooltip then return end
    local cr, cg, cb = 1, 0.82, 0
    if ns.GetClassTheme then
        cr, cg, cb = ns.GetClassTheme()
    end
    local cur = NUS.db and NUS.db.currentMode
    local nextMode = (cur == "pve") and "pvp" or (cur == "pvp" and "pve" or nil)
    local isHealer = IsHealerRole()
    if isHealer == nil then isHealer = NUS.db and NUS.db.lastRole == true end
    local healerActive = isHealer and HasEnabledHealerOverride(NUS:GetTargets())
    local addDouble = tooltip.AddDoubleLine
    if addDouble then
        if cur == "pve" then
            addDouble(tooltip, "Nem: UI Swap", "PvE", cr, cg, cb, 0.149, 0.820, 1.0)
            addDouble(tooltip, L["Left-Click"] or "Left-Click", L["Swap to PvP"] or "Swap to PvP", 1, 0.82, 0, 0.33, 0.92, 0.45)
            addDouble(tooltip, L["Right-Click"] or "Right-Click", L["Options"] or "Options", 1, 0.82, 0, 0.33, 0.92, 0.45)
        elseif cur == "pvp" then
            addDouble(tooltip, "Nem: UI Swap", "PvP", cr, cg, cb, 1.0, 0.416, 0.0)
            addDouble(tooltip, L["Left-Click"] or "Left-Click", L["Swap to PvE"] or "Swap to PvE", 1, 0.82, 0, 0.33, 0.92, 0.45)
            addDouble(tooltip, L["Right-Click"] or "Right-Click", L["Options"] or "Options", 1, 0.82, 0, 0.33, 0.92, 0.45)
        else
            addDouble(tooltip, "Nem: UI Swap", L["Not configured"] or "Not configured", cr, cg, cb, 1, 0.60, 0)
            addDouble(tooltip, L["Click"] or "Click", L["Open Options"] or "Open Options", 1, 0.82, 0, 0.33, 0.92, 0.45)
        end
        addDouble(tooltip, L["Shift+Left-Click"] or "Shift+Left-Click", L["Addon Manager"] or "Addon Manager", 0.72, 0.80, 0.90, 0.85, 0.90, 0.96)
        addDouble(tooltip, L["Shift+Right-Click"] or "Shift+Right-Click", L["UI Setup"] or "UI Setup", 0.72, 0.80, 0.90, 0.85, 0.90, 0.96)
        if healerActive then
            addDouble(tooltip, L["Healer Override"] or "Healer Override", L["Active"] or "Active", 0.35, 0.90, 0.60, 0.35, 0.90, 0.60)
        end
    else
        tooltip:AddLine("Nem: UI Swap", cr, cg, cb)
        if cur == "pve" then
            tooltip:AddLine(L["Swap to PvP"] or "Swap to PvP", 0.33, 0.92, 0.45)
            tooltip:AddLine(L["Options"] or "Options", 0.33, 0.92, 0.45)
        elseif cur == "pvp" then
            tooltip:AddLine(L["Swap to PvE"] or "Swap to PvE", 0.33, 0.92, 0.45)
            tooltip:AddLine(L["Options"] or "Options", 0.33, 0.92, 0.45)
        else
            tooltip:AddLine(L["Not configured"] or "Not configured", 1, 0.60, 0)
            tooltip:AddLine(L["Open Options"] or "Open Options", 0.33, 0.92, 0.45)
        end
        tooltip:AddLine((L["Shift+Left-Click"] or "Shift+Left-Click") .. ": " .. (L["Addon Manager"] or "Addon Manager"), 0.72, 0.80, 0.90)
        tooltip:AddLine((L["Shift+Right-Click"] or "Shift+Right-Click") .. ": " .. (L["UI Setup"] or "UI Setup"), 0.72, 0.80, 0.90)
        if healerActive then
            tooltip:AddLine((L["Healer Override"] or "Healer Override") .. ": " .. (L["Active"] or "Active"), 0.35, 0.90, 0.60)
        end
    end
    if nextMode and not InCombatLockdown() and NUS.PopulateSwapDeltaTooltip then
        NUS:PopulateSwapDeltaTooltip(tooltip, nextMode, true)
    end
end

local function RegisterPassiveLDB()
    if ldbObj then return end
    if type(LibStub) ~= "table" and type(LibStub) ~= "function" then return end
    local ok, LDB = pcall(LibStub, "LibDataBroker-1.1", true)
    if not ok or type(LDB) ~= "table" or type(LDB.NewDataObject) ~= "function" then return end
    ldbObj = LDB:NewDataObject("Nem: UI Swap", {
        type = "data source",
        text = "Nem: UI Swap",
        icon = ModeIcon(NUS.db and NUS.db.currentMode),
        iconR = 1,
        iconG = 1,
        iconB = 1,
        OnClick = function(_, button)
            HandleLauncherClick(button)
        end,
        OnTooltipShow = function(tooltip)
            PopulateLauncherTooltip(tooltip, false)
        end,
    })
end

_G.NemUISwap_OnAddonCompartmentClick = function(_, buttonName)
    HandleLauncherClick(buttonName)
end

_G.NemUISwap_OnAddonCompartmentEnter = function(_, menuButtonFrame)
    if not (GameTooltip and menuButtonFrame) then return end
    GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
    PopulateLauncherTooltip(GameTooltip, false)
    GameTooltip:Show()
end

_G.NemUISwap_OnAddonCompartmentLeave = function()
    if GameTooltip then GameTooltip:Hide() end
end

local function CreateMinimapButton()
    if minimap then return end
    minimap = CreateFrame("Button", "NemUISwapMinimapButton", Minimap)
    minimap:SetFrameStrata("MEDIUM")
    minimap:SetFrameLevel(8)
    minimap:SetSize(32, 32)
    minimap:SetMovable(true)
    minimap:RegisterForClicks("AnyUp")
    minimap:RegisterForDrag("LeftButton")

    local glow = minimap:CreateTexture(nil, "BACKGROUND")
    glow:SetSize(48, 48)
    glow:SetPoint("CENTER", 0, 0)
    glow:SetTexture("Interface\\AddOns\\NemUISwap\\Media\\nem-glow", nil, nil, "TRILINEAR")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    glow:SetAlpha(0)
    glow:Hide()
    minimap.hoverGlow = glow

    local icon = minimap:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(MINIMAP_ATLAS, nil, nil, "TRILINEAR")
    DisableSharpening(icon)
    icon:SetVertexColor(1, 1, 1, 1)
    minimap.icon = icon

    local hl = minimap:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(icon)
    hl:SetTexture(MINIMAP_ATLAS, nil, nil, "TRILINEAR")
    DisableSharpening(hl)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.28)
    minimap.highlight = hl

    minimap:SetScript("OnSizeChanged", function(_, w, h)
        local d = math.max(w or 32, h or 32)
        local iconSize = d * (36 / 32)
        icon:SetSize(iconSize, iconSize)
        glow:SetSize(d * (48 / 32), d * (48 / 32))
        NUS:UpdateMinimap()
    end)

    minimap:SetScript("OnMouseDown", function()
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", 1, -1)
    end)
    minimap:SetScript("OnMouseUp", function()
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", 0, 0)
    end)

    minimap:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", MinimapDragUpdate) end)
    minimap:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", 0, 0)
    end)

    minimap:SetScript("OnClick", function(_, button)
        HandleLauncherClick(button)
    end)

    minimap:SetScript("OnEnter", function(self)
        local cur = NUS.db and NUS.db.currentMode
        local acc = TOAST_MODE_ACCENT[cur]
        if acc then
            glow:SetVertexColor(acc[1], acc[2], acc[3], 0.42)
        elseif ns.GetClassTheme then
            local cr, cg, cb = ns.GetClassTheme()
            glow:SetVertexColor(cr, cg, cb, 0.38)
        end
        glow:SetAlpha(0.45)
        glow:Show()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        PopulateLauncherTooltip(GameTooltip, true)
        GameTooltip:Show()
    end)
    minimap:SetScript("OnLeave", function()
        glow:SetAlpha(0)
        glow:Hide()
        GameTooltip:Hide()
    end)

    MinimapUpdatePosition()
end

local MakeCardButton = Chrome.MakeCardButton

-- Flat-dark Capture Confirmation Modal with pre-ticked checkboxes per capturable target (BUG-1 / S5)
local captureConfirmFrame

local function CapturePreviewText(t, mode)
    if t.type == "addonSet" then
        return (type(t[mode]) == "string" and t[mode] ~= "") and t[mode] or DefaultAddonSetName(mode)
    elseif t.type == "editmode" then
        return CaptureEditMode() or (type(t[mode]) == "string" and t[mode] ~= "" and t[mode]) or "—"
    elseif t.type == "cvar" then
        local val = CaptureCurrent("cvar", t.cvar)
        return val ~= nil and ASPECT.CaptureTargetCvarValue(t, mode, val) or "—"
    else
        local val = CaptureCurrent(t.type, t.type == "acedb" and t.sv or t.path)
        return val ~= nil and tostring(val) or "—"
    end
end

function ns._ShowCaptureConfirmModal(mode, capturable)
    if not CreateFrame then return nil end

    local f = captureConfirmFrame
    if not f then
        local font
        f, font = Chrome.CreateModalShell({
            name            = "NemUISwapCaptureConfirmFrame",
            width           = 440,
            height          = 260,
            logoTexture     = MINIMAP_ICON_NEUTRAL,
            withCloseButton = true,
            hideInCombat    = true,
        })

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -44)
        subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -44)
        subtitle:SetJustifyH("LEFT")
        subtitle:SetWordWrap(true)
        subtitle:SetTextColor(0.84, 0.88, 0.92)
        if font and subtitle.SetFont then NUS.ApplyFont(subtitle, font, 11, "") end
        f.subtitle = subtitle

        local scrollFrame = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -78)
        scrollFrame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -78)
        scrollFrame:EnableMouseWheel(true)
        scrollFrame:SetScript("OnMouseWheel", function(self, delta)
            local cur = self.GetVerticalScroll and self:GetVerticalScroll() or 0
            local maxScroll = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
            local nextScroll = cur - (delta * 48)
            if nextScroll < 0 then nextScroll = 0 end
            if nextScroll > maxScroll then nextScroll = maxScroll end
            if self.SetVerticalScroll then self:SetVerticalScroll(nextScroll) end
        end)

        local listBox = CreateFrame("Frame", nil, scrollFrame)
        listBox:SetSize(386, 24)
        if scrollFrame.SetScrollChild then scrollFrame:SetScrollChild(listBox) end
        f.scrollFrame = scrollFrame
        f.listBox = listBox
        f.rows = {}

        local warnBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
        if warnBox.SetBackdrop then
            warnBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            warnBox:SetBackdropColor(0.24, 0.17, 0.04, 0.85)
            warnBox:SetBackdropBorderColor(1.0, 0.72, 0.20, 0.70)
        end
        local warnFS = warnBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        warnFS:SetPoint("TOPLEFT", warnBox, "TOPLEFT", 10, -8)
        warnFS:SetPoint("BOTTOMRIGHT", warnBox, "BOTTOMRIGHT", -10, 8)
        warnFS:SetJustifyH("LEFT")
        warnFS:SetWordWrap(true)
        warnFS:SetTextColor(1.0, 0.82, 0.32)
        if font and warnFS.SetFont then NUS.ApplyFont(warnFS, font, 10, "") end
        warnBox:Hide()
        f.warningBox = warnBox
        f.warningText = warnFS
        f.warningMessage = ""

        f.confirmBtn = MakeCardButton(f, 188, 28, L["Capture"] or "Capture", true, function()
            if not f.selectedTargets then return end
            local anyTicked = false
            for _, ticked in pairs(f.selectedTargets) do
                if ticked then anyTicked = true; break end
            end
            if not anyTicked then return end
            local selected = f.selectedTargets
            local targetMode = f.mode
            f:Hide()
            NUS:CaptureCurrentUIAsMode(targetMode, selected)
        end)
        f.confirmBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)

        f.cancelBtn = MakeCardButton(f, 188, 28, L["Cancel"] or "Cancel", false, function()
            f:Hide()
        end)
        f.cancelBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)

        captureConfirmFrame = f
    end

    local font = LocaleUIFont()
    f.mode = mode
    f.capturable = capturable
    local selectedTargets = {}
    f.selectedTargets = selectedTargets
    f.activeRows = {}

    f.title:SetText(string_format(L["Capture Current UI as %s"] or "Capture Current UI as %s", mode:upper()))
    f.subtitle:SetText(string_format(
        L["Choose which targets to capture into %s. Ticked targets will be enabled and updated:"]
            or "Choose which targets to capture into %s. Ticked targets will be enabled and updated:",
        mode:upper()))

    for _, r in ipairs(f.rows) do r:Hide() end

    local CAP_ROW_H = 24
    local CAP_MAX_VISIBLE_ROWS = 8
    local contentH = math_max(CAP_ROW_H, #capturable * CAP_ROW_H)
    local visibleH = math_min(#capturable, CAP_MAX_VISIBLE_ROWS) * CAP_ROW_H
    f.scrollFrame:SetHeight(visibleH)
    f.listBox:SetSize(386, contentH)
    if f.scrollFrame.SetVerticalScroll then f.scrollFrame:SetVerticalScroll(0) end
    local scrollBar = rawget(f.scrollFrame, "ScrollBar")
    if type(scrollBar) == "table" and scrollBar.SetShown then
        scrollBar:SetShown(#capturable > CAP_MAX_VISIBLE_ROWS)
    end

    local function UpdateModalState()
        local warningMsg = BuildCaptureAddonSetWarning(mode, capturable, selectedTargets)
        f.warningMessage = warningMsg
        f.warningText:SetText(warningMsg)
        local warnH = 0
        if warningMsg ~= "" then
            warnH = 62
            f.warningBox:ClearAllPoints()
            f.warningBox:SetPoint("TOPLEFT", f.scrollFrame, "BOTTOMLEFT", 0, -10)
            f.warningBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(78 + visibleH + 10))
            f.warningBox:SetHeight(warnH)
            f.warningBox:Show()
        else
            f.warningBox:Hide()
        end

        local tickedCount = 0
        for _, t in ipairs(capturable) do
            if selectedTargets[t] then tickedCount = tickedCount + 1 end
        end
        if f.confirmBtn.SetEnabled then f.confirmBtn:SetEnabled(tickedCount > 0) end
        if f.confirmBtn.SetAlpha then f.confirmBtn:SetAlpha(tickedCount > 0 and 1 or 0.45) end

        local totalH = 88 + visibleH + (warnH > 0 and (warnH + 14) or 0) + 52
        f:SetHeight(math_max(210, totalH))
    end

    for i, target in ipairs(capturable) do
        local row = f.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, f.listBox)
            row:SetHeight(CAP_ROW_H)
            local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            cb:SetSize(20, 20)
            cb:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.check = cb

            local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
            lbl:SetPoint("RIGHT", row, "RIGHT", -110, 0)
            lbl:SetJustifyH("LEFT")
            lbl:SetWordWrap(false)
            if font and lbl.SetFont then NUS.ApplyFont(lbl, font, 11, "") end
            row.label = lbl

            local preview = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            preview:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            preview:SetWidth(104)
            preview:SetJustifyH("RIGHT")
            preview:SetWordWrap(false)
            preview:SetTextColor(0.65, 0.72, 0.80)
            if font and preview.SetFont then NUS.ApplyFont(preview, font, 10, "") end
            row.preview = preview

            f.rows[i] = row
        end

        selectedTargets[target] = true
        row.target = target
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.listBox, "TOPLEFT", 0, -((i - 1) * CAP_ROW_H))
        row:SetPoint("TOPRIGHT", f.listBox, "TOPRIGHT", 0, -((i - 1) * CAP_ROW_H))
        row.label:SetText(target.label and L[target.label] or tostring(target.label or target.type))
        row.preview:SetText(CapturePreviewText(target, mode))
        row.check:SetChecked(true)
        row.check:SetScript("OnClick", function(self)
            selectedTargets[target] = self:GetChecked() and true or false
            UpdateModalState()
        end)
        row:Show()
        f.activeRows[i] = row
    end

    UpdateModalState()
    f:Show()
    if UI and UI.RiseFrame then UI.RiseFrame(f, { duration = 0.14 }) end
    return f
end

function NUS:GetCaptureConfirmFrame()
    return captureConfirmFrame
end

-- Compact 380x180 New Character Detected card (shown when setupComplete == true and not seen[profKey]).
-- Never persists seen/dismissed on OnHide (A7 / Part B): only explicit button clicks mark seen.
local altFrame
local function ShowAltQuickApplyCard()
    if not CreateFrame then return end
    if altFrame then
        if altFrame.cbFuture then
            altFrame.cbFuture:SetChecked(not ns.GetPrefs().promptOnNewAlt)
        end
        altFrame:Show()
        return
    end
    local f, font = Chrome.CreateModalShell({
        name            = "NemUISwapAltFrame",
        width           = 380,
        height          = 180,
        logoTexture     = MINIMAP_ICON_NEUTRAL,
        title           = L["New Character Detected"] or "New Character Detected",
        withCloseButton = true,
        onClose         = function()
            ns.MarkCharacterSeen()
            if NUS.db then NUS.db.altPromptDismissed = true end
            altFrame:Hide()
        end,
    })

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -46)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -46)
    body:SetJustifyH("LEFT")
    body:SetText(L["Apply your installed Nem UI profiles to this character and reload?"]
        or "Apply your installed Nem UI profiles to this character and reload?")
    body:SetTextColor(0.88, 0.90, 0.94)
    if font and body.SetFont then NUS.ApplyFont(body, font, 11, "") end

    local btnApply = MakeCardButton(f, 166, 28,
        L["Apply & Reload"] or "Apply & Reload", true, function()
            ns.MarkCharacterSeen()
            f:Hide()
            NUS:ApplyAltQuickApply()
        end)
    btnApply:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -92)

    local btnSkip = MakeCardButton(f, 166, 28,
        L["Not now"] or "Not now", false, function()
            ns.MarkCharacterSeen()
            if NUS.db then NUS.db.altPromptDismissed = true end
            f:Hide()
        end)
    btnSkip:SetPoint("LEFT", btnApply, "RIGHT", 16, 0)

    local cbFuture = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cbFuture:SetSize(22, 22)
    cbFuture:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    cbFuture:SetChecked(not ns.GetPrefs().promptOnNewAlt)
    cbFuture:SetScript("OnClick", function(self)
        ns.GetPrefs().promptOnNewAlt = not (self:GetChecked() and true or false)
        if NUS.RefreshOptions then NUS:RefreshOptions() end
    end)
    f.cbFuture = cbFuture

    local cbLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbLabel:SetPoint("LEFT", cbFuture, "RIGHT", 4, 0)
    cbLabel:SetText(L["Don't ask on new characters"] or "Don't ask on new characters")
    cbLabel:SetTextColor(0.75, 0.78, 0.84)
    if font and cbLabel.SetFont then NUS.ApplyFont(cbLabel, font, 10, "") end

    altFrame = f
    f:Show()
    if UI and UI.RiseFrame then UI.RiseFrame(f, { duration = 0.14 }) end
end
ns.ShowAltQuickApplyCard = ShowAltQuickApplyCard

-- F-T1 / F-T2: Flat-dark Resume Finish Card (click-to-finish after auto-enabling disabled addons).
-- Never runs ns.Install, writers, or ReloadUI() from timers/events; native Hide untouched, no OnHide dismissal.
do
    local resumeFrame
    local resumeWaitToken = 0

    local function FormatResumeReadyMessage(pending)
        local count = type(pending) == "table" and type(pending.enabledAddons) == "table" and #pending.enabledAddons or 0
        if count > 0 then
            return string_format(
                L["%d addon(s) are now loaded. Click to finish."]
                    or "%d addon(s) are now loaded. Click to finish.",
                count)
        end
        return L["Addons are now loaded. Click to finish."] or "Addons are now loaded. Click to finish."
    end

    local function SetResumeFinishEnabled(f, enabled)
        if not (f and f.btnFinish) then return end
        if f.btnFinish.SetEnabled then f.btnFinish:SetEnabled(enabled and true or false) end
        if f.btnFinish.SetAlpha then f.btnFinish:SetAlpha(enabled and 1 or 0.45) end
    end

    function ns.ShowResumeInstallCard(pending)
        pending = pending or (ns.GetPendingInstall and ns.GetPendingInstall())
        if type(pending) ~= "table" then return nil end
        if not CreateFrame then return nil end

        local f = resumeFrame
        if not f then
            local font
            f, font = Chrome.CreateModalShell({
                name        = "NemUISwapResumeFrame",
                width       = 412,
                height      = 162,
                logoTexture = MINIMAP_ICON_NEUTRAL,
                title       = L["Nem: UI Swap — Finish Install"] or "Nem: UI Swap — Finish Install",
            })

            local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            status:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -48)
            status:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -48)
            status:SetJustifyH("LEFT")
            status:SetWordWrap(true)
            status:SetTextColor(0.88, 0.90, 0.94)
            if font and status.SetFont then NUS.ApplyFont(status, font, 11, "") end
            f.status = status
            f.body = status

            local btnFinish = MakeCardButton(f, 224, 28,
                L["Finish install & reload"] or "Finish install & reload", true, function()
                    if InCombatLockdown() then
                        f.status:SetText(L["Leave combat first."] or "Leave combat first.")
                        f.status:SetTextColor(1.0, 0.35, 0.35)
                        return
                    end
                    local rec = (ns.GetPendingInstall and ns.GetPendingInstall()) or f.pending
                    if type(rec) ~= "table" or not ns.Install then
                        resumeWaitToken = resumeWaitToken + 1
                        SetEditModeReadyCallback(nil)
                        f.pending = nil
                        f:Hide()
                        return
                    end
                    -- The pending record is cleared only once Install succeeds. A refusal (Edit
                    -- Mode still loading, say) keeps the card and its choices for another try.
                    local called, ok, why = pcall(ns.Install, rec.selected, rec.options, rec.targetMode, { resumed = true })
                    if not called then
                        why = tostring(ok)
                        ok = false
                    end
                    if ok then
                        resumeWaitToken = resumeWaitToken + 1
                        SetEditModeReadyCallback(nil)
                        if ns.ClearPendingInstall then ns.ClearPendingInstall() end
                        f.pending = nil
                        f:Hide()
                        return
                    end
                    if type(why) == "string" and why ~= "" and ns.SetSetupStatus
                        and not (ns.GetSetupStatus and ns.GetSetupStatus()) then
                        ns.SetSetupStatus(why, "error")
                    end
                    f.pending = rec
                    f.status:SetText(type(why) == "string" and why ~= "" and why
                        or (L["Install failed."] or "Install failed."))
                    f.status:SetTextColor(1.0, 0.35, 0.35)
                end)
            btnFinish:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 16)
            f.btnFinish = btnFinish

            local btnCancel = MakeCardButton(f, 144, 28,
                L["Cancel"] or "Cancel", false, function()
                    resumeWaitToken = resumeWaitToken + 1
                    SetEditModeReadyCallback(nil)
                    f.pending = nil
                    if ns.ClearPendingInstall then ns.ClearPendingInstall() end
                    f:Hide()
                end)
            btnCancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
            f.btnCancel = btnCancel

            resumeFrame = f
        end

        resumeWaitToken = resumeWaitToken + 1
        local token = resumeWaitToken
        SetEditModeReadyCallback(nil)

        f.pending = pending
        local readyMsg = FormatResumeReadyMessage(pending)
        local wantsEditMode = type(pending.options) == "table" and pending.options.editMode == true
        local needsEditModeWait = false
        if wantsEditMode and not ns.IsEditModeLayoutsReady() then
            local _, terminalFailure = EditModeLayoutsReady()
            if not terminalFailure then
                needsEditModeWait = true
            end
        end

        if needsEditModeWait then
            SetResumeFinishEnabled(f, false)
            f.status:SetText(L["Waiting for Edit Mode..."] or "Waiting for Edit Mode...")
            f.status:SetTextColor(0.88, 0.90, 0.94)
            local settled = false
            SetEditModeReadyCallback(function()
                if settled or token ~= resumeWaitToken then return end
                settled = true
                SetResumeFinishEnabled(f, true)
                f.status:SetText(readyMsg)
                f.status:SetTextColor(0.88, 0.90, 0.94)
            end)
            if C_Timer and C_Timer.After then
                C_Timer.After(5, function()
                    if settled or token ~= resumeWaitToken then return end
                    settled = true
                    SetEditModeReadyCallback(nil)
                    SetResumeFinishEnabled(f, true)
                    f.status:SetText(
                        L["Edit Mode didn't report ready yet — click to finish or Cancel."]
                            or "Edit Mode didn't report ready yet — click to finish or Cancel.")
                    f.status:SetTextColor(1.0, 0.82, 0.32)
                end)
            end
        else
            SetResumeFinishEnabled(f, true)
            f.status:SetText(readyMsg)
            f.status:SetTextColor(0.88, 0.90, 0.94)
        end

        f:Show()
        if UI and UI.RiseFrame then UI.RiseFrame(f, { duration = 0.14 }) end
        return f
    end
end

ns._CreateMinimapButton = CreateMinimapButton
ns._RegisterPassiveLDB = RegisterPassiveLDB
