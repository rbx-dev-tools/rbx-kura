-- Creates a Luau execution task on a saved version of the test place, polls it to its end and reads
-- what it printed and returned. It never raises: a refusal, an unreadable answer or a task that
-- never ends come back as a run whose state says so.
--
-- `onState` is told the task's state at every poll, which is how the caller knows the server is up.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local parseTask = require("./parseTask")
local parseTaskLogs = require("./parseTaskLogs")
local send = require("./send")
local serde = require("@lune/serde")

local function readLogs(transport: CloudTypes.Transport, headers: CloudTypes.Headers, path: string): { string }
    local lines: { string } = {}
    local token: string? = nil
    for _ = 1, CloudFormat.LOG_PAGES do
        local query = "view=STRUCTURED&maxPageSize=10000" .. (if token then `&pageToken={token}` else "")
        local response = send(
            transport,
            { url = `{CloudFormat.CLOUD_V2}/{path}/logs?{query}`, method = "GET", headers = headers },
            true
        )
        if not response.ok then
            break
        end
        local page, nextToken = parseTaskLogs(response.body)
        table.move(page, 1, #page, #lines + 1, lines)
        token = nextToken
        if token == nil then
            break
        end
    end
    return lines
end

local function runTask(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    version: string,
    script: string,
    onState: (state: string) -> ()
): CloudTypes.TaskRun
    local started = transport.clock()
    local headers: CloudTypes.Headers = { ["x-api-key"] = credentials.key }

    local function ended(state: string, problem: string?, lines: { string }): CloudTypes.TaskRun
        return { state = state, error = problem, lines = lines, seconds = transport.clock() - started }
    end

    local place = `universes/{credentials.universeId}/places/{credentials.placeId}/versions/{version}`
    local created = send(transport, {
        url = `{CloudFormat.CLOUD_V2}/{place}/luau-execution-session-tasks`,
        method = "POST",
        headers = { ["x-api-key"] = credentials.key, ["Content-Type"] = "application/json" },
        body = serde.encode("json", { script = script, timeout = `{CloudFormat.TASK_TIMEOUT_SECONDS}s` }),
    }, false)
    if not created.ok then
        return ended("REFUSED", `HTTP {created.statusCode} {created.body}`, {})
    end
    local current = parseTask(created.body)
    if current == nil then
        return ended("UNREADABLE", "the answer to the task's creation names no task", {})
    end

    local path = current.path
    local deadline = started + CloudFormat.TASK_TIMEOUT_SECONDS + CloudFormat.TASK_GRACE_SECONDS
    while table.find(CloudFormat.FINAL_STATES, current.state) == nil do
        onState(current.state)
        if transport.clock() > deadline then
            return ended(
                "TIMEOUT",
                `the task was still {current.state} past its timeout`,
                readLogs(transport, headers, path)
            )
        end
        transport.wait(CloudFormat.POLL_SECONDS)
        local polled =
            send(transport, { url = `{CloudFormat.CLOUD_V2}/{path}`, method = "GET", headers = headers }, true)
        if not polled.ok then
            return ended("POLL_FAILED", `HTTP {polled.statusCode} {polled.body}`, readLogs(transport, headers, path))
        end
        local parsed = parseTask(polled.body)
        if parsed == nil then
            return ended("UNREADABLE", "an answer while polling names no task", readLogs(transport, headers, path))
        end
        current = parsed
    end
    onState(current.state)

    -- What the task printed, then what it returned: the same records, for a run whose logs are empty.
    local lines = readLogs(transport, headers, path)
    for _, result in current.results do
        if typeof(result) == "string" then
            for _, line in string.split(result, "\n") do
                table.insert(lines, line)
            end
        end
    end
    return ended(current.state, current.error, lines)
end

return runTask
