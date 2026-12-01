-- What the filter answers for one text of one author (design 25): `FilterStringAsync` is called
-- once per text and author while its answer is kept, however many viewers ask at the same time.
-- Yields. A failure is kept too, so nothing is shown and the filter is not asked again before
-- `FAILURE_RETRY_SECONDS`. The cache keeps at most `maxEntries` texts, dropping the oldest.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerTextTypes = require("./PlayerTextTypes")
local createGate = require("../../libraries/createGate")
local safeCall = require("../../libraries/safeCall")

-- The gate of a filter that is running, typed by what it carries.
local createFiltering: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<PlayerTextTypes.Filtered> = createGate

local function filterOnce(
    state: PlayerTextTypes.State,
    entry: PlayerTextTypes.Entry,
    key: string
): PlayerTextTypes.Filtered
    local cached = state.cache[key]
    if cached ~= nil then
        return cached
    end
    local running = state.filtering[key]
    if running ~= nil then
        return running.await()
    end
    local gate = createFiltering(state.resume)
    state.filtering[key] = gate
    local answered = safeCall(state.filter.filter, entry.text, entry.author, state.context)
    local filtered: PlayerTextTypes.Filtered = { at = state.clock(), result = nil, shown = {}, refused = {} }
    if answered.ok then
        filtered.result = answered.value
    else
        state.report.count("playerText.filterFailed", 1)
        state.report.warn(`the filter failed on a text of {entry.author}: {answered.failure.traceback}`)
    end
    state.cache[key] = filtered
    table.insert(state.order, key)
    while #state.order > state.maxEntries do
        local oldest = table.remove(state.order, 1)
        if oldest ~= nil then
            state.cache[oldest] = nil
        end
    end
    state.filtering[key] = nil
    gate.open(filtered)
    return filtered
end

return filterOnce
