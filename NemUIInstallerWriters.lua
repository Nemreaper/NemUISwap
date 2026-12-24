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
local pendingLogoutAnchorPatches = {}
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
        if ns.ApplySVAnchorMigrationRecord then
            for i = 1, #pendingLogoutAnchorPatches do
                ns.ApplySVAnchorMigrationRecord(pendingLogoutAnchorPatches[i])
            end
        end
    end)
end

function ns.ClearPendingLogoutFlats()
    wipe(pendingLogoutFlats)
    wipe(pendingLogoutAnchorPatches)
    if logoutFrame and logoutFrame.UnregisterEvent then
        logoutFrame:UnregisterEvent("PLAYER_LOGOUT")
    end
end

function ns.QueuePendingLogoutAnchorPatch(rec)
    if type(rec) ~= "table" or type(rec.var) ~= "string" or rec.var == "" then return end
    pendingLogoutAnchorPatches[#pendingLogoutAnchorPatches + 1] = ns.DeepCopy(rec)
    if logoutFrame and logoutFrame.RegisterEvent then
        logoutFrame:RegisterEvent("PLAYER_LOGOUT")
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

-- D-4: Narrow-canvas Chattynator fallback safety net.
-- Pure function shared identically by W.flat.account and W.flat.expect so ns.Verify() stays 0-diff.
local CHATTYNATOR_BAR_GEOMETRY = {
    -- NemPvP: Bars 1-3 centered at BOTTOM (width 562 -> half 281), canonical uiScale 0.80.
    NemPvP = { baseScale = 0.80, barHalfWidth = 281.0, fixedBarLeft = nil },
    -- NemPvE: MultiBarLeft (0.4) anchored BOTTOMLEFT at center 589.1 (width 74 -> left 552.1);
    -- MainActionBar (0.0) centered at BOTTOM (width 454 -> half 227), canonical uiScale 0.65.
    NemPvE = { baseScale = 0.65, barHalfWidth = 227.0, fixedBarLeft = 552.1 },
}
local CHATTYNATOR_ASPECT_REF = 16 / 9
local CHATTYNATOR_MIN_WIDTH = 240
local CHATTYNATOR_OVERLAP_TRIGGER = 3.0

function ns.ComputeChattynatorAdaptation(profileName, baseProfile, aspect, effectiveScale)
    if type(baseProfile) ~= "table" then return baseProfile end
    local geo = CHATTYNATOR_BAR_GEOMETRY[profileName]
    if not geo then return baseProfile end
    if type(aspect) ~= "number" or type(effectiveScale) ~= "number"
        or aspect <= 0 or effectiveScale <= 0 then
        return baseProfile
    end
    if aspect >= CHATTYNATOR_ASPECT_REF - 0.005 then
        return baseProfile
    end

    local windows = baseProfile.windows
    local w1 = type(windows) == "table" and windows[1] or nil
    local pos = type(w1) == "table" and w1.position or nil
    local size = type(w1) == "table" and w1.size or nil
    if type(pos) ~= "table" or type(size) ~= "table" then return baseProfile end
    local chatX = tonumber(pos[4])
    local chatW = tonumber(size[1])
    if not chatX or not chatW then return baseProfile end

    local canvasW = (768.0 / effectiveScale) * aspect
    local barLeft = (canvasW / 2.0) - geo.barHalfWidth
    if geo.fixedBarLeft ~= nil and geo.fixedBarLeft < barLeft then
        barLeft = geo.fixedBarLeft
    end

    local chatRight = chatX + chatW
    if chatRight <= barLeft + CHATTYNATOR_OVERLAP_TRIGGER then
        return baseProfile
    end

    local clamped = math.max(CHATTYNATOR_MIN_WIDTH, math.floor((barLeft - chatX - 4.0) * 10 + 0.5) / 10)
    if clamped >= chatW - 1e-4 then
        return baseProfile
    end

    -- Whenever D-4 shrinks Chattynator width, always compact tabs to neutralize the +32px outside_left overhang.
    local adapted = ns.DeepCopy(baseProfile)
    adapted.windows[1].size[1] = clamped
    adapted.tab_padding = 16
    adapted.tab_spacing = 6
    return adapted
end

local function GetInstallerSVRef()
    if type(ns.sv) == "table" then return ns.sv end
    if type(_G.NemUISwapSV) == "table" and type(_G.NemUISwapSV.installer) == "table" then
        return _G.NemUISwapSV.installer
    end
    return nil
end

local function RecordChattynatorAdaptation(appliedMap)
    local inst = GetInstallerSVRef()
    if not inst then return end
    inst.chattynatorAdapted = ns.DeepCopy(appliedMap)
    if type(inst.installed) == "table" then
        inst.installed.chattynatorAdapted = ns.DeepCopy(appliedMap)
    end
end

local function ReadRecordedChattynatorAdaptation()
    local inst = GetInstallerSVRef()
    if not inst then return nil end
    if type(inst.installed) == "table" and type(inst.installed.chattynatorAdapted) == "table" then
        return inst.installed.chattynatorAdapted
    end
    if type(inst.chattynatorAdapted) == "table" then
        return inst.chattynatorAdapted
    end
    return nil
end

local function ApplyRecordedChattynatorAdaptation(data, recorded)
    if type(data) ~= "table" or type(data.Profiles) ~= "table" or type(recorded) ~= "table" then
        return data
    end
    if next(recorded) == nil then
        return data
    end
    local copy = nil
    for pname, rec in pairs(recorded) do
        local prof = data.Profiles[pname]
        if type(prof) == "table" and type(rec) == "table"
            and type(prof.windows) == "table" and type(prof.windows[1]) == "table"
            and type(prof.windows[1].size) == "table" then
            if not copy then copy = ns.DeepCopy(data) end
            local dst = copy.Profiles[pname]
            if type(rec.width) == "number" then dst.windows[1].size[1] = rec.width end
            if type(rec.tab_padding) == "number" then dst.tab_padding = rec.tab_padding end
            if type(rec.tab_spacing) == "number" then dst.tab_spacing = rec.tab_spacing end
        end
    end
    return copy or data
end

local function AdaptChattynatorConfig(data)
    if type(data) ~= "table" or type(data.Profiles) ~= "table" then return data, {} end
    if ns.IsForeverClient and ns.IsForeverClient() then return data, {} end
    local aspect = ns.GetViewportAspect and ns.GetViewportAspect() or nil
    if type(aspect) ~= "number" or aspect >= CHATTYNATOR_ASPECT_REF - 0.005 then
        return data, {}
    end
    local copy = nil
    local applied = {}
    for pname, geo in pairs(CHATTYNATOR_BAR_GEOMETRY) do
        local prof = data.Profiles[pname]
        if type(prof) == "table" then
            local effStr = ns.ResolveEffectiveUiScale
                and ns.ResolveEffectiveUiScale(string.format("%.2f", geo.baseScale), aspect)
                or nil
            local effScale = tonumber(effStr) or geo.baseScale
            local adapted = ns.ComputeChattynatorAdaptation(pname, prof, aspect, effScale)
            if adapted ~= prof then
                if not copy then copy = ns.DeepCopy(data) end
                copy.Profiles[pname] = adapted
                applied[pname] = {
                    width = adapted.windows[1].size[1],
                    tab_padding = adapted.tab_padding,
                    tab_spacing = adapted.tab_spacing,
                }
            end
        end
    end
    return copy or data, applied
end

W.flat = {
    account = function(var, data, entry)
        entry = entry or {}
        if var == "CHATTYNATOR_CONFIG" then
            local adaptedData, appliedMap = AdaptChattynatorConfig(data)
            data = adaptedData
            RecordChattynatorAdaptation(appliedMap)
        end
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
    expect = function(var, data)
        if var == "CHATTYNATOR_CONFIG" then
            local recorded = ReadRecordedChattynatorAdaptation()
            if recorded ~= nil then
                data = ApplyRecordedChattynatorAdaptation(data, recorded)
            else
                data = AdaptChattynatorConfig(data)
            end
        end
        return data, _G[var]
    end,
}

local function ResolveTalentLoadoutsMode(options)
    if ns.IsForeverClient and ns.IsForeverClient() then
        return "optout"
    end
    local m = type(options) == "table" and options.talentLoadoutsMode or nil
    if m == "additive" or m == "overwrite" then
        return m
    end
    return "optout"
end

local function SortedPositiveIntKeys(tbl)
    local keys = {}
    if type(tbl) ~= "table" then return keys end
    for k in pairs(tbl) do
        if type(k) == "number" and k >= 1 and math.floor(k) == k then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    return keys
end

local function CountTableKeys(tbl)
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

local function CloneStampedEntries(entries)
    local out = {}
    for _, idx in ipairs(SortedPositiveIntKeys(entries)) do
        local copy = ns.DeepCopy(entries[idx])
        if type(copy) == "table" then
            copy._nemUISwap = true
        end
        out[#out + 1] = copy
    end
    return out
end

local function ProjectTalentLoadoutItem(item, isExpected)
    if type(item) ~= "table" then return item end
    if type(item.text) ~= "string" or item.text == "" then
        return {
            kind = "group",
            name = item.name,
            icon = item.icon,
            isExpanded = item.isExpanded and true or false,
            _nemUISwap = isExpected and true or (item._nemUISwap == true),
        }
    end
    return {
        kind = "loadout",
        name = item.name,
        icon = item.icon,
        text = item.text,
        pvp1 = item.pvp1 or false,
        pvp2 = item.pvp2 or false,
        pvp3 = item.pvp3 or false,
        _nemUISwap = isExpected and true or (item._nemUISwap == true),
    }
end

-- B3: For additive verification, project ONLY managed (_nemUISwap == true) entries in exact
-- ascending sequence per class/spec, ignoring all personal unmarked entries even if they share
-- the exact same group/loadout name, while catching duplicates, missing markers, or icon edits.
local function ExtractManagedTalentLoadouts(sourceClasses, isExpected)
    local out = {}
    if type(sourceClasses) ~= "table" then return out end
    for className, classData in pairs(sourceClasses) do
        if type(className) == "string" and className ~= "Option" and type(classData) == "table" then
            local clsOut = {}
            for specIdx, specEntries in pairs(classData) do
                if type(specIdx) == "number" and type(specEntries) == "table" then
                    local seq = {}
                    for _, idx in ipairs(SortedPositiveIntKeys(specEntries)) do
                        local item = specEntries[idx]
                        if type(item) == "table" and (isExpected or item._nemUISwap == true) then
                            seq[#seq + 1] = ProjectTalentLoadoutItem(item, isExpected)
                        end
                    end
                    seq._count = #seq
                    clsOut[specIdx] = seq
                end
            end
            out[className] = clsOut
        end
    end
    return out
end

local function ProjectOverwriteTable(source, isExpected)
    if type(source) ~= "table" then return nil end
    local out = {
        _topKeyCount = CountTableKeys(source),
    }
    if type(source.Option) == "table" then
        out.Option = source.Option
        out._optionKeyCount = CountTableKeys(source.Option)
    end
    for className, classData in pairs(source) do
        if type(className) == "string" and className ~= "Option" and type(classData) == "table" then
            -- G1B: Ignore spec indices outside 1..4 (e.g. unspecialized Level 1-9 classData[5]
            -- created if Blizzard_PlayerSpells loads early) so Overwrite verify never false-diffs.
            local validSpecCount = 0
            local clsProj = {}
            for specIdx, specEntries in pairs(classData) do
                if type(specIdx) == "number" and specIdx >= 1 and specIdx <= 4
                    and math.floor(specIdx) == specIdx and type(specEntries) == "table" then
                    validSpecCount = validSpecCount + 1
                    local specProj = { _entryCount = CountTableKeys(specEntries) }
                    for _, idx in ipairs(SortedPositiveIntKeys(specEntries)) do
                        local item = specEntries[idx]
                        if type(item) == "table" then
                            if type(item.text) ~= "string" or item.text == "" then
                                specProj[idx] = {
                                    name = item.name,
                                    icon = item.icon,
                                    isExpanded = item.isExpanded and true or false,
                                    _nemUISwap = isExpected and true or (item._nemUISwap == true),
                                }
                            else
                                specProj[idx] = {
                                    name = item.name,
                                    icon = item.icon,
                                    text = item.text,
                                    pvp1 = item.pvp1 or false,
                                    pvp2 = item.pvp2 or false,
                                    pvp3 = item.pvp3 or false,
                                    _nemUISwap = isExpected and true or (item._nemUISwap == true),
                                }
                            end
                        else
                            specProj[idx] = item
                        end
                    end
                    clsProj[specIdx] = specProj
                end
            end
            clsProj._specCount = validSpecCount
            out[className] = clsProj
        end
    end
    return out
end

W.talentloadouts = {
    account = function(var, data, _entry, _selectedAddons, options)
        local mode = ResolveTalentLoadoutsMode(options)
        if mode == "optout" then return end
        data = type(data) == "table" and data or {}
        if mode == "overwrite" then
            local built = {}
            if type(data.option) == "table" then
                built.Option = ns.DeepCopy(data.option)
            end
            for className, classData in pairs(data.classes or {}) do
                if type(classData) == "table" then
                    local clsOut = {}
                    for specIdx, nemEntries in pairs(classData) do
                        if type(nemEntries) == "table" then
                            clsOut[specIdx] = CloneStampedEntries(nemEntries)
                        end
                    end
                    built[className] = clsOut
                end
            end
            local t = Global(var)
            ns.ReplaceContents(t, built)
            pendingLogoutFlats[var] = ns.DeepCopy(t)
            if logoutFrame then
                logoutFrame:RegisterEvent("PLAYER_LOGOUT")
            end
            return
        end
        -- mode == "additive": validate existing structure atomically before mutating
        local existingRoot = _G[var]
        if existingRoot ~= nil and type(existingRoot) ~= "table" then
            error(tostring(var) .. " is not a table")
        end
        if type(existingRoot) == "table" then
            for className, classData in pairs(data.classes or {}) do
                local existingClass = existingRoot[className]
                if existingClass ~= nil and type(existingClass) ~= "table" then
                    error(tostring(var) .. "." .. tostring(className) .. " is not a table")
                end
                if type(existingClass) == "table" and type(classData) == "table" then
                    for specIdx in pairs(classData) do
                        local existingSpec = existingClass[specIdx]
                        if existingSpec ~= nil and type(existingSpec) ~= "table" then
                            error(tostring(var) .. "." .. tostring(className) .. "[" .. tostring(specIdx) .. "] is not a table")
                        end
                    end
                end
            end
        end
        local t = Global(var)
        if type(data.option) == "table" then
            t.Option = ns.DeepCopy(data.option)
        end
        for className, classData in pairs(data.classes or {}) do
            if t[className] == nil then
                t[className] = {}
            end
            if type(classData) == "table" then
                for specIdx, nemEntries in pairs(classData) do
                    local existing = t[className][specIdx]
                    local merged = {}
                    if type(existing) == "table" then
                        for _, idx in ipairs(SortedPositiveIntKeys(existing)) do
                            local item = existing[idx]
                            if type(item) == "table" and item._nemUISwap ~= true then
                                merged[#merged + 1] = ns.DeepCopy(item)
                            end
                        end
                    end
                    if type(nemEntries) == "table" then
                        for _, copy in ipairs(CloneStampedEntries(nemEntries)) do
                            merged[#merged + 1] = copy
                        end
                    end
                    t[className][specIdx] = merged
                end
            end
        end
        pendingLogoutFlats[var] = ns.DeepCopy(t)
        if logoutFrame then
            logoutFrame:RegisterEvent("PLAYER_LOGOUT")
        end
    end,
    expect = function(var, data, _selectedAddons, options)
        local mode = ResolveTalentLoadoutsMode(options)
        if mode == "optout" then
            return {}, {}
        end
        data = type(data) == "table" and data or {}
        if mode == "overwrite" then
            local expectedRaw = {}
            if type(data.option) == "table" then
                expectedRaw.Option = data.option
            end
            for className, classData in pairs(data.classes or {}) do
                expectedRaw[className] = classData
            end
            return ProjectOverwriteTable(expectedRaw, true), ProjectOverwriteTable(_G[var], false)
        end
        local expectedClasses = ExtractManagedTalentLoadouts(data.classes, true)
        local actualTbl = _G[var]
        local actualClasses = ExtractManagedTalentLoadouts(actualTbl, false)
        return {
            option = data.option,
            classes = expectedClasses,
        }, {
            option = type(actualTbl) == "table" and actualTbl.Option or nil,
            classes = actualClasses,
        }
    end,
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
local MYSLOT_MAX_PROFILES_COUNT = 100

local function DecodeMyslotBlob(blob)
    if type(blob) ~= "string" or blob == "" then return nil end
    if not _G.LibStub then return nil end
    local okLib, LD = pcall(_G.LibStub, "LibDeflate", true)
    if not okLib or type(LD) ~= "table" then return nil end
    local compressed = LD:DecodeForPrint(blob)
    if type(compressed) ~= "string" then return nil end
    local raw = LD:DecompressDeflate(compressed)
    if type(raw) ~= "string" then return nil end
    local out = {}
    local pos, total = 1, #raw
    while pos <= total do
        local nl = raw:find("\n", pos, true)
        if not nl then return nil end
        local header = raw:sub(pos, nl - 1)
        local nlenStr, vlenStr = header:match("^(%d+) (%d+)$")
        local nlen, vlen = tonumber(nlenStr), tonumber(vlenStr)
        if not nlen or not vlen then return nil end
        pos = nl + 1
        local name = raw:sub(pos, pos + nlen - 1)
        pos = pos + nlen
        local value = raw:sub(pos, pos + vlen - 1)
        pos = pos + vlen
        out[#out + 1] = { name = name, value = value }
    end
    return out
end

local function ResolveMyslotClassEntries(data)
    if type(data) ~= "table" then return {}, nil end
    local playerClass = ns.PlayerClass and ns.PlayerClass() or nil
    if type(data.classes) == "table" then
        if type(playerClass) ~= "string" or playerClass == "" then return {}, nil end
        local clsEntry = data.classes[playerClass]
        if type(clsEntry) ~= "table" then return {}, playerClass end
        if type(clsEntry.blob) == "string" then
            local decoded = DecodeMyslotBlob(clsEntry.blob)
            if type(decoded) ~= "table" then
                error("Myslot class blob decode failed for " .. tostring(playerClass))
            end
            return decoded, playerClass
        end
        if type(clsEntry.exports) == "table" then
            return clsEntry.exports, playerClass
        end
        return {}, playerClass
    end
    return type(data.exports) == "table" and data.exports or {}, playerClass
end

ns.DecodeMyslotBlob = DecodeMyslotBlob
ns.ResolveMyslotClassEntries = ResolveMyslotClassEntries

W.myslot = {
    account = function(var, data)
        if ns.IsForeverClient and ns.IsForeverClient() then return end
        local entries, playerClass = ResolveMyslotClassEntries(data)
        if #entries == 0 then return end
        local root = Global(var)
        local exports = Sub(root, "exports")
        local existingIdx = {}
        local count = 0
        for idx, e in pairs(exports) do
            if type(idx) == "number" and idx > count then count = idx end
            if type(e) == "table" and type(e.name) == "string" then
                existingIdx[e.name] = idx
            end
        end
        local skippedCap = 0
        for _, e in ipairs(entries) do
            local name = MYSLOT_PREFIX .. e.name
            local record = {
                name = name,
                value = e.value,
                class = playerClass,
                _nemUISwap = true,
            }
            local prev = existingIdx[name]
            if prev ~= nil then
                exports[prev] = record
            elseif count < MYSLOT_MAX_PROFILES_COUNT then
                count = count + 1
                exports[count] = record
                existingIdx[name] = count
            else
                skippedCap = skippedCap + 1
            end
        end
        if skippedCap > 0 then
            local msg = string.format(
                (ns.L and ns.L["Myslot limit (%d) reached; skipped %d preset(s). Delete old Myslot profiles to fit more."]
                    or "Myslot limit (%d) reached; skipped %d preset(s). Delete old Myslot profiles to fit more."),
                MYSLOT_MAX_PROFILES_COUNT, skippedCap)
            if ns.Log then ns.Log("install", "%s", msg) end
            if ns.Print then ns.Print("%s", msg) end
        end
        local settings = Global("MyslotSettings")
        if settings.loadoutFilterClass == nil then
            settings.loadoutFilterClass = true
        end
        pendingLogoutFlats[var] = ns.DeepCopy(root)
        if logoutFrame then
            logoutFrame:RegisterEvent("PLAYER_LOGOUT")
        end
    end,
    expect = function(var, data)
        if ns.IsForeverClient and ns.IsForeverClient() then return {}, {} end
        local entries, playerClass = ResolveMyslotClassEntries(data)
        if #entries == 0 then return {}, {} end
        local db = _G[var]
        local rawExports = type(db) == "table" and type(db.exports) == "table" and db.exports or {}
        local byName = {}
        local totalCount = 0
        for _, e in pairs(rawExports) do
            totalCount = totalCount + 1
            if type(e) == "table" and type(e.name) == "string" then
                byName[e.name] = e
            end
        end
        local expected, actual = {}, {}
        for i, e in ipairs(entries) do
            local fullName = MYSLOT_PREFIX .. e.name
            local got = byName[fullName]
            if got ~= nil or totalCount < MYSLOT_MAX_PROFILES_COUNT then
                expected[i] = {
                    name = fullName,
                    value = e.value,
                    class = playerClass,
                    _nemUISwap = true,
                }
                actual[i] = got and {
                    name = got.name,
                    value = got.value,
                    class = got.class,
                    _nemUISwap = got._nemUISwap == true,
                } or false
            end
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
            -- Preserve existing user-edited addon sets on reinstall; only create missing ones.
            local existing = addonProfiles[name]
            if type(existing) ~= "table" or type(existing.addons) ~= "table" then
                local mergedSet = BuildAddonSet(set)
                addonProfiles[name] = { addons = mergedSet, created = time(), importedFrom = "NemUISwap" }
            end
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
        local actualSets = {}
        local ap = type(sv) == "table" and type(sv.addonProfiles) == "table" and sv.addonProfiles or nil
        for name in pairs(data.addonSets or {}) do
            sets[name] = true
            local cur = ap and ap[name]
            actualSets[name] = (type(cur) == "table" and type(cur.addons) == "table") and true or false
        end
        local tailored = TailorTargets(TemplateTargets(data), selectedAddons, options)
        return {
            addonProfiles = sets,
            profileKeys = { [nemKey] = NEM_PROFILE },
            profiles = { [NEM_PROFILE] = { targets = tailored } },
        }, {
            addonProfiles = actualSets,
            profileKeys = type(sv) == "table" and sv.profileKeys or nil,
            profiles = type(sv) == "table" and sv.profiles or nil,
        }
    end,
}

-- ============================================================
-- Rogue-only parts
-- ============================================================
local Rogue = {}
ns.RogueWriters = Rogue
