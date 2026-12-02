-- The checks of `slice.update` that a value a `beforeSave` collector handed over has not been
-- through yet (requirements A3, A14, A27, E7), after its slice's validator and stored form
-- (`checkSlice`): the game's `allow` hooks, asked about an update of the slice; the size of the
-- whole record; and what its valuables lost (`lowered`, measured inside the yield check). A value
-- that lowers an amount or drops a unique item is refused with `strictUpdates` (Studio and tests),
-- where a plain update raises, because the save must go on; elsewhere it is kept, counted and
-- reported, as an update is (`reportLowered`). Answers the reason that refuses it and why, or nil.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local askAllow = require("../store/askAllow")
local isMandatory = require("../store/isMandatory")
local originOf = require("../store/originOf")
local recordRefusal = require("./recordRefusal")
local reportLowered = require("../store/reportLowered")

local function checkCollected(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    value: unknown,
    lowered: string?
): (KuraTypes.Reason?, string?)
    if #context.allowHooks > 0 then
        local origin: KuraTypes.Origin = originOf(context, "game")
        local refused: KuraTypes.Reason? = askAllow(context, {
            id = session.id,
            record = session.handle.record,
            slice = key,
            operation = nil,
            args = nil,
            counterpart = nil,
            origin = origin,
            mandatory = isMandatory(origin),
        })
        if refused ~= nil then
            return refused, "an allow hook refused it"
        end
    end
    local tooLarge: KuraTypes.Reason?, why = recordRefusal(context, session, key, value, nil)
    if tooLarge ~= nil then
        return tooLarge, why
    end
    if lowered ~= nil then
        if context.strictUpdates then
            return "Invalid", `it lowers {lowered}: value leaves through an operation (A3)`
        end
        reportLowered(context, session, key, lowered)
    end
    return nil, nil
end

return checkCollected
