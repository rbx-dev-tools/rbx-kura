# Installation

Kura is one package for the core and one package per module. A game installs the core and only the modules it wants, all from the same git tag of the repository, with [pesde](https://pesde.dev). Nothing is published to a registry: pesde reads the packages straight from git.

The library runs on the server only. A client never writes its own data.

The `pesde.toml` below installs the core and the two modules the [getting started](getting-started.md) page uses, the receipts and the inbox: follow this page, then that one.

## With pesde, from git

Install pesde with the tool manager you already use (`mise use github:pesde-pkg/pesde`, or a release from its GitHub page), then write the `pesde.toml` of your game. Each package is a folder of the repository (`path`), and `rev` is a tag or a commit:

```toml
name = "you/mygame"
version = "0.1.0"
private = true

[target]
environment = "roblox"

[dependencies]
# rev: the tag of a release, "v" and its version
Kura = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "src" }
Receipts = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/receipts" }
Inbox = { repo = "rbx-dev-tools/rbx-kura", rev = "{{ kura.tag }}", path = "modules/inbox" }
```

Then run `pesde install`. Pesde writes the folder `roblox_packages`, with one file per alias you chose (`Kura.luau`, `Receipts.luau`, `Inbox.luau`) and the packages themselves under `roblox_packages/.pesde`. A module brings what it depends on, and every package of one tag shares one copy of the core. A game still lists a module it creates itself: gifts depend on the inbox and the receipts, and `Gifts.create(store, receipts, inbox)` takes their handles, so a game with gifts lists all three. Keep `rev` the same tag on every line, commit your `pesde.lock`, and change the tag on every line at once to update.

Put the folder in ServerStorage under the name `Packages` in your Rojo project file, and leave the spec files out with `globIgnorePaths`:

```json
{
  "name": "mygame",
  "globIgnorePaths": ["**/*.spec.luau"],
  "tree": {
    "$className": "DataModel",
    "ServerStorage": {
      "Packages": { "$path": "roblox_packages" }
    }
  }
}
```

Pesde ships the whole folder of a git dependency, so the specs of the library come with it. They require files that exist only in the repository of Kura. Nothing in the library requires them, so in a game they sit unused, but a test runner that requires every `.spec` module it finds would fail on them. The glob also leaves the specs of your own game out of the place.

Then require each package by its alias:

<!-- example: install/requirePackages -->
```luau
local ServerStorage = game:GetService("ServerStorage")
local Kura = require(ServerStorage.Packages.Kura)
local Receipts = require(ServerStorage.Packages.Receipts)

local store = Kura.createStore({ storeName = "mygame" })
local receipts = Receipts.create(store)
```

The packages and the folder each module is in:

| Package | `path` | Depends on |
|---|---|---|
| `kura/kura`, the core | `src` | |
| `kura/receipts` | `modules/receipts` | core |
| `kura/game_passes` | `modules/gamePasses` | core |
| `kura/inbox` | `modules/inbox` | core |
| `kura/gifts` | `modules/gifts` | core, inbox, receipts |
| `kura/drops` | `modules/drops` | core, inbox |
| `kura/orders` | `modules/orders` | core |
| `kura/transactions` | `modules/transactions` | core |
| `kura/shared` | `modules/shared` | core |
| `kura/audit` | `modules/audit` | core |
| `kura/switches` | `modules/switches` | core |
| `kura/player_text` | `modules/playerText` | core |
| `kura/rate_limit` | `modules/rateLimit` | core |

What pesde does here, measured on pesde 0.7.6:

- A git dependency names a folder of the repository with `path`; that folder holds its own `pesde.toml`. The repository is a pesde workspace (`workspace_members = ["src", "modules/*"]`), and the dependencies between its members are installed from the same tag as the package that names them.
- The links pesde writes require by string (`require("./.pesde/...")`), which Roblox runs without a sync tool script; pesde warns that it found no `roblox_sync_config_generator` and links all the same.
- Pesde ships the whole folder of a git dependency: the spec files beside the sources come with it (the `globIgnorePaths` above leaves them out).
- A tag must never move: pesde keeps what it read for a revision, and a moved tag is not read again.
- Pesde installs Wally packages from git too, so a game that already uses Wally packages can keep them in the same `pesde.toml`.

## Your game's specs

A game's Lune specs use the memory world, `checkDeclarations` and the snapshots of the entry `testing`, which the core loads on demand:

<!-- example: install/gameSpec -->
```luau
local Kura = require("../roblox_packages/Kura")
local Testing = Kura.loadTesting()
local world = Testing.createMemoryWorld()
```

[Studio and testing](guides/studio-and-testing.md) shows each of them.

## Without pesde: a git submodule

A game that does not use pesde adds the repository as a git submodule, at a tag:

```sh
git submodule add https://github.com/rbx-dev-tools/rbx-kura vendor/rbx-kura
git -C vendor/rbx-kura checkout {{ kura.tag }}
```

and maps the core and each module it wants in its Rojo project file. Keep `"globIgnorePaths": ["**/*.spec.luau"]` at the top of that file, as above. The core keeps the name `src` and the modules folder the name `modules`, side by side: each module finds the core and the modules it depends on through the files of its `roblox_packages` folder, which the repository holds and which point at those two folders.

```json
{
  "ServerStorage": {
    "Kura": {
      "$className": "Folder",
      "src": { "$path": "vendor/rbx-kura/src" },
      "modules": {
        "$className": "Folder",
        "receipts": { "$path": "vendor/rbx-kura/modules/receipts" },
        "inbox": { "$path": "vendor/rbx-kura/modules/inbox" }
      }
    }
  }
}
```

<!-- example: install/submodule -->
```luau
local Kura = require(ServerStorage.Kura.src)
local Receipts = require(ServerStorage.Kura.modules.receipts)
```

A module needs the modules it depends on mapped beside it (gifts need `inbox` and `receipts`).
