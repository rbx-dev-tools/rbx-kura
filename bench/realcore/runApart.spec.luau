local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SpecTypes = require("../spec/SpecTypes")
local createGate = require("../../src/libraries/createGate")
local runApart = require("./runApart")

type Sleeper = { thread: thread, at: number, order: number }

-- A tiny engine: `wait` is the only yield it resumes, and it is told how the main thread ended
-- only when the end happens in one of its own resumes, as on a Roblox server.
local function createEngine()
    local now, order = 0, 0
    local sleeping: { Sleeper } = {}
    local tasks: ServiceTypes.Tasks = {
        spawn = function(fn: () -> ())
            local ok, problem = coroutine.resume(coroutine.create(fn))
            assert(ok, problem)
        end,
        delay = function(_seconds: number, _fn: () -> ()): () -> ()
            error("not used", 0)
        end,
        wait = function(seconds: number): number
            order += 1
            table.insert(sleeping, { thread = coroutine.running(), at = now + seconds, order = order })
            coroutine.yield()
            return seconds
        end,
    }

    -- Runs `main` to the end of everything it started; returns what the engine saw it end with.
    local function run(main: () -> string): { ended: boolean, ok: boolean?, value: unknown }
        local thread = coroutine.create(main)
        local seen: { ended: boolean, ok: boolean?, value: unknown } = { ended = false }
        local function resume(target: thread)
            local ok, value = coroutine.resume(target)
            if target == thread and coroutine.status(thread) == "dead" then
                seen = { ended = true, ok = ok, value = value }
            end
        end
        resume(thread)
        while #sleeping > 0 do
            table.sort(sleeping, function(a: Sleeper, b: Sleeper): boolean
                return a.at < b.at or (a.at == b.at and a.order < b.order)
            end)
            local first = table.remove(sleeping, 1)
            if first ~= nil then
                now = first.at
                resume(first.thread)
            end
        end
        return seen
    end

    return { tasks = tasks, run = run }
end

-- A role that ends on a wait of the core, as `crashTakeover` ends on its release: it parks on a
-- gate that another thread opens a second later.
local function endsOnGate(tasks: ServiceTypes.Tasks): () -> string
    return function(): string
        local gate = createGate(function(message: string)
            error(message, 0)
        end)
        tasks.spawn(function()
            tasks.wait(1)
            gate.open("released")
        end)
        return `done after {gate.await()}`
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a role that ends on a gate, played in the main thread, ends unseen", function(expect)
        local engine = createEngine()
        local seen = engine.run(endsOnGate(engine.tasks))
        expect.equal(seen.ended, false, "the end went to the coroutine.resume of the gate")
    end)

    spec.test("played apart, the engine sees the main thread return the role's lines", function(expect)
        local engine = createEngine()
        local play = endsOnGate(engine.tasks)
        local seen = engine.run(function(): string
            return runApart(engine.tasks, 0.25, play)
        end)
        expect.equal(seen.ended, true)
        expect.equal(seen.ok, true)
        expect.equal(seen.value, "done after released")
    end)

    spec.test("what the role raises is raised again in the main thread", function(expect)
        local engine = createEngine()
        local seen = engine.run(function(): string
            return runApart(engine.tasks, 0.25, function(): string
                engine.tasks.wait(1)
                error("the role broke", 0)
            end)
        end)
        expect.equal(seen.ended, true)
        expect.equal(seen.ok, false)
        expect.truthy(string.find(tostring(seen.value), "the role broke", 1, true), tostring(seen.value))
    end)
end
