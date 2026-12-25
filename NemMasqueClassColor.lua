-- NemMasqueClassColor.lua
-- Automatic class-colored Masque borders (skin-agnostic, opt-in, combat-safe, zero polling).

local _, ns = ...

local pairs, ipairs, type = pairs, ipairs, type
local pcall               = pcall
local rawequal            = rawequal
local tostring            = tostring
local print               = print
local math_floor          = math.floor
local string_format       = string.format

local C_Timer          = C_Timer
local CreateFrame      = CreateFrame
local hooksecurefunc   = hooksecurefunc
local InCombatLockdown = InCombatLockdown
local LibStub          = LibStub

local MCC = {}
ns.MasqueClassColor = MCC

local BLIZZ_BARS_ADDON = "Blizzard Action Bars"
local BLIZZ_BARS_PREFIX = BLIZZ_BARS_ADDON .. "_"
local RESET_COLOR_LAYERS = { "Pushed", "Checked", "Highlight", "Flash" }

local masqueHooked = false
local masqueProfileHooked = false
local applyingProfileUpdate = false
local postLoginScheduled = false
local pendingAction = nil
local pendingActionBuf = { reset = false, silent = false, explicit = false, skipUnchanged = false }
local execActionBuf = { reset = false, silent = false, explicit = false, skipUnchanged = false }
local visitedObjBuf = {}
local visitedIDBuf = {}
local walkR, walkG, walkB = 0, 0, 0
local walkReset, walkSkipUnchanged = false, false
local walkApplied, walkSkippedDisabled = 0, 0
local walkHasBlizzBars = false

local function WipeTable(t)
    for k in pairs(t) do
        t[k] = nil
    end
end

local eventFrame = CreateFrame("Frame")
MCC._eventFrame = eventFrame

local function LText(key)
    local L = ns.L
    return (L and L[key]) or key
end

local function Prefix()
    return ns.prefix or "|cff26d1ffNem: UI Swap|r: "
end

local function DiagLog(cat, fmt, ...)
    if ns.DiagLog then
        ns.DiagLog(cat, fmt, ...)
    end
end

local function IsSecret(v)
    local fn = _G.issecretvalue
    return fn ~= nil and fn(v) == true
end

local function ClampUnit(n)
    if type(n) ~= "number" or IsSecret(n) then return nil end
    if n < 0 then return 0 end
    if n > 1 then return 1 end
    return n
end

local function GetPrefsTable()
    if ns.GetPrefs then
        return ns.GetPrefs()
    end
    local sv = _G.NemUISwapSV
    if type(sv) ~= "table" then
        sv = {}
        _G.NemUISwapSV = sv
    end
    if type(sv.prefs) ~= "table" then
        sv.prefs = {}
    end
    return sv.prefs
end

local function GetMasque()
    local ls = LibStub or _G.LibStub
    if not ls then return nil end
    local ok, msq = pcall(ls, "Masque", true)
    if ok and type(msq) == "table" then
        return msq
    end
    return nil
end

local function GetGlobalGroup(msq)
    if type(msq) ~= "table" or type(msq.GetGroupByID) ~= "function" then
        return nil
    end
    local ok, grp = pcall(msq.GetGroupByID, msq, "Masque")
    if ok and type(grp) == "table" then
        return grp
    end
    return nil
end

local function NotifyMasqueUI()
    local ls = LibStub or _G.LibStub
    if not ls then return end
    local ok, acr = pcall(ls, "AceConfigRegistry-3.0", true)
    if ok and type(acr) == "table" and type(acr.NotifyChange) == "function" then
        pcall(acr.NotifyChange, acr, "Masque")
    end
end

local function FormatHex(r, g, b)
    local cr = ClampUnit(r) or 1
    local cg = ClampUnit(g) or 1
    local cb = ClampUnit(b) or 1
    return string_format("%02X%02X%02X",
        math_floor(cr * 255 + 0.5),
        math_floor(cg * 255 + 0.5),
        math_floor(cb * 255 + 0.5))
end

function MCC:GetPlayerClassColor(classOverride)
    if IsSecret(classOverride) then
        return nil
    end

    local classFile = nil
    if type(classOverride) == "string" and classOverride ~= "" then
        classFile = classOverride
    elseif classOverride == nil then
        if type(UnitClass) == "function" then
            local ok, _, cf = pcall(UnitClass, "player")
            if ok and not IsSecret(cf) and type(cf) == "string" and cf ~= "" then
                classFile = cf
            end
        end
    else
        return nil
    end
    if not classFile then
        return nil
    end

    local ccApi = C_ClassColor
    if type(ccApi) == "table" and type(ccApi.GetClassColor) == "function" then
        local ok, col = pcall(ccApi.GetClassColor, classFile)
        if ok and type(col) == "table" then
            local r = ClampUnit(col.r)
            local g = ClampUnit(col.g)
            local b = ClampUnit(col.b)
            if r and g and b then
                return r, g, b, classFile
            end
        end
    end

    local rcc = _G.RAID_CLASS_COLORS
    if type(rcc) == "table" then
        local col = rcc[classFile]
        if type(col) == "table" then
            local r = ClampUnit(col.r)
            local g = ClampUnit(col.g)
            local b = ClampUnit(col.b)
            if r and g and b then
                return r, g, b, classFile
            end
        end
    end

    return nil
end

function MCC:IsEnabled()
    local prefs = GetPrefsTable()
    return prefs.masqueClassColor == true
end

function MCC:IsMasqueLoaded()
    return GetMasque() ~= nil
end

local function IsGroupOrAncestorDisabled(grp)
    local cur = grp
    local guard = 0
    while type(cur) == "table" and guard < 16 do
        if type(cur.db) == "table" and cur.db.Disabled == true then
            return true
        end
        cur = cur.Parent
        guard = guard + 1
    end
    return false
end

local function ColorsMatch(col, r, g, b, a)
    if type(col) ~= "table" then return false end
    return col[1] == r and col[2] == g and col[3] == b and (col[4] == a)
end

local function ApplyToGroupDB(db, r, g, b, resetColors, skipUnchanged)
    if type(db) ~= "table" or db.Disabled == true then
        return false
    end

    if type(db.Colors) ~= "table" then
        db.Colors = {}
    end

    if skipUnchanged and not resetColors and ColorsMatch(db.Colors.Normal, r, g, b, 1) then
        return false
    end

    if resetColors then
        for _, layer in ipairs(RESET_COLOR_LAYERS) do
            db.Colors[layer] = nil
        end
    end

    db.Colors.Normal = { r, g, b, 1 }
    return true
end

local function ApplyToLiveGroup(grp, r, g, b, resetColors, skipUnchanged)
    if type(grp) ~= "table" then return false, false end
    if IsGroupOrAncestorDisabled(grp) then
        return false, true
    end
    local db = grp.db
    if type(db) ~= "table" then
        return false, false
    end

    if skipUnchanged and not resetColors and type(db.Colors) == "table"
        and ColorsMatch(db.Colors.Normal, r, g, b, 1) then
        return false, false
    end

    local ok = ApplyToGroupDB(db, r, g, b, resetColors, skipUnchanged)
    if ok and type(grp.ReSkin) == "function" then
        pcall(grp.ReSkin, grp)
    end
    return ok, false
end

local function CollectLiveGroupDBs(globalGroup)
    local live = {}
    if type(globalGroup) ~= "table" then
        return live
    end
    local seen = {}
    local function visit(grp)
        if type(grp) ~= "table" or seen[grp] then return end
        seen[grp] = true
        local id = grp.ID
        if (type(id) ~= "string" or id == "") and rawequal(grp, globalGroup) then
            id = "Masque"
        end
        if type(id) == "string" and id ~= "" and type(grp.db) == "table" then
            live[#live + 1] = { id = id, db = grp.db }
        end
        if type(grp.SubList) == "table" then
            for _, sub in pairs(grp.SubList) do
                visit(sub)
            end
        end
    end
    visit(globalGroup)
    return live
end

local function FindLiveProfileGroups(mdb, globalGroup)
    local live = CollectLiveGroupDBs(globalGroup)
    if #live == 0 then
        return nil
    end
    local matched = nil
    for _, prof in pairs(mdb.profiles) do
        if type(prof) == "table" and type(prof.Groups) == "table" then
            local groups = prof.Groups
            local hit = false
            for _, item in ipairs(live) do
                if rawequal(groups[item.id], item.db) then
                    hit = true
                    break
                end
            end
            if hit then
                if matched ~= nil then
                    return nil
                end
                matched = groups
            end
        end
    end
    return matched
end

local function GetActiveMasqueDBGroups(globalGroup)
    local mdb = _G.MasqueDB
    if type(mdb) ~= "table" or type(mdb.profiles) ~= "table" then
        return nil
    end
    -- Resolve dormant MasqueDB.profiles entries strictly by unique live table pointer identity.
    -- Never guess via profileKeys or "Default".
    return FindLiveProfileGroups(mdb, globalGroup)
end

local function GetGlobalSkinName(msq, globalGroup)
    if type(globalGroup) == "table" and type(globalGroup.db) == "table"
        and type(globalGroup.db.SkinID) == "string" and globalGroup.db.SkinID ~= "" then
        return globalGroup.db.SkinID
    end
    local dbGroups = GetActiveMasqueDBGroups(globalGroup)
    local rootEntry = type(dbGroups) == "table" and dbGroups["Masque"] or nil
    if type(rootEntry) == "table" and type(rootEntry.SkinID) == "string" and rootEntry.SkinID ~= "" then
        return rootEntry.SkinID
    end
    if type(msq) == "table" and type(msq.GetDefaultSkin) == "function" then
        local ok, skinID = pcall(msq.GetDefaultSkin, msq)
        if ok and type(skinID) == "string" and skinID ~= "" then
            return skinID
        end
    end
    return "Default"
end

local function IsBlizzardActionBarsGroup(grp)
    if type(grp) ~= "table" then return false end
    if grp.Addon == BLIZZ_BARS_ADDON or grp.ID == BLIZZ_BARS_ADDON then
        return true
    end
    if type(grp.ID) == "string" and grp.ID:sub(1, #BLIZZ_BARS_PREFIX) == BLIZZ_BARS_PREFIX then
        return true
    end
    return false
end

local function HasBlizzardActionBarsGroups(msq, globalGroup)
    if type(msq) == "table" and type(msq.GetGroupByID) == "function" then
        local ok, grp = pcall(msq.GetGroupByID, msq, BLIZZ_BARS_ADDON)
        if ok and type(grp) == "table" then
            return true
        end
    end
    if type(globalGroup) == "table" and type(globalGroup.SubList) == "table" then
        for id, sub in pairs(globalGroup.SubList) do
            if id == BLIZZ_BARS_ADDON or IsBlizzardActionBarsGroup(sub) then
                return true
            end
        end
    end
    return false
end

local function IsSavedGroupDisabled(groupsTable, groupID, entry)
    if type(entry) == "table" and entry.Disabled == true then
        return true
    end
    if type(groupID) == "string" and type(groupsTable) == "table" then
        local pos = 1
        while true do
            local sep = groupID:find("_", pos, true)
            if not sep then break end
            if sep > 1 then
                local parentID = groupID:sub(1, sep - 1)
                local parentEntry = groupsTable[parentID]
                if type(parentEntry) == "table" and parentEntry.Disabled == true then
                    return true
                end
            end
            pos = sep + 1
        end
        local rootEntry = groupsTable["Masque"]
        if groupID ~= "Masque" and type(rootEntry) == "table" and rootEntry.Disabled == true then
            return true
        end
    end
    return false
end
MCC.IsSavedGroupDisabled = IsSavedGroupDisabled

local function QueueForCombatEnd(opts, silentArg, explicitArg, skipUnchangedArg)
    local wantReset, wantSilent, wantExplicit, wantSkipUnchanged
    if type(opts) == "table" then
        wantReset = opts.reset == true
        wantSilent = opts.silent == true
        wantExplicit = opts.explicit == true
        wantSkipUnchanged = (opts.skipUnchanged == true) and (not wantReset)
    else
        wantReset = opts == true
        wantSilent = silentArg == true
        wantExplicit = explicitArg == true
        wantSkipUnchanged = (skipUnchangedArg == true) and (not wantReset)
    end
    if pendingAction then
        pendingAction.reset = pendingAction.reset or wantReset
        pendingAction.silent = pendingAction.silent and wantSilent
        pendingAction.explicit = pendingAction.explicit or wantExplicit
        pendingAction.skipUnchanged = pendingAction.skipUnchanged and wantSkipUnchanged and (not pendingAction.reset)
    else
        pendingActionBuf.reset = wantReset
        pendingActionBuf.silent = wantSilent
        pendingActionBuf.explicit = wantExplicit
        pendingActionBuf.skipUnchanged = wantSkipUnchanged
        pendingAction = pendingActionBuf
    end
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function WalkMasqueGroup(grp)
    if type(grp) ~= "table" or visitedObjBuf[grp] then return end
    visitedObjBuf[grp] = true
    if type(grp.ID) == "string" then
        visitedIDBuf[grp.ID] = true
    end
    if IsBlizzardActionBarsGroup(grp) then
        walkHasBlizzBars = true
    end

    if type(grp.db) == "table" and grp.db.Disabled == true then
        walkSkippedDisabled = walkSkippedDisabled + 1
        return
    end

    local changed = ApplyToLiveGroup(grp, walkR, walkG, walkB, walkReset, walkSkipUnchanged)
    if changed then
        walkApplied = walkApplied + 1
    end

    local subs = grp.SubList
    if type(subs) == "table" then
        for _, sub in pairs(subs) do
            WalkMasqueGroup(sub)
        end
    end
end

local function ExecuteApply(opts, skipResult)
    local resetColors = (opts ~= nil and opts.reset == true)
    local silent = (opts ~= nil and opts.silent == true)
    local skipUnchanged = (opts ~= nil and opts.skipUnchanged == true) and (not resetColors)
    local optClassFile = opts ~= nil and opts.classFile or nil

    local msq = GetMasque()
    if not msq then
        if not silent then
            print(Prefix() .. LText("Masque is not installed or enabled."))
        end
        if skipResult then
            return false, "masque_missing"
        end
        return false, "masque_missing", {
            applied = 0,
            skippedDisabled = 0,
            globalSkin = nil,
            hasBlizzardActionBars = false,
        }
    end

    if InCombatLockdown and InCombatLockdown() then
        QueueForCombatEnd(opts)
        if not silent then
            print(Prefix() .. LText("In combat — Masque class-colored borders queued until combat ends."))
        end
        DiagLog("masque", "deferred apply (reset=%s): in combat", tostring(resetColors))
        if skipResult then
            return false, "combat_deferred"
        end
        return false, "combat_deferred", {
            applied = 0,
            skippedDisabled = 0,
            globalSkin = GetGlobalSkinName(msq, GetGlobalGroup(msq)),
            hasBlizzardActionBars = HasBlizzardActionBarsGroups(msq, GetGlobalGroup(msq)),
            deferred = true,
        }
    end

    local r, g, b, classFile = MCC:GetPlayerClassColor(optClassFile)
    if not r then
        if not silent then
            print(Prefix() .. LText("Could not determine player class color for Masque."))
        end
        if skipResult then
            return false, "no_class_color"
        end
        return false, "no_class_color", {
            applied = 0,
            skippedDisabled = 0,
            globalSkin = GetGlobalSkinName(msq, GetGlobalGroup(msq)),
            hasBlizzardActionBars = HasBlizzardActionBarsGroups(msq, GetGlobalGroup(msq)),
        }
    end

    WipeTable(visitedObjBuf)
    WipeTable(visitedIDBuf)
    walkR, walkG, walkB = r, g, b
    walkReset, walkSkipUnchanged = resetColors, skipUnchanged
    walkApplied, walkSkippedDisabled, walkHasBlizzBars = 0, 0, false

    local globalGroup = GetGlobalGroup(msq)
    if globalGroup then
        WalkMasqueGroup(globalGroup)
    end
    if not walkHasBlizzBars then
        walkHasBlizzBars = HasBlizzardActionBarsGroups(msq, globalGroup)
    end

    local dbGroups = GetActiveMasqueDBGroups(globalGroup)
    if type(dbGroups) == "table" then
        for groupID, entry in pairs(dbGroups) do
            if not visitedIDBuf[groupID] and type(entry) == "table" then
                visitedIDBuf[groupID] = true
                local liveGrp
                if type(msq.GetGroupByID) == "function" then
                    local ok, grp = pcall(msq.GetGroupByID, msq, groupID)
                    if ok and type(grp) == "table" then
                        liveGrp = grp
                    end
                end
                if liveGrp then
                    WalkMasqueGroup(liveGrp)
                elseif IsSavedGroupDisabled(dbGroups, groupID, entry) then
                    walkSkippedDisabled = walkSkippedDisabled + 1
                elseif ApplyToGroupDB(entry, r, g, b, resetColors, skipUnchanged) then
                    walkApplied = walkApplied + 1
                end
            end
        end
    end

    local applied = walkApplied
    local skippedDisabled = walkSkippedDisabled
    local hasBlizzBars = walkHasBlizzBars
    WipeTable(visitedObjBuf)
    WipeTable(visitedIDBuf)

    if applied > 0 or not skipUnchanged then
        NotifyMasqueUI()
    end

    local diagActive = (_G.NemDiagnostics ~= nil and _G.NemDiagnostics.active == true)
    if skipResult and silent and not diagActive then
        return true, nil
    end

    local hex = FormatHex(r, g, b)
    local globalSkin = GetGlobalSkinName(msq, globalGroup)

    DiagLog("masque", "applied class=%s hex=%s reset=%s skin=%s blizzBars=%s groups=%d skipped=%d",
        tostring(classFile), hex, tostring(resetColors), tostring(globalSkin),
        tostring(hasBlizzBars), applied, skippedDisabled)

    if not silent then
        if resetColors then
            print(Prefix() .. string_format(
                LText("Reset Masque color overrides and applied |cff%s%s|r class borders (%d groups updated, %d disabled skipped)."),
                hex, classFile, applied, skippedDisabled))
        else
            print(Prefix() .. string_format(
                LText("Applied |cff%s%s|r class-colored Masque borders (%d groups updated, %d disabled skipped)."),
                hex, classFile, applied, skippedDisabled))
        end
        if not hasBlizzBars then
            print(Prefix() .. LText("Note: no Blizzard Action Bars Masque group detected — install Masque Blizzard Bars to skin default action bars."))
        end
    end

    if skipResult then
        return true, nil
    end

    local result = {
        applied = applied,
        skippedDisabled = skippedDisabled,
        globalSkin = globalSkin,
        hasBlizzardActionBars = hasBlizzBars,
        classFile = classFile,
        r = r,
        g = g,
        b = b,
        hex = hex,
    }
    return true, nil, result
end

local function ComputeMasqueGroupID(addonName, groupName, staticID, deprecated)
    if type(addonName) ~= "string" or addonName == "" or addonName == "Masque" then
        return nil
    end
    local id = addonName
    if type(groupName) == "string" and groupName ~= "" then
        local sid = type(staticID) == "string" and staticID
            or (type(deprecated) == "string" and deprecated or nil)
        id = id .. "_" .. (sid or groupName)
    end
    return id
end

local function OnMasqueGroupRegistered(msq, addonName, groupName, staticID, deprecated)
    if not MCC:IsEnabled() then return end
    local id = ComputeMasqueGroupID(addonName, groupName, staticID, deprecated)
    if not id then return end

    if InCombatLockdown and InCombatLockdown() then
        QueueForCombatEnd(false, true, false, true)
        return
    end

    if type(msq) ~= "table" or type(msq.GetGroupByID) ~= "function" then return end
    local ok, grp = pcall(msq.GetGroupByID, msq, id)
    if not ok or type(grp) ~= "table" then return end
    if IsGroupOrAncestorDisabled(grp) then return end

    local r, g, b = MCC:GetPlayerClassColor()
    if not r then return end

    local db = grp.db
    if type(db) == "table" and type(db.Colors) == "table"
        and ColorsMatch(db.Colors.Normal, r, g, b, 1) then
        return
    end

    ApplyToLiveGroup(grp, r, g, b, false)
end

local PROFILE_UPDATE_APPLY_OPTS = { silent = true, skipUnchanged = true }

local function OnMasqueProfileUpdated(_, isNew)
    if isNew or applyingProfileUpdate or not MCC:IsEnabled() then return end
    applyingProfileUpdate = true
    pcall(ExecuteApply, PROFILE_UPDATE_APPLY_OPTS)
    applyingProfileUpdate = false
    if ns.RefreshMasqueUI then
        ns.RefreshMasqueUI(true)
    end
end

function MCC:InstallHook()
    local msq = GetMasque()
    if not msq then return false end

    if not masqueHooked and type(msq.Group) == "function" and type(hooksecurefunc) == "function" then
        local ok = pcall(hooksecurefunc, msq, "Group", OnMasqueGroupRegistered)
        if ok then
            masqueHooked = true
        end
    end

    if not masqueProfileHooked and type(hooksecurefunc) == "function" then
        local globalGroup = GetGlobalGroup(msq)
        if type(globalGroup) == "table" and type(globalGroup.__Update) == "function" then
            local ok = pcall(hooksecurefunc, globalGroup, "__Update", OnMasqueProfileUpdated)
            if ok then
                masqueProfileHooked = true
            end
        end
    end

    return masqueHooked
end

function MCC:Apply(opts)
    self:InstallHook()
    return ExecuteApply(opts)
end

function MCC:ResetColorsAndApply(opts)
    opts = opts or {}
    local msq = GetMasque()
    if not msq then
        if not opts.silent then
            print(Prefix() .. LText("Masque is not installed or enabled."))
        end
        return false, "masque_missing", {
            applied = 0,
            skippedDisabled = 0,
            globalSkin = nil,
            hasBlizzardActionBars = false,
        }
    end

    local prefs = GetPrefsTable()
    prefs.masqueClassColor = true
    self:InstallHook()

    local ok, reason, result = ExecuteApply({
        reset = true,
        silent = opts.silent,
        classFile = opts.classFile,
    })

    if ns.RefreshMasqueUI then
        ns.RefreshMasqueUI()
    end
    return ok, reason, result
end

function MCC:SetEnabled(enabled, opts)
    opts = opts or {}
    local prefs = GetPrefsTable()
    local on = (enabled == true)
    prefs.masqueClassColor = on

    if on then
        self:InstallHook()
        if not opts.noApply then
            local ok, reason, result = ExecuteApply({
                reset = false,
                silent = opts.silent,
                classFile = opts.classFile,
            })
            if ns.RefreshMasqueUI then ns.RefreshMasqueUI() end
            return ok, reason, result
        end
    else
        pendingAction = nil
        eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if not opts.silent then
            print(Prefix() .. LText("Automatic class-colored Masque borders disabled."))
        end
    end

    if ns.RefreshMasqueUI then ns.RefreshMasqueUI() end
    return true
end

function MCC:GetStatusSummary()
    local msq = GetMasque()
    local enabled = self:IsEnabled()
    local r, g, b, classFile = self:GetPlayerClassColor()
    local hex = r and FormatHex(r, g, b) or "FFFFFF"

    local globalGroup = GetGlobalGroup(msq)
    local globalSkin = msq ~= nil and GetGlobalSkinName(msq, globalGroup) or nil
    local hasBlizzBars = msq ~= nil and HasBlizzardActionBarsGroups(msq, globalGroup) or false

    local enabledCount, disabledCount = 0, 0
    if globalGroup then
        local seen = {}
        local function countWalk(grp)
            if type(grp) ~= "table" or seen[grp] then return end
            seen[grp] = true
            if IsBlizzardActionBarsGroup(grp) then
                hasBlizzBars = true
            end
            if type(grp.db) == "table" and grp.db.Disabled == true then
                disabledCount = disabledCount + 1
                return
            end
            enabledCount = enabledCount + 1
            if type(grp.SubList) == "table" then
                for _, sub in pairs(grp.SubList) do
                    countWalk(sub)
                end
            end
        end
        countWalk(globalGroup)
    end

    return {
        enabled = enabled,
        masqueLoaded = msq ~= nil,
        globalSkin = globalSkin,
        hasBlizzardActionBars = hasBlizzBars,
        classFile = classFile,
        r = r,
        g = g,
        b = b,
        hex = hex,
        enabledGroups = enabledCount,
        disabledGroups = disabledCount,
        combatPending = pendingAction ~= nil,
    }
end

function MCC:PrintStatus()
    local st = self:GetStatusSummary()
    local stateStr = st.enabled and ("|cff4ade80" .. LText("on") .. "|r") or ("|cffaaaaaa" .. LText("off") .. "|r")
    if not st.masqueLoaded then
        print(Prefix() .. string_format(
            LText("Masque class-colored borders: %s (Masque not loaded)."),
            stateStr))
        return st
    end
    print(Prefix() .. string_format(
        LText("Masque class-colored borders: %s · Skin: %s · |cff%s%s|r · %d enabled / %d disabled groups."),
        stateStr, st.globalSkin or "Default", st.hex, st.classFile or "?", st.enabledGroups, st.disabledGroups))
    if not st.hasBlizzardActionBars then
        print(Prefix() .. LText("Note: no Blizzard Action Bars Masque group detected — install Masque Blizzard Bars to skin default action bars."))
    end
    return st
end

function MCC:HandleSlash(arg)
    local sub = (arg or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if sub == "" or sub == "status" then
        self:PrintStatus()
    elseif sub == "on" or sub == "enable" then
        self:SetEnabled(true, { silent = false })
    elseif sub == "off" or sub == "disable" then
        self:SetEnabled(false, { silent = false })
    elseif sub == "reset" then
        self:ResetColorsAndApply({ silent = false })
    elseif sub == "apply" then
        self:Apply({ silent = false, explicit = true })
    else
        print(Prefix() .. LText("usage: /nemui masque [on | off | reset | apply | status]"))
    end
end

function MCC:OnLogin()
    self:InstallHook()
    if not self:IsEnabled() then return end

    -- G11: Skip redundant ReSkin when live group Normal borders already match class color.
    self:Apply({ silent = true, skipUnchanged = true })

    if not postLoginScheduled and C_Timer and type(C_Timer.After) == "function" then
        postLoginScheduled = true
        -- One-shot post-login pass to catch groups created by addons whose PLAYER_LOGIN ran after ours.
        C_Timer.After(0, function()
            postLoginScheduled = false
            if MCC:IsEnabled() then
                MCC:InstallHook()
                MCC:Apply({ silent = true, skipUnchanged = true })
            end
        end)
    end
end

eventFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        local act = pendingAction
        pendingAction = nil
        if act then
            local runAct = execActionBuf
            runAct.reset = act.reset
            runAct.silent = act.silent
            runAct.explicit = act.explicit
            runAct.skipUnchanged = act.skipUnchanged
            if runAct.explicit or MCC:IsEnabled() then
                ExecuteApply(runAct, true)
                if ns.RefreshMasqueUI then
                    ns.RefreshMasqueUI(true)
                end
            end
        end
    end
end)
