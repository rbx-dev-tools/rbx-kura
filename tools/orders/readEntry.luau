-- Reads a record's entry through Open Cloud: its value, its etag (the version a conditional write
-- names) and its key info (user ids and attributes, which the write must send back or they are
-- cleared), and the stamp of the revision it holds (`revisionCreateTime`), which the fold of A20
-- copies into the record. A missing entry, or one whose last revision is a removal, is absent.
-- Yields; a 429 or a 5xx is asked again (`send`), since a read changes nothing.
local CloudOrderFormat = require("./CloudOrderFormat")
local CloudOrderTypes = require("./CloudOrderTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local decodeJson = require("../../bench/cloud/decodeJson")
local describeAnswer = require("./describeAnswer")
local entries = require("../../bench/cloud/entries")
local entryUrl = require("./entryUrl")
local readCloudTime = require("./readCloudTime")
local send = require("../../bench/cloud/send")

local function readUserIds(users: unknown): { number }
    local userIds: { number } = {}
    for _, user in entries(users) do
        if type(user) == "string" then
            local digits = string.match(user, `^{CloudOrderFormat.USER_PREFIX}(%d+)$`)
            local userId = if digits ~= nil then tonumber(digits) else nil
            if userId ~= nil then
                table.insert(userIds, userId)
            end
        end
    end
    return userIds
end

local function readAttributes(attributes: unknown): { [string]: unknown }
    local metadata: { [string]: unknown } = {}
    for name, attribute in entries(attributes) do
        if type(name) == "string" then
            metadata[name] = attribute
        end
    end
    return metadata
end

local function keyInfo(
    etag: string,
    createdMs: number,
    updatedMs: number,
    userIds: { number },
    metadata: { [string]: unknown }
): ServiceTypes.KeyInfo
    return {
        Version = etag,
        -- Open Cloud gives times as text (`readCloudTime`). 0 when it gave none: the fold of A20
        -- then leaves the record's clock as it is (`foldClock`).
        CreatedTime = createdMs,
        UpdatedTime = updatedMs,
        GetUserIds = function(_: ServiceTypes.KeyInfo): { number }
            return table.clone(userIds)
        end,
        GetMetadata = function(_: ServiceTypes.KeyInfo): { [string]: unknown }
            return table.clone(metadata)
        end,
    }
end

local function readEntry(call: CloudOrderTypes.CloudCall): CloudOrderTypes.EntryRead
    local response = send(call.transport, {
        url = entryUrl(call.target, false),
        method = "GET",
        headers = { ["x-api-key"] = call.apiKey },
    }, true)
    if response.statusCode == 404 then
        return { kind = "Absent" }
    elseif not response.ok then
        return { kind = "Failed", detail = describeAnswer("read", response, call.apiKey) }
    end
    local fields = decodeJson(response.body)
    if fields == nil then
        return { kind = "Failed", detail = "the answer to the read is not a JSON object" }
    elseif fields.state == "DELETED" then
        return { kind = "Absent" }
    end
    local etag = fields.etag
    if type(etag) ~= "string" or etag == "" then
        return { kind = "Failed", detail = "the answer to the read carries no etag" }
    end
    local createdMs = readCloudTime(fields.createTime) or 0
    local updatedMs = readCloudTime(fields.revisionCreateTime) or 0
    local info = keyInfo(etag, createdMs, updatedMs, readUserIds(fields.users), readAttributes(fields.attributes))
    return { kind = "Found", value = fields.value, etag = etag, info = info }
end

return readEntry
