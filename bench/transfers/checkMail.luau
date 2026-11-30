-- Messages across the stored records (requirements T3, E2): every letter whose writing is durable
-- arrived exactly once or is on its way, and the letters of one pair arrived in the order they
-- were written.
--
--   T1  a letter arrived that no record wrote
--   T3  a letter arrived twice, or was written and neither arrived nor is on its way
--   E2  two letters of one pair arrived out of order
local TransferGameTypes = require("./TransferGameTypes")
local TransferTypes = require("./TransferTypes")
local shaped = require("./shaped")

local SAMPLE: TransferGameTypes.Mail = { wrote = {}, letters = {} }
local ARGS: TransferGameTypes.LetterArgs = { from = "", to = "", n = 0 }

local function checkMail(
    stored: { TransferTypes.Stored },
    transit: { [string]: TransferTypes.InTransit },
    violations: { TransferTypes.Violation }
)
    -- "<source>><target>:<n>" -> times it arrived or is on its way, and whether it was written.
    local arrived: { [string]: number } = {}
    local written: { [string]: boolean } = {}
    for _, one in stored do
        local data = one.record.data.mail
        local mail = if data ~= nil then shaped(SAMPLE, data) else SAMPLE
        for _, letter in mail.wrote do
            local target, n = string.match(letter, "^(.*):(%d+)$")
            written[`{one.name}>{target}:{n}`] = true
        end
        local last: { [string]: number } = {}
        for _, letter in mail.letters do
            local source, text = string.match(letter, "^(.*):(%d+)$")
            local n = tonumber(text) or 0
            if source ~= nil then
                local id = `{source}>{one.name}:{text}`
                arrived[id] = (arrived[id] or 0) + 1
                if n < (last[source] or 0) then
                    table.insert(violations, {
                        id = "E2",
                        rule = "the letters of a pair arrived out of order",
                        detail = `{id} arrived after letter {last[source]}`,
                    })
                end
                last[source] = math.max(last[source] or 0, n)
            end
        end
    end
    for _, onWay in transit do
        if onWay.entry.operation == "Mail.receive" then
            local letter = shaped(ARGS, onWay.entry.args)
            local id = `{letter.from}>{letter.to}:{string.format("%d", letter.n)}`
            arrived[id] = (arrived[id] or 0) + 1
        end
    end

    for id, times in arrived do
        if not written[id] then
            table.insert(violations, { id = "T1", rule = "a credit is durable without its debit", detail = id })
        elseif times > 1 then
            table.insert(violations, { id = "T3", rule = "a letter was delivered more than once", detail = id })
        end
    end
    for id in written do
        if arrived[id] == nil then
            table.insert(violations, {
                id = "T3",
                rule = "a letter was lost: written durably, not arrived and not on its way",
                detail = id,
            })
        end
    end
end

return checkMail
