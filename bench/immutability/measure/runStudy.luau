-- The driver of the immutability study, the same in Lune and on a Roblox server: it builds each
-- variant's plan, probes native code, observes the Luau table facts, counts the shapes, then times
-- every measure, the variants interleaved round by round so they meet the same server state. Each
-- result is handed to `emit` as a record (ImmutTypes) as soon as it is known, so a task stopped
-- half way still reports what it measured.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local measureShapes = require("./measureShapes")

-- The batch that makes one round of `run` last about ROUND_SECONDS.
local function calibrate(variant: ImmutTypes.Variant, run: () -> (), pause: () -> ()): number
    run()
    local batch = 1
    while true do
        pause()
        local elapsed = variant.timeRound(run, batch)
        if elapsed >= ImmutFormat.ROUND_SECONDS / 4 or batch >= ImmutFormat.MAX_BATCH then
            local wanted = math.floor(batch * ImmutFormat.ROUND_SECONDS / math.max(elapsed, 1e-9) + 0.5)
            return math.clamp(wanted, 1, ImmutFormat.MAX_BATCH)
        end
        batch = math.min(ImmutFormat.MAX_BATCH, batch * 8)
    end
end

local function runStudy(variants: { ImmutTypes.Variant }, settings: ImmutTypes.Settings, emit: (record: unknown) -> ())
    local clock = settings.clock
    local started = clock()
    local task = settings.task
    local yield = settings.yield
    local function pause()
        if yield ~= nil then
            yield()
        end
    end

    local plans: { ImmutTypes.Plan } = {}
    for index, variant in variants do
        pause()
        local plan = variant.buildPlan()
        plans[index] = plan
        assert(#plan.measures == #plans[1].measures, "the variants do not measure the same things")
        local meta: ImmutTypes.MetaRecord = {
            kind = "meta",
            task = task,
            variant = variant.name,
            luau = _VERSION,
            rounds = settings.rounds,
            items = plan.items,
            tables = plan.tables,
            buildMs = plan.buildMs,
            freezeMs = plan.freezeMs,
        }
        emit(meta)
    end

    local spins: { { number } } = {}
    for round = 1, ImmutFormat.SPIN_ROUNDS do
        for index, variant in variants do
            spins[index] = spins[index] or {}
            pause()
            local before = clock()
            variant.spin(ImmutFormat.SPIN_COUNT + round)
            table.insert(spins[index], clock() - before)
        end
    end
    for index, variant in variants do
        local probe: ImmutTypes.ProbeRecord =
            { kind = "probe", task = task, variant = variant.name, seconds = spins[index] }
        emit(probe)
    end

    for _, variant in variants do
        for _, check in variant.observeSemantics() do
            local record: ImmutTypes.CheckRecord = {
                kind = "check",
                task = task,
                variant = variant.name,
                what = check.what,
                ok = check.ok,
                detail = check.detail,
            }
            emit(record)
        end
    end

    for _, shape in measureShapes(task) do
        emit(shape)
    end

    local stopped: string? = nil
    for position, measure in plans[1].measures do
        if settings.deadline ~= nil and clock() - started > settings.deadline then
            stopped = `deadline reached before measure {position} of {#plans[1].measures}`
            break
        end
        local batch = calibrate(variants[1], measure.run, pause)
        local times: { { number } } = {}
        local heaps: { { number } } = {}
        for index, variant in variants do
            local own = plans[index].measures[position]
            assert(own.row == measure.row and own.option == measure.option, "the plans differ")
            times[index], heaps[index] = {}, {}
            for _ = 1, ImmutFormat.WARMUP_ROUNDS do
                pause()
                variant.timeRound(own.run, batch)
            end
        end
        for round = 1, settings.rounds do
            for step = 1, #variants do
                -- every other round the other way round, so no variant always follows the other
                local index = if round % 2 == 1 then step else #variants + 1 - step
                pause()
                local elapsed, heap = variants[index].timeRound(plans[index].measures[position].run, batch)
                table.insert(times[index], elapsed / batch * 1e6)
                table.insert(heaps[index], heap * 1024 / batch)
            end
        end
        for index, variant in variants do
            local record: ImmutTypes.TimeRecord = {
                kind = "time",
                task = task,
                variant = variant.name,
                group = measure.group,
                row = measure.row,
                option = measure.option,
                batch = batch,
                rounds = times[index],
                heap = heaps[index],
            }
            emit(record)
        end
    end

    local ending: ImmutTypes.EndRecord = { kind = "end", task = task, seconds = clock() - started, stopped = stopped }
    emit(ending)
end

return runStudy
