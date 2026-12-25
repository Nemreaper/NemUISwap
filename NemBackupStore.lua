-- NemBackupStore.lua
-- Account and character backup vault persistence, inspection, and multi-pass restore.
-- Loaded after NemEditModeStore.lua in both Retail and Forever TOCs.

local _, ns = ...
local Core = ns._InstallerCore

local IsPlainString = Core.IsPlainString
local IsAddonLoadedForWrite = Core.IsAddonLoadedForWrite
local IsTalentLoadoutsOptedOut = Core.IsTalentLoadoutsOptedOut
local ShouldProcessAddon = Core.ShouldProcessAddon
local GetInstallerSV = Core.GetInstallerSV
local IsCharacterStoredCVar = Core.IsCharacterStoredCVar
local IsRogue = Core.IsRogue
local ApplyCooldownViewerLayout = Core.ApplyCooldownViewerLayout
local Refuse = Core.Refuse

local Store = {}
ns.BackupStore = Store

local RETIRED_BACKUP_VARS = {
    CooldownManagerProfilesDB = {
        addon = "CooldownManagerProfiles",
        scope = "account",
        model = "flat",
    },
}

local function GetBackupContainer()
    if ns.GetBackupSV then
        local bsv = ns.GetBackupSV()
        if type(bsv) == "table" then
            bsv.backups = bsv.backups or { chars = {} }
            bsv.backups.chars = bsv.backups.chars or {}
            return bsv.backups
        end
    end
    if type(_G.NemUISwapBackupSV) ~= "table" then
        _G.NemUISwapBackupSV = {}
    end
    local bsv = _G.NemUISwapBackupSV
    bsv.backups = bsv.backups or { chars = {} }
    bsv.backups.chars = bsv.backups.chars or {}
    return bsv.backups
end

function ns.GetDisabledBackedUpAddons()
    local b = GetBackupContainer()
    local out = {}
    if type(b) ~= "table" then return out end
    local accVars = (type(b.account) == "table" and type(b.account.vars) == "table") and b.account.vars or nil
    local key = ns.DashKey()
    local charB = (key ~= nil and type(b.chars) == "table") and b.chars[key] or nil
    local charVars = (type(charB) == "table" and type(charB.vars) == "table") and charB.vars or nil
    if not accVars and not charVars then return out end
    local seen = {}
    for addon, payload in pairs(ns.Data.addons or {}) do
        if addon ~= "NemUISwap" and not seen[addon] then
            local hasBackup = false
            if accVars then
                for var in pairs(payload.account or {}) do
                    if accVars[var] ~= nil then
                        hasBackup = true
                        break
                    end
                end
            end
            if not hasBackup and charVars then
                for var in pairs(payload.character or {}) do
                    if charVars[var] ~= nil then
                        hasBackup = true
                        break
                    end
                end
            end
            if hasBackup and not IsAddonLoadedForWrite(addon) then
                seen[addon] = true
                out[#out + 1] = addon
            end
        end
    end
    for var, meta in pairs(RETIRED_BACKUP_VARS) do
        local addon = meta.addon
        if addon and addon ~= "NemUISwap" and not seen[addon] then
            local hasBackup = (meta.scope == "account" and accVars and accVars[var] ~= nil)
                or (meta.scope == "character" and charVars and charVars[var] ~= nil)
            if hasBackup and not IsAddonLoadedForWrite(addon) then
                seen[addon] = true
                out[#out + 1] = addon
            end
        end
    end
    table.sort(out)
    return out
end

local function GetMasqueClassColorPref()
    local prefs = type(ns.GetPrefs) == "function" and ns.GetPrefs() or nil
    if type(prefs) == "table" then
        return prefs.masqueClassColor == true
    end
    local sv = _G.NemUISwapSV
    return type(sv) == "table" and type(sv.prefs) == "table" and sv.prefs.masqueClassColor == true
end

local function SetMasqueClassColorPref(enabled)
    local prefs = type(ns.GetPrefs) == "function" and ns.GetPrefs() or nil
    if type(prefs) ~= "table" then
        if type(_G.NemUISwapSV) ~= "table" then
            _G.NemUISwapSV = {}
        end
        if type(_G.NemUISwapSV.prefs) ~= "table" then
            _G.NemUISwapSV.prefs = {}
        end
        prefs = _G.NemUISwapSV.prefs
    end
    prefs.masqueClassColor = (enabled == true)
    if type(ns.RefreshMasqueUI) == "function" then
        pcall(ns.RefreshMasqueUI)
    end
end

local function FindCharMasqueClassColorBackup(backups)
    if type(backups) ~= "table" or type(backups.chars) ~= "table" then
        return nil
    end
    for _, entry in pairs(backups.chars) do
        if type(entry) == "table" and entry.masqueClassColor ~= nil then
            return entry.masqueClassColor == true
        end
    end
    return nil
end

local function HasMasqueClassColorBackup(backups)
    if type(backups) ~= "table" then
        return false
    end
    if type(backups.account) == "table" and backups.account.masqueClassColor ~= nil then
        return true
    end
    return FindCharMasqueClassColorBackup(backups) ~= nil
end

local function ClearCharMasqueClassColorBackups(backups)
    if type(backups) ~= "table" or type(backups.chars) ~= "table" then
        return
    end
    for _, entry in pairs(backups.chars) do
        if type(entry) == "table" then
            entry.masqueClassColor = nil
        end
    end
end

function ns.BackupAccount(incoming, selectedAddons, options)
    local emBackup, emTypes, emActiveName, emActivePreset
    if incoming then
        emBackup, emTypes, emActiveName, emActivePreset = ns.EditModeStore.BackupEditMode(incoming)
        if emBackup == nil then
            return false, string.format((ns.L and ns.L["Edit Mode layout %s could not be read."]
                or "Edit Mode layout %s could not be read."), tostring(emTypes))
        end
    end
    local backups = GetBackupContainer()
    backups.account = backups.account or {
        at = time(), by = ns.DashKey(), vars = {}, cvars = {}, editMode = {}
    }
    local b = backups.account
    b.vars = b.vars or {}
    b.cvars = b.cvars or {}
    b.editMode = b.editMode or {}
    for addon, payload in pairs(ns.Data.addons or {}) do
        if ShouldProcessAddon(addon, selectedAddons, options) and not IsTalentLoadoutsOptedOut(addon, options) then
            for var, _ in pairs(payload.account or {}) do
                if b.vars[var] == nil then
                    b.vars[var] = ns.DeepCopy(_G[var]) or false
                    if var == "NemUISwapSV" then
                        b.nemUISwapRestored = nil
                    end
                end
                if var == "MasqueDB" and b.masqueClassColor == nil then
                    local priorCharFlag = FindCharMasqueClassColorBackup(backups)
                    if priorCharFlag ~= nil then
                        b.masqueClassColor = priorCharFlag
                    else
                        b.masqueClassColor = GetMasqueClassColorPref()
                    end
                end
            end
        end
    end
    if not options or options.cvars ~= false then
        for name in pairs((ns.Data.meta and ns.Data.meta.cvars) or {}) do
            if b.cvars[name] == nil then
                b.cvars[name] = C_CVar.GetCVar(name) or false
            end
        end
    end
    if options and options.graphicsCVars == true then
        for _, pair in ipairs((ns.Data.meta and ns.Data.meta.graphicsCVars) or {}) do
            local name = type(pair) == "table" and pair[1] or nil
            if type(name) == "string" and b.cvars[name] == nil then
                b.cvars[name] = C_CVar.GetCVar(name) or false
            end
        end
    end
    if options and options.soundCVars == true then
        for _, pair in ipairs((ns.Data.meta and ns.Data.meta.soundCVars) or {}) do
            local name = type(pair) == "table" and pair[1] or nil
            if type(name) == "string" and b.cvars[name] == nil then
                b.cvars[name] = C_CVar.GetCVar(name) or false
            end
        end
    end
    if incoming then
        for name, str in pairs(emBackup) do
            if b.editMode[name] == nil then
                b.editMode[name] = str
                if emTypes[name] ~= nil then
                    b.editModeTypes = b.editModeTypes or {}
                    b.editModeTypes[name] = emTypes[name]
                end
            end
        end
        for name in pairs(incoming) do
            if b.editMode[name] == nil and emBackup[name] == nil then
                b.editModeAdded = b.editModeAdded or {}
                b.editModeAdded[name] = true
            end
        end
        if b.editModeActive == nil then
            b.editModeActive = emActiveName or false
        end
        if b.editModePreset == nil then
            b.editModePreset = emActivePreset or 1
        end
    end
    return true
end

function ns.BackupCharacter(charKey, selectedAddons, options)
    local key = charKey or ns.DashKey()
    if key == nil then return false end
    local backups = GetBackupContainer()
    backups.chars = backups.chars or {}
    backups.chars[key] = backups.chars[key] or { at = time(), vars = {} }
    local b = backups.chars[key]
    b.vars = b.vars or {}
    for addon, payload in pairs(ns.Data.addons or {}) do
        if ShouldProcessAddon(addon, selectedAddons, options) then
            for var, _ in pairs(payload.character or {}) do
                if b.vars[var] == nil then
                    b.vars[var] = ns.DeepCopy(_G[var]) or false
                end
            end
            if payload.account and payload.account.MasqueDB
                and b.masqueClassColor == nil and not HasMasqueClassColorBackup(backups) then
                b.masqueClassColor = GetMasqueClassColorPref()
            end
        end
    end
    if options and options.rogue == true and IsRogue() and b.cdm == nil
        and _G.C_CooldownViewer and _G.C_CooldownViewer.GetLayoutData then
        local ok, data = pcall(_G.C_CooldownViewer.GetLayoutData)
        if ok and IsPlainString(data) then b.cdm = data end
    end
    if b.cvars == nil then
        b.cvars = {
            enableMultiActionBars = C_CVar.GetCVar("enableMultiActionBars") or false,
            AutoPushSpellToActionBar = C_CVar.GetCVar("AutoPushSpellToActionBar") or false,
        }
        for name in pairs((ns.Data.meta and ns.Data.meta.cvars) or {}) do
            if b.cvars[name] == nil and IsCharacterStoredCVar(name) then
                b.cvars[name] = C_CVar.GetCVar(name) or false
            end
        end
        if _G.GetActionBarToggles then
            local ok, b1, b2, b3, b4 = pcall(_G.GetActionBarToggles)
            if ok then
                b.actionBarToggles = { b1 and true or false, b2 and true or false, b3 and true or false, b4 and true or false }
            end
        end
    end
end

local function RestoreVars(vars)
    for var, value in pairs(vars) do
        if var ~= "NemUISwapSV" then
            if value == false then
                _G[var] = nil
            elseif type(_G[var]) == "table" and type(value) == "table" then
                ns.ReplaceContents(_G[var], value)
            else
                _G[var] = ns.DeepCopy(value)
            end
        end
    end
end

function ns.HasBackup()
    local b = GetBackupContainer()
    if not b then return false end
    local key = ns.DashKey()
    return b.account ~= nil or (key ~= nil and b.chars and b.chars[key] ~= nil)
end

function ns.BackupDate()
    local b = GetBackupContainer()
    if not b then return nil end
    local key = ns.DashKey()
    local at = (b.account and b.account.at) or (key ~= nil and b.chars and b.chars[key] and b.chars[key].at)
    return at and date("%Y-%m-%d %H:%M", at) or nil
end

function ns.GetBackupSummary()
    local b = GetBackupContainer()
    local key = ns.DashKey()
    local acc = b and b.account
    local ch = (key ~= nil and b and b.chars) and b.chars[key] or nil
    local hasBackup = (acc ~= nil) or (ch ~= nil)
    local addonCount = 0
    local counted = {}
    local accVars = acc and type(acc.vars) == "table" and acc.vars or nil
    local charVars = ch and type(ch.vars) == "table" and ch.vars or nil
    for addon, payload in pairs(ns.Data.addons or {}) do
        if not counted[addon] then
            local found = false
            if accVars then
                for var in pairs(payload.account or {}) do
                    if accVars[var] ~= nil then found = true break end
                end
            end
            if not found and charVars then
                for var in pairs(payload.character or {}) do
                    if charVars[var] ~= nil then found = true break end
                end
            end
            if found then
                counted[addon] = true
                addonCount = addonCount + 1
            end
        end
    end
    for var, meta in pairs(RETIRED_BACKUP_VARS) do
        local addon = meta.addon
        if addon and not counted[addon] then
            local found = (meta.scope == "account" and accVars and accVars[var] ~= nil)
                or (meta.scope == "character" and charVars and charVars[var] ~= nil)
            if found then
                counted[addon] = true
                addonCount = addonCount + 1
            end
        end
    end
    local hasCVars = ((acc and type(acc.cvars) == "table" and next(acc.cvars) ~= nil)
        or (ch and type(ch.cvars) == "table" and next(ch.cvars) ~= nil)) and true or false
    local hasEditMode = (acc and type(acc.editMode) == "table" and next(acc.editMode) ~= nil) and true or false
    local hasCDM = (ch and ch.cdm ~= nil) and true or false
    local hasTalentLoadouts = (accVars ~= nil and accVars["TalentLoadoutEx"] ~= nil) and true or false
    return {
        hasBackup = hasBackup,
        timestamp = ns.BackupDate(),
        addonCount = addonCount,
        hasCVars = hasCVars,
        hasEditMode = hasEditMode,
        hasCDM = hasCDM,
        hasTalentLoadouts = hasTalentLoadouts,
    }
end

function ns.GetAddonBackupDate(folder)
    if type(folder) ~= "string" or folder == "" then return nil end
    local payload = ns.Data and ns.Data.addons and ns.Data.addons[folder]
    local b = GetBackupContainer()
    if type(b) ~= "table" then return nil end
    local acc = b.account
    local key = ns.DashKey()
    local ch = (key ~= nil and b.chars) and b.chars[key] or nil
    if type(payload) == "table" then
        if type(acc) == "table" and type(acc.vars) == "table" then
            for var in pairs(payload.account or {}) do
                if acc.vars[var] ~= nil then
                    return acc.at and date("%Y-%m-%d %H:%M", acc.at) or nil
                end
            end
        end
        if type(ch) == "table" and type(ch.vars) == "table" then
            for var in pairs(payload.character or {}) do
                if ch.vars[var] ~= nil then
                    return ch.at and date("%Y-%m-%d %H:%M", ch.at) or nil
                end
            end
        end
    end
    for var, meta in pairs(RETIRED_BACKUP_VARS) do
        if meta.addon == folder then
            if meta.scope == "account" and type(acc) == "table" and type(acc.vars) == "table" and acc.vars[var] ~= nil then
                return acc.at and date("%Y-%m-%d %H:%M", acc.at) or nil
            end
            if meta.scope == "character" and type(ch) == "table" and type(ch.vars) == "table" and ch.vars[var] ~= nil then
                return ch.at and date("%Y-%m-%d %H:%M", ch.at) or nil
            end
        end
    end
    return nil
end


local function QueueRestoredFlats(vars, scope)
    if type(vars) ~= "table" or not ns.QueuePendingLogoutFlat then return end
    local queued = {}
    for _, payload in pairs(ns.Data.addons or {}) do
        for var, entry in pairs(payload[scope] or {}) do
            if (entry.model == "flat" or entry.model == "talentloadouts" or entry.model == "myslot") and vars[var] ~= nil then
                ns.QueuePendingLogoutFlat(var, vars[var])
                queued[var] = true
            end
        end
    end
    for var, meta in pairs(RETIRED_BACKUP_VARS) do
        if not queued[var] and meta.scope == scope
            and (meta.model == "flat" or meta.model == "talentloadouts" or meta.model == "myslot")
            and vars[var] ~= nil then
            ns.QueuePendingLogoutFlat(var, vars[var])
            queued[var] = true
        end
    end
end

local function IsVarAddonNotLoaded(var, scope)
    for addon, payload in pairs(ns.Data.addons or {}) do
        if addon ~= "NemUISwap" and type(payload[scope]) == "table" and payload[scope][var] ~= nil then
            if not IsAddonLoadedForWrite(addon) then
                return true, addon
            end
        end
    end
    local retired = RETIRED_BACKUP_VARS[var]
    if retired and retired.scope == scope and retired.addon and retired.addon ~= "NemUISwap" then
        if not IsAddonLoadedForWrite(retired.addon) then
            return true, retired.addon
        end
    end
    return false, nil
end

function ns.Restore()
    if ns.IsSourceAccount() then
        return Refuse(ns.L and ns.L["Source account: install disabled."] or "Source account: install disabled.")
    end
    if InCombatLockdown() then
        return Refuse(ns.L and ns.L["Leave combat first."] or "Leave combat first.")
    end
    local b = GetBackupContainer()
    local key = ns.DashKey()
    if not b or (b.account == nil and not (key ~= nil and b.chars and b.chars[key])) then
        return Refuse(ns.L and ns.L["No backup found to restore."] or "No backup found to restore.")
    end
    if ns.ClearPendingLogoutFlats then
        ns.ClearPendingLogoutFlats()
    end
    ns.ClearAddonStatusCache()
    local restoredAccount = false
    local shouldRestoreNemUISwapAccount = false
    local restoredMasqueClassColor = false
    local backedNemUISwapSV = nil
    local keptNotLoadedAddons = {}
    local keptNotLoadedSeen = {}
    if b.account then
        restoredAccount = true
        shouldRestoreNemUISwapAccount = (b.account.nemUISwapRestored ~= true)
        local accountVars = b.account.vars or {}
        if shouldRestoreNemUISwapAccount and type(accountVars.NemUISwapSV) == "table" then
            backedNemUISwapSV = accountVars.NemUISwapSV
        end
        local restorableVars = {}
        local keptAccountVars = {}
        for var, val in pairs(accountVars) do
            local notLoaded, ownerAddon = IsVarAddonNotLoaded(var, "account")
            if notLoaded then
                keptAccountVars[var] = val
                if ownerAddon and not keptNotLoadedSeen[ownerAddon] then
                    keptNotLoadedSeen[ownerAddon] = true
                    keptNotLoadedAddons[#keptNotLoadedAddons + 1] = ownerAddon
                end
            else
                restorableVars[var] = val
            end
        end
        RestoreVars(restorableVars)
        QueueRestoredFlats(restorableVars, "account")
        if b.account.masqueClassColor ~= nil and not keptAccountVars["MasqueDB"] then
            SetMasqueClassColorPref(b.account.masqueClassColor == true)
            restoredMasqueClassColor = true
            ClearCharMasqueClassColorBackups(b)
        end
        local accCVars = b.account.cvars or {}
        -- Restore base graphics quality presets first so Blizzard's preset cascade cannot
        -- overwrite the user's restored individual graphics*/raidGraphics* overrides.
        for _, baseKey in ipairs({ "graphicsQuality", "RAIDgraphicsQuality" }) do
            local baseVal = accCVars[baseKey]
            if baseVal ~= nil and baseVal ~= false then
                pcall(C_CVar.SetCVar, baseKey, baseVal)
            end
        end
        for name, value in pairs(accCVars) do
            if value ~= false and name ~= "graphicsQuality" and name ~= "RAIDgraphicsQuality" then
                pcall(C_CVar.SetCVar, name, value)
            end
        end
        local emRestored = true
        if next((ns.Data.meta and ns.Data.meta.editMode) or {})
            or next((ns.Data.meta and ns.Data.meta.editModeCandidates) or {})
            or (type(b.account.editModeAdded) == "table" and next(b.account.editModeAdded) ~= nil) then
            emRestored = ns.EditModeStore.RestoreEditMode(b.account.editMode, b.account.editModeActive,
                b.account.editModePreset, b.account.editModeTypes, b.account.editModeAdded)
        end
        local hasKeptAccount = (next(keptAccountVars) ~= nil)
        if emRestored and not hasKeptAccount then
            b.account = nil
        else
            -- Preserve un-restorable not-loaded addon vars and/or Edit Mode layouts so a later
            -- Restore (once loaded / ready) can put them back without data loss.
            -- Mark nemUISwapRestored = true so follow-up passes never re-run NemUISwapSV
            -- restore/cleanup and wipe already-restored or user-created NemPvE/NemPvP sets.
            b.account = {
                at = b.account.at,
                by = b.account.by,
                vars = keptAccountVars,
                cvars = {},
                nemUISwapRestored = true,
                masqueClassColor = keptAccountVars["MasqueDB"] and b.account.masqueClassColor or nil,
                editMode = (not emRestored) and b.account.editMode or {},
                editModeTypes = (not emRestored) and b.account.editModeTypes or nil,
                editModeAdded = (not emRestored) and b.account.editModeAdded or nil,
                editModeActive = (not emRestored) and b.account.editModeActive or nil,
                editModePreset = (not emRestored) and b.account.editModePreset or nil,
            }
            if not emRestored then
                local notReady = ns.L and ns.L["Edit Mode layouts are not loaded yet."] or "Edit Mode layouts are not loaded yet."
                ns.Log("install", "restore kept the Edit Mode backup: %s", notReady)
                ns.Print("%s", notReady)
                if ns.SetSetupStatus then
                    ns.SetSetupStatus(notReady, "warn")
                end
            end
        end
        local accSV = GetInstallerSV()
        accSV.installed = nil
        accSV.chattynatorAdapted = nil
        accSV.appliedVersions = {}
        accSV.dismissedUpdateFingerprint = nil
        if type(_G.NemUISwapSV) == "table" and type(_G.NemUISwapSV.prefs) == "table" then
            _G.NemUISwapSV.prefs.talentLoadoutsMode = nil
        end
    end
    local c = (key ~= nil and b.chars) and b.chars[key] or nil
    if c then
        local charVars = c.vars or {}
        local restorableCharVars = {}
        local keptCharVars = {}
        for var, val in pairs(charVars) do
            local notLoaded, ownerAddon = IsVarAddonNotLoaded(var, "character")
            if notLoaded then
                keptCharVars[var] = val
                if ownerAddon and not keptNotLoadedSeen[ownerAddon] then
                    keptNotLoadedSeen[ownerAddon] = true
                    keptNotLoadedAddons[#keptNotLoadedAddons + 1] = ownerAddon
                end
            else
                restorableCharVars[var] = val
            end
        end
        RestoreVars(restorableCharVars)
        QueueRestoredFlats(restorableCharVars, "character")
        if not restoredMasqueClassColor and c.masqueClassColor ~= nil then
            SetMasqueClassColorPref(c.masqueClassColor == true)
            ClearCharMasqueClassColorBackups(b)
        end
        for name, value in pairs(c.cvars or {}) do
            if value ~= false then pcall(C_CVar.SetCVar, name, value) end
        end
        if type(c.actionBarToggles) == "table" and _G.SetActionBarToggles then
            pcall(_G.SetActionBarToggles, c.actionBarToggles[1], c.actionBarToggles[2], c.actionBarToggles[3], c.actionBarToggles[4])
            if _G.MultiActionBar_Update then pcall(_G.MultiActionBar_Update) end
        end
        local cdmRestored = true
        if c.cdm ~= nil and _G.C_CooldownViewer and _G.C_CooldownViewer.SetLayoutData then
            local cdmOk, cdmErr = ApplyCooldownViewerLayout(c.cdm)
            if not cdmOk then
                cdmRestored = false
                local msg = string.format(
                    (ns.L and ns.L["Cooldown Manager layout could not be restored (%s); backup kept."]
                        or "Cooldown Manager layout could not be restored (%s); backup kept."),
                    tostring(cdmErr))
                ns.Log("install", "restore kept the Cooldown Manager backup: %s", tostring(cdmErr))
                ns.Print("%s", msg)
                if ns.SetSetupStatus then
                    ns.SetSetupStatus(msg, "warn")
                end
            end
        end
        local hasKeptChar = (next(keptCharVars) ~= nil)
        if cdmRestored and not hasKeptChar then
            b.chars[key] = nil
        else
            b.chars[key] = {
                at = c.at,
                vars = keptCharVars,
                cvars = {},
                cdm = (not cdmRestored) and c.cdm or nil,
            }
        end
    end
    if #keptNotLoadedAddons > 0 then
        table.sort(keptNotLoadedAddons)
        local notLoadedMsg = string.format(
            (ns.L and ns.L["Kept backups for %d addon(s) that are not loaded: %s. Enable or load them and run Restore again."]
                or "Kept backups for %d addon(s) that are not loaded: %s. Enable or load them and run Restore again."),
            #keptNotLoadedAddons, table.concat(keptNotLoadedAddons, ", "))
        ns.Log("install", "restore kept not-loaded addon backups: %s", table.concat(keptNotLoadedAddons, ", "))
        ns.Print("%s", notLoadedMsg)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(notLoadedMsg, "warn")
        end
    end
    local sv = GetInstallerSV()
    sv.pendingInstall = nil
    if key ~= nil and sv.verify then sv.verify[key] = nil end
    local nemKey = ns.NemKey()
    local rootSV = _G.NemUISwapSV
    if type(rootSV) == "table" then
        local backedProfileKeys = backedNemUISwapSV and type(backedNemUISwapSV.profileKeys) == "table"
            and backedNemUISwapSV.profileKeys or nil
        local function RestoreProfileKeyTarget(ck)
            local prev = backedProfileKeys and backedProfileKeys[ck]
            if type(prev) == "string" and prev ~= "" and prev ~= "NemUI"
                and type(rootSV.profiles) == "table" and type(rootSV.profiles[prev]) == "table" then
                return prev
            end
            return "Default"
        end
        if type(rootSV.profiles) == "table" or type(rootSV.profileKeys) == "table" then
            rootSV.profiles = type(rootSV.profiles) == "table" and rootSV.profiles or {}
            if type(rootSV.profiles["Default"]) ~= "table" then
                rootSV.profiles["Default"] = {}
            end
            if type(rootSV.profileKeys) == "table" then
                if shouldRestoreNemUISwapAccount then
                    for ck, pname in pairs(rootSV.profileKeys) do
                        if pname == "NemUI" then
                            rootSV.profileKeys[ck] = RestoreProfileKeyTarget(ck)
                        end
                    end
                elseif not restoredAccount and nemKey and rootSV.profileKeys[nemKey] == "NemUI" then
                    rootSV.profileKeys[nemKey] = RestoreProfileKeyTarget(nemKey)
                end
            end
        end
        if shouldRestoreNemUISwapAccount and type(rootSV._migratedCharProfile) == "table" then
            for ck, pname in pairs(rootSV._migratedCharProfile) do
                if pname == "NemUI" then
                    rootSV._migratedCharProfile[ck] = nil
                end
            end
            if next(rootSV._migratedCharProfile) == nil then
                rootSV._migratedCharProfile = nil
            end
        end
        if shouldRestoreNemUISwapAccount then
            local backedAddonProfiles = backedNemUISwapSV and type(backedNemUISwapSV.addonProfiles) == "table"
                and backedNemUISwapSV.addonProfiles or nil
            local nusEntry = ns.Data and ns.Data.addons and ns.Data.addons.NemUISwap
                and ns.Data.addons.NemUISwap.account and ns.Data.addons.NemUISwap.account.NemUISwapSV
            local addonSets = nusEntry and ((nusEntry.data and nusEntry.data.addonSets) or nusEntry.addonSets)
            if type(addonSets) == "table" then
                for setName in pairs(addonSets) do
                    local priorSet = backedAddonProfiles and backedAddonProfiles[setName]
                    if type(priorSet) == "table" then
                        if type(rootSV.addonProfiles) ~= "table" then
                            rootSV.addonProfiles = {}
                        end
                        rootSV.addonProfiles[setName] = ns.DeepCopy(priorSet)
                    elseif type(rootSV.addonProfiles) == "table" then
                        rootSV.addonProfiles[setName] = nil
                    end
                end
            end
        end
        if type(rootSV.chars) == "table" and key ~= nil and type(rootSV.chars[key]) == "table" then
            rootSV.chars[key].pendingApply = nil
            rootSV.chars[key].pendingSwapToast = nil
            rootSV.chars[key].pendingSwapSummary = nil
            rootSV.chars[key].currentMode = nil
            rootSV.chars[key].swapIncomplete = nil
        end
    end
    local nus = _G.NemUISwap
    if type(nus) == "table" then
        if type(nus.CancelPendingApply) == "function" then
            pcall(nus.CancelPendingApply, nus)
        end
        if type(nus.db) == "table" then
            nus.db.currentMode = nil
            nus.db.swapIncomplete = nil
        end
    end
    if restoredAccount then
        if ns.SetSetupComplete then
            ns.SetSetupComplete(false)
        end
        if ns.SetSkipSetup then
            ns.SetSkipSetup(true)
        end
        if ns.MarkCharacterSeen then
            ns.MarkCharacterSeen()
        end
        if ns.SetOnboardingState then
            ns.SetOnboardingState("dismissed")
        end
    end
    ns.Log("install", "restore complete, reloading")
    ReloadUI()
    return true
end



Store.RETIRED_BACKUP_VARS = RETIRED_BACKUP_VARS
Store.GetBackupContainer = GetBackupContainer
Store.GetMasqueClassColorPref = GetMasqueClassColorPref
Store.SetMasqueClassColorPref = SetMasqueClassColorPref
Store.FindCharMasqueClassColorBackup = FindCharMasqueClassColorBackup
Store.HasMasqueClassColorBackup = HasMasqueClassColorBackup
Store.ClearCharMasqueClassColorBackups = ClearCharMasqueClassColorBackups
Store.RestoreVars = RestoreVars
Store.QueueRestoredFlats = QueueRestoredFlats
Store.IsVarAddonNotLoaded = IsVarAddonNotLoaded
