local _, ns = ...
if _G.WOW_PROJECT_ID == nil or _G.WOW_PROJECT_ID ~= _G.WOW_PROJECT_CAMELOT then return end
local meta = ns.Data and ns.Data.meta
if type(meta) ~= "table" or meta.channel ~= "forever" then
    if ns.Log then ns.Log("forever", "Forever snapshot missing; Forever overrides not applied") end
    return
end

-- WoW Forever overrides for the retail installer. Loaded last by NemUISwap_Camelot.toc; every
-- field replaced here is looked up by the retail code at call time, so no retail file changes.

local W = ns.Writers
if type(W) ~= "table" or type(W.ace) ~= "table" or type(W.nemuiswap) ~= "table"
    or type(ns.CanRun) ~= "function" or type(ns.Verify) ~= "function"
    or type(ns.Materialize) ~= "function" then
    if ns.Log then ns.Log("forever", "retail installer incomplete; Forever overrides not applied") end
    return
end

local S1 = "Character name is not readable yet. Try again in a moment."
local S2 = "Character name was not readable when this session started. Type /reload, then run setup again."
local EDIT_MODE_NOTICE = "The %s Edit Mode layout could not be read on this client and will be skipped. The Edit Mode swap is turned off; after you import a layout named %s, turn it back on in /nemui."
local UNKNOWN_NOTICE = "%d addons were checked only against their saved settings, not the live addon: %s."

local logged = {}

local function Log(fmt, ...)
    if ns.Log then ns.Log("forever", fmt, ...) end
end

-- Expect wrappers run on every status refresh, so their lines are logged once per session.
local function LogOnce(key, fmt, ...)
    if logged[key] then return end
    logged[key] = true
    Log(fmt, ...)
end

local function Text(s)
    return (ns.L and ns.L[s]) or s
end

local function IsSecret(v)
    local check = _G.issecretvalue
    return check ~= nil and check(v) == true
end

-- nil means unknown, never "no name".
local function PlainOrEmpty(v)
    if type(v) ~= "string" then return nil end
    if IsSecret(v) then
        LogOnce("secret", "a character name value is secret; treated as unknown")
        return nil
    end
    return v
end

local function Plain(v)
    local s = PlainOrEmpty(v)
    if s == nil or s == "" then return nil end
    return s
end

local function DescribeVal(v)
    if v == nil then return "nil" end
    if IsSecret(v) then return "secret" end
    if type(v) == "string" then
        return v == "" and "empty" or "ok"
    end
    return type(v)
end

local function DescribeCall(fn, two, ...)
    if type(fn) ~= "function" then return "missing" end
    local ok, a, b = pcall(fn, ...)
    if not ok then return "err" end
    if two then
        return DescribeVal(a) .. "," .. DescribeVal(b)
    end
    return DescribeVal(a)
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

-- true, false, or nil when the rule cannot be read.
local function RegionalNames()
    local fn = _G.RegionalUniqueNamesEnabled
    if type(fn) ~= "function" then return false end
    local ok, on = pcall(fn)
    if not ok or IsSecret(on) then return nil end
    return on and true or false
end

local function RegionalTwoName()
    local name, surname = SafeCall(_G.UnitNameUnmodified, "player")
    name, surname = Plain(name), Plain(surname)
    if name == nil or surname == nil then
        local uName, uSurname = SafeCall(UnitName, "player")
        name, surname = Plain(uName), Plain(uSurname)
    end
    if name == nil or surname == nil then return nil end
    return name .. " " .. surname
end

-- Mirrors the charKey of AceDB-3.0 minor 40 as bundled on Forever.
local function AceKey()
    local regional = RegionalNames()
    if regional == nil then return nil end
    if regional then
        return RegionalTwoName()
    end
    local name = Plain((SafeCall(_G.UnitNameUnmodified, "player")))
    if name == nil then
        name = Plain((SafeCall(UnitName, "player")))
    end
    local realm = Plain((SafeCall(GetRealmName)))
    if name == nil or realm == nil then return nil end
    return name .. " - " .. realm
end

-- Mirrors the character key used by NemUISwap and the Nem: Alerts addons on Forever.
local function NemKey()
    local regional = RegionalNames()
    if regional == nil then return nil end
    if regional then
        return RegionalTwoName()
    end
    local name = Plain((SafeCall(_G.UnitNameUnmodified, "player")))
    if name == nil then
        name = Plain((SafeCall(UnitName, "player")))
    end
    local realm = PlainOrEmpty((SafeCall(GetRealmName)))
    if name == nil or realm == nil then return nil end
    return name .. " - " .. realm
end

-- {{CHAR_DASH}} with regional names on: GetRealmName() is "" there, so the dash form is
-- "First-Surname". A surname that reads as a plain "" gives "First"; a secret or missing
-- part gives nil, never "First-".
local NAME_SOURCES = { "UnitNameUnmodified", "UnitName", "UnitFullName" }
local function CharDash(retail)
    local regional = RegionalNames()
    if regional == nil then return nil end
    if not regional then return retail() end
    local firstOnly
    for _, fnName in ipairs(NAME_SOURCES) do
        local a, b = SafeCall(_G[fnName], "player")
        local first, surname = Plain(a), PlainOrEmpty(b)
        if first ~= nil and surname ~= nil then
            if surname ~= "" then return first .. "-" .. surname end
            firstOnly = firstOnly or first
        end
    end
    return firstOnly
end

local H = {
    channel = "forever",
    Data = ns.Data,
    AceKey = AceKey,
    NemKey = NemKey,
    unknown = {},
    editMode = {},
    editModeSkipped = false,
    editModeNotices = {},
    DashKey = function(...) return ns.DashKey(...) end,
    IsSourceAccount = function(...) return ns.IsSourceAccount(...) end,
    CanRun = function(...) return ns.CanRun(...) end,
    WriteAccount = function(...) return ns.WriteAccount(...) end,
    WriteCharacter = function(...) return ns.WriteCharacter(...) end,
    Materialize = function(...) return ns.Materialize(...) end,
    CountDifferences = function(...) return ns.CountDifferences(...) end,
    Verify = function(...) return ns.Verify(...) end,
}

local function MarkUnknown(var, reason)
    H.unknown[var] = reason
    LogOnce("var:" .. var, "%s checked against its saved settings only: %s", var, reason)
end

-- 1. Identity
ns.AceKey = AceKey
ns.NemKey = NemKey
if type(ns.CharDash) == "function" then
    local retailCharDash = ns.CharDash
    ns.CharDash = function() return CharDash(retailCharDash) end
end
-- G4: Override ns.DashKey so blank-realm regional Forever servers key per-character SV/backups
-- by "First-Surname" (or nil when unreadable) instead of collapsing onto "First-?".
if type(ns.DashKey) == "function" then
    local retailDashKey = ns.DashKey
    ns.DashKey = function()
        local regional = RegionalNames()
        if regional == nil then return nil end
        if regional then
            local realm = PlainOrEmpty((SafeCall(GetRealmName)))
            if realm == nil then return nil end
            if realm == "" then
                return CharDash(retailDashKey)
            end
        end
        return retailDashKey()
    end
end
H.CharDash = function() return ns.CharDash and ns.CharDash() end

-- 2. AceDB addons: the stored key and profile, plus what the live AceDB object really reads.
local function IsRootFor(db, sv)
    return rawget(db, "parent") == nil and rawget(db, "sv") == sv
end

local function LiveAce(var)
    local ok, AceDB = pcall(_G.LibStub, "AceDB-3.0", true)
    if not ok or type(AceDB) ~= "table" or type(AceDB.db_registry) ~= "table" then return nil end
    local sv = rawget(_G, var)
    if type(sv) ~= "table" then return nil end
    for db in pairs(AceDB.db_registry) do
        local okRoot, isRoot = pcall(IsRootFor, db, sv)
        if okRoot and isRoot then return db end
    end
    return nil
end

-- Wraps a stored-settings pair with the live character key and profile, or returns nil when
-- either live value cannot be read.
local function WithLive(var, expected, actual, key, profileName, liveChar, okProfile, liveProfile)
    if not okProfile or type(liveChar) ~= "string" or IsSecret(liveChar) or IsSecret(liveProfile) then
        MarkUnknown(var, "live profile unreadable")
        return nil
    end
    return { stored = expected, live = { char = key, profile = profileName } },
        { stored = actual, live = { char = liveChar, profile = liveProfile } }
end

local retailAceExpect = W.ace.expect
W.ace.expect = function(var, data, ...)
    local key = AceKey()
    if key == nil then
        MarkUnknown(var, "name unreadable")
        return { unknown = true }, {}
    end
    local expected, actual, isUnknown = retailAceExpect(var, data, ...)
    if isUnknown then return expected, actual, isUnknown end
    local db = LiveAce(var)
    if not db then
        MarkUnknown(var, "no live AceDB")
        return expected, actual
    end
    local keys = rawget(db, "keys")
    local liveChar
    if type(keys) == "table" then liveChar = rawget(keys, "char") end
    local okProfile, liveProfile = pcall(db.GetCurrentProfile, db)
    local e, a = WithLive(var, expected, actual, key, data.profileName, liveChar, okProfile, liveProfile)
    if e == nil then return expected, actual end
    return e, a
end

-- 3. Nem: Alerts addons use the lockstep NemKey ("First Surname" when regional, "Name - Realm" otherwise) through NemFramework's profile DB.
W.nemprofile = {
    account = W.ace.account,
    character = function(var, data)
        local key = NemKey()
        if key == nil then error("character name unreadable") end
        local sv = rawget(_G, var)
        if type(sv) ~= "table" then
            sv = {}
            _G[var] = sv
        end
        if type(sv.profileKeys) ~= "table" then sv.profileKeys = {} end
        sv.profileKeys[key] = data.profileName
    end,
    -- "This character only" checks the character's profile pointer, not the shared profile:
    -- the account profile can legitimately have changed since install (matches retail W.ace).
    expect = function(var, data, _selectedAddons, options)
        local key = NemKey()
        if key == nil then
            MarkUnknown(var, "name unreadable")
            return { unknown = true }, {}
        end
        local expected = {
            profileKeys = { [key] = data.profileName },
        }
        if not (type(options) == "table" and options.characterOnly) then
            expected.profiles = { [data.profileName] = data.profile }
        end
        local actual = _G[var]
        local live = type(data.live) == "table" and data.live or nil
        local holder = live and type(live.global) == "string" and rawget(_G, live.global) or nil
        local obj = type(holder) == "table" and type(live.field) == "string" and holder[live.field] or nil
        if type(obj) ~= "table" or type(obj.ActiveName) ~= "function" then
            MarkUnknown(var, "no live profile object")
            return expected, actual
        end
        local okProfile, liveProfile = pcall(obj.ActiveName, obj)
        local e, a = WithLive(var, expected, actual, key, data.profileName, rawget(obj, "charKey"), okProfile, liveProfile)
        if e == nil then return expected, actual end
        return e, a
    end,
}

-- 4. Refuse to install while a name is unreadable, or when the session's placeholder cache was
-- built before it was readable.
local retailCanRun = ns.CanRun
ns.CanRun = function()
    local ok, why = retailCanRun()
    if not ok then return ok, why end
    local which = (AceKey() == nil and "AceDB key") or (NemKey() == nil and "Nem alert key") or nil
    if which then
        Log("CanRun refused: %s unreadable (regional=%s unmod=%s unit=%s realm=%s)",
            which, tostring(RegionalNames()),
            DescribeCall(_G.UnitNameUnmodified, true, "player"),
            DescribeCall(UnitName, true, "player"),
            DescribeCall(GetRealmName, false))
        return false, Text(S1)
    end
    if ns.Materialize("{{CHAR_ACE}}") == "{{CHAR_ACE}}" or ns.Materialize("{{CHAR_DASH}}") == "{{CHAR_DASH}}" then
        Log("CanRun refused: name placeholders were cached before the name was readable")
        return false, Text(S2)
    end
    return true
end

-- 5. The Forever addon catalog.
if type(meta.catalog) == "table" and #meta.catalog > 0 and type(ns.NemUISetupUI) == "table" then
    ns.NemUISetupUI.ALL_ADDONS = meta.catalog
    -- Retail profile tiers do not apply to the Forever pack: every Forever profile stays core.
    ns.NemUISetupUI.PROFILE_TIERS = {}
end

-- 6. Edit Mode: keep the first layout string this client parses with the expected system count.
-- A layout none of whose strings parse is dropped, because one unreadable string aborts the whole
-- install, and the swap target is turned off so later swaps do not fail on the missing layout.
local function Accept(convert, c)
    if type(c) ~= "table" or type(c.s) ~= "string" then return false end
    local ok, info = pcall(convert, c.s)
    if not ok or type(info) ~= "table" or type(info.systems) ~= "table" then return false end
    local count = #info.systems
    if count == 0 then return false, count end
    if c.n ~= nil and count ~= c.n then return false, count end
    return true, count
end

local function ResolveEditMode()
    local candidates = meta.editModeCandidates
    if type(candidates) ~= "table" then return end
    if type(meta.editMode) ~= "table" then meta.editMode = {} end
    H.editModeNotices = {}
    local api = _G.C_EditMode
    local convert = type(api) == "table" and api.ConvertStringToLayoutInfo or nil
    local names = {}
    for name in pairs(candidates) do
        if type(name) == "string" then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local list = candidates[name]
        local chosen
        for i, c in ipairs(type(list) == "table" and list or {}) do
            local ok, count = Accept(convert, c)
            Log("edit mode %s candidate %d %s: systems=%s expected=%s", name, i, ok and "accepted" or "rejected",
                tostring(count), tostring(type(c) == "table" and c.n or nil))
            if ok then
                chosen = i
                meta.editMode[name] = c.s
                break
            end
        end
        if chosen then
            H.editMode[name] = chosen
        else
            meta.editMode[name] = nil
            H.editMode[name] = false
            H.editModeSkipped = true
            local notice = string.format(Text(EDIT_MODE_NOTICE), name, name)
            Log("edit mode %s: no candidate parsed; layout skipped, swap target off", name)
            H.editModeNotices[#H.editModeNotices + 1] = notice
            if ns.AddEditModeNotice then
                ns.AddEditModeNotice(notice)
            end
        end
    end
end

if type(meta.editModeCandidates) == "table" then
    local loginFrame = CreateFrame("Frame")
    loginFrame:RegisterEvent("PLAYER_LOGIN")
    loginFrame:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        ResolveEditMode()
    end)
end

local function SkipEditMode(options)
    if not H.editModeSkipped then return options end
    local copy = {}
    if type(options) == "table" then
        for k, v in pairs(options) do copy[k] = v end
    end
    copy.editMode = false
    return copy
end

local retailSwapAccount = W.nemuiswap.account
local retailSwapCharacter = W.nemuiswap.character
local retailSwapExpect = W.nemuiswap.expect
W.nemuiswap.account = function(var, data, entry, selectedAddons, options)
    return retailSwapAccount(var, data, entry, selectedAddons, SkipEditMode(options))
end
W.nemuiswap.character = function(var, data, entry, selectedAddons, options)
    return retailSwapCharacter(var, data, entry, selectedAddons, SkipEditMode(options))
end
W.nemuiswap.expect = function(var, data, selectedAddons, options)
    return retailSwapExpect(var, data, selectedAddons, SkipEditMode(options))
end

-- 7. The retail verify line says "verified" for addons it could only check against saved data.
local retailVerify = ns.Verify
ns.Verify = function(suppressToast)
    for var in pairs(H.unknown) do H.unknown[var] = nil end
    local state, failedCount, unknownCount, summary = retailVerify(true)
    local names = {}
    for var in pairs(H.unknown) do names[#names + 1] = var end
    if #names > 0 then
        table.sort(names)
        local notice = string.format(Text(UNKNOWN_NOTICE), #names, table.concat(names, ", "))
        ns.Print("%s", notice)
        unknownCount = (unknownCount or 0) + #names
        if state == "ok" then
            state = "partial"
            summary = notice
        elseif state == "partial" then
            summary = (summary and (summary .. " " .. notice)) or notice
        end
    end
    if not suppressToast and ns.ShowVerifyToast then
        ns.ShowVerifyToast(state, summary)
    end
    return state, failedCount, unknownCount, summary
end

-- 8. Test handle.
H.Writers = ns.Writers
H.SetupUI = ns.NemUISetupUI
ns.Forever = H
if ns.NUS then ns.NUS.Forever = H end
