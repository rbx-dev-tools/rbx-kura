-- A stored form as a snapshot file gives it back (design 30.8): its buffers in their JSON form
-- (`encodeSnapshot`), then through the game's JSON encoder and decoder, so it compares with what a
-- file holds. Answers nil and what went wrong when the encoder or the decoder raises.
local TestingTypes = require("./TestingTypes")
local encodeSnapshot = require("./encodeSnapshot")
local safeCall = require("../libraries/safeCall")

local function throughJson(json: TestingTypes.Json, stored: unknown): (unknown, string?)
    local encodeFailure, text = safeCall(json.encode, encodeSnapshot(stored))
    if encodeFailure ~= nil or text == nil then
        return nil, `the JSON encoder refuses it: {if encodeFailure ~= nil then encodeFailure.message else "no text"}`
    end
    local decodeFailure, back = safeCall(json.decode, text)
    if decodeFailure ~= nil then
        return nil, `the JSON decoder refuses what the encoder wrote: {decodeFailure.message}`
    end
    return back, nil
end

return throughJson
