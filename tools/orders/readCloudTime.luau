-- A time as Open Cloud writes it (RFC 3339: `2026-12-02T10:11:12.345Z`, or with an offset such as
-- `+01:00`), in milliseconds since the Unix epoch; nil for anything else. The order tool reads the
-- `revisionCreateTime` of an entry with it, the stamp the service gave the write that produced the
-- value, which the fold of A20 copies into the record (`foldClock`).

-- Days from 1970-01-01 to a date of the proleptic Gregorian calendar (H. Hinnant's algorithm).
local function daysFromCivil(year: number, month: number, day: number): number
    local y = if month <= 2 then year - 1 else year
    local era = (if y >= 0 then y else y - 399) // 400
    local yearOfEra = y - era * 400
    local dayOfYear = (153 * (if month > 2 then month - 3 else month + 9) + 2) // 5 + day - 1
    local dayOfEra = yearOfEra * 365 + yearOfEra // 4 - yearOfEra // 100 + dayOfYear
    return era * 146097 + dayOfEra - 719468
end

local function readCloudTime(text: unknown): number?
    if type(text) ~= "string" then
        return nil
    end
    local year, month, day, hour, minute, second, rest =
        string.match(text, "^(%d%d%d%d)%-(%d%d)%-(%d%d)[Tt](%d%d):(%d%d):(%d%d)(.*)$")
    if year == nil or rest == nil then
        return nil
    end
    local fraction, zone = string.match(rest, "^%.(%d+)(.*)$")
    if fraction == nil then
        fraction, zone = "0", rest
    end
    local offsetMinutes = 0
    if zone ~= "Z" and zone ~= "z" then
        local sign, offsetHours, offsetMins = string.match(zone or "", "^([%+%-])(%d%d):(%d%d)$")
        if sign == nil then
            return nil
        end
        offsetMinutes = (tonumber(offsetHours) or 0) * 60 + (tonumber(offsetMins) or 0)
        if sign == "-" then
            offsetMinutes = -offsetMinutes
        end
    end
    local days = daysFromCivil(tonumber(year) or 0, tonumber(month) or 0, tonumber(day) or 0)
    local seconds = days * 86400
        + (tonumber(hour) or 0) * 3600
        + (tonumber(minute) or 0) * 60
        + (tonumber(second) or 0)
        - offsetMinutes * 60
    local millis = math.floor((tonumber(`0.{fraction}`) or 0) * 1000 + 0.5)
    return seconds * 1000 + millis
end

return readCloudTime
