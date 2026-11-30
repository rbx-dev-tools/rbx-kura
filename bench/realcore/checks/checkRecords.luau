-- The invariants of a record, on what the tasks saw in its key during one scenario. Every
-- snapshot is a read without the cache, stamped by the data store service: put in the order of
-- those stamps, whoever took them, they are the history of the key as far as it was looked at.
--
--   the epoch never goes down
--   an epoch has one owner, and a session owns in one epoch only
--   the count of renewals never goes down within an epoch
--   no write by a non-owner: once the owner has written (a renewal count above zero), the last
--   write of an owner in the key is its own; and in a released record, the last write is from
--   the session of that epoch
--
--   the key keeps its tag: the key of a player record carries one user id through every write,
--   the key of a world record none (design 4.1: a transform that returns the value alone would
--   clear it)
--
-- A key that holds something that is not a record fails the scenario.
local CoreRunTypes = require("../CoreRunTypes")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local function checkRecords(events: { CoreRunTypes.Event }, scenario: string, findings: CoreRunTypes.Findings)
    for _, record in { "player", "world" } do
        local seen: { CoreRunTypes.Event } = {}
        for _, snapshot in pickEvents(events, scenario, nil, "snapshot", record) do
            local fields = snapshot.fields
            if fields.present == true and fields.readable ~= true then
                findings.fail(`the key of the {record} record held something that is not a record ({snapshot.role})`)
            elseif fields.readable == true and numberOf(fields, "updatedMs") ~= nil then
                table.insert(seen, snapshot)
            end
        end
        table.sort(seen, function(a: CoreRunTypes.Event, b: CoreRunTypes.Event): boolean
            local stampA, stampB = numberOf(a.fields, "updatedMs") or 0, numberOf(b.fields, "updatedMs") or 0
            if stampA ~= stampB then
                return stampA < stampB
            end
            return (numberOf(a.fields, "renewCount") or 0) < (numberOf(b.fields, "renewCount") or 0)
        end)

        local epochOf: { [string]: number } = {}
        local ownerOf: { [number]: string } = {}
        for _, snapshot in seen do
            local epoch, owner = numberOf(snapshot.fields, "epoch") or 0, snapshot.fields.owner
            if type(owner) == "string" then
                if ownerOf[epoch] ~= nil and ownerOf[epoch] ~= owner then
                    findings.fail(`two owners in epoch {epoch} of the {record} record: {ownerOf[epoch]} and {owner}`)
                elseif epochOf[owner] ~= nil and epochOf[owner] ~= epoch then
                    findings.fail(`the session {owner} owned the {record} record in two epochs`)
                end
                ownerOf[epoch], epochOf[owner] = owner, epoch
            end
        end

        local lastEpoch, lastRenew = 0, 0
        for _, snapshot in seen do
            local fields = snapshot.fields
            local epoch, renew = numberOf(fields, "epoch") or 0, numberOf(fields, "renewCount") or 0
            local owner, last = fields.owner, fields.lastSession
            local what = `the {record} record at "{textOf(fields, "label")}" ({snapshot.role})`
            if epoch < lastEpoch then
                findings.fail(`the epoch went down, from {lastEpoch} to {epoch}: {what}`)
            elseif epoch == lastEpoch and renew < lastRenew then
                findings.fail(`the renewal count went down within epoch {epoch}, from {lastRenew} to {renew}: {what}`)
            end
            lastEpoch, lastRenew = epoch, renew

            local tagged = numberOf(fields, "userIds")
            if tagged ~= nil and tagged ~= (if record == "player" then 1 else 0) then
                findings.fail(`{what} is tagged with {tagged} user id(s)`)
            end

            if type(owner) == "string" and renew > 0 and last ~= owner then
                findings.fail(`a write by a non-owner: {what} is owned by {owner} and last written by {tostring(last)}`)
            elseif owner == nil and type(last) == "string" then
                local wrote = epochOf[last]
                if wrote ~= nil and wrote ~= epoch then
                    findings.fail(
                        `a write by a non-owner: {what} is released in epoch {epoch} and last written by a session of epoch {wrote}`
                    )
                end
            end
        end
        if #seen > 0 then
            findings.measure(`{record}Epochs`, lastEpoch)
        end
    end
end

return checkRecords
