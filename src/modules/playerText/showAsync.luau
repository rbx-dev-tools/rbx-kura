-- The text as a viewer may see it, or as everyone may (design 25): from the cache of the server,
-- or from the filter, waited for. Yields. Nil after a failure: the caller shows nothing, never the
-- raw text. Each viewer's string is asked of the filter's result once while it is kept.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerTextTypes = require("./PlayerTextTypes")
local cacheKeys = require("./cacheKeys")
local createGate = require("../../libraries/createGate")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local filterOnce = require("./filterOnce")
local readShown = require("./readShown")
local safeCall = require("../../libraries/safeCall")

-- The gate of a call for one viewer that is running, typed by what it carries.
local createShowing: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<PlayerTextTypes.Shown> = createGate

local function showAsync(state: PlayerTextTypes.State, entry: PlayerTextTypes.Entry, viewer: number?): string?
    local key, viewerKey, call = cacheKeys(entry, viewer)
    local known: PlayerTextTypes.Known, text = readShown(state, key, viewerKey)
    if known == "shown" then
        return text
    elseif known == "failed" then
        return nil
    elseif known ~= "missing" then
        return exhaustiveMatch(known)
    end
    local running = state.showing[call]
    if running ~= nil then
        return running.await().text
    end
    local gate = createShowing(state.resume)
    state.showing[call] = gate
    local filtered = filterOnce(state, entry, key)
    local result = filtered.result
    local shown: string? = nil
    if result ~= nil then
        local failure, read = safeCall(function(): unknown
            return if viewer ~= nil then result.forUser(viewer) else result.broadcast()
        end)
        local answer: unknown = if failure == nil then read else failure.traceback
        if failure == nil and type(answer) == "string" then
            shown = answer
            filtered.shown[viewerKey] = answer
        else
            filtered.refused[viewerKey] = state.clock()
            state.report.count("playerText.filterFailed", 1)
            state.report.warn(
                `the filtered text of {entry.author} could not be read for {viewerKey}: {tostring(answer)}`
            )
        end
    end
    state.showing[call] = nil
    gate.open({ text = shown })
    return shown
end

return showAsync
