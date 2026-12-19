local _, ns = ...

-- One writer per data model. `account` writes data shared by every character, `character`
-- writes what points the current character at it, and `expect` returns the expected and actual
-- tables for the post-reload check. Data arrives already materialized.

local function Global(var, default)
    local t = _G[var]
    if type(t) ~= "table" then
        t = default or {}
        _G[var] = t
    end
    return t
end

local function Sub(t, key)
    if type(t[key]) ~= "table" then t[key] = {} end
    return t[key]
end

local W = {}
ns.Writers = W

-- Dotted paths ("global.allyTimers") into nested tables.
local function GetPath(t, path)
    for key in path:gmatch("[^.]+") do
        if type(t) ~= "table" then return nil end
        t = t[key]
    end
    return t
end

local function SetPath(t, path, value)
    local parent, last = t, nil
    for key in path:gmatch("[^.]+") do
        if last then parent = Sub(parent, last) end
        last = key
    end
    parent[last] = value
end

local pendingLogoutFlats = {}
local logoutFrame = CreateFrame and CreateFrame("Frame")
if logoutFrame then
    logoutFrame:SetScript("OnEvent", function()
        for var, snapshot in pairs(pendingLogoutFlats) do
            if snapshot == false then
                _G[var] = nil
            else
                ns.ReplaceContents(Global(var), snapshot)
            end
        end
    end)
end

function ns.ClearPendingLogoutFlats()
    wipe(pendingLogoutFlats)
    if logoutFrame and logoutFrame.UnregisterEvent then
        logoutFrame:UnregisterEvent("PLAYER_LOGOUT")
    end
end

function ns.QueuePendingLogoutFlat(var, value)
    if type(var) ~= "string" or var == "" then return end
    if value == false or value == nil then
        pendingLogoutFlats[var] = false
    elseif type(value) == "table" then
        pendingLogoutFlats[var] = ns.DeepCopy(value)
    else
        return
    end
    if logoutFrame and logoutFrame.RegisterEvent then
        logoutFrame:RegisterEvent("PLAYER_LOGOUT")
    end
end

W.flat = {
    account = function(var, data, entry)
        entry = entry or {}
        local t = _G[var]
        if type(t) ~= "table" then
            t = ns.DeepCopy(data)
            _G[var] = t
        elseif entry.only then
            -- Only these keys ship; everything else in the table is the player's.
            for _, key in ipairs(entry.only) do t[key] = ns.DeepCopy(data[key]) end
        else
            -- Keys the snapshot left out (character data, caches) stay as the player had them.
            local saved = {}
            for _, path in ipairs(entry.preserve or {}) do saved[path] = GetPath(t, path) end
            -- Profile containers keep the recipient's own profiles next to the shipped ones.
            local kept = type(t.Profiles) == "table" and ns.DeepCopy(t.Profiles) or nil
            ns.ReplaceContents(t, data)
            if kept and type(t.Profiles) == "table" then
                for name, prof in pairs(kept) do
                    if t.Profiles[name] == nil then t.Profiles[name] = prof end
                end
            end
            for path, value in pairs(saved) do SetPath(t, path, value) end
        end
        pendingLogoutFlats[var] = ns.DeepCopy(t)
        if logoutFrame then
            logoutFrame:RegisterEvent("PLAYER_LOGOUT")
        end
        if var == "MinimapButtonButtonOptions" then
            if _G.Settings and _G.Settings.GetSetting then
                local s = _G.Settings.GetSetting("MinimapButtonButton_direction")
                if s and type(s.variableTbl) == "table" then
                    ns.ReplaceContents(s.variableTbl, t)
                end
            end
            if _G.MinimapButtonButtonButton and type(t.position) == "table" then
                pcall(function()
                    _G.MinimapButtonButtonButton:ClearAllPoints()
                    _G.MinimapButtonButtonButton:SetPoint(t.position[1], t.position[2] or UIParent, t.position[3], t.position[4], t.position[5])
                end)
            end
        end
    end,
    expect = function(var, data) return data, _G[var] end,
}

W.value = {
    character = function(var, data) _G[var] = data end,
    expect = function(var, data)
        local actual = _G[var]
        if data == "NemPvE" and actual == "NemPvP" then return { v = actual }, { v = actual } end
        return { v = data }, { v = actual }
    end,
}

local function EnableMasqueClassColorForInstall()
    local prefs = ns.GetPrefs and ns.GetPrefs() or nil
    if type(prefs) ~= "table" then
        local sv = Global("NemUISwapSV")
        prefs = Sub(sv, "prefs")
    end
    -- Only persist the opt-in preference here; live Masque is still bound to the user's prior
    -- profile until the post-install /reload, when MasqueClassColor:OnLogin() colors the new profile.
    prefs.masqueClassColor = true
    if type(ns.RefreshMasqueUI) == "function" then
        pcall(ns.RefreshMasqueUI)
    end
end

local function IsMasqueClassColorEnabled()
    if type(ns.MasqueClassColor) == "table" and type(ns.MasqueClassColor.IsEnabled) == "function" then
        return ns.MasqueClassColor:IsEnabled() == true
    end
    local sv = _G.NemUISwapSV
    return type(sv) == "table" and type(sv.prefs) == "table" and sv.prefs.masqueClassColor == true
end

local MASQUE_MANAGED_COLOR_LAYERS = { "Normal", "Pushed", "Checked", "Highlight", "Flash" }

local function IsMasqueGroupDisabled(groups, groupID, grp)
    if type(grp) == "table" and grp.Disabled == true then
        return true
    end
    if type(groupID) == "string" and type(groups) == "table" then
        local pos = 1
        while true do
            local sep = groupID:find("_", pos, true)
            if not sep then break end
            if sep > 1 then
                local parentEntry = groups[groupID:sub(1, sep - 1)]
                if type(parentEntry) == "table" and parentEntry.Disabled == true then
                    return true
                end
            end
            pos = sep + 1
        end
        local rootEntry = groups["Masque"]
        if groupID ~= "Masque" and type(rootEntry) == "table" and rootEntry.Disabled == true then
            return true
        end
    end
    return false
end

local function StripMasqueManagedColors(profiles)
    local copy = ns.DeepCopy(profiles)
    for _, prof in pairs(copy) do
        if type(prof) == "table" and type(prof.Groups) == "table" then
            for groupID, grp in pairs(prof.Groups) do
                if type(grp) == "table" and not IsMasqueGroupDisabled(prof.Groups, groupID, grp)
                    and type(grp.Colors) == "table" then
                    for _, layer in ipairs(MASQUE_MANAGED_COLOR_LAYERS) do
                        grp.Colors[layer] = nil
                    end
                    if next(grp.Colors) == nil then
                        grp.Colors = nil
                    end
                end
            end
        end
    end
    return copy
end

W.ace = {
    account = function(var, data)
        local db = Global(var)
        local savedDefaults = {}
        if _G.LibStub then
            local AceDB = _G.LibStub("AceDB-3.0", true)
            if AceDB and type(AceDB.db_registry) == "table" then
                for aceObj in pairs(AceDB.db_registry) do
                    if type(aceObj) == "table" and rawget(aceObj, "sv") == db then
                        local oldDefaults = rawget(aceObj, "defaults")
                        if oldDefaults ~= nil then
                            savedDefaults[aceObj] = oldDefaults
                        end
                        pcall(aceObj.RegisterDefaults, aceObj, nil)
                    end
                end
            end
        end
        if type(data.profiles) == "table" then
            local profs = Sub(db, "profiles")
            for pname, pdata in pairs(data.profiles) do
                profs[pname] = ns.DeepCopy(pdata)
            end
            if data.namespaces then
                local nss = Sub(db, "namespaces")
                for name, nsProfs in pairs(data.namespaces) do
                    local dst = Sub(Sub(nss, name), "profiles")
                    for pname, prof in pairs(nsProfs) do
                        dst[pname] = ns.DeepCopy(prof)
                    end
                end
            end
        else
            Sub(db, "profiles")[data.profileName] = ns.DeepCopy(data.profile)
            if data.namespaces then
                local nss = Sub(db, "namespaces")
                for name, prof in pairs(data.namespaces) do
                    Sub(Sub(nss, name), "profiles")[data.profileName] = ns.DeepCopy(prof)
                end
            end
        end
        if data.global then
            ns.ReplaceContents(Sub(db, "global"), data.global)
        end
        for aceObj, oldDefaults in pairs(savedDefaults) do
            pcall(aceObj.RegisterDefaults, aceObj, oldDefaults)
        end
        if var == "MasqueDB" then
            EnableMasqueClassColorForInstall()
        end
    end,
    character = function(var, data)
        local key = ns.AceKey()
        if key == nil then error("character name unreadable") end
        Sub(Global(var), "profileKeys")[key] = data.profileName
        if var == "MasqueDB" then
            EnableMasqueClassColorForInstall()
        end
    end,
    expect = function(var, data, _selectedAddons, options)
        local key = ns.AceKey()
        if key == nil then
            return nil, nil, true
        end
        if type(data.profiles) == "table" then
            local db = _G[var]
            local actualKey = type(db) == "table" and type(db.profileKeys) == "table" and db.profileKeys[key] or nil
            local expectedKey = (actualKey and data.profiles[actualKey]) and actualKey or data.profileName
            if options and options.characterOnly then
                return {
                    profileKeys = { [key] = expectedKey },
                }, db
            end
            local expectedProfiles = data.profiles
            if var == "MasqueDB" and IsMasqueClassColorEnabled() then
                expectedProfiles = StripMasqueManagedColors(data.profiles)
            end
            return {
                profileKeys = { [key] = expectedKey },
                profiles = expectedProfiles,
            }, db
        end
        if options and options.characterOnly then
            return {
                profileKeys = { [key] = data.profileName },
            }, _G[var]
        end
        local expectedProfile = data.profile
        if var == "MasqueDB" and IsMasqueClassColorEnabled() then
            expectedProfile = StripMasqueManagedColors({ p = data.profile }).p
        end
        return {
            profileKeys = { [key] = data.profileName },
            profiles = { [data.profileName] = expectedProfile },
        }, _G[var]
    end,
}

local function ReadPlayerGUID()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or guid == "" then return nil end
    if _G.issecretvalue and _G.issecretvalue(guid) then return nil end
    return guid
end

W.eqol = {
    account = function(var, data)
        local db = Global(var)
        local profiles = Sub(db, "profiles")
        for name, prof in pairs(data.profiles) do profiles[name] = ns.DeepCopy(prof) end
        for k, v in pairs(data.top) do db[k] = ns.DeepCopy(v) end
    end,
    character = function(var, data)
        local guid = ReadPlayerGUID()
        if guid == nil then error("character GUID unreadable") end
        Sub(Global(var), "profileKeys")[guid] = data.activeProfile
    end,
    expect = function(var, data, _selectedAddons, options)
        local guid = ReadPlayerGUID()
        if guid == nil then
            return nil, nil, true
        end
        local db = _G[var]
        local actualKey = type(db) == "table" and type(db.profileKeys) == "table" and db.profileKeys[guid] or nil
        local expectedKey = (actualKey and data.profiles and data.profiles[actualKey]) and actualKey or data.activeProfile
        if options and options.characterOnly then
            return {
                profileKeys = { [guid] = expectedKey },
            }, db
        end
        return {
            profileKeys = { [guid] = expectedKey },
            profiles = data.profiles,
        }, db
    end,
}

local MYSLOT_PREFIX = "Nem: "

W.myslot = {
    account = function(var, data)
        local exports = Sub(Global(var), "exports")
        local have = {}
        for _, e in pairs(exports) do
            if type(e) == "table" and e.name then have[e.name] = true end
        end
        for _, e in ipairs(data.exports) do
            local name = MYSLOT_PREFIX .. e.name
            if not have[name] then
                exports[#exports + 1] = { name = name, value = e.value }
            end
        end
    end,
    expect = function(var, data)
        local found = {}
        local db = _G[var]
        for _, e in pairs(type(db) == "table" and type(db.exports) == "table" and db.exports or {}) do
            if type(e) == "table" and e.name then found[e.name] = true end
        end
        local expected, actual = {}, {}
        for i, e in ipairs(data.exports) do
            expected[i] = true
            actual[i] = found[MYSLOT_PREFIX .. e.name] or false
        end
        return expected, actual
    end,
}

local NEM_PROFILE = "NemUI"

local function TemplateTargets(data)
    if type(data) ~= "table" then return {} end
    if type(data.profileTemplate) == "table" and type(data.profileTemplate.targets) == "table" then
        return data.profileTemplate.targets
    end
    if type(data.charTemplate) == "table" and type(data.charTemplate.targets) == "table" then
        return data.charTemplate.targets
    end
    return {}
end

local function TailorTargets(targets, selectedAddons, options)
    local result = {}
    for _, t in ipairs(targets or {}) do
        local target = ns.DeepCopy(t)
        if target.label == "EnchancedQOL" then target.label = "EnhanceQoL" end
        if target.name == "EnchancedQOL" then target.name = "EnhanceQoL" end
        if target.type == "addonSet" then
            target.enabled = true
        elseif target.label == "Chattynator" or (target.path and target.path:find("CHATTYNATOR")) then
            target.enabled = (not selectedAddons or selectedAddons["Chattynator"] == true) and (ns.AddonState("Chattynator") ~= "missing")
        elseif target.label == "EnchancedQOL" or target.label == "EnhanceQoL" or (target.path and target.path:find("EnhanceQoLDB")) then
            target.enabled = (not selectedAddons or selectedAddons["EnhanceQoL"] == true) and (ns.AddonState("EnhanceQoL") ~= "missing")
        elseif target.type == "miniauras" or target.label == "MiniAurasDB" or target.label == "MiniAuras" then
            target.enabled = (not selectedAddons or selectedAddons["MiniAuras"] == true) and (ns.AddonState("MiniAuras") ~= "missing")
        elseif target.label == "Masque" or target.label == "MasqueDB" or target.sv == "MasqueDB" then
            target.enabled = (not selectedAddons or selectedAddons["Masque"] == true) and (ns.AddonState("Masque") ~= "missing")
        elseif target.type == "editmode" or target.label == "Edit Mode Layout" then
            target.enabled = (not options or options.editMode ~= false)
        elseif target.type == "cvar" then
            target.enabled = (not options or options.cvars ~= false)
        end
        result[#result + 1] = target
    end
    return result
end

-- Two targets are the same swap when they drive the same cvar, saved-variable path or AceDB
-- database; addon set, Edit Mode and MiniAuras targets are one per type.
local function TargetIdentity(t)
    if type(t) ~= "table" or type(t.type) ~= "string" then return nil end
    return t.type .. "|" .. tostring(t.cvar or t.path or t.sv or "")
end

-- Re-running Install refreshes the pack's targets in pack order, so verify still sees them at
-- the same indices, and keeps every target the user added after them.
local function MergeTargets(packTargets, existing)
    local merged, seen = {}, {}
    for _, t in ipairs(packTargets) do
        merged[#merged + 1] = t
        local id = TargetIdentity(t)
        if id then seen[id] = true end
    end
    if type(existing) == "table" then
        for _, t in ipairs(existing) do
            local id = TargetIdentity(t)
            if id and not seen[id] then
                merged[#merged + 1] = ns.DeepCopy(t)
                seen[id] = true
            end
        end
    end
    return merged
end

-- A profile tick decides only whether that addon's profile is written. It never removes the
-- addon from the PvE/PvP sets: the user edits set membership in the Swaps tab.
local function BuildAddonSet(set)
    local mergedSet = ns.DeepCopy(set)
    mergedSet["NemUISwap"] = true
    mergedSet["NemUIInstaller"] = nil
    return mergedSet
end

W.nemuiswap = {
    account = function(var, data, entry, selectedAddons, options)
        local sv = Global(var)
        local addonProfiles = Sub(sv, "addonProfiles")
        local sets = data.addonSets or {}
        for name, set in pairs(sets) do
            local mergedSet = BuildAddonSet(set)
            addonProfiles[name] = { addons = mergedSet, created = time(), importedFrom = "NemUISwap" }
        end
        local profiles = Sub(sv, "profiles")
        local profile = type(profiles[NEM_PROFILE]) == "table" and profiles[NEM_PROFILE] or {}
        profile.targets = MergeTargets(TailorTargets(TemplateTargets(data), selectedAddons, options),
            profile.targets)
        profile.dmSeeded = true
        profiles[NEM_PROFILE] = profile
    end,
    character = function(var, data, entry, selectedAddons, options)
        local nemKey = ns.NemKey()
        if nemKey == nil then error("character name unreadable") end
        local sv = Global(var)
        local profiles = Sub(sv, "profiles")
        if type(profiles[NEM_PROFILE]) ~= "table" then
            profiles[NEM_PROFILE] = {
                targets = TailorTargets(TemplateTargets(data), selectedAddons, options),
                dmSeeded = true,
            }
        end
        Sub(sv, "profileKeys")[nemKey] = NEM_PROFILE
        local charEntry = Sub(Sub(sv, "chars"), ns.DashKey())
        charEntry.currentMode = nil
        charEntry.profileDirty = nil
    end,
    expect = function(var, data, selectedAddons, options)
        local nemKey = ns.NemKey()
        if nemKey == nil then return nil, nil, true end
        local sv = _G[var]
        if type(options) == "table" and options.characterOnly == true then
            local hasTargets = type(sv) == "table" and type(sv.profiles) == "table"
                and type(sv.profiles[NEM_PROFILE]) == "table"
                and type(sv.profiles[NEM_PROFILE].targets) == "table"
            return {
                profileKeys = { [nemKey] = NEM_PROFILE },
                hasNemUITargets = true,
            }, {
                profileKeys = type(sv) == "table" and sv.profileKeys or nil,
                hasNemUITargets = hasTargets,
            }
        end
        local sets = {}
        for name, set in pairs(data.addonSets or {}) do
            sets[name] = { addons = BuildAddonSet(set) }
        end
        local tailored = TailorTargets(TemplateTargets(data), selectedAddons, options)
        return {
            addonProfiles = sets,
            profileKeys = { [nemKey] = NEM_PROFILE },
            profiles = { [NEM_PROFILE] = { targets = tailored } },
        }, sv
    end,
}

-- ============================================================
-- Rogue-only parts
-- ============================================================
local Rogue = {}
ns.RogueWriters = Rogue

-- CooldownManagerProfiles keeps one profile per "Name-Realm".
Rogue.CooldownManagerProfiles = function(var, part)
    local db = Global(var)
    Sub(db, part.field)[ns.DashKey()] = ns.DeepCopy(part.entry)
end
