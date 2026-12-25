local ADDON_NAME, ns = ...
local NUS = CreateFrame("Frame")
_G.NemUISwap = NUS
ns.NUS = NUS

local L = ns.L

local NUS_VERSION = "v12.1.33"

-- Upvalues
local pairs, ipairs, type     = pairs, ipairs, type
local tostring                = tostring
local string_format           = string.format
local strsplit                = strsplit
local math_max, math_min      = math.max, math.min
local C_CVar                  = C_CVar
local C_EditMode              = C_EditMode
local GetSpecialization      = GetSpecialization
local GetSpecializationRole  = GetSpecializationRole
local InCombatLockdown        = InCombatLockdown
local ReloadUI                = ReloadUI
local CreateFrame             = CreateFrame
local SlashCmdList            = SlashCmdList

local PREFIX        = ns.prefix or "|cff26d1ffNem: UI Swap|r: "
local MINIMAP_BORDER_OVERLAP = 6
local EditModePresetCount = ns.EditModePresetCount

ns.version = NUS_VERSION
ns.prefix  = PREFIX

-- Source-tagged diagnostics handle; nil until the shared collector registers us at login.
local NUSDiag
local function DiagLog(cat, fmt, ...)
    if NUSDiag then
        NUSDiag:Log(cat, fmt, ...)
    elseif ns.DiagLog then
        ns.DiagLog(cat, fmt, ...)
    end
end

-- Defaults (neutral & safe for fresh non-Nem users; pack-specific addons are added by /nemsetup)
local function DefaultTargets()
    return {
        { type = "addonSet",  label = "Addon Set",           name = "Addon Set",           enabled = false, pve = "",     pvp = "" },
        { type = "editmode",  label = "Edit Mode Layout",    name = "Edit Mode Layout",    enabled = false, pve = "",     pvp = "" },
        { type = "cvar",      label = "UI Scale",            name = "UI Scale",            enabled = false, cvar = "uiScale",              pve = "0.65", pvp = "0.80" },
        { type = "cvar",      label = "Friendly Nameplates", name = "Friendly Nameplates", enabled = true,  cvar = "nameplateShowFriends", pve = "1",    pvp = "0" },
        { type = "cvar",      label = "Damage Meter",        name = "Damage Meter",        enabled = false, cvar = "damageMeterEnabled",   pve = "0",    pvp = "1" },
    }
end

local ACCOUNT_DEFAULTS = {
    ver     = 1,
    minimap = { angle = 200, hide = false },
    chars   = {},
    localeOverride = "auto",   -- "auto" follows the game client; any locale key forces that language.
    prefs   = {
        promptOnNewAlt       = true,
        promptOnRoleChange   = true,
        promptOnInstanceSwap = false,
        quietSwapChat        = true,
        showMinimap          = true,
        confirmReload        = false,
        masqueClassColor     = false,
        aspectFitUiScale     = true,
    },
}

local TARGET_TYPES = { cvar = true, global = true, sam = true, addonSet = true, editmode = true,
                       miniauras = true, acedb = true }
local MAX_TARGETS = 200
local MAX_FIELD_LENGTH = 512
local MAX_EXPORT_LENGTH = 1048576
local MAX_DECOMPRESSED_LENGTH = 1048576
local MAX_DESERIALIZE_READS = 20000
local EXPORT_SCHEMA = 1

local function NormalizeString(value, field, allowEmpty)
    if type(value) ~= "string" then return nil, field .. " must be text" end
    if #value > MAX_FIELD_LENGTH then return nil, field .. " is too long" end
    if not allowEmpty and value == "" then return nil, field .. " is required" end
    return value
end

local function NormalizeTarget(target, index)
    if type(target) ~= "table" then
        return nil, string_format("target %d must be a table", index)
    end

    local ttype = target.type
    local targetPath = target.path
    -- MiniCC was rebranded to MiniAuras. The old type is still accepted so that saved
    -- targets and older export strings keep working, but it is stored as the new one.
    if ttype == "minicc" then ttype = "miniauras" end
    if ttype == "addon_set" then ttype = "addonSet" end
    if ttype == "chattynator" then
        ttype = "global"
        targetPath = targetPath or "CHATTYNATOR_CURRENT_PROFILE"
    elseif ttype == "enhanceqol" then
        ttype = "global"
        targetPath = targetPath or "EnhanceQoLDB.profileKeys.{guid}"
    end
    if type(ttype) ~= "string" or not TARGET_TYPES[ttype] then
        return nil, string_format("target %d has an unsupported type", index)
    end
    if type(target.enabled) ~= "boolean" then
        return nil, string_format("target %d enabled must be true or false", index)
    end

    local label, err = NormalizeString(target.label or target.name, string_format("target %d label", index), false)
    if not label then return nil, err end
    if label == "EnchancedQOL" then label = "EnhanceQoL" end
    local pve
    pve, err = NormalizeString(target.pve, string_format("target %d PvE value", index), true)
    if not pve then return nil, err end
    local pvp
    pvp, err = NormalizeString(target.pvp, string_format("target %d PvP value", index), true)
    if not pvp then return nil, err end

    local normalized = { type = ttype, label = label, name = label, enabled = target.enabled, pve = pve, pvp = pvp }
    if ttype == "cvar" then
        normalized.cvar, err = NormalizeString(target.cvar, string_format("target %d CVar", index), false)
        if not normalized.cvar then return nil, err end
    elseif ttype == "global" then
        normalized.path, err = NormalizeString(targetPath, string_format("target %d path", index), false)
        if not normalized.path then return nil, err end
    elseif ttype == "acedb" then
        -- The saved-variable global name is the identity. A live database object cannot be
        -- stored, and a path cannot be trusted, so the name is re-resolved at swap time.
        normalized.sv, err = NormalizeString(target.sv, string_format("target %d database", index), false)
        if not normalized.sv then return nil, err end
    end

    if target.healerOverride ~= nil then
        local override = target.healerOverride
        if type(override) ~= "table" or type(override.enabled) ~= "boolean" then
            return nil, string_format("target %d healer override is invalid", index)
        end
        local healerPve
        healerPve, err = NormalizeString(override.pve, string_format("target %d Healer PvE value", index), true)
        if not healerPve then return nil, err end
        local healerPvp
        healerPvp, err = NormalizeString(override.pvp, string_format("target %d Healer PvP value", index), true)
        if not healerPvp then return nil, err end
        normalized.healerOverride = { enabled = override.enabled, pve = healerPve, pvp = healerPvp }
    end

    return normalized
end

function NUS:ValidateTargets(value)
    if type(value) ~= "table" then return nil, "target list must be a table" end

    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
            return nil, "target list must be a contiguous array"
        end
        count = count + 1
        if count > MAX_TARGETS then return nil, "target list is too large" end
    end
    for index = 1, count do
        if value[index] == nil then return nil, "target list must be a contiguous array" end
    end

    local normalized = {}
    for index = 1, count do
        local target, err = NormalizeTarget(value[index], index)
        if not target then return nil, err end
        normalized[index] = target
    end
    return normalized
end

local function MergeDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            MergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local IsSecretValue = ns.IsSecretValue
local CharKey = ns.CharKey
local ProfileKey = ns.ProfileKey

local function DeepCopy(src)
    if type(src) ~= "table" then return src end
    local t = {}
    for k, v in pairs(src) do t[k] = DeepCopy(v) end
    return t
end

local function IsHealerRole()
    local specFn = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
    local roleFn = GetSpecializationRole
    if type(specFn) ~= "function" or type(roleFn) ~= "function" then return nil end
    local okSpec, spec = pcall(specFn)
    if not okSpec or spec == nil or IsSecretValue(spec) then return nil end
    local okRole, role = pcall(roleFn, spec)
    if not okRole or type(role) ~= "string" or IsSecretValue(role) then return nil end
    return role == "HEALER"
end

-- Migrations
local function MigrateTargets(profile)
    if type(profile) ~= "table" or type(profile.targets) ~= "table" then return end
    for _, t in pairs(profile.targets) do
        -- MiniCC was rebranded to MiniAuras and the old addon is now only a settings
        -- bridge, so a minicc target writes a database nothing reads any more. Both the
        -- legacy type and a hand-typed global path for either database land on miniauras.
        if type(t) == "table" and t.type == "global"
            and (t.path == "MiniCCDB.ActiveProfile" or t.path == "MiniAurasDB.ActiveProfile") then
            t.type = "miniauras"
            t.path = nil
        end
        if type(t) == "table" and t.type == "minicc" then
            t.type = "miniauras"
            t.path = nil
            if t.label == "MiniCC" then t.label = "MiniAuras" end
        end
        if type(t) == "table" then
            if t.label == "EnchancedQOL" then t.label = "EnhanceQoL" end
            if t.name == "EnchancedQOL" then t.name = "EnhanceQoL" end
        end
        if type(t) == "table" and t.type == "cvar" and t.cvar == "showDamageMeter" then
            t.cvar = "damageMeterEnabled"
        end
        if type(t) == "table" and (t.type == "sam" or t.type == "addon_set") then
            t.type = "addonSet"
            t.label = (t.label == "SAM (addon set)" or t.label == "SimpleAddonManager") and "Addon Set" or (t.label or t.name or "Addon Set")
        end
    end
end

local function EnsureDefaultTargets(profile)
    if type(profile) ~= "table" then return end
    if type(profile.targets) ~= "table" or #profile.targets == 0 then
        profile.targets = DefaultTargets()
    end
end

local function RepairTargets(profile)
    if type(profile) ~= "table" then return 0 end
    if type(profile.targets) ~= "table" then
        profile.targets = DefaultTargets()
        return 0
    end
    local indexed, repaired = {}, {}
    local hadEntries, dropped = false, 0
    for key, target in pairs(profile.targets) do
        hadEntries = true
        if type(key) == "number" and key >= 1 and key % 1 == 0 then
            indexed[#indexed + 1] = { index = key, target = target }
        else
            dropped = dropped + 1
        end
    end
    table.sort(indexed, function(a, b) return a.index < b.index end)
    for _, entry in ipairs(indexed) do
        if #repaired >= MAX_TARGETS then
            dropped = dropped + 1
        else
            local target = NormalizeTarget(entry.target, entry.index)
            if target then
                repaired[#repaired + 1] = target
            else
                dropped = dropped + 1
            end
        end
    end
    if hadEntries and #repaired == 0 then repaired = DefaultTargets() end
    profile.targets = repaired
    return dropped
end

local function SeedDamageMeter(profile)
    if type(profile) ~= "table" or profile.dmSeeded then return end
    profile.dmSeeded = true
    if type(profile.targets) ~= "table" then profile.targets = DefaultTargets() end
    for _, t in ipairs(profile.targets) do
        if type(t) == "table" and t.type == "cvar" and t.cvar == "damageMeterEnabled" then return end
    end
    table.insert(profile.targets, {
        type = "cvar", label = "Damage Meter", name = "Damage Meter", enabled = true,
        cvar = "damageMeterEnabled", pve = "0", pvp = "1",
    })
end

-- Profile store helpers (D-1: MakeProfileDB + zero-data-loss migration)
local NEM_PROFILE = "NemUI"
local PROFILE_MAX_NAME = 128

local function ValidProfileName(name)
    return type(name) == "string" and name ~= "" and #name <= PROFILE_MAX_NAME and not name:find("%z")
end

local function RepairProfileStore(sv)
    if type(sv.profiles) ~= "table" then sv.profiles = {} end
    if type(sv.profileKeys) ~= "table" then sv.profileKeys = {} end
    for k, v in pairs(sv.profiles) do
        if not ValidProfileName(k) or type(v) ~= "table" then
            sv.profiles[k] = nil
        end
    end
    for ck, pn in pairs(sv.profileKeys) do
        if type(ck) ~= "string" or ck == "" or not ValidProfileName(pn) or type(sv.profiles[pn]) ~= "table" then
            sv.profileKeys[ck] = nil
        end
    end
end

local function TargetsEqual(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if type(x) ~= "table" or type(y) ~= "table" then return false end
        if x.type ~= y.type or x.label ~= y.label or x.enabled ~= y.enabled
            or x.pve ~= y.pve or x.pvp ~= y.pvp
            or x.cvar ~= y.cvar or x.path ~= y.path or x.sv ~= y.sv then
            return false
        end
        local hx, hy = x.healerOverride, y.healerOverride
        if (hx == nil) ~= (hy == nil) then return false end
        if hx ~= nil then
            if hx.enabled ~= hy.enabled or hx.pve ~= hy.pve or hx.pvp ~= hy.pvp then
                return false
            end
        end
    end
    return true
end

local function BuildDefaultVariants()
    local variants = {}
    local function addVariant(list)
        local tmp = { targets = list }
        MigrateTargets(tmp)
        RepairTargets(tmp)
        variants[#variants + 1] = tmp.targets
    end

    -- (b) Current 5-target defaults
    addVariant(DefaultTargets())

    -- (c) 5-target defaults with damageMeterEnabled enabled (from SeedDamageMeter)
    local seeded = DefaultTargets()
    seeded[5].enabled = true
    addVariant(seeded)

    -- (d) Legacy 4-target defaults (no Damage Meter)
    local legacy4 = DefaultTargets()
    legacy4[5] = nil
    addVariant(legacy4)

    -- (e) Forever variants (nameplateShowFriendlyPlayers instead of nameplateShowFriends)
    local forever5 = DefaultTargets()
    forever5[4].cvar = "nameplateShowFriendlyPlayers"
    addVariant(forever5)

    local foreverSeeded = DefaultTargets()
    foreverSeeded[4].cvar = "nameplateShowFriendlyPlayers"
    foreverSeeded[5].enabled = true
    addVariant(foreverSeeded)

    local forever4 = DefaultTargets()
    forever4[4].cvar = "nameplateShowFriendlyPlayers"
    forever4[5] = nil
    addVariant(forever4)

    return variants
end

local DEFAULT_VARIANTS

local function CleanTargetsCopy(rawTargets)
    local tmp = { targets = DeepCopy(rawTargets), dmSeeded = true }
    MigrateTargets(tmp)
    RepairTargets(tmp)
    return tmp.targets
end

local function IsDefaultTargets(rawTargets)
    if type(rawTargets) ~= "table" or next(rawTargets) == nil then return true end
    local cleaned = CleanTargetsCopy(rawTargets)
    if #cleaned == 0 then return true end
    if not DEFAULT_VARIANTS then DEFAULT_VARIANTS = BuildDefaultVariants() end
    for _, variant in ipairs(DEFAULT_VARIANTS) do
        if TargetsEqual(cleaned, variant) then return true end
    end
    return false
end

local function FallbackMakeProfileDB(sv, charKey, defaultName)
    defaultName = defaultName or "Default"
    sv.profiles    = sv.profiles or {}
    sv.profileKeys = sv.profileKeys or {}
    local active = sv.profileKeys[charKey]
    if not active or not sv.profiles[active] then active = defaultName end
    sv.profiles[active]     = sv.profiles[active] or {}
    sv.profileKeys[charKey] = active
    local copyFn = _G.CopyTable or DeepCopy
    local mgr = { sv = sv, charKey = charKey, defaultName = defaultName, active = active }
    function mgr:ActiveName()  return self.active end
    function mgr:ActiveTable() return self.sv.profiles[self.active] end
    function mgr:List()
        local out = {}
        for name in pairs(self.sv.profiles) do out[#out + 1] = name end
        table.sort(out, function(a, b) return a:lower() < b:lower() end)
        return out
    end
    function mgr:Others()
        local out = {}
        for _, name in ipairs(self:List()) do
            if name ~= self.active then out[#out + 1] = name end
        end
        return out
    end
    function mgr:Create(name)
        name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
        if name == "" or self.sv.profiles[name] then return false end
        self.sv.profiles[name] = {}
        return true, name
    end
    function mgr:SetActive(name)
        if not self.sv.profiles[name] then return false end
        self.sv.profileKeys[self.charKey] = name
        self.active = name
        return true
    end
    function mgr:CopyFrom(name)
        if name == self.active or not self.sv.profiles[name] then return false end
        self.sv.profiles[self.active] = copyFn(self.sv.profiles[name])
        return true
    end
    function mgr:Overwrite(tbl)
        if type(tbl) ~= "table" then return false end
        self.sv.profiles[self.active] = copyFn(tbl)
        return true
    end
    function mgr:Delete(name)
        if name == self.active or not self.sv.profiles[name] then return false end
        for ck, pn in pairs(self.sv.profileKeys) do
            if pn == name then self.sv.profileKeys[ck] = self.defaultName end
        end
        self.sv.profiles[name] = nil
        return true
    end
    return mgr
end

-- Shared cross-module helpers (Backup SV isolation, Onboarding state, Safe event deferral, Notices)
function ns.GetBackupSV()
    if type(_G.NemUISwapBackupSV) ~= "table" then _G.NemUISwapBackupSV = {} end
    local bsv = _G.NemUISwapBackupSV
    local sv = _G.NemUISwapSV
    local inst = type(sv) == "table" and type(sv.installer) == "table" and sv.installer or nil
    if inst then
        if type(inst.backups) == "table" then
            if bsv.backups == nil then
                bsv.backups = inst.backups
            elseif type(bsv.backups) == "table" then
                if bsv.backups.account == nil and inst.backups.account ~= nil then
                    bsv.backups.account = inst.backups.account
                end
                if type(inst.backups.chars) == "table" then
                    bsv.backups.chars = bsv.backups.chars or {}
                    for k, v in pairs(inst.backups.chars) do
                        if bsv.backups.chars[k] == nil then bsv.backups.chars[k] = v end
                    end
                end
            end
            inst.backups = nil
        end
        if type(inst.backup) == "table" then
            if bsv.backup == nil then bsv.backup = inst.backup end
            inst.backup = nil
        end
    end
    bsv.backups = bsv.backups or { chars = {} }
    bsv.backups.chars = bsv.backups.chars or {}
    return bsv
end

function ns.GetPrefs()
    local sv = _G.NemUISwapSV
    if type(sv) ~= "table" then
        sv = {}
        _G.NemUISwapSV = sv
    end
    if type(sv.prefs) ~= "table" then sv.prefs = {} end
    MergeDefaults(sv.prefs, ACCOUNT_DEFAULTS.prefs)
    return sv.prefs
end

local configurationDirty = false

local function EnsureOnboardingTable(sv)
    sv = sv or _G.NemUISwapSV
    if type(sv) ~= "table" then
        sv = {}
        _G.NemUISwapSV = sv
    end
    if type(sv.onboarding) ~= "table" then
        sv.onboarding = {
            setupComplete = false,
            seen = {},
            seenVersion = NUS_VERSION,
            legacyMigrated = true,
            skipSetup = false,
        }
    else
        if type(sv.onboarding.seen) ~= "table" then sv.onboarding.seen = {} end
        if sv.onboarding.setupComplete == nil then
            sv.onboarding.setupComplete = (sv.onboarding.state == "pack_installed")
        else
            sv.onboarding.setupComplete = (sv.onboarding.setupComplete == true)
        end
        if sv.onboarding.seenVersion == nil then sv.onboarding.seenVersion = NUS_VERSION end
    end
    return sv.onboarding
end

function ns.GetSkipSetup()
    local sv = _G.NemUISwapSV
    if type(sv) ~= "table" or type(sv.onboarding) ~= "table" then return false end
    return sv.onboarding.skipSetup == true
end

function ns.SetSkipSetup(val)
    local ob = EnsureOnboardingTable()
    ob.skipSetup = (val == true)
end

function ns.MarkCharacterSeen(key)
    local ob = EnsureOnboardingTable()
    local k = (type(key) == "string" and key ~= "") and key or ProfileKey()
    ob.seen[k] = true
    ob.seenVersion = NUS_VERSION
end

function ns.IsCharacterSeen(key)
    local sv = _G.NemUISwapSV
    if type(sv) ~= "table" or type(sv.onboarding) ~= "table" or type(sv.onboarding.seen) ~= "table" then
        return false
    end
    local k = (type(key) == "string" and key ~= "") and key or ProfileKey()
    return sv.onboarding.seen[k] == true
end

function ns.GetSetupComplete()
    local sv = _G.NemUISwapSV
    if type(sv) ~= "table" or type(sv.onboarding) ~= "table" then return false end
    return sv.onboarding.setupComplete == true
end

function ns.SetSetupComplete(val)
    local ob = EnsureOnboardingTable()
    local complete = (val == true)
    ob.setupComplete = complete
    ob.seenVersion = NUS_VERSION
    if complete then
        ob.state = "pack_installed"
    elseif ob.state == "pack_installed" then
        ob.state = "dismissed"
    end
end

function ns.GetOnboardingState()
    local sv = _G.NemUISwapSV
    if type(sv) == "table" and type(sv.onboarding) == "table" then
        if type(sv.onboarding.state) == "string" and sv.onboarding.state ~= "" then
            return sv.onboarding.state
        end
        if sv.onboarding.setupComplete == true then return "pack_installed" end
        if type(sv.onboarding.seen) == "table" and sv.onboarding.seen[ProfileKey()] then
            return "dismissed"
        end
    end
    return "unseen"
end

function ns.SetOnboardingState(newState)
    if type(newState) ~= "string" then return end
    local ob = EnsureOnboardingTable()
    ob.state = newState
    ob.seenVersion = NUS_VERSION
    if newState == "pack_installed" then
        ob.setupComplete = true
    elseif newState == "dismissed" or newState == "swapper" then
        ob.seen[ProfileKey()] = true
    elseif newState == "unseen" then
        ob.setupComplete = false
        ob.seen[ProfileKey()] = nil
    end
end

local setupStatus
function ns.SetSetupStatus(msg, level)
    if type(msg) ~= "string" or msg == "" then
        setupStatus = nil
    else
        setupStatus = { msg = msg, level = level or "warn" }
    end
    if ns.OnSetupStatusChanged then
        ns.OnSetupStatusChanged()
    end
end

function ns.GetSetupStatus()
    return setupStatus
end

local editModeNotices = {}
local editModeNoticePrinted = false
function ns.AddEditModeNotice(msg)
    if type(msg) ~= "string" or msg == "" then return end
    editModeNotices[#editModeNotices + 1] = msg
    if not editModeNoticePrinted then
        editModeNoticePrinted = true
        print(PREFIX .. (L["Edit Mode layout skipped — see /nemsetup for details."]
            or "Edit Mode layout skipped — see /nemsetup for details."))
    end
    if ns.OnSetupStatusChanged then
        ns.OnSetupStatusChanged()
    end
end

function ns.GetEditModeNotices()
    return editModeNotices
end

-- Event-driven safe runner: defers until out of combat and out of cinematics (zero polling).
local safeQueue = {}
local safeQueueAlt = {}
local safeFrame = CreateFrame("Frame")

-- R1 / S7 / N-1 / N-3: File-load Edit Mode readiness tracker. EDIT_MODE_LAYOUTS_UPDATED often
-- fires before the post-PEW timer, and a fresh character legitimately has 0 custom layouts.
local editModeLayoutsLoaded = false
local editModeReadyCallback = nil
local requestedEditModeLayout = nil
local loginTime = nil
local editModeLoadedAt = nil
local editModeLoadedCount = nil
local editModeLoadedLine = nil
local pendingEditModeDiag = nil

local function IsPlayerNPERestricted()
    local pi = _G.C_PlayerInfo
    if type(pi) == "table" and type(pi.IsPlayerNPERestricted) == "function" then
        local ok, restricted = pcall(pi.IsPlayerNPERestricted)
        return ok and restricted == true
    end
    return false
end

local function ConfirmRequestedEditModeLayout()
    if type(requestedEditModeLayout) ~= "table" then return nil end
    if not (C_EditMode and C_EditMode.GetLayouts) then return false end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if ok and type(info) == "table" and info.activeLayout == requestedEditModeLayout.activeLayout then
        if not requestedEditModeLayout.confirmed then
            requestedEditModeLayout.confirmed = true
            DiagLog("editmode", "confirmed activeLayout=%s (%s)",
                tostring(info.activeLayout), tostring(requestedEditModeLayout.name))
        end
        return true
    end
    return false
end

-- lint:allow: sets one boolean on EDIT_MODE_LAYOUTS_UPDATED; no state discovery
local editModeReadyFrame = CreateFrame("Frame")
NUS.editModeReadyFrame = editModeReadyFrame
if C_EditMode and C_EditMode.GetLayouts then
    pcall(editModeReadyFrame.RegisterEvent, editModeReadyFrame, "EDIT_MODE_LAYOUTS_UPDATED")
end
editModeReadyFrame:SetScript("OnEvent", function()
    if not editModeLayoutsLoaded then
        editModeLayoutsLoaded = true
        if ns.SetEditModeLayoutsLoaded then ns.SetEditModeLayoutsLoaded(true) end
        local now = GetTime and GetTime() or 0
        editModeLoadedAt = now
        local count = -1
        if C_EditMode and C_EditMode.GetLayouts then
            local ok, info = pcall(C_EditMode.GetLayouts)
            if ok and type(info) == "table" and type(info.layouts) == "table" then
                count = #info.layouts
            end
        end
        editModeLoadedCount = count
        local timing
        if loginTime ~= nil then
            timing = string_format("%+.3fs", now - loginTime)
        else
            timing = "pre-login"
        end
        local line = string_format("EDIT_MODE_LAYOUTS_UPDATED loaded layouts=%d timing=%s", count, timing)
        editModeLoadedLine = line
        if NUSDiag then
            DiagLog("editmode", "%s", line)
        else
            pendingEditModeDiag = line
        end
    end
    ConfirmRequestedEditModeLayout()
    if NUS.TryAutoMigrateEditModeLayouts then
        NUS:TryAutoMigrateEditModeLayouts()
    end
    local cb = editModeReadyCallback
    if cb then
        editModeReadyCallback = nil
        cb()
    end
end)

local function IsPackInstalledForEditModeMigration(inst)
    if type(inst) ~= "table" or type(inst.installed) ~= "table" then return false end
    if inst.installed.account == false then return false end
    return inst.installed.account == true or inst.installed.version ~= nil
end

function NUS:TryAutoMigrateEditModeLayouts()
    if ns.IsForeverClient and ns.IsForeverClient() then return 0, "forever" end
    if ns.IsSourceAccount and ns.IsSourceAccount() then return 0, "source account" end
    local instObj = ns.Installer
    local hasMethod = instObj ~= nil and instObj.MigrateInstalledEditModeLayouts ~= nil
    local fallbackFn = (not hasMethod)
        and (ns.MigrateInstalledEditModeLayouts or ns.MigrateExistingEditModeLayouts) or nil
    if not hasMethod and not fallbackFn then return 0, "unavailable" end
    local sv = _G.NemUISwapSV
    local inst = ns.sv or (type(sv) == "table" and type(sv.installer) == "table" and sv.installer or nil)
    if not IsPackInstalledForEditModeMigration(inst) then
        return 0, "not_installed"
    end
    local meta = ns.Data and ns.Data.meta or nil
    local migVer = type(meta) == "table" and (meta.editModeMigrationVersion or meta.version) or nil
    if migVer == nil or type(meta.editModeMigrations) ~= "table" or next(meta.editModeMigrations) == nil then
        return 0, "no_migrations"
    end
    if inst.editModeMigrationVersion == migVer
        or (type(inst.installed) == "table" and inst.installed.editModeMigrationVersion == migVer) then
        return 0, "already_migrated"
    end
    if not (ns.IsEditModeLayoutsReady and ns.IsEditModeLayoutsReady()) then
        return 0, "not_ready"
    end
    if InCombatLockdown and InCombatLockdown() then
        if not self._pendingEditModeMigration then
            self._pendingEditModeMigration = true
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        return 0, "in_combat_deferred"
    end
    local changed, err
    if hasMethod then
        changed, err = instObj:MigrateInstalledEditModeLayouts()
    else
        changed, err = fallbackFn()
    end
    if type(changed) == "number" and changed > 0 then
        print(PREFIX .. string_format(
            L["Updated %d untouched Edit Mode anchors for cross-resolution alignment (your edits were preserved)."]
            or "Updated %d untouched Edit Mode anchors for cross-resolution alignment (your edits were preserved).",
            changed))
        DiagLog("editmode", "auto-migrated %d untouched anchor(s) to %s", changed, tostring(migVer))
    end
    return changed, err
end

function NUS:TryAutoMigrateSVAnchors()
    if ns.IsForeverClient and ns.IsForeverClient() then return 0, "forever" end
    if ns.IsSourceAccount and ns.IsSourceAccount() then return 0, "source account" end
    local migrateFn = (ns.Installer and ns.Installer.MigrateInstalledSVAnchors)
        and function() return ns.Installer:MigrateInstalledSVAnchors() end
        or ns.MigrateInstalledSVAnchors or ns.MigrateExistingSVAnchors
    if not migrateFn then return 0, "unavailable" end
    local changed, err = migrateFn()
    if type(changed) == "number" and changed > 0 then
        print(PREFIX .. string_format(
            L["Updated %d untouched addon anchor(s) for cross-resolution alignment (your edits were preserved)."]
            or "Updated %d untouched addon anchor(s) for cross-resolution alignment (your edits were preserved).",
            changed))
        DiagLog("install", "auto-migrated %d untouched SV anchor(s)", changed)
    end
    return changed, err
end

function NUS:RunManualEditModeMigration()
    if ns.IsForeverClient and ns.IsForeverClient() then
        print(PREFIX .. (L["Edit Mode layouts are already up to date."] or "Edit Mode layouts are already up to date."))
        return 0, "forever"
    end
    if InCombatLockdown and InCombatLockdown() then
        print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
        return 0, "in combat"
    end
    if ns.IsSourceAccount and ns.IsSourceAccount() then
        print(PREFIX .. (L["Edit Mode layouts are already up to date."] or "Edit Mode layouts are already up to date."))
        return 0, "source account"
    end
    local migrateFn = (ns.Installer and ns.Installer.MigrateInstalledEditModeLayouts)
        and function() return ns.Installer:MigrateInstalledEditModeLayouts() end
        or ns.MigrateInstalledEditModeLayouts or ns.MigrateExistingEditModeLayouts
    if not migrateFn then
        print(PREFIX .. (L["Edit Mode layouts are already up to date."] or "Edit Mode layouts are already up to date."))
        return 0, "unavailable"
    end
    local changed, err = migrateFn()
    if type(changed) == "number" and changed > 0 then
        print(PREFIX .. string_format(
            L["Updated %d untouched Edit Mode anchors for cross-resolution alignment (your edits were preserved)."]
            or "Updated %d untouched Edit Mode anchors for cross-resolution alignment (your edits were preserved).",
            changed))
        DiagLog("editmode", "manual migration updated %d untouched anchor(s)", changed)
    elseif err == nil or err == "already_migrated" then
        print(PREFIX .. (L["Edit Mode layouts are already up to date."] or "Edit Mode layouts are already up to date."))
    else
        print(PREFIX .. tostring(err))
    end
    return changed, err
end

function NUS:GetEditModeConfirmationState()
    if type(requestedEditModeLayout) ~= "table" then return nil end
    return {
        name = requestedEditModeLayout.name,
        activeLayout = requestedEditModeLayout.activeLayout,
        confirmed = requestedEditModeLayout.confirmed == true,
        npeRestricted = requestedEditModeLayout.npeRestricted == true,
    }
end
ns.GetEditModeConfirmationState = function() return NUS:GetEditModeConfirmationState() end

local function IsSafeNow()
    if InCombatLockdown and InCombatLockdown() then return false end
    local inCin = _G.InCinematic
    if inCin and inCin() then return false end
    return true
end

local function FlushSafeQueue()
    if not IsSafeNow() then return end
    safeFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    safeFrame:UnregisterEvent("CINEMATIC_STOP")
    local count = #safeQueue
    if count == 0 then return end
    local batch = safeQueue
    safeQueue = safeQueueAlt
    safeQueueAlt = batch
    for i = 1, count do
        local fn = batch[i]
        batch[i] = nil
        if fn then
            pcall(fn)
        end
    end
end
safeFrame:SetScript("OnEvent", FlushSafeQueue)

function ns.RunWhenSafe(fn)
    if type(fn) ~= "function" then return end
    if IsSafeNow() then
        fn()
        return
    end
    safeQueue[#safeQueue + 1] = fn
    safeFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    safeFrame:RegisterEvent("CINEMATIC_STOP")
end

local function HasInstalledPack(inst)
    return type(inst) == "table" and inst.installed ~= nil
        and (type(inst.installed) ~= "table" or next(inst.installed) ~= nil)
end

local function AnyCharUsedSwapper(chars)
    for _, c in pairs(chars or {}) do
        if type(c) == "table" and (c.currentMode ~= nil or c.onboardingDismissed) then
            return true
        end
    end
    return false
end

local function MigrateRegionalProfileKey(sv, profKey)
    if type(sv) ~= "table" or type(sv.profileKeys) ~= "table" or type(sv.profiles) ~= "table" then return end
    if type(profKey) ~= "string" or profKey == "" or sv.profileKeys[profKey] ~= nil then return end
    if ns.IsRegionalUniqueNames() ~= true then return end
    local twoName, firstName = ns.ReadRegionalTwoName()
    if not twoName or twoName ~= profKey or not firstName then return end
    local prefix = firstName .. " - "
    local blankProfile = sv.profileKeys[prefix]
    if ValidProfileName(blankProfile) and type(sv.profiles[blankProfile]) == "table" then
        sv.profileKeys[profKey] = blankProfile
        return
    end
    local matchedProfile, matchCount = nil, 0
    for ck, pn in pairs(sv.profileKeys) do
        if type(ck) == "string" and #ck > #prefix and ck:sub(1, #prefix) == prefix
            and ValidProfileName(pn) and type(sv.profiles[pn]) == "table" then
            matchedProfile = pn
            matchCount = matchCount + 1
            if matchCount > 1 then return end
        end
    end
    if matchCount == 1 and matchedProfile then
        sv.profileKeys[profKey] = matchedProfile
    end
end

local function MigrateToProfiles(sv, dashKey, profKey)
    RepairProfileStore(sv)

    if not sv.profilesMigrated then
        local orderedKeys = {}
        local seenKeys = {}
        local installedBy = sv.installer and type(sv.installer.installed) == "table"
            and sv.installer.installed.by or nil
        local hasPack = HasInstalledPack(sv.installer)

        -- N-2: migrate all characters with non-empty targets (never drop currentMode == nil);
        -- dedupe exact matches, stock DefaultTargets(), and pack charTemplate.targets.
        local function hasNonEmptyTargets(ck)
            local cd = type(sv.chars) == "table" and sv.chars[ck]
            return type(cd) == "table" and type(cd.targets) == "table" and next(cd.targets) ~= nil
        end

        if type(installedBy) == "string" and hasNonEmptyTargets(installedBy) then
            orderedKeys[#orderedKeys + 1] = installedBy
            seenKeys[installedBy] = true
        end
        if type(dashKey) == "string" and not seenKeys[dashKey] and hasNonEmptyTargets(dashKey) then
            orderedKeys[#orderedKeys + 1] = dashKey
            seenKeys[dashKey] = true
        end
        local remaining = {}
        for ck in pairs(sv.chars or {}) do
            if type(ck) == "string" and not seenKeys[ck] and hasNonEmptyTargets(ck) then
                remaining[#remaining + 1] = ck
            end
        end
        table.sort(remaining)
        for _, ck in ipairs(remaining) do
            orderedKeys[#orderedKeys + 1] = ck
        end

        local function BindMigratedChar(ck, pname)
            sv._migratedCharProfile = sv._migratedCharProfile or {}
            sv._migratedCharProfile[ck] = pname
        end

        local function FindMatchingProfile(targets)
            local checked = { Default = true }
            local nemP = sv.profiles[NEM_PROFILE]
            checked[NEM_PROFILE] = true
            if type(nemP) == "table" and type(nemP.targets) == "table" and TargetsEqual(nemP.targets, targets) then
                return NEM_PROFILE
            end
            local names = {}
            for pname in pairs(sv.profiles) do
                if not checked[pname] then names[#names + 1] = pname end
            end
            table.sort(names)
            for _, pname in ipairs(names) do
                local p = sv.profiles[pname]
                if type(p) == "table" and type(p.targets) == "table" and TargetsEqual(p.targets, targets) then
                    return pname
                end
            end
            return nil
        end

        local function UniqueProfileName(base)
            if sv.profiles[base] == nil then return base end
            local n = 2
            while sv.profiles[base .. " (" .. n .. ")"] ~= nil do
                n = n + 1
            end
            return base .. " (" .. n .. ")"
        end

        -- S4: "Default" is always seeded stock (never overwritten from a customized character).
        if type(sv.profiles["Default"]) ~= "table" then
            sv.profiles["Default"] = { targets = DefaultTargets(), dmSeeded = true }
        end

        local packTemplateTargets
        if hasPack and ns.Data and type(ns.Data.addons) == "table" then
            local packSwap = ns.Data.addons.NemUISwap
            local swapData = type(packSwap) == "table"
                and type(packSwap.account) == "table"
                and type(packSwap.account.NemUISwapSV) == "table"
                and packSwap.account.NemUISwapSV.data or nil
            if type(swapData) == "function" then
                local ok, res = pcall(swapData)
                swapData = ok and res or nil
            elseif type(swapData) == "table" and ns.Materialize then
                local ok, res = pcall(ns.Materialize, swapData)
                if ok and type(res) == "table" then swapData = res end
            end
            local holder = (type(swapData) == "table" and swapData)
                or (type(packSwap) == "table" and packSwap) or nil
            local rawTpl = holder
                and ((type(holder.profileTemplate) == "table" and holder.profileTemplate.targets)
                    or (type(holder.charTemplate) == "table" and holder.charTemplate.targets))
            if type(rawTpl) == "table" and next(rawTpl) ~= nil then
                packTemplateTargets = CleanTargetsCopy(rawTpl)
            end
        end

        local createdProfiles = {}

        for _, ck in ipairs(orderedKeys) do
            local rawTargets = sv.chars[ck].targets
            if not IsDefaultTargets(rawTargets) then
                local cleaned = CleanTargetsCopy(rawTargets)
                if hasPack and ck == installedBy and sv.profiles[NEM_PROFILE] == nil then
                    sv.profiles[NEM_PROFILE] = { targets = cleaned, dmSeeded = true }
                    BindMigratedChar(ck, NEM_PROFILE)
                    createdProfiles[#createdProfiles + 1] = NEM_PROFILE
                elseif hasPack and packTemplateTargets and TargetsEqual(cleaned, packTemplateTargets) then
                    BindMigratedChar(ck, NEM_PROFILE)
                else
                    local matched = FindMatchingProfile(cleaned)
                    if matched then
                        BindMigratedChar(ck, matched)
                    else
                        local uname = UniqueProfileName(ck)
                        sv.profiles[uname] = { targets = cleaned, dmSeeded = true }
                        BindMigratedChar(ck, uname)
                        createdProfiles[#createdProfiles + 1] = uname
                    end
                end
            end
        end

        if #createdProfiles > 0 then
            print(PREFIX .. string_format(
                L["Migrated swap profiles: %s. Manage profiles in /nemui -> Profiles."]
                    or "Migrated swap profiles: %s. Manage profiles in /nemui -> Profiles.",
                table.concat(createdProfiles, ", ")))
        end

        sv.profilesMigrated = 1
    end

    if type(sv._migratedCharProfile) == "table" and dashKey ~= nil and sv._migratedCharProfile[dashKey] then
        local pname = sv._migratedCharProfile[dashKey]
        if sv.profileKeys[profKey] == nil and type(sv.profiles[pname]) == "table" then
            sv.profileKeys[profKey] = pname
        end
        sv._migratedCharProfile[dashKey] = nil
        if next(sv._migratedCharProfile) == nil then
            sv._migratedCharProfile = nil
        end
    end

    if profKey ~= nil then
        MigrateRegionalProfileKey(sv, profKey)
    end
end

function NUS:GetTargets()
    return self.profile and self.profile.targets
end

function NUS:InitDB()
    if type(_G.NemUISwapSV) ~= "table" then _G.NemUISwapSV = {} end
    local sv = _G.NemUISwapSV
    MergeDefaults(sv, ACCOUNT_DEFAULTS)

    -- Keep prefs.showMinimap aligned with legacy minimap.hide on first migration.
    if sv.prefs.showMinimap == nil then
        sv.prefs.showMinimap = not (sv.minimap and sv.minimap.hide)
    elseif sv.minimap and sv.minimap.hide == true and sv.prefs.showMinimap == true and sv.onboarding == nil then
        sv.prefs.showMinimap = false
    end

    -- Language first: everything printed or built below reads the active strings.
    local loc = sv.localeOverride
    if not loc or loc == "auto" then loc = GetLocale() end
    L:ApplyLocale(loc)
    ns.LocalizePopups()

    local key = CharKey()
    local profKey = ProfileKey()
    local charEntry
    if key ~= nil then
        if type(sv.chars[key]) ~= "table" then
            sv.chars[key] = { currentMode = nil }
        end
        charEntry = sv.chars[key]
        self._unknownCharKey = false
    else
        -- F9: Unreadable character name (e.g. Forever regional surname nil/secret).
        -- Keep a session-only table that is never written to sv.chars, and skip ApplyPending.
        charEntry = { currentMode = nil }
        self._unknownCharKey = true
    end

    -- One-time cleanup: remove legacy per-character alias of sv.installer that multiplied SV size.
    for _, charData in pairs(sv.chars) do
        if type(charData) == "table" and charData.installer ~= nil then
            charData.installer = nil
        end
    end

    sv.installer = sv.installer or { verify = {}, selected = {} }
    sv.installer.verify = sv.installer.verify or {}
    sv.installer.selected = sv.installer.selected or {}
    if type(sv.installer.installed) == "table" and next(sv.installer.installed) == nil then
        sv.installer.installed = nil
    end
    ns.sv = sv.installer
    ns.GetBackupSV()

    -- D-1: repair, migrate legacy chars[].targets once, bind active profile via MakeProfileDB.
    if key ~= nil then
        MigrateToProfiles(sv, key, profKey)
    end
    local ui = ns.UI
    local makeProfileDB = (ui and ui.MakeProfileDB) or FallbackMakeProfileDB
    self.sv = sv
    self.db = charEntry
    if key ~= nil then
        self.profiles = makeProfileDB(sv, profKey, "Default")
    else
        sv.profiles = type(sv.profiles) == "table" and sv.profiles or {}
        if type(sv.profiles["Default"]) ~= "table" then
            sv.profiles["Default"] = {}
        end
        self.profiles = makeProfileDB({ profiles = sv.profiles, profileKeys = {} }, "_unknown", "Default")
    end
    self.profile = self.profiles:ActiveTable()
    EnsureDefaultTargets(self.profile)

    -- Part B / E1 / S3 / R2 onboarding migration: { setupComplete, seen = { [profKey] = true }, seenVersion, legacyMigrated, skipSetup }
    local hasPack = HasInstalledPack(sv.installer)
    if type(sv.onboarding) ~= "table" then
        sv.onboarding = {
            setupComplete = hasPack,
            seen = {},
            seenVersion = NUS_VERSION,
            legacyMigrated = true,
            skipSetup = false,
        }
        if hasPack then
            sv.onboarding.state = "pack_installed"
        elseif sv.onboardingDismissed
            or (sv.installer and sv.installer.onboardingDismissed)
            or self.db.onboardingDismissed then
            if key ~= nil then sv.onboarding.seen[profKey] = true end
            sv.onboarding.skipSetup = true
            sv.onboarding.state = "dismissed"
        elseif AnyCharUsedSwapper(sv.chars) then
            if key ~= nil then sv.onboarding.seen[profKey] = true end
            sv.onboarding.state = "swapper"
        else
            sv.onboarding.state = "unseen"
        end
    else
        if type(sv.onboarding.seen) ~= "table" then
            sv.onboarding.seen = {}
        end
        -- S3 / R2: one-time legacy onboarding.state conversion so legacy "dismissed"/"swapper"
        -- never marks future alts as seen, and legacy dismissed sets skipSetup = true.
        if not sv.onboarding.legacyMigrated then
            if sv.onboarding.setupComplete == nil then
                sv.onboarding.setupComplete = hasPack or (sv.onboarding.state == "pack_installed")
            elseif not sv.onboarding.setupComplete and hasPack then
                sv.onboarding.setupComplete = true
            end
            if sv.onboarding.state == "dismissed" then
                if key ~= nil then sv.onboarding.seen[profKey] = true end
                sv.onboarding.skipSetup = true
            elseif sv.onboarding.state == "swapper" then
                if key ~= nil then sv.onboarding.seen[profKey] = true end
            end
            if sv.onboardingDismissed
                or (sv.installer and sv.installer.onboardingDismissed)
                or self.db.onboardingDismissed then
                if key ~= nil then sv.onboarding.seen[profKey] = true end
                sv.onboarding.skipSetup = true
            end
            sv.onboarding.legacyMigrated = true
        elseif sv.onboarding.setupComplete == nil then
            sv.onboarding.setupComplete = hasPack
        end
        if sv.onboarding.setupComplete then
            sv.onboarding.state = "pack_installed"
        end
        if sv.onboarding.seenVersion ~= NUS_VERSION then
            sv.onboarding.seenVersion = NUS_VERSION
        end
    end
    -- Migrate legacy per-character completion/dismissal signals into onboarding.seen[profKey].
    if key ~= nil then
        local instVerify = sv.installer and type(sv.installer.verify) == "table" and sv.installer.verify[key] ~= nil
        local instByMe = sv.installer and type(sv.installer.installed) == "table" and sv.installer.installed.by == key
        if self.db.currentMode ~= nil or self.db.altPromptDismissed or self.db.onboardingDismissed
            or instVerify or instByMe then
            sv.onboarding.seen[profKey] = true
        end
    end

    MigrateTargets(self.profile)
    local dropped = RepairTargets(self.profile)
    SeedDamageMeter(self.profile)
    local initRole = IsHealerRole()
    if initRole ~= nil then
        self.db.lastRole = initRole
    end
    if self.db.profileDirty or self.db.swapIncomplete then
        configurationDirty = true
    end
    if dropped > 0 then
        print(PREFIX .. string_format(L["ignored %d malformed saved targets."], dropped))
    end
    return self.db
end

-- Handlers
local function ExpandPath(path)
    if type(path) ~= "string" then return path end
    if path:find("{char}", 1, true) then
        local key = ProfileKey()
        path = path:gsub("{char}", function() return key end)
    end
    if path:find("{guid}", 1, true) then
        if type(UnitGUID) ~= "function" then return nil, "player GUID unavailable" end
        local ok, guid = pcall(UnitGUID, "player")
        if not ok or IsSecretValue(guid) or type(guid) ~= "string" or guid == "" then
            return nil, "player GUID unavailable"
        end
        path = path:gsub("{guid}", function() return guid end)
    end
    return path
end

local KNOWN_GLOBAL_OWNERS = {
    CHATTYNATOR_CURRENT_PROFILE = "Chattynator",
    BAGANATOR_CURRENT_PROFILE = "Baganator",
    PLATYNATOR_CURRENT_PROFILE = "Platynator",
    SYNDICATOR_CURRENT_PROFILE = "Syndicator",
}

local function ResolveGlobalOwner(globalName, target)
    if type(target) == "table" and type(target.addon) == "string" and target.addon ~= "" then
        return target.addon
    end
    if C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo and C_AddOns.GetAddOnMetadata then
        local count = C_AddOns.GetNumAddOns() or 0
        for i = 1, count do
            local addonName = C_AddOns.GetAddOnInfo(i)
            if type(addonName) == "string" and addonName ~= "" then
                for _, field in ipairs({ "SavedVariables", "SavedVariablesPerCharacter" }) do
                    local declared = C_AddOns.GetAddOnMetadata(addonName, field)
                    if type(declared) == "string" then
                        for name in declared:gmatch("[^,%s]+") do
                            if name == globalName then
                                return addonName
                            end
                        end
                    end
                end
            end
        end
    end
    return KNOWN_GLOBAL_OWNERS[globalName]
end

local function SetPath(path, value, target)
    if type(path) ~= "string" or path == "" then return false, "empty path" end
    -- A trailing or doubled dot would resolve to the key "", which writes a junk field
    -- into somebody else's saved variables rather than failing.
    if path:find("^%.") or path:find("%.$") or path:find("%.%.", 1, true) then
        return false, "incomplete path"
    end
    local expanded, expErr = ExpandPath(path)
    if not expanded then
        return false, expErr or "path unavailable"
    end
    path = expanded
    if path == "MiniAurasDB.ActiveProfile" or path == "MiniCCDB.ActiveProfile" then
        -- MiniAuras keeps the live settings at the top level of its database and only
        -- copies them into Profiles[name] on switch, so moving the pointer alone
        -- overwrites the destination profile with the old values on the next save.
        return false, "use the 'miniauras' target type, not a global path, for MiniAuras profiles"
    end
    local parts = { strsplit(".", path) }
    if #parts == 1 then
        local owner = ResolveGlobalOwner(parts[1], target)
        if owner and C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded(owner) then
            return false, owner .. " not loaded", "unloaded"
        end
        _G[parts[1]] = value
        return true
    end
    local tbl = _G
    for i = 1, #parts - 1 do
        tbl = tbl[parts[i]]
        if type(tbl) ~= "table" then
            -- A missing root saved variable means its addon is not loaded this session; that
            -- target applies on the next swap after it loads, like a single-part global.
            if i == 1 then
                local owner = ResolveGlobalOwner(parts[1], target)
                if not (owner and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(owner)) then
                    return false, (owner or parts[1]) .. " not loaded", "unloaded"
                end
            end
            return false, parts[i] .. " not loaded"
        end
    end
    tbl[parts[#parts]] = value
    return true
end

local function GetPath(path)
    if type(path) ~= "string" or path == "" then return nil end
    local expanded = ExpandPath(path)
    if not expanded then return nil end
    path = expanded
    local parts = { strsplit(".", path) }
    local tbl = _G
    for i = 1, #parts - 1 do
        tbl = tbl[parts[i]]
        if type(tbl) ~= "table" then return nil end
    end
    return tbl[parts[#parts]]
end

-- Aspect-fit UI Scale constants & helpers (packed in one table to stay well under Lua 5.1's 200-local cap).
local ASPECT = {
    REF           = 16 / 9,
    TOLERANCE     = 0.005,
    MIN_CLAMP     = 1.25,
    MAX_CLAMP     = 4.0,
    UISCALE_FLOOR = 0.65,
    MATCH_EPSILON = 0.005,
}

function NUS:GetViewportAspect()
    local w, h
    local getPhysSize = _G.GetPhysicalScreenSize
    if type(getPhysSize) == "function" then
        local ok, pw, ph = pcall(getPhysSize)
        if ok and not IsSecretValue(pw) and not IsSecretValue(ph)
            and type(pw) == "number" and type(ph) == "number" and pw > 0 and ph > 0 then
            w, h = pw, ph
        end
    end
    if not w and UIParent and type(UIParent.GetSize) == "function" then
        local ok, uw, uh = pcall(UIParent.GetSize, UIParent)
        if ok and not IsSecretValue(uw) and not IsSecretValue(uh)
            and type(uw) == "number" and type(uh) == "number" and uw > 0 and uh > 0 then
            w, h = uw, uh
        end
    end
    if not w or not h then
        return nil
    end
    local ratio = w / h
    if ratio < ASPECT.MIN_CLAMP then ratio = ASPECT.MIN_CLAMP end
    if ratio > ASPECT.MAX_CLAMP then ratio = ASPECT.MAX_CLAMP end
    return ratio
end

function NUS:IsAspectFitUiScaleEnabled()
    if ns.IsForeverClient and ns.IsForeverClient() then return false end
    local sv = _G.NemUISwapSV
    if type(sv) == "table" and sv.aspectFitUiScale == false then return false end
    return ns.GetPrefs().aspectFitUiScale ~= false
end

function NUS:ResolveEffectiveUiScale(baseValue, aspectOverride)
    local base = tonumber(baseValue)
    if not base or base <= 0 then
        return baseValue
    end
    if not self:IsAspectFitUiScaleEnabled() then
        return tostring(baseValue)
    end
    local aspect = aspectOverride
    if aspect == nil then
        aspect = self:GetViewportAspect()
    end
    if type(aspect) ~= "number" or aspect <= 0 then
        -- Fail-closed on UNKNOWN viewport aspect: preserve canonical baseScale unchanged.
        return tostring(baseValue)
    end
    if aspect < ASPECT.MIN_CLAMP then aspect = ASPECT.MIN_CLAMP end
    if aspect > ASPECT.MAX_CLAMP then aspect = ASPECT.MAX_CLAMP end
    if aspect >= ASPECT.REF - ASPECT.TOLERANCE then
        return tostring(baseValue)
    end
    local scaled = math.floor((base * (aspect / ASPECT.REF)) * 100 + 0.5) / 100
    local eff = math_max(ASPECT.UISCALE_FLOOR, math_min(base, scaled))
    return string_format("%.2f", eff)
end

function ASPECT.EffectiveTargetValue(t, rawVal)
    if type(t) == "table" and t.type == "cvar" and t.cvar == "uiScale"
        and type(rawVal) == "string" and rawVal ~= "" then
        return tostring(NUS:ResolveEffectiveUiScale(rawVal))
    end
    return rawVal
end

function ASPECT.ValuesMatchForTarget(t, live, expected)
    if live == nil or expected == nil then return false end
    if type(t) == "table" and t.type == "cvar" and t.cvar == "uiScale" then
        local ln, en = tonumber(live), tonumber(expected)
        if ln and en then
            return math.abs(ln - en) <= ASPECT.MATCH_EPSILON
        end
    end
    return tostring(live) == tostring(expected)
end

function ASPECT.FormatLiveTargetValue(t, live)
    if type(t) == "table" and t.type == "cvar" and t.cvar == "uiScale" then
        local ln = tonumber(live)
        if ln then return string_format("%.2f", ln) end
    end
    return tostring(live)
end

function ASPECT.CaptureTargetCvarValue(t, mode, rawLive)
    if type(t) == "table" and t.cvar == "uiScale" then
        local existing = t[mode]
        if type(existing) == "string" and existing ~= "" then
            local eff = ASPECT.EffectiveTargetValue(t, existing)
            if ASPECT.ValuesMatchForTarget(t, rawLive, eff) then
                return existing
            end
        end
        local ln = tonumber(rawLive)
        if ln then return string_format("%.2f", ln) end
    end
    return tostring(rawLive)
end

ns.GetViewportAspect = function() return NUS:GetViewportAspect() end
ns.ResolveEffectiveUiScale = function(baseValue, aspectOverride)
    return NUS:ResolveEffectiveUiScale(baseValue, aspectOverride)
end

local function SetCVarValue(cvar, value)
    if type(cvar) ~= "string" or cvar == "" then return false, "no cvar" end
    local appliedValue = tostring(value)
    if cvar == "uiScale" then
        appliedValue = tostring(NUS:ResolveEffectiveUiScale(value))
        local okUse, curUse = pcall(C_CVar.GetCVar, "useUiScale")
        if not (okUse and curUse ~= nil and not IsSecretValue(curUse) and tostring(curUse) == "1") then
            local called, enabled = pcall(C_CVar.SetCVar, "useUiScale", "1")   -- uiScale requires useUiScale.
            if not called then return false, tostring(enabled) end
            if enabled == false then return false, "SetCVar failed: useUiScale" end
        end
    end
    local okLive, liveVal = pcall(C_CVar.GetCVar, cvar)
    if okLive and liveVal ~= nil and not IsSecretValue(liveVal) then
        local matches = (tostring(liveVal) == appliedValue)
        if not matches and cvar == "uiScale" then
            local ln, an = tonumber(liveVal), tonumber(appliedValue)
            if ln and an and math.abs(ln - an) < 0.0005 then
                matches = true
            end
        end
        if matches then
            if cvar == "uiScale" and type(_G.NemUISwapSV) == "table" then
                _G.NemUISwapSV.lastManagedUiScale = appliedValue
            end
            return true, appliedValue
        end
    end
    local called, ok = pcall(C_CVar.SetCVar, cvar, appliedValue)
    if not called then return false, tostring(ok) end
    if ok == false then return false, "SetCVar failed: " .. cvar end
    if cvar == "uiScale" and type(_G.NemUISwapSV) == "table" then
        _G.NemUISwapSV.lastManagedUiScale = appliedValue
    end
    return true, appliedValue
end

local function SetSamProfile(setName)
    local SAM = _G.SimpleAddonManager
    if not (SAM and SAM.GetDb and SAM.GetModule) then return false, "SimpleAddonManager not loaded" end
    local db = SAM:GetDb()
    if not (db and db.sets and db.sets[setName]) then
        return false, string_format("SAM profile '%s' not found", tostring(setName))
    end
    local profile = SAM:GetModule("Profile")
    if not profile then return false, "SAM Profile module unavailable" end
    local ok = pcall(profile.LoadAddonsFromProfile, profile, setName)
    if not ok then return false, string_format("SAM failed to load profile '%s'", tostring(setName)) end
    return true
end

local function SetEditModeLayout(name)
    if type(name) ~= "string" or name == "" then return false, "no layout name" end
    if not (C_EditMode and C_EditMode.GetLayouts and C_EditMode.SetActiveLayout) then
        return false, "Edit Mode API unavailable"
    end
    local getOk, info = pcall(C_EditMode.GetLayouts)
    if not getOk or type(info) ~= "table" or type(info.layouts) ~= "table" then
        return false, "no layouts"
    end
    local presetCount = EditModePresetCount()
    for i, layout in ipairs(info.layouts) do
        if type(layout) == "table" and layout.layoutName == name then
            local targetIdx = i + presetCount
            local npe = IsPlayerNPERestricted()
            if info.activeLayout == targetIdx then
                requestedEditModeLayout = {
                    name = name,
                    activeLayout = targetIdx,
                    confirmed = true,
                    npeRestricted = npe,
                }
                DiagLog("editmode", "already active activeLayout=%d (%s) npeRestricted=%s",
                    targetIdx, name, tostring(npe))
                return true, "already active", npe
            end
            requestedEditModeLayout = {
                name = name,
                activeLayout = targetIdx,
                confirmed = false,
                npeRestricted = npe,
            }
            local ok, err = pcall(C_EditMode.SetActiveLayout, targetIdx)
            if not ok then
                requestedEditModeLayout = nil
                return false, tostring(err)
            end
            DiagLog("editmode", "requested activeLayout=%d (%s) npeRestricted=%s",
                targetIdx, name, tostring(npe))
            return true, "requested", npe
        end
    end
    return false, "layout '" .. name .. "' not found"
end

function ns.OpenMyslotUI()
    if InCombatLockdown and InCombatLockdown() then
        print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
        return false, "in combat"
    end
    if _G.LibStub then
        local ok, lib = pcall(_G.LibStub, "Myslot-5.0", true)
        if ok and type(lib) == "table" and type(lib.MainFrame) == "table"
            and type(lib.MainFrame.Show) == "function" then
            pcall(lib.MainFrame.Show, lib.MainFrame)
            return true
        end
    end
    if SlashCmdList and type(SlashCmdList["MYSLOT"]) == "function" then
        pcall(SlashCmdList["MYSLOT"], "")
        return true
    end
    print(PREFIX .. (L["Myslot is not loaded. Enable Myslot to import class keybinds."]
        or "Myslot is not loaded. Enable Myslot to import class keybinds."))
    return false, "not loaded"
end

-- Mirrors MiniAuras Core/Profiles/ProfileManager.lua M.PayloadKeys (including DisableNumbers
-- added in MiniAuras 5.50.0, keeping FontScale for older versions). SetMiniAurasProfile also
-- unions keys from the outgoing and incoming saved profiles so future MiniAuras keys survive.
local MINIAURAS_PAYLOAD_KEYS = {
    GlowType = true, FontScale = true, ConfigureBlizzardNameplates = true,
    DisableSwipe = true, DisableNumbers = true, IconZoom = true,
    ColorCountdownByTime = true, CountdownColors = true,
    FadeWithParent = true, Modules = true,
}

local function MutateTableInPlace(target, source)
    for key in pairs(target) do
        if source[key] == nil then target[key] = nil end
    end
    for key, value in pairs(source) do
        if type(value) == "table" and type(target[key]) == "table" then
            MutateTableInPlace(target[key], value)
        else
            target[key] = DeepCopy(value)
        end
    end
end

function NUS:SetMiniAurasProfile(name)
    if type(name) ~= "string" or name == "" then return false, "no MiniAuras profile name" end
    local db = _G.MiniAurasDB
    if type(db) ~= "table" then
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("MiniAuras")
        return false, "MiniAuras not loaded", (not loaded) and "unloaded" or nil
    end
    if type(db.Profiles) ~= "table" or type(db.Profiles[name]) ~= "table" then
        return false, string_format("MiniAuras profile '%s' not found", name)
    end
    if db.ActiveProfile == name then return true end
    local payload = DeepCopy(db.Profiles[name])
    local active = db.ActiveProfile
    local outSlot = (type(active) == "string" and active ~= "" and type(db.Profiles[active]) == "table")
        and db.Profiles[active] or nil

    local swapKeys = {}
    for key in pairs(MINIAURAS_PAYLOAD_KEYS) do
        swapKeys[key] = true
    end
    if outSlot then
        for key in pairs(outSlot) do
            if key ~= "Profiles" and key ~= "ActiveProfile" then
                swapKeys[key] = true
            end
        end
    end
    for key in pairs(payload) do
        if key ~= "Profiles" and key ~= "ActiveProfile" then
            swapKeys[key] = true
        end
    end

    if type(active) == "string" and active ~= "" then
        local slot = outSlot or {}
        for key in pairs(swapKeys) do
            if db[key] ~= nil then
                slot[key] = DeepCopy(db[key])
            elseif MINIAURAS_PAYLOAD_KEYS[key] then
                slot[key] = nil
            end
        end
        db.Profiles[active] = slot
    end
    for key in pairs(swapKeys) do
        if type(payload[key]) == "table" and type(db[key]) == "table" then
            MutateTableInPlace(db[key], payload[key])
        elseif payload[key] ~= nil then
            db[key] = DeepCopy(payload[key])
        else
            db[key] = nil
        end
    end
    db.ActiveProfile = name
    -- MiniAuras' own SwitchProfile also runs its private FillDefaults and Refresh, neither
    -- of which is reachable from here. The swap always ends in a reload, which is where
    -- MiniAuras fills defaults and rebuilds its frames; without that reload this write is
    -- staged data only and its UI will not follow.
    return true
end

-- AceDB-3.0 keeps every live database in its own registry, which is authoritative: it needs
-- no shape guessing, it exposes the real profile names, and its SetProfile fires the owning
-- addon's OnProfileChanged rather than writing a key behind its back.
local function AceDBRegistry()
    if type(LibStub) ~= "table" and type(LibStub) ~= "function" then return nil end
    local ok, lib = pcall(LibStub, "AceDB-3.0", true)
    if not ok or type(lib) ~= "table" or type(lib.db_registry) ~= "table" then return nil end
    return lib.db_registry
end

--- The root database backed by the saved-variable global `svName`, or nil.
local function FindAceDB(svName)
    if type(svName) ~= "string" or svName == "" then return nil end
    local registry = AceDBRegistry()
    if not registry then return nil end
    local sv = rawget(_G, svName)
    if type(sv) ~= "table" then return nil end
    for db in pairs(registry) do
        -- Namespaces are registered alongside their parent but follow its profile, so only a
        -- root database is switchable. AceDB:New also accepts a table with no global at all,
        -- which simply never matches here.
        local ok, isRoot = pcall(function()
            return rawget(db, "parent") == nil and rawget(db, "sv") == sv
        end)
        if ok and isRoot then return db end
    end
    return nil
end

local function AceDBProfiles(db)
    local ok, names = pcall(db.GetProfiles, db)
    if not ok or type(names) ~= "table" then return {} end
    table.sort(names)
    return names
end

function NUS:SetAceDBProfile(svName, name)
    if type(name) ~= "string" or name == "" then return false, "no profile name" end
    local db = FindAceDB(svName)
    if not db then
        -- No saved variable, or its owning addon is not loaded: a soft skip, not a failure.
        local owner = type(svName) == "string" and svName ~= "" and ResolveGlobalOwner(svName) or nil
        local unloaded = type(svName) == "string" and svName ~= "" and (type(rawget(_G, svName)) ~= "table"
            or (owner ~= nil and C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded(owner)))
        return false, string_format("%s not loaded", tostring(owner or svName)), unloaded and "unloaded" or nil
    end

    local ok, current = pcall(db.GetCurrentProfile, db)
    if ok and current == name then return true end

    -- SetProfile creates any profile it has not seen instead of refusing, so an unknown name
    -- would silently replace the user's settings with a blank profile.
    local known = false
    for _, profile in ipairs(AceDBProfiles(db)) do
        if profile == name then known = true; break end
    end
    if not known then
        return false, string_format("profile '%s' not found in %s", name, tostring(svName))
    end

    -- The switch fires third-party OnProfileChanged handlers. One of those erroring must not
    -- take the rest of the swap down with it.
    local fired, err = pcall(db.SetProfile, db, name)
    if not fired then return false, tostring(err) end
    return true
end

local function ResolveValue(t, mode)
    local isHealer = IsHealerRole()
    if isHealer == nil then
        isHealer = NUS.db and NUS.db.lastRole == true
    end
    if isHealer and t.healerOverride and t.healerOverride.enabled then
        local value = t.healerOverride[mode]
        if value and value ~= "" then return value end
    end
    return t[mode]
end

local function ApplyTarget(t, mode)
    local value = ResolveValue(t, mode)
    -- Blank value means "no change for this mode" across every target type.
    if value == nil or value == "" then
        local modeLabel = (mode == "pvp") and "PvP" or "PvE"
        return true, string_format(L["[skip] %s: not set for %s"] or "[skip] %s: not set for %s",
            tostring(t.label or t.type), modeLabel), false, true
    end
    if t.type == "cvar" then
        local ok, appliedOrErr = SetCVarValue(t.cvar, value)
        return ok, ok and string_format("%s = %s", t.cvar, tostring(appliedOrErr)) or appliedOrErr
    elseif t.type == "global" then
        -- An existing profileKeys target writes the pointer behind the addon's back. If AceDB
        -- is actually holding that database, switch it through the library instead so the
        -- addon reacts. Rewriting the saved target is not safe -- profileKeys is a shape other
        -- addons use too, and EnhanceQoL is one of them -- so the check is made live, and a
        -- database the registry does not know still takes the path write that works today.
        local aceSV = t.path:match("^([%w_]+)%.profileKeys%.{char}$")
                   or t.path:match("^([%w_]+)%.profileKeys%.{guid}$")
        if aceSV and FindAceDB(aceSV) then
            local switched, aceErr = NUS:SetAceDBProfile(aceSV, value)
            return switched, switched
                and string_format(L["%s profile -> %s"], t.label, tostring(value))
                or (t.label .. ": " .. tostring(aceErr))
        end
        local ok, err, reason = SetPath(t.path, value, t)
        if not ok and reason == "unloaded" then
            return true, string_format("|cffff9900[skip]|r %s: %s", t.label, tostring(err)), true, true
        end
        return ok, ok and string_format("%s -> %s", t.label, tostring(value)) or (t.label .. ": " .. tostring(err))
    elseif t.type == "addonSet" then
        if ns.NemAddonManager then
            -- force = true: a missing required dependency only means that one addon will
            -- not load, so warn about it rather than cancelling the whole UI swap. The
            -- Addon Manager window asks for confirmation instead.
            local ok, msg, report = ns.NemAddonManager:StageProfile(value, true)
            local hasWarning = false
            if ok and report and #report.missingRequired > 0 then
                msg = msg .. string_format(L[" |cffff9900(missing: %s)|r"],
                    table.concat(report.missingRequired, ", "))
                hasWarning = true
            end
            return ok, msg, hasWarning
        end
        return false, "NemAddonManager not loaded"
    elseif t.type == "sam" then
        local ok, err = SetSamProfile(value)
        return ok, ok and string_format(L["SAM set -> %s"], tostring(value)) or err
    elseif t.type == "editmode" then
        local ok, errOrStatus, npeRestricted = SetEditModeLayout(value)
        if not ok then
            return false, (t.label .. ": " .. tostring(errOrStatus))
        end
        if npeRestricted then
            return true, string_format(
                L["Edit Mode -> %s (requested; Edit Mode locked during Exile's Reach tutorial)"],
                tostring(value))
        end
        return true, string_format(L["Edit Mode -> %s (requested)"], tostring(value))
    elseif t.type == "acedb" then
        local ok, err, reason = NUS:SetAceDBProfile(t.sv, value)
        if not ok and reason == "unloaded" then
            return true, string_format("|cffff9900[skip]|r %s: %s", t.label, tostring(err)), true, true
        end
        return ok, ok and string_format(L["%s profile -> %s"], t.label, tostring(value))
            or (t.label .. ": " .. tostring(err))
    elseif t.type == "miniauras" then
        local ok, err, reason = NUS:SetMiniAurasProfile(value)
        if not ok and reason == "unloaded" then
            return true, string_format("|cffff9900[skip]|r %s: %s", t.label, tostring(err)), true, true
        end
        return ok, ok and string_format(L["MiniAuras profile -> %s"], tostring(value)) or (t.label .. ": " .. tostring(err))
    end
    return false, "unknown target type: " .. tostring(t.type)
end

-- Returns a function that puts back what ApplyTarget is about to change for one immediate
-- target, or nil when there is nothing to undo. Addon sets and SAM revert through
-- ResetAddOns, and cvar / editmode targets are deferred, so neither needs one.
function NUS:CaptureSwapUndo(t)
    if t.type == "acedb" or t.type == "global" then
        local aceSV
        if t.type == "acedb" then
            aceSV = t.sv
        elseif type(t.path) == "string" then
            aceSV = t.path:match("^([%w_]+)%.profileKeys%.{char}$")
                 or t.path:match("^([%w_]+)%.profileKeys%.{guid}$")
        end
        local db = aceSV and FindAceDB(aceSV)
        if db then
            local ok, prev = pcall(db.GetCurrentProfile, db)
            if not ok or type(prev) ~= "string" or IsSecretValue(prev) then return nil end
            return function() return (NUS:SetAceDBProfile(aceSV, prev)) end
        end
        if t.type == "global" and type(t.path) == "string" then
            local path, prev = t.path, GetPath(t.path)
            return function() return (SetPath(path, prev, t)) end
        end
    elseif t.type == "miniauras" then
        local db = _G.MiniAurasDB
        local prev = type(db) == "table" and db.ActiveProfile or nil
        if type(prev) ~= "string" or prev == "" or IsSecretValue(prev) then return nil end
        return function() return (NUS:SetMiniAurasProfile(prev)) end
    end
    return nil
end

-- Apply Mode
local pendingMode
local pendingToken, completedDeferred

local function ShouldDirectReload()
    return ns.GetPrefs().confirmReload ~= true
end

function NUS:ShouldDirectReload()
    return ShouldDirectReload()
end

function NUS:CancelPendingApply(keepBaseline)
    if not self.db then return false end
    local hadPending = self.db.pendingApply ~= nil
    self.db.pendingSwapToast = nil
    self.db.pendingSwapSummary = nil
    self._pendingApplyInCombat = false
    if not keepBaseline then
        self._stagedUndo = nil
        self._stagedMode = nil
        self._stagedAddonBaseline = nil
    end
    if not hadPending then return false end
    self.db.pendingApply = nil
    pendingToken, completedDeferred = nil, nil
    self:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    StaticPopup_Hide("NEMUISWAP_RELOAD")
    return true
end

function NUS._CaptureAddonBaseline(sv)
    local mgr = ns.NemAddonManager
    if not (mgr and mgr.GetNumAddOns and mgr.GetAddOnName) then return nil end
    local getState = mgr.GetAddOnEnableState
    if type(getState) ~= "function" then
        if type(mgr.IsAddOnEnabled) ~= "function" then return nil end
        local fallback = {}
        for i = 1, mgr:GetNumAddOns() do
            local name = mgr:GetAddOnName(i)
            if type(name) == "string" and name ~= ""
                and not (mgr.IsAddonHardLocked and mgr:IsAddonHardLocked(name)) then
                fallback[name] = { state = mgr:IsAddOnEnabled(name) and 2 or 0 }
            end
        end
        return fallback
    end

    sv = sv or NUS.sv or _G.NemUISwapSV
    local _, rawRealm = ns.SafeCall(UnitFullName, "player")
    rawRealm = ns.PlainString(rawRealm) or ns.PlainString((ns.SafeCall(GetRealmName)))
    local curRealm = type(rawRealm) == "string" and rawRealm:gsub("%s+", "") or nil
    local charEntries = {}
    local seenChars = {}
    local function addCharKey(ck)
        if type(ck) == "string" and ck ~= "" and not seenChars[ck] then
            seenChars[ck] = true
            local short, realm = ck:match("^([^%-]+)%-(.+)$")
            local sameRealmShort = nil
            if short and short ~= "" and curRealm and realm and realm:gsub("%s+", "") == curRealm then
                sameRealmShort = short
            end
            charEntries[#charEntries + 1] = { key = ck, short = sameRealmShort }
        end
    end
    if type(sv) == "table" and type(sv.chars) == "table" then
        for ck in pairs(sv.chars) do addCharKey(ck) end
    end
    local curKey = CharKey()
    if type(curKey) == "string" and curKey ~= "" then
        addCharKey(curKey)
    end
    local playerName = ns.ReadPlayerFirstName()
    if type(playerName) == "string" and playerName ~= "" and not seenChars[playerName] then
        seenChars[playerName] = true
        charEntries[#charEntries + 1] = { key = playerName, short = nil }
    end

    local snap = {}
    for i = 1, mgr:GetNumAddOns() do
        local name = mgr:GetAddOnName(i)
        if type(name) == "string" and name ~= ""
            and not (mgr.IsAddonHardLocked and mgr:IsAddonHardLocked(name)) then
            local rawState = getState(mgr, name, nil) or 0
            local entry = { state = rawState }
            if rawState == 1 then
                local perChar = {}
                for _, cinfo in ipairs(charEntries) do
                    local cs = getState(mgr, name, cinfo.key) or 0
                    if cs > 0 then
                        perChar[cinfo.key] = cs
                    elseif cinfo.short and not perChar[cinfo.short] then
                        local shortState = getState(mgr, name, cinfo.short) or 0
                        if shortState > 0 then
                            perChar[cinfo.short] = shortState
                        end
                    end
                end
                entry.chars = perChar
            end
            snap[name] = entry
        end
    end
    return snap
end

function NUS._RestoreAddonBaseline(snap)
    local mgr = ns.NemAddonManager
    if not mgr or type(snap) ~= "table" then return end
    if mgr.ResetAddOns then pcall(mgr.ResetAddOns, mgr) end
    if not (mgr.EnableAddOn and mgr.DisableAddOn) then return end
    local getState = mgr.GetAddOnEnableState
    local mutated = false
    for name, rawEntry in pairs(snap) do
        if not (mgr.IsAddonHardLocked and mgr:IsAddonHardLocked(name)) then
            local wantState, chars
            if type(rawEntry) == "table" then
                wantState = rawEntry.state or 0
                chars = rawEntry.chars
            else
                wantState = rawEntry and 2 or 0
            end
            local curState = type(getState) == "function"
                and (getState(mgr, name, nil) or 0)
                or ((mgr.IsAddOnEnabled and mgr:IsAddOnEnabled(name)) and 2 or 0)
            if curState ~= wantState then
                mutated = true
                if wantState == 2 then
                    pcall(mgr.EnableAddOn, mgr, name, nil)
                elseif wantState == 0 then
                    pcall(mgr.DisableAddOn, mgr, name, nil)
                elseif wantState == 1 then
                    pcall(mgr.DisableAddOn, mgr, name, nil)
                    if type(chars) == "table" then
                        for charId, charState in pairs(chars) do
                            if type(charState) == "number" and charState > 0 then
                                pcall(mgr.EnableAddOn, mgr, name, charId)
                            end
                        end
                    end
                end
            end
        end
    end
    if mutated and mgr.SaveAddOns then pcall(mgr.SaveAddOns, mgr) end
end

function NUS:_RevertAndCancelStagedSwap()
    if not self.db then return false end
    local hadPending = self.db.pendingApply ~= nil
    if not self:HasStagedSwap() then return false end
    if InCombatLockdown() then
        return self:CancelPendingApply(true)
    end
    local undo = self._stagedUndo
    local addonBaseline = self._stagedAddonBaseline
    if addonBaseline ~= nil then
        NUS._RestoreAddonBaseline(addonBaseline)
    end
    if type(undo) == "table" then
        for i = #undo, 1, -1 do
            pcall(undo[i])
        end
    end
    self:CancelPendingApply()
    return hadPending
end

function NUS:HasStagedSwap()
    return (self.db and self.db.pendingApply ~= nil)
        or (type(self._stagedUndo) == "table" and #self._stagedUndo > 0)
        or type(self._stagedAddonBaseline) == "table"
end

function NUS:UndoStagedSwap()
    if InCombatLockdown() then
        print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
        return false
    end
    local hasPending = self.db and self.db.pendingApply ~= nil
    local undo = self._stagedUndo
    local addonBaseline = self._stagedAddonBaseline
    local stagedMode = self._stagedMode
        or (type(self.db and self.db.pendingApply) == "table" and self.db.pendingApply.mode)
        or (type(self.db and self.db.pendingApply) == "string" and self.db.pendingApply)
    if not hasPending and (type(undo) ~= "table" or #undo == 0) and addonBaseline == nil then
        print(PREFIX .. (L["No staged swap to undo."] or "No staged swap to undo."))
        return false
    end

    if addonBaseline ~= nil then
        NUS._RestoreAddonBaseline(addonBaseline)
    end
    local reverted = true
    if type(undo) == "table" then
        for i = #undo, 1, -1 do
            local called, undone = pcall(undo[i])
            if not called or undone == false then reverted = false end
        end
    end
    self:CancelPendingApply()
    configurationDirty = true
    if self.RefreshApplyButtons then self:RefreshApplyButtons() end
    if self.UpdateMinimap then self:UpdateMinimap() end
    if self.RefreshOptions then self:RefreshOptions() end

    local modeLabel = stagedMode and stagedMode:upper() or "UI"
    DiagLog("swap", "UndoStagedSwap(%s) reverted=%s", modeLabel, tostring(reverted))
    if reverted then
        print(PREFIX .. string_format(
            L["Undid staged |cffffd100%s|r swap; current mode unchanged."]
                or "Undid staged |cffffd100%s|r swap; current mode unchanged.",
            modeLabel))
    else
        print(PREFIX .. string_format(
            L["Cancelled staged |cffffd100%s|r swap; some changes could not be undone."]
                or "Cancelled staged |cffffd100%s|r swap; some changes could not be undone.",
            modeLabel))
    end
    return reverted
end

function NUS:MarkConfigurationDirty()
    if self:_RevertAndCancelStagedSwap() then
        print(PREFIX .. L["staged swap cancelled because its targets changed; apply again."])
    end
    configurationDirty = true
    if self.RefreshApplyButtons then self:RefreshApplyButtons() end
end

function NUS:IsConfigurationDirty()
    return configurationDirty
end

function NUS:CanApplyMode(mode)
    if not self.db or (mode ~= "pve" and mode ~= "pvp") then return false end
    return configurationDirty or self.db.pendingApply ~= nil or self.db.currentMode ~= mode
end

function NUS:ResolveCVarPreset(key, pve, pvp, presetKey, presetPve, presetPvp)
    if presetKey and key == presetKey then
        if pve == "" and presetPve then pve = presetPve end
        if pvp == "" and presetPvp then pvp = presetPvp end
    end
    return pve, pvp
end

local function ApplyTargetSafely(target, mode)
    local called, ok, message, isWarning, skipped = pcall(ApplyTarget, target, mode)
    if not called then
        return false, string_format("%s: %s", tostring(target.label or target.type or "target"), tostring(ok)), true, false
    end
    if not ok then return false, tostring(message or "target failed"), true, false end
    return true, message, isWarning and true or false, skipped and true or false
end

-- Inline "Don't show again" checkbox attached safely to Blizzard's reused StaticPopup frames.
local function AttachDontShowCheckbox(dialog, getChecked, onToggle, tipText)
    if not dialog then return end
    local anchor = (dialog.ButtonContainer and dialog.ButtonContainer.Button2) or dialog.button2 or dialog
    local cb = dialog.nemDontShowCheck
    if not cb then
        cb = CreateFrame("CheckButton", nil, dialog, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.nemTip or (L["Don't show again"] or "Don't show again"), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        dialog.nemDontShowCheck = cb
    end
    cb.nemTip = tipText
    cb:ClearAllPoints()
    if anchor == dialog then
        cb:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -12, 12)
    else
        cb:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
    end
    cb:SetChecked(getChecked and getChecked() or false)
    cb:SetScript("OnClick", function(self)
        if onToggle then onToggle(self:GetChecked() and true or false) end
    end)
    cb:Show()
end

local function DetachDontShowCheckbox(dialog)
    if dialog and dialog.nemDontShowCheck then
        dialog.nemDontShowCheck:Hide()
    end
end

-- Popup text is filled in by ns.LocalizePopups() at login; the locale isn't picked yet at load time.
StaticPopupDialogs["NEMUISWAP_RELOAD"] = {
    text = "",
    button1 = "",
    button2 = "",
    button3 = "",
    OnAccept = function() ReloadUI() end,   -- Tainted swaps require a hardware-event reload.
    OnAlt = function() NUS:UndoStagedSwap() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local roleChangedMode
StaticPopupDialogs["NEMUISWAP_ROLE_CHANGED"] = {
    text = "|cff26d1ffNem: UI Swap|r\n\n%s",
    button1 = "",
    button2 = "",
    OnAccept = function(self)
        local mode = roleChangedMode or (self and self.data)
        roleChangedMode = nil
        if mode ~= "pve" and mode ~= "pvp" then mode = NUS.db and NUS.db.currentMode end
        if mode then NUS:ApplyMode(mode, true) end
    end,
    OnCancel = function() roleChangedMode = nil end,
    OnShow = function(self)
        AttachDontShowCheckbox(self,
            function() return not ns.GetPrefs().promptOnRoleChange end,
            function(checked)
                ns.GetPrefs().promptOnRoleChange = not checked
                if NUS.RefreshOptions then NUS:RefreshOptions() end
            end,
            L["Don't show role change prompts again. Re-enable in /nemui Preferences."]
                or "Don't show role change prompts again. Re-enable in /nemui Preferences.")
    end,
    OnHide = DetachDontShowCheckbox,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["NEMUISWAP_INSTANCE_SWAP"] = {
    text = "",
    button1 = "",
    button2 = "",
    OnAccept = function(self)
        local targetMode = self and self.data
        NUS._snoozedInstanceKey = nil
        if targetMode == "pve" or targetMode == "pvp" then
            NUS:ApplyMode(targetMode, true)
        end
    end,
    OnCancel = function()
        if NUS._lastPromptedInstanceKey then
            NUS._snoozedInstanceKey = NUS._lastPromptedInstanceKey
        end
    end,
    OnShow = function(self)
        AttachDontShowCheckbox(self,
            function() return not ns.GetPrefs().promptOnInstanceSwap end,
            function(checked)
                ns.GetPrefs().promptOnInstanceSwap = not checked
                if NUS.RefreshOptions then NUS:RefreshOptions() end
            end,
            L["Don't show instance swap prompts again. Re-enable in /nemui Preferences."]
                or "Don't show instance swap prompts again. Re-enable in /nemui Preferences.")
    end,
    OnHide = DetachDontShowCheckbox,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["NEMUISWAP_LANG_RELOAD"] = {
    text = "",
    button1 = "",
    button2 = "",
    OnAccept = function(self)
        if InCombatLockdown() then
            print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
            return
        end
        local key = self and self.data
        if NUS.sv and type(key) == "string" then
            NUS.sv.localeOverride = key
            ReloadUI()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function HasEnabledHealerOverride(targets)
    if type(targets) ~= "table" then return false end
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled and t.healerOverride and t.healerOverride.enabled then return true end
    end
    return false
end

function NUS:HandleRoleChanged(unit)
    if unit ~= nil then
        if IsSecretValue(unit) or unit ~= "player" then return end
    end
    if not self.db then return end

    local isHealer = IsHealerRole()
    if isHealer == nil then return end
    local changed = (self.db.lastRole ~= nil) and (isHealer ~= self.db.lastRole)
    self.db.lastRole = isHealer

    local desiredMode = self.db.currentMode
    local pending = self.db.pendingApply
    if type(pending) == "table" and (pending.mode == "pve" or pending.mode == "pvp") then
        desiredMode = pending.mode
    elseif pending == "pve" or pending == "pvp" then
        desiredMode = pending
    end
    if not changed or not desiredMode or not HasEnabledHealerOverride(self:GetTargets()) then return end

    if self:_RevertAndCancelStagedSwap() then
        print(PREFIX .. L["staged swap cancelled after the role change; confirm the updated swap."])
    end
    configurationDirty = true
    if self.RefreshApplyButtons then self:RefreshApplyButtons() end

    if not ns.GetPrefs().promptOnRoleChange then return end

    local message = isHealer
        and L["You've switched to a Healer spec. Reload now with your Healer profile?"]
        or L["You've switched to a DPS/Tank spec. Reload now with your DPS/Tank profile?"]
    roleChangedMode = desiredMode
    StaticPopup_Show("NEMUISWAP_ROLE_CHANGED", message, nil, desiredMode)
end

-- Event-driven instance-entry wrong-mode prompt (opt-in via prefs.promptOnInstanceSwap).
function NUS:CheckInstanceSwap()
    if not self.db then return end
    if not ns.GetPrefs().promptOnInstanceSwap then return end
    local cur = self.db.currentMode
    if cur ~= "pve" and cur ~= "pvp" then return end
    if self.db.pendingApply then return end
    if InCombatLockdown() then return end

    local cm = _G.C_ChallengeMode
    if cm and type(cm.IsChallengeModeActive) == "function" then
        local okCm, active = pcall(cm.IsChallengeModeActive)
        if not okCm or IsSecretValue(active) or active then return end
    end
    local pvp = _G.C_PvP
    if pvp and type(pvp.IsMatchActive) == "function" then
        local okPvp, active = pcall(pvp.IsMatchActive)
        if not okPvp or IsSecretValue(active) or active then return end
    end

    local isInInstance = _G.IsInInstance
    if type(isInInstance) ~= "function" then return end
    local okInst, inInstance, instanceType = pcall(isInInstance)
    if not okInst or IsSecretValue(inInstance) or IsSecretValue(instanceType) then return end
    if not inInstance then
        self._snoozedInstanceKey = nil
        self._lastPromptedInstanceKey = nil
        return
    end

    local instKey = instanceType
    local getInstanceInfo = _G.GetInstanceInfo
    if type(getInstanceInfo) == "function" then
        local okInfo, instName, _, _, _, _, _, _, instanceID = pcall(getInstanceInfo)
        if okInfo then
            if type(instanceID) == "number" and not IsSecretValue(instanceID) and instanceID > 0 then
                instKey = tostring(instanceType) .. ":" .. tostring(instanceID)
            elseif type(instName) == "string" and not IsSecretValue(instName) and instName ~= "" then
                instKey = tostring(instanceType) .. ":" .. instName
            end
        end
    end

    if self._snoozedInstanceKey ~= nil and self._snoozedInstanceKey ~= instKey then
        self._snoozedInstanceKey = nil
    end
    if self._snoozedInstanceKey == instKey then return end

    local expected
    if instanceType == "arena" or instanceType == "pvp" then
        expected = "pvp"
    elseif instanceType == "party" or instanceType == "raid" or instanceType == "scenario" then
        expected = "pve"
    end
    if not expected or expected == cur then return end

    self._lastPromptedInstanceKey = instKey
    StaticPopup_Show("NEMUISWAP_INSTANCE_SWAP", expected:upper(), cur:upper(), expected)
end

-- Frame-affecting targets run after reload to avoid secret-value taint.
local DEFER_TYPES = { cvar = true, editmode = true }

function NUS:ApplyMode(mode, reloadNow)
    if mode ~= "pve" and mode ~= "pvp" then return end
    if not self.db then return end

    DiagLog("swap", "ApplyMode(%s) reloadNow=%s", mode, tostring(reloadNow and true or false))

    if InCombatLockdown() then
        pendingMode = mode
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        DiagLog("swap", "queued for end of combat")
        print(PREFIX .. string_format(
            L["in combat — swap to |cffffd100%s|r queued; runs when combat ends."], mode:upper()))
        return
    end

    local targets = self:GetTargets()
    if type(targets) ~= "table" then return false end

    -- F2/F3: Preserve the original pre-staged baseline across consecutive staged swaps before reload,
    -- and capture a baseline only when an enabled addonSet or sam target exists.
    local hasAddonSetTarget = false
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled and (t.type == "addonSet" or t.type == "sam") then
            local val = ResolveValue(t, mode)
            if val ~= nil and val ~= "" then
                hasAddonSetTarget = true
                break
            end
        end
    end
    local priorUndo = type(self._stagedUndo) == "table" and self._stagedUndo or nil
    local hadSavedStagedAddons = type(self._stagedAddonBaseline) == "table"
    local addonBaseline = (type(self._stagedAddonBaseline) == "table" and self._stagedAddonBaseline)
        or (hasAddonSetTarget and NUS._CaptureAddonBaseline(self.sv) or nil)
    self:CancelPendingApply(true)

    local lines, warnings, hasWork, hasDeferred = {}, {}, false, false
    local immediateSucceeded, immediateFailed, anySkipped = false, false, false
    local immediateAppliedCount, immediateSkippedCount = 0, 0
    local undo = {}
    if priorUndo then
        for i = 1, #priorUndo do
            undo[i] = priorUndo[i]
        end
    end
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled then
            hasWork = true
            if DEFER_TYPES[t.type] then
                local deferredVal = ResolveValue(t, mode)
                if deferredVal == nil or deferredVal == "" then
                    anySkipped = true
                    immediateSkippedCount = immediateSkippedCount + 1
                    local modeLabel = (mode == "pvp") and "PvP" or "PvE"
                    local skipMsg = string_format(L["[skip] %s: not set for %s"] or "[skip] %s: not set for %s",
                        tostring(t.label or t.type), modeLabel)
                    lines[#lines + 1] = "  " .. skipMsg
                    DiagLog("swap", "phase1 skip %s [%s]: blank value for %s", tostring(t.label), tostring(t.type), modeLabel)
                else
                    hasDeferred = true
                    local deferredValue = (t.type == "cvar" and t.cvar == "uiScale")
                        and tostring(self:ResolveEffectiveUiScale(deferredVal))
                        or tostring(deferredVal)
                    lines[#lines + 1] = string_format(L["  %s = %s |cff888888(on reload)|r"], t.label, deferredValue)
                    DiagLog("swap", "defer %s [%s] = %s", tostring(t.label), tostring(t.type), deferredValue)
                end
            else
                local captured, revert = pcall(self.CaptureSwapUndo, self, t)
                local ok, msg, isWarning, skipped = ApplyTargetSafely(t, mode)
                if skipped then
                    anySkipped = true
                    immediateSkippedCount = immediateSkippedCount + 1
                else
                    immediateSucceeded = immediateSucceeded or ok
                    immediateFailed = immediateFailed or not ok
                    if ok then
                        immediateAppliedCount = immediateAppliedCount + 1
                        if captured and type(revert) == "function" then
                            undo[#undo + 1] = revert
                        end
                    end
                end
                local formatted = ok and ("  " .. msg) or ("  |cffff5555[skip]|r " .. tostring(msg))
                lines[#lines + 1] = formatted
                if isWarning or not ok then
                    warnings[#warnings + 1] = formatted
                end
                DiagLog("swap", "phase1 %s [%s] ok=%s %s", tostring(t.label), tostring(t.type), tostring(ok), tostring(msg))
            end
        end
    end

    if not hasWork then
        DiagLog("swap", "no enabled targets; nothing applied")
        print(PREFIX .. string_format(L["no enabled targets for |cffffd100%s|r."], mode:upper()))
        return false
    end

    if immediateFailed then
        self:CancelPendingApply()
        configurationDirty = true
        if hadSavedStagedAddons then
            NUS._RestoreAddonBaseline(addonBaseline)
        elseif addonBaseline ~= nil and ns.NemAddonManager and ns.NemAddonManager.ResetAddOns then
            pcall(ns.NemAddonManager.ResetAddOns, ns.NemAddonManager)
        end
        -- Put back, newest first, every immediate write that succeeded before the failure,
        -- so "current mode was not changed" is true.
        local reverted = true
        for i = #undo, 1, -1 do
            local called, undone = pcall(undo[i])
            if not called or undone == false then reverted = false end
        end
        DiagLog("swap", "phase1 failed; reverted %d immediate writes ok=%s", #undo, tostring(reverted))
        if self.RefreshApplyButtons then self:RefreshApplyButtons() end
        if self.UpdateMinimap then self:UpdateMinimap() end
        if reverted then
            print(PREFIX .. string_format(
                L["swap to |cffffd100%s|r failed; current mode was not changed."], mode:upper()))
        else
            print(PREFIX .. string_format(
                L["swap to |cffffd100%s|r failed; some changes could not be undone and are still applied."],
                mode:upper()))
        end
        for _, line in ipairs(lines) do print(line) end
        return false
    end

    local needsReload = hasDeferred or immediateSucceeded
    DiagLog("swap", "phase1 done needsReload=%s", tostring(needsReload))
    local swapSummary = { applied = immediateAppliedCount, skipped = immediateSkippedCount, layout = nil }
    self.db.pendingApply = needsReload and { mode = mode, summary = swapSummary } or nil
    if needsReload then
        self.db.pendingSwapToast = mode
        self.db.pendingSwapSummary = swapSummary
        self._stagedUndo = undo
        self._stagedMode = mode
        self._stagedAddonBaseline = addonBaseline
        ns.MarkCharacterSeen()
        if ns.GetOnboardingState() == "unseen" then
            ns.SetOnboardingState("swapper")
        end
    end
    pendingToken, completedDeferred = nil, nil
    if self.RefreshApplyButtons then self:RefreshApplyButtons() end

    local quiet = ns.GetPrefs().quietSwapChat
    if needsReload then
        if not quiet then
            print(PREFIX .. string_format(L["staged |cffffd100%s|r"], mode:upper()))
            for _, line in ipairs(lines) do print(line) end
        elseif #warnings > 0 then
            for _, line in ipairs(warnings) do print(PREFIX .. line:gsub("^%s+", "")) end
        end
    elseif anySkipped then
        DiagLog("swap", "all immediate targets skipped and none deferred; nothing applied")
        print(PREFIX .. string_format(
            L["swap to |cffffd100%s|r: all targets skipped; nothing was applied."]
                or "swap to |cffffd100%s|r: all targets skipped; nothing was applied.",
            mode:upper()))
        local skipOut = (#warnings > 0) and warnings or lines
        for _, line in ipairs(skipOut) do print(PREFIX .. line:gsub("^%s+", "")) end
    else
        print(PREFIX .. string_format(
            L["swap to |cffffd100%s|r failed; current mode was not changed."], mode:upper()))
        for _, line in ipairs(lines) do print(line) end
    end

    if self.UpdateMinimap then self:UpdateMinimap() end
    if needsReload then
        if ns.NemAddonManager then
            ns.NemAddonManager:SaveAddOns()
        end
        if reloadNow then
            ReloadUI()
        end
        -- Fallback prompt: discarded immediately when ReloadUI() succeeds; prevents stranding if blocked.
        StaticPopup_Show("NEMUISWAP_RELOAD", mode:upper())
    end
    return needsReload
end

local function EditModeLayoutsReady()
    return ns.CheckEditModeLayoutsReady()
end

function NUS:ApplyPending(editModeUpdated)
    if self._unknownCharKey then return false end
    local pending = self.db and self.db.pendingApply
    if not pending then return end
    if type(pending) == "string" then
        pending = { mode = pending, immediateFailed = false }
        self.db.pendingApply = pending
    end
    if type(pending) ~= "table" or (pending.mode ~= "pve" and pending.mode ~= "pvp") then
        self.db.pendingApply = nil
        return false
    end

    -- G2: Never invoke protected Edit Mode / CVar writes during combat lockdown; defer to PLAYER_REGEN_ENABLED.
    if InCombatLockdown() then
        self._pendingApplyInCombat = true
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        DiagLog("swap", "ApplyPending(%s) deferred until combat ends", tostring(pending.mode))
        return nil, "in combat"
    end
    self._pendingApplyInCombat = false

    if type(pending.summary) ~= "table" then
        pending.summary = { applied = 0, skipped = 0, layout = nil }
    end

    if pendingToken ~= pending then
        pendingToken = pending
        completedDeferred = {}
    end

    -- Edit Mode layouts can arrive after PLAYER_LOGIN.
    local waitForLayouts = false
    local targets = self:GetTargets() or {}
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled and DEFER_TYPES[t.type] and not completedDeferred[t] then
            local deferredVal = ResolveValue(t, pending.mode)
            if deferredVal == nil or deferredVal == "" then
                local ok, message = ApplyTargetSafely(t, pending.mode)
                completedDeferred[t] = true
                DiagLog("swap", "phase2 %s [%s] ok=%s %s", tostring(t.label), tostring(t.type), tostring(ok), tostring(message))
            else
                local layoutsReady, terminalReadinessFailure = EditModeLayoutsReady()
                if t.type == "editmode" and not layoutsReady and not terminalReadinessFailure
                    and not editModeUpdated then
                    waitForLayouts = true
                else
                    local ok, message, _, skipped = ApplyTargetSafely(t, pending.mode)
                    completedDeferred[t] = true
                    DiagLog("swap", "phase2 %s [%s] ok=%s %s", tostring(t.label), tostring(t.type), tostring(ok), tostring(message))
                    if ok and not skipped then
                        pending.summary.applied = (pending.summary.applied or 0) + 1
                        if t.type == "editmode" and type(deferredVal) == "string" and deferredVal ~= "" then
                            pending.summary.layout = deferredVal
                        end
                    elseif skipped then
                        pending.summary.skipped = (pending.summary.skipped or 0) + 1
                    else
                        pending.deferredFailed = true
                        print(PREFIX .. "|cffff5555[skip]|r " .. tostring(message))
                    end
                end
            end
        end
    end

    if waitForLayouts then
        DiagLog("swap", "phase2 waiting for EDIT_MODE_LAYOUTS_UPDATED")
        self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    else
        local summary = pending.summary
        self.db.pendingApply = nil
        self._stagedUndo = nil
        self._stagedMode = nil
        self._stagedAddonBaseline = nil
        pendingToken, completedDeferred = nil, nil
        local succeeded = not pending.immediateFailed and not pending.deferredFailed
        DiagLog("swap", "ApplyPending(%s) finished succeeded=%s", tostring(pending.mode), tostring(succeeded))
        if succeeded then
            self.db.currentMode = pending.mode
            self.db.swapIncomplete = nil
            self.db.pendingSwapToast = nil
            self.db.pendingSwapSummary = nil
            self.db.profileDirty = nil
            configurationDirty = false
            if not ns.GetPrefs().quietSwapChat then
                print(PREFIX .. string_format(L["completed |cffffd100%s|r swap."], pending.mode:upper()))
            end
            if self.ShowSwapToast then self:ShowSwapToast(pending.mode, summary) end
        else
            self.db.currentMode = pending.mode
            self.db.swapIncomplete = true
            self.db.pendingSwapToast = nil
            self.db.pendingSwapSummary = nil
            configurationDirty = true
            print(PREFIX .. string_format(
                L["swap to |cffffd100%s|r is incomplete; some post-reload targets failed."]
                    or "swap to |cffffd100%s|r is incomplete; some post-reload targets failed.",
                pending.mode:upper()))
        end
        if self.UpdateMinimap then self:UpdateMinimap() end
        if self.RefreshOptions then self:RefreshOptions() end
        return succeeded
    end
    return nil, "waiting for Edit Mode layouts"
end

function NUS:ToggleMode()
    local cur = self.db and self.db.currentMode
    return self:ApplyMode(cur == "pvp" and "pve" or "pvp", ShouldDirectReload())
end

function NUS:PrintStatus()
    local cur = self.db and self.db.currentMode
    print(PREFIX .. string_format(L["current mode: |cffffd100%s|r  (%s)"], cur and cur:upper() or "—", NUS_VERSION))
    local targets = self:GetTargets()
    if type(targets) == "table" then
        for _, t in ipairs(targets) do
            local flag = t.enabled and ("|cff55ff55" .. L["on"] .. "|r ") or ("|cff888888" .. L["off"] .. "|r")
            print(string_format("  [%s] %s |cff888888(%s)|r  PvE=%s  PvP=%s",
                flag, t.label, t.type, tostring(t.pve), tostring(t.pvp)))
        end
    end
    if editModeLoadedLine then
        print("  Edit Mode layouts: " .. editModeLoadedLine)
    else
        print("  Edit Mode layouts: no EDIT_MODE_LAYOUTS_UPDATED yet this session")
    end
end

-- Dumps the config into the log, so a report needs no swap run first to have something to send.
function NUS:LogState(reason)
    if not NemDiagnostics then
        print(PREFIX .. L["diagnostics unavailable (NemDiagnostics.lua not loaded)."])
        return
    end
    if not NemDiagnostics:IsActive() then NemDiagnostics:Start("state") end
    NemDiagnostics:Mark(reason or "state dump")

    local db = self.db
    if not db then
        DiagLog("state", "settings not loaded yet")
        NemDiagnostics:Show()
        return
    end

    local pending = db.pendingApply
    DiagLog("state", "version=%s profile=%s mode=%s healer=%s pending=%s", NUS_VERSION,
        tostring(self.profiles and self.profiles:ActiveName() or "none"),
        tostring(db.currentMode or "none"), tostring(IsHealerRole()),
        type(pending) == "table" and tostring(pending.mode) or tostring(pending or "none"))

    local inst = self.sv and self.sv.installer
    local ck = CharKey()
    local v = ck ~= nil and inst and inst.verify and inst.verify[ck] or nil
    local failedParts = {}
    if v and type(v.failed) == "table" then
        for addon, cnt in pairs(v.failed) do
            failedParts[#failedParts + 1] = tostring(addon) .. "=" .. tostring(cnt)
        end
        table.sort(failedParts)
    end
    DiagLog("state", "installer source=%s installed=%s backup=%s verify=%s failed=%s",
        tostring(ns.IsSourceAccount and ns.IsSourceAccount() or false),
        tostring(inst and inst.installed and inst.installed.version or "none"),
        tostring(ns.BackupDate and ns.BackupDate() or "none"),
        v and (v.pending and "pending" or "done") or "none",
        #failedParts > 0 and table.concat(failedParts, ",") or "none")

    local targets = self:GetTargets() or {}
    for i, t in ipairs(targets) do
        if type(t) == "table" then
            local override = t.healerOverride
            DiagLog("state", "%d %-3s %s [%s] key=%s pve=%s pvp=%s healer=%s",
                i, t.enabled and "on" or "off", tostring(t.label), tostring(t.type),
                tostring(t.cvar or t.path or t.sv or "-"), tostring(t.pve), tostring(t.pvp),
                (override and override.enabled)
                    and string_format("pve=%s pvp=%s", tostring(override.pve), tostring(override.pvp))
                    or "off")
        end
    end

    NemDiagnostics:Show()
end

-- Namespace API
ns.GetDB         = function() return NUS.db end
ns.GetAccountDB  = function() return NUS.sv end
ns.GetProfile    = function() return NUS.profile end
ns.GetProfileDB  = function() return NUS.profiles end
ns.GetTargets    = function() return NUS:GetTargets() end
ns.ApplyMode     = function(mode, reloadNow) return NUS:ApplyMode(mode, reloadNow) end
ns.ToggleMode    = function() return NUS:ToggleMode() end
ns.UpdateMinimap = function() if NUS.UpdateMinimap then NUS:UpdateMinimap() end end
ns.SetMinimapHidden = function(hide) if NUS.SetMinimapHidden then NUS:SetMinimapHidden(hide) end end
ns.TARGET_TYPES  = { "addonSet", "cvar", "global", "sam", "editmode", "miniauras", "acedb" }
ns.UISetup       = ns.UISetup or ns.NemUISetupUI

-- Options Panel
local UI = ns.UI
local Chrome = ns.Chrome

local LocaleUIFont = Chrome.LocaleUIFont
NUS.GetLocaleUIFont = LocaleUIFont
NUS.ApplyFont = Chrome.ApplyFont

local EXPORT_ENCODE_OPTS = {
    maxEncodedLength = MAX_EXPORT_LENGTH,
}
local EXPORT_DECODE_OPTS = {
    maxEncodedLength = MAX_EXPORT_LENGTH,
    maxDecompressedLength = MAX_DECOMPRESSED_LENGTH,
    maxDeserializeReads = MAX_DESERIALIZE_READS,
}

function NUS:ExportTargets()
    local rawTargets = self:GetTargets()
    if not (rawTargets and UI and UI.HasSerializer()) then return nil, "serializer unavailable" end
    local targets, err = self:ValidateTargets(rawTargets)
    if not targets then return nil, err end
    if #targets == 0 then return nil, "no targets to export" end
    local encoded, encErr = UI.Encode(
        { addon = ADDON_NAME, schema = EXPORT_SCHEMA, targets = targets },
        EXPORT_ENCODE_OPTS)
    if not encoded then return nil, encErr or "encode failed" end
    return encoded, nil
end

local DECODE_ERR_MAP = {
    empty = "empty export",
    decode = "decode failed",
    decompress = "decompress failed",
    deserialize = "deserialize failed",
}

function NUS:DecodeTargets(encoded)
    if type(encoded) ~= "string" or encoded == "" then return nil, "empty export" end
    if #encoded > MAX_EXPORT_LENGTH then return nil, "export is too large" end
    if not (UI and UI.HasSerializer() and type(UI.Decode) == "function") then
        return nil, "serializer unavailable"
    end

    local decoded, err = UI.Decode(encoded, EXPORT_DECODE_OPTS)
    if not decoded then return nil, DECODE_ERR_MAP[err] or err or "decode failed" end

    local targets = decoded
    if decoded.addon ~= nil or decoded.schema ~= nil or decoded.targets ~= nil then
        if decoded.addon ~= ADDON_NAME then return nil, "export belongs to another addon" end
        if decoded.schema ~= EXPORT_SCHEMA then return nil, "unsupported export schema" end
        targets = decoded.targets
    end
    return self:ValidateTargets(targets)
end

StaticPopupDialogs["NEMUISWAP_RESTORE_ORIGINAL"] = {
    text = "%s",
    button1 = "",
    button2 = "",
    OnAccept = function()
        if InCombatLockdown() then
            print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
            return
        end
        if ns.Restore then ns.Restore() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    showAlert = true,
    preferredIndex = 3,
}

StaticPopupDialogs["NEMUISWAP_INSTALL_NEMUI_FIRST"] = {
    text = "",
    button1 = "",
    button2 = "",
    OnAccept = function()
        local setupUI = ns.UISetup or ns.NemUISetupUI
        if setupUI and setupUI.Open then
            setupUI:Open()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["NEMUISWAP_NEMUI_DELETED"] = {
    text = "",
    button1 = "",
    button2 = "",
    OnAccept = function()
        local setupUI = ns.UISetup or ns.NemUISetupUI
        if setupUI and setupUI.Open then
            setupUI:Open()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function LocalizeBindings()
    _G.BINDING_HEADER_NEMUISWAP       = "Nem: UI Swap"
    _G.BINDING_NAME_NEMUISWAP_TOGGLE  = L["Toggle PvE / PvP"] or "Toggle PvE / PvP"
    _G.BINDING_NAME_NEMUISWAP_PVE     = L["Swap to PvE"] or "Swap to PvE"
    _G.BINDING_NAME_NEMUISWAP_PVP     = L["Swap to PvP"] or "Swap to PvP"
    _G.BINDING_NAME_NEMUISWAP_MANAGER = L["Open Addon Manager"] or "Open Addon Manager"
    _G.BINDING_NAME_NEMUISWAP_OPTIONS = L["Open Options"] or "Open Options"
end
LocalizeBindings()

-- Called once the locale is chosen; StaticPopupDialogs are built before that happens.
function ns.LocalizePopups()
    local reload = StaticPopupDialogs["NEMUISWAP_RELOAD"]
    reload.text    = "|cff26d1ffNem: UI Swap|r\n\n" .. L["Staged the |cffffd100%s|r swap. Reload your UI to apply it."]
    reload.button1 = L["Reload Now"]
    reload.button2 = L["Later"]
    reload.button3 = L["Undo Swap"] or "Undo Swap"

    local role = StaticPopupDialogs["NEMUISWAP_ROLE_CHANGED"]
    role.button1 = L["Reload Now"]
    role.button2 = L["Later"]

    local inst = StaticPopupDialogs["NEMUISWAP_INSTANCE_SWAP"]
    inst.text    = "|cff26d1ffNem: UI Swap|r\n\n"
        .. (L["You entered |cffffd100%s|r content, but your active mode is |cffffd100%s|r. Swap and reload now?"]
            or "You entered |cffffd100%s|r content, but your active mode is |cffffd100%s|r. Swap and reload now?")
    inst.button1 = L["Swap & Reload"] or "Swap & Reload"
    inst.button2 = L["Later"]

    local lang = StaticPopupDialogs["NEMUISWAP_LANG_RELOAD"]
    lang.text    = "|cff26d1ffNem: UI Swap|r\n\n"
        .. (L["Switch language to |cffffd100%s|r and reload the UI?"]
            or "Switch language to |cffffd100%s|r and reload the UI?")
    lang.button1 = L["Reload Now"]
    lang.button2 = L["Cancel"]

    local restore = StaticPopupDialogs["NEMUISWAP_RESTORE_ORIGINAL"]
    restore.button1 = L["Restore"] or "Restore"
    restore.button2 = L["Cancel"] or "Cancel"

    local nemFirst = StaticPopupDialogs["NEMUISWAP_INSTALL_NEMUI_FIRST"]
    nemFirst.text    = "|cff26d1ffNem: UI Swap|r\n\n" .. (L["Install Nem UI first"] or "Install Nem UI first")
    nemFirst.button1 = L["Open UI Setup"] or "Open UI Setup"
    nemFirst.button2 = L["Cancel"] or "Cancel"

    local nemDel = StaticPopupDialogs["NEMUISWAP_NEMUI_DELETED"]
    nemDel.text    = "|cff26d1ffNem: UI Swap|r\n\n"
        .. (L["NemUI profile was deleted. Open UI Setup to recreate it."]
            or "NemUI profile was deleted. Open UI Setup to recreate it.")
    nemDel.button1 = L["Open UI Setup"] or "Open UI Setup"
    nemDel.button2 = L["Cancel"] or "Cancel"

    LocalizeBindings()
    if ns.LocalizeAddonManagerPopups then
        ns.LocalizeAddonManagerPopups()
    end
end

local GetClassTheme = Chrome.GetClassTheme
ns.GetClassTheme = GetClassTheme


-- Capture Current Value
local function CaptureSam()
    local SAM = _G.SimpleAddonManager
    if not (SAM and SAM.GetDb and SAM.GetModule) then return nil end
    local db = SAM:GetDb()
    local profile = SAM:GetModule("Profile")
    if not (db and db.sets and profile and profile.IsProfileLoaded) then return nil end
    for name in pairs(db.sets) do
        local ok, loaded = pcall(profile.IsProfileLoaded, profile, name)
        if ok and loaded then return name end
    end
    return nil
end

local function CaptureEditMode()
    if not (C_EditMode and C_EditMode.GetLayouts) then return nil end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok or type(info) ~= "table" or type(info.layouts) ~= "table" then return nil end
    local activeLayout = info.activeLayout
    local presetCount = EditModePresetCount()
    if type(activeLayout) ~= "number" or IsSecretValue(activeLayout) or activeLayout <= presetCount then
        return nil
    end
    local layout = info.layouts[activeLayout - presetCount]
    return type(layout) == "table" and layout.layoutName or nil
end

local function CaptureCurrent(ttype, key)
    if ttype == "cvar" then
        return (key and key ~= "") and C_CVar.GetCVar(key) or nil
    elseif ttype == "global" then
        local v = GetPath(key)
        return v ~= nil and tostring(v) or nil
    elseif ttype == "acedb" then
        local db = FindAceDB(key)
        if not db then return nil end
        local ok, current = pcall(db.GetCurrentProfile, db)
        return ok and current or nil
    elseif ttype == "miniauras" then
        return _G.MiniAurasDB and _G.MiniAurasDB.ActiveProfile or nil
    elseif ttype == "editmode" then
        return CaptureEditMode()
    elseif ttype == "addonSet" then
        if ns.NemAddonManager and ns.NemAddonManager.FindMatchingProfile then
            local matched = ns.NemAddonManager:FindMatchingProfile()
            if matched then return matched end
        end
        return NUS:GetProfileForMode()
    elseif ttype == "sam" then
        return CaptureSam()
    end
    return nil
end


local function TargetValueExists(t, val)
    if type(val) ~= "string" or val == "" then return true, nil end
    if t.type == "addonSet" then
        local mgr = ns.NemAddonManager
        if not mgr or type(mgr.GetProfile) ~= "function" then return true, nil end
        if mgr:GetProfile(val) then return true, nil end
        return false, string_format(L["Addon set '%s' not found"] or "Addon set '%s' not found", val)
    elseif t.type == "editmode" then
        if not (C_EditMode and type(C_EditMode.GetLayouts) == "function") then return true, nil end
        local ok, info = pcall(C_EditMode.GetLayouts)
        if not ok or type(info) ~= "table" or type(info.layouts) ~= "table" then return true, nil end
        for _, layout in ipairs(info.layouts) do
            if type(layout) == "table" and layout.layoutName == val then return true, nil end
        end
        return false, string_format(L["Layout '%s' not found"] or "Layout '%s' not found", val)
    elseif t.type == "acedb" then
        local db = FindAceDB(t.sv)
        if not db then return true, nil end
        for _, p in ipairs(AceDBProfiles(db)) do
            if p == val then return true, nil end
        end
        return false, string_format(L["Profile '%s' not found"] or "Profile '%s' not found", val)
    elseif t.type == "miniauras" then
        local db = _G.MiniAurasDB
        if type(db) ~= "table" or type(db.Profiles) ~= "table" then return true, nil end
        if type(db.Profiles[val]) == "table" then return true, nil end
        return false, string_format(L["MiniAuras profile '%s' not found"] or "MiniAuras profile '%s' not found", val)
    elseif t.type == "sam" then
        local SAM = _G.SimpleAddonManager
        if not (SAM and SAM.GetDb) then return true, nil end
        local db = SAM:GetDb()
        if db and db.sets and db.sets[val] then return true, nil end
        return false, string_format(L["SAM set '%s' not found"] or "SAM set '%s' not found", val)
    end
    return true, nil
end

-- Login-only docked <-> undocked aspect-fit reconciliation (never fires live on DISPLAY_SIZE_CHANGED).
function NUS:ReconcileAspectFitUiScale()
    if ns.IsForeverClient and ns.IsForeverClient() then return false, "forever" end
    if not self:IsAspectFitUiScaleEnabled() then return false, "disabled" end
    if not self.db then return false, "no_db" end
    local curMode = self.db.currentMode
    if curMode ~= "pve" and curMode ~= "pvp" then return false, "no_mode" end
    if self.db.pendingApply then return false, "pending_apply" end

    local targets = self:GetTargets()
    if type(targets) ~= "table" then return false, "no_targets" end
    local scaleTarget
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled and t.type == "cvar" and t.cvar == "uiScale" then
            scaleTarget = t
            break
        end
    end
    if not scaleTarget then return false, "no_uiscale_target" end

    local baseVal = ResolveValue(scaleTarget, curMode)
    local baseNum = tonumber(baseVal)
    if not baseNum or baseNum <= 0 then return false, "no_base_value" end

    if not (C_CVar and C_CVar.GetCVar) then return false, "no_cvar_api" end
    local okUse, useScale = pcall(C_CVar.GetCVar, "useUiScale")
    if not okUse or IsSecretValue(useScale) or tostring(useScale) ~= "1" then
        return false, "useUiScale_off"
    end
    local okLive, liveRaw = pcall(C_CVar.GetCVar, "uiScale")
    if not okLive or IsSecretValue(liveRaw) then return false, "unknown_live" end
    local liveNum = tonumber(liveRaw)
    if not liveNum then return false, "unknown_live" end

    local aspect = self:GetViewportAspect()
    if type(aspect) ~= "number" then
        -- Fail-closed on UNKNOWN viewport dimensions: never overwrite an already-fitted live scale.
        return false, "unknown_aspect"
    end

    local effective = self:ResolveEffectiveUiScale(baseVal, aspect)
    local effNum = tonumber(effective)
    if not effNum then return false, "invalid_effective" end

    local sv = _G.NemUISwapSV
    local lastManaged = type(sv) == "table" and tonumber(sv.lastManagedUiScale) or nil
    local canReconcile
    if lastManaged ~= nil then
        -- Once a managed scale is recorded, ownership requires live to still match it;
        -- any manual change (even if it happens to equal effective on another display) stays user-owned.
        canReconcile = (math.abs(liveNum - lastManaged) <= ASPECT.MATCH_EPSILON)
    else
        -- First-upgrade bootstrap (no lastManagedUiScale recorded yet): allow canonical baseNum or effective.
        canReconcile = (math.abs(liveNum - baseNum) <= ASPECT.MATCH_EPSILON)
            or (math.abs(liveNum - effNum) <= ASPECT.MATCH_EPSILON)
    end
    if not canReconcile then
        return false, "user_override"
    end

    if math.abs(liveNum - effNum) <= ASPECT.MATCH_EPSILON then
        if type(sv) == "table" then
            sv.lastManagedUiScale = effective
        end
        return false, "already_synced"
    end

    if InCombatLockdown and InCombatLockdown() then
        self._pendingUiScaleReconcile = true
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        DiagLog("swap", "ReconcileAspectFitUiScale deferred until combat ends")
        return false, "in_combat_deferred"
    end
    self._pendingUiScaleReconcile = false

    local ok, appliedOrErr = SetCVarValue("uiScale", baseVal)
    if not ok then
        DiagLog("swap", "ReconcileAspectFitUiScale failed: %s", tostring(appliedOrErr))
        return false, tostring(appliedOrErr)
    end
    DiagLog("swap", "ReconcileAspectFitUiScale %s -> %s (mode=%s)",
        string_format("%.2f", liveNum), tostring(appliedOrErr), curMode)
    return true, appliedOrErr
end


-- M1: Pre-swap live delta preview (out-of-combat only; zero polling, zero mutation).
function NUS:ComputeSwapDelta(mode)
    if (mode ~= "pve" and mode ~= "pvp") or not self.db or InCombatLockdown() then
        return nil
    end
    local targets = self:GetTargets()
    if type(targets) ~= "table" then return nil end
    local changes, missing, unchanged = {}, {}, 0
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.enabled then
            local rawDesired = ResolveValue(t, mode)
            local desired = ASPECT.EffectiveTargetValue(t, rawDesired)
            if type(desired) == "string" and desired ~= "" then
                local label = (t.label and L[t.label]) or tostring(t.label or t.type)
                local exists, missReason = TargetValueExists(t, rawDesired)
                if not exists then
                    missing[#missing + 1] = string_format("! %s: %s", label, tostring(missReason))
                elseif t.type == "addonSet" and ns.NemAddonManager and ns.NemAddonManager.ResolveEffectiveAddons then
                    local mgr = ns.NemAddonManager
                    local effective = mgr:ResolveEffectiveAddons(desired)
                    if type(effective) == "table" then
                        local toEnable, toDisable = 0, 0
                        for i = 1, mgr:GetNumAddOns() do
                            local name = mgr:GetAddOnName(i)
                            if name and not mgr:IsAddonHardLocked(name) then
                                local liveOn = mgr:IsAddOnEnabled(name) and true or false
                                local wantOn = effective[name] and true or false
                                if wantOn and not liveOn then
                                    toEnable = toEnable + 1
                                elseif not wantOn and liveOn then
                                    toDisable = toDisable + 1
                                end
                            end
                        end
                        if toEnable > 0 or toDisable > 0 then
                            changes[#changes + 1] = string_format(
                                L["%s: +%d on, -%d off (%s)"] or "%s: +%d on, -%d off (%s)",
                                label, toEnable, toDisable, desired)
                        else
                            unchanged = unchanged + 1
                        end
                    end
                else
                    local key = (t.type == "cvar" and t.cvar) or (t.type == "acedb" and t.sv) or t.path
                    local live = CaptureCurrent(t.type, key)
                    if live == nil then
                        changes[#changes + 1] = string_format("%s: -> %s", label, tostring(desired))
                    elseif not ASPECT.ValuesMatchForTarget(t, live, desired) then
                        changes[#changes + 1] = string_format("%s: %s -> %s", label, ASPECT.FormatLiveTargetValue(t, live), tostring(desired))
                    else
                        unchanged = unchanged + 1
                    end
                end
            end
        end
    end
    return {
        mode = mode,
        changes = changes,
        missing = missing,
        unchanged = unchanged,
    }
end

function NUS:PopulateSwapDeltaTooltip(tooltip, mode, compact)
    if not tooltip or InCombatLockdown() then return end
    local delta = self:ComputeSwapDelta(mode)
    if not delta then return end
    local maxLines = compact and 4 or 10
    if not compact then
        tooltip:SetText(string_format(
            L["Preview %s Swap"] or "Preview %s Swap", mode:upper()), 1, 1, 1)
    elseif #delta.changes > 0 or #delta.missing > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine(string_format(
            L["Next %s swap changes:"] or "Next %s swap changes:", mode:upper()), 0.58, 0.65, 0.76)
    end
    local shown = 0
    for _, line in ipairs(delta.changes) do
        if shown >= maxLines then
            tooltip:AddLine(string_format(
                L["...and %d more"] or "...and %d more", #delta.changes - shown), 0.60, 0.66, 0.76)
            break
        end
        tooltip:AddLine("• " .. line, 0.88, 0.92, 0.98, true)
        shown = shown + 1
    end
    for _, warn in ipairs(delta.missing) do
        tooltip:AddLine(warn, 1.0, 0.42, 0.35, true)
    end
    if not compact and #delta.changes == 0 and #delta.missing == 0 then
        tooltip:AddLine(
            L["All enabled targets already match this mode."] or "All enabled targets already match this mode.",
            0.35, 0.90, 0.60, true)
    end
end


local function DefaultAddonSetName(mode)
    return (mode == "pve") and "NemPvE" or "NemPvP"
end

local function IsCapturableTarget(t)
    if type(t) ~= "table" then return false end
    if t.type == "addonSet" then return ns.NemAddonManager ~= nil end
    if t.type == "editmode" or t.type == "miniauras" or t.type == "sam" then return true end
    if t.type == "cvar" then return type(t.cvar) == "string" and t.cvar ~= "" end
    if t.type == "global" then return type(t.path) == "string" and t.path ~= "" end
    if t.type == "acedb" then return type(t.sv) == "string" and t.sv ~= "" end
    return false
end

local function BuildCaptureAddonSetWarning(mode, targets, selectedTargets)
    if not ns.NemAddonManager then return "" end
    local defaultSetName = DefaultAddonSetName(mode)
    local addonSetNames = {}
    local seenSets = {}
    for _, t in ipairs(targets) do
        if type(t) == "table" and t.type == "addonSet" and selectedTargets[t] then
            local setName = (type(t[mode]) == "string" and t[mode] ~= "") and t[mode] or defaultSetName
            if not seenSets[setName] then
                seenSets[setName] = true
                addonSetNames[#addonSetNames + 1] = setName
            end
        end
    end
    if #addonSetNames == 1 then
        return string_format(
            L["Warning: This overwrites the account-wide addon set '|cffffd100%s|r'. The next swap to %s will disable every addon outside that set."]
                or "Warning: This overwrites the account-wide addon set '|cffffd100%s|r'. The next swap to %s will disable every addon outside that set.",
            addonSetNames[1], mode:upper())
    elseif #addonSetNames > 1 then
        local formattedNames = {}
        for _, name in ipairs(addonSetNames) do
            formattedNames[#formattedNames + 1] = "'|cffffd100" .. name .. "|r'"
        end
        return string_format(
            L["Warning: This overwrites the account-wide addon sets %s. The next swap to %s will disable every addon outside those sets."]
                or "Warning: This overwrites the account-wide addon sets %s. The next swap to %s will disable every addon outside those sets.",
            table.concat(formattedNames, ", "), mode:upper())
    end
    return ""
end

--- Opens the capture confirmation modal listing every capturable target pre-ticked so
--- fresh users (whose default targets start disabled) choose exactly what to include.
function NUS:RequestCaptureCurrentUIAsMode(mode)
    if mode ~= "pve" and mode ~= "pvp" then return false end
    local targets = self:GetTargets()
    if type(targets) ~= "table" then return false end

    local capturable = {}
    for _, t in ipairs(targets) do
        if IsCapturableTarget(t) then
            capturable[#capturable + 1] = t
        end
    end

    if #capturable == 0 then
        print(PREFIX .. (L["No capturable targets configured."] or "No capturable targets configured."))
        return false
    end

    if ns._ShowCaptureConfirmModal then
        ns._ShowCaptureConfirmModal(mode, capturable)
    else
        local all = {}
        for _, t in ipairs(capturable) do all[t] = true end
        self:CaptureCurrentUIAsMode(mode, all)
    end
    return true
end

--- Captures the live Addon Set, Edit Mode layout, CVars, and addon targets into the chosen
--- mode ("pve" or "pvp"). When `selectedTargets` is passed (from the capture confirm modal),
--- only ticked targets are captured and enabled on explicit confirm; unticked targets stay
--- untouched. When omitted, only already-enabled targets are captured. Never mutates currentMode.
function NUS:CaptureCurrentUIAsMode(mode, selectedTargets)
    if mode ~= "pve" and mode ~= "pvp" then return false end
    local targets = self:GetTargets()
    if not self.db or type(targets) ~= "table" then return false end

    local defaultSetName = DefaultAddonSetName(mode)
    local hasSelection = type(selectedTargets) == "table"
    local capturedCount = 0

    for _, t in ipairs(targets) do
        local include = type(t) == "table"
            and ((hasSelection and selectedTargets[t] == true) or (not hasSelection and t.enabled))
        if include then
            local wasEnabled = t.enabled == true
            local captured = false
            if t.type == "addonSet" then
                if ns.NemAddonManager then
                    local setName = (type(t[mode]) == "string" and t[mode] ~= "") and t[mode] or defaultSetName
                    ns.NemAddonManager:SnapshotCurrentAddons(setName)
                    t[mode] = setName
                    captured = true
                end
            elseif t.type == "editmode" then
                local layoutName = CaptureEditMode()
                if layoutName and layoutName ~= "" then
                    t[mode] = layoutName
                    captured = true
                end
            elseif t.type == "cvar" then
                local val = CaptureCurrent("cvar", t.cvar)
                if val ~= nil and val ~= "" then
                    t[mode] = ASPECT.CaptureTargetCvarValue(t, mode, val)
                    captured = true
                end
            else
                local val = CaptureCurrent(t.type, t.type == "acedb" and t.sv or t.path)
                if val ~= nil and val ~= "" then
                    t[mode] = tostring(val)
                    captured = true
                end
            end
            if captured then
                if hasSelection then
                    if not wasEnabled then
                        local otherMode = (mode == "pve") and "pvp" or "pve"
                        t[otherMode] = ""
                    end
                    t.enabled = true
                end
                capturedCount = capturedCount + 1
            end
        end
    end

    ns.MarkCharacterSeen()
    if ns.GetOnboardingState() == "unseen" then
        ns.SetOnboardingState("swapper")
    end
    -- Capturing the mode you are already in matches live UI state and must not dirty the config.
    if mode ~= self.db.currentMode then
        self:MarkConfigurationDirty()
    elseif self.RefreshApplyButtons then
        if self.RefreshApplyButtons then self:RefreshApplyButtons() end
    end
    if self.UpdateMinimap then self:UpdateMinimap() end
    if self.RefreshOptions then self:RefreshOptions() end
    print(PREFIX .. string_format(
        L["captured current UI into |cffffd100%s|r (%d settings)."]
            or "captured current UI into |cffffd100%s|r (%d settings).",
        mode:upper(), capturedCount))
    return true
end

--- The addon set assigned to `mode`, or to the mode currently applied when `mode` is
--- omitted. Returns nil when no set is assigned to that side -- the caller decides what
--- to fall back to. There is exactly one addonSet target, so the first match is the answer.
function NUS:GetProfileForMode(mode)
    mode = mode or (self.db and self.db.currentMode)
    if not (mode == "pve" or mode == "pvp") then return nil end
    local targets = self:GetTargets()
    if type(targets) ~= "table" then return nil end
    for _, t in ipairs(targets) do
        if type(t) == "table" and (t.type == "addonSet" or t.type == "sam") then
            local name = t[mode]
            if name and name ~= "" then return name end
            return nil
        end
    end
    return nil
end


-- Slash Commands
SLASH_NEMUISWAP1 = "/nemswap"
SLASH_NEMUISWAP2 = "/nus"
SlashCmdList["NEMUISWAP"] = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if msg == "" or msg == "options" or msg == "config" then
        if ns.OpenOptions then ns.OpenOptions() else print(PREFIX .. L["options panel not loaded"]) end
    elseif msg == "addons" or msg == "manager" then
        if ns.NemAddonManagerUI then ns.NemAddonManagerUI:Toggle() end
    elseif msg == "setup" or msg == "installer" or msg == "install" then
        local setupUI = ns.UISetup or ns.NemUISetupUI
        if setupUI then
            setupUI:Toggle()
        else
            print(PREFIX .. (L["UI Setup not loaded"] or "UI Setup not loaded"))
        end
    elseif msg == "minimap" then
        local sv = ns.GetAccountDB()
        if sv and sv.minimap then
            ns.SetMinimapHidden(not sv.minimap.hide)
        end
    elseif msg == "restore" then
        if InCombatLockdown() then
            print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
            return
        end
        if ns.NemAddonManager then
            local ok, err = ns.NemAddonManager:RestoreLastGood()
            if ok then
                print(PREFIX .. L["Restored last-good addon state. Reloading UI..."])
                ReloadUI()
            else
                print(PREFIX .. tostring(err))
            end
        end
    elseif msg == "pve" then
        NUS:ApplyMode("pve", ShouldDirectReload())
    elseif msg == "pvp" then
        NUS:ApplyMode("pvp", ShouldDirectReload())
    elseif msg == "toggle" or msg == "swap" then
        NUS:ToggleMode()
    elseif msg == "undo" then
        NUS:UndoStagedSwap()
    elseif msg == "masque" or msg:match("^masque%s+") then
        if ns.MasqueClassColor then
            local sub = msg:match("^masque%s+(.*)$") or ""
            ns.MasqueClassColor:HandleSlash(sub)
        else
            print(PREFIX .. (L["Masque class-colored borders module not loaded."] or "Masque class-colored borders module not loaded."))
        end
    elseif msg == "migrate-editmode" then
        NUS:RunManualEditModeMigration()
    elseif msg == "status" then
        NUS:PrintStatus()
    elseif msg == "diag" then
        NUS:LogState("/nemswap diag")
    else
        print(PREFIX .. (L["commands: /nemui [swap | toggle | pve | pvp | undo | addons | setup | minimap | masque | migrate-editmode | restore | status | diag]"]
            or "commands: /nemui [swap | toggle | pve | pvp | undo | addons | setup | minimap | masque | migrate-editmode | restore | status | diag]"))
        print(L["  /nemui opens options · /nemui toggle (or swap) flips PvE/PvP · /NemPvE and /NemPvP swap directly · /nemui minimap toggles the minimap button · /nemui migrate-editmode runs Edit Mode layout migration."]
            or "  /nemui opens options · /nemui toggle (or swap) flips PvE/PvP · /NemPvE and /NemPvP swap directly · /nemui minimap toggles the minimap button · /nemui migrate-editmode runs Edit Mode layout migration.")
        print(L["  Rollbacks: /nemui undo = Staged Swap Undo · /nemui restore = Last-Good Addon Restore · Setup Backup Restore is in /nemsetup (or /nemui Preferences)."]
            or "  Rollbacks: /nemui undo = Staged Swap Undo · /nemui restore = Last-Good Addon Restore · Setup Backup Restore is in /nemsetup (or /nemui Preferences).")
        print(L["  /nemsetup opens UI Setup · /nemaddons opens Addon Manager · /nemswap diag opens diagnostics."]
            or "  /nemsetup opens UI Setup · /nemaddons opens Addon Manager · /nemswap diag opens diagnostics.")
    end
end

SLASH_NEMUI1 = "/nemui"
SlashCmdList["NEMUI"] = function(msg)
    local trimmed = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" then
        SlashCmdList["NEMUISWAP"](trimmed)
        return
    end
    if NUS.OpenOptions then NUS:OpenOptions() elseif ns.OpenOptions then ns.OpenOptions() else print(PREFIX .. L["options panel not loaded"]) end
end

SLASH_NEMADDONS1 = "/nemaddons"
SLASH_NEMADDONS2 = "/nemset"
SlashCmdList["NEMADDONS"] = function()
    if ns.NemAddonManagerUI then
        ns.NemAddonManagerUI:Toggle()
    else
        print(PREFIX .. "Addon Manager UI not loaded")
    end
end

SLASH_NEMSETUP1 = "/nemsetup"
SlashCmdList["NEMSETUP"] = function()
    local setupUI = ns.UISetup or ns.NemUISetupUI
    if setupUI then
        setupUI:Toggle()
    else
        print(PREFIX .. (L["UI Setup not loaded"] or "UI Setup not loaded"))
    end
end
SLASH_NEMUIINSTALLER1 = "/nemuiinstaller"
SlashCmdList["NEMUIINSTALLER"] = SlashCmdList["NEMSETUP"]

SLASH_NEMPVE1 = "/NemPvE"
SlashCmdList["NEMPVE"] = function() NUS:ApplyMode("pve", ShouldDirectReload()) end

SLASH_NEMPVP1 = "/NemPvP"
SlashCmdList["NEMPVP"] = function() NUS:ApplyMode("pvp", ShouldDirectReload()) end


local function FormatBackupSummaryMessage(summary)
    local parts = {}
    local count = tonumber(summary.addonCount) or 0
    if count > 0 then
        parts[#parts + 1] = string_format(L["%d addon(s)"] or "%d addon(s)", count)
    end
    if summary.hasTalentLoadouts then
        parts[#parts + 1] = L["TalentLoadoutsEx loadouts"] or "TalentLoadoutsEx loadouts"
    end
    if summary.hasCVars then
        parts[#parts + 1] = L["Account CVars"] or "Account CVars"
    end
    if summary.hasEditMode then
        parts[#parts + 1] = L["Edit Mode Layouts"] or "Edit Mode Layouts"
    end
    if summary.hasCDM then
        parts[#parts + 1] = L["Cooldown Manager"] or "Cooldown Manager"
    end
    local what = #parts > 0 and table.concat(parts, ", ")
        or (L["saved settings"] or "saved settings")
    local dateStr = (type(summary.timestamp) == "string" and summary.timestamp ~= "")
        and summary.timestamp or (L["unknown date"] or "unknown date")
    local msg = string_format(
        L["Restore your original settings from backup (%s)?\n\nThis will restore: %s.\n\nThe UI will reload."]
            or "Restore your original settings from backup (%s)?\n\nThis will restore: %s.\n\nThe UI will reload.",
        dateStr, what)
    local disabledBackedUp = ns.GetDisabledBackedUpAddons and ns.GetDisabledBackedUpAddons() or {}
    if type(disabledBackedUp) == "table" and #disabledBackedUp > 0 then
        local cap = 5
        local shown = {}
        for i = 1, math_min(cap, #disabledBackedUp) do
            shown[i] = disabledBackedUp[i]
        end
        local listStr = table.concat(shown, ", ")
        if #disabledBackedUp > cap then
            listStr = listStr .. " " .. string_format(L["... and %d more"] or "... and %d more", #disabledBackedUp - cap)
        end
        msg = msg .. "\n\n|cffffaa00" .. string_format(
            L["Warning: %d backed-up addon(s) are not loaded and cannot save restored settings unless loaded first: %s"]
                or "Warning: %d backed-up addon(s) are not loaded and cannot save restored settings unless loaded first: %s",
            #disabledBackedUp, listStr) .. "|r"
    end
    return msg
end

function NUS:RequestRestoreOriginalSettings()
    if InCombatLockdown() then
        print(PREFIX .. (L["Leave combat first."] or "Leave combat first."))
        return false
    end
    local summary = ns.GetBackupSummary and ns.GetBackupSummary()
    if type(summary) ~= "table" or not summary.hasBackup then
        return false
    end
    local msg = FormatBackupSummaryMessage(summary)
    StaticPopup_Show("NEMUISWAP_RESTORE_ORIGINAL", msg)
    return true
end

--- Resolves saved installer selection, options, and target mode for alt Quick-Apply so
--- clicking Apply never blindly overwrites with (nil, nil, "pve") or an unrelated character's data.
function NUS:GetSavedAltApplyArgs()
    local sv = _G.NemUISwapSV
    local inst = type(sv) == "table" and type(sv.installer) == "table" and sv.installer or nil
    local key = (ns.DashKey and ns.DashKey()) or CharKey()
    local sourceKey = inst and type(inst.installed) == "table" and inst.installed.by or nil

    local vEntry = inst and type(inst.verify) == "table"
        and ((key ~= nil and inst.verify[key]) or (sourceKey and inst.verify[sourceKey])) or nil
    local selected = inst and type(inst.selected) == "table"
        and ((key ~= nil and inst.selected[key]) or (sourceKey and inst.selected[sourceKey])) or nil
    if not selected and vEntry and type(vEntry.selected) == "table" then
        selected = vEntry.selected
    end
    if not selected and not vEntry then
        return nil, nil, nil
    end

    local selectedCopy = selected and DeepCopy(selected) or nil
    local options = vEntry and type(vEntry.options) == "table" and DeepCopy(vEntry.options) or {}
    -- S1: New-character Quick-Apply never runs Cooldown Manager SetLayoutData without explicit consent.
    options.rogue = false

    local targetMode = (self.db and (self.db.currentMode == "pve" or self.db.currentMode == "pvp") and self.db.currentMode)
        or (sourceKey and sv and type(sv.chars) == "table" and type(sv.chars[sourceKey]) == "table"
            and (sv.chars[sourceKey].currentMode == "pve" or sv.chars[sourceKey].currentMode == "pvp")
            and sv.chars[sourceKey].currentMode)
        or (ns.NemUISetupUI and (ns.NemUISetupUI.targetMode == "pve" or ns.NemUISetupUI.targetMode == "pvp"
            or ns.NemUISetupUI.targetMode == "reload") and ns.NemUISetupUI.targetMode)
        or "reload"

    return selectedCopy, options, targetMode
end

function NUS:ApplyAltQuickApply()
    local sel, opts, targetMode = self:GetSavedAltApplyArgs()
    if ns.ApplyCharacter and targetMode then
        opts = type(opts) == "table" and DeepCopy(opts) or {}
        opts.rogue = false
        ns.ApplyCharacter(sel, opts, targetMode)
        return true
    end
    local setupUI = ns.UISetup or ns.NemUISetupUI
    if setupUI and setupUI.Open then setupUI:Open() end
    return false
end



-- Internal engine bridge shared with NemUISwapOverlays.lua and NemUISwapOptionsUI.lua.
ns._SwapCore = {
    NUS_VERSION                 = NUS_VERSION,
    PREFIX                      = PREFIX,
    MINIMAP_BORDER_OVERLAP      = MINIMAP_BORDER_OVERLAP,
    DiagLog                     = DiagLog,
    ASPECT                      = ASPECT,
    DefaultTargets              = DefaultTargets,
    DeepCopy                    = DeepCopy,
    IsHealerRole                = IsHealerRole,
    EnsureDefaultTargets        = EnsureDefaultTargets,
    MigrateTargets              = MigrateTargets,
    RepairTargets               = RepairTargets,
    SeedDamageMeter             = SeedDamageMeter,
    BuildDefaultVariants        = BuildDefaultVariants,
    AceDBRegistry               = AceDBRegistry,
    FindAceDB                   = FindAceDB,
    AceDBProfiles               = AceDBProfiles,
    HasInstalledPack            = HasInstalledPack,
    NEM_PROFILE                 = NEM_PROFILE,
    EXPORT_SCHEMA               = EXPORT_SCHEMA,
    EXPORT_ENCODE_OPTS          = EXPORT_ENCODE_OPTS,
    EXPORT_DECODE_OPTS          = EXPORT_DECODE_OPTS,
    SetConfigurationDirty       = function(v) configurationDirty = v and true or false end,
    ResolveValue                = ResolveValue,
    CaptureSam                  = CaptureSam,
    CaptureEditMode             = CaptureEditMode,
    CaptureCurrent              = CaptureCurrent,
    TargetValueExists           = TargetValueExists,
    DefaultAddonSetName         = DefaultAddonSetName,
    IsCapturableTarget          = IsCapturableTarget,
    BuildCaptureAddonSetWarning = BuildCaptureAddonSetWarning,
    ShouldDirectReload          = ShouldDirectReload,
    EditModeLayoutsReady        = EditModeLayoutsReady,
    EnsureOnboardingTable       = EnsureOnboardingTable,
    SetEditModeReadyCallback    = function(fn) editModeReadyCallback = fn end,
    GetPendingMode              = function() return pendingMode end,
    SetPendingMode              = function(m) pendingMode = m end,
    GetEditModeLayoutsLoaded    = function() return editModeLayoutsLoaded end,
    HasEnabledHealerOverride    = HasEnabledHealerOverride,
    ProfileKey                  = ProfileKey,
    CharKey                     = CharKey,
    IsSecretValue               = IsSecretValue,
    EditModePresetCount         = EditModePresetCount,
}

-- Part B / E1 / E2: First-login & new-alt prompt trigger on first PLAYER_ENTERING_WORLD.
-- Strictly event-driven: registers on PLAYER_LOGIN, unregisters immediately on first
-- PLAYER_ENTERING_WORLD, then runs one-shot C_Timer.After(0.8) -> ns.RunWhenSafe.
local loginPromptFrame = CreateFrame("Frame")
NUS.loginPromptFrame = loginPromptFrame

function NUS:RunLoginPrompt()
    if not self.sv then return false end
    local setupUI = ns.UISetup or ns.NemUISetupUI

    -- 1. A1 / F-T1 / F-T2 pending install resume (fires on both initial login and /reload).
    -- Never run ns.Install, writers, or ReloadUI() from a timer/event: show the click-to-finish
    -- Resume card so all writes + ReloadUI() execute inside a real hardware click.
    local pending = ns.GetPendingInstall and ns.GetPendingInstall()
    if pending then
        if ns.ShowResumeInstallCard then ns.ShowResumeInstallCard(pending) end
        return "resume_card"
    end

    -- 2. Onboarding / new-alt prompt.
    if ns.IsSourceAccount and ns.IsSourceAccount() then return false end

    local profKey = ProfileKey()
    local ob = EnsureOnboardingTable()
    if ob.seen[profKey] then return false end

    -- N2: First-run Setup is independent of prefs.promptOnNewAlt (uses account-wide onboarding.skipSetup).
    if not ob.setupComplete then
        if ob.skipSetup == true then return false end
        if setupUI and setupUI.Open then
            setupUI:Open()
            return "setup"
        end
        return false
    end

    if ns.GetPrefs().promptOnNewAlt == false then return false end
    if ns.ShowAltQuickApplyCard then ns.ShowAltQuickApplyCard() end
    return "alt_card"
end

local function ScheduleLoginPrompt()
    local function FireWhenSafe()
        ns.RunWhenSafe(function()
            NUS:RunLoginPrompt()
        end)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.8, FireWhenSafe)
    else
        FireWhenSafe()
    end
end

loginPromptFrame:SetScript("OnEvent", function(self, _, isInitialLogin, isReloadingUi)
    if isInitialLogin == false and isReloadingUi == false then return end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    ScheduleLoginPrompt()
end)

local NEM_BORDER_NAME = "Nem: Border"
local NEM_BORDER_PATH = [[Interface\AddOns\NemUISwap\Media\NemBorder.tga]]
local sharedMediaRegistered = false

local function RegisterSharedMedia()
    if sharedMediaRegistered then return true end
    local ls = _G.LibStub
    if type(ls) ~= "table" and type(ls) ~= "function" then return false end
    local ok, LSM = pcall(ls, "LibSharedMedia-3.0", true)
    if not ok or type(LSM) ~= "table" or type(LSM.Register) ~= "function" then return false end
    local regOk = pcall(LSM.Register, LSM, "border", NEM_BORDER_NAME, NEM_BORDER_PATH)
    if regOk then
        sharedMediaRegistered = true
        return true
    end
    return false
end
ns.RegisterSharedMedia = RegisterSharedMedia
RegisterSharedMedia()

-- Initialization
if not sharedMediaRegistered then
    NUS:RegisterEvent("ADDON_LOADED")
end
NUS:RegisterEvent("PLAYER_LOGIN")
NUS:RegisterEvent("PLAYER_ENTERING_WORLD")
if NUS.RegisterUnitEvent then
    NUS:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
else
    NUS:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
end
NUS:RegisterEvent("UI_SCALE_CHANGED")
NUS:RegisterEvent("DISPLAY_SIZE_CHANGED")
NUS:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if RegisterSharedMedia() then
            self:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "PLAYER_LOGIN" then
        RegisterSharedMedia()
        self:UnregisterEvent("ADDON_LOADED")
        local firstLogin = (loginTime == nil)
        loginTime = GetTime and GetTime() or 0
        if firstLogin and editModeLoadedAt ~= nil then
            local delta = editModeLoadedAt - loginTime
            local line = string_format("EDIT_MODE_LAYOUTS_UPDATED loaded layouts=%d timing=%+.3fs",
                editModeLoadedCount or -1, delta)
            editModeLoadedLine = line
            pendingEditModeDiag = line
        end
        -- Published on NUS as well, so the options panel can log through the same source tag.
        if NemDiagnostics then
            NUSDiag  = NemDiagnostics:RegisterSource("NemUISwap", NUS_VERSION, "nus")
            self.Diag = NUSDiag
            if ns.SetDiagLogger then ns.SetDiagLogger(NUSDiag) end
            if pendingEditModeDiag then
                DiagLog("editmode", "%s", pendingEditModeDiag)
                pendingEditModeDiag = nil
            end
        end
        ns.UISetup = ns.UISetup or ns.NemUISetupUI
        self:InitDB()
        if ns.NemAddonManager then
            ns.NemAddonManager:Init()
        end
        if ns.NemAddonManagerUI then
            ns.NemAddonManagerUI:HookGameMenu()
        end
        if self.BuildOptionsPanel then self:BuildOptionsPanel() end
        if ns._CreateMinimapButton then ns._CreateMinimapButton() end
        if ns._RegisterPassiveLDB then ns._RegisterPassiveLDB() end
        if self.UpdateMinimap then self:UpdateMinimap() end
        if self.SetMinimapHidden then self:SetMinimapHidden(not ns.GetPrefs().showMinimap) end
        if ns.MasqueClassColor then
            ns.MasqueClassColor:OnLogin()
        end
        if not self._unknownCharKey then
            self:ApplyPending()
        end
        if self.db and self.db.pendingSwapToast and not self.db.pendingApply then
            local toastMode = self.db.pendingSwapToast
            local toastSummary = self.db.pendingSwapSummary
            self.db.pendingSwapToast = nil
            self.db.pendingSwapSummary = nil
            if self.ShowSwapToast then self:ShowSwapToast(toastMode, toastSummary) end
        end
        if ns.InstallerOnLogin then
            ns.InstallerOnLogin()
        end
        self:TryAutoMigrateSVAnchors()
        self:ReconcileAspectFitUiScale()
        if editModeLayoutsLoaded then
            self:TryAutoMigrateEditModeLayouts()
        end
        loginPromptFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:CheckInstanceSwap()
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        self:UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        self:ApplyPending(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingMode then
            local m = pendingMode
            pendingMode = nil
            self:ApplyMode(m, false)
        elseif self._pendingApplyInCombat then
            self._pendingApplyInCombat = false
            self:ApplyPending(editModeLayoutsLoaded)
        end
        if self._pendingUiScaleReconcile then
            self._pendingUiScaleReconcile = false
            self:ReconcileAspectFitUiScale()
        end
        if self._pendingEditModeMigration then
            self._pendingEditModeMigration = false
            self:TryAutoMigrateEditModeLayouts()
        end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        self:HandleRoleChanged(...)
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        if self.UpdateMinimap then self:UpdateMinimap() end
    end
end)
