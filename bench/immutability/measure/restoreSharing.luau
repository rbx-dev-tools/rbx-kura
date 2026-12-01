-- Option B's structural comparison: after an operation changed a deep copy in place, gives back
-- the old value's own table for every subtree that came out equal, so identity again means "not
-- changed" for observers, stores and React. Changes `new` in place (it is the operation's private
-- copy) and returns `old` itself when nothing changed. NaN is never equal to itself, so a subtree
-- holding NaN always counts as changed; a storable value holds none.
local function restoreSharing(old: unknown, new: unknown): unknown
    if old == new then
        return old
    end
    if type(old) ~= "table" or type(new) ~= "table" then
        return new
    end
    -- The casts state what the checks above proved.
    local before = old :: { [unknown]: unknown }
    local after = new :: { [unknown]: unknown }
    local same = true
    for key, value in after do
        local previous = before[key]
        local kept = restoreSharing(previous, value)
        if kept ~= value then
            after[key] = kept
        end
        if kept ~= previous then
            same = false
        end
    end
    if same then
        for key in before do
            if after[key] == nil then
                return new
            end
        end
        return old
    end
    return new
end

return restoreSharing
