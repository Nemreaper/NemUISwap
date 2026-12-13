--- SAM-compatible addon set codec.
---
--- SimpleAddonManager is Copyright (c) 2022 Eliote, MIT licensed:
---     https://github.com/Eliote/SimpleAddonManager
--- The format below was matched by observing its output. No SAM code is used here.
---
--- SimpleAddonManager exports sets as plain uncompressed JSON (Profile.lua:658):
---     {"profiles":{"NemPvE":{"profileDep":[],"addons":{"BigWigs":true}}}}
--- Key order varies (it comes from `pairs`) and an empty map encodes as `[]`, not `{}`,
--- because SAM's json.lua takes its array branch whenever `next(val) == nil`.
--- Matching that shape byte for byte is the whole point: a SAM string pastes into this
--- addon and this addon's string pastes into SAM.
---
--- This file deliberately touches no WoW API, so it can be unit-tested under plain Lua.
--- See .claude/tests/codec_spec.lua.

local Codec = {}
local MAX_IMPORT_LENGTH = 1048576

local function EscapeString(s)
    s = s:gsub("\\", "\\\\")
    s = s:gsub('"', '\\"')
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "\\r")
    s = s:gsub("\t", "\\t")
    return s
end

local UNESCAPE_MAP = {
    ["\\"] = "\\",
    ['"']  = '"',
    ["n"]  = "\n",
    ["r"]  = "\r",
    ["t"]  = "\t",
}

local function UnescapeString(s)
    return (s:gsub("\\(.)", function(c)
        return UNESCAPE_MAP[c] or ("\\" .. c)
    end))
end

--- One set out. `addons` is a name -> truthy map; falsy entries are skipped, matching SAM.
function Codec.Encode(setName, addons)
    local names = {}
    for name, on in pairs(addons or {}) do
        if on then names[#names + 1] = name end
    end
    table.sort(names)

    local parts = {}
    for i = 1, #names do
        parts[i] = '"' .. EscapeString(names[i]) .. '":true'
    end

    -- `"profileDep":[]`, not `{}`: SAM's encoder takes json.lua's array branch for any
    -- empty table, so this is byte-for-byte what SAM itself writes for a set with no
    -- sub-profiles. Both decoders read either form; matching its output exactly keeps
    -- the one difference that is ours to control out of the interop question.
    return '{"profiles":{"' .. EscapeString(setName) .. '":{"addons":{'
        .. table.concat(parts, ",") .. '},"profileDep":[]}}}'
end

--- Pulls every "key":true pair out of one brace-balanced region.
local function ReadTrueKeys(body)
    local out = {}
    for key in body:gmatch('"(.-)"%s*:%s*true') do
        out[UnescapeString(key)] = true
    end
    return out
end

--- Returns the substring between the brace that opens at `from` and its match, or nil.
local function BracedRegion(text, from)
    local open = text:find("{", from, true)
    if not open then return nil end
    local depth, inString, escaped = 0, false, false
    for i = open, #text do
        local c = text:sub(i, i)
        if escaped then
            escaped = false
        elseif c == "\\" then
            escaped = true
        elseif c == '"' then
            inString = not inString
        elseif not inString then
            if c == "{" then
                depth = depth + 1
            elseif c == "}" then
                depth = depth - 1
                if depth == 0 then return text:sub(open + 1, i - 1), i end
            end
        end
    end
    return nil
end

--- Finds `keyPattern` (a `"key"%s*:%s*` pattern) in `text` and, only if the value that
--- immediately follows is a collection, returns its body. Three outcomes:
---   body, closeAt        -- key present, value is an object (or an empty-array stand-in)
---   nil, nil             -- key absent entirely (caller treats as "no such section")
---   nil, "reason"        -- key present but its value is not a collection (malformed)
local function FindObjectValue(text, keyPattern)
    local keyStart, keyEnd = text:find(keyPattern)
    if not keyStart then return nil, nil end
    local firstChar = text:sub(keyEnd + 1, keyEnd + 1)
    -- SAM writes an empty map as `[]`: json.lua's encode_table takes the array branch
    -- whenever `next(val) == nil`, so every SAM set without sub-profiles arrives as
    -- `"profileDep":[]`. A JSON array cannot carry `"key":true` pairs, so read it as an
    -- empty body rather than refusing the whole string -- which is what used to happen,
    -- and it made every real SAM export unimportable.
    if firstChar == "[" then return "", keyEnd + 1 end
    if firstChar ~= "{" then
        return nil, "value is not an object"
    end
    local body, closeAt = BracedRegion(text, keyEnd + 1)
    if not body then return nil, "unbalanced object" end
    return body, closeAt
end

--- Decodes an export string into { [setName] = { [addonName] = true } }.
--- Returns nil plus a reason on anything malformed. Never throws: the input is a paste
--- from a stranger and the only acceptable failure is a polite refusal.
function Codec.Decode(text)
    if type(text) ~= "string" then return nil, "not a string" end
    if #text > MAX_IMPORT_LENGTH then return nil, "export is too large" end
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return nil, "empty" end

    local profilesAt = text:find('"profiles"%s*:')
    if not profilesAt then return nil, "no profiles block" end

    local profilesBody = BracedRegion(text, profilesAt)
    if not profilesBody then return nil, "unbalanced braces" end

    local raw, order = {}, {}
    local cursor = 1
    while true do
        local nameStart, nameEnd, name = profilesBody:find('"(.-)"%s*:%s*{', cursor)
        if not nameStart then break end
        local body, closeAt = BracedRegion(profilesBody, nameEnd - 1)
        if not body then return nil, "unbalanced set body" end

        -- FindObjectValue's 2nd return is closeAt (truthy) on success, or a reason
        -- string on failure -- only treat it as an error when the 1st return is nil.
        local addonsBody, addonsErr = FindObjectValue(body, '"addons"%s*:%s*')
        if not addonsBody and addonsErr then return nil, "addons " .. addonsErr end
        local depBody, depErr = FindObjectValue(body, '"profileDep"%s*:%s*')
        if not depBody and depErr then return nil, "profileDep " .. depErr end

        local decoded = UnescapeString(name)
        raw[decoded] = { addons = ReadTrueKeys(addonsBody or ""), deps = ReadTrueKeys(depBody or "") }
        order[#order + 1] = decoded
        cursor = closeAt + 1
    end

    if #order == 0 then return nil, "no sets found" end

    -- Flatten profileDep. This addon has no nested sets, so a dependency's addons merge
    -- into the set that named it. Guarded against a cycle by tracking what we have seen.
    local out = {}
    for _, setName in ipairs(order) do
        local merged, seen = {}, {}
        local function absorb(n)
            if seen[n] or not raw[n] then return end
            seen[n] = true
            for addon in pairs(raw[n].addons) do merged[addon] = true end
            for dep in pairs(raw[n].deps) do absorb(dep) end
        end
        absorb(setName)
        out[setName] = merged
    end

    return out
end

local _, ns = ...
if ns then ns.SetCodec = Codec end

return Codec
