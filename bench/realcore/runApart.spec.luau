local LibraryTypes = require("../../src/libraries/LibraryTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SpecTypes = require("../spec/SpecTypes")
local createGate = require("../../src/libraries/createGate")
local resumeNow = require("../spec/resumeNow")
local runApart = require("./runApart")

type Sleeper = { thread: thread, at: number, order: number }
-- What the engine saw of the end of the main thread.
type Seen = { ended: boolean, ok: boolean?, value: unknown }

-- A tiny engine. It is told how the main thread ended only when the end happens in one of its
-- own resumes, as on a Roblox server: after a `wait`, or through `resume`, the thread form of
-- `task.spawn`.
local function createEngine()
    local now, order = 0, 0
    local sleeping: { Sleeper } = {}
    local main: thread? = nil
    local seen: Seen = { ended = false }
    -- Every resume the engine makes itself: it looks at the main thread when the resume is over.
    local function resume(target: thread, arrived: boolean?)
        local ok, value = coroutine.resume(target, arrived)
        if target == main and coroutine.status(target) == "dead" then
            seen = { ended = true, ok = ok, value = value }
        end
    end
    local tasks: ServiceTypes.Tasks = {
        spawn = function(fn: () -> ())
            local ok, problem = coroutine.resume(coroutine.create(fn))
            assert(ok, problem)
        end,
        delay = function(seconds: number, fn: () -> ()): () -> ()
            order += 1
            local sleeper: Sleeper = { thread = coroutine.create(fn), at = now + seconds, order = order }
            table.insert(sleeping, sleeper)
            return function()
                local index = table.find(sleeping, sleeper)
                if index ~= nil then
                    table.remove(sleeping, index)
                end
            end
        end,
        wait = function(seconds: number): number
            order += 1
            table.insert(sleeping, { thread = coroutine.running(), at = now + seconds, order = order })
            coroutine.yield()
            return seconds
        end,
        resume = resume,
    }

    -- Runs `main` to the end of everything it started; returns what the engine saw it end with.
    local function run(play: () -> string): Seen
        local thread = coroutine.create(play)
        main = thread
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
-- gate that another thread opens a second later. `resume` is what the gate wakes its waiter with.
local function endsOnGate(tasks: ServiceTypes.Tasks, resume: LibraryTypes.Resume): () -> string
    -- Instantiated through a typed variable: one solver does not infer T from the use alone.
    local createText: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<string> = createGate
    return function(): string
        local gate = createText(resume)
        tasks.spawn(function()
            tasks.wait(1)
            gate.open("released")
        end)
        return `done after {gate.awaitAsync()}`
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a waiter woken by coroutine.resume from the thread that opens the gate ends unseen", function(expect)
        -- What the gate did before requirement E12, kept as the witness of the defect.
        local engine = createEngine()
        local seen = engine.run(endsOnGate(engine.tasks, resumeNow))
        expect.equal(seen.ended, false, "the end went to the coroutine.resume of the opener")
    end)

    spec.test("a waiter woken through the tasks port returns to the engine", function(expect)
        local engine = createEngine()
        local seen = engine.run(endsOnGate(engine.tasks, engine.tasks.resume))
        expect.equal(seen.ended, true)
        expect.equal(seen.ok, true)
        expect.equal(seen.value, "done after released")
    end)

    spec.test("a waiter whose wait ran out returns to the engine too", function(expect)
        local engine = createEngine()
        local createFlag: (resume: LibraryTypes.Resume) -> LibraryTypes.Gate<boolean> = createGate
        local seen = engine.run(function(): string
            local gate = createFlag(engine.tasks.resume)
            local arrived = gate.awaitForAsync(engine.tasks.delay, 2)
            return `arrived: {tostring(arrived)}`
        end)
        expect.equal(seen.ended, true)
        expect.equal(seen.value, "arrived: nil")
    end)

    spec.test("played apart, the engine sees the main thread return the role's lines", function(expect)
        local engine = createEngine()
        local play = endsOnGate(engine.tasks, resumeNow)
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
