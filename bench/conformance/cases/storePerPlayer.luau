-- A data store per player (requirement N7, design 29.3, item 33): what the naming of slots and
-- member records rests on and section 0 of the requirements does not know yet. The case writes
-- the first key of twenty new stores, as twenty players creating their first slot would, and
-- notes what a first write to a new store costs; then it lists the keys of one store with
-- `ListKeysAsync` and notes how long a key written, and a key removed, takes to show in the
-- listing, and what one listing call costs. It fails only when a write to a new store is refused
-- or a listing never catches up within a minute: either selects the fallback naming of 29.3.
local ConformanceTypes = require("../ConformanceTypes")

local STORES = 20
-- How long the listing is given to show a write or a removal, and how often it is looked at.
local CATCH_UP_SECONDS = 60
local POLL_SECONDS = 2

local function has(list: { string }, key: string): boolean
    return table.find(list, key) ~= nil
end

local case: ConformanceTypes.Case = {
    name = "a store per player: first writes to new stores, and ListKeysAsync after a write and a removal",
    needs = {},
    slow = true,
    run = function(harness, expect)
        local firstWrites: { number } = {}
        for index = 1, STORES do
            local store = harness.otherStore("a", index)
            local started = harness.serviceMs()
            local ok, message = pcall(function()
                store:SetAsync("s1", { slot = 1, store = index })
            end)
            expect.truthy(ok, `the first write to new store {index}: {tostring(message)}`)
            table.insert(firstWrites, harness.serviceMs() - started)
        end
        table.sort(firstWrites)
        harness.note(
            `first write to each of {STORES} new stores: median {firstWrites[STORES // 2]} ms, `
                .. `slowest {firstWrites[STORES]} ms`
        )

        -- One player's store: a slot and a member record, then the listing.
        local store = harness.otherStore("a", 1)
        store:SetAsync("s2", { slot = 2 })
        store:SetAsync("wplot-17", { world = "plot-17" })
        local written = harness.serviceMs()
        local listStarted = harness.serviceMs()
        local first = harness.listKeys(1, "")
        harness.note(`one listing call took {harness.serviceMs() - listStarted} ms and gave {#first} keys`)
        local shown: number? = nil
        local waited = 0
        while waited <= CATCH_UP_SECONDS do
            local listed = harness.listKeys(1, "")
            if has(listed, "s1") and has(listed, "s2") and has(listed, "wplot-17") then
                shown = harness.serviceMs() - written
                break
            end
            harness.wait(POLL_SECONDS)
            waited += POLL_SECONDS
        end
        harness.note(`keys written showed in the listing after {if shown then `{shown} ms` else "more than a minute"}`)
        expect.truthy(shown ~= nil, "every key written shows in the listing within a minute")
        expect.equal(harness.listKeys(1, "w"), { "wplot-17" }, "a prefix lists the member records alone")

        store:RemoveAsync("s2")
        local removed = harness.serviceMs()
        local gone: number? = nil
        waited = 0
        while waited <= CATCH_UP_SECONDS do
            if not has(harness.listKeys(1, ""), "s2") then
                gone = harness.serviceMs() - removed
                break
            end
            harness.wait(POLL_SECONDS)
            waited += POLL_SECONDS
        end
        harness.note(`a removed key left the listing after {if gone then `{gone} ms` else "more than a minute"}`)
        expect.truthy(gone ~= nil, "a removed key leaves the listing within a minute")
    end,
}

return case
