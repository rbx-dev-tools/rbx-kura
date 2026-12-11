-- How large the metadata of a key may be. Roblox's page "Error codes and limits" (create.roblox.com,
-- read on 2026-12-11) documents 50 characters for a metadata key, 250 characters for a value and
-- 300 characters in all ("There's no limit to the total number of key-value pairs, but the total
-- size can't exceed 300 characters"), with error 511 AttributeSizeTooLarge ("Metadata attribute
-- size exceeds X limit", X dynamic) and error 513 for a metadata that is not a table. sert's
-- simulation says 300 bytes. The fake does not enforce a limit yet, and it follows the real service
-- only after a run measures it (docs/bench.md, "Reuse of sert's simulation", point 6).
--
-- So the case records, and asserts only what holds whatever the figure is. It writes metadata of 3
-- pairs, one character keys, totalling 20 to 600 characters (keys and values), through SetAsync,
-- and 300, 301 and 303 also through the metadata a transform of UpdateAsync returns; then one pair
-- with a value of 250 and of 251 characters; then 150 and 300 characters of a two byte character,
-- which tells characters from bytes. Each is noted: refused or not, with which error, whether
-- anything was stored. Checked: 20 characters are accepted; the two routes agree; what is
-- accepted reads back as written; what is refused stores nothing; and once a total is refused, a
-- larger one is too. The run on the real service settles the figures (what counts, where the
-- boundary is, which error); the assertions on them then go in here, and the limit in the fake
-- (DataStoreFormat).
--
-- Kura sets no metadata by itself: it only returns what the key already had (carryKeyInfo).
local ConformanceTypes = require("../ConformanceTypes")
local KeyInfoFormat = require("../keyinfo/KeyInfoFormat")
local KeyInfoTypes = require("../keyinfo/KeyInfoTypes")
local buildMetadata = require("../keyinfo/buildMetadata")
local describeOutcome = require("../keyinfo/describeOutcome")
local measureMetadata = require("../keyinfo/measureMetadata")
local tryWrite = require("../keyinfo/tryWrite")

local case: ConformanceTypes.Case = {
    name = "metadata per key: what the service answers to 20 to 600 characters of it is recorded",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")

        -- Writes `metadata` through SetAsync, and through UpdateAsync too when `both`. True when
        -- SetAsync accepted it.
        local function probe(label: string, metadata: { [string]: unknown }, both: boolean): boolean
            local characters, bytes = measureMetadata(metadata)
            local set = tryWrite(harness, store, "SetAsync", harness.key(`metadata_{label}_set`), nil, metadata)
            local outcomes: { [string]: KeyInfoTypes.Outcome } = { SetAsync = set }
            local words = `SetAsync {describeOutcome(set)}`
            if both then
                local update =
                    tryWrite(harness, store, "UpdateAsync", harness.key(`metadata_{label}_update`), nil, metadata)
                outcomes.UpdateAsync = update
                words ..= `; UpdateAsync {describeOutcome(update)}`
                expect.equal(update.accepted, set.accepted, `the routes agree on metadata {label}`)
            end
            for route, outcome in outcomes do
                if outcome.accepted then
                    expect.equal(outcome.metadata, metadata, `metadata {label} read back after {route}`)
                else
                    expect.equal(outcome.stored, false, `{route} of metadata {label} refused and stored nothing`)
                end
            end
            harness.note(`metadata {label}: {characters} characters, {bytes} bytes: {words}`)
            return set.accepted
        end

        local largestAccepted: number? = nil
        local smallestRefused: number? = nil
        for _, total in KeyInfoFormat.TOTALS do
            local metadata = buildMetadata(KeyInfoFormat.PAIRS, total, KeyInfoFormat.ONE_BYTE_CHARACTER)
            local both = table.find(KeyInfoFormat.UPDATE_TOTALS, total) ~= nil
            local accepted = probe(`ascii_{total}`, metadata, both)
            if total == KeyInfoFormat.TOTALS[1] then
                expect.truthy(accepted, `metadata of {total} characters is accepted`)
            end
            if smallestRefused ~= nil then
                expect.equal(accepted, false, `metadata of {total} characters refused, as {smallestRefused} were`)
            elseif accepted then
                largestAccepted = total
            else
                smallestRefused = total
            end
        end

        for _, length in KeyInfoFormat.VALUE_LENGTHS do
            local metadata = buildMetadata(1, length + 1, KeyInfoFormat.ONE_BYTE_CHARACTER)
            probe(`value_{length}`, metadata, false)
        end
        for _, total in KeyInfoFormat.TWO_BYTE_TOTALS do
            local metadata = buildMetadata(KeyInfoFormat.PAIRS, total, KeyInfoFormat.TWO_BYTE_CHARACTER)
            probe(`twobyte_{total}`, metadata, false)
        end

        harness.note(
            `metadata: largest total accepted {largestAccepted or "none"} characters, first refused `
                .. `{smallestRefused or "none"}; documented {KeyInfoFormat.DOCUMENTED_TOTAL} characters in all and `
                .. `{KeyInfoFormat.DOCUMENTED_VALUE} per value, sert claims {KeyInfoFormat.DOCUMENTED_TOTAL} bytes`
        )
    end,
}

return case
