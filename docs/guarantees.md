# What is guaranteed

What the library promises your game, how each promise is tested, and what no Roblox data library can promise at all.

## How a promise is tested

A promise counts as kept when a test that tries to break it passes, not when the code compiles. The library is tested on a **simulation of a Roblox experience**: several game servers, the data stores, messaging, players and purchases, in simulated time. It injects the failures real servers meet (write conflicts, throttling, a write that lands but returns an error, frozen and resumed servers, clocks that disagree, outages), then checks the whole history for lost or duplicated value. The same seed replays the same history, so every failure found can be studied and fixed.

Two other checks back the simulation: mathematical models of how a player changes server and how gifts travel, checked by a model checker; and a suite that runs the same calls on the simulated data store and on the real Roblox service, so the simulation cannot quietly differ from Roblox. The core has also run on live Roblox servers. No game with live players runs on the library yet.

## Every game: the core

| The library promises | Tested by |
|---|---|
| **Two servers never both save a player's data.** A server that lost the player cannot write their data, even if it does not know yet. | A frozen server that wakes up, a lost message, a server whose player was taken and that then tries to save. |
| **A server that lost the player, or whose saves fail, stops letting coins and items out**, while the player keeps playing. | Frozen servers, lost messages, a server cut off from the data store. |
| **A live server's player is never taken from it**, whatever the clocks of the servers say. | Server clocks off by up to ten minutes; a server cut off from the data store. |
| **A player who changes server finds everything**, including on a quick return to the same server. | Changes of server, quick rejoins, a save that landed but returned an error. |
| **An outage neither kicks players nor loses data.** | Data store outages of five minutes and of one hour. |
| **A stale value from Roblox's read cache never ends a session or refuses a load.** | The read cache in every test, and on the real service. |
| **`Saved` means the data is in the data store.** | Saves that land but return an error, saves that keep failing. |
| **A save retried never applies twice**, and a late copy of an old save changes nothing. | Repeated save failures, replayed purchases. |
| **Every player is saved every few seconds**: a crash loses at most one save period. | Server crashes, many players leaving at once. |
| **Shutdown saves everything that can be saved**, including players already leaving. | A shutdown with fifty players, a shutdown during a purchase. |
| **A failed load destroys nothing**: a default is never written over existing data. | Outages during loads. |
| **Corrupt data neither spreads nor is erased**: data that holds value is never reset to its default. | Tests of the load. The safety switch that stops all loads when every load fails is not built yet. |

## Games that sell or move value: the modules

| The library promises | Tested by |
|---|---|
| **A purchase is never lost and never granted twice.** Roblox is told a purchase went through only once the grant is saved. | Replayed receipts, a grant that cannot be applied, a shutdown during a purchase. |
| **A gift leaves the sender before it reaches the receiver**, even when the sender's server crashes. A dropped item belongs to exactly one player at every moment. | A gift then a crash, a drop then a crash, an item returning to its owner. |
| **A gift is delivered exactly once**, in the order sent, and a gift that cannot be applied is kept aside for support, never lost. | Late and out-of-order deliveries, a flood of gifts, a credit refused. |
| **A trade is all or nothing.** In version 1, between players held by one server. | A crash, a concurrent writer or a competing trade at every step. |
| **A unique item is in one place**: a player's inventory, or a gift on its way. | Checked in every transfer test. |

## What no Roblox library can guarantee

Some failures cannot be prevented with what Roblox offers today: data stores have no transaction across keys and no lock, servers have no shared clock, and a server can freeze at any instant. These are to be detected and repaired, not promised, by this library or any other:

- **Value handed out outside the library by a server that froze.** If your game gives value outside the library (a reward given straight to another system, a message to another server), a server that froze and wakes up may act on old memory before it hears it lost the player. Value that goes through the library [moves only while the server is sure it holds the player](concepts/moving-value.md); value that does not has no such guard.
- **The moment in the middle of a trade.** A trade is all or nothing in the end, but for about a second the data it touches is reserved, and another server reading it then sees it half done.
- **The outcome of a save whose error is ambiguous, until the next save.** A data store call can fail and still have written. The library reports `Unknown` and finds out at the next save; it cannot know sooner.
- **History.** Data stores keep one version per key and per UTC hour, for 30 days. Up to an hour of history can be missing from a restore, and anything older than 30 days is gone unless the game keeps its own copies.
- **Duplication born from a bug in the game's own code.** An operation that gives coins it should not give is applied as written. Only what your game records from `signals.applied` shows it, after the fact.
- **A refund Roblox notified while the game's webhook endpoint was down.** Roblox does not send it again, so the withdrawal never reaches the player's data.
- **The progress since the last save of a server closed without `BindToClose`**, such as a moderation shutdown. It counts as a crash: at most one save period is lost, and another server takes the player once the closed one has clearly stopped saving.

And for this library in particular, version 1:

- trades only between players held by one server; value that crosses servers goes through the inbox (gifts);
- nothing runs unattended to finish a gift whose sender's server crashed: it is delivered at the sender's next load, or by a tool given a list of players;
- every timing (how often a player is saved, how long a server waits before taking a player over, how long a load may take) is a starting value, tuned on the simulation before 1.0.

The full list of guarantees, with how each is built and which test proves it, is on the [Internals](internals.md) page.
