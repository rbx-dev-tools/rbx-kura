-- The texts of the services over the engine (design 3.1).

return table.freeze({
    -- Raised by `createPlayerData` (and every call that builds the services itself) where no
    -- Roblox engine runs: in Lune, a spec or a tool outside Roblox.
    NO_ENGINE = "no Roblox engine here: pass `services`, for example a memory world's "
        .. '(`services = world.server("server-a")`)',
})
