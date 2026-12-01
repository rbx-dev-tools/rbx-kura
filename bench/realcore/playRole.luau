-- The part of one role in every scenario, over the core loaded on the ports it is given. Whether
-- it runs in the main thread of the task or in a thread of its own is the choice of `runRole`.
--
-- A role first leaves its mark and waits for the other one, so tasks that were queued apart begin
-- together. Then it plays its scripts in order. A script that throws ends alone, and one that
-- would not fit in what is left of the task is skipped: the judge reads either as a scenario it
-- cannot decide. Every event is one line of JSON behind a prefix, printed as it happens so the
-- runner reads it from the logs even when the task is stopped half way; the same lines are
-- returned, for a runner that finds no log.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local createStage = require("./createStage")
local digestText = require("./digestText")
local roleScripts = require("./roles/roleScripts")

local function playRole(engine: CoreRunTypes.Engine, options: CoreRunTypes.Options): string
    local lines: { string } = {}
    local stage = createStage(engine, options, lines)
    local server = engine.services.server
    stage.emit(CoreRunFormat.RUN, "hello", {
        server = digestText(server.jobId),
        studio = server.isStudio,
        build = server.build,
        -- A job id the ports made up means the engine gave none.
        madeUpJobId = string.sub(server.jobId, 1, 7) == "studio-",
    })

    stage.sync.mark(`ready.{options.role}`)
    local partner = CoreRunFormat.BARRIER[options.role]
    if partner ~= nil then
        local met = stage.sync.await(`ready.{partner}`, CoreRunFormat.START_WAIT_SECONDS)
        stage.emit(CoreRunFormat.RUN, "barrier", { partner = partner, met = met ~= nil })
    end

    local scripts: { CoreRunTypes.RoleScript } = roleScripts[options.role] or {}
    for _, script in scripts do
        if stage.left() < script.needs then
            stage.emit(script.scenario, "skipped", { left = math.floor(stage.left()), needs = script.needs })
            continue
        end
        stage.emit(script.scenario, "begin", {})
        local problem: string? = nil
        local ok = xpcall(function()
            script.run(stage)
        end, function(raised: unknown)
            -- The trace is taken in the handler, while the stack of the error is still there.
            problem = string.sub(debug.traceback(tostring(raised), 2), 1, CoreRunFormat.MESSAGE_LENGTH)
        end)
        stage.emit(script.scenario, "end", { ok = ok, problem = problem })
    end

    stage.emit(CoreRunFormat.RUN, "done", { seconds = math.floor(stage.elapsed() * 10 + 0.5) / 10 })
    return table.concat(lines, "\n")
end

return playRole
