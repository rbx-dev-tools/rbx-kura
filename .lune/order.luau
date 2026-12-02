-- Places one support order in a record's key from outside the game, through Open Cloud (design
-- 33.1, docs/modules/orders.md). Run it from the repository root:
--
--   lune run order -- <universeId> <store> <userId> <operation> <argsJson> <orderId> [options]
--   lune run order -- 1234567890 mygame.players.production.v1 1234567890 Admin.giveCoins 100 ticket-4521
--   lune run order -- 1234567890 mygame.players.production.v1 1234567890 hold null ticket-4522 --note chargeback
--
-- Options: `--by <sender>`, `--note <text>`, `--key <key>`, `--api-key <key>` (see
-- tools/orders/parseOrderArgs.luau). The API key comes from `--api-key` or from ROBLOX_API_KEY,
-- needs read, create and update on the universe's data stores, and is never printed. Exits with 0
-- when the order is in the record (placed now, or already there: "Duplicate"), 1 when it was
-- refused or could not be placed (try again with the same order id), 2 when the command cannot be
-- read.
local CloudOrderFormat = require("../tools/orders/CloudOrderFormat")
local cloudStamp = require("../tools/orders/cloudStamp")
local liveTransport = require("../bench/cloud/liveTransport")
local parseOrderArgs = require("../tools/orders/parseOrderArgs")
local placeCloudOrderAsync = require("../tools/orders/placeCloudOrder")
local process = require("@lune/process")
local redact = require("../bench/cloud/redact")
local stdio = require("@lune/stdio")

local command, problem =
    parseOrderArgs(process.args, { [CloudOrderFormat.ENV_KEY] = process.env[CloudOrderFormat.ENV_KEY] })
if command == nil then
    stdio.ewrite(`order: {problem or "the command cannot be read"} (see the head of .lune/order.luau)\n`)
    process.exit(2)
end
assert(command, "exited above")

local result = placeCloudOrderAsync({
    transport = liveTransport(),
    apiKey = command.apiKey,
    target = command.target,
    written = cloudStamp(os.time()),
}, command.request, command.orderId)
local failure = if result.ok then nil else result.reason
local detail = if result.ok then nil else result.detail

local where = `{command.target.store}/{command.target.key}`
if failure == nil then
    stdio.write(`placed order {command.orderId} in {where}\n`)
    process.exit(0)
elseif failure == "Duplicate" then
    stdio.write(`order {command.orderId} was in {where} already ({tostring(detail)})\n`)
    process.exit(0)
end
local told = if detail ~= nil then `: {tostring(detail)}` else ""
stdio.ewrite(redact(`order {command.orderId} not placed in {where}: {failure}{told}\n`, { command.apiKey }))
process.exit(1)
