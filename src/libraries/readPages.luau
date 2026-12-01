-- Reads every page of a data store listing (`ListKeysAsync`, `ListVersionsAsync`,
-- `ListDataStoresAsync`), with a retry per page (review item 10): a listing of thousands of keys
-- makes many requests, and one of them failing must not throw the pages already read away nor
-- start the listing over. Yields.
--
-- `list` makes the first request, `wait` sleeps (the core's `tasks.wait`) and `draw` gives a
-- number in [0, 1) for the jitter (the core's `random.next`). The first request and each next page
-- are tried `1 + #PAGE_RETRY_SECONDS` times; after that the answer holds what was read, with
-- `complete` false and the error of the last try. Every error keeps its stack (`safeCall`).
local LibraryFormat = require("./LibraryFormat")
local LibraryTypes = require("./LibraryTypes")
local nextBackoff = require("./nextBackoff")
local safeCall = require("./safeCall")

local function readPages<T>(
    list: () -> LibraryTypes.Pages<T>,
    wait: (seconds: number) -> number,
    draw: () -> number
): LibraryTypes.PagesRead<T>
    local steps = LibraryFormat.PAGE_RETRY_SECONDS
    local tries = #steps + 1

    -- One request, tried again after a pause while it raises.
    local function attempt<R>(request: () -> R): LibraryTypes.Caught<R>
        local caught = safeCall(request)
        local tried = 1
        while not caught.ok and tried < tries do
            wait(
                nextBackoff(
                    steps,
                    LibraryFormat.PAGE_RETRY_LAST_SECONDS,
                    tried,
                    LibraryFormat.PAGE_RETRY_JITTER,
                    draw()
                )
            )
            tried += 1
            caught = safeCall(request)
        end
        return caught
    end

    local items: { T } = {}
    local first = attempt(list)
    if not first.ok then
        return { items = items, complete = false, failure = first.failure }
    end
    local pages = first.value
    while true do
        for _, item in pages:GetCurrentPage() do
            table.insert(items, item)
        end
        if pages.IsFinished then
            return { items = items, complete = true, failure = nil }
        end
        local advanced = attempt(function(): boolean
            pages:AdvanceToNextPageAsync()
            return true
        end)
        if not advanced.ok then
            return { items = items, complete = false, failure = advanced.failure }
        end
    end
end

return readPages
