-- The options as runners: each turns the old (frozen) value into the new one for one operation,
-- and freezes what is new, as the library would before handing it out.
--
--   A           manual clones, frozen everywhere (production included)
--   B           deep copy, change in place, restore sharing by position, freeze
--   B-origin    deep copy that remembers origins, change in place, restore sharing by origin, freeze
--   B-noshare   deep copy, change in place, freeze: every table is new
--   C           copy-on-write draft, freeze
--
-- `<option>-nofreeze` is the same without the freeze, what production does today.
local ImmutTypes = require("../ImmutTypes")
local copyWithOrigins = require("../../../src/libraries/copyWithOrigins")
local deepCopy = require("../../../src/libraries/deepCopy")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local produce = require("../draft/produce")
local restoreByOrigin = require("../../../src/libraries/restoreByOrigin")
local restoreSharing = require("./restoreSharing")

export type OptionRunners<T> = { [string]: ImmutTypes.Runner<T> }

local function createRunners<T>(
    manual: ImmutTypes.Run<T>,
    mutate: ImmutTypes.Mutate<T>,
    onDraft: ImmutTypes.Mutate<T>
): OptionRunners<T>
    local unfrozen: OptionRunners<T> = {
        ["A"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            return manual(old, targets)
        end,
        ["B"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local copy = deepCopy(old) :: T -- a deep copy of a T is a T
            mutate(copy, targets)
            return restoreSharing(old, copy) :: T -- either old or copy
        end,
        ["B-origin"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local origins: { [unknown]: unknown } = {}
            local copy = copyWithOrigins(old, origins) :: T -- a deep copy of a T is a T
            mutate(copy, targets)
            return restoreByOrigin(copy, origins) :: T -- either old or copy
        end,
        ["B-noshare"] = function(old: T, targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): T
            local copy = deepCopy(old) :: T
            mutate(copy, targets)
            return copy
        end,
        ["C"] = function(old: T, targets: ImmutTypes.Targets, stats: ImmutTypes.Stats): T
            return produce(old, function(draft: T): T?
                onDraft(draft, targets)
                return nil
            end, stats)
        end,
    }

    local runners: OptionRunners<T> = {}
    for name, run in unfrozen do
        runners[`{name}-nofreeze`] = run
        runners[name] = function(old: T, targets: ImmutTypes.Targets, stats: ImmutTypes.Stats): T
            local new = run(old, targets, stats)
            deepFreeze(new)
            return new
        end
    end
    return runners
end

return createRunners
