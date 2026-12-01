-- Starts `luau-lsp lsp` under one type solver and speaks the language server protocol with it over
-- its standard input and output (requirement A16). Requests are answered in order; the requests
-- the server sends meanwhile are answered here: the settings of the repository for
-- `workspace/configuration`, nothing for the others. A watchdog kills the server when a run takes
-- longer than the format allows, so a server that hangs fails the run instead of blocking it.
local CompletionFormat = require("./CompletionFormat")
local CompletionTypes = require("./CompletionTypes")
local asTable = require("../../src/libraries/asTable")
local process = require("@lune/process")
local serde = require("@lune/serde")
local takeMessage = require("./takeMessage")
local task = require("@lune/task")

local function createLspClient(solver: CompletionTypes.Solver, rootUri: string): CompletionTypes.Client
    local program = process.env.LUAU_LSP or CompletionFormat.PROGRAM
    local arguments = { "lsp", `--flag:LuauSolverV2={if solver == "new" then "true" else "false"}` }
    for _, flag in CompletionFormat.FLAGS do
        table.insert(arguments, flag)
    end
    local child = process.create(program, arguments)
    local closed = false
    local watchdog = task.delay(CompletionFormat.TIMEOUT_SECONDS, function()
        if not closed then
            closed = true
            child:kill()
        end
    end)
    local pending = ""
    local nextId = 0

    local function send(message: { [string]: unknown })
        message.jsonrpc = "2.0"
        local body = serde.encode("json", message)
        child.stdin:write(`Content-Length: {#body}\r\n\r\n{body}`)
    end

    local function receive(): CompletionTypes.Message
        while true do
            local body, rest = takeMessage(pending)
            if body ~= nil then
                pending = rest
                local message = asTable(serde.decode("json", body))
                if message == nil then
                    error(`the server sent a message that is not an object: {body}`, 0)
                end
                local decoded: CompletionTypes.Message = {}
                for key, value in message do
                    if type(key) == "string" then
                        decoded[key] = value
                    end
                end
                return decoded
            end
            local chunk = child.stdout:read()
            if chunk == nil then
                error(`luau-lsp ended or timed out ({solver} solver): {child.stderr:readToEnd()}`, 0)
            end
            pending ..= chunk
        end
    end

    local function answerServer(message: CompletionTypes.Message)
        local result: unknown = nil
        if message.method == "workspace/configuration" then
            local params = asTable(message.params)
            local items = if params then asTable(params.items) else nil
            local settings: { unknown } = {}
            local listed: { [unknown]: unknown } = items or {}
            for index in listed do
                if type(index) == "number" then
                    settings[index] = { platform = { type = CompletionFormat.PLATFORM } }
                end
            end
            result = settings
        end
        send({ id = message.id, result = result })
    end

    local function request(method: string, params: unknown): unknown
        nextId += 1
        local id = nextId
        send({ id = id, method = method, params = params })
        while true do
            local message = receive()
            if message.method ~= nil and message.id ~= nil then
                answerServer(message)
            elseif message.method == nil and message.id == id then
                if message.error ~= nil then
                    error(`{method} failed: {serde.encode("json", message.error)}`, 0)
                end
                return message.result
            end
        end
    end

    local function notify(method: string, params: unknown)
        send({ method = method, params = params })
    end

    -- Ends the server: politely after a run that went well, at once after an error, so neither the
    -- server nor the watchdog keeps Lune alive.
    local function close(graceful: boolean)
        if closed then
            return
        end
        if graceful then
            request("shutdown", nil)
            notify("exit", nil)
        end
        closed = true
        task.cancel(watchdog)
        child:kill()
    end

    request("initialize", {
        processId = nil,
        rootUri = rootUri,
        workspaceFolders = { { uri = rootUri, name = "root" } },
        capabilities = {
            workspace = { configuration = true },
            textDocument = { completion = { completionItem = { documentationFormat = { "plaintext" } } } },
        },
    })
    notify("initialized", {})
    return { request = request, notify = notify, close = close }
end

return createLspClient
