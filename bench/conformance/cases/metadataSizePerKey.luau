-- How large the metadata of a key may be. Roblox's page "Error codes and limits" (create.roblox.com,
-- read on 2026-12-11) documents 50 characters for a metadata key, 250 characters for a value and
-- 300 characters in all ("There's no limit to the total number of key-value pairs, but the total
-- size can't exceed 300 characters"), with error 511 AttributeSizeTooLarge ("Metadata attribute
-- size exceeds X limit", X dynamic). sert's simulation says 300 bytes.
--
-- Run gh-48784768877 measured it (requirements, section 0): metadata of 3 pairs totalling 250
-- characters (keys and values) is accepted, 290 and every larger total refused with `511: Metadata
-- attribute size exceeds 300 bytes limit.` by SetAsync and UpdateAsync alike, nothing stored; one
-- pair whose value has 251 characters is accepted (the documented 250 per value is not what
-- refuses); 150 characters of a two byte character, 297 bytes of keys and values, are refused. So
-- the 300 counts bytes, of more than the keys and values: the JSON of the metadata, 19 bytes more
-- for 3 pairs, fits every probe, and the fake counts that (DataStoreFormat, checkKeyInfo).
--
-- Run gh-48810381598 placed the limit: 279 and 280 characters accepted, 281 and 282 refused with
-- the same error. As JSON that is 299 bytes accepted and 300 refused: exactly 300 is refused.
--
-- The case writes metadata of 3 pairs, one character keys, totalling 20 to 600 characters (keys
-- and values), through SetAsync, and 300, 301 and 303 also through the metadata a transform of
-- UpdateAsync returns; then one pair with a value of 250 and of 251 characters; then 150 and 300
-- characters of a two byte character. It asserts what was measured (280 and less accepted, 281
-- and up refused with that error, both values accepted, both two byte totals refused) and what
-- holds whatever the figure: the routes agree, what is accepted reads back as written, what is
-- refused stores nothing, a refusal covers every larger total.
--
-- Kura sets no metadata by itself: it only returns what the key already had (carryKeyInfo).
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreFormat = require("../../fakes/DataStoreFormat")
local KeyInfoFormat = require("../keyinfo/KeyInfoFormat")
local KeyInfoTypes = require("../keyinfo/KeyInfoTypes")
local buildMetadata = require("../keyinfo/buildMetadata")
local describeOutcome = require("../keyinfo/describeOutcome")
local measureMetadata = require("../keyinfo/measureMetadata")
local tryWrite = require("../keyinfo/tryWrite")

local case: ConformanceTypes.Case = {
    name = "metadata per key: 280 characters in 3 pairs accepted, 281 refused with error 511",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")

        -- Writes `metadata` through SetAsync, and through UpdateAsync too when `both`. Asserts the
        -- answer measured when `measured` gives one. True when SetAsync accepted it.
        local function probe(label: string, metadata: { [string]: unknown }, both: boolean, measured: boolean?): boolean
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
                if measured ~= nil then
                    expect.equal(outcome.accepted, measured, `{route} of metadata {label} answered as measured`)
                end
                if outcome.accepted then
                    expect.equal(outcome.metadata, metadata, `metadata {label} read back after {route}`)
                else
                    expect.equal(outcome.problem, DataStoreFormat.ERROR_METADATA_SIZE, `{route} of metadata {label}`)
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
            local measured: boolean? = if total <= KeyInfoFormat.MEASURED_ACCEPTED_TOTAL
                then true
                elseif total >= KeyInfoFormat.MEASURED_REFUSED_TOTAL then false
                else nil
            local accepted = probe(`ascii_{total}`, metadata, both, measured)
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
            probe(`value_{length}`, metadata, false, true)
        end
        for _, total in KeyInfoFormat.TWO_BYTE_TOTALS do
            local metadata = buildMetadata(KeyInfoFormat.PAIRS, total, KeyInfoFormat.TWO_BYTE_CHARACTER)
            probe(`twobyte_{total}`, metadata, false, false)
        end

        harness.note(
            `metadata: largest total accepted {largestAccepted or "none"} characters, first refused `
                .. `{smallestRefused or "none"}; measured {KeyInfoFormat.MEASURED_ACCEPTED_TOTAL} accepted and `
                .. `{KeyInfoFormat.MEASURED_REFUSED_TOTAL} refused, documented {KeyInfoFormat.DOCUMENTED_TOTAL} `
                .. `characters in all and {KeyInfoFormat.DOCUMENTED_VALUE} per value`
        )
    end,
}

return case
