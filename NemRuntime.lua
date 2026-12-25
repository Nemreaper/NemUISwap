-- NemRuntime.lua
-- Shared runtime foundation for NemUISwap: secrecy guards, safe calls, diagnostics
-- forwarding, character identity resolution, and Edit Mode readiness helpers.
-- Loaded immediately after NemDiagnostics.lua in both Retail and Forever TOCs.

local _, ns = ...

local type, pcall, select = type, pcall, select
local string_format = string.format

local PREFIX = "|cff26d1ffNem: UI Swap|r: "
ns.prefix = ns.prefix or PREFIX

-- ============================================================
-- Diagnostics & Printing
-- ============================================================
local diagLogger = nil

function ns.SetDiagLogger(logger)
    diagLogger = logger
    ns.Diag = logger
end

local function ResolveDiagLogger()
    if diagLogger then return diagLogger end
    local diag = _G.NemDiagnostics
    if diag and diag.GetLogger then
        return diag:GetLogger("nus")
    end
    return nil
end

function ns.DiagLog(cat, fmt, ...)
    local logger = ResolveDiagLogger()
    if logger then
        logger:Log(cat, fmt, ...)
    end
end

function ns.Log(cat, fmt, ...)
    ns.DiagLog(cat, fmt, ...)
end

function ns.InstallerLog(fmt, ...)
    ns.DiagLog("install", fmt, ...)
end

function ns.Print(fmt, ...)
    print("|cff26d1ffNem: UI Swap|r " .. string_format(fmt, ...))
end

-- ============================================================
-- Secrecy & Safe Calls
-- ============================================================
local function IsSecretValue(v)
    local check = _G.issecretvalue
    return check ~= nil and check(v) == true
end
ns.IsSecretValue = IsSecretValue

local function PlainOrEmpty(v)
    if type(v) ~= "string" or IsSecretValue(v) then return nil end
    return v
end
ns.PlainOrEmpty = PlainOrEmpty

local function PlainString(v)
    local s = PlainOrEmpty(v)
    if s == nil or s == "" then return nil end
    return s
end
ns.PlainString = PlainString

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end
ns.SafeCall = SafeCall

local function SafePlain(fn, ...)
    local a, b = SafeCall(fn, ...)
    return PlainString(a), PlainString(b)
end
ns.SafePlain = SafePlain

-- ============================================================
-- Client & Character Identity
-- ============================================================
function ns.IsForeverClient()
    if _G.WOW_PROJECT_ID ~= nil and _G.WOW_PROJECT_CAMELOT ~= nil
        and _G.WOW_PROJECT_ID == _G.WOW_PROJECT_CAMELOT then
        return true
    end
    local meta = ns.Data and ns.Data.meta
    return type(meta) == "table" and meta.channel == "forever"
end

local function IsRegionalUniqueNames()
    local fn = _G.RegionalUniqueNamesEnabled
    if type(fn) ~= "function" then return false end
    local ok, on = pcall(fn)
    if not ok or IsSecretValue(on) then return nil end
    return on and true or false
end
ns.IsRegionalUniqueNames = IsRegionalUniqueNames

local function ReadPlayerFirstName(plainFn)
    plainFn = plainFn or PlainString
    local name = nil
    if type(_G.UnitNameUnmodified) == "function" then
        name = plainFn((SafeCall(_G.UnitNameUnmodified, "player")))
    end
    if name == nil then
        name = plainFn((SafeCall(UnitName, "player")))
    end
    return name
end
ns.ReadPlayerFirstName = ReadPlayerFirstName

local function ReadRegionalTwoName(plainFn)
    plainFn = plainFn or PlainString
    local name, surname
    if type(_G.UnitNameUnmodified) == "function" then
        name, surname = SafeCall(_G.UnitNameUnmodified, "player")
        name, surname = plainFn(name), plainFn(surname)
    end
    if name == nil or surname == nil then
        local uName, uSurname = SafeCall(UnitName, "player")
        name, surname = plainFn(uName), plainFn(uSurname)
    end
    if name ~= nil and surname ~= nil then
        return name .. " " .. surname, name
    end
    return nil, name
end
ns.ReadRegionalTwoName = ReadRegionalTwoName

function ns.AceKey()
    local name = PlainString((SafeCall(UnitName, "player")))
    local realm = PlainString((SafeCall(GetRealmName)))
    if name == nil or realm == nil then return nil end
    return name .. " - " .. realm
end

function ns.NemKey()
    local name = PlainString((SafeCall(UnitName, "player")))
    local realm = PlainString((SafeCall(GetRealmName)))
    if name == nil or realm == nil then return nil end
    return name .. " - " .. realm
end

function ns.DashKey()
    local name, realm = SafeCall(UnitFullName, "player")
    name, realm = PlainString(name), PlainString(realm)
    if realm == nil then
        realm = PlainString((SafeCall(GetRealmName)))
    end
    return (name or "?") .. "-" .. (realm or "?")
end

function ns.CharKey()
    if ns.DashKey then return ns.DashKey() end
    local name, realm = SafeCall(UnitFullName, "player")
    name, realm = PlainString(name), PlainString(realm)
    if realm == nil then realm = PlainString((SafeCall(GetRealmName))) end
    return (name or "?") .. "-" .. (realm or "?")
end

-- Profile keys use "<First> <Surname>" when RegionalUniqueNamesEnabled() is true
-- (WoW Forever 1.60.1+, lockstep with all sister Nem addons and AceDB-3.0 minor 40),
-- and "<Name> - <Realm>" otherwise.
function ns.ProfileKey()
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
    local realm = PlainOrEmpty((SafeCall(GetRealmName)))
    return (name or "?") .. " - " .. (realm or "?")
end

function ns.FormatPlayerDisplayName()
    local name, surname = SafePlain(_G.UnitNameUnmodified or UnitName, "player")
    if not name then
        name, surname = SafePlain(UnitName, "player")
    end
    local realm = SafePlain(GetRealmName)
    if name and realm then
        return string_format("%s - %s", name, realm)
    elseif name and surname then
        return string_format("%s %s", name, surname)
    elseif name then
        return name
    end
    return "Player"
end

function ns.PlayerClass()
    return select(2, UnitClass("player"))
end

-- ============================================================
-- Edit Mode Helpers
-- ============================================================
-- Blizzard EditModeManager.lua:946-948,1437 & EditModePresetLayoutsManager.lua:5-21:
-- activeLayout is 1-based into [...presets, ...GetLayouts().layouts]. The preset count comes from
-- Enum.EditModePresetLayoutsMeta.NumValues: 2 (Modern, Classic) on Forever and Retail 12.1.5, 3 on
-- Retail 12.1.7+ (Gamepad added), so custom layouts start at NumValues + 1. Falls back to 2 when
-- the enum is absent. Read at call time so a client or test that defines the enum late still works.
function ns.EditModePresetCount()
    local meta = Enum and Enum.EditModePresetLayoutsMeta
    local n = meta and meta.NumValues
    if type(n) == "number" and n >= 1 then return n end
    return 2
end

local editModeLayoutsLoaded = false

function ns.SetEditModeLayoutsLoaded(loaded)
    editModeLayoutsLoaded = loaded and true or false
end

function ns.IsEditModeLayoutsLoaded()
    return editModeLayoutsLoaded
end

function ns.CheckEditModeLayoutsReady()
    if not (C_EditMode and C_EditMode.GetLayouts) then return false, true end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok then return false, true end
    local ready = type(info) == "table" and type(info.layouts) == "table"
        and (#info.layouts > 0 or editModeLayoutsLoaded)
    return ready, false
end

function ns.IsEditModeLayoutsReady()
    local ready = ns.CheckEditModeLayoutsReady()
    return ready
end

-- Unused local guard for luacheck symmetry if pairs is referenced later.
ns.Runtime = {
    IsSecretValue = IsSecretValue,
    PlainOrEmpty = PlainOrEmpty,
    PlainString = PlainString,
    SafeCall = SafeCall,
    SafePlain = SafePlain,
    IsForeverClient = ns.IsForeverClient,
    IsRegionalUniqueNames = IsRegionalUniqueNames,
    ReadPlayerFirstName = ReadPlayerFirstName,
    ReadRegionalTwoName = ReadRegionalTwoName,
    FormatPlayerDisplayName = ns.FormatPlayerDisplayName,
    EditModePresetCount = ns.EditModePresetCount,
    SetEditModeLayoutsLoaded = ns.SetEditModeLayoutsLoaded,
    IsEditModeLayoutsLoaded = ns.IsEditModeLayoutsLoaded,
    CheckEditModeLayoutsReady = ns.CheckEditModeLayoutsReady,
    IsEditModeLayoutsReady = ns.IsEditModeLayoutsReady,
}
