-- Roblox's MessagingService for the whole experience: at most once, no order, no guarantee.
--
-- A published message is delivered to each subscriber of the topic on its own, after a short
-- latency. A delivery is lost with the configured probability, when either end is cut off from the
-- service, when the subscriber is gone, and (by default) when the subscriber is frozen at that
-- moment. Whether the real service still delivers to a server that resumes is not known; the switch
-- lets a scenario try both.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")
local deepCopy = require("../../src/libraries/deepCopy")

type Subscriber = {
    server: string,
    callback: (message: WorldTypes.Message) -> (),
    connected: boolean,
}

local function createMessagingBus(
    scheduler: SimTypes.Scheduler,
    random: SimTypes.Prng,
    history: SimTypes.History
): WorldTypes.MessagingBus
    local topics: { [string]: { Subscriber } } = {}
    local blocked: { [string]: boolean } = {}
    local lossChance = 0
    local dropWhileFrozen = true

    local function deliver(subscriber: Subscriber, topic: string, data: unknown, sent: number)
        scheduler.sleep(random.range(0.02, 0.2), SimFormat.SERVICE_OWNER)
        local target = subscriber.server
        local lost = not subscriber.connected
            or blocked[target] == true
            or scheduler.isDead(target)
            or (dropWhileFrozen and scheduler.isFrozen(target))
            or random.chance(lossChance)
        if lost then
            history.record({ kind = "messageLost", server = target, key = topic })
            return
        end
        scheduler.spawn(target, subscriber.callback, { Data = deepCopy(data), Sent = sent })
    end

    local function connect(server: string): WorldTypes.MessagingService
        local service = {}

        function service.PublishAsync(_: WorldTypes.MessagingService, topic: string, message: unknown)
            scheduler.sleep(random.range(0.02, 0.1))
            if blocked[server] == true then
                error("MessagingService: the request failed, the service is unreachable", 0)
            end
            local sent = SimFormat.EPOCH_SECONDS + scheduler.now()
            for _, subscriber in table.clone(topics[topic] or {}) do
                scheduler.spawn(SimFormat.SERVICE_OWNER, deliver, subscriber, topic, message, sent)
            end
        end

        function service.SubscribeAsync(
            _: WorldTypes.MessagingService,
            topic: string,
            callback: (message: WorldTypes.Message) -> ()
        ): WorldTypes.Connection
            scheduler.sleep(random.range(0.02, 0.1))
            if blocked[server] == true then
                error("MessagingService: the request failed, the service is unreachable", 0)
            end
            local subscriber: Subscriber = { server = server, callback = callback, connected = true }
            local list = topics[topic]
            if list == nil then
                list = {}
                topics[topic] = list
            end
            table.insert(list, subscriber)
            local connection = { Connected = true }
            function connection.Disconnect(self: WorldTypes.Connection)
                self.Connected = false
                subscriber.connected = false
                local index = table.find(list, subscriber)
                if index then
                    table.remove(list, index)
                end
            end
            return connection
        end

        return service
    end

    return {
        setLossChance = function(chance: number)
            lossChance = chance
        end,
        setBlocked = function(server: string, isBlocked: boolean)
            blocked[server] = isBlocked
        end,
        setDropWhileFrozen = function(drop: boolean)
            dropWhileFrozen = drop
        end,
        connect = connect,
    }
end

return createMessagingBus
