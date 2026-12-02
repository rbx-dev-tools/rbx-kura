-- Recipes page: a record a load refused as Corrupt, reported, inspected, then restored or erased.
local PlayerData = require("../../../../src")

--- page
-- At startup: every refused load is reported to the game's monitoring.
local function watchCorrupt(playerData: PlayerData.PlayerData, report: (message: string) -> ())
    return playerData.signals.corrupt.connect(function(id, detail)
        report(`corrupt record {id}: {detail}`)
    end)
end

-- Yields. From an admin tool: `fix` gets the raw value the load refused and returns the repaired
-- record, or nil to erase the record instead.
local function repairPlayer(
    playerData: PlayerData.PlayerData,
    userId: number,
    fix: (raw: unknown, detail: string) -> unknown?
): string
    local read = playerData.readQuarantineAsync(userId)
    if not read.ok then
        return `Not read: {read.reason}, try again later.`
    elseif read.value == nil then
        return "No copy in quarantine."
    end
    local fixed = fix(read.value.raw, read.value.detail)
    if fixed == nil then
        local erased = playerData.eraseAsync(userId)
        return if erased.ok then "Erased." else `Not erased: {erased.reason}.`
    end
    local restored = playerData.repairCorruptAsync(userId, fixed)
    if not restored.ok then
        return `Not restored: {restored.reason} {tostring(restored.detail)}`
    end
    return "Restored."
end
--- end

return { watchCorrupt = watchCorrupt, repairPlayer = repairPlayer }
