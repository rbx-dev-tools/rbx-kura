-- The repair tool of the index (N8, design 29.3): compares the keys a listing of a player's own
-- store found (`ListKeysAsync` through `readPagesAsync`, in a tool or a support call) with the index
-- of the profile as stored. A key no entry names is `unlisted`, a "ready" entry with no key is
-- `missing`; an entry "creating" or "deleting" explains either, and the next load of the profile
-- finishes it. Nothing is removed or written here: what to do with an unlisted key is a person's
-- decision. Pure: `index` is the zone as stored, `keys` the names the listing gave.
local RecordsTypes = require("./RecordsTypes")
local readIndex = require("./readIndex")

local function reconcileRecords(index: unknown, keys: { string }): RecordsTypes.Reconciled
    local entries = readIndex(index)
    local present: { [string]: boolean } = {}
    local unlisted: { string } = {}
    for _, key in keys do
        present[key] = true
        if entries[key] == nil then
            table.insert(unlisted, key)
        end
    end
    local missing: { string } = {}
    for key, entry in entries do
        if entry.state == "ready" and not present[key] then
            table.insert(missing, key)
        end
    end
    table.sort(unlisted)
    table.sort(missing)
    return { unlisted = unlisted, missing = missing }
end

return reconcileRecords
