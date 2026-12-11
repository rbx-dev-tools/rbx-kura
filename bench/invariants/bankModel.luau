-- The guild's bank as one sequential object (P6, `checkSharedAnswers`): a deposit adds its coins; a
-- withdrawal takes its coins, or is refused when the bank holds fewer; a read answers what it holds.
-- The bench's guild (`createCoreShared`) in its simplest form, with no ledger.
local LinearizableTypes = require("../libraries/LinearizableTypes")
local SharedAnswerFormat = require("./SharedAnswerFormat")
local SharedAnswerTypes = require("./SharedAnswerTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function key(bank: number): string
    return `bank {bank}`
end

local bankModel: LinearizableTypes.Model<number, SharedAnswerTypes.BankInput> = {
    init = 0,
    step = function(bank: number, input: SharedAnswerTypes.BankInput): (number, string)
        local after, answer = bank, SharedAnswerFormat.DONE
        if input.kind == "deposit" then
            after = bank + input.amount
        elseif input.kind == "withdraw" then
            if bank < input.amount then
                answer = SharedAnswerFormat.REFUSED
            else
                after = bank - input.amount
            end
        elseif input.kind == "read" then
            answer = key(bank)
        else
            exhaustiveMatch(input.kind)
        end
        return after, answer
    end,
    key = key,
    observes = function(input: SharedAnswerTypes.BankInput, answer: string): boolean
        return input.kind == "read" or answer == SharedAnswerFormat.REFUSED
    end,
}

return bankModel
