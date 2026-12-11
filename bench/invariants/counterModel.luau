-- The counter of eggs as one sequential object (P6, `checkSharedAnswers`): a hatch adds one and is
-- never refused; a read answers the count.
local LinearizableTypes = require("../libraries/LinearizableTypes")
local SharedAnswerFormat = require("./SharedAnswerFormat")
local SharedAnswerTypes = require("./SharedAnswerTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function key(count: number): string
    return `count {count}`
end

local counterModel: LinearizableTypes.Model<number, SharedAnswerTypes.CounterInput> = {
    init = 0,
    step = function(count: number, input: SharedAnswerTypes.CounterInput): (number, string)
        local after, answer = count, SharedAnswerFormat.DONE
        if input.kind == "hatch" then
            after = count + 1
        elseif input.kind == "read" then
            answer = key(count)
        else
            exhaustiveMatch(input.kind)
        end
        return after, answer
    end,
    key = key,
    observes = function(input: SharedAnswerTypes.CounterInput, _answer: string): boolean
        return input.kind == "read"
    end,
}

return counterModel
