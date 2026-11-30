-- The id of one run of the suite on the real service, which its store names are derived from. On
-- GitHub Actions it is the run and its attempt, so a later step of the same job finds the same
-- stores again; anywhere else it is drawn at random.
local function createRunId(env: { [string]: string? }, randomHex: () -> string): string
    local run, attempt = env.GITHUB_RUN_ID, env.GITHUB_RUN_ATTEMPT
    if run ~= nil and string.match(run, "^%d+$") ~= nil then
        local try = if attempt ~= nil and string.match(attempt, "^%d+$") ~= nil then attempt else "1"
        return `gh-{run}-{try}`
    end
    return `local-{randomHex()}`
end

return createRunId
