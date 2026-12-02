-- Reads the command line of `lune run order` (design 33.1):
--
--   <universeId> <store> <userId> <operation> <argsJson> <orderId> [options]
--
-- `<operation>` is the name of a declared operation (`Slice.name`), or `hold` or `lift` for the
-- other two kinds, whose `<argsJson>` must then be `null`. Options: `--by <sender>` (the sender
-- the quotas count, `support` by default), `--note <text>`, `--key <key>` (the key of a record
-- that is not a player's own profile, instead of `u<userId>`), `--api-key <key>`. Without
-- `--api-key` the key comes from the environment variable `ROBLOX_API_KEY`. Pure: the command or
-- the reason it cannot be read, which never quotes the key.
local CloudOrderFormat = require("./CloudOrderFormat")
local CloudOrderTypes = require("./CloudOrderTypes")
local NamingFormat = require("../../src/core/naming/NamingFormat")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local serde = require("@lune/serde")

local OPTIONS: { [string]: boolean } = { ["--by"] = true, ["--note"] = true, ["--key"] = true, ["--api-key"] = true }

-- The request the words ask for: `hold` and `lift` take no arguments, any other word is the name
-- of the operation to apply.
local function readRequest(
    operation: string,
    args: unknown,
    by: string,
    note: string?
): (OrdersTypes.OrderRequest?, string?)
    if (operation == "hold" or operation == "lift") and args ~= nil then
        return nil, `a {operation} order takes no arguments: write null`
    elseif operation == "hold" then
        return { kind = "hold", by = by, note = note }, nil
    elseif operation == "lift" then
        return { kind = "lift", by = by, note = note }, nil
    end
    return { kind = "apply", by = by, operation = operation, args = args, note = note }, nil
end

local function parseOrderArgs(args: { string }, env: { [string]: string? }): (CloudOrderTypes.OrderCommand?, string?)
    local positional: { string } = {}
    local options: { [string]: string } = {}
    local index = 1
    while index <= #args do
        local argument = args[index]
        if argument == "--" then
            index += 1
        elseif OPTIONS[argument] then
            local value = args[index + 1]
            if value == nil then
                return nil, `{argument} needs a value`
            end
            options[argument] = value
            index += 2
        elseif string.sub(argument, 1, 2) == "--" then
            return nil, `unknown option {argument}`
        else
            table.insert(positional, argument)
            index += 1
        end
    end
    if #positional ~= 6 then
        return nil, `expected 6 arguments (universe, store, user id, operation, arguments, order id), got {#positional}`
    end
    local universeId, store, userId, operation, argsJson, orderId = table.unpack(positional)
    if string.match(universeId, "^%d+$") == nil then
        return nil, "the universe id is not a number"
    elseif string.match(userId, "^%d+$") == nil then
        return nil, "the user id is not a number"
    end
    local decoded, orderArgs = pcall(serde.decode, "json" :: "json", argsJson)
    if not decoded then
        return nil, "the arguments are not JSON (write `null` for none)"
    end

    local by = options["--by"] or CloudOrderFormat.DEFAULT_BY
    local note: string? = options["--note"]
    local request: OrdersTypes.OrderRequest?, refusal: string? = readRequest(operation, orderArgs, by, note)
    if request == nil then
        return nil, refusal
    end

    local apiKey = options["--api-key"] or env[CloudOrderFormat.ENV_KEY]
    if apiKey == nil or apiKey == "" then
        return nil, `no API key: give --api-key or set {CloudOrderFormat.ENV_KEY}`
    end
    local key = options["--key"] or NamingFormat.PLAYER_PREFIX .. userId
    return {
        target = { universeId = universeId, store = store, key = key },
        orderId = orderId,
        request = request,
        apiKey = apiKey,
    },
        nil
end

return parseOrderArgs
