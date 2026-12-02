-- Writes a record's new value through Open Cloud, on the condition that the entry is still what
-- the read found: a found entry is updated with the etag of that read, an absent one is created,
-- which the service refuses when the key exists. Never a blind set. The user ids and the
-- attributes go with the value, since an update clears those it does not carry. Yields.
--
-- Only a 429 is asked again (`send`): after a 5xx the write may have landed, and answering
-- "Failed" lets the caller try again with the same order id, which then answers "Duplicate". A
-- 400, 404, 409 or 412 is a refusal: the entry changed or was removed since the read, or the
-- request was turned down for good, which the next read tells apart (`sendCloudOrder`).
local CloudOrderFormat = require("./CloudOrderFormat")
local CloudOrderTypes = require("./CloudOrderTypes")
local describeAnswer = require("./describeAnswer")
local entryUrl = require("./entryUrl")
local send = require("../../bench/cloud/send")
local serde = require("@lune/serde")

local REFUSALS: { [number]: boolean } = { [400] = true, [404] = true, [409] = true, [412] = true }

local function writeEntry(
    call: CloudOrderTypes.CloudCall,
    read: CloudOrderTypes.EntryRead,
    value: unknown,
    userIds: { number },
    metadata: { [string]: unknown }
): (CloudOrderTypes.WriteOutcome, string)
    local body: { [string]: unknown } = { value = value }
    -- An empty list or map is left out: Lune writes both as `[]`, and leaving them out clears
    -- nothing that was there.
    if #userIds > 0 then
        local users: { string } = {}
        for _, userId in userIds do
            table.insert(users, CloudOrderFormat.USER_PREFIX .. string.format("%d", userId))
        end
        body.users = users
    end
    if next(metadata) ~= nil then
        body.attributes = metadata
    end
    local found = read.kind == "Found"
    if read.kind == "Found" then
        body.etag = read.etag
    end
    local encoded, text = pcall(serde.encode, "json" :: "json", body)
    if not encoded then
        return "Failed", `the new value cannot be written as JSON: {text}`
    end
    local response = send(call.transport, {
        url = entryUrl(call.target, not found),
        method = if found then "PATCH" else "POST",
        headers = { ["x-api-key"] = call.apiKey, ["Content-Type"] = "application/json" },
        body = text,
    }, false)
    if response.ok then
        return "Written", ""
    end
    local detail = describeAnswer(if found then "update" else "creation", response, call.apiKey)
    return if REFUSALS[response.statusCode] then "Refused" else "Failed", detail
end

return writeEntry
