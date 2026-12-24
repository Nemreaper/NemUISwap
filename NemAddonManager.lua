--[[
    Nem: UI Swap — NemAddonManager.lua
    Standalone Native Addon Manager and Profile Engine for NemUISwap (Retail WoW 12.1+).

    Replaces SimpleAddonManager (SAM) with a lightweight, account-wide Addon Manager.
    Handles profile CRUD, categories, C_AddOns staging, dependency closure, anti-bricking
    locks, one-time SAM migration, and disaster-recovery rollback.

    Scope note: every enable/disable writes with character = nil, so a profile applies to
    ALL characters on the account. That is deliberate — David's PvE/PvP sets are meant to
    be identical everywhere. Reads therefore use state > 0 ("enabled somewhere") rather
    than state == 2 ("enabled on every character"), because the account is not uniform
    until the first swap normalizes it.
]]

local ADDON_NAME, ns = ...
local Codec = ns and ns.SetCodec

local C_AddOns = _G.C_AddOns or {}
local string_format = string.format
local string_gsub = string.gsub
local string_find = string.find
local pairs = pairs
local ipairs = ipairs
local type = type
local tostring = tostring
local tinsert = table.insert
local tsort = table.sort
local pcall = pcall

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

local NemAddonManager = {}
ns.NemAddonManager = NemAddonManager
_G.NemAddonManager = NemAddonManager

-- Schema version for NemUISwapSV.addonProfiles / addonCategories. Bump only alongside a
-- migration step in ApplySchemaMigrations.
local ADDON_MANAGER_SCHEMA = 1

-- Addons no profile may ever disable. Disabling NemUISwap would strand the user with no
-- way back; Blizzard_* are client modules and are not ours to touch.
local HARD_LOCKED_ADDONS = {
    [ADDON_NAME] = true,
}

-- Runtime-mandatory companion dependencies that are declared as OptionalDeps in their parent's
-- TOC (e.g. Baganator errors fatally on login if Syndicator is disabled, even though Baganator.toc
-- lists Syndicator under OptionalDeps so it can render its error popup).
local COMPANION_REQUIRED_DEPS = {
    Baganator = { "Syndicator" },
}
NemAddonManager.COMPANION_REQUIRED_DEPS = COMPANION_REQUIRED_DEPS

-- SAM never categorized the EnhanceQoL sub-modules, so 15 of them land uncategorized on
-- import. David's standing rule is that they all belong in "User Interface".
local EQOL_PREFIX = "EnhanceQoL"
local EQOL_CATEGORY = "User Interface"

-- Enable states captured at login, so the "Changing this session" category can show what
-- the user has staged but not yet committed with a reload.
local initialEnableState = {}

-------------------------------------------------------------------------------
-- 1. C_AddOns API Wrapper (account-wide, out-of-combat)
-------------------------------------------------------------------------------

function NemAddonManager:GetNumAddOns()
    if C_AddOns.GetNumAddOns then
        return C_AddOns.GetNumAddOns()
    end
    return 0
end

function NemAddonManager:GetAddOnName(index)
    if C_AddOns.GetAddOnInfo then
        local name = C_AddOns.GetAddOnInfo(index)
        return name
    end
    return nil
end

--- Retrieves full metadata for an addon. Returns a clean, structured table, or nil.
function NemAddonManager:GetAddOnInfo(nameOrIndex)
    if not (C_AddOns.GetAddOnInfo and nameOrIndex) then return nil end
    -- In WoW 12.1 GetAddOnInfo returns: name, title, notes, loadable, reason, security
    local ok, name, title, notes, loadable, reason, security = pcall(C_AddOns.GetAddOnInfo, nameOrIndex)
    if not ok or not name then return nil end

    local cleanTitle = title or name
    -- Strip colour codes so search matches on the visible text
    local plainTitle = string_gsub(cleanTitle, "|c%x%x%x%x%x%x%x%x", "")
    plainTitle = string_gsub(plainTitle, "|r", "")

    return {
        name = name,
        title = cleanTitle,
        plainTitle = plainTitle,
        notes = notes or "",
        loadable = loadable,
        reason = reason,
        security = security,
        isLoD = C_AddOns.IsAddOnLoadOnDemand and C_AddOns.IsAddOnLoadOnDemand(name) or false,
        isLoaded = C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) or false,
        isMissing = (reason == "MISSING"),
    }
end

local installedAddonCache = {}

function NemAddonManager:ClearInstalledCache()
    wipe(installedAddonCache)
end

--- True when the addon exists on disk. A profile can name an addon the user has since
--- uninstalled; GetAddOnInfo still answers for it, but reason is "MISSING".
function NemAddonManager:IsAddonInstalled(nameOrIndex)
    if not (C_AddOns.GetAddOnInfo and nameOrIndex) then return false end
    local cached = installedAddonCache[nameOrIndex]
    if cached ~= nil then return cached end
    local ok, name, _, _, _, reason = pcall(C_AddOns.GetAddOnInfo, nameOrIndex)
    local installed = (ok and name ~= nil and reason ~= "MISSING") and true or false
    installedAddonCache[nameOrIndex] = installed
    return installed
end

--- Raw enable state. 0 = off everywhere, 1 = on for some characters, 2 = on for all.
function NemAddonManager:GetAddOnEnableState(name, character)
    if not (C_AddOns.GetAddOnEnableState and name) then return 0 end
    local ok, state = pcall(C_AddOns.GetAddOnEnableState, name, character)
    if not ok then return 0 end
    return state or 0
end

--- True when the addon is enabled for at least one character. Deliberately > 0 and not
--- == 2: before the first account-wide swap the account is still per-character, and
--- == 2 would report a widely-enabled addon as disabled.
function NemAddonManager:IsAddOnEnabled(name)
    return self:GetAddOnEnableState(name) > 0
end

--- Enables an addon for every character (or a specific character when supplied).
function NemAddonManager:EnableAddOn(name, character)
    if C_AddOns.EnableAddOn and name then
        C_AddOns.EnableAddOn(name, character)
    end
end

--- Disables an addon for every character (or a specific character when supplied). Locked addons are silently skipped.
function NemAddonManager:DisableAddOn(name, character)
    if not name or self:IsAddonLocked(name) then return end
    if C_AddOns.DisableAddOn then
        C_AddOns.DisableAddOn(name, character)
    end
end

local function PackVarargs(ok, ...)
    if not ok then return {} end
    local out = {}
    local n = select("#", ...)
    for i = 1, n do
        local dep = select(i, ...)
        if dep ~= nil then out[#out + 1] = dep end
    end
    return out
end

--- Retrieves required dependencies as a list of addon names.
function NemAddonManager:GetAddOnDependencies(name)
    if not (C_AddOns.GetAddOnDependencies and name) then return {} end
    return PackVarargs(pcall(C_AddOns.GetAddOnDependencies, name))
end

--- Retrieves optional dependencies as a list of addon names.
function NemAddonManager:GetAddOnOptionalDependencies(name)
    if not (C_AddOns.GetAddOnOptionalDependencies and name) then return {} end
    return PackVarargs(pcall(C_AddOns.GetAddOnOptionalDependencies, name))
end

function NemAddonManager:GetAddOnMetadata(name, field)
    if not (C_AddOns.GetAddOnMetadata and name and field) then return nil end
    local ok, value = pcall(C_AddOns.GetAddOnMetadata, name, field)
    if not ok then return nil end
    return value
end

--- Commits staged enable/disable changes to disk. Must run before the ReloadUI.
function NemAddonManager:SaveAddOns()
    if C_AddOns.SaveAddOns then
        C_AddOns.SaveAddOns()
        DiagLog("addon_mgr", "C_AddOns.SaveAddOns() executed")
    end
end

--- In-session undo: discards uncommitted staged changes.
function NemAddonManager:ResetAddOns()
    if C_AddOns.ResetAddOns then
        C_AddOns.ResetAddOns()
        DiagLog("addon_mgr", "C_AddOns.ResetAddOns() rollback executed")
    end
end

--- True when the addon's staged state differs from what it was at login.
function NemAddonManager:DidAddonStateChange(name)
    if not name then return false end
    local before = initialEnableState[name]
    if before == nil then return false end
    return before ~= self:IsAddOnEnabled(name)
end

--- True when "Load out of date AddOns" is enabled (i.e. Blizzard's version check is disabled).
function NemAddonManager:IsOutOfDateLoadingEnabled()
    if C_AddOns and C_AddOns.IsAddonVersionCheckEnabled then
        local ok, checkEnabled = pcall(C_AddOns.IsAddonVersionCheckEnabled)
        if ok then
            return not checkEnabled
        end
    end
    return false
end

--- Toggles "Load out of date AddOns" via C_AddOns.SetAddonVersionCheck(not enabled).
--- Returns (ok, changed) so the UI can detect if the client restricted the call in-game.
function NemAddonManager:SetOutOfDateLoadingEnabled(enabled)
    local wantOutOfDate = (enabled == true)
    if not (C_AddOns and C_AddOns.SetAddonVersionCheck) then
        return false, false
    end
    local before = self:IsOutOfDateLoadingEnabled()
    local ok = pcall(C_AddOns.SetAddonVersionCheck, not wantOutOfDate)
    if not ok then
        DiagLog("addon_mgr", "SetAddonVersionCheck(%s) failed or restricted", tostring(not wantOutOfDate))
        return false, false
    end
    if C_AddOns.SaveAddOns then
        pcall(C_AddOns.SaveAddOns)
    end
    local after = self:IsOutOfDateLoadingEnabled()
    local changed = (after ~= before)
    DiagLog("addon_mgr", "SetOutOfDateLoadingEnabled(%s) -> ok=true changed=%s after=%s",
        tostring(wantOutOfDate), tostring(changed), tostring(after))
    return true, changed
end

-------------------------------------------------------------------------------
-- 2. Hard Locks & Custom User Locks
-------------------------------------------------------------------------------

function NemAddonManager:IsAddonHardLocked(name)
    if not name then return false end
    if HARD_LOCKED_ADDONS[name] then return true end
    if string_find(name, "^Blizzard_") then return true end
    return false
end

function NemAddonManager:IsAddonLocked(name)
    if not name then return false end
    if self:IsAddonHardLocked(name) then return true end
    local sv = _G.NemUISwapSV
    return (sv and sv.addonLocks and sv.addonLocks[name]) and true or false
end

function NemAddonManager:SetAddonLocked(name, locked)
    if not name or self:IsAddonHardLocked(name) then return end
    local sv = _G.NemUISwapSV
    if not sv then return end
    sv.addonLocks = sv.addonLocks or {}
    sv.addonLocks[name] = locked and true or nil
    DiagLog("addon_mgr", "%s addon: %s", locked and "Locked" or "Unlocked", name)
end

--- Total visible installed addons that are locked (user locks + hard-locked self/Blizzard).
--- Matches the exact row count shown on the Locked filter tab (R3-3).
function NemAddonManager:GetLockedCount()
    return self:GetCategoryCount("*locked")
end

-------------------------------------------------------------------------------
-- 3. SavedVariables
-------------------------------------------------------------------------------

local function EnsureSV()
    _G.NemUISwapSV = _G.NemUISwapSV or {}
    local sv = _G.NemUISwapSV
    sv.addonManagerVersion = sv.addonManagerVersion or ADDON_MANAGER_SCHEMA
    sv.addonProfiles = sv.addonProfiles or {}
    sv.addonLocks = sv.addonLocks or {}
    sv.addonCategories = sv.addonCategories or {}
    sv.managerOptions = sv.managerOptions or {}
    local opts = sv.managerOptions
    if opts.showTocCategory == nil then opts.showTocCategory = false end
    if opts.showTocXCategory == nil then opts.showTocXCategory = false end
    if opts.sidebarVisible == nil then opts.sidebarVisible = true end
    -- Blizzard's own modules are hard-locked and always on, so listing all ~200 of them
    -- buries the user's addons. SimpleAddonManager hides them by default too.
    if opts.showSecureAddons == nil then opts.showSecureAddons = false end
    -- On by default: replacing an external addon manager is the point of this window, so
    -- the Escape menu's AddOns button should reach it. Turn it off to hand the button
    -- back to Blizzard's list, or to SimpleAddonManager if that is also claiming it.
    if opts.hookGameMenu == nil then opts.hookGameMenu = true end
    opts.selected = opts.selected or {}
    sv.lastGood = sv.lastGood or {}
    return sv
end

NemAddonManager.EnsureSV = EnsureSV

--- Whether the addon belongs in the manager's lists and counts. Blizzard modules are
--- filtered out unless the user asks for them.
function NemAddonManager:IsAddonVisible(name)
    if not name then return false end
    if EnsureSV().managerOptions.showSecureAddons then return true end
    return not string_find(name, "^Blizzard_")
end

function NemAddonManager:CountTable(t)
    if type(t) ~= "table" then return 0 end
    local c = 0
    for _ in pairs(t) do c = c + 1 end
    return c
end

-------------------------------------------------------------------------------
-- 4. Profile Management (account-wide CRUD)
-------------------------------------------------------------------------------

function NemAddonManager:GetProfileList()
    local sv = EnsureSV()
    local list = {}
    for name in pairs(sv.addonProfiles) do
        tinsert(list, name)
    end
    tsort(list)
    return list
end

function NemAddonManager:GetProfile(name)
    local sv = EnsureSV()
    return sv.addonProfiles[name]
end

function NemAddonManager:CreateProfile(name, addonsTable)
    if type(name) ~= "string" or name == "" then return false, "invalid name" end
    local sv = EnsureSV()
    if sv.addonProfiles[name] then return false, "profile already exists" end

    local set = {}
    if type(addonsTable) == "table" then
        for k, v in pairs(addonsTable) do
            if v then set[k] = true end
        end
    end

    sv.addonProfiles[name] = { addons = set, created = time() }
    DiagLog("addon_mgr", "Created profile: %s", name)
    return true
end

local function DeepCopyTable(src)
    if type(src) ~= "table" then return src end
    local dst = {}
    for k, v in pairs(src) do
        dst[k] = DeepCopyTable(v)
    end
    return dst
end

-- G5: Keep NemUISwapSV.profiles[*].targets (and healerOverride) in sync when an addon set is renamed or deleted.
local function SyncAddonSetReferences(sv, oldName, newName)
    if type(sv) ~= "table" or type(oldName) ~= "string" or oldName == "" then return 0 end
    local replacement = (type(newName) == "string") and newName or ""
    local updated = 0

    local function syncTargetList(targets)
        if type(targets) ~= "table" then return end
        for _, t in ipairs(targets) do
            if type(t) == "table" and (t.type == "addonSet" or t.type == "sam") then
                if t.pve == oldName then
                    t.pve = replacement
                    updated = updated + 1
                end
                if t.pvp == oldName then
                    t.pvp = replacement
                    updated = updated + 1
                end
                if type(t.healerOverride) == "table" then
                    if t.healerOverride.pve == oldName then
                        t.healerOverride.pve = replacement
                        updated = updated + 1
                    end
                    if t.healerOverride.pvp == oldName then
                        t.healerOverride.pvp = replacement
                        updated = updated + 1
                    end
                end
            end
        end
    end

    if type(sv.profiles) == "table" then
        for _, prof in pairs(sv.profiles) do
            if type(prof) == "table" then
                syncTargetList(prof.targets)
            end
        end
    end
    if type(sv.chars) == "table" then
        for _, ch in pairs(sv.chars) do
            if type(ch) == "table" then
                syncTargetList(ch.targets)
            end
        end
    end
    if updated > 0 and _G.NemUISwap and type(_G.NemUISwap.RefreshOptions) == "function" then
        pcall(_G.NemUISwap.RefreshOptions, _G.NemUISwap)
    end
    return updated
end

function NemAddonManager:SnapshotProfiles()
    local sv = EnsureSV()
    return DeepCopyTable(sv.addonProfiles)
end

function NemAddonManager:RestoreProfilesSnapshot(snapshot)
    if type(snapshot) ~= "table" then return false end
    local sv = EnsureSV()
    sv.addonProfiles = DeepCopyTable(snapshot)
    DiagLog("addon_mgr", "Restored addonProfiles session snapshot")
    return true
end

function NemAddonManager:DeleteProfile(name)
    local sv = EnsureSV()
    if not sv.addonProfiles[name] then return false, "profile not found" end
    sv.addonProfiles[name] = nil
    local synced = SyncAddonSetReferences(sv, name, nil)
    DiagLog("addon_mgr", "Deleted profile: %s (cleared %d target refs)", name, synced)
    return true
end

function NemAddonManager:RenameProfile(oldName, newName)
    if type(newName) ~= "string" or newName == "" then return false, "invalid new name" end
    local sv = EnsureSV()
    if not sv.addonProfiles[oldName] then return false, "old profile not found" end
    if sv.addonProfiles[newName] then return false, "new profile name already exists" end

    sv.addonProfiles[newName] = sv.addonProfiles[oldName]
    sv.addonProfiles[oldName] = nil
    local synced = SyncAddonSetReferences(sv, oldName, newName)
    DiagLog("addon_mgr", "Renamed profile '%s' -> '%s' (synced %d target refs)", oldName, newName, synced)
    return true
end

function NemAddonManager:DuplicateProfile(srcName, newName)
    local src = self:GetProfile(srcName)
    if not src then return false, "source profile not found" end
    return self:CreateProfile(newName, src.addons)
end

--- Snapshots every currently enabled addon into the given profile.
function NemAddonManager:SnapshotCurrentAddons(profileName)
    if type(profileName) ~= "string" or profileName == "" then return false, "invalid name" end
    local sv = EnsureSV()
    local set = {}
    -- Hard-locked addons are added back by ResolveEffectiveAddons on every apply, so
    -- storing all ~200 Blizzard modules in every profile would be noise.
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name and self:IsAddOnEnabled(name) and not self:IsAddonHardLocked(name) then
            set[name] = true
        end
    end

    sv.addonProfiles[profileName] = sv.addonProfiles[profileName] or { created = time() }
    sv.addonProfiles[profileName].addons = set
    sv.addonProfiles[profileName].updated = time()
    DiagLog("addon_mgr", "Snapshotted current addons to profile '%s' (%d addons)",
        profileName, self:CountTable(set))
    return true
end

--- Returns a SAM-compatible export string for one set, or nil plus a reason.
function NemAddonManager:ExportProfileString(profileName)
    if not Codec then return nil, "codec missing" end
    local profile = self:GetProfile(profileName)
    if not profile then return nil, "no such set" end
    return Codec.Encode(profileName, profile.addons or {})
end

--- Reads an export string and reports what it holds. Returns the decoded sets, plus a
--- sorted list of set names that already exist so the caller can confirm before anything
--- is overwritten. Nothing is written here.
function NemAddonManager:ReadProfileString(text)
    if not Codec then return nil, "codec missing" end
    local sets, err = Codec.Decode(text)
    if not sets then return nil, err end

    local collisions = {}
    for name in pairs(sets) do
        if self:GetProfile(name) then collisions[#collisions + 1] = name end
    end
    tsort(collisions)
    return sets, nil, collisions
end

--- Commits a table returned by ReadProfileString. Overwrites only the names given in
--- `overwrite`; any other collision is skipped. Rows carry the same provenance fields the
--- one-time SAM migration writes, but tagged "string" rather than "SAM" -- a pasted string
--- may have come from either addon and there is no way to tell which. Returns added, skipped.
function NemAddonManager:ApplyProfileString(sets, overwrite)
    local sv = EnsureSV()
    overwrite = overwrite or {}
    local added, skipped = 0, 0
    for name, addons in pairs(sets) do
        if sv.addonProfiles[name] and not overwrite[name] then
            skipped = skipped + 1
        else
            sv.addonProfiles[name] = { addons = addons, importedFrom = "string", created = time() }
            added = added + 1
        end
    end
    DiagLog("addon_mgr", "Imported %d sets, skipped %d", added, skipped)
    return added, skipped
end

--- Adds or removes a single addon from a stored set.
--- The list checkbox edits the set the user is looking at, not just the live game state.
--- Editing only the live state meant "Apply Set Now" silently discarded the change on the
--- next reload, which read as the manager ignoring the click. (David, 2026-08-19.)
function NemAddonManager:SetAddonInProfile(profileName, addonName, inProfile)
    if type(profileName) ~= "string" or profileName == "" then return false, "invalid name" end
    if type(addonName) ~= "string" or addonName == "" then return false, "invalid addon" end
    local profile = self:GetProfile(profileName)
    if not profile then return false, "profile not found" end

    -- Hard-locked addons are re-added by ResolveEffectiveAddons on every apply, so storing
    -- them would only bloat the set.
    if self:IsAddonHardLocked(addonName) then return false, "addon is locked by the client" end

    profile.addons = profile.addons or {}
    profile.addons[addonName] = inProfile and true or nil
    profile.updated = time()
    DiagLog("addon_mgr", "Set '%s': %s %s", profileName, addonName,
        inProfile and "added" or "removed")
    return true
end

-------------------------------------------------------------------------------
-- 5. Categories
--
-- Three sources merge into one list, the way SimpleAddonManager does it:
--   user  — hand-built, stored in SavedVariables, editable
--   fixed — computed live from a predicate, never stored
--   toc   — derived from .toc metadata, off by default (only ~a third of installed
--           addons declare a category, which is why hand-built ones exist at all)
-------------------------------------------------------------------------------

--- Fixed categories. `order` drives sorting; `addons(name)` is the membership predicate.
local FIXED_CATEGORIES = {
    ["*enabled"] = {
        order = 1, key = "*enabled", type = "fixed", label = "Enabled Addons",
        addons = function(_, name) return NemAddonManager:IsAddOnEnabled(name) end,
    },
    ["*disabled"] = {
        order = 2, key = "*disabled", type = "fixed", label = "Disabled Addons",
        addons = function(_, name) return not NemAddonManager:IsAddOnEnabled(name) end,
    },
    ["*active"] = {
        order = 3, key = "*active", type = "fixed", label = "Active Addons",
        addons = function(_, name)
            local info = NemAddonManager:GetAddOnInfo(name)
            return info ~= nil and (info.loadable or info.reason == "DEMAND_LOADED")
        end,
    },
    ["*uncategorized"] = {
        order = 4, key = "*uncategorized", type = "fixed", label = "Uncategorized Addons",
        -- Rebuilt on demand: membership depends on every other category's contents.
        prepare = function(self)
            local cache = {}
            local sv = EnsureSV()
            for _, cat in pairs(sv.addonCategories) do
                for addon in pairs(cat.addons or {}) do cache[addon] = true end
            end
            for _, cat in pairs(NemAddonManager:GetTocCategories()) do
                for addon in pairs(cat.addons or {}) do cache[addon] = true end
            end
            self.cache = cache
        end,
        addons = function(self, name) return not (self.cache and self.cache[name]) end,
    },
    ["*locked"] = {
        order = 5, key = "*locked", type = "fixed", label = "Locked Addons",
        addons = function(_, name) return NemAddonManager:IsAddonLocked(name) end,
    },
    ["*changing"] = {
        order = 6, key = "*changing", type = "fixed", label = "Changing this session",
        addons = function(_, name) return NemAddonManager:DidAddonStateChange(name) end,
    },
}

function NemAddonManager:GetFixedCategories()
    return FIXED_CATEGORIES
end

function NemAddonManager:GetUserCategories()
    local sv = EnsureSV()
    return sv.addonCategories
end

local tocCategoryCache = nil

--- Invalidates the derived .toc category table. Call after toggling either toc option.
function NemAddonManager:ClearTocCategoryCache()
    tocCategoryCache = nil
end

--- Builds categories out of .toc metadata. Returns an empty table when both toc options
--- are off, which is the default.
function NemAddonManager:GetTocCategories()
    if tocCategoryCache then return tocCategoryCache end

    local sv = EnsureSV()
    local opts = sv.managerOptions
    local out = {}

    if opts.showTocXCategory or opts.showTocCategory then
        local localeField = "Category-" .. (GetLocale and GetLocale() or "enUS")
        for i = 1, self:GetNumAddOns() do
            local name = self:GetAddOnName(i)
            if name then
                local values = {}
                if opts.showTocXCategory then
                    values[#values + 1] = self:GetAddOnMetadata(name, "X-Category")
                end
                if opts.showTocCategory then
                    values[#values + 1] = self:GetAddOnMetadata(name, localeField)
                        or self:GetAddOnMetadata(name, "Category-enUS")
                end
                for _, value in ipairs(values) do
                    if value and value ~= "" then
                        out[value] = out[value] or { key = value, type = "toc", label = value, addons = {} }
                        out[value].addons[name] = true
                    end
                end
            end
        end
    end

    tocCategoryCache = out
    return out
end

--- Looks a category up across all three sources. Returns the table and its type.
function NemAddonManager:GetCategoryTable(key)
    if not key then return nil end
    local sv = EnsureSV()
    if sv.addonCategories[key] then return sv.addonCategories[key], "user" end
    if FIXED_CATEGORIES[key] then return FIXED_CATEGORIES[key], "fixed" end
    local toc = self:GetTocCategories()
    if toc[key] then return toc[key], "toc" end
    return nil
end

--- True when the addon belongs to the category. Handles all three source types.
function NemAddonManager:IsAddonInCategory(addonName, key)
    local cat, kind = self:GetCategoryTable(key)
    if not cat then return false end
    if kind == "fixed" then
        if cat.prepare then cat:prepare() end
        return cat.addons(cat, addonName) and true or false
    end
    return (cat.addons and cat.addons[addonName]) and true or false
end

--- How many addons a category holds. Fixed categories are computed, so they are counted by
--- walking the client's installed addon list; user and toc categories store their members.
function NemAddonManager:GetCategoryCount(key)
    local cat, kind = self:GetCategoryTable(key)
    if not cat then return 0 end
    if kind == "fixed" then
        if cat.prepare then cat:prepare() end
        local n = 0
        for i = 1, self:GetNumAddOns() do
            local name = self:GetAddOnName(i)
            if name and self:IsAddonVisible(name) and cat.addons(cat, name) then n = n + 1 end
        end
        return n
    end
    return self:CountTable(cat.addons)
end

--- The ordered sidebar list: fixed first, then user categories, then toc categories.
function NemAddonManager:GetCategoryList()
    local sv = EnsureSV()
    local out = {}

    local fixed = {}
    for _, cat in pairs(FIXED_CATEGORIES) do tinsert(fixed, cat) end
    tsort(fixed, function(a, b) return a.order < b.order end)
    for _, cat in ipairs(fixed) do
        if cat.key ~= "*changing" or self:GetCategoryCount("*changing") > 0 then
            tinsert(out, { key = cat.key, label = cat.label, type = "fixed" })
        end
    end

    local user = {}
    for key in pairs(sv.addonCategories) do tinsert(user, key) end
    tsort(user)
    for _, key in ipairs(user) do
        -- User category names are the user's own words. Never run them through L[].
        tinsert(out, { key = key, label = sv.addonCategories[key].name or key, type = "user" })
    end

    local toc = {}
    for key in pairs(self:GetTocCategories()) do tinsert(toc, key) end
    tsort(toc)
    for _, key in ipairs(toc) do
        tinsert(out, { key = key, label = key, type = "toc" })
    end

    return out
end

--- Returns a predicate over addon names for the current multi-selection. Nothing
--- selected means everything passes.
function NemAddonManager:GetSelectionFilter()
    local sv = EnsureSV()
    local selected = sv.managerOptions.selected

    -- A saved selection can name a category the sidebar is not showing: one deleted on
    -- another character, "*missing" from an older version, or "*changing", which is listed
    -- only while something has actually changed this session and so disappears the moment
    -- the pending set empties. Resolving is not enough -- "*changing" still resolves after
    -- it leaves the list, and a selection you cannot see is a selection you cannot undo:
    -- the filter matches nothing and the window reads as broken. Test against what is on
    -- screen, and drop anything that is not.
    local onScreen = {}
    for _, cat in ipairs(self:GetCategoryList()) do onScreen[cat.key] = true end
    for key in pairs(selected) do
        if not onScreen[key] then selected[key] = nil end
    end

    if not next(selected) then
        return function() return true end
    end

    local direct, computed = {}, {}
    for key in pairs(selected) do
        local cat, kind = self:GetCategoryTable(key)
        if cat then
            if kind == "fixed" then
                if cat.prepare then cat:prepare() end
                tinsert(computed, cat)
            else
                for addon in pairs(cat.addons or {}) do direct[addon] = true end
            end
        end
    end

    return function(name)
        if direct[name] then return true end
        for _, cat in ipairs(computed) do
            if cat.addons(cat, name) then return true end
        end
        return false
    end
end

function NemAddonManager:IsCategorySelected(key)
    local sv = EnsureSV()
    return sv.managerOptions.selected[key] and true or false
end

function NemAddonManager:ToggleCategorySelected(key)
    local sv = EnsureSV()
    local sel = sv.managerOptions.selected
    sel[key] = (not sel[key]) or nil
end

function NemAddonManager:ClearCategorySelection()
    local sv = EnsureSV()
    wipe(sv.managerOptions.selected)
end

--- Rejects empty names, duplicates, and the "*" prefix reserved for fixed categories.
function NemAddonManager:ValidateCategoryName(name)
    if type(name) ~= "string" then return false, "invalid name" end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return false, "name cannot be empty" end
    if name:sub(1, 1) == "*" then return false, "name cannot start with *" end
    if self:GetCategoryTable(name) then return false, "a category with that name exists" end
    return true, name
end

function NemAddonManager:CreateCategory(name)
    local ok, cleanOrErr = self:ValidateCategoryName(name)
    if not ok then return false, cleanOrErr end
    local sv = EnsureSV()
    sv.addonCategories[cleanOrErr] = { name = cleanOrErr, addons = {} }
    DiagLog("addon_mgr", "Created category: %s", cleanOrErr)
    return true, cleanOrErr
end

function NemAddonManager:RenameCategory(oldName, newName)
    local sv = EnsureSV()
    if not sv.addonCategories[oldName] then return false, "category not found" end
    local ok, cleanOrErr = self:ValidateCategoryName(newName)
    if not ok then return false, cleanOrErr end

    local cat = sv.addonCategories[oldName]
    cat.name = cleanOrErr
    sv.addonCategories[cleanOrErr] = cat
    sv.addonCategories[oldName] = nil
    sv.managerOptions.selected[oldName] = nil
    DiagLog("addon_mgr", "Renamed category '%s' -> '%s'", oldName, cleanOrErr)
    return true, cleanOrErr
end

function NemAddonManager:DeleteCategory(name)
    local sv = EnsureSV()
    if not sv.addonCategories[name] then return false, "category not found" end
    sv.addonCategories[name] = nil
    sv.managerOptions.selected[name] = nil
    DiagLog("addon_mgr", "Deleted category: %s", name)
    return true
end

--- Adds or removes one addon from a user category.
function NemAddonManager:SetAddonCategory(addonName, categoryName, inCategory)
    local sv = EnsureSV()
    local cat = sv.addonCategories[categoryName]
    if not (cat and addonName) then return false end
    cat.addons = cat.addons or {}
    cat.addons[addonName] = inCategory and true or nil
    return true
end

--- Stages every addon in the category on or off. Locked addons are skipped by
--- DisableAddOn, so a lock still wins.
function NemAddonManager:SetCategoryEnabled(key, enabled, profileName)
    local cat, kind = self:GetCategoryTable(key)
    if not cat then return false, "category not found" end

    local count = 0
    local function apply(name)
        if not self:IsAddonInstalled(name) then return end
        if not enabled and self:IsAddonLocked(name) then return end
        if enabled then self:EnableAddOn(name) else self:DisableAddOn(name) end
        if profileName then self:SetAddonInProfile(profileName, name, enabled) end
        count = count + 1
    end

    if kind == "fixed" then
        if cat.prepare then cat:prepare() end
        for i = 1, self:GetNumAddOns() do
            local name = self:GetAddOnName(i)
            if name and self:IsAddonVisible(name) and cat.addons(cat, name) then apply(name) end
        end
    else
        for name in pairs(cat.addons or {}) do apply(name) end
    end

    DiagLog("addon_mgr", "Category '%s' %s (%d addons)", tostring(key),
        enabled and "enabled" or "disabled", count)
    return true, count
end

-------------------------------------------------------------------------------
-- 6. Dependency Resolution & Effective Set
-------------------------------------------------------------------------------

function NemAddonManager:GetCompanionRequiredDeps(addonName)
    local list = COMPANION_REQUIRED_DEPS[addonName]
    if type(list) ~= "table" then return {} end
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    return copy
end

--- Returns the transitive closure of required + companion dependencies for a single addon.
function NemAddonManager:GetTransitiveDependencies(addonName)
    local out, seen, queue = {}, { [addonName] = true }, { addonName }
    local head = 1
    while head <= #queue do
        local current = queue[head]
        head = head + 1
        for _, depName in ipairs(self:GetAddOnDependencies(current)) do
            if depName and depName ~= "" and not seen[depName] then
                seen[depName] = true
                tinsert(out, depName)
                tinsert(queue, depName)
            end
        end
        for _, compName in ipairs(self:GetCompanionRequiredDeps(current)) do
            if compName and compName ~= "" and not seen[compName] then
                seen[compName] = true
                tinsert(out, compName)
                tinsert(queue, compName)
            end
        end
    end
    return out
end

--- Resolves the full closure of addons a profile needs: its own list, every lock, and
--- the required dependencies of both.
--- Returns effective, report — where report.missingRequired lists required dependencies
--- that are not installed and report.missingProfile lists profile entries that are gone.
function NemAddonManager:ResolveEffectiveAddons(profileName)
    local profile = self:GetProfile(profileName)
    if not profile then return nil, "profile not found" end

    local effective, seen, queue = {}, {}, {}
    local report = { missingRequired = {}, missingProfile = {}, missingOptional = {} }
    local seenMissingReq, seenMissingProf, seenMissingOpt = {}, {}, {}

    local function push(name, originIsProfile)
        if not name or name == "" then return end
        if not self:IsAddonInstalled(name) then
            if originIsProfile then
                if not seenMissingProf[name] then
                    seenMissingProf[name] = true
                    tinsert(report.missingProfile, name)
                end
            else
                if not seenMissingReq[name] then
                    seenMissingReq[name] = true
                    tinsert(report.missingRequired, name)
                end
            end
            return
        end
        tinsert(queue, name)
    end

    for addonName, enabled in pairs(profile.addons or {}) do
        if enabled then push(addonName, true) end
    end

    local sv = EnsureSV()
    for lockName in pairs(sv.addonLocks) do push(lockName, true) end
    for hardName in pairs(HARD_LOCKED_ADDONS) do push(hardName, true) end

    -- Breadth-first closure. `seen` also makes circular dependencies terminate.
    local head = 1
    while head <= #queue do
        local current = queue[head]
        head = head + 1
        if not seen[current] then
            seen[current] = true
            effective[current] = true

            for _, depName in ipairs(self:GetAddOnDependencies(current)) do
                if depName and depName ~= "" and not seen[depName] then
                    push(depName, false)
                end
            end
            for _, compName in ipairs(self:GetCompanionRequiredDeps(current)) do
                if compName and compName ~= "" and not seen[compName] then
                    push(compName, false)
                end
            end
            for _, optName in ipairs(self:GetAddOnOptionalDependencies(current)) do
                if optName and optName ~= "" and not self:IsAddonInstalled(optName) and not seenMissingOpt[optName] then
                    seenMissingOpt[optName] = true
                    tinsert(report.missingOptional, optName)
                end
            end
        end
    end

    return effective, report
end

--- Returns the name of a saved profile whose non-hard-locked addons match the live enabled
--- addon list, or nil when no saved profile matches.
function NemAddonManager:FindMatchingProfile()
    local sv = EnsureSV()
    local current = {}
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name and self:IsAddOnEnabled(name) and not self:IsAddonHardLocked(name) then
            current[name] = true
        end
    end
    for _, profName in ipairs(self:GetProfileList()) do
        local prof = sv.addonProfiles[profName]
        if prof and type(prof.addons) == "table" then
            local match = true
            for k, v in pairs(prof.addons) do
                if v and not self:IsAddonHardLocked(k) and self:IsAddonInstalled(k) and not current[k] then
                    match = false
                    break
                end
            end
            if match then
                for k in pairs(current) do
                    if not prof.addons[k] and not self:IsAddonLocked(k) then
                        match = false
                        break
                    end
                end
            end
            if match then return profName end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- 7. Staged Apply, Snapshot, and Rollback
-------------------------------------------------------------------------------

--- Records the live addon state into NemUISwapSV.lastGood before anything mutates it.
function NemAddonManager:SnapshotLastGood()
    local sv = EnsureSV()
    local current = {}
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name then current[name] = self:IsAddOnEnabled(name) end
    end
    sv.lastGood = { timestamp = time(), scope = "account", addons = current }
    DiagLog("addon_mgr", "Snapshotted lastGood state (%d addons recorded)", self:CountTable(current))
end

--- Restores addon enable state from the last-good snapshot. Addon state only — CVars,
--- Edit Mode, and crossover profiles are not part of this.
function NemAddonManager:RestoreLastGood()
    local sv = EnsureSV()
    if not (sv.lastGood and sv.lastGood.addons and next(sv.lastGood.addons)) then
        return false, "no last-good snapshot found"
    end
    DiagLog("addon_mgr", "Restoring lastGood snapshot from %s", tostring(sv.lastGood.timestamp))
    for name, enabled in pairs(sv.lastGood.addons) do
        if enabled then self:EnableAddOn(name) else self:DisableAddOn(name) end
    end
    self:SaveAddOns()
    return true
end

--- Re-enables everything that must never be off. Runs straight after DisableAllAddOns,
--- which does not know about our locks.
local function ReEnableHardLocks(self)
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name and self:IsAddonHardLocked(name) then
            self:EnableAddOn(name)
        end
    end
end

--- Stages a profile as a closed world: everything not in the effective set goes off.
--- Nothing is written to disk here; ApplyMode calls SaveAddOns once for the whole swap.
--- Pass force = true to proceed despite missing required dependencies.
function NemAddonManager:StageProfile(profileName, force)
    if InCombatLockdown and InCombatLockdown() then
        return false, "in combat lockdown"
    end

    local resolveOk, effective, report = pcall(self.ResolveEffectiveAddons, self, profileName)
    if not resolveOk or not effective then
        return false, tostring(effective or "failed to resolve profile")
    end

    if not force and #report.missingRequired > 0 then
        return false, string_format("%s: missing required dependencies: %s",
            tostring(profileName), table.concat(report.missingRequired, ", ")), report
    end

    -- Count the delta before mutating, so the chat summary still reads +N / -M even
    -- though the staging itself is a wholesale disable-then-enable.
    local willEnable, willDisable = 0, 0
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name then
            local on = self:IsAddOnEnabled(name)
            if effective[name] and not on then
                willEnable = willEnable + 1
            elseif not effective[name] and on and not self:IsAddonLocked(name) then
                willDisable = willDisable + 1
            end
        end
    end

    self:SnapshotLastGood()

    local stageOk, stageErr = pcall(function()
        -- SimpleAddonManager's proven order: clear everything, then build the set back
        -- up. Safer than an in-place diff, which can half-apply if it errors midway.
        if C_AddOns.DisableAllAddOns then
            C_AddOns.DisableAllAddOns(nil)
        else
            for i = 1, self:GetNumAddOns() do
                local name = self:GetAddOnName(i)
                if name and not self:IsAddonLocked(name) then self:DisableAddOn(name) end
            end
        end
        ReEnableHardLocks(self)

        for name in pairs(effective) do
            self:EnableAddOn(name)
        end

        local sv = EnsureSV()
        for name in pairs(sv.addonLocks) do
            if self:IsAddonInstalled(name) then self:EnableAddOn(name) end
        end
    end)

    if not stageOk then
        self:ResetAddOns()
        DiagLog("addon_mgr", "StageProfile failed, rolled back via ResetAddOns: %s", tostring(stageErr))
        return false, string_format("staging failed: %s", tostring(stageErr)), report
    end

    -- Validate before letting the caller commit: every addon we meant to enable must
    -- read back as enabled, or the staging did not take.
    for name in pairs(effective) do
        if not self:IsAddOnEnabled(name) then
            self:ResetAddOns()
            DiagLog("addon_mgr", "StageProfile validation failed on %s; rolled back", name)
            return false, string_format("validation failed: %s did not stage", name), report
        end
    end

    DiagLog("addon_mgr", "Staged profile '%s': +%d enabled, -%d disabled", profileName, willEnable, willDisable)
    return true, string_format("Addon Set '%s' staged (+%d / -%d)", profileName, willEnable, willDisable), report
end

-------------------------------------------------------------------------------
-- 8. One-Time SimpleAddonManager Migration
--
-- SAM's SavedVariables are read, never written. The addon stays installed until the
-- user retires it themselves.
-------------------------------------------------------------------------------

local function DeepCopy(src)
    if type(src) ~= "table" then return src end
    local copy = {}
    for k, v in pairs(src) do copy[k] = DeepCopy(v) end
    return copy
end

--- Flattens a SAM set and everything it includes into one flat addon table.
local function FlattenSamProfile(sets, name, seen, target)
    if not (sets and sets[name]) or seen[name] then return end
    seen[name] = true

    local profile = sets[name]
    if type(profile.addons) == "table" then
        for addonName, enabled in pairs(profile.addons) do
            if enabled then target[addonName] = true end
        end
    end
    if type(profile.subSets) == "table" then
        for subName, enabled in pairs(profile.subSets) do
            if enabled then FlattenSamProfile(sets, subName, seen, target) end
        end
    end
end

--- Files every uncategorized EnhanceQoL module under "User Interface". SAM never
--- categorized them, so they would otherwise all land in Uncategorized.
local function CategorizeEnhanceQoL(sv)
    local categorized = {}
    for _, cat in pairs(sv.addonCategories) do
        for addon in pairs(cat.addons or {}) do categorized[addon] = true end
    end

    local target = sv.addonCategories[EQOL_CATEGORY]
    if not target then
        target = { name = EQOL_CATEGORY, addons = {} }
        sv.addonCategories[EQOL_CATEGORY] = target
    end
    target.addons = target.addons or {}

    local moved = 0
    for i = 1, NemAddonManager:GetNumAddOns() do
        local name = NemAddonManager:GetAddOnName(i)
        if name and not categorized[name] and name:sub(1, #EQOL_PREFIX) == EQOL_PREFIX then
            target.addons[name] = true
            moved = moved + 1
        end
    end
    if moved > 0 then
        DiagLog("addon_mgr", "Filed %d uncategorized %s addons under '%s'", moved, EQOL_PREFIX, EQOL_CATEGORY)
    end
end

function NemAddonManager:CheckAndMigrateSAM()
    local sv = EnsureSV()
    if sv.samImport and sv.samImport.migrated then return end

    local SAM_DB = _G.SimpleAddonManagerDB
    if type(SAM_DB) ~= "table" then
        -- SAM's SavedVariables only exist once SAM itself has loaded. If it is installed
        -- but switched off, say so rather than silently importing nothing.
        if self:IsAddonInstalled("SimpleAddonManager") and not self:IsAddOnEnabled("SimpleAddonManager") then
            DiagLog("addon_mgr", "SimpleAddonManager is installed but disabled; migration deferred")
            return false, "sam_disabled"
        end
        return
    end

    DiagLog("addon_mgr", "SAM database detected. Beginning one-time migration...")

    local ok, err = pcall(function()
        local migratedProfiles, migratedCategories = 0, 0

        if type(SAM_DB.sets) == "table" then
            for setName in pairs(SAM_DB.sets) do
                if not sv.addonProfiles[setName] then
                    local flat = {}
                    FlattenSamProfile(SAM_DB.sets, setName, {}, flat)
                    sv.addonProfiles[setName] = {
                        addons = flat,
                        importedFrom = "SAM",
                        created = time(),
                    }
                    migratedProfiles = migratedProfiles + 1
                end
            end
        end

        -- Categories carry over verbatim, stale entries included. An entry for an addon
        -- the user has uninstalled costs nothing and restores the grouping if it ever
        -- comes back.
        if type(SAM_DB.categories) == "table" then
            for catName, cat in pairs(SAM_DB.categories) do
                if type(cat) == "table" and not sv.addonCategories[catName] then
                    sv.addonCategories[catName] = {
                        name = cat.name or catName,
                        addons = DeepCopy(cat.addons or {}),
                    }
                    migratedCategories = migratedCategories + 1
                end
            end
        end

        -- SAM stores locks as [name] = { enabled = true }; older builds used [name] = true.
        local samLocks = (type(SAM_DB.lock) == "table" and type(SAM_DB.lock.addons) == "table" and SAM_DB.lock.addons)
            or (type(SAM_DB.locks) == "table" and SAM_DB.locks)
        if samLocks then
            for lockName, state in pairs(samLocks) do
                -- Never import a lock on SAM itself; it would pin the addon we are
                -- retiring and quietly block its removal.
                if lockName ~= "SimpleAddonManager" and (state == true or (type(state) == "table" and state.enabled)) then
                    sv.addonLocks[lockName] = true
                end
            end
        end

        if type(SAM_DB.config) == "table" then
            local opts = sv.managerOptions
            opts.showTocCategory = SAM_DB.config.showTocCategory and true or false
            opts.showTocXCategory = SAM_DB.config.showTocXCategory and true or false
        end
        if SAM_DB.isCategoryFrameVisible ~= nil then
            sv.managerOptions.sidebarVisible = SAM_DB.isCategoryFrameVisible and true or false
        end

        CategorizeEnhanceQoL(sv)

        -- Back up only what a future restore would need. Copying the whole DB would drag
        -- ~45 KB of per-character state and client config into NemUISwapSV forever.
        sv.samImport = {
            migrated = true,
            migrationDate = date and date("%Y-%m-%d %H:%M:%S") or "migrated",
            samSetsVersion = SAM_DB.setsVersion,
            rawBackup = {
                sets = DeepCopy(SAM_DB.sets or {}),
                lock = DeepCopy(SAM_DB.lock or {}),
                categories = DeepCopy(SAM_DB.categories or {}),
                setsVersion = SAM_DB.setsVersion,
            },
        }

        DiagLog("addon_mgr", "SAM migration complete: %d profiles, %d categories",
            migratedProfiles, migratedCategories)
    end)

    if not ok then
        -- migrated stays false, so the next login retries instead of half-importing.
        DiagLog("addon_mgr", "SAM migration failed, will retry next login: %s", tostring(err))
        return false, tostring(err)
    end

    self:ClearTocCategoryCache()
    return true
end

-------------------------------------------------------------------------------
-- 9. Initialization
-------------------------------------------------------------------------------

function NemAddonManager:Init()
    local sv = EnsureSV()
    self:ClearInstalledCache()

    -- Record the login-time state so "Changing this session" has a baseline.
    wipe(initialEnableState)
    for i = 1, self:GetNumAddOns() do
        local name = self:GetAddOnName(i)
        if name then initialEnableState[name] = self:IsAddOnEnabled(name) end
    end

    -- Migration first: it may supply the profiles, so creating defaults beforehand would
    -- leave two identical throwaway sets sitting next to the real ones.
    self:CheckAndMigrateSAM()

    if not next(sv.addonProfiles) then
        self:SnapshotCurrentAddons("Default")
        DiagLog("addon_mgr", "No profiles found; snapshotted current addons as 'Default'")
    end
end
