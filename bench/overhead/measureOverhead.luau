-- The six measures of the record overhead: fresh, typical and worst, for the library and for
-- ProfileStore, in that order. The library's records are the ones it wrote on the memory world
-- (the worst one grown from the typical one, `buildWorst`); ProfileStore's are built from its
-- code (`profileStoreRecord`) around the same game data. Lengths are those of the emulation of
-- HttpService:JSONEncode.
local OverheadTypes = require("./OverheadTypes")
local asTable = require("../../src/libraries/asTable")
local buildWorst = require("./buildWorst")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local measureRecord = require("./measureRecord")
local playFresh = require("./playFresh")
local playHour = require("./playHour")
local profileStoreRecord = require("./profileStoreRecord")

local PLAYERDATA: OverheadTypes.Layout =
    { library = "playerdata", dataField = "data", metaField = "meta", libraryKeys = {} }
local PROFILESTORE: OverheadTypes.Layout =
    { library = "profilestore", dataField = "Data", metaField = "MetaData", libraryKeys = { PurchaseIdCache = true } }

local function coinsOf(value: unknown): unknown
    local record = asTable(value)
    local data = if record ~= nil then asTable(record.data) else nil
    return if data ~= nil then data.coins else nil
end

local function measureOverhead(): { OverheadTypes.Measure }
    local fresh = playFresh()
    local typical = playHour()
    local worst = buildWorst(typical, encodeRobloxJson)
    return {
        measureRecord(fresh, PLAYERDATA, "fresh", encodeRobloxJson),
        measureRecord(typical, PLAYERDATA, "typical", encodeRobloxJson),
        measureRecord(worst, PLAYERDATA, "worst", encodeRobloxJson),
        measureRecord(profileStoreRecord("fresh", coinsOf(fresh)), PROFILESTORE, "fresh", encodeRobloxJson),
        measureRecord(profileStoreRecord("typical", coinsOf(typical)), PROFILESTORE, "typical", encodeRobloxJson),
        measureRecord(profileStoreRecord("worst", coinsOf(worst)), PROFILESTORE, "worst", encodeRobloxJson),
    }
end

return measureOverhead
