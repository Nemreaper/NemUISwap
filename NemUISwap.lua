local ADDON_NAME, ns = ...
local NUS = CreateFrame("Frame")
_G.NemUISwap = NUS
ns.NUS = NUS

local L = ns.L

local NUS_VERSION = "v12.1.32"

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

local PREFIX        = "|cff26d1ffNem: UI Swap|r: "
local MINIMAP_BORDER_OVERLAP = 6
local function EditModePresetCount()
    local meta = Enum and Enum.EditModePresetLayoutsMeta
    local n = meta and meta.NumValues
    if type(n) == "number" and n >= 1 then return n end
    return 2
end

ns.version = NUS_VERSION
ns.prefix  = PREFIX

-- Source-tagged diagnostics handle; nil until the shared collector registers us at login.
local NUSDiag
local function DiagLog(cat, fmt, ...)
    if NUSDiag then NUSDiag:Log(cat, fmt, ...) end
end
ns.DiagLog = DiagLog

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

local function IsSecretValue(v)
    local check = _G.issecretvalue
    return check ~= nil and check(v) == true
end

local function PlainOrEmpty(v)
    if type(v) ~= "string" or IsSecretValue(v) then return nil end
    return v
end

local function PlainString(v)
    local s = PlainOrEmpty(v)
    if s == nil or s == "" then return nil end
    return s
end

local function SafeIdentityCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

-- The installer engine's DashKey is the key sv.chars and the install records are written
-- under, so this must produce the same string. A blank realm ("" is truthy) or a secret value
-- falls back to GetRealmName() and then "?", never "Name-".
local function CharKey()
    if ns.DashKey then return ns.DashKey() end
    local name, realm = SafeIdentityCall(UnitFullName, "player")
    name, realm = PlainString(name), PlainString(realm)
    if realm == nil then realm = PlainString((SafeIdentityCall(GetRealmName))) end
    return (name or "?") .. "-" .. (realm or "?")
end
ns.CharKey = CharKey

local function IsRegionalUniqueNames()
    if type(_G.RegionalUniqueNamesEnabled) ~= "function" then return false end
    local ok, on = pcall(_G.RegionalUniqueNamesEnabled)
    if not ok or IsSecretValue(on) then return nil end
    return on and true or false
end

local function ReadPlayerFirstName()
    local name = type(_G.UnitNameUnmodified) == "function"
        and PlainString((SafeIdentityCall(_G.UnitNameUnmodified, "player"))) or nil
    if name == nil then
        name = PlainString((SafeIdentityCall(UnitName, "player")))
    end
    return name
end

local function ReadRegionalTwoName()
    local name, surname
    if type(_G.UnitNameUnmodified) == "function" then
        name, surname = SafeIdentityCall(_G.UnitNameUnmodified, "player")
        name, surname = PlainString(name), PlainString(surname)
    end
    if name == nil or surname == nil then
        local uName, uSurname = SafeIdentityCall(UnitName, "player")
        name, surname = PlainString(uName), PlainString(uSurname)
    end
    if name ~= nil and surname ~= nil then
        return name .. " " .. surname, name
    end
    return nil, name
end

-- Profile keys use "<First> <Surname>" when RegionalUniqueNamesEnabled() is true
-- (WoW Forever 1.60.1+, lockstep with all sister Nem addons and AceDB-3.0 minor 40),
-- and "<Name> - <Realm>" otherwise.
local function ProfileKey()
    local regional = IsRegionalUniqueNames()
    if regional == true then
        local twoName = ReadRegionalTwoName()
        if twoName then return twoName end
    end
    if ns.NemKey then
        local k = ns.NemKey()
        if PlainString(k) then return k end
    end
    local name = ReadPlayerFirstName()
    local realm = PlainOrEmpty((SafeIdentityCall(GetRealmName)))
    return (name or "?") .. " - " .. (realm or "?")
end
ns.ProfileKey = ProfileKey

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

function ns.IsEditModeLayoutsReady()
    if not (C_EditMode and C_EditMode.GetLayouts) then return false end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok then return false end
    return type(info) == "table" and type(info.layouts) == "table"
        and (#info.layouts > 0 or editModeLayoutsLoaded)
end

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
    if IsRegionalUniqueNames() ~= true then return end
    local twoName, firstName = ReadRegionalTwoName()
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
    local _, rawRealm = SafeIdentityCall(UnitFullName, "player")
    rawRealm = PlainString(rawRealm) or PlainString((SafeIdentityCall(GetRealmName)))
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
    local playerName = ReadPlayerFirstName()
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
    self:RefreshApplyButtons()
    self:UpdateMinimap()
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
    self:RefreshApplyButtons()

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
        self:RefreshApplyButtons()
        self:UpdateMinimap()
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
    self:RefreshApplyButtons()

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

    self:UpdateMinimap()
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
    if not (C_EditMode and C_EditMode.GetLayouts) then return false, true end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok then return false, true end
    local ready = type(info) == "table" and type(info.layouts) == "table"
        and (#info.layouts > 0 or editModeLayoutsLoaded)
    return ready, false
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
            self:ShowSwapToast(pending.mode, summary)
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
        self:UpdateMinimap()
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

-- Namespace API
ns.GetDB         = function() return NUS.db end
ns.GetAccountDB  = function() return NUS.sv end
ns.GetProfile    = function() return NUS.profile end
ns.GetProfileDB  = function() return NUS.profiles end
ns.GetTargets    = function() return NUS:GetTargets() end
ns.ApplyMode     = function(mode, reloadNow) return NUS:ApplyMode(mode, reloadNow) end
ns.ToggleMode    = function() return NUS:ToggleMode() end
ns.UpdateMinimap = function() NUS:UpdateMinimap() end
ns.SetMinimapHidden = function(hide) NUS:SetMinimapHidden(hide) end
ns.TARGET_TYPES  = { "addonSet", "cvar", "global", "sam", "editmode", "miniauras", "acedb" }
ns.UISetup       = ns.UISetup or ns.NemUISetupUI

-- Options Panel
local UI = ns.UI

local NUS_UI_FONT = "Interface\\AddOns\\NemUISwap\\Fonts\\Prototype.ttf"

-- SetFont has no glyph fallback, so the panel font must actually contain the locale's script
-- or every label renders as empty boxes. Prototype.ttf is Latin-only, so Russian and Korean
-- ship their own bundled font. Pointing at the client's own font files instead does not work:
-- those ship per client language, so the path silently fails or lands on partial coverage for
-- everyone else. Chinese has no bundled font (a full one is many megabytes), so it returns nil
-- and keeps the Blizzard font object it was created with — Reface is a no-op without a path,
-- and Blizzard's own fonts cover every language the client ships.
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
NUS.GetLocaleUIFont = LocaleUIFont

-- NemFramework's UI.ApplyFont adds the per-alphabet fallback, so non-Latin character names
-- and addon titles do not render as boxes. Plain SetFont only when the framework is absent.
function NUS.ApplyFont(fs, path, size, flags)
    local apply = UI and UI.ApplyFont
    if apply then return apply(fs, path, size, flags) end
    fs:SetFont(path, size, flags)
    return fs
end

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
    FALLBACK_PALETTE = {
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
        -- v2 aliases
        BG_ROOT        = { 0.043, 0.063, 0.102, 1.00 },
        BG_MAIN        = { 0.043, 0.063, 0.102, 1.00 },
        BG_ROW         = { 0.106, 0.141, 0.208, 1.00 },
        BG_ROW_ALT     = { 0.094, 0.125, 0.184, 1.00 },
        BG_INPUT       = { 0.024, 0.035, 0.063, 1.00 },
        BG_BTN         = { 0.106, 0.141, 0.208, 1.00 },
        BORDER_SUBTLE  = { 1.0,   1.0,   1.0,   0.08 },
    },
    FLAT_BOX_BACKDROP = {
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile     = false,
        edgeSize = 1,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    },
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

function OPT.GetPalette()
    return (UI and UI.PALETTE) or OPT.FALLBACK_PALETTE
end

function OPT.GetAccentTiers(r, g, b)
    if r == nil then r, g, b = ns.GetClassTheme() end
    if UI and UI.ComputeAccentTiers then
        return UI.ComputeAccentTiers(r, g, b)
    end
    local Y = 0.2126 * (r or 1) + 0.7152 * (g or 1) + 0.0722 * (b or 1)
    local ySafe = math_max(Y, 0.22)
    local sa = math_max(0.38, math_min(0.82, 0.36 / ySafe))
    local fa = math_max(0.11, math_min(0.28, 0.12 / ySafe))
    return {
        r = r or 1, g = g or 1, b = b or 1, Y = Y,
        strokeAlpha = sa, fillAlpha = fa,
        accentText = { r or 1, g = g or 1, b = b or 1, 1 },
        accentLine = { r or 1, g = g or 1, b = b or 1, sa },
        accentFill = { r or 1, g = g or 1, b = b or 1, fa },
    }
end

function OPT.ApplyFlatBox(frame, bg, br, bgc, bb, ba)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(OPT.FLAT_BOX_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if br then frame:SetBackdropBorderColor(br, bgc, bb, ba or 1) end
end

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

local function GetClassTheme()
    local class
    if type(UnitClass) == "function" then
        local ok, _, c = pcall(UnitClass, "player")
        if ok and type(c) == "string" and c ~= "" and not IsSecretValue(c) then
            class = c
        end
    end
    if class then
        if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
            local ok, col = pcall(C_ClassColor.GetClassColor, class)
            if ok and type(col) == "table"
                and type(col.r) == "number" and not IsSecretValue(col.r)
                and type(col.g) == "number" and not IsSecretValue(col.g)
                and type(col.b) == "number" and not IsSecretValue(col.b) then
                return col.r, col.g, col.b
            end
        end
        local rcc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
        if type(rcc) == "table"
            and type(rcc.r) == "number" and not IsSecretValue(rcc.r)
            and type(rcc.g) == "number" and not IsSecretValue(rcc.g)
            and type(rcc.b) == "number" and not IsSecretValue(rcc.b) then
            return rcc.r, rcc.g, rcc.b
        end
    end
    return 1, 1, 1
end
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

-- M7: Count installed pack addons that have a newer shipped profile version available.
function OPT.CountPackUpdates()
    if type(ns.HasProfileUpdate) ~= "function" or type(ns.Data) ~= "table" then return 0 end
    local meta = ns.Data.meta
    if type(meta) ~= "table" or type(meta.addons) ~= "table" then return 0 end
    local count = 0
    for _, a in ipairs(meta.addons) do
        if type(a) == "table" and a.folder and ns.HasProfileUpdate(a.folder) then
            count = count + 1
        end
    end
    return count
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

local ShowCaptureConfirmModal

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

    ShowCaptureConfirmModal(mode, capturable)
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
        self:RefreshApplyButtons()
    end
    self:UpdateMinimap()
    if Refresh then Refresh() end
    print(PREFIX .. string_format(
        L["captured current UI into |cffffd100%s|r (%d settings)."]
            or "captured current UI into |cffffd100%s|r (%d settings).",
        mode:upper(), capturedCount))
    return true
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
            configurationDirty = true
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
        print(PREFIX .. (L["commands: /nemui [swap | pve | pvp | addons | setup | masque | restore | status | diag]"]
            or "commands: /nemui [swap | pve | pvp | addons | setup | masque | restore | status | diag]"))
        print(L["  /nemui opens options · /nemui swap flips PvE/PvP · /NemPvE and /NemPvP swap directly."]
            or "  /nemui opens options · /nemui swap flips PvE/PvP · /NemPvE and /NemPvP swap directly.")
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

-- Machined Lit Slate v3.5 button helper for standalone onboarding cards (M2: neutral slate + additive light pipe)
local function MakeCardButton(parent, width, height, text, isPrimary, onClick)
    local PAL = OPT.GetPalette()
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    local cr, cg, cb = GetClassTheme()
    local tiers = OPT.GetAccentTiers(cr, cg, cb)
    local lr, lg, lb = tiers.lr or cr, tiers.lg or cg, tiers.lb or cb
    local idleBg = isPrimary and (PAL.BG_CTA or { 0.115, 0.152, 0.220, 0.98 })
        or (PAL.BG_RAISED or { 0.106, 0.141, 0.208, 0.98 })
    local hoverBg = isPrimary and (PAL.BG_CTA_HOV or { 0.145, 0.192, 0.275, 1.00 })
        or (PAL.BG_RAISED_HOV or { 0.137, 0.184, 0.267, 1.00 })

    local plateFill, pipe
    if btn.SetBackdrop then
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        if UI and UI.ApplyMachinedPlate then
            btn:SetBackdropColor(0, 0, 0, 0)
            btn:SetBackdropBorderColor(1, 1, 1, isPrimary and 0.12 or 0.08)
            plateFill = UI.ApplyMachinedPlate(btn, idleBg)
        else
            btn:SetBackdropColor(idleBg[1], idleBg[2], idleBg[3], idleBg[4] or 0.98)
            btn:SetBackdropBorderColor(1, 1, 1, isPrimary and 0.14 or 0.10)
        end
    end
    if isPrimary and UI and UI.ApplyLightPipe then
        pipe = UI.ApplyLightPipe(btn, { coreHeight = 2, glowHeight = math_max(12, math.floor(height * 0.62)) })
        if pipe then pipe:Paint(cr, cg, cb, "idle") end
    end
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    fs:SetTextColor(1, 1, 1, 1)
    local font = LocaleUIFont()
    if font and fs.SetFont then NUS.ApplyFont(fs, font, 11, "") end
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

ShowCaptureConfirmModal = function(mode, capturable)
    if not CreateFrame then return nil end

    local f = captureConfirmFrame
    if not f then
        local cr, cg, cb = ns.GetClassTheme()
        f = CreateFrame("Frame", "NemUISwapCaptureConfirmFrame", UIParent, "BackdropTemplate")
        f:SetSize(440, 260)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        tinsert(UISpecialFrames, "NemUISwapCaptureConfirmFrame")
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_REGEN_DISABLED" and self:IsShown() then
                self:Hide()
            end
        end)

        if f.SetBackdrop then
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            f:SetBackdropColor(0.063, 0.090, 0.141, 0.97)
            f:SetBackdropBorderColor(1, 1, 1, 0.14)
        end
        if UI and UI.ApplyMachinedPlate then
            UI.ApplyMachinedPlate(f, { 0.063, 0.090, 0.141, 0.97 })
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
        logo:SetTexture(MINIMAP_ICON_NEUTRAL, nil, nil, "TRILINEAR")
        if logo.SetSnapToPixelGrid then logo:SetSnapToPixelGrid(false) end
        if logo.SetTexelSnappingBias then logo:SetTexelSnappingBias(0) end

        local font = LocaleUIFont()
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
        title:SetTextColor(cr, cg, cb)
        if font and title.SetFont then NUS.ApplyFont(title, font, 13, "") end
        f.title = title

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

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
    local cr, cg, cb = GetClassTheme()
    local f = CreateFrame("Frame", "NemUISwapAltFrame", UIParent, "BackdropTemplate")
    f:SetSize(380, 180)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "NemUISwapAltFrame")

    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        f:SetBackdropColor(0.063, 0.090, 0.141, 0.97)
        f:SetBackdropBorderColor(1, 1, 1, 0.14)
    end
    if UI and UI.ApplyMachinedPlate then
        UI.ApplyMachinedPlate(f, { 0.063, 0.090, 0.141, 0.97 })
    end
    local altTopRail = f:CreateTexture(nil, "OVERLAY")
    altTopRail:SetHeight(2)
    altTopRail:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    altTopRail:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    altTopRail:SetColorTexture(cr, cg, cb, 0.85)
    f.topRail = altTopRail

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(24, 24)
    logo:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    logo:SetTexture(MINIMAP_ICON_NEUTRAL, nil, nil, "TRILINEAR")
    if logo.SetSnapToPixelGrid then logo:SetSnapToPixelGrid(false) end
    if logo.SetTexelSnappingBias then logo:SetTexelSnappingBias(0) end

    local font = LocaleUIFont()
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    title:SetText(L["New Character Detected"] or "New Character Detected")
    title:SetTextColor(cr, cg, cb)
    if font and title.SetFont then NUS.ApplyFont(title, font, 13, "") end

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function()
        ns.MarkCharacterSeen()
        if NUS.db then NUS.db.altPromptDismissed = true end
        f:Hide()
    end)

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
            local cr, cg, cb = ns.GetClassTheme()
            f = CreateFrame("Frame", "NemUISwapResumeFrame", UIParent, "BackdropTemplate")
            f:SetSize(412, 162)
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
            f:SetFrameStrata("DIALOG")
            f:SetMovable(true)
            f:EnableMouse(true)
            f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving)
            f:SetScript("OnDragStop", f.StopMovingOrSizing)
            f:SetClampedToScreen(true)
            tinsert(UISpecialFrames, "NemUISwapResumeFrame")

            if f.SetBackdrop then
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                })
                f:SetBackdropColor(0.063, 0.090, 0.141, 0.97)
                f:SetBackdropBorderColor(1, 1, 1, 0.14)
            end
            if UI and UI.ApplyMachinedPlate then
                UI.ApplyMachinedPlate(f, { 0.063, 0.090, 0.141, 0.97 })
            end
            local resTopRail = f:CreateTexture(nil, "OVERLAY")
            resTopRail:SetHeight(2)
            resTopRail:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            resTopRail:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
            resTopRail:SetColorTexture(cr, cg, cb, 0.85)
            f.topRail = resTopRail

            local logo = f:CreateTexture(nil, "ARTWORK")
            logo:SetSize(24, 24)
            logo:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
            logo:SetTexture(MINIMAP_ICON_NEUTRAL, nil, nil, "TRILINEAR")
            if logo.SetSnapToPixelGrid then logo:SetSnapToPixelGrid(false) end
            if logo.SetTexelSnappingBias then logo:SetTexelSnappingBias(0) end

            local font = LocaleUIFont()
            local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
            title:SetText(L["Nem: UI Swap — Finish Install"] or "Nem: UI Swap — Finish Install")
            title:SetTextColor(cr, cg, cb)
            if font and title.SetFont then NUS.ApplyFont(title, font, 13, "") end
            f.title = title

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
                        editModeReadyCallback = nil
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
                        editModeReadyCallback = nil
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
                    editModeReadyCallback = nil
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
        editModeReadyCallback = nil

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
            editModeReadyCallback = function()
                if settled or token ~= resumeWaitToken then return end
                settled = true
                SetResumeFinishEnabled(f, true)
                f.status:SetText(readyMsg)
                f.status:SetTextColor(0.88, 0.90, 0.94)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(5, function()
                    if settled or token ~= resumeWaitToken then return end
                    settled = true
                    editModeReadyCallback = nil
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
        ns.ShowResumeInstallCard(pending)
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
    ShowAltQuickApplyCard()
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
        self:BuildOptionsPanel()
        CreateMinimapButton()
        RegisterPassiveLDB()
        self:UpdateMinimap()
        self:SetMinimapHidden(not ns.GetPrefs().showMinimap)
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
            self:ShowSwapToast(toastMode, toastSummary)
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
        self:UpdateMinimap()
    end
end)
