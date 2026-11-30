-- Types of the transfer scenarios: the stories the transfers module and the dropped items are run
-- through, one seed at a time, and what is checked on the records they leave.
--
-- A scenario only sees a `Stage`. Today the stage puts each server on the stand-in host
-- (`bench/standin`); the day the core's adapter exists it puts them on the core, and the stories
-- and the checks stay as they are.
local DropTypes = require("../../src/modules/drops/DropTypes")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local SimTypes = require("../sim/SimTypes")
local StandinTypes = require("../standin/StandinTypes")
local WorldTypes = require("../sim/WorldTypes")

export type Pending = InboxTypes.Pending<nil>

-- One simulated server with the library and the test game on it.
export type Node = {
    name: string,
    server: WorldTypes.Server,
    standin: StandinTypes.Standin,
    inbox: InboxTypes.Inbox,
    drops: DropTypes.Drops,
    gift: InboxTypes.Transfer,
    -- A gift whose credit only the servers made with `knowsBonus` can apply.
    bonus: InboxTypes.Transfer,
    hand: InboxTypes.Transfer,
    letter: InboxTypes.Transfer,
    items: DropTypes.Kind,
    -- The sessions this server took, by user id.
    sessions: { [number]: InboxTypes.Session },
}

export type NodeOptions = {
    -- False for a server whose build does not declare the credit of a bonus.
    knowsBonus: boolean?,
    limits: InboxTypes.Config?,
    -- Seconds before an item nobody picked up goes back to its owner.
    returnSeconds: number?,
}

-- What a scenario script works with. It runs as the director thread of the world. Every action
-- is refused, with nil or false, when its server is not running.
export type Stage = {
    world: WorldTypes.World,
    random: SimTypes.Prng,
    nodes: { Node },
    -- Every transfer a story started, for the check of what its `Pending` said.
    started: { Pending },
    node: (name: string, options: NodeOptions?) -> Node,
    sleep: (seconds: number) -> (),
    -- Starts the load of a player's record on a server; `joined` waits for it.
    join: (node: Node, userId: number) -> (),
    joined: (node: Node, userId: number, timeout: number) -> boolean,
    -- Starts the save that releases the player's record.
    leave: (node: Node, userId: number) -> (),
    mint: (node: Node, userId: number, amount: number) -> boolean,
    gift: (node: Node, from: number, to: number, amount: number) -> Pending?,
    bonus: (node: Node, from: number, to: number, amount: number) -> Pending?,
    letter: (node: Node, from: number, to: number) -> Pending?,
    -- Creates a unique item in a player's bag and returns its id.
    mintItem: (node: Node, userId: number) -> string?,
    hand: (node: Node, from: number, to: number, item: string) -> Pending?,
    drop: (node: Node, userId: number, item: string) -> boolean,
    pickUp: (node: Node, userId: number, item: string) -> Pending?,
}

export type Scenario = {
    name: string,
    -- One line for the tables of the documentation.
    summary: string,
    -- Requirement ids the scenario is there for.
    proves: { string },
    -- The quotas every server of the run is made with, when not the defaults. The checker holds
    -- every committed write to them.
    limits: InboxTypes.Config?,
    run: (stage: Stage) -> (),
}

-- A quota seen broken in a committed write, during the run.
export type QuotaBreach = { t: number, key: string, detail: string }

export type RunResult = {
    scenario: string,
    seed: number,
    world: WorldTypes.World,
    started: { Pending },
    quotaBreaches: { QuotaBreach },
    -- False when the records were not all delivered and released within the time given to rest.
    rested: boolean,
    -- What the servers counted through `report.count`, summed over the run.
    counters: { [string]: number },
    seconds: number,
    steps: number,
}

-- One stored record, as the checker reads it.
export type Stored = {
    name: string,
    record: RecordTypes.Record,
    sent: { [string]: number },
    applied: { [string]: number },
    outbox: { [string]: InboxTypes.Delivery },
    inbox: { [string]: InboxTypes.Delivery },
    parked: { [string]: InboxTypes.Delivery },
}

-- An entry that is neither applied nor lost: in an outbox with no confirmed deposit, in an inbox
-- not yet credited, or parked.
export type InTransit = { entry: InboxTypes.Delivery, where: "outbox" | "inbox" | "parked" }

export type Violation = { id: string, rule: string, detail: string }

export type Report = {
    violations: { Violation },
    -- Counts of the run, for the summary of a sweep.
    transfers: number,
    delivered: number,
    inTransit: number,
    parked: number,
    records: number,
    -- Transfers refused at once, by reason, and what the servers counted.
    refused: { [string]: number },
    counters: { [string]: number },
}

return nil
