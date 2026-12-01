-- The load and release times of the visits the game saw: from a player's join to the load of the
-- record, and from the player's leave to its release, the slowest of each and how many. Each
-- player counts once, with its first join, its first load, its first leave and the first release
-- after it.
local StudioTypes = require("./StudioTypes")

local function round(value: number): number
    return math.round(value * 100) / 100
end

local function measureVisits(events: { StudioTypes.Event }): { [string]: StudioTypes.Fact }
    local joined: { [number]: number } = {}
    local left: { [number]: number } = {}
    local loads: { number } = {}
    local releases: { number } = {}
    local loaded: { [number]: boolean } = {}
    local released: { [number]: boolean } = {}
    for _, event in events do
        local id = event.id
        if event.kind == "joined" and joined[id] == nil then
            joined[id] = event.at
        elseif event.kind == "loaded" and not loaded[id] and joined[id] ~= nil then
            loaded[id] = true
            table.insert(loads, event.at - joined[id])
        elseif event.kind == "left" and left[id] == nil then
            left[id] = event.at
        elseif event.kind == "released" and not released[id] and left[id] ~= nil then
            released[id] = true
            table.insert(releases, event.at - left[id])
        end
    end
    local facts: { [string]: StudioTypes.Fact } = { loads = #loads, releases = #releases }
    if #loads > 0 then
        facts.loadMaxSeconds = round(math.max(table.unpack(loads)))
    end
    if #releases > 0 then
        facts.releaseMaxSeconds = round(math.max(table.unpack(releases)))
    end
    return facts
end

return measureVisits
