-- The recorded history of a run as text, one event a line, every field in a fixed order and every
-- value with its keys sorted. Two runs of the same scenario, adapter and seed must give the same
-- text, byte for byte: that is what makes a failing seed replayable.
local ScenarioTypes = require("./ScenarioTypes")
local stableEncode = require("../fakes/stableEncode")

local function text(value: unknown): string
    if value == nil then
        return "-"
    end
    local ok, encoded = pcall(stableEncode, value)
    return if ok then encoded else tostring(value)
end

local function formatHistory(result: ScenarioTypes.RunResult): string
    local lines: { string } = {
        `# scenario {result.scenario}, adapter {result.adapter.name}, seed {result.seed}`,
        "# seq time kind server user other store key id amount result detail ghost value",
    }
    for _, event in result.world.history.events do
        table.insert(
            lines,
            table.concat({
                tostring(event.seq),
                string.format("%.6f", event.t),
                event.kind,
                event.server or "-",
                if event.user then tostring(event.user) else "-",
                if event.other then tostring(event.other) else "-",
                event.store or "-",
                event.key or "-",
                event.id or "-",
                if event.amount then string.format("%.6g", event.amount) else "-",
                event.result or "-",
                event.detail or "-",
                if event.ghost then "ghost" else "-",
                text(event.value),
            }, " ")
        )
    end
    for _, failure in result.world.scheduler.failures do
        table.insert(
            lines,
            `# thread error at {string.format("%.6f", failure.at)} on {failure.owner}: {failure.message}`
        )
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatHistory
