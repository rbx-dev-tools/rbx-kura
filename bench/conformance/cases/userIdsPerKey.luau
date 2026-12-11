-- How many user ids a key takes. sert's simulation refuses more than 4 (error 106); Roblox's page
-- "Error codes and limits" (create.roblox.com, read on 2026-12-11) names the error for it, 512
-- UserIdLimitExceeded ("UserID size exceeds X limit"), and gives no figure for X (error 106 there
-- is about ordered data stores). The fake does not enforce a limit yet, and it follows the real
-- service only after a run measures it (docs/bench.md, "Reuse of sert's simulation", point 6).
--
-- So the case records, and asserts only what holds whatever the figure is: for 1, 4, 5 and 8 user
-- ids, through SetAsync and through the user ids a transform of UpdateAsync returns, it notes
-- whether the call was refused, with which error, and whether anything was stored. Checked: one
-- user id is accepted; the two routes agree; what is accepted reads back with the same ids; what
-- is refused stores nothing; and once a count is refused, a larger one is too. The run on the real
-- service settles the figure and the error text; the assertion on 4 and 5 then goes in here, and
-- the limit in the fake (DataStoreFormat).
--
-- Kura writes at most one user id by itself (carryKeyInfo), so the figure matters to a game that
-- sets user ids through its own writes more than to the library.
local ConformanceTypes = require("../ConformanceTypes")
local KeyInfoFormat = require("../keyinfo/KeyInfoFormat")
local KeyInfoTypes = require("../keyinfo/KeyInfoTypes")
local describeOutcome = require("../keyinfo/describeOutcome")
local tryWrite = require("../keyinfo/tryWrite")

local function sorted(ids: { number }): { number }
    local copy = table.clone(ids)
    table.sort(copy)
    return copy
end

local case: ConformanceTypes.Case = {
    name = "user ids per key: what the service answers to 1, 4, 5 and 8 of them is recorded",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local refusedFrom: number? = nil
        local largestAccepted = 0
        for _, count in KeyInfoFormat.USER_ID_COUNTS do
            local ids: { number } = {}
            for index = 1, count do
                table.insert(ids, KeyInfoFormat.FIRST_USER_ID + index)
            end
            local set = tryWrite(harness, store, "SetAsync", harness.key(`userIds_{count}_set`), ids, nil)
            local update = tryWrite(harness, store, "UpdateAsync", harness.key(`userIds_{count}_update`), ids, nil)
            local outcomes: { [string]: KeyInfoTypes.Outcome } = { SetAsync = set, UpdateAsync = update }
            for route, outcome in outcomes do
                if outcome.accepted then
                    expect.equal(sorted(outcome.userIds), sorted(ids), `{count} user ids read back after {route}`)
                else
                    expect.equal(outcome.stored, false, `{route} of {count} user ids refused and stored nothing`)
                end
            end
            expect.equal(set.accepted, update.accepted, `SetAsync and UpdateAsync agree on {count} user ids`)
            if count == 1 then
                expect.truthy(set.accepted, "one user id is accepted")
            end
            if refusedFrom ~= nil then
                expect.equal(set.accepted, false, `{count} user ids refused, as {refusedFrom} were`)
            elseif set.accepted then
                largestAccepted = count
            else
                refusedFrom = count
            end
            harness.note(`user ids {count}: SetAsync {describeOutcome(set)}; UpdateAsync {describeOutcome(update)}`)
        end
        harness.note(
            `user ids: largest count accepted {largestAccepted} of {table.concat(KeyInfoFormat.USER_ID_COUNTS, ", ")}, `
                .. `first refused {if refusedFrom then tostring(refusedFrom) else "none"}; `
                .. `sert claims {KeyInfoFormat.SERT_USER_IDS} accepted and error 106 beyond, the documentation `
                .. "names error 512 and gives no figure"
        )
    end,
}

return case
