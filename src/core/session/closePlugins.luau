-- The first step of a shutdown after the closing mark (design 7.7): every plug-in is told before
-- any record is released, so a module can hand over what it holds in memory (the last batches of
-- an audit, a transaction to decide). Yields. They run at the same time, each in its own thread,
-- and the releases wait for them at most `PLUGIN_CLOSE_SECONDS`: a plug-in that hangs costs the
-- shutdown that much and no more.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local createGate = require("../../libraries/createGate")
local safeRun = require("../../libraries/safeRun")

-- Instantiated through a typed variable: one solver does not infer T from the annotation alone.
local createDone: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<boolean> = createGate

local function closePlugins(context: SessionTypes.Context)
    local services = context.services
    local done = createDone(services.tasks.resume)
    local running = 0
    for _, plugin in table.clone(context.plugins) do
        local beforeClose = plugin.beforeClose
        if beforeClose ~= nil then
            running += 1
            services.tasks.spawn(function()
                local failure = safeRun(beforeClose)
                if failure ~= nil then
                    context.raise(`beforeClose of the plug-in "{plugin.name}": {failure.traceback}`)
                end
                running -= 1
                if running == 0 then
                    done.open(true)
                end
            end)
        end
    end
    if running > 0 then
        done.awaitForAsync(services.tasks.delay, SessionFormat.PLUGIN_CLOSE_SECONDS)
    end
end

return closePlugins
