-- Types of the health of the data stores as one instance sees them (requirement A32, design 32.3).
local PlayerDataTypes = require("../../PlayerDataTypes")

-- What became of one data store call: it answered, it raised (a throttle code apart from any
-- other error), or it gave no answer in time.
export type Call = "answered" | "failed" | "throttled" | "timeout"

export type Monitor = {
    -- Counts one call, judges the health again, and fires `healthChanged` when it moved.
    called: (call: Call) -> (),
    -- The health now, judged again on the clock: an incident leaves the window on its own.
    state: () -> PlayerDataTypes.Health,
}

-- What the judgement reads: the calls and the incidents of the window, and whether the budget
-- holds back the saves that carry changes.
export type Window = { calls: number, incidents: number, held: boolean }

return nil
