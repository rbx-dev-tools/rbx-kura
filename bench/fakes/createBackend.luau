-- The service side of the fake data stores: what every server of the experience shares.
--
-- Each call is one atomic operation at the true time it runs. It keeps, per key: the value, a
-- counter that changes on every write (what UpdateAsync compares to detect a conflict), the service
-- clock's creation and update times, and the versions. A key gets one version per UTC hour: the
-- first write of an hour opens a version and keeps the previous hour's last value as a backup, the
-- later writes of that hour replace the value in place.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local createKeyInfo = require("./createKeyInfo")
local deepCopy = require("./deepCopy")
local stableEncode = require("./stableEncode")

type Written = { at: number, bytes: number }

type Record = {
    value: unknown,
    writes: number,
    createdMs: number,
    updatedMs: number,
    version: string,
    versionHour: number,
    versionCreatedMs: number,
    userIds: { number },
    backups: { DataStoreTypes.VersionInfo },
    written: { Written },
}

local function createBackend(
    scheduler: SimTypes.Scheduler,
    limits: DataStoreTypes.Limits,
    onCommit: (commit: DataStoreTypes.Commit) -> ()
): DataStoreTypes.Backend
    local stores: { [string]: { [string]: Record } } = {}
    local versionCount = 0

    local function serviceMs(): number
        return math.floor((SimFormat.EPOCH_SECONDS + scheduler.now()) * 1000)
    end

    local function find(store: string, key: string): Record?
        local records = stores[store]
        return if records then records[key] else nil
    end

    local function infoOf(record: Record): DataStoreTypes.KeyInfo
        return createKeyInfo(record.version, record.createdMs, record.updatedMs, record.userIds)
    end

    local function nextVersion(): string
        versionCount += 1
        return string.format("%016X", versionCount)
    end

    local function read(store: string, key: string): (unknown, DataStoreTypes.KeyInfo?, number)
        local record = find(store, key)
        if record == nil then
            return nil, nil, 0
        end
        if record.value == nil then
            return nil, nil, record.writes
        end
        return deepCopy(record.value), infoOf(record), record.writes
    end

    -- Counts the bytes written to the key in the last minute, and refuses the write that passes the limit.
    local function charge(record: Record, bytes: number)
        local now = scheduler.now()
        local kept: { Written } = {}
        local total = bytes
        for _, written in record.written do
            if written.at > now - 60 then
                table.insert(kept, written)
                total += written.bytes
            end
        end
        record.written = kept
        if total > limits.keyBytesPerMinute then
            error(DataStoreFormat.ERROR_KEY_THROUGHPUT, 0)
        end
        table.insert(kept, { at = now, bytes = bytes })
    end

    local function write(
        store: string,
        key: string,
        value: unknown,
        userIds: { number }?,
        writer: string,
        op: string
    ): DataStoreTypes.KeyInfo
        local bytes = #stableEncode(value)
        if bytes > limits.valueBytes then
            error(DataStoreFormat.ERROR_VALUE_TOO_LARGE, 0)
        end
        local nowMs = serviceMs()
        local hour = nowMs // 3_600_000
        local records = stores[store]
        if records == nil then
            records = {}
            stores[store] = records
        end
        local record = records[key]
        if record == nil then
            record = {
                value = nil,
                writes = 0,
                createdMs = nowMs,
                updatedMs = nowMs,
                version = nextVersion(),
                versionHour = hour,
                versionCreatedMs = nowMs,
                userIds = {},
                backups = {},
                written = {},
            }
            records[key] = record
        end
        charge(record, bytes)
        if record.versionHour ~= hour then
            table.insert(record.backups, {
                version = record.version,
                createdMs = record.versionCreatedMs,
                value = record.value,
            })
            record.version = nextVersion()
            record.versionHour = hour
            record.versionCreatedMs = nowMs
        end
        if record.value == nil then
            record.createdMs = nowMs
        end
        record.value = deepCopy(value)
        record.writes += 1
        record.updatedMs = nowMs
        record.userIds = if userIds then table.clone(userIds) else {}
        onCommit({ store = store, key = key, writer = writer, op = op, value = deepCopy(value) })
        return infoOf(record)
    end

    local function remove(store: string, key: string, writer: string): (unknown, DataStoreTypes.KeyInfo?)
        local record = find(store, key)
        if record == nil or record.value == nil then
            return nil, nil
        end
        local value, info = record.value, infoOf(record)
        local nowMs = serviceMs()
        table.insert(record.backups, { version = record.version, createdMs = record.versionCreatedMs, value = value })
        record.version = nextVersion()
        record.versionHour = nowMs // 3_600_000
        record.versionCreatedMs = nowMs
        record.value = nil
        record.writes += 1
        record.updatedMs = nowMs
        onCommit({ store = store, key = key, writer = writer, op = "RemoveAsync", value = nil })
        return deepCopy(value), info
    end

    return {
        read = read,
        write = write,
        remove = remove,
        writeCount = function(store: string, key: string): number
            local record = find(store, key)
            return if record then record.writes else 0
        end,
        versions = function(store: string, key: string): { DataStoreTypes.VersionInfo }
            local record = find(store, key)
            if record == nil then
                return {}
            end
            local list = table.clone(record.backups)
            if record.value ~= nil then
                table.insert(list, {
                    version = record.version,
                    createdMs = record.versionCreatedMs,
                    value = deepCopy(record.value),
                })
            end
            return list
        end,
        keys = function(store: string): { string }
            local names: { string } = {}
            local records: { [string]: Record } = stores[store] or {}
            for key, record in records do
                if record.value ~= nil then
                    table.insert(names, key)
                end
            end
            table.sort(names)
            return names
        end,
    }
end

return createBackend
