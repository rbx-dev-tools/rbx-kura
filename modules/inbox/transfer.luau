-- Declares a transfer: a debit operation paired with the credit operation that gives the target
-- what the debit took (design 11.3). The name is unique in the game. The credit is stored by its
-- name in every entry, so it must keep that name for as long as an entry may be on its way.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")

local function transfer(state: InboxTypes.State, definition: InboxTypes.TransferDefinition): InboxTypes.Transfer
    local name = definition.name
    if type(name) ~= "string" or name == "" then
        error("a transfer needs a name: a string that is not empty", 0)
    elseif state.transfers[name] ~= nil then
        error(`the transfer "{name}" is declared twice`, 0)
    end
    local declared: InboxTypes.Transfer = {
        name = name,
        debit = definition.debit.name,
        credit = definition.credit.name,
        channel = definition.channel or InboxFormat.DEFAULT_CHANNEL,
    }
    state.transfers[name] = declared
    return declared
end

return transfer
