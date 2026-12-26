local _, ns = ...

ns.Data = ns.Data or { addons = {} }
ns.Installer = ns.Installer or {}

-- Logging, diagnostics, and character identity live in NemRuntime.lua (loaded first).
local ANCHOR_MATCH_EPSILON = 0.1 + 1e-6
local function IsPlainString(v)
    return ns.PlainString(v) ~= nil
end

local function IsTalentLoadoutsAddon(addon)
    local payload = ns.Data and ns.Data.addons and ns.Data.addons[addon]
    if type(payload) ~= "table" or type(payload.account) ~= "table" then
        return false
    end
    for _, entry in pairs(payload.account) do
        if type(entry) == "table" and entry.model == "talentloadouts" then
            return true
        end
    end
    return false
end

local function ResolveTalentLoadoutsMode(options)
    if ns.IsForeverClient() then return "optout" end
    local m = type(options) == "table" and options.talentLoadoutsMode or nil
    if m == "additive" or m == "overwrite" then
        return m
    end
    return "optout"
end

local function IsTalentLoadoutsOptedOut(addon, options)
    return IsTalentLoadoutsAddon(addon) and ResolveTalentLoadoutsMode(options) == "optout"
end

function ns.IsSourceAccount()
    local key = ns.DashKey()
    if ns.Data and ns.Data.meta and ns.Data.meta.lockout then
        for _, k in ipairs(ns.Data.meta.lockout) do
            if k == key then return true end
        end
    end
    return false
end

-- ============================================================
-- Table Helpers
-- ============================================================
local PLACEHOLDERS

-- "Name-Realm", or nil while either part is unreadable. Forever replaces it for regional names.
function ns.CharDash()
    local name, realm = UnitFullName("player")
    if not IsPlainString(realm) then realm = GetRealmName() end
    if IsPlainString(name) and IsPlainString(realm) then return name .. "-" .. realm end
    return nil
end

local function GetPlaceholders()
    if PLACEHOLDERS then return PLACEHOLDERS end
    local ace = ns.AceKey()
    local dash = ns.CharDash()
    local map = {}
    if IsPlainString(ace) then map["{{CHAR_ACE}}"] = ace end
    if IsPlainString(dash) then map["{{CHAR_DASH}}"] = dash end
    if map["{{CHAR_ACE}}"] and map["{{CHAR_DASH}}"] then
        PLACEHOLDERS = map
    end
    return map
end

local function Resolve(v, map)
    if type(v) == "string" then
        return map[v] or v
    end
    return v
end

local function MaterializeWith(value, map)
    if type(value) ~= "table" then return Resolve(value, map) end
    local out = {}
    for k, v in pairs(value) do
        out[Resolve(k, map)] = MaterializeWith(v, map)
    end
    return out
end

function ns.Materialize(value)
    return MaterializeWith(value, GetPlaceholders())
end

function ns.DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = ns.DeepCopy(v) end
    return out
end

function ns.ReplaceContents(target, source)
    wipe(target)
    for k, v in pairs(source) do target[k] = ns.DeepCopy(v) end
    return target
end

local function Equal(a, b)
    if type(a) == "number" and type(b) == "number" then
        return math.abs(a - b) <= 1e-4 * math.max(1, math.abs(a))
    end
    return a == b
end

function ns.CountDifferences(expected, actual, limit)
    limit = limit or 50
    local diffs = 0
    local function walk(e, a)
        if diffs >= limit then return end
        if type(e) == "table" then
            if type(a) ~= "table" then diffs = diffs + 1 return end
            -- The owning addon migrated this table past the snapshot's schema (e.g. Platynator
            -- designs 26 -> 27 or migration 9 -> 14). Its contents are the addon's now, not an install failure.
            if type(e.version) == "number" and type(a.version) == "number" and a.version > e.version then
                return
            end
            if type(e.migration) == "number" and type(a.migration) == "number" and a.migration > e.migration then
                return
            end
            for k, v in pairs(e) do walk(v, a[k]) end
        elseif not Equal(e, a) then
            diffs = diffs + 1
        end
    end
    walk(expected, actual)
    return diffs
end

-- ============================================================
-- Addon State & Status
-- ============================================================
function ns.AddonState(folder)
    if C_AddOns.IsAddOnLoaded(folder) then return "loaded" end
    local _, _, _, loadable, reason = C_AddOns.GetAddOnInfo(folder)
    if reason == "MISSING" then return "missing" end
    if reason == "INTERFACE_VERSION" then return "out_of_date" end
    if reason == "DEMAND_LOADED" or loadable then return "loaded" end
    if C_AddOns.IsAddOnLoadOnDemand and C_AddOns.IsAddOnLoadOnDemand(folder) then
        local ok, state = pcall(C_AddOns.GetAddOnEnableState, folder, nil)
        if ok and (state or 0) > 0 then return "loaded" end
    end
    return "disabled"
end

local function IsAddonLoadedForWrite(addon)
    if addon == "NemUISwap" then return true end
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(addon) == true
end

local function GetInstallerSV()
    if type(NemUISwapSV) ~= "table" then NemUISwapSV = {} end
    local sv = NemUISwapSV
    if type(sv.installer) ~= "table" then
        sv.installer = {
            verify = {},
            selected = {},
            appliedVersions = {},
        }
    end
    sv.installer.verify = sv.installer.verify or {}
    sv.installer.selected = sv.installer.selected or {}
    sv.installer.appliedVersions = sv.installer.appliedVersions or {}
    if type(sv.installer.installed) == "table"
        and not sv.installer.installed.version
        and sv.installer.installed.account ~= true then
        sv.installer.installed = nil
    end
    ns.sv = sv.installer
    return sv.installer
end

local PENDING_INSTALL_TTL = 600

function ns.GetPendingInstall()
    local sv = ns.sv or GetInstallerSV()
    if type(sv) ~= "table" or type(sv.pendingInstall) ~= "table" then
        return nil
    end
    local pending = sv.pendingInstall
    local key = ns.DashKey()
    if key == nil then return nil end
    if pending.by ~= key
        or type(pending.at) ~= "number"
        or (time() - pending.at) > PENDING_INSTALL_TTL then
        sv.pendingInstall = nil
        return nil
    end
    return pending
end

function ns.ClearPendingInstall()
    local sv = ns.sv or GetInstallerSV()
    if type(sv) == "table" then
        sv.pendingInstall = nil
    end
end

function ns.ConsumePendingInstall()
    local pending = ns.GetPendingInstall()
    ns.ClearPendingInstall()
    return pending
end



function ns.GetProfileSnapshotVersion(folder)
    local payload = ns.Data and ns.Data.addons and ns.Data.addons[folder]
    if not payload then return nil end
    local meta = ns.Data.meta
    if type(meta) == "table" and type(meta.profileVersions) == "table" and meta.profileVersions[folder] ~= nil then
        return meta.profileVersions[folder]
    end
    if payload.version ~= nil then
        return payload.version
    end
    return type(meta) == "table" and meta.version or nil
end

function ns.GetAppliedProfileVersion(folder)
    if not (ns.Data and ns.Data.addons and ns.Data.addons[folder]) then return nil end
    local sv = ns.sv or (_G.NemUISwapSV and _G.NemUISwapSV.installer)
    if type(sv) ~= "table" then return nil end
    if type(sv.appliedVersions) == "table" and sv.appliedVersions[folder] ~= nil then
        return sv.appliedVersions[folder]
    end
    if type(sv.installed) == "table" and type(sv.installed.profileVersions) == "table"
        and sv.installed.profileVersions[folder] ~= nil then
        return sv.installed.profileVersions[folder]
    end
    if type(sv.installed) == "table" and sv.installed.version ~= nil then
        local key = ns.DashKey()
        local v = key ~= nil and sv.verify and sv.verify[key] or nil
        if (v and v.selected and v.selected[folder]) or ns.GetAddonStatus(folder) == "applied" then
            return sv.installed.version
        end
    end
    return nil
end

function ns.HasProfileUpdate(folder)
    local snap = ns.GetProfileSnapshotVersion(folder)
    if snap == nil then return false end
    local applied = ns.GetAppliedProfileVersion(folder)
    return applied ~= nil and applied ~= snap
end

function ns.HasTalentLoadoutsUpdate()
    if ns.IsForeverClient() then return false end
    if ns.AddonState("TalentLoadoutsEx") == "missing" then return false end
    local sv = ns.sv or (_G.NemUISwapSV and _G.NemUISwapSV.installer)
    if type(sv) ~= "table" or type(sv.installed) ~= "table" then return false end
    local mode = sv.installed.talentLoadoutsMode
    if mode ~= "additive" and mode ~= "overwrite" then return false end
    return ns.HasProfileUpdate("TalentLoadoutsEx") == true
end

function ns.GetUpdatedProfiles()
    local updated = {}
    local sv = ns.sv or (_G.NemUISwapSV and _G.NemUISwapSV.installer)
    if type(sv) ~= "table" or type(sv.installed) ~= "table" or next(sv.installed) == nil then
        return updated
    end
    local installedAddons = type(sv.installed.addons) == "table" and sv.installed.addons or nil
    local appliedVersions = type(sv.appliedVersions) == "table" and sv.appliedVersions or nil
    for folder in pairs((ns.Data and ns.Data.addons) or {}) do
        if folder ~= "NemUISwap" and ns.AddonState(folder) ~= "missing" then
            if folder == "TalentLoadoutsEx" then
                if ns.HasTalentLoadoutsUpdate() then
                    updated[#updated + 1] = folder
                end
            else
                local wasApplied = (installedAddons and installedAddons[folder] == true)
                    or (appliedVersions and appliedVersions[folder] ~= nil)
                if wasApplied and ns.HasProfileUpdate(folder) then
                    updated[#updated + 1] = folder
                end
            end
        end
    end
    table.sort(updated)
    return updated
end

function ns.GetUpdateFingerprint(folders)
    if type(folders) ~= "table" or #folders == 0 then return "" end
    local sorted = {}
    for i = 1, #folders do
        if type(folders[i]) == "string" and folders[i] ~= "" then
            sorted[#sorted + 1] = folders[i]
        end
    end
    if #sorted == 0 then return "" end
    table.sort(sorted)
    local parts = {}
    for i = 1, #sorted do
        local folder = sorted[i]
        local ver = ns.GetProfileSnapshotVersion(folder)
        parts[i] = folder .. "=" .. tostring(ver or "")
    end
    return table.concat(parts, ";")
end

function ns.ShouldNotifyProfileUpdates()
    local updated = ns.GetUpdatedProfiles()
    if #updated == 0 then return nil end
    local sv = ns.sv or (_G.NemUISwapSV and _G.NemUISwapSV.installer)
    local fp = ns.GetUpdateFingerprint(updated)
    if type(sv) == "table" and sv.dismissedUpdateFingerprint == fp then
        return nil
    end
    return updated
end

function ns.DismissProfileUpdates()
    local sv = ns.sv or GetInstallerSV()
    local updated = ns.GetUpdatedProfiles()
    local fp = ns.GetUpdateFingerprint(updated)
    if type(sv) == "table" and fp ~= "" then
        sv.dismissedUpdateFingerprint = fp
    end
end



local function IsAddonRecordedInstalled(sv, folder)
    if type(sv) ~= "table" or type(sv.installed) ~= "table" or not sv.installed.version then
        return false
    end
    if type(sv.installed.addons) == "table" then
        return sv.installed.addons[folder] == true
    end
    if type(sv.installed.profileVersions) == "table" and sv.installed.profileVersions[folder] ~= nil then
        return true
    end
    return false
end

local addonStatusCache = {}

function ns.ClearAddonStatusCache()
    wipe(addonStatusCache)
end

function ns.GetAddonStatus(folder, dbName)
    local state = ns.AddonState(folder)
    if state == "missing" then return "missing" end

    local payload = ns.Data.addons and ns.Data.addons[folder]
    if not payload then
        -- Recommendation-only addons (no shipped profile)
        if state == "disabled" or state == "out_of_date" then return "unconfigured" end
        return "applied"
    end

    local sv = ns.sv or (NemUISwapSV and NemUISwapSV.installer)
    local key = ns.DashKey()
    local v = key ~= nil and sv and sv.verify and sv.verify[key] or nil

    if v and not v.pending then
        if v.failed and (v.failed[folder] or 0) > 0 then
            return "unconfigured"
        end
        if v.unknown and (v.unknown[folder] or 0) > 0 then
            return "unknown"
        end
        if v.selected and v.selected[folder] and IsAddonRecordedInstalled(sv, folder) then
            return "applied"
        end
    end

    if not IsAddonRecordedInstalled(sv, folder) then
        return "unconfigured"
    end

    local savedSelected = (v and v.selected) or (key ~= nil and sv and sv.selected and sv.selected[key]) or nil
    local tlxMode = type(sv) == "table" and type(sv.installed) == "table" and sv.installed.talentLoadoutsMode or nil
    local cached = addonStatusCache[folder]
    if cached
        and cached.state == state
        and cached.key == key
        and cached.installed == (sv and sv.installed)
        and cached.verify == v
        and cached.selected == savedSelected
        and cached.tlxMode == tlxMode then
        return cached.status
    end

    local savedOptions = v and v.options
    if tlxMode then
        if type(savedOptions) ~= "table" then
            savedOptions = { talentLoadoutsMode = tlxMode }
        elseif savedOptions.talentLoadoutsMode == nil then
            savedOptions = ns.DeepCopy(savedOptions)
            savedOptions.talentLoadoutsMode = tlxMode
        end
    end
    local hasData, hasUnknown = false, false
    local result = "applied"
    for _, scope in ipairs({ "account", "character" }) do
        for var, entry in pairs(payload[scope] or {}) do
            local w = ns.Writers and ns.Writers[entry.model]
            if w and w.expect and entry.verify ~= false then
                if not _G[var] then
                    result = "unconfigured"
                    break
                end
                local ok, expected, actual, isUnknown = pcall(w.expect, var, ns.Materialize(entry.data), savedSelected, savedOptions)
                if not ok or isUnknown or expected == nil then
                    hasUnknown = true
                else
                    hasData = true
                    local diffs = ns.CountDifferences(expected, actual, 1)
                    if diffs > 0 then
                        result = "unconfigured"
                        break
                    end
                end
            end
        end
        if result == "unconfigured" then break end
    end

    if result ~= "unconfigured" then
        if hasUnknown then
            result = "unknown"
        elseif hasData then
            result = "applied"
        end
    end

    addonStatusCache[folder] = {
        status = result,
        state = state,
        key = key,
        installed = sv and sv.installed,
        verify = v,
        selected = savedSelected,
        tlxMode = tlxMode,
    }
    return result
end

-- ============================================================
-- Zero-Blocker Gate
-- ============================================================
function ns.CanRun()
    if ns.IsSourceAccount() then
        return false, (ns.L and ns.L["Source account: install disabled."] or "Source account: install disabled.")
    end
    if InCombatLockdown() then
        return false, (ns.L and ns.L["Leave combat first."] or "Leave combat first.")
    end
    return true
end


local function ShouldProcessAddon(addon, selectedAddons, options)
    if addon == "NemUISwap" then
        if type(options) == "table" and options.profileUpdateOnly == true then
            return (selectedAddons and selectedAddons["NemUISwap"] == true) and true or false
        end
        return true
    end
    if selectedAddons and not selectedAddons[addon] then return false end
    return IsAddonLoadedForWrite(addon)
end


local FALLBACK_CHAR_CVARS = {
    enableMultiActionBars = true,
    AutoPushSpellToActionBar = true,
}

local function IsCharacterStoredCVar(name)
    if C_CVar and type(C_CVar.GetCVarInfo) == "function" then
        local ok, _, _, _, isStoredServerCharacter = pcall(C_CVar.GetCVarInfo, name)
        return ok and isStoredServerCharacter == true
    end
    return FALLBACK_CHAR_CVARS[name] == true
end

local function IsRogue()
    return ns.PlayerClass() == (ns.Data.meta and ns.Data.meta.sourceClass)
end

local function ApplyCooldownViewerLayout(data)
    if InCombatLockdown and InCombatLockdown() then
        return false, "in combat"
    end
    if not IsPlainString(data) then
        return false, "layout data unreadable"
    end
    local cv = _G.C_CooldownViewer
    if not (cv and cv.SetLayoutData) then
        return false, "Cooldown Viewer API unavailable"
    end
    if type(cv.IsCooldownViewerAvailable) == "function" then
        local availOk, isAvailable, failureReason = pcall(cv.IsCooldownViewerAvailable)
        if not availOk then
            return false, tostring(isAvailable)
        end
        if isAvailable == false then
            return false, tostring(failureReason or "Cooldown Viewer unavailable")
        end
    end
    -- Pass 1 arg only: stays compatible with 12.1.7 and keeps 12.2+ autoReload=false (so
    -- COOLDOWN_VIEWER_DATA_SAVED skips CooldownViewerSettings:LoadCooldownSettings before our ReloadUI).
    local ok, err = pcall(cv.SetLayoutData, data)
    if not ok then
        return false, tostring(err)
    end
    return true
end


-- ============================================================
-- Writers Execution
-- ============================================================
function ns.WriteAccount(selectedAddons, options)
    local failedAddons = {}
    for addon, payload in pairs(ns.Data.addons or {}) do
        if ShouldProcessAddon(addon, selectedAddons, options) and not IsTalentLoadoutsOptedOut(addon, options) then
            for var, entry in pairs(payload.account or {}) do
                local w = ns.Writers and ns.Writers[entry.model]
                if w and w.account then
                    local ok, err = pcall(w.account, var, ns.Materialize(entry.data), entry, selectedAddons, options)
                    ns.Log("install", "%s %s account %s", addon, var, ok and "ok" or tostring(err))
                    if not ok then
                        failedAddons[addon] = tostring(err)
                    end
                end
            end
        end
    end
    if not options or options.cvars ~= false then
        for name, value in pairs((ns.Data.meta and ns.Data.meta.cvars) or {}) do
            local ok = pcall(C_CVar.SetCVar, name, value)
            if not ok then ns.Log("install", "cvar %s refused", name) end
        end
    end
    if options and options.graphicsCVars == true then
        -- Apply in exact ordered sequence (graphicsQuality before individual graphics* overrides,
        -- RAIDgraphicsQuality before raidGraphics* overrides); never call RestartGx().
        for _, pair in ipairs((ns.Data.meta and ns.Data.meta.graphicsCVars) or {}) do
            if type(pair) == "table" and type(pair[1]) == "string" then
                local ok = pcall(C_CVar.SetCVar, pair[1], pair[2])
                if not ok then ns.Log("install", "graphics cvar %s refused", pair[1]) end
            end
        end
    end
    if options and options.soundCVars == true then
        for _, pair in ipairs((ns.Data.meta and ns.Data.meta.soundCVars) or {}) do
            if type(pair) == "table" and type(pair[1]) == "string" then
                local ok = pcall(C_CVar.SetCVar, pair[1], pair[2])
                if not ok then ns.Log("install", "sound cvar %s refused", pair[1]) end
            end
        end
    end
    return failedAddons
end

function ns.WriteCharacter(charKey, selectedAddons, options)
    for addon, payload in pairs(ns.Data.addons or {}) do
        if ShouldProcessAddon(addon, selectedAddons, options) then
            for var, entry in pairs(payload.character or {}) do
                local w = ns.Writers and ns.Writers[entry.model]
                local write = w and (w.character or w.account)
                if write then
                    local ok, err = pcall(write, var, ns.Materialize(entry.data), entry, selectedAddons, options)
                    ns.Log("install", "%s %s character %s", addon, var, ok and "ok" or tostring(err))
                end
            end
            for var, entry in pairs(payload.account or {}) do
                local w = ns.Writers and ns.Writers[entry.model]
                if w and w.character then
                    local ok, err = pcall(w.character, var, ns.Materialize(entry.data), entry, selectedAddons, options)
                    ns.Log("install", "%s %s character %s", addon, var, ok and "ok" or tostring(err))
                end
            end
        end
    end
    if not options or options.cvars ~= false then
        for name, value in pairs((ns.Data.meta and ns.Data.meta.cvars) or {}) do
            if IsCharacterStoredCVar(name) then
                local ok = pcall(C_CVar.SetCVar, name, value)
                if not ok then ns.Log("install", "char cvar %s refused", name) end
            end
        end
        if _G.SetActionBarToggles then
            pcall(_G.SetActionBarToggles, true, true, true, true)
        end
        if _G.MultiActionBar_Update then
            pcall(_G.MultiActionBar_Update)
        end
    end
    if options and options.rogue == true and IsRogue() then
        for addon, parts in pairs((ns.Data.meta and ns.Data.meta.rogue) or {}) do
            if type(parts) == "table" and ns.RogueWriters and ns.RogueWriters[addon]
                and ShouldProcessAddon(addon, selectedAddons) then
                for var, part in pairs(parts) do
                    pcall(ns.RogueWriters[addon], var, ns.Materialize(part))
                end
            end
        end
        local cdm = ns.Data.meta and ns.Data.meta.rogue and ns.Data.meta.rogue._blizzardCooldownManager
        if cdm and _G.C_CooldownViewer and _G.C_CooldownViewer.SetLayoutData then
            local ok, err = ApplyCooldownViewerLayout(cdm)
            ns.Log("install", "cooldown manager layout %s", ok and "ok" or tostring(err))
            if not ok then
                local msg = string.format(
                    (ns.L and ns.L["Cooldown Manager layout could not be applied (%s)."]
                        or "Cooldown Manager layout could not be applied (%s)."),
                    tostring(err))
                local sv = ns.sv or GetInstallerSV()
                sv.lastInstallNotice = sv.lastInstallNotice and (sv.lastInstallNotice .. "; " .. msg) or msg
            end
        end
    else
        ns.Log("install", "class %s: rogue-only settings skipped", tostring(ns.PlayerClass()))
    end
end

-- ============================================================
-- Native Handoff
-- ============================================================
function ns.HandOff(targetMode)
    if targetMode == false or targetMode == "reload" then
        if ReloadUI then
            ReloadUI()
        end
        return true
    end
    targetMode = targetMode or "pve"
    if ns.NUS and ns.NUS.InitDB then
        pcall(function() ns.NUS:InitDB() end)
    end
    if (targetMode == "pve" or targetMode == "pvp") and ns.NUS and ns.NUS.ApplyMode then
        local callOk, applied, why = pcall(function() return ns.NUS:ApplyMode(targetMode, true) end)
        if callOk and applied == true then
            return true
        end
        local reason
        if not callOk then
            reason = string.format(
                (ns.L and ns.L["Mode handoff to %s errored (%s); reloading UI to finish install."]
                    or "Mode handoff to %s errored (%s); reloading UI to finish install."),
                targetMode:upper(), tostring(applied))
        elseif type(why) == "string" and why ~= "" then
            reason = why
        else
            reason = string.format(
                (ns.L and ns.L["Mode handoff to %s did not reload; reloading UI to finish install."]
                    or "Mode handoff to %s did not reload; reloading UI to finish install."),
                targetMode:upper())
        end
        local sv = ns.sv or GetInstallerSV()
        sv.lastInstallNotice = reason
        ns.Log("install", "handoff fallback: %s", reason)
        ns.Print("%s", reason)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(reason, "warn")
        end
        if ReloadUI then
            ReloadUI()
        end
        return false, reason
    end
    if SlashCmdList and SlashCmdList.NEMPVE and targetMode == "pve" then
        SlashCmdList.NEMPVE("")
    elseif SlashCmdList and SlashCmdList.NEMPVP and targetMode == "pvp" then
        SlashCmdList.NEMPVP("")
    elseif ReloadUI then
        ReloadUI()
    end
    return true
end

-- ============================================================
-- Public Actions: Install, ApplyCharacter, Restore
-- ============================================================
local function Refuse(reason)
    local msg = tostring(reason or "Action refused.")
    ns.Log("install", "refused: %s", msg)
    ns.Print("%s", msg)
    if ns.SetSetupStatus then
        ns.SetSetupStatus(msg, "error")
    end
    return false, msg
end

local function CollectTransitiveDeps(folder)
    local mgr = ns.NemAddonManager
    if type(mgr) == "table" and type(mgr.GetTransitiveDependencies) == "function" then
        return mgr:GetTransitiveDependencies(folder)
    end
    return {}
end

local function IsAddonEnableable(dep)
    if C_AddOns.IsAddOnLoaded(dep) then return true, false end
    local _, _, _, depLoadable, depReason = C_AddOns.GetAddOnInfo(dep)
    if depReason == "MISSING" then return false, false end
    if depReason == nil or depReason == "DISABLED" or depReason == "DEP_DISABLED"
        or depReason == "DEMAND_LOADED" or depLoadable then
        local enabled = (depLoadable == true and depReason ~= "DISABLED" and depReason ~= "DEP_DISABLED")
        if C_AddOns.GetAddOnEnableState then
            local okSt, st = pcall(C_AddOns.GetAddOnEnableState, dep, nil)
            if okSt and type(st) == "number" then
                enabled = st > 0
            end
        end
        return true, (not enabled or depReason == "DISABLED" or depReason == "DEP_DISABLED")
    end
    return false, false
end

local function DepsWillBeEnabled(folder)
    local deps = CollectTransitiveDeps(folder)
    if #deps == 0 then
        return false
    end
    for _, dep in ipairs(deps) do
        local ok = IsAddonEnableable(dep)
        if not ok then
            return false
        end
    end
    return true
end



-- ============================================================
-- Exact-Match SavedVariables Anchor Migrations (A1/A3/A4)
-- ============================================================
local function IsPackInstalledForSVMigration(sv)
    if type(sv) ~= "table" or type(sv.installed) ~= "table" then return false end
    if sv.installed.account == false then return false end
    return sv.installed.account == true or sv.installed.version ~= nil
end

local function WalkPathTable(root, path)
    local cur = root
    if type(cur) ~= "table" or type(path) ~= "table" then return nil end
    for i = 1, #path do
        cur = cur[path[i]]
        if type(cur) ~= "table" then return nil end
    end
    return cur
end

local function WalkPathValue(root, path)
    local cur = root
    if type(cur) ~= "table" or type(path) ~= "table" or #path == 0 then return nil end
    for i = 1, #path do
        if type(cur) ~= "table" then return nil end
        cur = cur[path[i]]
    end
    return cur
end

local function SVAnchorConditionMatches(root, cond)
    if cond == nil then return true end
    if type(cond) ~= "table" or type(cond.path) ~= "table" then return false end
    return WalkPathValue(root, cond.path) == cond.equals
end

local function SVAnchorMatchesOld(node, kind, old)
    if type(node) ~= "table" or type(old) ~= "table" then return false end
    if kind == "point_array" then
        local rel = node[2] or "UIParent"
        return node[1] == old[1]
            and rel == old[2]
            and node[3] == old[3]
            and type(node[4]) == "number"
            and type(node[5]) == "number"
            and math.abs(node[4] - old[4]) <= ANCHOR_MATCH_EPSILON
            and math.abs(node[5] - old[5]) <= ANCHOR_MATCH_EPSILON
    elseif kind == "eqol_anchor" then
        local rel = node.relativeFrame or "UIParent"
        return node.point == old.point
            and rel == old.relativeFrame
            and node.relativePoint == old.relativePoint
            and type(node.x) == "number"
            and type(node.y) == "number"
            and math.abs(node.x - old.x) <= ANCHOR_MATCH_EPSILON
            and math.abs(node.y - old.y) <= ANCHOR_MATCH_EPSILON
    elseif kind == "miniauras_module" then
        local rel = node.RelativeTo or "UIParent"
        local off = node.Offset
        return node.Point == old.Point
            and rel == old.RelativeTo
            and node.RelativePoint == old.RelativePoint
            and type(off) == "table"
            and type(off.X) == "number"
            and type(off.Y) == "number"
            and math.abs(off.X - old.X) <= ANCHOR_MATCH_EPSILON
            and math.abs(off.Y - old.Y) <= ANCHOR_MATCH_EPSILON
    end
    return false
end

local function ApplySVAnchorNew(node, kind, newVal)
    if type(node) ~= "table" or type(newVal) ~= "table" then return false end
    if kind == "point_array" then
        node[1] = newVal[1]
        node[2] = newVal[2]
        node[3] = newVal[3]
        node[4] = newVal[4]
        node[5] = newVal[5]
        return true
    elseif kind == "eqol_anchor" then
        node.point = newVal.point
        node.relativeFrame = newVal.relativeFrame
        node.relativePoint = newVal.relativePoint
        node.x = newVal.x
        node.y = newVal.y
        return true
    elseif kind == "miniauras_module" then
        node.Point = newVal.Point
        node.RelativeTo = newVal.RelativeTo
        node.RelativePoint = newVal.RelativePoint
        if type(node.Offset) ~= "table" then node.Offset = {} end
        node.Offset.X = newVal.X
        node.Offset.Y = newVal.Y
        return true
    end
    return false
end

function ns.ApplySVAnchorMigrationRecord(rec)
    if type(rec) ~= "table" or type(rec.var) ~= "string" then return false end
    local root = _G[rec.var]
    if type(root) ~= "table" then return false end
    if rec.when ~= nil and not SVAnchorConditionMatches(root, rec.when) then return false end
    local node = WalkPathTable(root, rec.path)
    if not node then return false end
    if not SVAnchorMatchesOld(node, rec.kind, rec.old) then return false end
    return ApplySVAnchorNew(node, rec.kind, rec.new)
end

local function StampSVAnchorMigrationVersion(sv, migVer)
    if migVer == nil or type(sv) ~= "table" then return end
    sv.svAnchorMigrationVersion = migVer
    if type(sv.installed) == "table" then
        sv.installed.svAnchorMigrationVersion = migVer
    end
end

function ns.MigrateExistingSVAnchors(migrations, migrationVersion)
    if ns.IsForeverClient and ns.IsForeverClient() then return 0, "forever" end
    if ns.IsSourceAccount and ns.IsSourceAccount() then return 0, "source account" end
    local meta = ns.Data and ns.Data.meta or {}
    migrations = migrations or meta.svAnchorMigrations
    if type(migrations) ~= "table" or #migrations == 0 then
        return 0, "no_migrations"
    end
    local sv = ns.sv or GetInstallerSV()
    if not IsPackInstalledForSVMigration(sv) then
        return 0, "not_installed"
    end
    local migVer = migrationVersion or meta.svAnchorMigrationVersion or meta.version
    local installedMigVer = type(sv.installed) == "table" and sv.installed.svAnchorMigrationVersion or nil
    if migrationVersion == nil and migVer ~= nil
        and (sv.svAnchorMigrationVersion == migVer or installedMigVer == migVer) then
        return 0, "already_migrated"
    end

    if type(sv.svAnchorMigratedVars) ~= "table" then sv.svAnchorMigratedVars = {} end
    local verKey = tostring(migVer or "default")
    if type(sv.svAnchorMigratedVars[verKey]) ~= "table" then
        sv.svAnchorMigratedVars[verKey] = {}
    end
    local doneVars = sv.svAnchorMigratedVars[verKey]

    local byVar = {}
    local varOrder = {}
    for _, rec in ipairs(migrations) do
        if type(rec) == "table" and type(rec.var) == "string" and rec.var ~= "" then
            if not byVar[rec.var] then
                byVar[rec.var] = {}
                varOrder[#varOrder + 1] = rec.var
            end
            byVar[rec.var][#byVar[rec.var] + 1] = rec
        end
    end

    local totalChanged = 0
    local anyUnloaded = false
    for _, var in ipairs(varOrder) do
        if not doneVars[var] then
            if type(_G[var]) ~= "table" then
                anyUnloaded = true
            else
                for _, rec in ipairs(byVar[var]) do
                    if ns.ApplySVAnchorMigrationRecord(rec) then
                        totalChanged = totalChanged + 1
                        -- Exact-match PLAYER_LOGOUT safety net: if Chattynator OnSizeChanged
                        -- calls SavePosition() and reverts the SV back to old before logout,
                        -- re-apply new at PLAYER_LOGOUT while preserving any user-moved position.
                        if ns.QueuePendingLogoutAnchorPatch then
                            ns.QueuePendingLogoutAnchorPatch(rec)
                        end
                    end
                end
                doneVars[var] = true
            end
        end
    end

    if not anyUnloaded then
        StampSVAnchorMigrationVersion(sv, migVer)
        sv.svAnchorMigratedVars[verKey] = nil
        if next(sv.svAnchorMigratedVars) == nil then
            sv.svAnchorMigratedVars = nil
        end
    end
    if totalChanged > 0 then
        ns.Log("install", "SV anchor migration updated %d anchor(s) (complete=%s)",
            totalChanged, tostring(not anyUnloaded))
    end
    return totalChanged, anyUnloaded and "partial_unloaded" or nil
end
ns.MigrateInstalledSVAnchors = ns.MigrateExistingSVAnchors

function ns.Install(selectedAddons, options, targetMode, installMeta)
    ns.ClearAddonStatusCache()
    local isResumed = type(installMeta) == "table" and installMeta.resumed == true
    local sv = ns.sv or GetInstallerSV()
    -- A resumed install keeps its pending record until it succeeds, so a refusal can be retried
    -- with the same choices.
    if not isResumed then
        sv.pendingInstall = nil
    end

    local ok, why = ns.CanRun()
    if not ok then return Refuse(why) end
    options = options and ns.DeepCopy(options) or { cvars = true, editMode = true, rogue = false }
    if options.rogue == nil then
        options.rogue = false
    end
    if targetMode == nil then
        targetMode = (options.profileUpdateOnly == true) and "reload" or "pve"
    elseif targetMode == false then
        targetMode = "reload"
    end
    if selectedAddons and options.profileUpdateOnly ~= true then
        selectedAddons["NemUISwap"] = true
    end

    local incoming, err
    if options.editMode ~= false and options.profileUpdateOnly ~= true then
        incoming, err = ns.EditModeStore.ImportableLayouts()
        if not incoming then return Refuse(err) end
        local room, msg = ns.EditModeStore.CheckEditModeRoom(incoming)
        if not room then return Refuse(msg) end
    else
        incoming = {}
    end

    local key = ns.DashKey()

    local unloaded = {}
    local unloadedSeen = {}
    local unloadable = {}
    local skippedSet = nil
    local function QueueUnloaded(name)
        if type(name) == "string" and name ~= "" and not unloadedSeen[name] then
            unloadedSeen[name] = true
            unloaded[#unloaded + 1] = name
        end
    end
    for folder in pairs(ns.Data.addons or {}) do
        local isTicked = ((not selectedAddons) or (selectedAddons[folder] == true))
            and not IsTalentLoadoutsOptedOut(folder, options)
        if isTicked and folder ~= "NemUISwap" then
            if not C_AddOns.IsAddOnLoaded(folder) then
                local _, _, _, loadable, reason = C_AddOns.GetAddOnInfo(folder)
                if reason ~= "MISSING" then
                    local isDepDisabledLoadable = (reason == "DEP_DISABLED") and DepsWillBeEnabled(folder)
                    if reason ~= nil and reason ~= "DISABLED" and reason ~= "DEMAND_LOADED"
                        and not loadable and not isDepDisabledLoadable then
                        unloadable[#unloadable + 1] = folder .. " (" .. tostring(reason) .. ")"
                        skippedSet = skippedSet or {}
                        skippedSet[folder] = true
                    else
                        if C_AddOns.IsAddOnLoadOnDemand and C_AddOns.IsAddOnLoadOnDemand(folder) then
                            local okEn, enableState = pcall(C_AddOns.GetAddOnEnableState, folder, nil)
                            if okEn and (enableState or 0) > 0 and C_AddOns.LoadAddOn then
                                pcall(C_AddOns.LoadAddOn, folder)
                            end
                        end
                        if not C_AddOns.IsAddOnLoaded(folder) then
                            QueueUnloaded(folder)
                        end
                    end
                end
            end
            -- Auto-enable transitive required & companion dependencies (e.g. Syndicator for Baganator)
            if not (skippedSet and skippedSet[folder]) and ns.AddonState(folder) ~= "missing" then
                for _, dep in ipairs(CollectTransitiveDeps(folder)) do
                    local okDep, needsEnable = IsAddonEnableable(dep)
                    if okDep and needsEnable and not C_AddOns.IsAddOnLoaded(dep) then
                        QueueUnloaded(dep)
                    end
                end
            end
        end
    end
    table.sort(unloaded)
    table.sort(unloadable)

    if #unloadable > 0 then
        local badMsg = "Skipped unloadable addons: " .. table.concat(unloadable, ", ")
        ns.Log("install", "%s", badMsg)
        ns.Print("%s", badMsg)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(badMsg, "warn")
        end
        sv.lastInstallNotice = badMsg
    end

    if #unloaded > 0 then
        if not isResumed then
            if C_AddOns and C_AddOns.EnableAddOn then
                for _, folder in ipairs(unloaded) do
                    C_AddOns.EnableAddOn(folder, nil)
                    ns.Log("install", "auto-enabled %s", folder)
                end
                if C_AddOns.SaveAddOns then
                    C_AddOns.SaveAddOns()
                end
            end
            sv.pendingInstall = {
                by = key,
                at = time(),
                selected = selectedAddons and ns.DeepCopy(selectedAddons) or nil,
                options = ns.DeepCopy(options),
                targetMode = targetMode,
                reloaded = true,
                enabledAddons = ns.DeepCopy(unloaded),
            }
            local msg = string.format(
                (ns.L and ns.L["Enabling %d disabled addons and reloading to finish install..."]
                    or "Enabling %d disabled addons and reloading to finish install..."),
                #unloaded)
            ns.Log("install", "reloading to load %d addons: %s", #unloaded, table.concat(unloaded, ", "))
            ns.Print("%s", msg)
            if ns.SetSetupStatus then
                ns.SetSetupStatus(msg, "info")
            end
            if ReloadUI then
                ReloadUI()
            end
            return true, "reloading_to_load_addons"
        else
            skippedSet = skippedSet or {}
            for _, folder in ipairs(unloaded) do
                skippedSet[folder] = true
            end
            local skipMsg = "Could not load: " .. table.concat(unloaded, ", ") .. " (skipped)"
            ns.Log("install", "%s", skipMsg)
            ns.Print("%s", skipMsg)
            if ns.SetSetupStatus then
                ns.SetSetupStatus(skipMsg, "warn")
            end
            sv.lastInstallNotice = sv.lastInstallNotice and (sv.lastInstallNotice .. "; " .. skipMsg) or skipMsg
        end
    end

    local effectiveSelected = selectedAddons
    if skippedSet then
        effectiveSelected = {}
        if selectedAddons then
            for folder, val in pairs(selectedAddons) do
                if not skippedSet[folder] then
                    effectiveSelected[folder] = val
                end
            end
        else
            for folder in pairs(ns.Data.addons or {}) do
                if not skippedSet[folder] then
                    effectiveSelected[folder] = true
                end
            end
        end
        for folder in pairs(skippedSet) do
            effectiveSelected[folder] = false
        end
        if options.profileUpdateOnly ~= true then
            effectiveSelected["NemUISwap"] = true
        end
    end

    local backups = ns.BackupStore.GetBackupContainer()
    local hadAccountBackup = backups.account ~= nil
    local hadCharBackup = backups.chars[key] ~= nil
    local backupOk, backupErr = ns.BackupAccount(incoming, effectiveSelected, options)
    if backupOk == false then
        return Refuse(backupErr)
    end
    ns.BackupCharacter(key, effectiveSelected, options)

    -- Edit Mode is the only write that can refuse, so it runs before any saved variable is
    -- touched. A refusal then leaves the addons as they were, and drops the backups this
    -- attempt created so Setup does not offer to restore an install that never happened.
    if next(incoming) then
        local emOk, emErr = ns.EditModeStore.WriteEditMode(incoming)
        if not emOk then
            if not hadAccountBackup then backups.account = nil end
            if not hadCharBackup then backups.chars[key] = nil end
            return Refuse(emErr)
        end
        local migVer = ns.Data and ns.Data.meta and (ns.Data.meta.editModeMigrationVersion or ns.Data.meta.version)
        if migVer ~= nil then
            sv.editModeMigrationVersion = migVer
        end
    end

    local failedWrites = ns.WriteAccount(effectiveSelected, options) or {}
    ns.WriteCharacter(key, effectiveSelected, options)

    if next(failedWrites) ~= nil then
        local failedNames = {}
        for addon in pairs(failedWrites) do
            failedNames[#failedNames + 1] = addon
        end
        table.sort(failedNames)
        local failMsg = "Could not apply settings for: " .. table.concat(failedNames, ", ")
        ns.Log("install", "write failures: %s", failMsg)
        ns.Print("%s", failMsg)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(failMsg, "warn")
        end
        sv.lastInstallNotice = sv.lastInstallNotice and (sv.lastInstallNotice .. "; " .. failMsg) or failMsg
    end

    local prevDismissed = sv.dismissedUpdateFingerprint
    local prevInstalled = type(sv.installed) == "table" and sv.installed or nil
    local prevTlxMode = prevInstalled and prevInstalled.talentLoadoutsMode or nil
    local tlxMode = ResolveTalentLoadoutsMode(options)
    local tlxAppliedThisRun = false
    local installedAddonsMap = {}
    if options.profileUpdateOnly == true and prevInstalled and type(prevInstalled.addons) == "table" then
        for addon, val in pairs(prevInstalled.addons) do
            if val == true then
                installedAddonsMap[addon] = true
            end
        end
    end
    sv.appliedVersions = sv.appliedVersions or {}
    for addon in pairs(ns.Data.addons or {}) do
        if ShouldProcessAddon(addon, effectiveSelected, options)
            and not IsTalentLoadoutsOptedOut(addon, options)
            and not failedWrites[addon] then
            installedAddonsMap[addon] = true
            local snapVer = ns.GetProfileSnapshotVersion(addon)
            if snapVer ~= nil then
                sv.appliedVersions[addon] = snapVer
            end
            if IsTalentLoadoutsAddon(addon) then
                tlxAppliedThisRun = true
            end
        end
    end

    local isExplicitOptOut = type(options) == "table"
        and options.talentLoadoutsMode == "optout"
        and options.explicitTalentLoadoutsOptOut ~= false
    local recordedTlxMode = nil
    if tlxAppliedThisRun and (tlxMode == "additive" or tlxMode == "overwrite") then
        recordedTlxMode = tlxMode
    elseif isExplicitOptOut then
        recordedTlxMode = "optout"
    elseif (prevTlxMode == "additive" or prevTlxMode == "overwrite")
        and sv.appliedVersions["TalentLoadoutsEx"] ~= nil then
        recordedTlxMode = prevTlxMode
    elseif prevTlxMode == "optout" then
        recordedTlxMode = "optout"
    end

    local recordedMigVer = (next(incoming) and ns.Data and ns.Data.meta
        and (ns.Data.meta.editModeMigrationVersion or ns.Data.meta.version))
        or (prevInstalled and prevInstalled.editModeMigrationVersion)
        or sv.editModeMigrationVersion
    local recordedSVMigVer = (not options.profileUpdateOnly and ns.Data and ns.Data.meta
        and ns.Data.meta.svAnchorMigrationVersion)
        or (prevInstalled and prevInstalled.svAnchorMigrationVersion)
        or sv.svAnchorMigrationVersion
    if not options.profileUpdateOnly and recordedSVMigVer ~= nil then
        sv.svAnchorMigrationVersion = recordedSVMigVer
    end
    local recordedChatAdapted = (type(sv.chattynatorAdapted) == "table" and ns.DeepCopy(sv.chattynatorAdapted))
        or (prevInstalled and type(prevInstalled.chattynatorAdapted) == "table" and ns.DeepCopy(prevInstalled.chattynatorAdapted))
        or nil
    sv.installed = {
        version = ns.Data.meta and ns.Data.meta.version,
        at = time(),
        by = key,
        addons = installedAddonsMap,
        profileVersions = ns.DeepCopy(sv.appliedVersions),
        talentLoadoutsMode = recordedTlxMode,
        editModeMigrationVersion = recordedMigVer,
        svAnchorMigrationVersion = recordedSVMigVer,
        chattynatorAdapted = recordedChatAdapted,
    }

    -- B4: Keep prior dismissal intact for any un-applied updates that were already dismissed;
    -- only clear dismissal once all dismissed updates are applied or a brand-new update appears.
    if type(prevDismissed) == "string" and prevDismissed ~= "" then
        local dismissedTokens = {}
        for token in prevDismissed:gmatch("[^;]+") do
            dismissedTokens[token] = true
        end
        local remaining = ns.GetUpdatedProfiles()
        if #remaining == 0 then
            sv.dismissedUpdateFingerprint = nil
        else
            local allWereDismissed = true
            for i = 1, #remaining do
                local folder = remaining[i]
                local tok = folder .. "=" .. tostring(ns.GetProfileSnapshotVersion(folder) or "")
                if not dismissedTokens[tok] then
                    allWereDismissed = false
                    break
                end
            end
            if allWereDismissed then
                sv.dismissedUpdateFingerprint = ns.GetUpdateFingerprint(remaining)
            else
                sv.dismissedUpdateFingerprint = nil
            end
        end
    else
        sv.dismissedUpdateFingerprint = nil
    end

    sv.pendingInstall = nil
    sv.selected = sv.selected or {}
    if effectiveSelected then
        sv.selected[key] = ns.DeepCopy(effectiveSelected)
    end

    sv.verify = sv.verify or {}
    sv.verify[key] = {
        pending = true,
        version = ns.Data.meta and ns.Data.meta.version,
        at = time(),
        selected = effectiveSelected and ns.DeepCopy(effectiveSelected) or nil,
        options = options and ns.DeepCopy(options) or nil,
    }

    if ns.SetSetupComplete then
        ns.SetSetupComplete(true)
    end
    if ns.MarkCharacterSeen then
        ns.MarkCharacterSeen()
    end
    if ns.SetOnboardingState then
        ns.SetOnboardingState("pack_installed")
    end

    ns.Log("install", "install complete, handing off to %s", tostring(targetMode))
    ns.HandOff(targetMode)
    return true
end

function ns.ApplyCharacter(selectedAddons, options, targetMode)
    ns.ClearAddonStatusCache()
    local ok, why = ns.CanRun()
    if not ok then return Refuse(why) end
    local sv = ns.sv or GetInstallerSV()
    if not (sv.installed and sv.installed.version) then
        return Refuse(ns.L and ns.L["Run Install first."] or "Run Install first.")
    end
    options = options and ns.DeepCopy(options) or { cvars = true, editMode = true, rogue = false }
    if options.rogue == nil then
        options.rogue = false
    end
    targetMode = targetMode or "pve"
    local key = ns.DashKey()
    if selectedAddons then
        selectedAddons["NemUISwap"] = true
    end

    local skipped = {}
    local skippedSet = nil
    for folder in pairs(ns.Data.addons or {}) do
        local isTicked = (not selectedAddons) or (selectedAddons[folder] == true)
        if isTicked and folder ~= "NemUISwap" and ns.AddonState(folder) ~= "missing"
            and not C_AddOns.IsAddOnLoaded(folder) then
            skipped[#skipped + 1] = folder
            skippedSet = skippedSet or {}
            skippedSet[folder] = true
        end
    end
    table.sort(skipped)

    local skipMsg = nil
    if #skipped > 0 then
        skipMsg = "Skipped unloaded addons: " .. table.concat(skipped, ", ")
        ns.Log("install", "apply character: %s", skipMsg)
        ns.Print("%s", skipMsg)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(skipMsg, "warn")
        end
        sv.lastInstallNotice = skipMsg
    end

    local effectiveSelected = selectedAddons
    if skippedSet then
        effectiveSelected = {}
        if selectedAddons then
            for folder, val in pairs(selectedAddons) do
                if not skippedSet[folder] then
                    effectiveSelected[folder] = val
                end
            end
        else
            for folder in pairs(ns.Data.addons or {}) do
                if not skippedSet[folder] then
                    effectiveSelected[folder] = true
                end
            end
        end
        for folder in pairs(skippedSet) do
            effectiveSelected[folder] = false
        end
        effectiveSelected["NemUISwap"] = true
    end

    ns.BackupCharacter(key, effectiveSelected, options)
    ns.WriteCharacter(key, effectiveSelected, options)

    sv.verify = sv.verify or {}
    sv.verify[key] = {
        pending = true,
        characterOnly = true,
        version = ns.Data.meta and ns.Data.meta.version,
        at = time(),
        selected = effectiveSelected and ns.DeepCopy(effectiveSelected) or nil,
        options = options and ns.DeepCopy(options) or nil,
    }

    if ns.MarkCharacterSeen then
        ns.MarkCharacterSeen()
    end

    ns.HandOff(targetMode)
    if skipMsg then
        return true, skipMsg
    end
    return true
end



-- Internal installer core bridge shared with NemEditModeStore.lua and NemBackupStore.lua.
ns._InstallerCore = {
    IsPlainString             = IsPlainString,
    IsTalentLoadoutsAddon     = IsTalentLoadoutsAddon,
    ResolveTalentLoadoutsMode = ResolveTalentLoadoutsMode,
    IsTalentLoadoutsOptedOut  = IsTalentLoadoutsOptedOut,
    IsAddonLoadedForWrite     = IsAddonLoadedForWrite,
    GetInstallerSV            = GetInstallerSV,
    ShouldProcessAddon        = ShouldProcessAddon,
    IsCharacterStoredCVar     = IsCharacterStoredCVar,
    IsRogue                   = IsRogue,
    ApplyCooldownViewerLayout = ApplyCooldownViewerLayout,
    Refuse                    = Refuse,
}

-- ============================================================
-- Post-Reload Verification
-- ============================================================
local verifyStartedDiag = false
local pendingInstallNotice = nil

local function ConsumeInstallNotice(sv)
    local notice = pendingInstallNotice
    pendingInstallNotice = nil
    if type(sv) == "table" and type(sv.lastInstallNotice) == "string" and sv.lastInstallNotice ~= "" then
        if not notice then
            notice = sv.lastInstallNotice
        end
        sv.lastInstallNotice = nil
    end
    return notice
end

local function RunVerify()
    local sv = ns.sv or GetInstallerSV()
    local key = ns.DashKey()
    if key == nil then
        local msg = ns.L and ns.L["Install verification could not finish (%s)."] or "Install verification could not finish (%s)."
        return "partial", 0, 1, string.format(msg, "character name unreadable")
    end
    local v = sv.verify and sv.verify[key]
    local selected = v and v.selected or (sv.selected and sv.selected[key])
    local options = v and v.options
    local expectOptions = options
    if v and v.characterOnly then
        expectOptions = options and ns.DeepCopy(options) or {}
        expectOptions.characterOnly = true
    end
    local results, unknowns = {}, {}
    local failed, unknownCount = 0, 0

    local isCharOnly = v and v.characterOnly == true
    local isProfileUpdateOnly = type(options) == "table" and options.profileUpdateOnly == true
    for addon, payload in pairs(ns.Data.addons or {}) do
        local isIncluded = (not selected) or selected[addon] or (addon == "NemUISwap" and not isProfileUpdateOnly)
        if isIncluded then
            for _, scope in ipairs({ "account", "character" }) do
                for var, entry in pairs(payload[scope] or {}) do
                    local w = ns.Writers and ns.Writers[entry.model]
                    local skipCharOnlyAccount = isCharOnly and scope == "account" and not (w and w.character)
                    if not skipCharOnlyAccount and w and w.expect and entry.verify ~= false and C_AddOns.IsAddOnLoaded(addon) then
                        local ok, expected, actual, isUnknown = pcall(w.expect, var, ns.Materialize(entry.data), selected, expectOptions)
                        if not ok then
                            ns.Log("install", "verify error %s %s: %s", addon, var, tostring(expected))
                            unknowns[addon] = (unknowns[addon] or 0) + 1
                        elseif isUnknown or expected == nil then
                            ns.Log("install", "verify unknown %s %s: skipped", addon, var)
                            unknowns[addon] = (unknowns[addon] or 0) + 1
                        else
                            local diffs = ns.CountDifferences(expected, actual)
                            if diffs > 0 then
                                results[addon] = (results[addon] or 0) + diffs
                            end
                        end
                    end
                end
            end
        end
    end

    local names = {}
    for addon, n in pairs(results) do
        failed = failed + 1
        names[#names + 1] = addon .. "=" .. n
    end
    table.sort(names)
    local unknownNames = {}
    for addon in pairs(unknowns) do
        unknownCount = unknownCount + 1
        unknownNames[#unknownNames + 1] = addon
    end
    table.sort(unknownNames)
    sv.verify = sv.verify or {}
    sv.verify[key] = {
        pending = false,
        characterOnly = (v and v.characterOnly) or nil,
        version = ns.Data.meta and ns.Data.meta.version,
        at = time(),
        failed = results,
        unknown = unknowns,
        selected = selected,
        options = options,
    }
    ns.ClearAddonStatusCache()
    local state, summary
    if failed > 0 then
        state = "failed"
        summary = string.format(
            (ns.L and ns.L["%d addons did not keep their settings: %s"] or "%d addons did not keep their settings: %s"),
            failed, table.concat(names, ", "))
        ns.Log("install", "verify failed=%d unknown=%d: %s", failed, unknownCount, table.concat(names, ", "))
        ns.Print("%s", summary)
    elseif unknownCount > 0 then
        state = "partial"
        if unknownCount == 1 then
            summary = string.format(
                (ns.L and ns.L["Install partially verified: %d addon could not be checked yet"] or "Install partially verified: %d addon could not be checked yet"),
                unknownCount)
        else
            summary = string.format(
                (ns.L and ns.L["Install partially verified: %d addons could not be checked yet"] or "Install partially verified: %d addons could not be checked yet"),
                unknownCount)
        end
        ns.Log("install", "verify partial: unknown=%d (%s)", unknownCount, table.concat(unknownNames, ", "))
        ns.Print("%s", summary)
    else
        state = "ok"
        summary = ns.L and ns.L["Install verified: every addon kept its settings."] or "Install verified: every addon kept its settings."
        ns.Log("install", "verify ok: 0 diffs")
        ns.Print("%s", summary)
    end
    return state, failed, unknownCount, summary
end

function ns.Verify(suppressToast)
    local sv = ns.sv or GetInstallerSV()
    local installNotice = ConsumeInstallNotice(sv)
    local ok, state, failedCount, unknownCount, summary = pcall(RunVerify)
    if verifyStartedDiag then
        verifyStartedDiag = false
        local diag = _G.NemDiagnostics
        if diag and diag.IsActive and diag:IsActive() and diag.Stop then
            diag:Stop()
        end
    end
    if not ok then
        local err = tostring(state)
        ns.Log("install", "verify aborted: %s", err)
        local key = ns.DashKey()
        local record = key ~= nil and sv.verify and sv.verify[key] or nil
        if type(record) == "table" then
            record.pending = false
        end
        local msg = string.format(
            (ns.L and ns.L["Install verification could not finish (%s)."] or "Install verification could not finish (%s)."),
            err)
        if installNotice then
            ns.Log("install", "post-reload install notice: %s", installNotice)
            ns.Print("%s", installNotice)
            if ns.SetSetupStatus then
                ns.SetSetupStatus(installNotice, "warn")
            end
            msg = msg .. "\n" .. installNotice
        end
        if not suppressToast and ns.ShowVerifyToast then
            ns.ShowVerifyToast("partial", msg)
        end
        return "partial", 0, 1, msg
    end
    if installNotice then
        ns.Log("install", "post-reload install notice: %s", installNotice)
        ns.Print("%s", installNotice)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(installNotice, "warn")
        end
        summary = summary .. "\n" .. installNotice
    end
    local toastState = (installNotice and state == "ok") and "partial" or state
    if not suppressToast and ns.ShowVerifyToast then
        ns.ShowVerifyToast(toastState, summary)
    end
    return state, failedCount, unknownCount, summary
end

function ns.InstallerOnLogin()
    local sv = ns.sv or GetInstallerSV()
    local key = ns.DashKey()
    local v = key ~= nil and sv.verify and sv.verify[key] or nil
    local notice = nil
    if type(sv.lastInstallNotice) == "string" and sv.lastInstallNotice ~= "" then
        notice = sv.lastInstallNotice
        sv.lastInstallNotice = nil
    end
    if v and v.pending then
        -- v.pending stays true until ns.Verify finishes, so a reload before the timer fires
        -- verifies on the next login instead of never.
        if notice then
            pendingInstallNotice = notice
        end
        local diag = _G.NemDiagnostics
        if diag and diag.IsActive and not diag:IsActive() and diag.Start then
            diag:Start("verify")
            verifyStartedDiag = true
        end
        C_Timer.After(3, function() ns.Verify() end)
    elseif notice then
        ns.Log("install", "post-reload install notice: %s", notice)
        ns.Print("%s", notice)
        if ns.SetSetupStatus then
            ns.SetSetupStatus(notice, "warn")
        end
        if ns.ShowVerifyToast then
            ns.ShowVerifyToast("partial", notice)
        end
    elseif not (InCombatLockdown and InCombatLockdown()) and not ns.GetPendingInstall() then
        local updated = ns.ShouldNotifyProfileUpdates()
        if type(updated) == "table" and #updated > 0 then
            local summary
            if ns.FormatUpdatedProfilesSummary then
                summary = ns.FormatUpdatedProfilesSummary(updated)
            elseif #updated == 1 and updated[1] == "TalentLoadoutsEx" then
                local tlxMeta = ns.Data and ns.Data.meta and ns.Data.meta.talentLoadouts or {}
                summary = string.format("TalentLoadoutsEx (Patch %s, %d loadouts)",
                    tostring(tlxMeta.patch or "?"), tonumber(tlxMeta.count) or 0)
            else
                local shown = {}
                local cap = math.min(#updated, 3)
                for i = 1, cap do shown[i] = updated[i] end
                summary = table.concat(shown, ", ")
                if #updated > 3 then
                    summary = summary .. " +" .. tostring(#updated - 3) .. " more"
                end
            end
            local chatMsg = string.format(
                (ns.L and ns.L["NemUISwap: Updated NemUI profiles available (%s). Open /nemsetup to update."]
                    or "NemUISwap: Updated NemUI profiles available (%s). Open /nemsetup to update."),
                summary)
            ns.Log("install", "profile updates available (%d): %s", #updated, table.concat(updated, ", "))
            print(chatMsg)
            if ns.ShowProfileUpdatesToast then
                ns.ShowProfileUpdatesToast(updated)
            end
        end
    end
end

-- ============================================================
-- Object-Style Forwarding on ns.Installer
-- ============================================================
ns.Installer.CanRun = function(self) return ns.CanRun() end
ns.Installer.Install = function(self, sel, opt, mode, meta) return ns.Install(sel, opt, mode, meta) end
ns.Installer.ApplyCharacter = function(self, sel, opt, mode) return ns.ApplyCharacter(sel, opt, mode) end
ns.Installer.Restore = function(self) return ns.Restore() end
ns.Installer.Verify = function(self, ...) return ns.Verify(...) end
ns.Installer.GetAddonStatus = function(self, folder, dbName) return ns.GetAddonStatus(folder, dbName) end
ns.Installer.ClearAddonStatusCache = function(self) return ns.ClearAddonStatusCache() end
ns.Installer.AddonState = function(self, folder) return ns.AddonState(folder) end
ns.Installer.HasBackup = function(self) return ns.HasBackup() end
ns.Installer.BackupDate = function(self) return ns.BackupDate() end
ns.Installer.GetBackupSummary = function(self) return ns.GetBackupSummary() end
ns.Installer.GetAddonBackupDate = function(self, folder) return ns.GetAddonBackupDate(folder) end
ns.Installer.GetPendingInstall = function(self) return ns.GetPendingInstall() end
ns.Installer.ClearPendingInstall = function(self) return ns.ClearPendingInstall() end
ns.Installer.ConsumePendingInstall = function(self) return ns.ConsumePendingInstall() end
ns.Installer.NemKey = function(self) return ns.NemKey() end
ns.Installer.GetProfileSnapshotVersion = function(self, folder) return ns.GetProfileSnapshotVersion(folder) end
ns.Installer.GetAppliedProfileVersion = function(self, folder) return ns.GetAppliedProfileVersion(folder) end
ns.Installer.HasProfileUpdate = function(self, folder) return ns.HasProfileUpdate(folder) end
ns.Installer.GetDisabledBackedUpAddons = function(self) return ns.GetDisabledBackedUpAddons() end
ns.Installer.IsForeverClient = function(self) return ns.IsForeverClient() end
ns.Installer.HasTalentLoadoutsUpdate = function(self) return ns.HasTalentLoadoutsUpdate() end
ns.Installer.GetUpdatedProfiles = function(self) return ns.GetUpdatedProfiles() end
ns.Installer.GetUpdateFingerprint = function(self, folders) return ns.GetUpdateFingerprint(folders) end
ns.Installer.ShouldNotifyProfileUpdates = function(self) return ns.ShouldNotifyProfileUpdates() end
ns.Installer.DismissProfileUpdates = function(self) return ns.DismissProfileUpdates() end
ns.Installer.MigrateEditModeLayout = function(self, info, migs) return ns.MigrateEditModeLayout(info, migs) end
ns.Installer.MigrateExistingEditModeLayouts = function(self, migs, ver) return ns.MigrateExistingEditModeLayouts(migs, ver) end
ns.Installer.MigrateInstalledEditModeLayouts = function(self, migs, ver) return ns.MigrateExistingEditModeLayouts(migs, ver) end
ns.Installer.MigrateExistingSVAnchors = function(self, migs, ver) return ns.MigrateExistingSVAnchors(migs, ver) end
ns.Installer.MigrateInstalledSVAnchors = function(self, migs, ver) return ns.MigrateExistingSVAnchors(migs, ver) end
