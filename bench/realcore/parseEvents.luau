-- Reads the events out of what the tasks printed and returned: the lines that carry the prefix,
-- each one JSON. Any other line is the chatter of a server and is ignored. An event that comes
-- twice (printed, then returned) counts once. Returns the events in the order of their wall
-- clocks, and how many lines carried the prefix and could not be read.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local asTable = require("../../src/libraries/asTable")

local function parseEvents(lines: { string }, decode: (json: string) -> unknown): ({ CoreRunTypes.Event }, number)
    local events: { CoreRunTypes.Event } = {}
    local unreadable = 0
    local seen: { [string]: boolean } = {}
    local prefix = CoreRunFormat.RECORD_PREFIX

    for _, line in lines do
        local at = string.find(line, prefix, 1, true)
        if at == nil then
            continue
        end
        local json = string.sub(line, at + #prefix)
        if seen[json] then
            continue
        end
        seen[json] = true

        local ok, decoded = pcall(decode, json)
        local fields = if ok then asTable(decoded) else nil
        local role = if fields then fields.role else nil
        local scenario = if fields then fields.scenario else nil
        local name = if fields then fields.name else nil
        local count = if fields then fields.n else nil
        local wall = if fields then fields.at else nil
        local t = if fields then fields.t else nil
        if
            type(role) ~= "string"
            or type(scenario) ~= "string"
            or type(name) ~= "string"
            or type(count) ~= "number"
            or type(wall) ~= "number"
            or type(t) ~= "number"
        then
            unreadable += 1
            continue
        end
        local held: CoreRunTypes.Fields = {}
        local raw: { [unknown]: unknown } = asTable(if fields then fields.fields else nil) or {}
        for key, value in raw do
            if type(key) == "string" then
                held[key] = value
            end
        end
        table.insert(events, {
            kind = "event" :: "event",
            role = role,
            scenario = scenario,
            name = name,
            n = count,
            at = wall,
            t = t,
            fields = held,
        })
    end

    table.sort(events, function(a: CoreRunTypes.Event, b: CoreRunTypes.Event): boolean
        if a.at ~= b.at then
            return a.at < b.at
        elseif a.role ~= b.role then
            return a.role < b.role
        end
        return a.n < b.n
    end)
    return events, unreadable
end

return parseEvents
