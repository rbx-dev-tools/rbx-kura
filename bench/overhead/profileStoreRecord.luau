-- ProfileStore's stored record, built by hand from its code and never by running it: the upstream
-- shape of ProfileStore 1.0.3 as `bench/reference/profilestore/ProfileStore.luau` writes it, without
-- the two fields Scribe's patch adds (`MetaData.Generation`, a GUID, and `MetaData.WriteIndex`). The
-- lines cited are of that file.
--
--   Data                 the template, then the game's data (line 2203); the game's own keys
--   MetaData             set at creation (lines 2203 to 2211): ProfileCreateTime, SessionLoadCount,
--                        ActiveSession = { PlaceId, JobId, GUID } (line 2168, the GUID of
--                        `GenerateGUID(false)`, line 2127, with no braces), ForceLoadSession
--                        { PlaceId, JobId } while a server asks for the profile (line 2187),
--                        LastUpdate (line 1045), MetaTags = {} (line 2210)
--   GlobalUpdates        { update index, { { update index, data }, ... } }, from { 0, {} } (line 621)
--   RobloxMetaData       copied into the value at every save (line 1014)
--   UserIds              the same (line 1015); the game adds the player's id (`AddUserId`, line 183)
--   WasOverwritten       false, set at every write of an existing profile (line 638)
--
-- `PurchaseIdCache` is the list its guide keeps in `Data` for developer products, at most 100 ids
-- (https://madstudioroblox.github.io/ProfileStore/devproducts/). `case` sets what varies: the
-- purchases in the cache, the global updates waiting, and whether a server asks for the profile.
local OverheadFormat = require("./OverheadFormat")
local OverheadTypes = require("./OverheadTypes")

local CREATED = 1_800_000_000

local function profileStoreRecord(case: OverheadTypes.CaseName, coins: unknown): { [string]: unknown }
    local purchases = if case == "fresh"
        then 0
        elseif case == "typical" then OverheadFormat.PURCHASES
        else OverheadFormat.PROFILESTORE_PURCHASE_CACHE
    local cache: { string } = {}
    for n = 1, purchases do
        table.insert(cache, string.format(`%0{OverheadFormat.PURCHASE_ID_LENGTH}x`, n))
    end
    local data: { [string]: unknown } = { coins = coins }
    if case ~= "fresh" then
        data.PurchaseIdCache = cache
    end
    -- Arrays of a place id and strings, as ProfileStore writes its session tags.
    local activeSession: { unknown } = { 1234567890, OverheadFormat.JOB, "3e1a8f2c-7b4d-4c9e-a1f0-5d6b2e8c9a47" }
    local forceLoadSession: { unknown } = { 1234567890, OverheadFormat.OTHER_JOB }
    local metaData: { [string]: unknown } = {
        ProfileCreateTime = CREATED,
        SessionLoadCount = if case == "fresh" then 1 else 2,
        ActiveSession = activeSession,
        LastUpdate = CREATED + OverheadFormat.HOUR_SECONDS,
        MetaTags = {},
    }
    -- The worst case: another server asks for the profile, and as many gifts wait as the inbox of
    -- the library holds at most, each with the arguments of the library's gifts.
    local updates: { unknown } = {}
    if case == "worst" then
        metaData.ForceLoadSession = forceLoadSession
        for n = 1, 100 do
            local update: { unknown } = { n, { from = 2_000_000_000 + n, amount = OverheadFormat.GIFT_AMOUNT } }
            table.insert(updates, update)
        end
    end
    -- The update index, then the list: an array of two kinds of values.
    local globalUpdates: { unknown } = { #updates, updates }
    return {
        Data = data,
        MetaData = metaData,
        GlobalUpdates = globalUpdates,
        RobloxMetaData = {},
        UserIds = { OverheadFormat.PLAYER },
        WasOverwritten = false,
    }
end

return profileStoreRecord
