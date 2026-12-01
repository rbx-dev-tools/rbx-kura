-- The check of the naming manifest, as a pure transform (N5). The manifest lists the store names
-- a game has used, by environment. A name that is not there when others are means the name
-- changed: a new data version, a renamed game. It is listed and reported, except in production
-- without `acknowledged`, where nothing is written and the start fails: a reset has to be a stated
-- decision.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local asTable = require("../../libraries/asTable")
local placeOfStore = require("./placeOfStore")

local function readManifest(value: unknown): NamingTypes.Manifest
    local manifest: NamingTypes.Manifest = { format = NamingFormat.MANIFEST_FORMAT, names = {} }
    local fields = asTable(value)
    local stored: { [unknown]: unknown } = (if fields then asTable(fields.names) else nil) or {}
    for environment, list in stored do
        local names: { [unknown]: unknown } = asTable(list) or {}
        if type(environment) == "string" then
            local known: { [string]: boolean } = {}
            for name, present in names do
                if type(name) == "string" and present == true then
                    known[name] = true
                end
            end
            manifest.names[environment] = known
        end
    end
    return manifest
end

local function manifestTransform(
    input: NamingTypes.ManifestInput,
    value: unknown
): (NamingTypes.Manifest?, NamingTypes.ManifestSeen)
    local manifest = readManifest(value)
    local known: { [string]: boolean } = manifest.names[input.environment] or {}
    local missing: { string } = {}
    for _, store in input.stores do
        if not known[store] then
            table.insert(missing, store)
        end
    end
    if #missing == 0 then
        return nil, { outcome = "Known", changed = false }
    end
    -- A rename is a main store missing while names of the same place are listed. The store of a
    -- tester override is an addition, and a place the manifest has no name of starts its list.
    local changed = false
    for _, store in missing do
        if table.find(input.watched, store) ~= nil then
            local place = placeOfStore(store)
            for name in known do
                if placeOfStore(name) == place then
                    changed = true
                end
            end
        end
    end
    if changed and input.environment == "production" and not input.acknowledged then
        return nil, { outcome = "Refused", changed = true }
    end
    local listed = table.clone(known)
    for _, store in missing do
        listed[store] = true
    end
    manifest.names[input.environment] = listed
    return manifest, { outcome = "Added", changed = changed }
end

return manifestTransform
