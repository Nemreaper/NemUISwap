-- NemEditModeStore.lua
-- Edit Mode layout parsing, room checks, candidate resolution, backup/restore, and migrations.
-- Loaded after NemUIInstallerEngine.lua in both Retail and Forever TOCs.

local _, ns = ...
local Core = ns._InstallerCore

local EditModePresetCount = ns.EditModePresetCount
local GetInstallerSV = Core.GetInstallerSV

local Store = {}
ns.EditModeStore = Store

-- ============================================================
-- Edit Mode Helpers
-- ============================================================
local LAYOUT_ACCOUNT = Enum and Enum.EditModeLayoutType and Enum.EditModeLayoutType.Account or 1
local LAYOUT_CHARACTER = Enum and Enum.EditModeLayoutType and Enum.EditModeLayoutType.Character or 2
local MAX_LAYOUTS = (_G.Constants and _G.Constants.EditModeConsts and _G.Constants.EditModeConsts.EditModeMaxLayoutsPerType) or 5

local function ExpectedEditModeSystemCount(str)
    if type(str) ~= "string" then return nil end
    local ver, tok2, tok3 = str:match("^%s*(%d+)%s+(%d+)%s+(%d+)")
    local v = tonumber(ver)
    if v and v >= 5 then
        return tonumber(tok3)
    elseif v == 2 then
        return tonumber(tok2)
    end
    return nil
end

-- M2: Dual-candidate Edit Mode layout parser (shared by Retail 12.1.7/12.2 and Forever).
-- Tries each candidate string in order via C_EditMode.ConvertStringToLayoutInfo and accepts
-- the first one whose parsed systems count matches expectedCount (candidate.n or string header).
local function AcceptEditModeCandidate(candidate)
    if type(candidate) == "string" then
        candidate = { s = candidate }
    end
    if type(candidate) ~= "table" or type(candidate.s) ~= "string" then return nil, nil end
    local ok, info = pcall(C_EditMode.ConvertStringToLayoutInfo, candidate.s)
    if not ok or type(info) ~= "table" then return nil, nil end
    if type(info.systems) ~= "table" or #info.systems == 0 then
        return nil, type(info.systems) == "table" and 0 or nil
    end
    local expectedCount = candidate.n
    if expectedCount == nil then
        expectedCount = ExpectedEditModeSystemCount(candidate.s)
    end
    if expectedCount ~= nil and #info.systems ~= expectedCount then
        return nil, #info.systems
    end
    return info, #info.systems
end

function ns.ResolveEditModeCandidates(candidatesMap, fallbackMap)
    local out = {}
    local resolved = {}
    if type(candidatesMap) == "table" then
        local names = {}
        for name in pairs(candidatesMap) do
            if type(name) == "string" then names[#names + 1] = name end
        end
        table.sort(names)
        for _, name in ipairs(names) do
            local list = candidatesMap[name]
            local chosenInfo, chosenIdx
            if type(list) == "table" then
                for i, c in ipairs(list) do
                    local info, count = AcceptEditModeCandidate(c)
                    ns.Log("install", "edit mode %s candidate %d %s: systems=%s expected=%s",
                        name, i, info and "accepted" or "rejected",
                        tostring(count), tostring(type(c) == "table" and c.n or nil))
                    if info then
                        chosenInfo = info
                        chosenIdx = i
                        break
                    end
                end
            end
            if not chosenInfo then
                return nil, string.format(
                    (ns.L and ns.L["Edit Mode layout %s could not be read."] or "Edit Mode layout %s could not be read."),
                    name)
            end
            chosenInfo.layoutName = name
            chosenInfo.layoutType = LAYOUT_ACCOUNT
            out[name] = chosenInfo
            resolved[name] = chosenIdx
        end
    end
    for name, str in pairs(fallbackMap or {}) do
        if not resolved[name] then
            local info, count = AcceptEditModeCandidate({ s = str })
            if not info then
                ns.Log("install", "edit mode %s rejected: systems=%s expected=%s",
                    name, tostring(count), tostring(ExpectedEditModeSystemCount(str)))
                return nil, string.format(
                    (ns.L and ns.L["Edit Mode layout %s could not be read."] or "Edit Mode layout %s could not be read."),
                    name)
            end
            info.layoutName = name
            info.layoutType = LAYOUT_ACCOUNT
            out[name] = info
        end
    end
    return out, nil, resolved
end

-- O7: Exact-match one-time anchor migration for existing NemPvE / NemPvP installs.
-- Pure table edit passed to C_EditMode.SaveLayouts (zero frame mutation, zero taint).
-- +1e-6 cushion prevents IEEE-754 decimal-boundary misses (e.g. |-789.9 - -790| = 0.10000000000002274).
local ANCHOR_MATCH_EPSILON = 0.1 + 1e-6

local function AnchorMatchesOld(anchorInfo, old)
    if type(anchorInfo) ~= "table" or type(old) ~= "table" then return false end
    if anchorInfo.relativeTo ~= "UIParent" then return false end
    if anchorInfo.point ~= old[1] or anchorInfo.relativePoint ~= old[2] then return false end
    if type(anchorInfo.offsetX) ~= "number" or type(anchorInfo.offsetY) ~= "number" then return false end
    return math.abs(anchorInfo.offsetX - old[3]) <= ANCHOR_MATCH_EPSILON
        and math.abs(anchorInfo.offsetY - old[4]) <= ANCHOR_MATCH_EPSILON
end

function ns.MigrateEditModeLayout(layoutInfo, migrations)
    if type(layoutInfo) ~= "table" or type(layoutInfo.systems) ~= "table" then return 0 end
    if type(migrations) ~= "table" or #migrations == 0 then return 0 end
    local changed = 0
    for _, s in ipairs(layoutInfo.systems) do
        if type(s) == "table" and not s.isInDefaultPosition and not s.anchorInfo2
            and type(s.anchorInfo) == "table" and s.anchorInfo.relativeTo == "UIParent" then
            for _, rec in ipairs(migrations) do
                if type(rec) == "table" and s.system == rec.system
                    and s.systemIndex == rec.systemIndex
                    and AnchorMatchesOld(s.anchorInfo, rec.old) then
                    local n = rec.new
                    if type(n) == "table" then
                        s.anchorInfo.point = n[1]
                        s.anchorInfo.relativePoint = n[2]
                        s.anchorInfo.offsetX = n[3]
                        s.anchorInfo.offsetY = n[4]
                        changed = changed + 1
                    end
                    break
                end
            end
        end
    end
    return changed
end

local function ImportableLayouts()
    local meta = ns.Data and ns.Data.meta or {}
    -- ForeverInstaller resolves meta.editModeCandidates into meta.editMode at login and drops
    -- unparseable layouts so install still runs with any surviving layouts; only run shared
    -- dual-candidate resolution when not on Forever's pre-resolved channel.
    local candidates = (meta.channel ~= "forever") and meta.editModeCandidates or nil
    local out, err = ns.ResolveEditModeCandidates(candidates, meta.editMode)
    return out, err
end

local function CheckEditModeRoom(incoming)
    if ns.IsEditModeLayoutsReady and not ns.IsEditModeLayoutsReady() then
        return false, (ns.L and ns.L["Edit Mode layouts are not loaded yet."]
            or "Edit Mode layouts are not loaded yet.")
    end
    local ok, current = pcall(C_EditMode.GetLayouts)
    if not ok or type(current) ~= "table" or type(current.layouts) ~= "table" then
        return false, (ns.L and ns.L["Edit Mode layouts are not loaded yet."]
            or "Edit Mode layouts are not loaded yet.")
    end
    -- MAX_LAYOUTS is a per-type cap and the pack writes Account layouts only, so a Character
    -- layout neither uses an Account slot nor frees one when the pack replaces it.
    local used, replacing, adding = 0, 0, 0
    for _, l in ipairs(current.layouts) do
        if l.layoutType == nil or l.layoutType == LAYOUT_ACCOUNT then
            used = used + 1
            if incoming[l.layoutName] then replacing = replacing + 1 end
        end
    end
    for _ in pairs(incoming) do adding = adding + 1 end
    if used - replacing + adding > MAX_LAYOUTS then
        return false, string.format((ns.L and ns.L["Edit Mode has %d custom layouts. Delete %d to make room."] or "Edit Mode has %d custom layouts. Delete %d to make room."),
            used, used - replacing + adding - MAX_LAYOUTS)
    end
    return true
end

local function ReadActiveEditModeInfo(current)
    local activeName, activePreset = nil, 1
    local activeIdx = type(current) == "table" and current.activeLayout or nil
    if type(activeIdx) == "number" then
        local presetCount = EditModePresetCount()
        if activeIdx > presetCount then
            local activeInfo = type(current.layouts) == "table" and current.layouts[activeIdx - presetCount] or nil
            if type(activeInfo) == "table" and type(activeInfo.layoutName) == "string" then
                activeName = activeInfo.layoutName
            end
        elseif activeIdx >= 1 and activeIdx <= presetCount then
            activePreset = activeIdx
        end
    end
    return activeName, activePreset
end

local function ResolveActiveEditModeLayout(layouts, activeName, activePreset)
    local presetCount = EditModePresetCount()
    local fallbackPreset = (type(activePreset) == "number" and activePreset >= 1
        and activePreset <= presetCount) and activePreset or 1
    if type(activeName) == "string" and activeName ~= "" and type(layouts) == "table" then
        for i, l in ipairs(layouts) do
            if type(l) == "table" and l.layoutName == activeName then
                return i + presetCount
            end
        end
    end
    return fallbackPreset
end

-- Blizzard keeps Account layouts before Character layouts (EditModeManager.lua:1567-1588).
-- Placing added Account layouts ahead of existing Character layouts, sorted by name, prevents
-- activeLayout indices from drifting when the client reloads.
local function MergeLayoutsAccountBeforeCharacter(existingLayouts, skipSet, addedList)
    local accountLayouts, charLayouts = {}, {}
    for _, l in ipairs(existingLayouts or {}) do
        if not (type(l) == "table" and skipSet and skipSet[l.layoutName]) then
            if type(l) == "table" and l.layoutType == LAYOUT_CHARACTER then
                charLayouts[#charLayouts + 1] = l
            else
                accountLayouts[#accountLayouts + 1] = l
            end
        end
    end
    local addedAccount, addedChar = {}, {}
    for _, info in ipairs(addedList or {}) do
        if type(info) == "table" and info.layoutType == LAYOUT_CHARACTER then
            addedChar[#addedChar + 1] = info
        else
            addedAccount[#addedAccount + 1] = info
        end
    end
    local kept = {}
    for _, l in ipairs(accountLayouts) do kept[#kept + 1] = l end
    for _, l in ipairs(addedAccount) do kept[#kept + 1] = l end
    for _, l in ipairs(charLayouts) do kept[#kept + 1] = l end
    for _, l in ipairs(addedChar) do kept[#kept + 1] = l end
    return kept
end

local function WriteEditMode(incoming)
    if ns.IsEditModeLayoutsReady and not ns.IsEditModeLayoutsReady() then
        return false, (ns.L and ns.L["Edit Mode layouts are not loaded yet."]
            or "Edit Mode layouts are not loaded yet.")
    end
    local ok, current = pcall(C_EditMode.GetLayouts)
    if not ok or type(current) ~= "table" or type(current.layouts) ~= "table" then
        return false, (ns.L and ns.L["Edit Mode layouts are not loaded yet."]
            or "Edit Mode layouts are not loaded yet.")
    end
    local hadActiveNum = type(current.activeLayout) == "number"
    local activeName, activePreset = ReadActiveEditModeInfo(current)
    local incomingNames = {}
    for name in pairs(incoming) do incomingNames[#incomingNames + 1] = name end
    table.sort(incomingNames)
    local addedList = {}
    for _, name in ipairs(incomingNames) do
        addedList[#addedList + 1] = incoming[name]
    end
    local kept = MergeLayoutsAccountBeforeCharacter(current.layouts, incoming, addedList)
    current.layouts = kept
    if hadActiveNum then
        current.activeLayout = ResolveActiveEditModeLayout(kept, activeName, activePreset)
    end
    local saveOk, saveErr = pcall(C_EditMode.SaveLayouts, current)
    if not saveOk then
        ns.Log("install", "edit mode SaveLayouts failed: %s", tostring(saveErr))
        return false, (ns.L and ns.L["Edit Mode didn't load, press Install again"]
            or "Edit Mode didn't load, press Install again")
    end
    return true
end

ns.WriteEditMode = WriteEditMode

-- Returns saved strings by name, their original layoutType by name, the active layout name,
-- and the active preset. A colliding layout that cannot be serialized returns nil plus its
-- name, because installing over it would destroy it with no backup.
local function BackupEditMode(incoming)
    local saved, types = {}, {}
    local activeName, activePreset = nil, 1
    local ok, current = pcall(C_EditMode.GetLayouts)
    if not ok or type(current) ~= "table" or type(current.layouts) ~= "table" then
        return saved, types, activeName, activePreset
    end
    activeName, activePreset = ReadActiveEditModeInfo(current)
    for _, l in ipairs(current.layouts) do
        if incoming[l.layoutName] then
            local convOk, str = pcall(C_EditMode.ConvertLayoutInfoToString, l)
            if not convOk or type(str) ~= "string" then
                return nil, l.layoutName
            end
            saved[l.layoutName] = str
            types[l.layoutName] = l.layoutType
        end
    end
    return saved, types, activeName, activePreset
end

-- savedTypes holds each saved layout's original layoutType. Backups written before it existed
-- have none, and those layouts restore as Account, as they always did.
-- addedNames records layouts newly created by the installer (zero collision with user layouts)
-- so Restore cleanly frees those Account slots without ever touching user-owned layouts.
local function RestoreEditMode(saved, activeName, activePreset, savedTypes, addedNames)
    -- Before EDIT_MODE_LAYOUTS_UPDATED, GetLayouts can return an empty list; saving that back
    -- would drop every custom layout the user has.
    if ns.IsEditModeLayoutsReady and not ns.IsEditModeLayoutsReady() then
        ns.Log("install", "restore edit mode skipped: layouts not ready")
        return false, "not ready"
    end
    local ok, current = pcall(C_EditMode.GetLayouts)
    if not ok or type(current) ~= "table" or type(current.layouts) ~= "table" then
        ns.Log("install", "restore edit mode skipped: layouts not loaded")
        return false, "not loaded"
    end

    local removeAdded = {}
    if type(addedNames) == "table" then
        for k, v in pairs(addedNames) do
            if type(k) == "string" and v then
                removeAdded[k] = true
            elseif type(k) == "number" and type(v) == "string" and v ~= "" then
                removeAdded[v] = true
            end
        end
    end
    if type(saved) == "table" then
        for name in pairs(saved) do
            removeAdded[name] = nil
        end
    end

    if type(saved) ~= "table" or next(saved) == nil then
        local removedAny = false
        local kept = {}
        if next(removeAdded) ~= nil then
            for _, l in ipairs(current.layouts) do
                if type(l) == "table" and removeAdded[l.layoutName] then
                    removedAny = true
                else
                    kept[#kept + 1] = l
                end
            end
        else
            kept = current.layouts
        end
        local targetActive = (activeName ~= nil or activePreset ~= nil)
            and ResolveActiveEditModeLayout(kept, activeName, activePreset)
            or current.activeLayout
        if removedAny or current.activeLayout ~= targetActive then
            current.layouts = kept
            current.activeLayout = targetActive
            local saveOk, saveErr = pcall(C_EditMode.SaveLayouts, current)
            if not saveOk then
                ns.Log("install", "restore edit mode SaveLayouts failed: %s", tostring(saveErr))
                return false, "save failed"
            end
            ns.Log("install", "restore edit mode removedAdded=%s activeLayout -> %s",
                tostring(removedAny), tostring(targetActive))
        else
            ns.Log("install", "restore edit mode skipped: no saved layouts (activeLayout unchanged)")
        end
        return true
    end
    local restoredNames = {}
    local restoredByName = {}
    for name, str in pairs(saved) do
        if type(name) == "string" and type(str) == "string" then
            local convOk, info = pcall(C_EditMode.ConvertStringToLayoutInfo, str)
            if convOk and type(info) == "table" then
                local savedType = type(savedTypes) == "table" and savedTypes[name] or nil
                info.layoutName = name
                info.layoutType = (type(savedType) == "number") and savedType or LAYOUT_ACCOUNT
                restoredByName[name] = info
                restoredNames[#restoredNames + 1] = name
            else
                ns.Log("install", "restore edit mode convert failed for %s", name)
            end
        end
    end
    if #restoredNames == 0 then
        ns.Log("install", "restore edit mode skipped: no convertible saved layouts")
        return false, "unreadable"
    end
    table.sort(restoredNames)
    local skipSet = {}
    for name in pairs(restoredByName) do skipSet[name] = true end
    for name in pairs(removeAdded) do skipSet[name] = true end
    local restoredList = {}
    for _, name in ipairs(restoredNames) do
        restoredList[#restoredList + 1] = restoredByName[name]
    end
    local kept = MergeLayoutsAccountBeforeCharacter(current.layouts, skipSet, restoredList)
    current.layouts = kept
    current.activeLayout = ResolveActiveEditModeLayout(kept, activeName, activePreset)
    local saveOk, saveErr = pcall(C_EditMode.SaveLayouts, current)
    if not saveOk then
        ns.Log("install", "restore edit mode SaveLayouts failed: %s", tostring(saveErr))
        return false, "save failed"
    end
    local checkOk, after = pcall(C_EditMode.GetLayouts)
    local present = {}
    if checkOk and type(after) == "table" and type(after.layouts) == "table" then
        for _, l in ipairs(after.layouts) do
            if type(l) == "table" and type(l.layoutName) == "string" then
                present[l.layoutName] = true
            end
        end
    end
    local missing = {}
    for _, name in ipairs(restoredNames) do
        if not present[name] then
            missing[#missing + 1] = name
        end
    end
    if #missing > 0 then
        local missingStr = table.concat(missing, ", ")
        ns.Log("install", "restore edit mode missing after SaveLayouts: %s", missingStr)
        print("|cff00ccffNem: UI Swap:|r Edit Mode restore missing layouts after save: " .. missingStr)
        return false, "missing"
    end
    return true
end


local function StampEditModeMigrationVersion(sv, migVer)
    if migVer == nil or type(sv) ~= "table" then return end
    sv.editModeMigrationVersion = migVer
    if type(sv.installed) == "table" then
        sv.installed.editModeMigrationVersion = migVer
    end
end

function ns.MigrateExistingEditModeLayouts(migrationsByName, migrationVersion)
    if ns.IsForeverClient and ns.IsForeverClient() then return 0, "forever" end
    if InCombatLockdown and InCombatLockdown() then return 0, "in combat" end
    if ns.IsEditModeLayoutsReady and not ns.IsEditModeLayoutsReady() then return 0, "not ready" end
    local meta = ns.Data and ns.Data.meta or {}
    migrationsByName = migrationsByName or meta.editModeMigrations
    if type(migrationsByName) ~= "table" or next(migrationsByName) == nil then
        return 0
    end
    local sv = ns.sv or GetInstallerSV()
    local migVer = migrationVersion or meta.editModeMigrationVersion or meta.version
    local installedMigVer = type(sv.installed) == "table" and sv.installed.editModeMigrationVersion or nil
    if migrationVersion == nil and migVer ~= nil
        and (sv.editModeMigrationVersion == migVer or installedMigVer == migVer) then
        return 0, "already_migrated"
    end
    local ok, current = pcall(C_EditMode.GetLayouts)
    if not ok or type(current) ~= "table" or type(current.layouts) ~= "table" then
        return 0, "not loaded"
    end

    local matchedIncoming = {}
    local previewChanged = 0
    for _, layout in ipairs(current.layouts) do
        if type(layout) == "table" and type(layout.layoutName) == "string" then
            local migs = migrationsByName[layout.layoutName]
            if type(migs) == "table" and #migs > 0 then
                local copy = ns.DeepCopy(layout)
                local c = ns.MigrateEditModeLayout(copy, migs)
                if c > 0 then
                    matchedIncoming[layout.layoutName] = true
                    previewChanged = previewChanged + c
                end
            end
        end
    end

    if previewChanged == 0 then
        StampEditModeMigrationVersion(sv, migVer)
        return 0
    end

    -- Back up matching layouts before mutating so Restore can revert cleanly.
    local emBackup, emTypes, emActiveName, emActivePreset = BackupEditMode(matchedIncoming)
    if emBackup == nil then
        return 0, "backup failed"
    end
    local backups = ns.BackupStore.GetBackupContainer()
    backups.account = backups.account or {
        at = time(), by = ns.DashKey(), vars = {}, cvars = {}, editMode = {}
    }
    local b = backups.account
    b.editMode = b.editMode or {}
    for name, str in pairs(emBackup) do
        if b.editMode[name] == nil then
            b.editMode[name] = str
            if emTypes and emTypes[name] ~= nil then
                b.editModeTypes = b.editModeTypes or {}
                b.editModeTypes[name] = emTypes[name]
            end
        end
    end
    if b.editModeActive == nil then b.editModeActive = emActiveName or false end
    if b.editModePreset == nil then b.editModePreset = emActivePreset or 1 end

    local totalChanged = 0
    for _, layout in ipairs(current.layouts) do
        if type(layout) == "table" and matchedIncoming[layout.layoutName] then
            totalChanged = totalChanged + ns.MigrateEditModeLayout(layout, migrationsByName[layout.layoutName])
        end
    end

    local saveOk, saveErr = pcall(C_EditMode.SaveLayouts, current)
    if not saveOk then
        ns.Log("install", "edit mode migration SaveLayouts failed: %s", tostring(saveErr))
        return 0, tostring(saveErr)
    end
    StampEditModeMigrationVersion(sv, migVer)
    ns.Log("install", "edit mode migration updated %d anchor(s)", totalChanged)
    return totalChanged
end
ns.MigrateInstalledEditModeLayouts = ns.MigrateExistingEditModeLayouts


Store.ImportableLayouts = ImportableLayouts
Store.CheckEditModeRoom = CheckEditModeRoom
Store.ReadActiveEditModeInfo = ReadActiveEditModeInfo
Store.ResolveActiveEditModeLayout = ResolveActiveEditModeLayout
Store.MergeLayoutsAccountBeforeCharacter = MergeLayoutsAccountBeforeCharacter
Store.WriteEditMode = WriteEditMode
Store.BackupEditMode = BackupEditMode
Store.RestoreEditMode = RestoreEditMode
ns.WriteEditMode = WriteEditMode
