-- How many user ids a key takes. Roblox's page "Error codes and limits" (create.roblox.com, read on
-- 2026-12-11) names the error, 512 UserIdLimitExceeded ("UserID size exceeds X limit"), with no
-- figure for X; sert's simulation refuses more than 4, with error 106 (which that page gives to
-- ordered data stores). Run gh-48784768877 measured it: 4 user ids are accepted and 5 refused with
-- `512: UserID size exceeds limit of 4`, by SetAsync and by the ids a transform of UpdateAsync
-- returns alike, and nothing is stored (requirements, section 0). The fake enforces it with the
-- same text (DataStoreFormat, checkKeyInfo).
--
-- The case writes 1, 4, 5 and 8 user ids through both routes and asserts the measured figure and
-- error, and what holds whatever it is: the two routes agree, what is accepted reads back with the
-- same ids, what is refused stores nothing, and once a count is refused, a larger one is too. Each
-- count is noted with its answer, so a change of the service shows in the report.
--
-- Kura writes at most one user id by itself (carryKeyInfo), so the figure matters to a game that
-- sets user ids through its own writes more than to the library.
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreFormat = require("../../fakes/DataStoreFormat")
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
    name = "user ids per key: 4 are accepted and 5 refused with error 512, by SetAsync and UpdateAsync",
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
            local measured = count <= KeyInfoFormat.MEASURED_USER_IDS
            for route, outcome in outcomes do
                expect.equal(outcome.accepted, measured, `{route} of {count} user ids accepted as measured`)
                if outcome.accepted then
                    expect.equal(sorted(outcome.userIds), sorted(ids), `{count} user ids read back after {route}`)
                else
                    expect.equal(outcome.problem, DataStoreFormat.ERROR_USER_IDS, `{route} of {count} user ids`)
                    expect.equal(outcome.stored, false, `{route} of {count} user ids refused and stored nothing`)
                end
            end
            expect.equal(set.accepted, update.accepted, `SetAsync and UpdateAsync agree on {count} user ids`)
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
                .. `{KeyInfoFormat.MEASURED_USER_IDS} accepted and error 512 beyond as measured`
        )
    end,
}

return case
