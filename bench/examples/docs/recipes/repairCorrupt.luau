-- Recipes page: a record a load refused as Corrupt, reported, inspected, then restored or erased.
local Kura = require("../../../../src")

--- page
-- At startup: every refused load is reported to the game's monitoring.
local function watchCorrupt(store: Kura.Store, report: (message: string) -> ())
    return store.signals.corrupt.connect(function(id, detail, quarantined)
        report(`corrupt record {id}: {detail}{if quarantined then "" else " (no copy in quarantine yet)"}`)
    end)
end

-- Yields. From an admin tool: `fix` gets the raw value the load refused and returns the repaired
-- record, or nil to erase the record instead.
local function repairPlayer(store: Kura.Store, userId: number, fix: (raw: unknown, detail: string) -> unknown?): string
    local read = store.readQuarantineAsync(userId)
    if not read.ok then
        return `Not read: {read.reason}, try again later.`
    elseif read.value == nil then
        return "No copy in quarantine."
    end
    local fixed = fix(read.value.raw, read.value.detail)
    if fixed == nil then
        local erased = store.eraseAsync(userId)
        return if erased.ok then "Erased." else `Not erased: {erased.reason}.`
    end
    local restored = store.repairCorruptAsync(userId, fixed)
    if not restored.ok then
        return `Not restored: {restored.reason} {tostring(restored.detail)}`
    end
    return "Restored."
end
--- end

return { watchCorrupt = watchCorrupt, repairPlayer = repairPlayer }
