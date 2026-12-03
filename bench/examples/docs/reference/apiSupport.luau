-- API reference page, the support tools of the store, for an admin command or a support script on
-- a record no server holds. Each piece is shown under the heading of its call; the spec runs the
-- whole file, in this order.
local Kura = require("../../../../src")

return function(store: Kura.Store, userId: number, fixedRecord: unknown)
    --- page
    --- piece resetAsync
    local reset = store.resetAsync(userId) -- every slice back to its default, then saved
    --- end piece
    --- piece exportAsync
    local exported = store.exportAsync(userId) -- for a data-access request
    if exported.ok then
        for _, record in exported.value.records do
            print(record.status, record.data) -- "found", each slice as stored
        end
    end
    --- end piece
    --- piece versions
    local versions = store.listVersionsAsync(userId) -- oldest first, one per UTC hour
    if versions.ok and #versions.value > 0 then
        local restored = store.restoreAsync(userId, versions.value[1].createdMs) -- as it was then
        print(if restored.ok then restored.value else restored.reason) -- "Saved"
    end
    --- end piece
    --- piece readQuarantineAsync
    local copy = store.readQuarantineAsync(userId) -- what a load refused as "Corrupt"
    if copy.ok and copy.value ~= nil then
        print(copy.value.detail, copy.value.raw) -- what is wrong, and the stored value
    end
    --- end piece
    --- piece repairCorruptAsync
    local repaired = store.repairCorruptAsync(userId, fixedRecord) -- "Invalid" unless it was corrupt
    --- end piece
    --- piece eraseAsync
    local erased = store.eraseAsync(userId) -- for good: no server can write it again
    --- end piece
    --- end
    return {
        reset = reset,
        exported = exported.ok,
        versions = versions.ok,
        copy = copy,
        repaired = repaired,
        erased = erased,
    }
end
