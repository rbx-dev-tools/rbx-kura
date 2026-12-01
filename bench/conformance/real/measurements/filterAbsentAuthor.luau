-- Whether `TextService:FilterStringAsync` accepts an author who is not in the server, and with
-- which `Enum.TextFilterContext` (requirement E11, design 25): Roblox's documentation says neither.
-- A Luau execution task has no player at all, so every author is absent by construction: the case
-- a server meets when it shows a sign written by someone who left.
--
-- For each context, each author and each text, it notes whether the filter answered or raised, and
-- what `GetNonChatStringForBroadcastAsync` and `GetNonChatStringForUserAsync` gave: the text, or
-- the error. The author id is made up, of the right shape; an id of 0 is there to see the error
-- the service gives for an author that cannot exist.
local PlayerTextTypes = require("../../../../src/modules/playerText/PlayerTextTypes")
local RealTypes = require("../RealTypes")
local safeCall = require("../../../../src/libraries/safeCall")

local AUTHORS = { 1234567890, 0 }
-- A viewer who is not in the server either.
local VIEWER = 2345678901
local TEXTS: { { name: string, text: string } } = {
    { name = "plain", text = "hello from the conformance suite" },
    { name = "digits", text = "my number is 555 0100 1234" },
}
-- How much of an error text is kept.
local ERROR_LENGTH = 160

local function describeCall(call: () -> string): string
    local caught = safeCall(call)
    if caught.ok then
        return `ok: {caught.value}`
    end
    return `raised: {string.sub(caught.failure.message, 1, ERROR_LENGTH)}`
end

-- Every author and text in one context: what each call gave, and whether the plain text of the
-- absent author was accepted.
local function inContext(
    filter: PlayerTextTypes.TextFilter,
    filterContext: PlayerTextTypes.FilterContext
): ({ [string]: unknown }, boolean)
    local byContext: { [string]: unknown } = {}
    local accepted = false
    for _, author in AUTHORS do
        local byAuthor: { [string]: unknown } = {}
        byContext[tostring(author)] = byAuthor
        for _, sample in TEXTS do
            local filtered = safeCall(function(): PlayerTextTypes.FilteredText
                return filter.filter(sample.text, author, filterContext)
            end)
            if not filtered.ok then
                byAuthor[sample.name] = { filter = `raised: {string.sub(filtered.failure.message, 1, ERROR_LENGTH)}` }
                continue
            end
            local result = filtered.value
            byAuthor[sample.name] = {
                filter = "ok",
                broadcast = describeCall(result.broadcast),
                forViewer = describeCall(function(): string
                    return result.forUser(VIEWER)
                end),
                forAuthor = describeCall(function(): string
                    return result.forUser(author)
                end),
            }
            accepted = accepted or (author ~= 0 and sample.name == "plain")
        end
    end
    return byContext, accepted
end

local measurement: RealTypes.Measurement = {
    name = "filterAbsentAuthor",
    question = "-",
    fake = "the filter accepts any author over 0 in either context and hides nothing",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local filter = context.engine.textFilter
        local public, publicAccepted = inContext(filter, "PublicChat")
        local private, privateAccepted = inContext(filter, "PrivateChat")
        local accepted: { string } = {}
        if publicAccepted then
            table.insert(accepted, "PublicChat")
        end
        if privateAccepted then
            table.insert(accepted, "PrivateChat")
        end
        local reading = if #accepted == 0
            then "FilterStringAsync raised for an absent author in every context"
            else `FilterStringAsync answered for an absent author in {table.concat(accepted, " and ")}`
        return {
            reading = `{reading}; the fields hold what each string call gave`,
            fields = { PublicChat = public, PrivateChat = private },
        }
    end,
}

return measurement
