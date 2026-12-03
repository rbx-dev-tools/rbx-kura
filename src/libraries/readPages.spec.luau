-- Paging over a data store listing with a retry per page: a page that fails is asked again, the
-- pages already read are kept, and a page that fails every try ends the reading with what was read.
local Kura = require("../../src")
local LibraryFormat = require("./LibraryFormat")
local LibraryTypes = require("./LibraryTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")

-- Pages of `pages`, whose advance raises the number of times `failures` says for each page.
local function fakePages(pages: { { string } }, failures: { [number]: number }): () -> LibraryTypes.Pages<string>
    return function(): LibraryTypes.Pages<string>
        local index = 1
        local listing: LibraryTypes.Pages<string>
        listing = {
            IsFinished = #pages <= 1,
            GetCurrentPage = function(_: LibraryTypes.Pages<string>): { string }
                return table.clone(pages[index])
            end,
            AdvanceToNextPageAsync = function(_: LibraryTypes.Pages<string>)
                local left = failures[index + 1] or 0
                if left > 0 then
                    failures[index + 1] = left - 1
                    error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
                end
                index += 1
                listing.IsFinished = index >= #pages
            end,
        }
        return listing
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a page that fails is asked again, and no page is read twice", function(expect)
        local waits: { number } = {}
        local read = Kura.internal.readPagesAsync(
            fakePages({ { "u1", "u2" }, { "u3" }, { "u4", "u5" } }, { [2] = 2, [3] = 1 }),
            function(seconds: number): number
                table.insert(waits, seconds)
                return seconds
            end,
            function(): number
                return 0.5
            end
        )
        expect.equal(read, { items = { "u1", "u2", "u3", "u4", "u5" }, complete = true })
        expect.equal(waits, { 1, 2, 1 }, "a pause before each try again")
    end)

    spec.test("a page that fails every try ends the reading with what was read", function(expect)
        local tries = #LibraryFormat.PAGE_RETRY_SECONDS + 1
        local waited = 0
        local read = Kura.internal.readPagesAsync(
            fakePages({ { "u1" }, { "u2" } }, { [2] = tries }),
            function(seconds: number): number
                waited += 1
                return seconds
            end,
            function(): number
                return 0.5
            end
        )
        expect.equal(read.items, { "u1" })
        expect.equal(read.complete, false)
        local failure = read.failure
        expect.truthy(failure ~= nil and string.find(failure.message, "502", 1, true) ~= nil, "the last error")
        expect.equal(waited, tries - 1)
    end)

    spec.test("a listing whose first request fails every try reads nothing", function(expect)
        local read = Kura.internal.readPagesAsync(function(): LibraryTypes.Pages<string>
            error("HTTP 500", 0)
        end, function(seconds: number): number
            return seconds
        end, function(): number
            return 0
        end)
        expect.equal(read.items, {})
        expect.equal(read.complete, false)
    end)
end
