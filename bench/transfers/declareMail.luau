-- The messages of the test game: a transfer whose debit moves no value. What must hold for it is
-- delivery exactly once and, for one pair, in the order written.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("../standin/StandinTypes")
local TransferGameTypes = require("./TransferGameTypes")
local shaped = require("./shaped")

type Mail = TransferGameTypes.Mail
type LetterArgs = TransferGameTypes.LetterArgs

local DEFAULT: Mail = { wrote = {}, letters = {} }
local ARGS: LetterArgs = { from = "", to = "", n = 0 }

local function write(data: unknown, args: unknown): (unknown, unknown)
    local mail, letter = shaped(DEFAULT, data), shaped(ARGS, args)
    local wrote = table.clone(mail.wrote)
    table.insert(wrote, `{letter.to}:{letter.n}`)
    local new: Mail = { wrote = wrote, letters = mail.letters }
    return new, nil
end

local function receive(data: unknown, args: unknown): (unknown, unknown)
    local mail, letter = shaped(DEFAULT, data), shaped(ARGS, args)
    local letters = table.clone(mail.letters)
    table.insert(letters, `{letter.from}:{letter.n}`)
    local new: Mail = { wrote = mail.wrote, letters = letters }
    return new, nil
end

local function declareMail(standin: StandinTypes.Standin, inbox: InboxTypes.Inbox): InboxTypes.Transfer
    standin.slice({ key = "mail", default = DEFAULT })
    local writeLetter = standin.operation({ name = "Mail.write", slice = "mail", run = write })
    local receiveLetter = standin.operation({ name = "Mail.receive", slice = "mail", run = receive })
    return inbox.transfer({ name = "Mail.letter", debit = writeLetter, credit = receiveLetter, channel = "mail" })
end

return declareMail
