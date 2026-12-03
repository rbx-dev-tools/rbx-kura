-- The player uses the shared values of the game (capability `shared`, design 34), as a scenario
-- asks with `args.text`: "deposit" or "withdraw" coins of the guild's bank, "toggle" (join the
-- guild, or leave it when the record says the player is in it), or "hatch" an egg, which the
-- counter of the game counts through the player's record. Recorded when the library accepts it (`bankDeposit` for a deposit, the coins
-- leaving the record; `shared` otherwise) and again when it settles (`sharedEnd`, the result).
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")

local useShared: GameContextTypes.Action = function(context, slot, session, args)
    local library = context.library
    local port = if library ~= nil then library.shared else nil
    local what = if args ~= nil then args.text else nil
    if port == nil or what == nil then
        return
    end
    local id = context.world.nextId(what)
    local function settled(result: string)
        context.record(slot.userId, { kind = "sharedEnd", id = id, detail = what, result = result })
    end
    local refused: string?
    local operation, kind = what, "shared"
    local amount: number? = nil
    if what == "hatch" then
        refused = port.applyFor(session, what, { id = id }, settled)
    else
        local data = session.read()
        local mark: string? = nil
        if what == "deposit" then
            if data.coins < 1 then
                return
            end
            kind = "bankDeposit"
            amount = context.random.integer(1, math.min(data.coins, GameFormat.MAX_TRANSFER))
        elseif what == "withdraw" then
            amount = context.random.integer(1, GameFormat.MAX_TRANSFER)
        else
            operation = if data.guild ~= nil then "leave" else "join"
            -- A leave names the mark it saw; a join is its own mark (`guildMark`).
            mark = data.guild
        end
        local change: GameTypes.OperationArgs = {
            id = id,
            amount = amount,
            user = if amount == nil then slot.userId else nil,
            text = mark,
        }
        refused = port.applyFor(session, operation, change, settled)
    end
    if refused == nil then
        context.record(slot.userId, { kind = kind, id = id, amount = amount or 1, detail = operation })
    end
end

return useShared
