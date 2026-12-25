-- NemUISwapOptionsUI.lua
-- Settings -> AddOns panel for Nem: UI Swap (Swaps, Add Target, Profiles, Preferences, Guide).
-- Loaded after NemUISwapOverlays.lua in both Retail and Forever TOCs.

local ADDON_NAME, ns = ...
local L = ns.L
local UI = ns.UI
local Chrome = ns.Chrome
local NUS = ns.NUS or _G.NemUISwap
local Core = ns._SwapCore

local pairs, ipairs, type, tostring, pcall, rawget =
      pairs, ipairs, type, tostring, pcall, rawget
local string_format = string.format
local math_max = math.max
local math_min = math.min

local InCombatLockdown = InCombatLockdown
local CreateFrame = CreateFrame
local C_EditMode = C_EditMode
local C_AddOns = C_AddOns

local NUS_VERSION = Core.NUS_VERSION
local PREFIX = Core.PREFIX
local ASPECT = Core.ASPECT
local LocaleUIFont = Chrome.LocaleUIFont
local GetClassTheme = Chrome.GetClassTheme
local ProfileKey = Core.ProfileKey
local IsSecretValue = Core.IsSecretValue
local DefaultTargets = Core.DefaultTargets
local EnsureDefaultTargets = Core.EnsureDefaultTargets
local MigrateTargets = Core.MigrateTargets
local RepairTargets = Core.RepairTargets
local SeedDamageMeter = Core.SeedDamageMeter
local AceDBRegistry = Core.AceDBRegistry
local FindAceDB = Core.FindAceDB
local AceDBProfiles = Core.AceDBProfiles
local HasInstalledPack = Core.HasInstalledPack
local NEM_PROFILE = Core.NEM_PROFILE
local EXPORT_SCHEMA = Core.EXPORT_SCHEMA
local EXPORT_ENCODE_OPTS = Core.EXPORT_ENCODE_OPTS
local EXPORT_DECODE_OPTS = Core.EXPORT_DECODE_OPTS
local SetConfigurationDirty = Core.SetConfigurationDirty
local ResolveValue = Core.ResolveValue
local CaptureCurrent = Core.CaptureCurrent
local TargetValueExists = Core.TargetValueExists
local ShouldDirectReload = Core.ShouldDirectReload

local OPT = {
    ROW_LEFT       = 4,
    ROW_W          = 660,
    ROW_H          = 30,
    HEALER_ROW_H   = 30,
    ROW_GAP        = 4,
    COL_HEADER_H   = 24,
    SEC_BEFORE     = 8,
    SEC_AFTER      = 24,
    GROUP_GAP      = 8,
    BOTTOM_PAD     = 20,
    CAPTURE_BAR_H  = 60,
    TOOLBAR_H      = 28,
    TYPE_BADGE_W   = 84,
    ROWS_TOP_SWAPS = -(60 + 28 + 14),
    swapFilterText = "",
    FLAT_BOX_BACKDROP = Chrome.FLAT_BACKDROP,
    TYPE_BADGE_MAP = {
        addonSet  = "SET",
        sam       = "SAM",
        editmode  = "EDITMODE",
        acedb     = "ACEDB",
        global    = "GLOBAL",
        miniauras = "MINIAURAS",
        cvar      = "CVAR",
    },
}


OPT.TAB_GROUPS = {
    swaps = {
        { title = "Addon Sets & Profiles", types = { addonSet = true, sam = true, global = true,
                                                    miniauras = true, acedb = true } },
        { title = "Edit Mode",                 types = { editmode = true } },
        { title = "Console Variables (CVars)", types = { cvar = true } },
    },
}

-- Existing MiniAuras and SAM targets remain supported for backwards compatibility.
OPT.TYPE_ORDER = { "addonSet", "cvar", "global", "editmode" }
OPT.TYPE_META = {
    addonSet = { dropdown = "Addon set (Native Manager)",         keyLabel = "(not used)",           keyUsed = false,
                 ph = { label = "e.g. Addon Set", key = "",                                            pve = "e.g. NemPvE",    pvp = "e.g. NemPvP" } },
    cvar     = { dropdown = "CVar (Console Variable)",             keyLabel = "CVar",                 keyUsed = true,
                 ph = { label = "e.g. UI Scale",        key = "e.g. uiScale",                          pve = "e.g. 0.65",      pvp = "e.g. 0.80" } },
    global   = { dropdown = "Addon profile (Saved-Variable Path)", keyLabel = "Saved-Variable Path",  keyUsed = true,
                 ph = { label = "e.g. Nem: Pet Alerts", key = "e.g. NemPetAlertsSV.profileKeys.{char}", pve = "e.g. PvE",       pvp = "e.g. PvP" } },
    editmode = { dropdown = "Edit Mode layout",                   keyLabel = "(not used)",           keyUsed = false,
                 ph = { label = "e.g. Edit Mode Layout", key = "",                                     pve = "e.g. CombatPvE", pvp = "e.g. ArenaPvP" } },
    sam      = { dropdown = "Addon set (SimpleAddonManager)",     keyLabel = "(not used)",           keyUsed = false,
                 ph = { label = "e.g. SimpleAddonManager", key = "",                                  pve = "e.g. NemPvE",    pvp = "e.g. NemPvP" } },
    miniauras = { dropdown = "MiniAuras profile",                keyLabel = "(not used)",           keyUsed = false,
                 ph = { label = "e.g. MiniAuras",       key = "",                                     pve = "e.g. PvE",       pvp = "e.g. PvP" } },
    acedb    = { dropdown = "Addon profile (auto-detected)",      keyLabel = "(not used)",           keyUsed = false,
                 ph = { label = "e.g. BigWigs",         key = "",                                     pve = "e.g. PvE",       pvp = "e.g. PvP" } },
}

OPT.COMMON_CVARS = {
    { name = "Nameplates", entries = {
        { label = "Friendly Nameplates",         cvar = "nameplateShowFriends",       pve = "1",   pvp = "0",   tip = "Show health-bar nameplates above friendly players." },
        { label = "Friendly NPC Nameplates",     cvar = "nameplateShowFriendlyNPCs",  pve = "1",   pvp = "0",   tip = "Show nameplates above friendly NPCs — guards, vendors, quest givers." },
        { label = "Enemy Pet/Minion Nameplates", cvar = "nameplateShowEnemyMinions",  pve = "0",   pvp = "1",   tip = "Show nameplates for enemy pets, guardians, and summons." },
        { label = "Enemy Totem Nameplates",      cvar = "nameplateShowEnemyTotems",   pve = "0",   pvp = "1",   tip = "Show nameplates for enemy totems, traps, and banners." },
        { label = "Always Show Nameplates",      cvar = "nameplateShowAll",           pve = "0",   pvp = "1",   tip = "Keep all nameplates visible at all times, not just in combat." },
        { label = "Nameplate Stacking",          cvar = "nameplateMotion",            pve = "0",   pvp = "1",   tip = "How overlapping nameplates behave: 0 stacks them on top of each other, 1 spreads them apart so each stays clickable." },
        { label = "Selected Target Scale",       cvar = "nameplateSelectedScale",     pve = "1",   pvp = "1.3", tip = "Size of your current target's nameplate vs the rest — 1 is equal, higher makes it stand out." },
        { label = "See Nameplates Thru Walls",   cvar = "nameplateOccludedAlphaMult", pve = "0.4", pvp = "1",   tip = "How visible a nameplate is when the unit is behind a wall or pillar — 0 hides it, 1 keeps it fully visible." },
        { label = "Nameplate Distance",          cvar = "nameplateMaxDistance",       pve = "40",  pvp = "60",  tip = "How far away nameplates render, in yards. Retail caps this at 60, so only lowering it has an effect." },
        { label = "Personal Resource Bar",       cvar = "nameplateShowSelf",          pve = "1",   pvp = "0",   tip = "Show your own resource/health nameplate beneath your character." },
    } },
    { name = "Camera & Input", entries = {
        { label = "Cast on Key Down",   cvar = "ActionButtonUseKeyDown",      pve = "0",   pvp = "1",   tip = "Fire abilities the instant you press a key down instead of on release — a touch faster to respond." },
        { label = "Max Camera Zoom",    cvar = "cameraDistanceMaxZoomFactor", pve = "1.9", pvp = "2.6", tip = "How far the camera can zoom out — higher gives a wider view. Retail max is 2.6." },
        { label = "Spell Queue Window", cvar = "SpellQueueWindow",            pve = "400", pvp = "100", tip = "Milliseconds before a cast ends that the next ability can queue. Lower feels snappier; higher is more forgiving on high latency." },
        { label = "Auto Self-Cast",     cvar = "autoSelfCast",                pve = "1",   pvp = "0",   tip = "Cast a targeted spell on yourself when you have no friendly target — convenient in PvE, risky in PvP." },
    } },
    { name = "Interface", entries = {
        { label = "UI Scale",      cvar = "uiScale",             pve = "0.65", pvp = "0.80", tip = "Overall interface size — lower frees up screen space, higher makes everything bigger." },
        { label = "Damage Meter",  cvar = "damageMeterEnabled",  pve = "0",    pvp = "1",    tip = "Blizzard's built-in damage meter." },
        { label = "Larger Cursor", cvar = "cursorSizePreferred", pve = "0",    pvp = "2",    tip = "Mouse cursor size: -1 auto, 0 small (32px), 1 medium (48px), 2 large (64px)." },
    } },
    { name = "Performance", entries = {
        { label = "Damage Combat Text", cvar = "floatingCombatTextCombatDamage", pve = "0",   pvp = "1",  tip = "Show floating damage numbers over enemies." },
        { label = "Weather Density",    cvar = "weatherDensity",                 pve = "3",   pvp = "0",  tip = "Amount of weather (rain, snow). 0 can help frame rate in crowded fights." },
        { label = "Ground Clutter",     cvar = "groundEffectDensity",            pve = "256", pvp = "16", tip = "Density of grass and ground detail. Lower can help frame rate." },
    } },
}

local panel
local addType = "cvar"
local TABS = {}
local Refresh

OPT.GetPalette     = Chrome.GetPalette
OPT.GetAccentTiers = Chrome.ComputeTiers
OPT.ApplyFlatBox   = Chrome.ApplyBackdrop

function OPT.ApplyHealerIcon(tex)
    if not tex then return end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    if tex.SetTexture then
        tex:SetTexture("Interface\\AddOns\\NemUISwap\\Media\\healer-icon", nil, nil, "TRILINEAR")
    end
    if tex.SetTexCoord then
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

function OPT.TypeBadgeLabel(ttype)
    return OPT.TYPE_BADGE_MAP[ttype] or (type(ttype) == "string" and ttype:upper() or "")
end

function OPT.ComputeSwapsLayout(content)
    local rawW = content and content.GetWidth and content:GetWidth() or 0
    local availW = math_max(520, (rawW > 100 and rawW or OPT.ROW_W) - 8)
    local innerW = availW - 16
    local colOn = 6
    local colOnW = 36
    local colHealer = 46
    local colHealerW = 42
    local colTarget = 92
    local colRmW = 24
    local colRm = innerW - colRmW - 6
    local colTypeW = OPT.TYPE_BADGE_W
    local valW = math_max(88, math_min(144, math.floor((innerW - 366) / 2)))
    local colPvp = colRm - valW - 8
    local colPve = colPvp - valW - 8
    local colType = colPve - colTypeW - 8
    local targetW = math_max(96, colType - colTarget - 8)
    return {
        availW = availW,
        innerW = innerW,
        colOn = colOn, colOnW = colOnW,
        colHealer = colHealer, colHealerW = colHealerW,
        colTarget = colTarget, targetW = targetW,
        colType = colType, colTypeW = colTypeW,
        colPve = colPve, colPvp = colPvp, valW = valW,
        colRm = colRm, colRmW = colRmW,
    }
end

local applyBtnState = setmetatable({}, { __mode = "k" })
local applyStateHooked = setmetatable({}, { __mode = "k" })

function OPT.PaintApplyButton(btn, state)
    if not btn then return end
    applyBtnState[btn] = state
    if not applyStateHooked[btn] and btn.HookScript then
        applyStateHooked[btn] = true
        btn:HookScript("OnLeave", function(s)
            local st = applyBtnState[s]
            if st then
                OPT.PaintApplyButton(s, st)
            end
        end)
    end
    local PAL = OPT.GetPalette()
    local fs = rawget(btn, "label") or (btn.GetFontString and btn:GetFontString())
    local hl = rawget(btn, "hl")
    local pipe = rawget(btn, "_lightPipe")
    local plateFill = rawget(btn, "_plateFill")
    local cr, cg, cb = ns.GetClassTheme()
    local m = PAL.TEXT_MUTED or { 0.40, 0.45, 0.54, 1 }

    if state == "dimmed" then
        -- R3-5: Active-mode lockout — neutral dimmed slate, calm 0.08 border, dimmed light pipe, muted label
        if type(plateFill) == "table" and plateFill.SetColorTexture then
            plateFill:SetColorTexture(0.06, 0.08, 0.12, 1.00)
        elseif btn.SetBackdropColor then
            btn:SetBackdropColor(0.06, 0.08, 0.12, 1.00)
        end
        if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.08) end
        if type(pipe) == "table" and pipe.Paint then pipe:Paint(cr, cg, cb, "disabled") end
        if type(hl) == "table" and hl.SetColorTexture then hl:SetColorTexture(0, 0, 0, 0) end
        if type(fs) == "table" and fs.SetTextColor then
            fs:SetTextColor(m[1], m[2], m[3], 1)
        end
    elseif state == "secondary" then
        -- R3-5: Re-apply active mode stays subordinate to the primary CTA (muted label + calm 0.08 neutral border)
        local raised = PAL.BG_RAISED or PAL.BG_BTN
        if type(plateFill) == "table" and plateFill.SetColorTexture then
            plateFill:SetColorTexture(raised[1], raised[2], raised[3], raised[4] or 1.00)
        elseif btn.SetBackdropColor then
            btn:SetBackdropColor(raised[1], raised[2], raised[3], raised[4] or 1.00)
        end
        if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.08) end
        if type(pipe) == "table" and pipe.Paint then pipe:Paint(cr, cg, cb, "hidden") end
        if type(hl) == "table" and hl.SetColorTexture then hl:SetColorTexture(1, 1, 1, 0.05) end
        if type(fs) == "table" and fs.SetTextColor then
            fs:SetTextColor(m[1], m[2], m[3], 1)
        end
    else
        local ctaBg = PAL.BG_CTA or { 0.115, 0.152, 0.220, 1.00 }
        if type(plateFill) == "table" and plateFill.SetColorTexture then
            plateFill:SetColorTexture(ctaBg[1], ctaBg[2], ctaBg[3], ctaBg[4] or 1.00)
        elseif btn.SetBackdropColor then
            btn:SetBackdropColor(ctaBg[1], ctaBg[2], ctaBg[3], ctaBg[4] or 1.00)
        end
        if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.12) end
        if type(pipe) == "table" and pipe.Paint then pipe:Paint(cr, cg, cb, "idle") end
        if type(hl) == "table" and hl.SetColorTexture then hl:SetColorTexture(1, 1, 1, 0.05) end
        if type(fs) == "table" and fs.SetTextColor then fs:SetTextColor(1, 1, 1, 1) end
    end
end

function NUS:RefreshApplyButtons()
    if not (panel and panel.buttons and self.db) then return end
    local canPve = self:CanApplyMode("pve")
    local canPvp = self:CanApplyMode("pvp")
    local curMode = self.db.currentMode
    local activeSuffix = L["Active"] or "Active"
    local textChanged = false

    local function updateModeBtn(btn, mode, canApply, baseLabel, reapplyLabel)
        if not btn then return end
        local isCurrent = (curMode == mode)
        local state, label, variant
        if isCurrent and not canApply then
            state = "dimmed"
            label = string_format("%s (%s)", baseLabel, activeSuffix)
            variant = "primary"
        elseif isCurrent then
            state = "secondary"
            label = string_format("%s (%s)", reapplyLabel, activeSuffix)
            variant = "default"
        else
            state = "primary"
            label = baseLabel
            variant = "primary"
        end
        if btn.SetText and (not btn.GetText or btn:GetText() ~= label) then
            btn:SetText(label)
            textChanged = true
        end
        btn:SetEnabled(canApply)
        if btn.SetVariant then btn:SetVariant(variant) end
        OPT.PaintApplyButton(btn, state)
    end

    updateModeBtn(panel.buttons[1], "pve", canPve, L["Apply PvE"], L["Re-apply PvE"] or "Re-apply PvE")
    updateModeBtn(panel.buttons[2], "pvp", canPvp, L["Apply PvP"], L["Re-apply PvP"] or "Re-apply PvP")

    -- M7: Quiet "UI Setup (N updates)" footer badge when newer shipped pack profiles exist.
    local setupBtn = panel.buttons[3]
    if setupBtn and setupBtn.SetText then
        local updCount = OPT.CountPackUpdates and OPT.CountPackUpdates() or 0
        local setupLabel = updCount > 0
            and string_format(L["UI Setup (%d updates)"] or "UI Setup (%d updates)", updCount)
            or (L["UI Setup"] or "UI Setup")
        if not setupBtn.GetText or setupBtn:GetText() ~= setupLabel then
            setupBtn:SetText(setupLabel)
            textChanged = true
        end
    end

    if textChanged and panel.LayoutButtons then
        panel:LayoutButtons()
    end
end

-- M4: List valid existing targets/profiles for quick-pick value menus (out-of-combat read-only).
function OPT.GetTargetValueChoices(t)
    if type(t) ~= "table" then return nil end
    if t.type == "addonSet" then
        local mgr = ns.NemAddonManager
        if mgr and type(mgr.GetProfileList) == "function" then
            return mgr:GetProfileList()
        end
        return {}
    elseif t.type == "editmode" then
        local out = {}
        if C_EditMode and type(C_EditMode.GetLayouts) == "function" then
            local ok, info = pcall(C_EditMode.GetLayouts)
            if ok and type(info) == "table" and type(info.layouts) == "table" then
                for _, layout in ipairs(info.layouts) do
                    if type(layout) == "table" and type(layout.layoutName) == "string" and layout.layoutName ~= "" then
                        out[#out + 1] = layout.layoutName
                    end
                end
            end
        end
        table.sort(out)
        return out
    elseif t.type == "acedb" then
        local db = FindAceDB(t.sv)
        return db and AceDBProfiles(db) or {}
    elseif t.type == "miniauras" then
        local out = {}
        local db = _G.MiniAurasDB
        if type(db) == "table" and type(db.Profiles) == "table" then
            for k in pairs(db.Profiles) do
                if type(k) == "string" and k ~= "" then out[#out + 1] = k end
            end
            table.sort(out)
        end
        return out
    elseif t.type == "global" and type(t.path) == "string" then
        local aceSV = t.path:match("^([%w_]+)%.profileKeys%.{char}$")
                   or t.path:match("^([%w_]+)%.profileKeys%.{guid}$")
        if aceSV then
            local db = FindAceDB(aceSV)
            if db then return AceDBProfiles(db) end
        end
    end
    return nil
end

-- M4: Out-of-combat per-row validation (ok = green, drift = amber, missing = red, neutral = gray).
function OPT.EvaluateTargetHealth(t)
    if type(t) ~= "table" or not t.enabled or InCombatLockdown() then
        return "neutral", nil
    end
    local missing = {}
    local function checkVal(modeTag, val)
        local ok, reason = TargetValueExists(t, val)
        if not ok and reason then
            missing[#missing + 1] = modeTag .. ": " .. reason
        end
    end
    checkVal("PvE", t.pve)
    checkVal("PvP", t.pvp)
    if t.healerOverride and t.healerOverride.enabled then
        checkVal("Healer PvE", t.healerOverride.pve)
        checkVal("Healer PvP", t.healerOverride.pvp)
    end
    if #missing > 0 then
        return "missing", table.concat(missing, "\n")
    end

    local curMode = NUS.db and NUS.db.currentMode
    if curMode == "pve" or curMode == "pvp" then
        local expected = ASPECT.EffectiveTargetValue(t, ResolveValue(t, curMode))
        if type(expected) == "string" and expected ~= "" then
            local key = (t.type == "cvar" and t.cvar) or (t.type == "acedb" and t.sv) or t.path
            local live = CaptureCurrent(t.type, key)
            if live ~= nil and not ASPECT.ValuesMatchForTarget(t, live, expected) then
                return "drift", string_format(
                    L["Live value '%s' differs from active %s target '%s'"]
                        or "Live value '%s' differs from active %s target '%s'",
                    ASPECT.FormatLiveTargetValue(t, live), curMode:upper(), tostring(expected))
            end
        end
    end
    return "ok", L["Valid and matches active mode"] or "Valid and matches active mode"
end
ns.EvaluateTargetHealth = OPT.EvaluateTargetHealth


-- M7: Count installed pack addons that have a newer shipped profile version available.
function OPT.CountPackUpdates()
    if type(ns.GetUpdatedProfiles) ~= "function" then return 0 end
    local updated = ns.GetUpdatedProfiles()
    return type(updated) == "table" and #updated or 0
end

-- Auto-detect Addon Profiles
--
-- Addons share no profile contract, so discovery cannot be one pattern match. Requiring
-- both AceDB-3.0 keys found only about half the profile addons on a normal install, and
-- missed AceDB itself whenever the profiles table had not been serialized yet. Detection
-- now reports how far it can vouch for each hit:
--
--   "adapter" - NemUISwap has a dedicated handler for this database. No path is written.
--   "safe"    - AceDB-3.0. Writing profileKeys[char] and reloading is how AceDB itself
--               switches, so the generic saved-variable path is the correct mechanism.
--   "unknown" - some other profile container. Listed so the addon can be found at all,
--               but the pointer write is unproven and the picker says so.
--
-- Everything is checked with rawget against a fixed key list. Walking each candidate
-- table's own keys instead would mean iterating every global on every menu open.

-- Profile detection helpers live in one table to keep the main chunk under Lua 5.1's local cap.
local PS = {}

PS.PROFILE_ADAPTERS = { MiniAurasDB = "miniauras" }

PS.PROFILE_CONTAINER_KEYS = { "profiles", "Profiles", "CharProfiles", "ProfileStorage" }

-- No entry here is vouched for. A live AceDB database is found through the library registry
-- instead, so anything still matched by shape alone is unverified by definition -- including
-- a lowercase profileKeys, which would have been in the registry if it were really AceDB.
PS.PROFILE_POINTER_KEYS = {
    { key = "profileKeys"     },
    { key = "ProfileKeys"     },
    { key = "activeProfile"   },
    { key = "ActiveProfile"   },
    { key = "currentProfile"  },
    { key = "_currentProfile" },
    { key = "profile"         },
}

-- A per-character pointer maps a character key to a profile NAME, so every value is a
-- string. That is what separates a pointer from a table of profile DATA that happens to
-- be called "profile" - TradeSkillMasterDB.profile is the latter and must not match.
function PS.PointerShape(value)
    if type(value) == "string" then return "bare" end
    if type(value) ~= "table" then return nil end
    local seen = 0
    for _, v in pairs(value) do
        if type(v) ~= "string" then return nil end
        seen = seen + 1
        if seen >= 5 then break end
    end
    return seen > 0 and "perChar" or nil
end

-- Read the key format this database actually uses instead of assuming one. {guid} expands
-- to the player GUID and {char} to "Name - Realm"; a table keyed any other way (MRT writes
-- "Name-Realm") has no token that would resolve, so the path is left for the user to
-- finish rather than pointing at a key that does not exist.
function PS.PointerToken(pointer)
    local profKey = ProfileKey()
    for k in pairs(pointer) do
        if type(k) == "string" then
            if k:find("^Player%-") then return "{guid}" end
            if k:find(" - ", 1, true) or (type(profKey) == "string" and profKey ~= "" and k == profKey) then
                return "{char}"
            end
        end
    end
    return nil
end

-- Some addons keep the profile list in one saved variable and the active-profile name in a
-- SEPARATE global, because the list is account-wide and the pointer is per character. The
-- Baganator family does exactly this: BAGANATOR_CONFIG.Profiles alongside a per-character
-- BAGANATOR_CURRENT_PROFILE holding a bare string. A pointer search inside the table alone
-- can never see it, so the sibling global is probed by name.
PS.SIBLING_POINTER_SUFFIXES = { "_CURRENT_PROFILE", "_ACTIVE_PROFILE", "_PROFILE" }
PS.SIBLING_DB_SUFFIXES = { "_CONFIG", "_SETTINGS", "_DB", "DB" }

function PS.SiblingPointerGlobal(dbName)
    local bases = { dbName }
    for _, suffix in ipairs(PS.SIBLING_DB_SUFFIXES) do
        local base = dbName:sub(1, #dbName - #suffix)
        if base ~= "" and dbName:sub(-#suffix) == suffix then bases[#bases + 1] = base end
    end
    for _, base in ipairs(bases) do
        for _, suffix in ipairs(PS.SIBLING_POINTER_SUFFIXES) do
            local name = base .. suffix
            local value = rawget(_G, name)
            if type(value) == "string" and value ~= "" then return name end
        end
    end
    return nil
end

function PS.InspectProfileDB(dbName, db)
    local adapter = PS.PROFILE_ADAPTERS[dbName]
    if adapter and type(rawget(db, "Profiles")) == "table" then
        return { db = dbName, confidence = "adapter", targetType = adapter,
                 container = rawget(db, "Profiles") }
    end

    local container
    for _, key in ipairs(PS.PROFILE_CONTAINER_KEYS) do
        local value = rawget(db, key)
        if type(value) == "table" then container = value; break end
    end

    local pointerKey, pointer
    for _, entry in ipairs(PS.PROFILE_POINTER_KEYS) do
        local value = rawget(db, entry.key)
        local shape = PS.PointerShape(value)
        if shape then
            pointerKey = entry.key
            pointer = shape == "perChar" and value or nil
            break
        end
    end

    -- Only worth probing once a profile list is in hand: a lone string global named like a
    -- pointer is far too weak on its own to offer as a swap target.
    local sibling = (not pointerKey) and container and PS.SiblingPointerGlobal(dbName) or nil

    if not (container or pointerKey) then return nil end

    local path
    if sibling then
        path = sibling
    elseif pointer then
        local token = PS.PointerToken(pointer)
        path = token and (dbName .. "." .. pointerKey .. "." .. token) or nil
    elseif pointerKey then
        path = dbName .. "." .. pointerKey
    end

    return { db = dbName, confidence = "unknown", targetType = "global",
             path = path, container = container }
end

--- Every AceDB-3.0 database the library itself is holding. Authoritative, so these need no
--- shape guessing and carry the real profile names.
function PS.DetectAceDBs()
    local registry = AceDBRegistry()
    if not registry then return {} end

    -- One reverse pass over _G names every database, rather than re-scanning per database.
    local names = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and names[v] == nil then names[v] = k end
    end

    local found = {}
    for db in pairs(registry) do
        local ok, hit = pcall(function()
            -- Namespaces follow their parent's profile, and AceDB:New accepts a bare table
            -- that has no global to name it. Neither is separately switchable.
            if rawget(db, "parent") ~= nil then return nil end
            local svName = names[rawget(db, "sv")]
            if not svName then return nil end
            return { db = svName, confidence = "acedb", targetType = "acedb",
                     profiles = AceDBProfiles(db) }
        end)
        if ok and hit then found[#found + 1] = hit end
    end
    table.sort(found, function(a, b) return a.db < b.db end)
    return found
end

--- Every loaded saved-variable global that holds addon profiles: the AceDB registry first,
--- then anything else recognised only by shape.
function PS.DetectProfileAddons()
    local found = PS.DetectAceDBs()
    local claimed = { NemUISwapSV = true }
    for _, hit in ipairs(found) do claimed[hit.db] = true end

    local rest = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and not claimed[k] then
            -- Protected globals can throw when indexed from a tainted menu callback.
            local ok, hit = pcall(PS.InspectProfileDB, k, v)
            if ok and hit then rest[#rest + 1] = hit end
        end
    end
    table.sort(rest, function(a, b) return a.db < b.db end)
    for _, hit in ipairs(rest) do found[#found + 1] = hit end
    return found
end
ns.DetectProfileAddons = PS.DetectProfileAddons

--- Maps a saved-variable global to the installed addon that declares it, so the picker
--- can show "MiniAuras (MiniAurasDB)" instead of a bare global name.
function PS.SavedVariableOwners()
    local owners = {}
    local mgr = ns.NemAddonManager
    if not mgr then return owners end
    for i = 1, mgr:GetNumAddOns() do
        local info = mgr:GetAddOnInfo(i)
        if info and not info.isMissing then
            for _, field in ipairs({ "SavedVariables", "SavedVariablesPerCharacter" }) do
                local declared = mgr:GetAddOnMetadata(info.name, field)
                if type(declared) == "string" then
                    for global in declared:gmatch("[^,%s]+") do
                        if owners[global] == nil then owners[global] = info end
                    end
                end
            end
        end
    end
    return owners
end
ns.SavedVariableOwners = PS.SavedVariableOwners

--- Installed addons that declare saved variables but have not loaded, so their globals do
--- not exist yet. A _G scan cannot see these at all; the TOC still names them, which is
--- enough to say the addon is there and why its profiles cannot be read.
function PS.UnloadedProfileCandidates(owners, detected)
    local seen = {}
    for _, hit in ipairs(detected) do seen[hit.db] = true end
    local out = {}
    for global, info in pairs(owners) do
        if not seen[global] and not info.isLoaded then
            out[#out + 1] = { db = global, info = info }
        end
    end
    table.sort(out, function(a, b) return a.info.plainTitle < b.info.plainTitle end)
    return out
end

function PS.ProfileNamesIn(container)
    local names = {}
    if type(container) ~= "table" then return names end
    pcall(function()
        for name in pairs(container) do
            if type(name) == "string" then names[#names + 1] = name end
        end
    end)
    table.sort(names)
    return names
end

-- Target Rows
function OPT.LayoutColumnHeader(hdr, layout)
    hdr:SetSize(layout.innerW, OPT.COL_HEADER_H)
    local specs = {
        { key = "enabled", x = layout.colOn,     w = layout.colOnW },
        { key = "healer",  x = layout.colHealer, w = layout.colHealerW },
        { key = "target",  x = layout.colTarget, w = layout.targetW },
        { key = "type",    x = layout.colType,   w = layout.colTypeW },
        { key = "pve",     x = layout.colPve,    w = layout.valW },
        { key = "pvp",     x = layout.colPvp,    w = layout.valW },
    }
    for _, s in ipairs(specs) do
        local col = hdr.cols and hdr.cols[s.key]
        if col then
            col:SetSize(s.w, OPT.COL_HEADER_H)
            col:ClearAllPoints()
            col:SetPoint("LEFT", hdr, "LEFT", s.x, 0)
        end
    end
end

function OPT.LayoutRow(row, layout, healerEnabled)
    local rowH = OPT.ROW_H + (healerEnabled and OPT.HEALER_ROW_H or 0)
    row:SetSize(layout.innerW, rowH)

    row.check:ClearAllPoints()
    local chkW = row.check.GetWidth and row.check:GetWidth() or 32
    local chkY = chkW > 24 and -6 or -4
    row.check:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colOn + 2, chkY)

    row.healerCheck:ClearAllPoints()
    row.healerCheck:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colHealer + 9, -3)

    if row.typeTag then
        row.typeTag:SetWidth(layout.colTypeW)
        row.typeTag:ClearAllPoints()
        row.typeTag:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colType, -6)
    end

    row.label:ClearAllPoints()
    if row.statusHit then
        row.statusHit:ClearAllPoints()
        row.statusHit:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colTarget, -8)
        row.label:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colTarget + 12, -8)
        row.label:SetWidth(math_max(48, layout.targetW - 12))
    else
        row.label:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colTarget, -8)
        row.label:SetWidth(math_max(60, layout.targetW))
    end

    row.pve:SetWidth(layout.valW)
    row.pve:ClearAllPoints()
    row.pve:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colPve, -5)

    row.pvp:SetWidth(layout.valW)
    row.pvp:ClearAllPoints()
    row.pvp:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colPvp, -5)

    row.remove:ClearAllPoints()
    row.remove:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colRm, -5)

    if row.healerSubIcon then
        row.healerSubIcon:ClearAllPoints()
        row.healerSubIcon:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colTarget, -(OPT.ROW_H + 8))
    end
    row.healerLabel:ClearAllPoints()
    if row.healerSubIcon then
        row.healerLabel:SetPoint("LEFT", row.healerSubIcon, "RIGHT", 6, 0)
    else
        row.healerLabel:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colTarget, -(OPT.ROW_H + 8))
    end
    row.healerLabel:SetWidth(math_max(60, layout.targetW + layout.colTypeW - 16))

    row.healerPve:SetWidth(layout.valW)
    row.healerPve:ClearAllPoints()
    row.healerPve:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colPve, -(OPT.ROW_H + 5))

    row.healerPvp:SetWidth(layout.valW)
    row.healerPvp:ClearAllPoints()
    row.healerPvp:SetPoint("TOPLEFT", row, "TOPLEFT", layout.colPvp, -(OPT.ROW_H + 5))
end

function OPT.MakeFlatOrLegacyEditBox(parent, w, h, opts)
    opts = opts or {}
    if panel and panel.FlatEditBox then
        return panel:FlatEditBox(parent, {
            width         = w,
            height        = h or 20,
            fontSize      = opts.fontSize or 11.5,
            placeholder   = opts.placeholder,
            accentText    = false,
            searchIcon    = opts.searchIcon,
            clearButton   = opts.clearButton,
            onTextChanged = opts.onTextChanged,
        })
    end
    local b = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    b:SetSize(w or 120, h or 20)
    b:SetAutoFocus(false)
    b:SetFontObject("GameFontHighlight")
    b:SetTextColor(1, 1, 1, 1)
    if panel and panel.Reface then panel:Reface(b) end
    b:SetScript("OnEnterPressed", b.ClearFocus)
    b:SetScript("OnEscapePressed", b.ClearFocus)
    if opts.placeholder then
        local ph = b:CreateFontString(nil, "ARTWORK", "GameFontDisable")
        ph:SetPoint("LEFT", b, "LEFT", 6, 0)
        ph:SetTextColor(0.45, 0.50, 0.58)
        if panel and panel.Reface then panel:Reface(ph) end
        ph:SetText(opts.placeholder)
        local function upd() ph:SetShown((ph:GetText() or "") ~= "" and b:GetText() == "" and not b:HasFocus()) end
        b:HookScript("OnEditFocusGained", function() ph:Hide() end)
        b:HookScript("OnEditFocusLost", upd)
        b:HookScript("OnTextChanged", upd)
        b.SetPlaceholder = function(_, text) ph:SetText(text or ""); upd() end
        b.placeholderFS = ph
    end
    if opts.onTextChanged then
        b:HookScript("OnTextChanged", function(s, isUser) opts.onTextChanged(s, s:GetText(), isUser) end)
    end
    return b
end

function OPT.MakeFlatOrLegacyDropdown(parent, opts)
    opts = opts or {}
    if panel and panel.FlatDropdown then
        return panel:FlatDropdown(parent, opts)
    end
    local btn = CreateFrame("Button", opts.name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(opts.width or 220, opts.height or 24)
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", btn, "LEFT", 8, 0)
    fs:SetText(opts.placeholder or "")
    btn.label = fs
    btn.SetDefaultText = function(_, t) fs:SetText(t or "") end
    btn.SetText = function(_, t) fs:SetText(t or "") end
    btn.GetText = function() return fs:GetText() end
    btn.GenerateMenu = function() end
    btn.Refresh = function() end
    return btn
end

function OPT.MakeFlatOrLegacyButton(parent, opts)
    if panel and panel.FlatButton then
        return panel:FlatButton(parent, opts)
    end
    local btn = panel and panel.Button and panel:Button(parent, opts) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if btn.SetSize then btn:SetSize(opts.width or 110, opts.height or 24) end
    if btn.SetText and opts.text then btn:SetText(opts.text) end
    if opts.onClick and btn.SetScript then btn:SetScript("OnClick", opts.onClick) end
    if panel and panel.Reface and btn.GetFontString then panel:Reface(btn:GetFontString()) end
    return btn
end

function OPT.MakeFlatOrLegacyCard(parent, opts)
    if panel and panel.Card then
        return panel:Card(parent, opts)
    end
    local card = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if opts.width then card:SetWidth(opts.width) end
    if opts.maxWidth and not opts.width then card:SetWidth(opts.maxWidth) end
    if opts.height then card:SetHeight(opts.height) end
    local body = CreateFrame("Frame", nil, card)
    body:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -(opts.title and 34 or 8))
    body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 8)
    card.body = body
    card.headerHeight = opts.title and 34 or 8
    if opts.title and panel and panel.Section then
        local sec = panel:Section(card, opts.title)
        sec:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -2)
        sec:SetPoint("TOPRIGHT", card, "TOPRIGHT", -4, -2)
        card.titleFS = sec
    end
    return card
end

local function GetRow(tabKey, i)
    local T = TABS[tabKey]
    if T.rows[i] then return T.rows[i] end

    local PAL = OPT.GetPalette()
    local rowHost = T.tableCard or T.content
    local row = CreateFrame("Frame", nil, rowHost, BackdropTemplateMixin and "BackdropTemplate" or nil)
    row:SetSize(OPT.ROW_W, OPT.ROW_H)
    local raised = PAL.BG_RAISED or PAL.BG_ROW
    local hoverBg = PAL.BG_RAISED_HOV or { 0.137, 0.184, 0.267, 1.00 }
    if UI and UI.ApplyMachinedPlate then
        OPT.ApplyFlatBox(row, { 0, 0, 0, 0 }, 1, 1, 1, 0.06)
        UI.ApplyMachinedPlate(row, raised)
    else
        OPT.ApplyFlatBox(row, raised, 1, 1, 1, 0.06)
    end
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        local r, g, b = GetClassTheme()
        local tiers = OPT.GetAccentTiers(r, g, b)
        local lr, lg, lb = tiers.lr or r, tiers.lg or g, tiers.lb or b
        local pf = rawget(self, "_plateFill")
        if pf and pf.SetColorTexture then
            pf:SetColorTexture(hoverBg[1], hoverBg[2], hoverBg[3], hoverBg[4] or 1)
        elseif self.SetBackdropColor then
            self:SetBackdropColor(hoverBg[1], hoverBg[2], hoverBg[3], hoverBg[4] or 1)
        end
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(lr, lg, lb, tiers.strokeAlpha * 0.65)
        end
    end)
    row:SetScript("OnLeave", function(self)
        local bg = self._baseBg or raised
        local pf = rawget(self, "_plateFill")
        if pf and pf.SetColorTexture then
            pf:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
        elseif self.SetBackdropColor then
            self:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        end
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(1, 1, 1, 0.06)
        end
    end)

    if panel and panel.ToggleSwitch then
        row.check = panel:ToggleSwitch(row, { width = 32, height = 17 })
    else
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(22, 22)
    end

    -- Custom 128x128 emerald '+' Healer role icon toggle button (kept untouched).
    row.healerCheck = CreateFrame("CheckButton", nil, row)
    row.healerCheck:SetSize(24, 24)
    local healerIcon = row.healerCheck:CreateTexture(nil, "ARTWORK")
    healerIcon:SetSize(20, 20)
    healerIcon:SetPoint("CENTER", row.healerCheck, "CENTER", 0, 0)
    OPT.ApplyHealerIcon(healerIcon)
    row.healerIcon = healerIcon
    row.healerCheck.icon = healerIcon

    local function SyncHealerVisual(hovered)
        local active = row.healerCheck:GetChecked() and true or false
        if active then
            if healerIcon.SetDesaturated then healerIcon:SetDesaturated(false) end
            if healerIcon.SetAlpha then healerIcon:SetAlpha(1.0) end
        elseif hovered then
            if healerIcon.SetDesaturated then healerIcon:SetDesaturated(false) end
            if healerIcon.SetAlpha then healerIcon:SetAlpha(0.82) end
        else
            if healerIcon.SetDesaturated then healerIcon:SetDesaturated(true) end
            if healerIcon.SetAlpha then healerIcon:SetAlpha(0.40) end
        end
    end
    row.SyncHealerVisual = SyncHealerVisual
    SyncHealerVisual(false)

    row.healerCheck:SetScript("OnEnter", function(self)
        SyncHealerVisual(true)
        local active = self:GetChecked() and true or false
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Healer override"] or "Healer override")
        GameTooltip:AddLine(
            active
                and (L["Healer role override active (click to disable)"] or "Healer role override active (click to disable)")
                or (L["Use separate PvE and PvP values while in a Healer spec."] or "Use separate PvE and PvP values while in a Healer spec."),
            1, 1, 1, true
        )
        GameTooltip:Show()
    end)
    row.healerCheck:SetScript("OnLeave", function()
        SyncHealerVisual(false)
        GameTooltip:Hide()
    end)

    -- M4: 6px live target validation status dot (green = ok, amber = drift, red = missing)
    local statusHit = CreateFrame("Frame", nil, row)
    statusHit:SetSize(10, 14)
    statusHit:EnableMouse(true)
    local statusDot = statusHit:CreateTexture(nil, "OVERLAY")
    statusDot:SetSize(6, 6)
    statusDot:SetPoint("CENTER", statusHit, "CENTER", 0, 0)
    statusDot:SetColorTexture(0.40, 0.46, 0.56, 0.45)
    statusHit:SetScript("OnEnter", function(self)
        local detail = self._healthDetail
        if not detail or detail == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self._healthTitle or (L["Target Status"] or "Target Status"), 1, 1, 1)
        GameTooltip:AddLine(detail, 0.88, 0.92, 0.96, true)
        GameTooltip:Show()
    end)
    statusHit:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    row.statusHit = statusHit
    row.statusDot = statusDot

    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.label:SetTextColor(1, 1, 1, 1)
    if panel and panel.Reface then panel:Reface(row.label, 12, "") end

    -- Fixed-width (74px) uniform centered type badge (S-1 recessed well)
    local well = PAL.BG_WELL or PAL.BG_INPUT
    local secTxt = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED
    local typeTag = CreateFrame("Frame", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
    typeTag:SetSize(OPT.TYPE_BADGE_W, 18)
    if UI and UI.ApplyRecessedWell then
        OPT.ApplyFlatBox(typeTag, { 0, 0, 0, 0 }, 1, 1, 1, 0.09)
        UI.ApplyRecessedWell(typeTag)
    else
        OPT.ApplyFlatBox(typeTag, well, 1, 1, 1, 0.09)
    end
    local typeTagFS = typeTag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    typeTagFS:SetPoint("CENTER", typeTag, "CENTER", 0, 0)
    typeTagFS:SetJustifyH("CENTER")
    typeTagFS:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
    if panel and panel.Reface then panel:Reface(typeTagFS, 9.5, "") end
    typeTag.label = typeTagFS
    row.typeTag = typeTag

    row.pve = OPT.MakeFlatOrLegacyEditBox(row, 120, 20)
    row.pvp = OPT.MakeFlatOrLegacyEditBox(row, 120, 20)

    -- Expanded Healer sub-row elements
    local healerDiv = row:CreateTexture(nil, "ARTWORK")
    healerDiv:SetHeight(1)
    healerDiv:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -OPT.ROW_H)
    healerDiv:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -OPT.ROW_H)
    healerDiv:SetColorTexture(1, 1, 1, 0.07)
    healerDiv:Hide()
    row.healerDiv = healerDiv

    local healerSubIcon = row:CreateTexture(nil, "ARTWORK")
    healerSubIcon:SetSize(14, 14)
    OPT.ApplyHealerIcon(healerSubIcon)
    healerSubIcon:Hide()
    row.healerSubIcon = healerSubIcon

    row.healerLabel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.healerLabel:SetJustifyH("LEFT")
    row.healerLabel:SetWordWrap(false)
    row.healerLabel:SetText(L["Healer spec override"] or "Healer spec override")
    if panel and panel.Reface then panel:Reface(row.healerLabel, 11, "") end
    local function PaintHealerLabel(r, g, b)
        local tiers = OPT.GetAccentTiers(r, g, b)
        row.healerLabel:SetTextColor(tiers.accentText[1], tiers.accentText[2], tiers.accentText[3], 1)
    end
    if panel and panel.TrackColor then
        panel:TrackColor(PaintHealerLabel)
    elseif panel and panel.Track then
        panel:Track(row.healerLabel, "fs", 1)
    end
    PaintHealerLabel(GetClassTheme())
    row.healerLabel:Hide()

    row.healerPve = OPT.MakeFlatOrLegacyEditBox(row, 120, 20)
    row.healerPvp = OPT.MakeFlatOrLegacyEditBox(row, 120, 20)
    row.healerPve:Hide()
    row.healerPvp:Hide()

    -- Quiet nem-kit close-x delete button (turns muted red ONLY on hover)
    row.remove = OPT.MakeFlatOrLegacyButton(row, {
        text     = "",
        icon     = "close-x",
        iconSize = 9,
        width    = 22,
        height   = 20,
        variant  = "danger",
        tooltip  = L["Remove swap target"] or "Remove swap target",
    })

    T.rows[i] = row
    return row
end

local function RepaintValue(box, value)
    box:SetText("")
    box:SetText(tostring(value or ""))
    -- SetText leaves the cursor at the end, which scrolls the box and hides the start of
    -- the value whenever the text is wider than the box, as the wider locale fonts are.
    box:SetCursorPosition(0)
end

function OPT.UpdateSwapsSummary(T, targets)
    if not targets then return end
    local enabledCount = 0
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled then
            enabledCount = enabledCount + 1
        end
    end
    if panel and panel.SetTabBadge then
        panel:SetTabBadge(1, #targets)
    end
    if T and T.enabledSummary then
        T.enabledSummary:SetText(string_format(
            L["%d of %d enabled"] or "%d of %d enabled", enabledCount, #targets))
    end
end

function OPT.TargetMatchesFilter(t, query)
    if not query or query == "" then return true end
    local q = query:lower()
    local rawLabel = (t.label or t.name or ""):lower()
    if rawLabel:find(q, 1, true) then return true end
    local locLabel = t.label and L[t.label] and tostring(L[t.label]):lower() or ""
    if locLabel ~= "" and locLabel:find(q, 1, true) then return true end
    if (t.type or ""):lower():find(q, 1, true) then return true end
    if OPT.TypeBadgeLabel(t.type):lower():find(q, 1, true) then return true end
    if t.cvar and t.cvar:lower():find(q, 1, true) then return true end
    if t.sv and t.sv:lower():find(q, 1, true) then return true end
    if t.path and t.path:lower():find(q, 1, true) then return true end
    return false
end

-- M4: Lightweight machined quick-pick menu for Swaps value boxes (right-click or chevron).
function OPT.ShowValueQuickPicker(anchor, choices, onPick)
    if not (anchor and type(choices) == "table" and #choices > 0 and CreateFrame) then return end
    local menu = OPT._quickPickMenu
    local PAL = OPT.GetPalette()
    if not menu then
        menu = CreateFrame("Frame", "NemUISwapQuickPickMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        OPT.ApplyFlatBox(menu, PAL.BG_CHROME or { 0.063, 0.090, 0.141, 0.98 }, 1, 1, 1, 0.16)
        menu.items = {}
        menu:SetScript("OnHide", function(self)
            if self.catcher then self.catcher:Hide() end
        end)
        local catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("DIALOG")
        catcher:SetScript("OnClick", function() menu:Hide() end)
        catcher:Hide()
        menu.catcher = catcher
        OPT._quickPickMenu = menu
    end
    for _, b in ipairs(menu.items) do b:Hide() end

    local cr, cg, cb = GetClassTheme()
    local rowH = 22
    local maxShown = math_min(#choices, 14)
    local w = math_max(148, (anchor.GetWidth and anchor:GetWidth() or 120) + 18)
    menu:SetSize(w, maxShown * rowH + 8)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)

    for i = 1, maxShown do
        local choice = choices[i]
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(rowH)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(b)
            hl:SetColorTexture(1, 1, 1, 0.10)
            b.hl = hl
            local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", b, "LEFT", 8, 0)
            fs:SetPoint("RIGHT", b, "RIGHT", -8, 0)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            if panel and panel.Reface then panel:Reface(fs, 11, "") end
            b.label = fs
            menu.items[i] = b
        end
        b.hl:SetColorTexture(cr, cg, cb, 0.22)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * rowH)
        b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -4 - (i - 1) * rowH)
        b.label:SetText(tostring(choice))
        b:SetScript("OnClick", function()
            menu:Hide()
            if onPick then onPick(choice) end
        end)
        b:Show()
    end
    if menu.catcher then menu.catcher:Show() end
    menu:Show()
end

local HEALTH_DOT_COLORS = {
    ok      = { 0.20, 0.90, 0.50, 0.95 },
    drift   = { 1.00, 0.72, 0.20, 0.95 },
    missing = { 1.00, 0.35, 0.35, 0.95 },
    neutral = { 0.40, 0.46, 0.56, 0.45 },
}

local function PaintRowHealth(row, t)
    if not (row and row.statusDot and row.statusHit) then return end
    local status, detail = OPT.EvaluateTargetHealth(t)
    local c = HEALTH_DOT_COLORS[status] or HEALTH_DOT_COLORS.neutral
    row.statusDot:SetColorTexture(c[1], c[2], c[3], c[4])
    row.statusHit._healthStatus = status
    row.statusHit._healthDetail = detail
    if status == "missing" then
        row.statusHit._healthTitle = L["Missing Target"] or "Missing Target"
    elseif status == "drift" then
        row.statusHit._healthTitle = L["Drifted From Active Mode"] or "Drifted From Active Mode"
    else
        row.statusHit._healthTitle = L["Target Valid"] or "Target Valid"
    end
end

local function WireQuickPickBox(box, row, t, setter)
    if not box then return end
    local choices = OPT.GetTargetValueChoices(t)
    local hasChoices = type(choices) == "table" and #choices > 0
    if box.SetScript then
        box:SetScript("OnMouseUp", function(self, btn)
            if btn ~= "RightButton" then return end
            local list = OPT.GetTargetValueChoices(t)
            if type(list) == "table" and #list > 0 then
                OPT.ShowValueQuickPicker(self, list, function(val)
                    RepaintValue(self, val)
                    setter(val)
                    NUS:MarkConfigurationDirty()
                    PaintRowHealth(row, t)
                end)
            end
        end)
    end
    local pickBtn = rawget(box, "_pickBtn")
    if not pickBtn and CreateFrame then
        local pb = CreateFrame("Button", nil, box)
        pb:SetSize(14, 16)
        pb:SetPoint("RIGHT", box, "RIGHT", -2, 0)
        local pfs = pb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pfs:SetPoint("CENTER", pb, "CENTER", 0, 0)
        pfs:SetText("v")
        pfs:SetTextColor(0.62, 0.70, 0.80, 0.85)
        pb.label = pfs
        box._pickBtn = pb
        pickBtn = pb
    end
    if type(pickBtn) == "table" then
        pickBtn:SetShown(hasChoices)
        if hasChoices then
            pickBtn:SetScript("OnClick", function()
                local list = OPT.GetTargetValueChoices(t)
                if type(list) == "table" and #list > 0 then
                    OPT.ShowValueQuickPicker(box, list, function(val)
                        RepaintValue(box, val)
                        setter(val)
                        NUS:MarkConfigurationDirty()
                        PaintRowHealth(row, t)
                    end)
                end
            end)
        end
    end
end

local function WireRow(row, t, layout, isAlt)
    local PAL = OPT.GetPalette()
    local baseBg = isAlt and (PAL.BG_ROW_ALT or PAL.BG_RAISED or PAL.BG_ROW) or (PAL.BG_RAISED or PAL.BG_ROW)
    row._baseBg = baseBg
    local pf = rawget(row, "_plateFill")
    if pf and pf.SetColorTexture then
        pf:SetColorTexture(baseBg[1], baseBg[2], baseBg[3], baseBg[4] or 1)
    elseif row.SetBackdropColor then
        row:SetBackdropColor(baseBg[1], baseBg[2], baseBg[3], baseBg[4] or 1)
    end
    if row.SetAlpha then
        row:SetAlpha(t.enabled and 1 or 0.55)
    end

    row.check:SetChecked(t.enabled and true or false)
    if row.check.Refresh then row.check:Refresh() end
    row.check:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        t.enabled = on
        if row.SetAlpha then row:SetAlpha(on and 1 or 0.55) end
        if panel and panel.RefreshTheme then panel:RefreshTheme() end
        OPT.UpdateSwapsSummary(TABS.swaps, NUS:GetTargets())
        NUS:MarkConfigurationDirty()
    end)

    local healerEnabled = t.healerOverride and t.healerOverride.enabled or false
    row.healerCheck:SetChecked(healerEnabled)
    if row.SyncHealerVisual then row.SyncHealerVisual(false) end
    row.healerCheck:SetScript("OnClick", function(self)
        if self:GetChecked() then
            if not t.healerOverride then t.healerOverride = { enabled = true, pve = "", pvp = "" } end
            t.healerOverride.enabled = true
        elseif t.healerOverride then
            t.healerOverride.enabled = false
        end
        NUS:MarkConfigurationDirty()
        Refresh()
    end)

    -- Shown translated, but only ever shown: the saved label itself is left exactly as it
    -- was typed, since that is what the migration in MigrateTargets matches on. A label with
    -- no translation, which is any label the user wrote themselves, comes back unchanged.
    row.label:SetText(t.label and L[t.label] or t.label)
    if row.typeTag and row.typeTag.label then
        row.typeTag.label:SetText(OPT.TypeBadgeLabel(t.type))
        row.typeTag:SetWidth(OPT.TYPE_BADGE_W)
    end

    row.pve:SetScript("OnTextChanged", nil)
    RepaintValue(row.pve, t.pve)
    row.pve:SetScript("OnTextChanged", function(self, userInput)
        if userInput == false then return end
        local val = self:GetText()
        if val == tostring(t.pve or "") then return end
        t.pve = val
        NUS:MarkConfigurationDirty()
        PaintRowHealth(row, t)
    end)
    WireQuickPickBox(row.pve, row, t, function(v) t.pve = v end)

    row.pvp:SetScript("OnTextChanged", nil)
    RepaintValue(row.pvp, t.pvp)
    row.pvp:SetScript("OnTextChanged", function(self, userInput)
        if userInput == false then return end
        local val = self:GetText()
        if val == tostring(t.pvp or "") then return end
        t.pvp = val
        NUS:MarkConfigurationDirty()
        PaintRowHealth(row, t)
    end)
    WireQuickPickBox(row.pvp, row, t, function(v) t.pvp = v end)

    row.healerPve:SetScript("OnTextChanged", nil)
    row.healerPvp:SetScript("OnTextChanged", nil)
    if healerEnabled then
        RepaintValue(row.healerPve, t.healerOverride.pve)
        RepaintValue(row.healerPvp, t.healerOverride.pvp)
        row.healerPve:SetScript("OnTextChanged", function(self, userInput)
            if userInput == false then return end
            local val = self:GetText()
            if val == tostring(t.healerOverride.pve or "") then return end
            t.healerOverride.pve = val
            NUS:MarkConfigurationDirty()
            PaintRowHealth(row, t)
        end)
        row.healerPvp:SetScript("OnTextChanged", function(self, userInput)
            if userInput == false then return end
            local val = self:GetText()
            if val == tostring(t.healerOverride.pvp or "") then return end
            t.healerOverride.pvp = val
            NUS:MarkConfigurationDirty()
            PaintRowHealth(row, t)
        end)
        WireQuickPickBox(row.healerPve, row, t, function(v) t.healerOverride.pve = v end)
        WireQuickPickBox(row.healerPvp, row, t, function(v) t.healerOverride.pvp = v end)
    else
        RepaintValue(row.healerPve, "")
        RepaintValue(row.healerPvp, "")
    end
    PaintRowHealth(row, t)
    if row.healerDiv then row.healerDiv:SetShown(healerEnabled) end
    if row.healerSubIcon then row.healerSubIcon:SetShown(healerEnabled) end
    row.healerLabel:SetShown(healerEnabled)
    row.healerPve:SetShown(healerEnabled)
    row.healerPvp:SetShown(healerEnabled)

    OPT.LayoutRow(row, layout, healerEnabled)

    -- Filtered rows must remove by identity, not their visible index.
    row.remove:SetScript("OnClick", function()
        local targets = NUS:GetTargets()
        if type(targets) == "table" then
            for idx, x in ipairs(targets) do
                if x == t then
                    table.remove(targets, idx)
                    NUS:MarkConfigurationDirty()
                    break
                end
            end
        end
        Refresh()
    end)
end

local function RefreshList(tabKey)
    local T = TABS[tabKey]
    local targets = NUS:GetTargets()
    if not (T and type(targets) == "table") then return end

    OPT.UpdateSwapsSummary(T, targets)

    for _, r in ipairs(T.rows) do r:Hide() end
    for _, s in ipairs(T.sections) do s:Hide() end
    if T.columnHeader then T.columnHeader:Hide() end

    local layout = OPT.ComputeSwapsLayout(T.content)
    local query = (OPT.swapFilterText or ""):match("^%s*(.-)%s*$") or ""
    local cardHost = T.tableCard or T.content
    local cy = -6
    local rowIdx = 0

    -- Count visible rows first so we only show the single top column header when rows exist
    local hasAny = false
    for _, grp in ipairs(OPT.TAB_GROUPS[tabKey]) do
        for _, t in ipairs(targets) do
            if grp.types[t.type] and OPT.TargetMatchesFilter(t, query) then
                hasAny = true
                break
            end
        end
        if hasAny then break end
    end

    if hasAny and T.columnHeader then
        OPT.LayoutColumnHeader(T.columnHeader, layout)
        T.columnHeader:ClearAllPoints()
        T.columnHeader:SetPoint("TOPLEFT", cardHost, "TOPLEFT", 8, cy)
        T.columnHeader:Show()
        cy = cy - OPT.COL_HEADER_H - 4
    end

    local visibleGroups = 0
    for gi, grp in ipairs(OPT.TAB_GROUPS[tabKey]) do
        local opened = false
        local groupRowIdx = 0
        for _, t in ipairs(targets) do
            if grp.types[t.type] and OPT.TargetMatchesFilter(t, query) then
                if not opened then
                    opened = true
                    visibleGroups = visibleGroups + 1
                    local sec = T.sections[gi]
                    if sec then
                        if visibleGroups > 1 then cy = cy - OPT.GROUP_GAP end
                        sec:ClearAllPoints()
                        sec:SetPoint("TOPLEFT",  cardHost, "TOPLEFT",  8, cy)
                        sec:SetPoint("TOPRIGHT", cardHost, "TOPRIGHT", -8, cy)
                        sec:Show()
                        cy = cy - OPT.SEC_AFTER - 2
                    end
                end
                rowIdx = rowIdx + 1
                groupRowIdx = groupRowIdx + 1
                local row = GetRow(tabKey, rowIdx)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", cardHost, "TOPLEFT", 8, cy)
                row:Show()
                WireRow(row, t, layout, (groupRowIdx % 2) == 0)
                cy = cy - OPT.ROW_H - (t.healerOverride and t.healerOverride.enabled and OPT.HEALER_ROW_H or 0) - OPT.ROW_GAP
            end
        end
    end

    local totalY = T.rowsTop
    if T.tableCard then
        if rowIdx > 0 then
            local cardH = (-cy) + 8
            T.tableCard:SetSize(layout.availW, cardH)
            T.tableCard:ClearAllPoints()
            T.tableCard:SetPoint("TOPLEFT", T.content, "TOPLEFT", OPT.ROW_LEFT, T.rowsTop)
            T.tableCard:Show()
            totalY = T.rowsTop - cardH
        else
            T.tableCard:Hide()
        end
    else
        totalY = T.rowsTop + cy
    end

    if T.emptyFilterFS then
        if rowIdx == 0 and query ~= "" then
            T.emptyFilterFS:ClearAllPoints()
            T.emptyFilterFS:SetPoint("TOPLEFT", T.content, "TOPLEFT", OPT.ROW_LEFT + 8, totalY - 10)
            T.emptyFilterFS:Show()
            totalY = totalY - 34
        else
            T.emptyFilterFS:Hide()
        end
    end

    T.scroll:SetContentHeight(-totalY + OPT.BOTTOM_PAD)
end

local prefCheckboxes = {}
local restoreBackupBtn
local function RefreshRestoreButton()
    if not restoreBackupBtn then return end
    local summary = ns.GetBackupSummary and ns.GetBackupSummary()
    local hasBackup = type(summary) == "table" and summary.hasBackup == true
    if restoreBackupBtn.SetEnabled then restoreBackupBtn:SetEnabled(hasBackup) end
    if restoreBackupBtn.SetAlpha then restoreBackupBtn:SetAlpha(hasBackup and 1 or 0.45) end
end

local function RefreshPrefs()
    local prefs = ns.GetPrefs()
    for key, cb in pairs(prefCheckboxes) do
        if key == "showMinimap" then
            cb:SetChecked(not (NUS.sv and NUS.sv.minimap and NUS.sv.minimap.hide))
        else
            cb:SetChecked(prefs[key] and true or false)
        end
        if cb.Refresh then cb:Refresh() end
    end
    if OPT.quickMinimapSwitch and OPT.quickMinimapSwitch.Refresh then
        OPT.quickMinimapSwitch:Refresh()
    end
    if ns.RefreshMasqueUI then
        ns.RefreshMasqueUI()
    end
end

function OPT.UpdateModeBadge()
    if not (panel and panel.SetSpecBadge) then return end
    local mode = NUS.db and NUS.db.currentMode
    local modeLabel = mode == "pve" and "PvE"
        or (mode == "pvp" and "PvP" or (L["Not set"] or "Not set"))
    local profName = NUS.profiles and NUS.profiles.ActiveName and NUS.profiles:ActiveName() or "Default"
    panel:SetSpecBadge(string_format("%s: %s · %s", L["Mode"] or "Mode", modeLabel, profName))
end

Refresh = function()
    if not panel then return end
    if not (ns.GetDB() and NUS:GetTargets()) then return end
    OPT.UpdateModeBadge()
    RefreshList("swaps")
    RefreshPrefs()
    RefreshRestoreButton()
    if panel.RefreshTheme then panel:RefreshTheme() end
    NUS:RefreshApplyButtons()
end


function NUS:RefreshOptions()
    if Refresh then Refresh() end
end

function NUS:BuildOptionsPanel()
    if panel or not UI then return end

    local PAL = OPT.GetPalette()
    local guideRelayout

    OPT.RelayoutPanel = function()
        if not panel then return end
        if TABS.swaps and NUS:GetTargets() then
            RefreshList("swaps")
        end
        if guideRelayout then guideRelayout() end
    end

    panel = UI:CreatePanel({
        floating        = true,
        frameName       = "NemUISwapOptionsPanel",
        name            = "Nem: UI Swap",
        title           = "Nem: UI Swap",
        version         = ns.version,
        slashHint       = "/nemui",
        emblemFrame     = "Interface\\AddOns\\NemUISwap\\Media\\emblem-frame",
        emblemMark      = "Interface\\AddOns\\NemUISwap\\Media\\emblem-mark",
        logo            = "Interface\\AddOns\\NemUISwap\\Media\\logo",
        width           = 880,
        height          = 600,
        description     = L["One-command PvE / PvP interface swap. Type /nemui to open this panel."],
        stubDescription = L["One-command PvE / PvP interface swap. Opens in the unified floating dark-slate window matching the Nem addon suite."]
            or "One-command PvE / PvP interface swap. Opens in the unified floating dark-slate window matching the Nem addon suite.",
        openButtonText  = L["Open Configuration Window"] or "Open Configuration Window",
        slashCommands   = {
            { "/nemui",            L["Open options"] or "Open options" },
            { "/NemPvE / /NemPvP", L["Swap mode"] or "Swap mode" },
            { "/nemsetup",         L["UI Setup Wizard"] or "UI Setup Wizard" },
            { "/nemaddons",        L["Addon Manager"] or "Addon Manager" },
        },
        uiFont          = LocaleUIFont,
        theme           = GetClassTheme,
        onResize        = function()
            if OPT.RelayoutPanel then OPT.RelayoutPanel() end
        end,
    })
    NUS.uiPanel = panel
    panel:Register()
    ns.optionsCategoryID = panel.categoryID
    panel.onShow = Refresh

    local footerButtons = {
        { text = L["Apply PvE"], variant = "primary", onClick = function()
            if not NUS:CanApplyMode("pve") then return end
            NUS:ApplyMode("pve", ShouldDirectReload())
        end },
        { text = L["Apply PvP"], variant = "primary", onClick = function()
            if not NUS:CanApplyMode("pvp") then return end
            NUS:ApplyMode("pvp", ShouldDirectReload())
        end },
        { text = L["UI Setup"] or "UI Setup", onClick = function()
            local setupUI = ns.UISetup or ns.NemUISetupUI
            if setupUI then setupUI:Toggle() end
        end },
        { text = L["Addon Manager"], onClick = function() if ns.NemAddonManagerUI then ns.NemAddonManagerUI:Toggle() end end },
    }
    if not (ns.IsForeverClient and ns.IsForeverClient())
        and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Myslot") then
        footerButtons[#footerButtons + 1] = {
            text = L["Open /myslot"] or "Open /myslot",
            onClick = function() ns.OpenMyslotUI() end,
        }
    end
    panel:SetButtons(footerButtons)
    if panel.root then panel.root.buttons = panel.buttons end
    for _, button in ipairs(panel.buttons) do
        if button.GetFontString then panel:Reface(button:GetFontString()) end
    end
    -- M1: Pre-swap live delta tooltips on Apply PvE / Apply PvP footer buttons (out of combat only).
    local function AttachDeltaHover(btn, mode)
        if not (btn and btn.HookScript) then return end
        btn:HookScript("OnEnter", function(self)
            if not GameTooltip or InCombatLockdown() then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            NUS:PopulateSwapDeltaTooltip(GameTooltip, mode, false)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end
    AttachDeltaHover(panel.buttons[1], "pve")
    AttachDeltaHover(panel.buttons[2], "pvp")
    -- Subtle vertical divider separating mode apply CTAs (1-2) from utility actions (3-4)
    if panel.floating and panel.footerBar and panel.LayoutButtons and #panel.buttons >= 3 then
        local footerSep = panel.footerBar:CreateTexture(nil, "ARTWORK")
        footerSep:SetSize(1, 18)
        footerSep:SetColorTexture(1, 1, 1, 0.14)
        panel.footerModeDivider = footerSep

        local baseLayout = panel.LayoutButtons
        panel.LayoutButtons = function(self)
            baseLayout(self)
            local b2 = self.buttons and self.buttons[2]
            local b3 = self.buttons and self.buttons[3]
            if b2 and b3 and self.footerBar then
                footerSep:ClearAllPoints()
                footerSep:SetPoint("LEFT", b2, "RIGHT", 10, 0)
                local prev = footerSep
                local gap = 10
                for idx = 3, #self.buttons do
                    local btn = self.buttons[idx]
                    if btn and (not btn.def or btn.def.align ~= "right") then
                        btn:ClearAllPoints()
                        btn:SetPoint("LEFT", prev, "RIGHT", gap, 0)
                        prev = btn
                        gap = 8
                    end
                end
            end
        end
        panel:LayoutButtons()
    end
    if panel.TrackColor then
        panel:TrackColor(function()
            if NUS.RefreshApplyButtons then NUS:RefreshApplyButtons() end
        end)
    end

    -- Sidebar quick toggle: Minimap Button lives strictly ONCE here (zero duplicate in Settings).
    if panel.AddQuickToggle then
        OPT.quickMinimapSwitch = panel:AddQuickToggle({
            label = L["Minimap Button"] or "Minimap Button",
            get   = function() return not (NUS.sv and NUS.sv.minimap and NUS.sv.minimap.hide) end,
            set   = function(v)
                NUS:SetMinimapHidden(not v)
            end,
        })
    end

    local function BuildQuickCaptureBlock(content)
        local block = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
        block:SetHeight(OPT.CAPTURE_BAR_H)
        local bCard = PAL.BORDER_CARD or { 1, 1, 1, 0.07 }
        local topHLColor = PAL.HIGHLIGHT_TOP or { 1, 1, 1, 0.06 }
        local secTxt = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED
        if UI and UI.ApplyMachinedPlate then
            OPT.ApplyFlatBox(block, { 0, 0, 0, 0 }, 0, 0, 0, 0)
            UI.ApplyMachinedPlate(block, PAL.BG_CARD)
        else
            OPT.ApplyFlatBox(block, PAL.BG_CARD, bCard[1], bCard[2], bCard[3], bCard[4] or 0.07)
            local topHL = block:CreateTexture(nil, "ARTWORK")
            topHL:SetHeight(1)
            topHL:SetPoint("TOPLEFT", block, "TOPLEFT", 1, -1)
            topHL:SetPoint("TOPRIGHT", block, "TOPRIGHT", -1, -1)
            topHL:SetColorTexture(topHLColor[1], topHLColor[2], topHLColor[3], topHLColor[4] or 0.06)
        end

        local btnPvP = OPT.MakeFlatOrLegacyButton(block, {
            text     = L["Capture as PvP"] or "Capture as PvP",
            width    = 126,
            height   = 26,
            fontSize = 11,
            onClick  = function() NUS:RequestCaptureCurrentUIAsMode("pvp") end,
        })
        btnPvP:SetPoint("RIGHT", block, "RIGHT", -10, 0)

        local btnPvE = OPT.MakeFlatOrLegacyButton(block, {
            text     = L["Capture as PvE"] or "Capture as PvE",
            width    = 126,
            height   = 26,
            fontSize = 11,
            onClick  = function() NUS:RequestCaptureCurrentUIAsMode("pve") end,
        })
        btnPvE:SetPoint("RIGHT", btnPvP, "LEFT", -8, 0)

        local titleFS = block:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        titleFS:SetPoint("TOPLEFT", block, "TOPLEFT", 12, -10)
        titleFS:SetPoint("RIGHT", btnPvE, "LEFT", -12, 0)
        titleFS:SetJustifyH("LEFT")
        titleFS:SetWordWrap(false)
        titleFS:SetText(L["Quick Setup — Capture Current UI"] or "Quick Setup — Capture Current UI")
        titleFS:SetTextColor(1, 1, 1, 1)
        panel:Reface(titleFS, 12, "")

        local subFS = block:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        subFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -4)
        subFS:SetPoint("RIGHT", btnPvE, "LEFT", -12, 0)
        subFS:SetJustifyH("LEFT")
        subFS:SetWordWrap(true)
        subFS:SetText(L["Snapshot your active Edit Mode layout, addon profiles, and CVars into either mode"]
            or "Snapshot your active Edit Mode layout, addon profiles, and CVars into either mode")
        subFS:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
        panel:Reface(subFS, 10.5, "")

        return block
    end

    local function BuildPreferencesBlock(content)
        local entries = {
            { key = "confirmReload",        label = L["Confirm before reloading"] or "Confirm before reloading" },
            { key = "quietSwapChat",        label = L["Quiet Swap Chat (use visual toast instead)"] or "Quiet Swap Chat (use visual toast instead)" },
            { key = "promptOnNewAlt",       label = L["Prompt on New Alt (when Nem UI pack is installed)"] or "Prompt on New Alt (when Nem UI pack is installed)" },
            { key = "promptOnRoleChange",   label = L["Prompt on Role Change (Healer override)"] or "Prompt on Role Change (Healer override)" },
            { key = "promptOnInstanceSwap", label = L["Prompt on Instance Entry (wrong PvE/PvP mode)"] or "Prompt on Instance Entry (wrong PvE/PvP mode)" },
            {
                key = "aspectFitUiScale",
                label = L["Aspect-fit UI Scale on narrow screens (16:10 / 3:2)"]
                    or "Aspect-fit UI Scale on narrow screens (16:10 / 3:2)",
                tooltip = L["Automatically adjusts UI Scale on screens narrower than 16:9 (e.g. 0.72 on 16:10 laptops, floor 0.65) so bars and chat never overlap. Unchanged on 16:9, 21:9, and 32:9."]
                    or "Automatically adjusts UI Scale on screens narrower than 16:9 (e.g. 0.72 on 16:10 laptops, floor 0.65) so bars and chat never overlap. Unchanged on 16:9, 21:9, and 32:9.",
            },
        }

        local rowStep = 25
        local bodyH = (#entries * rowStep) + 32
        -- P1: Full-width card body so all 6 preference rows + Preview Toast action stretch cleanly without scrolling
        local card = OPT.MakeFlatOrLegacyCard(content, {
            title  = L["Preferences"] or "Preferences",
            height = 38 + bodyH + 14,
        })
        local fitFn = rawget(card, "FitHeight")
        local cardH = (type(fitFn) == "function" and fitFn(card, bodyH)) or (38 + bodyH + 14)
        local body = card.body
        local raised = PAL.BG_RAISED or PAL.BG_ROW
        local rows = {}

        local py = 0
        for _, item in ipairs(entries) do
            local row = CreateFrame("Frame", nil, body, BackdropTemplateMixin and "BackdropTemplate" or nil)
            row:SetHeight(23)
            row:SetPoint("TOPLEFT",  body, "TOPLEFT",  4, py)
            row:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, py)
            if UI and UI.ApplyMachinedPlate then
                OPT.ApplyFlatBox(row, { 0, 0, 0, 0 }, 0, 0, 0, 0)
                UI.ApplyMachinedPlate(row, raised)
            else
                OPT.ApplyFlatBox(row, raised, 1, 1, 1, 0.06)
            end

            local prefKey = item.key
            local cb
            if panel.ToggleSwitch then
                cb = panel:ToggleSwitch(row, {
                    width  = 32,
                    height = 17,
                    get    = function()
                        if prefKey == "aspectFitUiScale" then
                            return NUS:IsAspectFitUiScaleEnabled()
                        end
                        return ns.GetPrefs()[prefKey] and true or false
                    end,
                    set    = function(checked)
                        ns.GetPrefs()[prefKey] = checked
                        if prefKey == "aspectFitUiScale" then
                            if type(_G.NemUISwapSV) == "table" then
                                _G.NemUISwapSV.aspectFitUiScale = nil
                            end
                            if Refresh then Refresh() end
                        end
                    end,
                })
                cb:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            else
                cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                cb:SetSize(22, 22)
                cb:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                cb:SetScript("OnClick", function(self)
                    local checked = self:GetChecked() and true or false
                    ns.GetPrefs()[prefKey] = checked
                    if prefKey == "aspectFitUiScale" then
                        if type(_G.NemUISwapSV) == "table" then
                            _G.NemUISwapSV.aspectFitUiScale = nil
                        end
                        if Refresh then Refresh() end
                    end
                end)
            end

            if item.tooltip and row.EnableMouse then
                row:EnableMouse(true)
                row:SetScript("OnEnter", function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(item.label, 1, 1, 1, 1, true)
                    GameTooltip:AddLine(item.tooltip, 0.78, 0.84, 0.92, true)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
            end

            local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetPoint("LEFT", row, "LEFT", 10, 0)
            fs:SetPoint("RIGHT", cb, "LEFT", -8, 0)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            fs:SetText(item.label)
            fs:SetTextColor(1, 1, 1, 1)
            panel:Reface(fs, 12, "")

            prefCheckboxes[prefKey] = cb
            rows[#rows + 1] = row
            py = py - rowStep
        end

        -- Designer Spec: Preview Toast button inside Settings -> Preferences
        local previewRow = CreateFrame("Frame", nil, body)
        previewRow:SetHeight(28)
        previewRow:SetPoint("TOPLEFT", body, "TOPLEFT", 4, py - 2)
        previewRow:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, py - 2)

        local previewToastBtn = OPT.MakeFlatOrLegacyButton(previewRow, {
            text     = L["Preview Toast"] or "Preview Toast",
            width    = 136,
            height   = 24,
            fontSize = 11,
            tooltip  = L["Preview the post-reload mode confirmation toast and chime."]
                or "Preview the post-reload mode confirmation toast and chime.",
            onClick  = function()
                OPT._toastPreviewMode = (OPT._toastPreviewMode == "pve") and "pvp" or "pve"
                local mode = OPT._toastPreviewMode
                local targets = NUS:GetTargets() or {}
                local enabledCount = 0
                local layoutName
                for _, t in ipairs(targets) do
                    if type(t) == "table" and t.enabled then
                        enabledCount = enabledCount + 1
                        if t.type == "editmode" and not layoutName then
                            local val = ResolveValue(t, mode)
                            if type(val) == "string" and val ~= "" then layoutName = val end
                        end
                    end
                end
                NUS:ShowSwapToast(mode, {
                    applied = math_max(1, enabledCount),
                    skipped = 0,
                    layout = layoutName or (mode == "pvp" and "NemPvP" or "NemPvE"),
                })
            end,
        })
        previewToastBtn:SetPoint("RIGHT", previewRow, "RIGHT", 0, 0)

        local previewHint = previewRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        previewHint:SetPoint("LEFT", previewRow, "LEFT", 6, 0)
        previewHint:SetPoint("RIGHT", previewToastBtn, "LEFT", -10, 0)
        previewHint:SetJustifyH("LEFT")
        previewHint:SetWordWrap(false)
        local pSec = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED
        previewHint:SetTextColor(pSec[1], pSec[2], pSec[3], 1)
        previewHint:SetText(L["Test the mode-signature swap toast banner"] or "Test the mode-signature swap toast banner")
        panel:Reface(previewHint, 11, "")

        card.previewToastBtn = previewToastBtn
        card.prefRows = rows
        return card, cardH
    end

    local function BuildMasqueBordersBlock(content)
        local bodyH = 62
        local card = OPT.MakeFlatOrLegacyCard(content, {
            title    = L["Masque Borders"] or "Masque Borders",
            subtitle = L["Automatic class-colored Normal borders for Masque"] or "Automatic class-colored Normal borders for Masque",
            height   = 38 + bodyH + 14,
        })
        local fitFn = rawget(card, "FitHeight")
        local cardH = (type(fitFn) == "function" and fitFn(card, bodyH)) or (38 + bodyH + 14)
        local body = card.body
        local raised = PAL.BG_RAISED or PAL.BG_ROW
        local secTxt = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED

        local toggleRow = CreateFrame("Frame", nil, body, BackdropTemplateMixin and "BackdropTemplate" or nil)
        toggleRow:SetHeight(26)
        toggleRow:SetPoint("TOPLEFT",  body, "TOPLEFT",  4, 0)
        toggleRow:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, 0)
        if UI and UI.ApplyMachinedPlate then
            OPT.ApplyFlatBox(toggleRow, { 0, 0, 0, 0 }, 0, 0, 0, 0)
            UI.ApplyMachinedPlate(toggleRow, raised)
        else
            OPT.ApplyFlatBox(toggleRow, raised, 1, 1, 1, 0.06)
        end

        local cb
        if panel.ToggleSwitch then
            cb = panel:ToggleSwitch(toggleRow, {
                width  = 32,
                height = 17,
                get    = function()
                    return ns.GetPrefs().masqueClassColor == true
                end,
                set    = function(checked)
                    if ns.MasqueClassColor then
                        ns.MasqueClassColor:SetEnabled(checked, { silent = true })
                    else
                        ns.GetPrefs().masqueClassColor = checked and true or false
                    end
                end,
            })
            cb:SetPoint("RIGHT", toggleRow, "RIGHT", -8, 0)
        else
            cb = CreateFrame("CheckButton", nil, toggleRow, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("RIGHT", toggleRow, "RIGHT", -6, 0)
            cb:SetScript("OnClick", function(self)
                local checked = self:GetChecked() and true or false
                if ns.MasqueClassColor then
                    ns.MasqueClassColor:SetEnabled(checked, { silent = true })
                else
                    ns.GetPrefs().masqueClassColor = checked
                end
            end)
        end
        prefCheckboxes["masqueClassColor"] = cb

        local toggleFS = toggleRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        toggleFS:SetPoint("LEFT", toggleRow, "LEFT", 10, 0)
        toggleFS:SetPoint("RIGHT", cb, "LEFT", -8, 0)
        toggleFS:SetJustifyH("LEFT")
        toggleFS:SetWordWrap(false)
        toggleFS:SetText(L["Automatic class-colored Masque borders"] or "Automatic class-colored Masque borders")
        toggleFS:SetTextColor(1, 1, 1, 1)
        panel:Reface(toggleFS, 12, "")

        local actionRow = CreateFrame("Frame", nil, body)
        actionRow:SetHeight(28)
        actionRow:SetPoint("TOPLEFT",  body, "TOPLEFT",  4, -32)
        actionRow:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -32)

        local resetBtn = OPT.MakeFlatOrLegacyButton(actionRow, {
            text     = L["Reset Colors + Apply Class Color"] or "Reset Colors + Apply Class Color",
            width    = 222,
            height   = 24,
            fontSize = 11,
            tooltip  = L["Enable class-colored borders, keep your selected Masque skins, clear stale Pushed/Checked/Highlight/Flash color overrides, and color Normal borders immediately without reloading."]
                or "Enable class-colored borders, keep your selected Masque skins, clear stale Pushed/Checked/Highlight/Flash color overrides, and color Normal borders immediately without reloading.",
            onClick  = function()
                if ns.MasqueClassColor then
                    ns.MasqueClassColor:ResetColorsAndApply({ silent = false })
                end
            end,
        })
        resetBtn:SetPoint("RIGHT", actionRow, "RIGHT", 0, 0)

        -- M8: Non-destructive "Apply Now" button beside Reset Colors + Apply Class Color
        local applyBtn = OPT.MakeFlatOrLegacyButton(actionRow, {
            text     = L["Apply Now"] or "Apply Now",
            width    = 96,
            height   = 24,
            fontSize = 11,
            tooltip  = L["Apply your class color to Normal Masque borders without clearing Pushed, Checked, Highlight, or Flash overrides."]
                or "Apply your class color to Normal Masque borders without clearing Pushed, Checked, Highlight, or Flash overrides.",
            onClick  = function()
                if ns.MasqueClassColor then
                    ns.MasqueClassColor:Apply({ silent = false, explicit = true })
                end
            end,
        })
        applyBtn:SetPoint("RIGHT", resetBtn, "LEFT", -8, 0)

        -- M8: Crisp 12x12 live class-color swatch
        local swatchFrame = CreateFrame("Frame", nil, actionRow, BackdropTemplateMixin and "BackdropTemplate" or nil)
        swatchFrame:SetSize(12, 12)
        swatchFrame:SetPoint("LEFT", actionRow, "LEFT", 6, 0)
        OPT.ApplyFlatBox(swatchFrame, { 0.08, 0.11, 0.16, 1 }, 1, 1, 1, 0.28)
        local swatchTex = swatchFrame:CreateTexture(nil, "ARTWORK")
        swatchTex:SetPoint("TOPLEFT", swatchFrame, "TOPLEFT", 1, -1)
        swatchTex:SetPoint("BOTTOMRIGHT", swatchFrame, "BOTTOMRIGHT", -1, 1)
        swatchTex:SetColorTexture(1, 1, 1, 1)

        local statusFS = actionRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        statusFS:SetPoint("LEFT", swatchFrame, "RIGHT", 8, 0)
        statusFS:SetPoint("RIGHT", applyBtn, "LEFT", -10, 0)
        statusFS:SetJustifyH("LEFT")
        statusFS:SetWordWrap(false)
        statusFS:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
        panel:Reface(statusFS, 11, "")

        local function UpdateMasqueStatus()
            local prefs = ns.GetPrefs()
            if cb.SetChecked then cb:SetChecked(prefs.masqueClassColor == true) end
            if cb.Refresh then cb:Refresh() end
            local mcc = ns.MasqueClassColor
            if not mcc or not mcc:IsMasqueLoaded() then
                swatchFrame:Hide()
                statusFS:SetText(L["Masque not loaded"] or "Masque not loaded")
                if resetBtn.SetAlpha then resetBtn:SetAlpha(0.65) end
                if applyBtn.SetAlpha then applyBtn:SetAlpha(0.65) end
                return
            end
            swatchFrame:Show()
            if resetBtn.SetAlpha then resetBtn:SetAlpha(1) end
            if applyBtn.SetAlpha then applyBtn:SetAlpha(1) end
            local st = mcc:GetStatusSummary()
            if st.r and st.g and st.b then
                swatchTex:SetColorTexture(st.r, st.g, st.b, 1)
            end
            local masqueProfile
            local mdb = FindAceDB("MasqueDB")
            if mdb and type(mdb.GetCurrentProfile) == "function" then
                local okProf, pName = pcall(mdb.GetCurrentProfile, mdb)
                if okProf and type(pName) == "string" and pName ~= "" and not IsSecretValue(pName) then
                    masqueProfile = pName
                end
            end
            local skinPart = string_format(
                L["Skin: %s (|cff%s%s|r)"] or "Skin: %s (|cff%s%s|r)",
                st.globalSkin or "Default", st.hex or "FFFFFF", st.classFile or "?")
            if masqueProfile then
                statusFS:SetText(masqueProfile .. " · " .. skinPart)
            else
                statusFS:SetText(skinPart)
            end
        end

        ns.RefreshMasqueUI = function(onlyIfShown)
            if onlyIfShown and panel and panel.root and panel.root.IsShown and not panel.root:IsShown() then
                return
            end
            UpdateMasqueStatus()
        end
        UpdateMasqueStatus()

        card.toggle = cb
        card.swatch = swatchFrame
        card.swatchTex = swatchTex
        card.applyBtn = applyBtn
        card.resetBtn = resetBtn
        card.statusText = statusFS
        return card, cardH
    end

    local function BuildLocalizationBlock(content)
        local card = OPT.MakeFlatOrLegacyCard(content, {
            title    = L["Localization"],
            subtitle = L["Switching language prompts one reload"] or "Switching language prompts one reload",
            height   = 80,
            maxWidth = 560,
        })
        local fitFn = rawget(card, "FitHeight")
        local cardH = (type(fitFn) == "function" and fitFn(card, 28)) or 80
        local body = card.body

        local lbl = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lbl:SetPoint("TOPLEFT", body, "TOPLEFT", 4, -6)
        lbl:SetText(L["Language"])
        lbl:SetTextColor(1, 1, 1, 1)
        panel:Reface(lbl, 12, "")

        local function LangDisplayText()
            local ov = NUS.sv and NUS.sv.localeOverride
            if not ov or ov == "auto" then return L["Auto (client default)"] end
            return L:GetDisplayName(ov)
        end

        local function RequestLocaleChange(key, displayName)
            if InCombatLockdown() then
                print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
                return
            end
            StaticPopup_Show("NEMUISWAP_LANG_RELOAD", displayName, nil, key)
        end

        local langDD = OPT.MakeFlatOrLegacyDropdown(body, {
            name    = "NemUISwapLangDrop",
            width   = 230,
            height  = 24,
            getText = LangDisplayText,
            get     = function()
                local ov = NUS.sv and NUS.sv.localeOverride
                return (not ov or ov == "auto") and "auto" or ov
            end,
            itemsFn = function()
                local out = {
                    { text = L["Auto (client default)"], value = "auto" },
                }
                for _, info in ipairs(L:GetAvailableLocales()) do
                    out[#out + 1] = { text = info.Name, value = info.Key }
                end
                return out
            end,
            onSelect = function(key, _, name)
                RequestLocaleChange(key, name or L["Auto (client default)"])
            end,
        })
        langDD:SetPoint("LEFT", lbl, "RIGHT", 14, 0)
        return card, cardH
    end

    local function BuildColumnHeader(parent)
        local hdr = CreateFrame("Frame", nil, parent)
        hdr:SetSize(OPT.ROW_W, OPT.COL_HEADER_H)
        hdr.cols = {}
        local secTxt = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED

        local function mkCol(key, text, justify, tipTitle, tipBody)
            local col = CreateFrame("Frame", nil, hdr)
            col:SetSize(60, OPT.COL_HEADER_H)
            col:EnableMouse(true)
            col:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(tipTitle)
                GameTooltip:AddLine(tipBody, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            col:SetScript("OnLeave", function() GameTooltip:Hide() end)

            local fs = col:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            fs:SetAllPoints(col)
            fs:SetJustifyH(justify or "LEFT")
            fs:SetJustifyV("MIDDLE")
            fs:SetWordWrap(false)
            fs:SetText(text)
            fs:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
            panel:Reface(fs, 10, "")

            col.label = fs
            hdr.cols[key] = col
            return fs
        end

        hdr.enabled = mkCol(
            "enabled",
            L["On"] or "On",
            "CENTER",
            L["On"] or "On",
            L["Include this setting when swapping between PvE and PvP."]
                or "Include this setting when swapping between PvE and PvP."
        )
        hdr.healer = mkCol(
            "healer",
            L["Healer"] or "Healer",
            "CENTER",
            L["Healer"] or "Healer",
            L["Use separate PvE and PvP values when you are in a healer spec."]
                or "Use separate PvE and PvP values when you are in a healer spec."
        )
        hdr.target = mkCol(
            "target",
            L["Setting"] or "Setting",
            "LEFT",
            L["Setting"] or "Setting",
            L["The addon set, profile, layout, or CVar changed on swap."]
                or "The addon set, profile, layout, or CVar changed on swap."
        )
        hdr.type = mkCol(
            "type",
            L["Type"] or "Type",
            "CENTER",
            L["Type"] or "Type",
            L["How this swap target is applied (Addon Set, Edit Mode, Profile, or CVar)."]
                or "How this swap target is applied (Addon Set, Edit Mode, Profile, or CVar)."
        )
        hdr.pve = mkCol(
            "pve",
            L["PvE value"] or "PvE value",
            "LEFT",
            L["PvE value"] or "PvE value",
            L["Value applied when swapping to PvE."]
                or "Value applied when swapping to PvE."
        )
        hdr.pvp = mkCol(
            "pvp",
            L["PvP value"] or "PvP value",
            "LEFT",
            L["PvP value"] or "PvP value",
            L["Value applied when swapping to PvP."]
                or "Value applied when swapping to PvP."
        )

        local line = hdr:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT",  hdr, "BOTTOMLEFT",  0, 0)
        line:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 0)
        line:SetColorTexture(1, 1, 1, 0.08)

        hdr:Hide()
        return hdr
    end

    local function SetupListTab(tabKey, label, rowsTop)
        local content, tab = panel:AddTab(label)
        -- S2 card container holding the unified single-header swaps table
        local tableCard = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
        local bCard = PAL.BORDER_CARD or { 1, 1, 1, 0.07 }
        local topHLColor = PAL.HIGHLIGHT_TOP or { 1, 1, 1, 0.06 }
        if UI and UI.ApplyMachinedPlate then
            OPT.ApplyFlatBox(tableCard, { 0, 0, 0, 0 }, 0, 0, 0, 0)
            UI.ApplyMachinedPlate(tableCard, PAL.BG_CARD)
        else
            OPT.ApplyFlatBox(tableCard, PAL.BG_CARD, bCard[1], bCard[2], bCard[3], bCard[4] or 0.07)
            local tableTopHL = tableCard:CreateTexture(nil, "ARTWORK")
            tableTopHL:SetHeight(1)
            tableTopHL:SetPoint("TOPLEFT", tableCard, "TOPLEFT", 1, -1)
            tableTopHL:SetPoint("TOPRIGHT", tableCard, "TOPRIGHT", -1, -1)
            tableTopHL:SetColorTexture(topHLColor[1], topHLColor[2], topHLColor[3], topHLColor[4] or 0.06)
        end
        tableCard:Hide()

        local T = {
            content = content,
            tableCard = tableCard,
            scroll = tab.scroll,
            rows = {},
            sections = {},
            columnHeader = BuildColumnHeader(tableCard),
            rowsTop = rowsTop,
        }
        TABS[tabKey] = T
        for _, grp in ipairs(OPT.TAB_GROUPS[tabKey]) do
            local sec = panel:Section(tableCard, L[grp.title])
            sec:Hide()
            T.sections[#T.sections + 1] = sec
        end
        return content, tab, T
    end

    -- Tab 1: Swaps (Quick Capture bar + live filter toolbar + S2 card with single top header)
    local swapsContent, _, swapsTabState = SetupListTab("swaps", L["Swaps"] or "Swaps", OPT.ROWS_TOP_SWAPS)
    local quickCapture = BuildQuickCaptureBlock(swapsContent)
    quickCapture:SetPoint("TOPLEFT",  swapsContent, "TOPLEFT",  OPT.ROW_LEFT, -2)
    quickCapture:SetPoint("TOPRIGHT", swapsContent, "TOPRIGHT", -OPT.ROW_LEFT, -2)
    swapsTabState.quickCapture = quickCapture

    local toolbar = CreateFrame("Frame", nil, swapsContent)
    toolbar:SetHeight(OPT.TOOLBAR_H)
    toolbar:SetPoint("TOPLEFT",  swapsContent, "TOPLEFT",  OPT.ROW_LEFT, -(OPT.CAPTURE_BAR_H + 8))
    toolbar:SetPoint("TOPRIGHT", swapsContent, "TOPRIGHT", -OPT.ROW_LEFT, -(OPT.CAPTURE_BAR_H + 8))

    -- M8: Flat recessed search input with leading 12x12 search glyph + clear button
    local filterBox
    if panel and panel.CreateSearchBox then
        filterBox = panel:CreateSearchBox(toolbar, {
            width         = 220,
            height        = 24,
            placeholder   = L["Filter swap targets..."] or "Filter swap targets...",
            onTextChanged = function(_, txt)
                OPT.swapFilterText = txt or ""
                RefreshList("swaps")
            end,
        })
    else
        filterBox = OPT.MakeFlatOrLegacyEditBox(toolbar, 220, 24, {
            placeholder   = L["Filter swap targets..."] or "Filter swap targets...",
            searchIcon    = true,
            clearButton   = true,
            onTextChanged = function(_, txt)
                OPT.swapFilterText = txt or ""
                RefreshList("swaps")
            end,
        })
    end
    filterBox:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
    swapsTabState.filterBox = filterBox

    local enabledSummary = toolbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    enabledSummary:SetPoint("RIGHT", toolbar, "RIGHT", -2, 0)
    enabledSummary:SetJustifyH("RIGHT")
    local secTxt = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED
    enabledSummary:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
    panel:Reface(enabledSummary, 11, "")
    swapsTabState.enabledSummary = enabledSummary

    local emptyFilterFS = swapsContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    emptyFilterFS:SetTextColor(secTxt[1], secTxt[2], secTxt[3], 1)
    emptyFilterFS:SetText(L["No swap targets match that filter."] or "No swap targets match that filter.")
    panel:Reface(emptyFilterFS, 11, "")
    emptyFilterFS:Hide()
    swapsTabState.emptyFilterFS = emptyFilterFS

    -- Tab 2: Add Swap (bounded 560px S2 card; Common CVars / Find addon above populated fields)
    local addContent, addTab = panel:AddTab(L["Add Swap"] or "Add Swap")
    local addCard = OPT.MakeFlatOrLegacyCard(addContent, {
        title    = L["Define a Swap Target"],
        subtitle = L["Adds directly to your Swaps list"] or "Adds directly to your Swaps list",
        height   = 338,
        maxWidth = 560,
    })
    addCard:SetPoint("TOPLEFT", addContent, "TOPLEFT", 0, -2)
    local addBody = addCard.body

    local FORM_LABEL_W = 148
    local FORM_INPUT_X = 4 + FORM_LABEL_W
    local FORM_W       = 300

    local function rowLabel(text, y)
        local l = addBody:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("TOPLEFT", addBody, "TOPLEFT", 4, y - 4)
        l:SetWidth(FORM_LABEL_W - 10)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        l:SetText(text)
        l:SetTextColor(1, 1, 1, 1)
        panel:Reface(l, 12, "")
        return l
    end
    local function formBox(w, y)
        local b = OPT.MakeFlatOrLegacyEditBox(addBody, w, 24, { placeholder = " " })
        b:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, y)
        if not b.SetPlaceholder then
            b.SetPlaceholder = function(_, text)
                if b.placeholderFS then
                    b.placeholderFS:SetText(text or "")
                    local txt = b:GetText()
                    b.placeholderFS:SetShown((text or "") ~= "" and (not txt or txt == ""))
                end
            end
        end
        b:SetPlaceholder("")
        return b
    end

    local ApplyTypeToForm
    local formSV          -- saved-variable global behind the current acedb pick
    local findDD
    local cvarDD
    local cvarPresetKey, cvarPresetPve, cvarPresetPvp
    local settingCVarPreset = false
    local function ClearCVarPreset()
        cvarPresetKey, cvarPresetPve, cvarPresetPvp = nil, nil, nil
    end

    local function TypeText()
        local m = OPT.TYPE_META[addType]
        return m and L[m.dropdown] or addType
    end
    local typeDD = OPT.MakeFlatOrLegacyDropdown(addBody, {
        width   = FORM_W,
        height  = 24,
        get     = function() return addType end,
        getText = TypeText,
        itemsFn = function()
            local out = {}
            for _, key in ipairs(OPT.TYPE_ORDER) do
                out[#out + 1] = { text = L[OPT.TYPE_META[key].dropdown], value = key }
            end
            return out
        end,
        onSelect = function(key)
            addType = key
            ApplyTypeToForm(key)
        end,
    })
    typeDD:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, -4)
    rowLabel(L["Swap Type"] or "Swap Type", -4)

    -- Preset / Auto-detect helper row directly UNDER Swap Type (ABOVE fields it populates)
    local helperLabelFS = rowLabel(L["Common CVars"] or "Common CVars", -42)
    local cvarByKey = {}
    local cvarItems = {}
    for _, group in ipairs(OPT.COMMON_CVARS) do
        cvarItems[#cvarItems + 1] = { header = true, text = L[group.name] }
        for _, e in ipairs(group.entries) do
            cvarByKey[e.cvar] = e
            cvarItems[#cvarItems + 1] = {
                text  = L[e.label],
                value = e.cvar,
            }
        end
    end

    local labelBox = formBox(FORM_W, -80)
    local labelRowFS = rowLabel(L["Setting Label"], -80)

    local keyBox = formBox(FORM_W, -118)
    local keyLabelFS = rowLabel(L["CVar"], -118)
    keyBox:HookScript("OnTextChanged", function()
        if not settingCVarPreset then ClearCVarPreset() end
    end)

    local pveBox = formBox(188, -156)
    local pveRowFS = rowLabel(L["PvE Value"], -156)
    local pvpBox = formBox(188, -194)
    local pvpRowFS = rowLabel(L["PvP Value"], -194)

    local function captureButton(box)
        local b = OPT.MakeFlatOrLegacyButton(addBody, {
            text     = L["Use current"],
            width    = 102,
            height   = 24,
            fontSize = 11,
            onClick  = function()
                local v = CaptureCurrent(addType, addType == "acedb" and formSV or keyBox:GetText())
                if v ~= nil and v ~= "" then
                    box:SetText(tostring(v))
                else
                    print(ns.prefix .. string_format(L["nothing to capture for a %s target right now."], addType))
                end
            end,
        })
        b:SetPoint("LEFT", box, "RIGHT", 10, 0)
        return b
    end
    captureButton(pveBox)
    captureButton(pvpBox)

    local selectPh = L["Select…"] or "Select…"

    cvarDD = OPT.MakeFlatOrLegacyDropdown(addBody, {
        width           = FORM_W,
        height          = 24,
        placeholder     = selectPh,
        keepPlaceholder = false,
        items           = cvarItems,
        onSelect        = function(cvarKey)
            local e = cvarByKey[cvarKey]
            if not e then return end
            settingCVarPreset = true
            keyBox:SetText(e.cvar)
            settingCVarPreset = false
            if labelBox:GetText() == "" then labelBox:SetText(L[e.label]) end
            pveBox:SetText(""); pveBox:SetPlaceholder(string_format(L["e.g. %s"], e.pve))
            pvpBox:SetText(""); pvpBox:SetPlaceholder(string_format(L["e.g. %s"], e.pvp))
            cvarPresetKey, cvarPresetPve, cvarPresetPvp = e.cvar, e.pve, e.pvp
            cvarDD:SetDefaultText(L[e.label])
        end,
    })
    cvarDD:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, -42)

    local function SwitchFormType(ttype)
        if addType == ttype then return end
        addType = ttype
        typeDD:SetDefaultText(TypeText())
        typeDD:GenerateMenu()
        ApplyTypeToForm(ttype)
    end

    -- Fills the form from one detected database. An "adapter" hit moves the form to its
    -- own target type, because for those a saved-variable path is not the mechanism.
    local function UseDetectedProfile(hit, title)
        if hit.confidence == "acedb" then
            SwitchFormType("acedb")
            formSV = hit.db
        elseif hit.confidence == "adapter" then
            SwitchFormType(hit.targetType)
        else
            SwitchFormType("global")
            -- Only a derived path goes in. "DBName." would resolve to the key "" and
            -- write junk into that addon's saved variables.
            keyBox:SetText(hit.path or "")
        end
        if labelBox:GetText() == "" then labelBox:SetText(title) end
        local profs = hit.profiles or PS.ProfileNamesIn(hit.container)
        pveBox:SetPlaceholder(profs[1] and string_format(L["e.g. %s"], profs[1]) or L[OPT.TYPE_META.global.ph.pve])
        pvpBox:SetPlaceholder(profs[2] and string_format(L["e.g. %s"], profs[2]) or L[OPT.TYPE_META.global.ph.pvp])
        findDD:SetDefaultText(title)
        print(ns.prefix .. string_format(L["%s profiles: %s"], hit.db,
            profs[1] and table.concat(profs, ", ") or L["(none saved yet)"]))
        if hit.confidence == "unknown" then
            print(ns.prefix .. string_format(L["%s uses a profile format this addon does not know; test the swap before relying on it."], hit.db))
        end
        if not hit.path and hit.confidence ~= "adapter" and hit.confidence ~= "acedb" then
            print(ns.prefix .. string_format(L["no active-profile key found in %s; finish the path by hand."], hit.db))
        end
    end

    local findLookup = {}
    findDD = OPT.MakeFlatOrLegacyDropdown(addBody, {
        width           = FORM_W,
        height          = 24,
        placeholder     = selectPh,
        keepPlaceholder = false,
        itemsFn         = function()
            wipe(findLookup)
            local items = {}
            local detected = PS.DetectProfileAddons()
            local owners = PS.SavedVariableOwners()
            local unloaded = PS.UnloadedProfileCandidates(owners, detected)

            local function TitleFor(dbName)
                local info = owners[dbName]
                return info and string_format("%s (%s)", info.plainTitle, dbName) or dbName
            end

            local recognised, unknown = 0, {}
            for _, hit in ipairs(detected) do
                if hit.confidence == "unknown" then
                    unknown[#unknown + 1] = hit
                else
                    recognised = recognised + 1
                    local title = TitleFor(hit.db)
                    local key = "rec:" .. hit.db
                    findLookup[key] = { kind = "hit", hit = hit, title = title }
                    items[#items + 1] = { text = title, value = key }
                end
            end

            if #unknown > 0 then
                items[#items + 1] = { header = true, text = L["Other profile addons"] or "Other profile addons" }
                for _, hit in ipairs(unknown) do
                    local title = TitleFor(hit.db)
                    local key = "unk:" .. hit.db
                    findLookup[key] = { kind = "hit", hit = hit, title = title }
                    items[#items + 1] = { text = title, value = key }
                end
            end

            if #unloaded > 0 then
                items[#items + 1] = { header = true, text = L["Installed, not loaded"] or "Installed, not loaded" }
                for _, entry in ipairs(unloaded) do
                    local title = string_format("%s (%s)", entry.info.plainTitle, entry.db)
                    local key = "unl:" .. entry.db
                    findLookup[key] = { kind = "unloaded", entry = entry, title = title }
                    items[#items + 1] = { text = title, value = key }
                end
            end

            if recognised == 0 and #unknown == 0 and #unloaded == 0 then
                items[#items + 1] = { text = L["(none detected)"] or "(none detected)", value = "__none__" }
            end
            return items
        end,
        onSelect = function(key)
            local rec = findLookup[key]
            if not rec then return end
            if rec.kind == "hit" then
                UseDetectedProfile(rec.hit, rec.title)
            elseif rec.kind == "unloaded" then
                print(ns.prefix .. string_format(
                    L["%s has not loaded, so its profiles cannot be read. Enable it, reload, then look again."],
                    rec.entry.info.plainTitle))
            end
        end,
    })
    findDD:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, -42)

    local addBtn = OPT.MakeFlatOrLegacyButton(addBody, {
        text     = L["Add Swap"] or "Add Swap",
        width    = 128,
        height   = 26,
        variant  = "primary",
        fontSize = 11.5,
        onClick  = function()
            local targets = NUS:GetTargets()
            if type(targets) ~= "table" then return end
            local label, key = labelBox:GetText(), keyBox:GetText()
            local pve, pvp = pveBox:GetText(), pvpBox:GetText()
            if addType == "cvar" then
                pve, pvp = NUS:ResolveCVarPreset(key, pve, pvp,
                    cvarPresetKey, cvarPresetPve, cvarPresetPvp)
            end
            local t = { type = addType, enabled = true, pve = pve, pvp = pvp }
            if addType == "cvar" then
                t.cvar = key
                t.label = (label ~= "" and label) or key
            elseif addType == "global" then
                t.path = key
                t.label = (label ~= "" and label) or key
            elseif addType == "addonSet" then
                t.label = (label ~= "" and label) or "Addon Set"
            elseif addType == "sam" then
                t.label = (label ~= "" and label) or "SimpleAddonManager"
            elseif addType == "editmode" then
                t.label = (label ~= "" and label) or "Edit Mode Layout"
            elseif addType == "miniauras" then
                t.label = (label ~= "" and label) or "MiniAuras"
            elseif addType == "acedb" then
                if not formSV then
                    print(ns.prefix .. L["pick an addon from Find addon first."])
                    return
                end
                t.sv = formSV
                t.label = (label ~= "" and label) or formSV
            end
            if (t.type == "cvar" or t.type == "global") and key == "" then
                print(ns.prefix .. (t.type == "cvar" and L["a CVar target needs a CVar name."]
                    or L["an Addon profile target needs a saved-variable path."]))
                return
            end
            table.insert(targets, t)
            NUS:MarkConfigurationDirty()
            labelBox:SetText(""); keyBox:SetText(""); pveBox:SetText(""); pvpBox:SetText("")
            ClearCVarPreset()
            ApplyTypeToForm(addType)
            Refresh()
            print(ns.prefix .. string_format(L["added |cffffd100%s|r — see the %s tab."],
                t.label, L["Swaps"] or "Swaps"))
        end,
    })
    addBtn:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, -238)
    local addFS = addBtn.GetFontString and addBtn:GetFontString() or addBtn.label
    if addFS and addFS.GetStringWidth then
        addBtn:SetWidth(math_max(128, addFS:GetStringWidth() + 26))
    end

    ApplyTypeToForm = function(ttype)
        local m = OPT.TYPE_META[ttype]
        if not m then return end
        if ttype ~= "cvar" then ClearCVarPreset() end
        keyLabelFS:SetText(L[m.keyLabel])
        local kc = m.keyUsed and 1 or 0.45
        keyLabelFS:SetTextColor(kc, kc, kc, 1)
        if m.keyUsed then
            if keyBox.Enable then keyBox:Enable() end
            if keyBox.SetAlpha then keyBox:SetAlpha(1) end
        else
            keyBox:SetText("")
            if keyBox.Disable then keyBox:Disable() end
            if keyBox.SetAlpha then keyBox:SetAlpha(0.5) end
        end
        labelBox:SetPlaceholder(L[m.ph.label])
        keyBox:SetPlaceholder(L[m.ph.key])
        pveBox:SetPlaceholder(L[m.ph.pve])
        pvpBox:SetPlaceholder(L[m.ph.pvp])
        if ttype ~= "acedb" then formSV = nil end

        local showCVar = (ttype == "cvar")
        local showFind = (ttype == "global" or ttype == "miniauras" or ttype == "acedb")
        local hasHelper = showCVar or showFind
        cvarDD:SetShown(showCVar)
        findDD:SetShown(showFind)
        helperLabelFS:SetShown(hasHelper)
        if showCVar then
            helperLabelFS:SetText(L["Common CVars"] or "Common CVars")
            if cvarDD.Refresh then cvarDD:Refresh() end
        elseif showFind then
            helperLabelFS:SetText(L["Find addon"] or "Find addon")
            if findDD.Refresh then findDD:Refresh() end
        end

        local baseY = hasHelper and -80 or -42
        local function PlaceRow(lbl, ctrl, y)
            lbl:ClearAllPoints()
            lbl:SetPoint("TOPLEFT", addBody, "TOPLEFT", 4, y - 4)
            ctrl:ClearAllPoints()
            ctrl:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, y)
        end
        PlaceRow(labelRowFS, labelBox, baseY)
        PlaceRow(keyLabelFS, keyBox, baseY - 38)
        PlaceRow(pveRowFS, pveBox, baseY - 76)
        PlaceRow(pvpRowFS, pvpBox, baseY - 114)
        addBtn:ClearAllPoints()
        addBtn:SetPoint("TOPLEFT", addBody, "TOPLEFT", FORM_INPUT_X, baseY - 156)

        local formBodyH = (-(baseY - 156)) + 26
        local fitFn = rawget(addCard, "FitHeight")
        local cardH
        if type(fitFn) == "function" then
            cardH = fitFn(addCard, formBodyH)
        else
            cardH = (addCard.headerHeight or 38) + formBodyH + 14
            addCard:SetHeight(cardH)
        end
        addTab.scroll:SetContentHeight(cardH + 10)
    end

    ApplyTypeToForm(addType)

    -- Tab 3: Profiles (NemFramework v2 flat dark-slate BuildProfilesTab + R5 hook + Restore Backup card)
    if panel.BuildProfilesTab and NUS.profiles then
        local profilesContent, profilesTab = panel:AddTab(L["Profiles"])
        local suppressNextReload = false

        local function CheckProfileCombat()
            if InCombatLockdown() then
                print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
                return true
            end
            return false
        end

        local function NormalizeActiveProfile(rawMgr)
            local active = rawMgr:ActiveTable()
            if type(active) == "table" then
                EnsureDefaultTargets(active)
                MigrateTargets(active)
                RepairTargets(active)
                SeedDamageMeter(active)
            end
            NUS.profile = active
        end

        local function MarkProfileMutated(rawMgr)
            NUS:_RevertAndCancelStagedSwap()
            if NUS.db then
                NUS.db.profileDirty = true
            end
            SetConfigurationDirty(true)
            NormalizeActiveProfile(rawMgr)
            if NUS.RefreshApplyButtons then NUS:RefreshApplyButtons() end
        end

        local rawMgr = NUS.profiles
        local guardedMgr = {
            ActiveName = function() return rawMgr:ActiveName() end,
            ActiveTable = function() return rawMgr:ActiveTable() end,
            List = function()
                local list = rawMgr:List()
                local hasNem = false
                for _, name in ipairs(list) do
                    if name == NEM_PROFILE then hasNem = true; break end
                end
                if not hasNem then
                    list[#list + 1] = NEM_PROFILE
                    table.sort(list, function(a, b) return a:lower() < b:lower() end)
                end
                return list
            end,
            Others = function() return rawMgr:Others() end,
            Create = function(_, name)
                if CheckProfileCombat() then return false end
                local trimmed = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
                if trimmed == NEM_PROFILE and not HasInstalledPack(NUS.sv and NUS.sv.installer) then
                    StaticPopup_Show("NEMUISWAP_INSTALL_NEMUI_FIRST")
                    return false
                end
                local created, normalized = rawMgr:Create(name)
                if created and normalized and rawMgr.sv and rawMgr.sv.profiles then
                    rawMgr.sv.profiles[normalized] = {
                        targets = DefaultTargets(),
                        dmSeeded = true,
                    }
                end
                return created, normalized
            end,
            SetActive = function(_, name)
                suppressNextReload = false
                if CheckProfileCombat() then
                    suppressNextReload = true
                    return false
                end
                if name == NEM_PROFILE then
                    if not HasInstalledPack(NUS.sv and NUS.sv.installer) then
                        suppressNextReload = true
                        StaticPopup_Show("NEMUISWAP_INSTALL_NEMUI_FIRST")
                        return false
                    end
                    if not (rawMgr.sv and type(rawMgr.sv.profiles) == "table"
                        and type(rawMgr.sv.profiles[NEM_PROFILE]) == "table") then
                        suppressNextReload = true
                        StaticPopup_Show("NEMUISWAP_NEMUI_DELETED")
                        return false
                    end
                end
                local ok = rawMgr:SetActive(name)
                if not ok then
                    suppressNextReload = true
                    return false
                end
                MarkProfileMutated(rawMgr)
                return true
            end,
            CopyFrom = function(_, name)
                suppressNextReload = false
                if CheckProfileCombat() then
                    suppressNextReload = true
                    return false
                end
                local ok = rawMgr:CopyFrom(name)
                if not ok then
                    suppressNextReload = true
                    return false
                end
                MarkProfileMutated(rawMgr)
                return true
            end,
            Overwrite = function(_, tbl)
                suppressNextReload = false
                if CheckProfileCombat() then
                    suppressNextReload = true
                    return false
                end
                local ok = rawMgr:Overwrite(tbl)
                if not ok then
                    suppressNextReload = true
                    return false
                end
                MarkProfileMutated(rawMgr)
                return true
            end,
            Delete = function(_, name)
                if CheckProfileCombat() then return false end
                return rawMgr:Delete(name)
            end,
        }
        NUS.guardedProfileMgr = guardedMgr

        local function ProfileReload()
            if suppressNextReload then
                suppressNextReload = false
                return
            end
            if CheckProfileCombat() then return end
            NUS:_RevertAndCancelStagedSwap()
            ReloadUI()
        end

        local profWidgets = panel:BuildProfilesTab(profilesTab, {
            mgr = guardedMgr,
            reload = ProfileReload,
            encodeOpts = EXPORT_ENCODE_OPTS,
            decodeOpts = EXPORT_DECODE_OPTS,
            wrap = function(active)
                local raw = type(active) == "table" and active.targets or nil
                local targets, err = NUS:ValidateTargets(raw)
                if not targets or #targets == 0 then
                    local reason = (not targets and err) or "no targets to export"
                    local msg = string_format(
                        L["Unable to export profile: %s."] or "Unable to export profile: %s.",
                        tostring(reason))
                    print(PREFIX .. msg)
                    return nil, msg
                end
                return { addon = ADDON_NAME, schema = EXPORT_SCHEMA, targets = targets }
            end,
            unwrap = function(decoded)
                if type(decoded) ~= "table" then return nil end
                local rawTargets
                local isEnvelope = (decoded.addon ~= nil or decoded.schema ~= nil or decoded.targets ~= nil)
                if isEnvelope then
                    if decoded.addon ~= ADDON_NAME or decoded.schema ~= EXPORT_SCHEMA then
                        return nil
                    end
                    rawTargets = decoded.targets
                else
                    rawTargets = decoded
                end
                local targets = NUS:ValidateTargets(rawTargets)
                if not targets then return nil end
                if not isEnvelope and #targets == 0 then return nil end
                return { targets = targets, dmSeeded = true }
            end,
            text = {
                current = L["Current Profile"] or "Current Profile",
                new = L["New Profile"],
                add = L["Add"],
                existing = L["Existing Profiles"],
                copyFrom = L["Copy From"],
                delete = L["Delete a Profile"],
                selectPlaceholder = L["Select…"] or "Select…",
                export = L["Export"],
                import = L["Import"],
                importExportSubtitle = L["Share or paste a Nem profile string"] or "Share or paste a Nem profile string",
                importPlaceholder = L["Paste a Nem profile string here to import, or click Export..."] or "Paste a Nem profile string here to import, or click Export...",
                exported = L["Profile exported. Press Ctrl+C to copy."],
                exportFailed = L["Unable to export profile."] or "Unable to export profile.",
                imported = L["Profile imported. Reloading UI."],
                invalid = L["Import string is invalid."],
                notMine = L["Import is not a Nem: UI Swap profile."],
                confirmImport = L["Overwrite the active profile with the imported settings?"],
                confirmCopy = L["Overwrite the active profile with \"%s\"?"],
                confirmDelete = L["Delete the profile \"%s\"?"],
            },
        })
        if type(profWidgets) == "table" then
            NUS.profileExportBox = profWidgets.box
            NUS.profileExportStatusFS = profWidgets.statusFS
        end

        -- P1 / F-1 / M8 / M10: Full-width Restore Backup card with right-aligned button (-16px card inset,
        -- matching /nemsetup Step 1) and symmetric padding so Profiles fits inside 600px with scrollRange <= 0.
        local restoreY = panel.floating and (UI.HasSerializer() and -390 or -222)
            or (UI.HasSerializer() and -378 or -224)
        local restoreCard = OPT.MakeFlatOrLegacyCard(profilesContent, {
            title    = L["Restore Backup"] or "Restore Backup",
            subtitle = L["Safety snapshot taken before Nem UI Setup ran"] or "Safety snapshot taken before Nem UI Setup ran",
            height   = 80,
        })
        local fitRestore = rawget(restoreCard, "FitHeight")
        local restoreH = (type(fitRestore) == "function" and fitRestore(restoreCard, 28)) or 80
        restoreCard:SetPoint("TOPLEFT", profilesContent, "TOPLEFT", 0, restoreY)
        restoreCard:SetPoint("TOPRIGHT", profilesContent, "TOPRIGHT", 0, restoreY)
        NUS.restoreCard = restoreCard

        restoreBackupBtn = OPT.MakeFlatOrLegacyButton(restoreCard.body, {
            text     = L["Restore my original settings"] or "Restore my original settings",
            width    = 210,
            height   = 24,
            fontSize = 11,
            onClick  = function() NUS:RequestRestoreOriginalSettings() end,
        })
        restoreBackupBtn:SetPoint("RIGHT", restoreCard.body, "RIGHT", -4, 0)
        NUS.restoreBackupBtn = restoreBackupBtn

        local restoreDesc = restoreCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        restoreDesc:SetPoint("LEFT", restoreCard.body, "LEFT", 2, 0)
        restoreDesc:SetPoint("RIGHT", restoreBackupBtn, "LEFT", -12, 0)
        restoreDesc:SetJustifyH("LEFT")
        restoreDesc:SetText(L["Revert all addon profiles, talent loadouts, CVars, and layouts back to your pre-install state."]
            or "Revert all addon profiles, talent loadouts, CVars, and layouts back to your pre-install state.")
        local rSec = PAL.TEXT_SECONDARY or PAL.TEXT_MUTED
        restoreDesc:SetTextColor(rSec[1], rSec[2], rSec[3], 1)
        panel:Reface(restoreDesc, 11, "")

        RefreshRestoreButton()
        profilesTab.scroll:SetContentHeight(-restoreY + restoreH + 8)
    end

    -- Tab 4: Settings (full-width Preferences card + Masque Borders card + Localization card; zero duplicate Minimap toggle)
    local settingsContent, settingsTab = panel:AddTab(L["Settings"] or "Settings")
    local prefsBlock, prefsH = BuildPreferencesBlock(settingsContent)
    prefsBlock:SetPoint("TOPLEFT", settingsContent, "TOPLEFT", 0, -2)
    prefsBlock:SetPoint("TOPRIGHT", settingsContent, "TOPRIGHT", 0, -2)
    NUS.prefsCard = prefsBlock
    local settingsY = 2 + prefsH + 10
    if ns.MasqueClassColor then
        local masqueBlock, masqueH = BuildMasqueBordersBlock(settingsContent)
        masqueBlock:SetPoint("TOPLEFT", settingsContent, "TOPLEFT", 0, -settingsY)
        masqueBlock:SetPoint("TOPRIGHT", settingsContent, "TOPRIGHT", 0, -settingsY)
        NUS.masqueCard = masqueBlock
        settingsY = settingsY + masqueH + 10
    end
    local localeBlock, localeH = BuildLocalizationBlock(settingsContent)
    localeBlock:SetPoint("TOPLEFT", settingsContent, "TOPLEFT", 0, -settingsY)
    settingsTab.scroll:SetContentHeight(settingsY + localeH + 16)

    -- Tab 5: Guide (clean dark-slate cards covering every current Nem: UI Swap feature)
    local guideContent, guideTab = panel:AddTab(L["Guide"])
    local guideBuilt = false
    local guideCards = {}
    NUS.guideCards = guideCards

    local function LayoutGuideCards()
        if not guideBuilt then return end
        local rawW = guideContent.GetWidth and guideContent:GetWidth() or 0
        local availW = math_max(480, (rawW > 100 and rawW or OPT.ROW_W) - 4)
        local gy = -2
        for _, entry in ipairs(guideCards) do
            entry.card:SetWidth(availW)
            local bodyW = math_max(200, availW - 24)
            local bodyH = 2
            if entry.cmdPairs then
                local colW = math.floor((bodyW - 18) / 2)
                local cmdColW = math_min(148, math.floor(colW * 0.44))
                local rows = math.ceil(#entry.cmdPairs / 2)
                for idx, pair in ipairs(entry.cmdPairs) do
                    local col = (idx - 1) % 2
                    local row = math.floor((idx - 1) / 2)
                    local x = 4 + col * (colW + 18)
                    local y = -(bodyH + row * 24)
                    pair.cmdFS:ClearAllPoints()
                    pair.cmdFS:SetWidth(cmdColW)
                    pair.cmdFS:SetPoint("TOPLEFT", entry.card.body, "TOPLEFT", x, y)
                    pair.descFS:ClearAllPoints()
                    pair.descFS:SetPoint("TOPLEFT", entry.card.body, "TOPLEFT", x + cmdColW + 12, y)
                    pair.descFS:SetWidth(math_max(70, colW - cmdColW - 14))
                end
                bodyH = bodyH + rows * 24
            else
                -- M7: measure each paragraph/numbered item dynamically (fs:GetStringHeight() + 8)
                -- so wrapped 2-line items never crowd the next row.
                local nParas = #entry.paras
                for pi, p in ipairs(entry.paras) do
                    local textW = math_max(180, bodyW - p.indent - 8)
                    p.fs:ClearAllPoints()
                    p.fs:SetWidth(textW)
                    p.fs:SetPoint("TOPLEFT", entry.card.body, "TOPLEFT", 4 + p.indent, -bodyH)
                    local h = p.fs.GetStringHeight and p.fs:GetStringHeight() or 16
                    if h < 10 then h = 16 end
                    local stepGap = (pi < nParas) and math_max(8, p.gap or 8) or 0
                    bodyH = bodyH + math.ceil(h) + stepGap
                end
            end
            local fitGuide = rawget(entry.card, "FitHeight")
            local cardH
            if type(fitGuide) == "function" then
                cardH = fitGuide(entry.card, bodyH)
            else
                cardH = (entry.card.headerHeight or 38) + bodyH + 14
                entry.card:SetHeight(cardH)
            end
            entry.card:ClearAllPoints()
            entry.card:SetPoint("TOPLEFT",  guideContent, "TOPLEFT",  0, gy)
            entry.card:SetPoint("TOPRIGHT", guideContent, "TOPRIGHT", 0, gy)
            gy = gy - cardH - 10
        end
        guideTab.scroll:SetContentHeight(-gy + 12, true)
    end
    guideRelayout = LayoutGuideCards

    guideTab.container:HookScript("OnShow", function()
        if guideBuilt then
            LayoutGuideCards()
            return
        end
        guideBuilt = true
        -- Wrapped text reports its height only after the hidden tab is laid out.
        C_Timer.After(0, function()
            local function addGuideCard(title, items)
                local card = OPT.MakeFlatOrLegacyCard(guideContent, { title = title, height = 80 })
                local paras = {}
                for _, item in ipairs(items) do
                    local text = type(item) == "table" and item[1] or item
                    local indent = type(item) == "table" and (item[2] or 0) or 0
                    local gap = type(item) == "table" and (item[3] or 8) or 8
                    local fs = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    fs:SetJustifyH("LEFT")
                    if fs.SetWordWrap then fs:SetWordWrap(true) end
                    fs:SetText(text)
                    fs:SetTextColor(0.92, 0.94, 0.98, 1)
                    panel:Reface(fs, 12, "")
                    paras[#paras + 1] = { fs = fs, indent = indent, gap = gap }
                end
                guideCards[#guideCards + 1] = { title = title, card = card, paras = paras }
            end

            local function addCommandCard(title, cmds)
                local card = OPT.MakeFlatOrLegacyCard(guideContent, { title = title, height = 96 })
                local pairsList = {}
                local descCol = PAL.TEXT_SECONDARY or { 0.72, 0.78, 0.86, 1 }
                for _, entry in ipairs(cmds) do
                    local cmdFS = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    cmdFS:SetJustifyH("LEFT")
                    cmdFS:SetWordWrap(false)
                    cmdFS:SetText("|cffffd100" .. entry[1] .. "|r")
                    panel:Reface(cmdFS, 11.5, "")

                    local descFS = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    descFS:SetJustifyH("LEFT")
                    descFS:SetWordWrap(false)
                    descFS:SetText(entry[2])
                    descFS:SetTextColor(descCol[1], descCol[2], descCol[3], 1)
                    panel:Reface(descFS, 11.5, "")

                    pairsList[#pairsList + 1] = { cmdFS = cmdFS, descFS = descFS }
                end
                guideCards[#guideCards + 1] = { title = title, card = card, cmdPairs = pairsList }
            end

            -- M7: calm copy — highlight slash commands & key mode names only, uniform 8px gap on numbered items
            addGuideCard(L["Quick Start — Two Ways to Set Up"] or "Quick Start — Two Ways to Set Up", {
                L["• Option A — Nem UI Setup Wizard (|cffffd100/nemsetup|r or UI Setup button below): Step-by-step guided installer that backs up your current settings first, installs curated PvE/PvP profiles, and configures your swaps automatically."]
                    or "• Option A — Nem UI Setup Wizard (|cffffd100/nemsetup|r or UI Setup button below): Step-by-step guided installer that backs up your current settings first, installs curated PvE/PvP profiles, and configures your swaps automatically.",
                L["• Option B — Your Own UI: Set your UI up how you like for |cffffd100PvE|r, open Swaps, and click Capture as PvE. Switch everything to your |cffffd100PvP|r look, then click Capture as PvP. Done."]
                    or "• Option B — Your Own UI: Set your UI up how you like for |cffffd100PvE|r, open Swaps, and click Capture as PvE. Switch everything to your |cffffd100PvP|r look, then click Capture as PvP. Done.",
                L["• Talent Loadouts: |cffffd100/nemsetup|r includes the 40-spec TalentLoadoutsEx snapshot with Additive, Overwrite, or Opt Out modes in Step 3."]
                    or "• Talent Loadouts: |cffffd100/nemsetup|r includes the 40-spec TalentLoadoutsEx snapshot with Additive, Overwrite, or Opt Out modes in Step 3.",
            })

            addGuideCard(L["Switching Modes (PvE / PvP)"] or "Switching Modes (PvE / PvP)", {
                L["Type |cffffd100/NemPvE|r, |cffffd100/NemPvP|r, or |cffffd100/nemswap toggle|r, click the minimap icon, or click Apply PvE / Apply PvP at the bottom of this window."]
                    or "Type |cffffd100/NemPvE|r, |cffffd100/NemPvP|r, or |cffffd100/nemswap toggle|r, click the minimap icon, or click Apply PvE / Apply PvP at the bottom of this window.",
                L["Your active mode button dims as (Active). One |cffffd100/reload|r applies all enabled swaps together; triggering a swap mid-combat automatically queues it until combat ends."]
                    or "Your active mode button dims as (Active). One |cffffd100/reload|r applies all enabled swaps together; triggering a swap mid-combat automatically queues it until combat ends.",
            })

            addGuideCard(L["Managing & Adding Swaps (The 5 Swap Types)"] or "Managing & Adding Swaps (The 5 Swap Types)", {
                L["Rule: Create profiles, layouts, or addon sets in their own addon first — Nem: UI Swap switches between ones that already exist."]
                    or "Rule: Create profiles, layouts, or addon sets in their own addon first — Nem: UI Swap switches between ones that already exist.",
                L["Open Add Swap, pick a type, use Common CVars, Find addon, or Use current to fill values, then click Add Swap:"]
                    or "Open Add Swap, pick a type, use Common CVars, Find addon, or Use current to fill values, then click Add Swap:",
                { L["1. Addon Set — loads a saved addon set from the built-in Addon Manager (|cffffd100/nemaddons|r or bottom button)."]
                    or "1. Addon Set — loads a saved addon set from the built-in Addon Manager (|cffffd100/nemaddons|r or bottom button).", 10, 8 },
                { L["2. Edit Mode Layout — activates a named Blizzard Edit Mode HUD layout."]
                    or "2. Edit Mode Layout — activates a named Blizzard Edit Mode HUD layout.", 10, 8 },
                { L["3. Addon Profile (AceDB / Global) — flips saved profiles for EnhanceQoL, Chattynator, and AceDB addons (auto-detects character keys across alts)."]
                    or "3. Addon Profile (AceDB / Global) — flips saved profiles for EnhanceQoL, Chattynator, and AceDB addons (auto-detects character keys across alts).", 10, 8 },
                { L["4. MiniAuras Profile — dedicated safe profile switcher for MiniAuras (avoids corrupting its active profile)."]
                    or "4. MiniAuras Profile — dedicated safe profile switcher for MiniAuras (avoids corrupting its active profile).", 10, 8 },
                { L["5. CVar — switches any WoW console variable (UI Scale, friendly nameplates, damage meter, camera, and 20 built-in presets)."]
                    or "5. CVar — switches any WoW console variable (UI Scale, friendly nameplates, damage meter, camera, and 20 built-in presets).", 10, 8 },
            })

            addGuideCard(L["Healer Role Overrides (+ Icon)"] or "Healer Role Overrides (+ Icon)", {
                L["Click the green + Healer icon on any swap row to enter separate PvE/PvP values used only when you are in a Healer spec."]
                    or "Click the green + Healer icon on any swap row to enter separate PvE/PvP values used only when you are in a Healer spec.",
                L["Switching between Healer and DPS/Tank only prompts a reload if you have enabled at least one Healer override (controlled in Settings)."]
                    or "Switching between Healer and DPS/Tank only prompts a reload if you have enabled at least one Healer override (controlled in Settings).",
            })

            addGuideCard(L["Profiles, Export/Import & Restore Backup"] or "Profiles, Export/Import & Restore Backup", {
                L["Use Profiles to create per-character swap profiles or Export / Import your full target list as a shareable string across alts."]
                    or "Use Profiles to create per-character swap profiles or Export / Import your full target list as a shareable string across alts.",
                L["If you ever want to undo a setup, click Restore my original settings in Profiles to roll back to your pre-install snapshot."]
                    or "If you ever want to undo a setup, click Restore my original settings in Profiles to roll back to your pre-install snapshot.",
            })

            addCommandCard(L["Slash Commands"] or "Slash Commands", {
                { "/nemui",            L["Open options window"] or "Open options window" },
                { "/NemPvE / /NemPvP", L["Apply PvE or PvP mode"] or "Apply PvE or PvP mode" },
                { "/nemswap toggle",   L["Flip between PvE and PvP"] or "Flip between PvE and PvP" },
                { "/nemswap status",   L["Print current mode and targets"] or "Print current mode and targets" },
                { "/nemsetup",         L["Open UI Setup Wizard"] or "Open UI Setup Wizard" },
                { "/nemaddons",        L["Open Addon Manager"] or "Open Addon Manager" },
            })

            LayoutGuideCards()
            if panel.RefreshTheme then panel:RefreshTheme() end
        end)
    end)

    -- O1: Keep laser-etched circular swap watermark always on behind 100% opaque S2 cards across all tabs
    if panel.SetWatermarkVisible then
        panel:SetWatermarkVisible(true)
    end
end

function ns.OpenOptions()
    if InCombatLockdown() then
        print(ns.prefix .. L["can't open options in combat."])
        return false
    end
    if not panel then NUS:BuildOptionsPanel() end
    if panel and panel.Open then
        panel:Open()
        return true
    elseif ns.optionsCategoryID then
        UI.OpenCategory(ns.optionsCategoryID)
        return true
    else
        print(ns.prefix .. L["options panel unavailable (NemFramework not loaded?)"])
        return false
    end
end

function NUS:OpenOptions()
    return ns.OpenOptions()
end
