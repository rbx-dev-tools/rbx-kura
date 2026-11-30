-- Whether `Version` changes at every write or only with the hourly version, how many versions
-- three writes of one hour leave, and how far `UpdatedTime` is from the server's own clock.
--
-- When the next UTC hour is close enough, it also waits for it and writes once more, to see the
-- hourly version open. Otherwise that part is left out: the conformance case that covers it needs
-- up to an hour, which no task has.
local RealTypes = require("../RealTypes")

local HOUR_MS = 3_600_000
-- The wait for the hour only starts when the task is younger than this.
local LATEST_START_SECONDS = 150

local measurement: RealTypes.Measurement = {
    name = "versionPerWrite",
    question = "Q6",
    fake = "one version per key and per UTC hour: the writes of one hour share their Version",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, "versionPerWrite"

        local first = store:SetAsync(key, { n = 1 })
        engine.wait(1)
        local second = store:SetAsync(key, { n = 2 })
        engine.wait(1)
        local _, info = store:UpdateAsync(key, function()
            return { n = 3 }
        end)
        local returnedMs = engine.nowMs()
        local third = if info then info.Version else ""
        local listed = #engine.listVersions(context.storeName, key)

        local distinct = 1 + (if second ~= first then 1 else 0) + (if third ~= second then 1 else 0)
        local fields: { [string]: unknown } = {
            distinctVersions = distinct,
            listedVersions = listed,
            updatedTimeMinusServerClockMs = if info then info.UpdatedTime - returnedMs else nil,
        }

        local toHour = (HOUR_MS - engine.nowMs() % HOUR_MS) / 1000
        local age = engine.clock() - context.started
        if toHour <= context.options.hourWindowSeconds and age < LATEST_START_SECONDS then
            engine.wait(toHour + 3)
            local fourth = store:SetAsync(key, { n = 4 })
            fields.acrossHour = {
                versionChanged = fourth ~= third,
                listedVersions = #engine.listVersions(context.storeName, key),
            }
        else
            fields.acrossHour = `not measured: the next UTC hour was {math.floor(toHour)} seconds away`
        end

        local perWrite = if distinct == 3
            then "Version changed at every write"
            elseif distinct == 1 then "Version stayed the same"
            else `Version took {distinct} values`
        return {
            reading = `over three writes in one hour, {perWrite}, and ListVersionsAsync lists {listed}`,
            fields = fields,
        }
    end,
}

return measurement
