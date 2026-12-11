-- The guild's members as one sequential object (P6, `checkSharedAnswers`): a join lists the player,
-- or is refused when the guild already lists `GUILD_MAX_MEMBERS`; a leave takes the player off; a
-- read answers who is listed. The bench's guild (`createCoreShared`).
local CoreAdapterFormat = require("../adapters/CoreAdapterFormat")
local LinearizableTypes = require("../libraries/LinearizableTypes")
local SharedAnswerFormat = require("./SharedAnswerFormat")
local SharedAnswerTypes = require("./SharedAnswerTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")
local sortedKeys = require("../game/sortedKeys")

local function key(members: SharedAnswerTypes.Members): string
    return `members {table.concat(sortedKeys(members), ",")}`
end

local membersModel: LinearizableTypes.Model<SharedAnswerTypes.Members, SharedAnswerTypes.MembersInput> = {
    init = {},
    step = function(
        members: SharedAnswerTypes.Members,
        input: SharedAnswerTypes.MembersInput
    ): (SharedAnswerTypes.Members, string)
        local after, answer = members, SharedAnswerFormat.DONE
        if input.kind == "join" then
            local count = 0
            for _ in members do
                count += 1
            end
            if count >= CoreAdapterFormat.GUILD_MAX_MEMBERS then
                answer = SharedAnswerFormat.REFUSED
            else
                after = table.clone(members)
                after[input.user] = true
            end
        elseif input.kind == "leave" then
            after = table.clone(members)
            after[input.user] = nil
        elseif input.kind == "read" then
            answer = key(members)
        else
            exhaustiveMatch(input.kind)
        end
        return after, answer
    end,
    key = key,
    -- A join of a player already listed changes nothing either, but the same join answered the
    -- same after a leave lists the player: only a refusal and a read never change the guild.
    observes = function(input: SharedAnswerTypes.MembersInput, answer: string): boolean
        return input.kind == "read" or answer == SharedAnswerFormat.REFUSED
    end,
}

return membersModel
