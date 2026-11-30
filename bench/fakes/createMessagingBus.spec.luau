local SpecTypes = require("../spec/SpecTypes")
local WorldTypes = require("../sim/WorldTypes")
local numberField = require("./numberField")
local runInWorld = require("../spec/runInWorld")

-- Server B subscribes to a topic, then A publishes `count` messages. Returns what B received.
local function exchange(
    seed: number,
    count: number,
    prepare: (world: WorldTypes.World, b: WorldTypes.Server) -> (),
    after: ((world: WorldTypes.World, b: WorldTypes.Server) -> ())?
): { unknown }
    local received: { unknown } = {}
    runInWorld(seed, function(world)
        local a, b = world.addServer("A"), world.addServer("B")
        local aBus, bBus = world.messaging.connect("A"), world.messaging.connect("B")
        b.spawn(function()
            bBus:SubscribeAsync("topic", function(message)
                table.insert(received, message.Data)
            end)
        end)
        world.sleep(1)
        prepare(world, b)
        a.spawn(function()
            for index = 1, count do
                aBus:PublishAsync("topic", { index = index })
            end
        end)
        world.sleep(30)
        if after then
            after(world, b)
            world.sleep(5)
        end
    end)
    return received
end

return function(spec: SpecTypes.Spec)
    spec.test("a message reaches the subscribers of its topic on other servers", function(expect)
        local received = exchange(1, 3, function() end)
        expect.equal(#received, 3)
    end)

    spec.test("messages are lost at the configured rate, never duplicated", function(expect)
        local received = exchange(1, 200, function(world)
            world.messaging.setLossChance(0.5)
        end)
        expect.truthy(#received > 60 and #received < 140, "about half arrived")
        local seen: { [number]: boolean } = {}
        for _, data in received do
            local index = numberField(data, "index", 0)
            expect.truthy(not seen[index], "at most once")
            seen[index] = true
        end
    end)

    spec.test("a message sent to a frozen server is lost by default", function(expect)
        local received = exchange(1, 3, function(_, b)
            b.freeze()
        end, function(_, b)
            b.thaw()
        end)
        expect.equal(#received, 0)
    end)

    spec.test("or delivered when it resumes, when the world says so", function(expect)
        local received = exchange(1, 3, function(world, b)
            world.messaging.setDropWhileFrozen(false)
            b.freeze()
        end, function(_, b)
            b.thaw()
        end)
        expect.equal(#received, 3)
    end)

    spec.test("a server cut off from the service receives nothing and cannot publish", function(expect)
        local received = exchange(1, 3, function(world)
            world.messaging.setBlocked("B", true)
        end)
        expect.equal(#received, 0)
        runInWorld(1, function(world)
            world.addServer("A")
            world.messaging.setBlocked("A", true)
            expect.fails(function()
                world.messaging.connect("A"):PublishAsync("topic", {})
            end)
        end)
    end)
end
