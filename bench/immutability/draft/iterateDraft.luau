-- `__iter` of a draft, used by `for key, value in draft`: goes through the current content and
-- hands nested tables out as drafts, like a read.
local DraftTypes = require("./DraftTypes")
local readDraft = require("./readDraft")
local stateOf = require("./stateOf")

local function iterateDraft(proxy: DraftTypes.Table): () -> (unknown, unknown)
    local state = stateOf(proxy) :: DraftTypes.State -- the metatable is only set on drafts
    local last: unknown = nil
    return function(): (unknown, unknown)
        local key = next(state.current, last)
        last = key
        if key == nil then
            return nil, nil
        end
        return key, readDraft(proxy, key)
    end
end

return iterateDraft
