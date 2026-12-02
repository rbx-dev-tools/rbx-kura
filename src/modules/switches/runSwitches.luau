-- The switches module (design 11.6, requirement X1) on the ports it is given: what `createSwitches`
-- runs on the services of the instance, and what its specs run on manual ports.
--
-- One key of a global store holds `{ [name]: boolean }`, written by a tool and never by a game
-- server. Each server reads it every SWITCH_POLL_SECONDS, without the read cache, and `get`
-- answers from the last read, synchronously.
--
-- Closed by default: until the first successful read, and after SWITCH_STALE_SECONDS without
-- one, `get` answers false for every name, and moves of value are refused. That age is computed
-- from the clock at each call, never by a timer, so a server that wakes from a freeze is closed
-- in whatever order its threads resume; and it counts from the instant the read was sent, with
-- the larger of the two local durations, so no clock can make a read look more recent.
--
-- The delay before a switch takes effect on a server is at most one period plus one read, as
-- long as reads succeed. `readOnly` blocks every move of value of every record (`moveBlocked`), and
-- each other switch is the channel of its name for the modules that ask the core (`allow`): the
-- shop, gifts, trades, deposits.
--
-- With `rollout = "twoStep"`, the switches `schema.<slice>.codec<c>.v<m>` say which pair of versions
-- each slice is saved in (design 30.5): the core asks them through `switchOn`.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SwitchFormat = require("./SwitchFormat")
local SwitchTypes = require("./SwitchTypes")
local createSignal = require("../../libraries/createSignal")
local readSwitches = require("./readSwitches")

type Stamp = LibraryTypes.Stamp

local function runSwitches(
    playerData: PlayerDataTypes.PlayerData,
    ports: SwitchTypes.Ports,
    config: SwitchTypes.Config?
): SwitchTypes.Switches
    local settings: SwitchTypes.Config = config or {}
    local defaults: { [string]: boolean } = settings.defaults or {}
    local blockWhenUnreadable = settings.blockMovesWhenUnreadable ~= false

    -- The last read that succeeded, and when it was sent.
    local values: { [string]: boolean }? = nil
    local readAt: Stamp? = nil
    -- Reads are numbered when they are sent: one that answers after a later one is dropped.
    local sent, adopted = 0, 0
    local stopped = false
    -- What `get` last answered to the listeners, by name.
    local announced: { [string]: boolean } = {}
    -- A listener that raises stops neither the others nor the polling.
    local changed: LibraryTypes.Signal<string, boolean> = createSignal(function(message: string)
        ports.warn(`switches: a listener raised: {message}`)
    end, nil)
    local wasReadable = false

    local function age(): number?
        if readAt == nil then
            return nil
        end
        return math.max(ports.clock() - readAt.clock, ports.time() - readAt.time)
    end

    local function readable(): boolean
        local seconds = age()
        return seconds ~= nil and seconds < SwitchFormat.SWITCH_STALE_SECONDS
    end

    local function get(name: string): boolean
        return values ~= nil and values[name] == true and readable()
    end

    -- Tells the listeners what changed since they were last told, in the order of the names.
    local function announce()
        local nowReadable = readable()
        if wasReadable and not nowReadable then
            ports.count(SwitchFormat.COUNT_UNREADABLE, 1)
            ports.warn("switches: no successful read for too long, every switch is closed")
        end
        wasReadable = nowReadable
        local names: { string } = {}
        for name in announced do
            table.insert(names, name)
        end
        local current = values
        if current ~= nil then
            for name in current do
                if announced[name] == nil then
                    table.insert(names, name)
                end
            end
        end
        table.sort(names)
        for _, name in names do
            local on = get(name)
            if (announced[name] == true) ~= on then
                announced[name] = on
                changed.fire(name, on)
            elseif announced[name] == nil then
                announced[name] = on
            end
        end
    end

    local function refresh(): boolean
        sent += 1
        local number = sent
        local stamp: Stamp = { clock = ports.clock(), time = ports.time() }
        local ok, stored = pcall(ports.read)
        local read = if ok then readSwitches(stored, defaults) else nil
        if not ok then
            ports.count(SwitchFormat.COUNT_READ_FAILED, 1)
        elseif read == nil then
            ports.count(SwitchFormat.COUNT_READ_INVALID, 1)
            ports.warn("switches: the stored value is not a table of switches")
        elseif number > adopted then
            adopted = number
            values = read
            readAt = stamp
        end
        announce()
        return read ~= nil
    end

    -- Each read runs in its own thread, so one that never answers does not stop the next: the
    -- period counts from one send to the next, whatever a read takes.
    local reading = 0
    local lastRead = false
    ports.spawn(function()
        while not stopped do
            if reading < SwitchFormat.READS_IN_FLIGHT then
                reading += 1
                ports.spawn(function()
                    local ok, read = pcall(refresh)
                    lastRead = ok and read == true
                    reading -= 1
                end)
            end
            ports.wait(if lastRead then SwitchFormat.SWITCH_POLL_SECONDS else SwitchFormat.SWITCH_RETRY_SECONDS)
        end
    end)

    playerData.host.register({
        name = SwitchFormat.PLUGIN_NAME,
        zones = {},
        -- `readOnly` blocks every move of value; saves continue.
        moveBlocked = function(_: PlayerDataTypes.Session, _: string?): PlayerDataTypes.Reason?
            if get(SwitchFormat.READ_ONLY) or (blockWhenUnreadable and not readable()) then
                return SwitchFormat.CLOSED_REASON
            end
            return nil
        end,
        -- A channel is the switch of its name: the shop, gifts, trades, deposits. Closed while
        -- the switch is off or the switches cannot be read.
        allow = function(_: PlayerDataTypes.Session, channel: string): PlayerDataTypes.Reason?
            return if get(channel) then nil else SwitchFormat.CLOSED_REASON
        end,
        -- The switches of the pairs of versions a save writes with `rollout = "twoStep"` (design
        -- 30.5): nil while they cannot be read, so a save keeps the pair it wrote.
        switchOn = function(name: string): boolean?
            if not readable() then
                return nil
            end
            return get(name)
        end,
    })

    return {
        get = get,
        readable = readable,
        age = age,
        onChanged = changed.connect,
        refresh = refresh,
        stop = function()
            stopped = true
        end,
    }
end

return runSwitches
