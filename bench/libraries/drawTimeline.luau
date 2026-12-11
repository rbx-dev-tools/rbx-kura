-- Draws a few operations of a history as one line each, in call order: a bar from call to return
-- on a common scale (`>` to the end for an operation whose outcome is unknown), what it was, and its
-- answer. The operation no order could give its answer (`stuck`) is marked, with the states the
-- model refused it in; an operation whose answer is not part of the conflict (not in `counted`) is
-- shown as having run alongside.
--
--   |====                    | withdraw w1 of 2 by 1003 at 19.50 to 19.85 -> done
--   |      ==========        | withdraw w2 of 10 by 1002 at 22.00 to 26.30 -> Refused  <- no order gives this answer (refused in: bank 18)
--   |        ====            | deposit d3 of 4 by 1001 at 23.00 to 24.10 -> done (ran alongside)
local LinearizableFormat = require("./LinearizableFormat")
local LinearizableTypes = require("./LinearizableTypes")

local function drawTimeline<I>(
    operations: { LinearizableTypes.Operation<I> },
    stuck: string?,
    tried: { string },
    counted: { [string]: boolean }
): string
    local sorted = table.clone(operations)
    table.sort(sorted, function(a: LinearizableTypes.Operation<I>, b: LinearizableTypes.Operation<I>): boolean
        if a.call ~= b.call then
            return a.call < b.call
        end
        return a.id < b.id
    end)
    local first, last = math.huge, -math.huge
    for _, operation in sorted do
        first = math.min(first, operation.call)
        last = math.max(last, operation.call)
        if operation.ret ~= math.huge then
            last = math.max(last, operation.ret)
        end
    end
    local width = LinearizableFormat.TIMELINE_WIDTH
    local function column(t: number): number
        if last <= first then
            return 1
        end
        return 1 + math.floor((t - first) / (last - first) * (width - 1) + 0.5)
    end
    local lines: { string } = {}
    for _, operation in sorted do
        local from = column(operation.call)
        local unknown = operation.ret == math.huge
        local to = if unknown then width else column(operation.ret)
        local bar = string.rep(" ", from - 1)
            .. string.rep("=", to - from + (if unknown then 0 else 1))
            .. (if unknown then ">" else "")
        bar ..= string.rep(" ", math.max(0, width - #bar))
        local line = `|{bar}| {operation.text} -> {operation.output or "unknown"}`
        if not counted[operation.id] then
            line ..= " (ran alongside)"
        end
        if operation.id == stuck then
            line ..= "  <- no order gives this answer"
            if #tried > 0 then
                line ..= ` (refused in: {table.concat(tried, "; ")})`
            end
        end
        table.insert(lines, line)
    end
    return table.concat(lines, "\n")
end

return drawTimeline
