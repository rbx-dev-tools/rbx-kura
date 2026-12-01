# Plugins

Small plugins for games, built on the public hooks of the core and nothing else: `playerData.allow`, before every operation and update, and `playerData.signals.applied`, after an operation (requirement A14). A plugin keeps no data in the record and takes no part in the save; what must be saved in the same write as a change is a module, and the official modules stay in `src/modules/`, tested and released with the core.

Each folder is one plugin, publishable as its own package. It requires the library's public types and nothing of its internals, follows the conventions of the library (one function per file, `*Types.luau`, `*Format.luau`, a spec next to each file it tests) and is analysed and tested with the rest: `lune run spec -- plugins`, `lune run analyze`.

| Plugin | What it does | Requirement |
|---|---|---|
| [`rateLimit`](rateLimit/createRateLimit.luau) | A token bucket per player on the operations a game names; refused with `Limited` | E6 |

How to write one: [Writing a small module](../docs/concepts/writing-a-module.md).
