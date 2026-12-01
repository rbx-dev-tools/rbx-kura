-- The script one task of the immutability suite is sent: its options as a first line, then the
-- source of `bench/cloud/task/immutability.luau`, which reads them as `OPTIONS`.
export type ImmutTaskOptions = { task: number, rounds: number, deadline: number }

local function immutTaskScript(source: string, options: ImmutTaskOptions): string
    local header = string.format(
        "local OPTIONS = { task = %d, rounds = %d, deadline = %d }",
        options.task,
        options.rounds,
        options.deadline
    )
    return `{header}\n{source}`
end

return immutTaskScript
