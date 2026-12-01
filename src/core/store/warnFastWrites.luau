-- The Studio warning of requirement A5: a record that keeps more than `ControlFormat.FAST_WRITES`
-- writes within `ControlFormat.FAST_WRITES_SECONDS` warns once, naming the record. Writes that fast
-- are a value that changes every frame kept in the record, or changes that belong in one
-- `applyAll`; each one is a change for the next save and for the listeners of `changed`.
local ControlFormat = require("../control/ControlFormat")
local SessionTypes = require("../session/SessionTypes")

local function warnFastWrites(context: SessionTypes.Context, session: SessionTypes.Session)
    if context.environment ~= "studio" then
        return
    end
    local now = context.services.clocks.clock()
    local rate = context.writeRates[session]
    if rate == nil or now - rate.start > ControlFormat.FAST_WRITES_SECONDS then
        local warned = rate ~= nil and rate.warned
        rate = { start = now, count = 0, warned = warned }
        context.writeRates[session] = rate
    end
    rate.count += 1
    if rate.count > ControlFormat.FAST_WRITES and not rate.warned then
        rate.warned = true
        context.services.report.warn(
            `{session.name.key} kept {rate.count} writes within {ControlFormat.FAST_WRITES_SECONDS} s: `
                .. "keep a value that changes every frame out of the record, or batch the changes in one applyAll (A5)"
        )
    end
end

return warnFastWrites
