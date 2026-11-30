local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local createFakeTransport = require("./createFakeTransport")
local runTask = require("./runTask")
local serde = require("@lune/serde")

local CREDENTIALS: CloudTypes.Credentials = { key = "made-up-key", universeId = "1234567890", placeId = "9876543210" }
local PATH = "universes/1234567890/places/9876543210/versions/7/luau-execution-sessions/s/tasks/t"

local function json(value: unknown): CloudTypes.Response
    return { ok = true, statusCode = 200, body = serde.encode("json", value) }
end

local function has(text: string, part: string): boolean
    return string.find(text, part, 1, true) ~= nil
end

return function(spec: SpecTypes.Spec)
    spec.test("a task is created on the saved version, polled to its end, and its lines are read", function(expect)
        local states: { string } = {}
        local fake = createFakeTransport(function(request, count)
            if request.method == "POST" then
                return json({ path = PATH, state = "QUEUED" })
            elseif has(request.url, "/logs?") then
                return json({ luauExecutionSessionTaskLogs = { { structuredMessages = { { message = "printed" } } } } })
            elseif count < 4 then
                return json({ path = PATH, state = "PROCESSING" })
            end
            return json({ path = PATH, state = "COMPLETE", output = { results = { "returned 1\nreturned 2" } } })
        end)
        local run = runTask(fake.transport, CREDENTIALS, "7", "return 1", function(state)
            table.insert(states, state)
        end)

        expect.equal(run.state, "COMPLETE")
        expect.equal(run.error, nil)
        expect.equal(run.lines, { "printed", "returned 1", "returned 2" }, "printed lines, then returned ones")
        expect.equal(states, { "QUEUED", "PROCESSING", "PROCESSING", "COMPLETE" })

        local created = fake.requests[1]
        expect.truthy(
            has(created.url, "/universes/1234567890/places/9876543210/versions/7/luau-execution-session-tasks"),
            "created on that version"
        )
        expect.equal(created.headers["x-api-key"], "made-up-key")
        expect.equal(serde.decode("json", created.body or ""), { script = "return 1", timeout = "290s" })
        expect.truthy(has(fake.requests[2].url, "/cloud/v2/" .. PATH), "polled by its path")
    end)

    spec.test("a refused creation comes back as a run, not as an error", function(expect)
        local fake = createFakeTransport(function()
            return { ok = false, statusCode = 403, body = "no permission" }
        end)
        local run = runTask(fake.transport, CREDENTIALS, "7", "return 1", function() end)
        expect.equal(run.state, "REFUSED")
        expect.equal(run.error, "HTTP 403 no permission")
        expect.equal(#fake.requests, 1, "a creation is not sent twice")
    end)

    spec.test("a failed task keeps its error and the lines it printed before", function(expect)
        local fake = createFakeTransport(function(request)
            if has(request.url, "/logs?") then
                return json({ luauExecutionSessionTaskLogs = { { messages = { "line 1", "line 2" } } } })
            end
            local failure = { code = "SCRIPT_ERROR", message = "attempt to index nil" }
            return json({ path = PATH, state = "FAILED", error = failure })
        end)
        local run = runTask(fake.transport, CREDENTIALS, "7", "return 1", function() end)
        expect.equal(run.state, "FAILED")
        expect.equal(run.error, "SCRIPT_ERROR: attempt to index nil")
        expect.equal(run.lines, { "line 1", "line 2" })
    end)

    spec.test("a rate-limited poll is asked again, and the logs are read page by page", function(expect)
        local polls, pages = 0, 0
        local fake = createFakeTransport(function(request)
            if request.method == "POST" then
                return json({ path = PATH, state = "PROCESSING" })
            elseif has(request.url, "/logs?") then
                pages += 1
                if pages == 1 then
                    expect.truthy(not has(request.url, "pageToken"), "the first page has no token")
                    return json({
                        luauExecutionSessionTaskLogs = { { structuredMessages = { { message = "a" } } } },
                        nextPageToken = "next",
                    })
                end
                expect.truthy(has(request.url, "pageToken=next"), "the second page is asked by its token")
                return json({ luauExecutionSessionTaskLogs = { { structuredMessages = { { message = "b" } } } } })
            end
            polls += 1
            if polls == 1 then
                return { ok = false, statusCode = 429, body = "slow down" }
            end
            return json({ path = PATH, state = "COMPLETE" })
        end)
        local run = runTask(fake.transport, CREDENTIALS, "7", "return 1", function() end)
        expect.equal(run.state, "COMPLETE")
        expect.equal(run.lines, { "a", "b" })
    end)

    spec.test("a task that never ends is given up on after its timeout and a grace", function(expect)
        local fake = createFakeTransport(function()
            return json({ path = PATH, state = "PROCESSING" })
        end)
        local run = runTask(fake.transport, CREDENTIALS, "7", "return 1", function() end)
        expect.equal(run.state, "TIMEOUT")
        expect.truthy(fake.waited() > 290 and fake.waited() < 500, "it waited the timeout and the grace")
    end)

    spec.test("an answer that is not a task ends the run as unreadable", function(expect)
        local fake = createFakeTransport(function()
            return { ok = true, statusCode = 200, body = "<html>" }
        end)
        expect.equal(runTask(fake.transport, CREDENTIALS, "7", "return 1", function() end).state, "UNREADABLE")
    end)
end
