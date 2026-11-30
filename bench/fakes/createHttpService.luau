-- Roblox's HttpService, for what a data library uses of it: GUIDs from the seeded source, and JSON.
local SimTypes = require("../sim/SimTypes")
local serde = require("@lune/serde")

local function hex(random: SimTypes.Prng, digits: number): string
    local parts: { string } = {}
    for index = 1, digits do
        parts[index] = string.format("%X", random.integer(0, 15))
    end
    return table.concat(parts)
end

-- The table is read by untyped library code, so it is `any` at this boundary.
local function createHttpService(random: SimTypes.Prng): { [string]: any }
    return {
        GenerateGUID = function(_: any, wrapInBraces: boolean?): string
            local guid = `{hex(random, 8)}-{hex(random, 4)}-{hex(random, 4)}-{hex(random, 4)}-{hex(random, 12)}`
            return if wrapInBraces == false then guid else `\{{guid}\}`
        end,
        JSONEncode = function(_: any, value: any): string
            return serde.encode("json", value)
        end,
        JSONDecode = function(_: any, text: string): any
            return serde.decode("json", text)
        end,
    }
end

return createHttpService
