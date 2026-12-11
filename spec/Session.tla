------------------------------ MODULE Session ------------------------------
(***************************************************************************)
(* Session ownership of ONE record by several servers (requirements P1 to  *)
(* P4, E1, E9).  The record and its transforms are in SessionRecord.tla.   *)
(*                                                                         *)
(* Time.  Wall clocks are not comparable between servers, so the spec has  *)
(* none.  Each server only measures durations on its own clock.  The spec  *)
(* keeps those durations as ages (lease, pend, wait) that grow on every    *)
(* Tick by a rate picked per server in Rates: the ratio between the        *)
(* largest and the smallest rate is the bounded drift.  Ages saturate.     *)
(*                                                                         *)
(* Platform faults: a call fails without writing (DsFail), writes and      *)
(* still raises (DsLoseReply), or raises and lands later (DsTimeout then   *)
(* LateLand).  Servers freeze and resume, and crash for good (a new        *)
(* process is another server: a JobId is never reused).                    *)
(*                                                                         *)
(* Release.  It is asked for first (the exits close), then sent, and sent  *)
(* again with a new revision until it answers: the session may wait        *)
(* between the two (a reserved slice, the lane).                           *)
(*                                                                         *)
(* Teleport (E9).  A holder may save and release in ONE try that it can    *)
(* cancel: when the call is known not to have left, the session is active  *)
(* again; when its outcome is unknown, the session sends ordinary saves    *)
(* (phase "resolving") until one answers.  A release may be asked for      *)
(* before the teleport is settled: it overtakes it, and takes the record   *)
(* whatever the try answers.                                               *)
(***************************************************************************)
EXTENDS SessionRecord

EndPhase == IF Reload THEN "idle" ELSE "done"

Init ==
    /\ rec = InitRec
    /\ phase = [s \in Servers |-> "idle"]
    /\ frozen = [s \in Servers |-> FALSE]
    /\ sess = [s \in Servers |-> 0]
    /\ rev = [s \in Servers |-> 0]
    /\ obs = [s \in Servers |-> NoObs]
    /\ wait = [s \in Servers |-> 0]
    /\ lease = [s \in Servers |-> Valid]
    /\ pend = [s \in Servers |-> 0]
    /\ saveOk = [s \in Servers |-> FALSE]
    /\ relSeen = [s \in Servers |-> FALSE]
    /\ tp = [s \in Servers |-> "none"]
    /\ snap = [s \in Servers |-> 0]
    /\ here = [s \in Servers |-> FALSE]
    /\ owed = [s \in Servers |-> "no"]
    /\ net = [s \in Servers |-> Idle]
    /\ late = [s \in Servers |-> Idle]
    /\ faults = 0
    /\ staleExit = FALSE /\ foreignCommit = FALSE /\ falseSaved = FALSE
    /\ falseLost = FALSE /\ badSend = FALSE /\ quietAsked = FALSE

Alive(s) == phase[s] # "dead" /\ ~frozen[s]

----------------------------------------------------------------------------
(* Server steps.                                                           *)

\* The player joins server s, or the library loads again the record of a
\* teleport that did not happen (auto).
BeginLoad(s, auto) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "idle"
    /\ IF auto THEN owed[s] = "owed" /\ UNCHANGED here
               ELSE here' = [here EXCEPT ![s] = TRUE]
    /\ owed' = [owed EXCEPT ![s] = IF auto THEN "auto" ELSE "no"]
    /\ phase' = [phase EXCEPT ![s] = "loading"]
    /\ UNCHANGED <<rec, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, net, late, faults, hist>>

StartLoad(s) == BeginLoad(s, FALSE)
AutoReload(s) == BeginLoad(s, TRUE)

\* The player leaves while its record is being loaded, or is about to be
\* loaded again.  A player who leaves a session it holds is Leave or Overtake.
Depart(s) ==
    /\ Teleports /\ here[s] /\ phase[s] # "dead"
    /\ phase[s] = "loading" \/ (phase[s] = "idle" /\ owed[s] = "owed")
    /\ here' = [here EXCEPT ![s] = FALSE]
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, owed, net, late, faults, hist>>

\* One load attempt.  It asks for a takeover only when the counter it
\* observed has stayed unchanged for Patience on its own clock.  The fresh
\* read that comes first and the send are one step: the record may still move
\* before the claim runs, which is the same as a read made earlier.  The claim
\* carries the epoch of that read.  A read that finds the record already this
\* server's sends nothing: it adopts the record (ReadAdopt).
SendClaim(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "loading"
    /\ rec.owner # s
    /\ \E steal \in BOOLEAN :
        /\ steal => (Bug = "WallClock" /\ obs[s] # NoObs)
        /\ LET due == obs[s] # NoObs /\ wait[s] >= Patience
               exp == IF due THEN obs[s] ELSE NoObs
           IN net' = [net EXCEPT ![s] = ClaimMsg(exp[1], exp[2], steal, rec.epoch)]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, saveOk,
                   relSeen, tp, snap, player, late, faults, hist>>

\* An owned write with a new revision.  The local lease timer (pend) starts
\* before it is sent.
Send(s, releases) ==
    /\ Alive(s) /\ net[s] = Idle
    /\ rev' = [rev EXCEPT ![s] = rev[s] + 1]
    /\ net' = [net EXCEPT ![s] = Msg("write", sess[s], rev[s] + 1, releases)]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, frozen, sess, obs, wait, lease, saveOk, relSeen, player,
                   late, faults, hist>>

\* A save or a renewal: they are the same write.
SendWrite(s) ==
    /\ phase[s] = "active" /\ ~relSeen[s] /\ rev[s] < MaxRenew
    /\ Send(s, FALSE)
    /\ UNCHANGED <<phase, tp, snap>>

\* A release is asked for: the exits close at once, nothing is sent yet.
Ask(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "active"
    /\ phase' = [phase EXCEPT ![s] = "releasing"]
    /\ UNCHANGED <<rec, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, player, net, late, faults, hist>>

Leave(s) == ~relSeen[s] /\ Ask(s)   \* the player leaves, or the game releases
Yield(s) == relSeen[s] /\ Ask(s)    \* another server asked

\* A release is asked for while a teleport is not settled.  The write of the
\* teleport, or the save that resolves it, may be in flight: it stays so.
Overtake(s) ==
    /\ Teleports /\ Alive(s) /\ tp[s] = "try"
    /\ phase' = [phase EXCEPT ![s] = "releasing"]
    /\ tp' = [tp EXCEPT ![s] = IF phase[s] = "releasing" THEN "over" ELSE "none"]
    /\ UNCHANGED <<rec, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, snap, player, net, late, faults, hist>>

\* Save and release in one write.  The first try takes the final snapshot;
\* every later try sends the same data under a new revision.
SendRelease(s) ==
    /\ phase[s] = "releasing" /\ tp[s] = "none" /\ rev[s] < MaxRev
    /\ Send(s, TRUE)
    /\ snap' = [snap EXCEPT ![s] = IF snap[s] = 0 THEN rev[s] + 1 ELSE snap[s]]
    /\ UNCHANGED <<phase, tp>>

\* The game teleports the player: one try to save and release.
Teleport(s) ==
    /\ Teleports /\ phase[s] = "active" /\ ~relSeen[s] /\ rev[s] < MaxRenew
    /\ Send(s, TRUE)
    /\ phase' = [phase EXCEPT ![s] = "releasing"]
    /\ tp' = [tp EXCEPT ![s] = "try"]
    /\ snap' = [snap EXCEPT ![s] = rev[s] + 1]

\* The one try of a teleport raised and may have landed.  The session sends
\* ordinary saves until one answers; it is not active meanwhile.  A save that
\* commits proves the release had not landed, and the revision guard keeps
\* it from landing later.
Resolve(s) ==
    /\ tp[s] = "try" /\ phase[s] \in {"releasing", "resolving"} /\ rev[s] < MaxRenew
    /\ Send(s, FALSE)
    /\ phase' = [phase EXCEPT ![s] = "resolving"]
    /\ UNCHANGED <<tp, snap>>

\* The session is over.  again: the record is to be loaded again here.
EndSession(s, again) ==
    /\ phase' = [phase EXCEPT ![s] = EndPhase]
    /\ sess' = [sess EXCEPT ![s] = 0]
    /\ rev' = [rev EXCEPT ![s] = 0]
    /\ lease' = [lease EXCEPT ![s] = Valid]
    /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
    /\ relSeen' = [relSeen EXCEPT ![s] = FALSE]
    /\ snap' = [snap EXCEPT ![s] = 0]
    /\ owed' = [owed EXCEPT ![s] = IF again /\ Reload THEN "owed" ELSE "no"]
    /\ here' = [here EXCEPT ![s] = again /\ Reload /\ here[s]]
    /\ UNCHANGED <<obs, wait>>

\* The lease starts at the time read BEFORE the call was sent (pend), never
\* at the time the reply arrives.
NewLease(s) == IF Bug = "LeaseFromReply" THEN 0 ELSE Min(pend[s], Valid)

\* A load ends: the record is held.  A load made for a player who has left
\* gives the record back at once.
Acquire(s, e, r, leased) ==
    /\ phase' = [phase EXCEPT ![s] =
          IF here[s] \/ (Bug = "ReloadForGone" /\ owed[s] = "auto")
          THEN "active" ELSE "releasing"]
    /\ sess' = [sess EXCEPT ![s] = e]
    /\ rev' = [rev EXCEPT ![s] = r]
    /\ obs' = [obs EXCEPT ![s] = NoObs]
    /\ wait' = [wait EXCEPT ![s] = 0]
    /\ owed' = [owed EXCEPT ![s] = "no"]
    /\ IF leased THEN /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
                      /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
                 ELSE UNCHANGED <<lease, saveOk>>
    /\ UNCHANGED <<relSeen, snap, here>>

\* The fresh read of a load finds the record already this server's: an
\* earlier claim landed after all.  Nothing is sent, and the session is
\* adopted with no lease, as on the reply "mine".
ReadAdopt(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "loading"
    /\ rec.owner = s
    /\ Acquire(s, rec.epoch, rec.renewCount, Bug = "AdoptWithLease")
    /\ UNCHANGED <<rec, frozen, pend, tp, net, late, faults, hist>>

\* A teleport is cancelled, or was settled by a save: the session serves again.
Reopen(s) ==
    /\ phase' = [phase EXCEPT ![s] = "active"]
    /\ snap' = [snap EXCEPT ![s] = 0]
    /\ UNCHANGED <<sess, rev, obs, wait, player>>

\* The try of a teleport may be cancelled by the thread that waits for it: a
\* release asked for meanwhile has taken the session from that thread.
Cancels(s) ==
    /\ phase[s] = "releasing"
    /\ tp[s] = "try" \/ (tp[s] = "over" /\ Bug = "OvertakenReopens")

Stay == UNCHANGED <<phase, sess, rev, obs, wait, lease, saveOk, relSeen, snap, player>>

\* What the thread of the teleport does with a release that was saved: it
\* sends the player, unless a release was asked for meanwhile.
Sends(s, m) ==
    /\ phase[s] = "releasing" /\ m.k \in {"released", "landed"}
    /\ tp[s] = "try" \/ (tp[s] = "over" /\ Bug = "TeleportBlindToRelease")

HandleReply(s) ==
    /\ Alive(s) /\ ~IsCall(net[s]) /\ net[s] # Idle
    /\ LET m == net[s] IN
       \* raised: the call that sends the player raised, the record is loaded again.
       \E raised \in BOOLEAN :
       /\ raised => Sends(s, m)
       /\ badSend' = (badSend \/ (Sends(s, m) /\ tp[s] = "over"))
       /\ CASE phase[s] = "loading" /\ m.k = "taken" -> Acquire(s, m.e, 0, TRUE)
            [] phase[s] = "loading" /\ m.k = "mine" ->
                 \* An earlier claim of this server landed after all, at a time
                 \* nobody knows: the session is adopted with no lease, and
                 \* earns one with a confirmed write.
                 Acquire(s, m.e, m.r, Bug = "AdoptWithLease")
            [] phase[s] = "loading" /\ m.k = "held" ->
                 \* The taker's timer starts when the reply ARRIVES, and only
                 \* restarts when what it observed changed.
                 /\ IF <<m.e, m.r>> = obs[s]
                    THEN UNCHANGED <<obs, wait>>
                    ELSE /\ obs' = [obs EXCEPT ![s] = <<m.e, m.r>>]
                         /\ wait' = [wait EXCEPT ![s] =
                                IF Bug = "TakerTimerFromSend" THEN Min(pend[s], Patience) ELSE 0]
                 /\ UNCHANGED <<phase, sess, rev, lease, saveOk, relSeen, snap, player>>
            [] phase[s] = "active" /\ m.k = "saved" ->
                 /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
                 /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
                 /\ relSeen' = [relSeen EXCEPT ![s] = m.f]
                 /\ UNCHANGED <<phase, sess, rev, obs, wait, snap, player>>
            [] phase[s] = "active" /\ m.k = "error" ->
                 \* Failed or unknown: value is frozen until a write is confirmed.
                 /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
                 /\ UNCHANGED <<phase, sess, rev, obs, wait, lease, relSeen, snap, player>>
            [] m.k = "notowned" /\ phase[s] \in {"active", "releasing", "resolving"} ->
                 EndSession(s, FALSE)
            [] m.k \in {"released", "landed"} /\ phase[s] \in {"active", "releasing"} ->
                 EndSession(s, raised)
            [] m.k = "landed" /\ phase[s] = "resolving" ->
                 \* The release of the teleport had landed: the record is free,
                 \* and it is loaded again on this server.
                 EndSession(s, TRUE)
            [] m.k = "saved" /\ phase[s] = "resolving" ->
                 \* A save committed after the unknown release: the session holds.
                 /\ Reopen(s)
                 /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
                 /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
                 /\ relSeen' = [relSeen EXCEPT ![s] = m.f]
            [] m.k = "failed" /\ Cancels(s) ->
                 \* The try is known not to have left: cancelled.  Value stays
                 \* frozen until a write is confirmed, as after any failed save.
                 /\ Reopen(s)
                 /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
                 /\ UNCHANGED <<lease, relSeen>>
            [] m.k = "error" /\ Cancels(s) /\ Bug = "TeleportCancelBlind" ->
                 \* Broken: cancel on an unknown outcome and serve on, lease kept.
                 Reopen(s) /\ UNCHANGED <<lease, saveOk, relSeen>>
            [] OTHER -> Stay
    \* An overtaken try has answered: the release that follows is an ordinary one.
    /\ tp' = [tp EXCEPT ![s] =
          IF phase'[s] \in {"releasing", "resolving"} /\ tp[s] = "try" THEN "try" ELSE "none"]
    /\ net' = [net EXCEPT ![s] = Idle]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, frozen, late, faults, staleExit, foreignCommit, falseSaved,
                   falseLost, quietAsked>>

\* The local check made at the moment a value would leave the profile.
LeaseValid(s) ==
    /\ \/ phase[s] = "active"
       \/ phase[s] = "releasing" /\ Bug = "ExitWhileReleasing"
       \/ phase[s] = "releasing" /\ ExitBeforeSnapshot /\ tp[s] = "none" /\ snap[s] = 0
    /\ lease[s] < Valid
    /\ saveOk[s]
    /\ Bug = "ReleaseInRenewalExitsClosed" => net[s] = Idle

Holds(s) == rec.owner = s /\ rec.epoch = sess[s]

\* A value leaves the profile through s (gift, trade, drop, purchase grant).
ValueExit(s) ==
    /\ Alive(s) /\ LeaseValid(s)
    /\ staleExit' = (staleExit \/ ~Holds(s))
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend, saveOk, relSeen,
                   tp, snap, player, net, late, faults, foreignCommit, falseSaved,
                   falseLost, badSend, quietAsked>>

----------------------------------------------------------------------------
(* Server faults.                                                          *)

Freeze(s) ==
    /\ CanFault /\ Alive(s)
    /\ frozen' = [frozen EXCEPT ![s] = TRUE]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, player, net, late, hist>>

Resume(s) ==
    /\ frozen[s]
    /\ frozen' = [frozen EXCEPT ![s] = FALSE]
    /\ UNCHANGED <<rec, phase, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, player, net, late, faults, hist>>

\* The process dies and never comes back.  Its call in flight may still land.
Crash(s) ==
    /\ CanFault /\ phase[s] # "dead"
    /\ phase' = [phase EXCEPT ![s] = "dead"]
    /\ frozen' = [frozen EXCEPT ![s] = FALSE]
    /\ sess' = [sess EXCEPT ![s] = 0]
    /\ rev' = [rev EXCEPT ![s] = 0]
    /\ obs' = [obs EXCEPT ![s] = NoObs]
    /\ wait' = [wait EXCEPT ![s] = 0]
    /\ lease' = [lease EXCEPT ![s] = Valid]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
    /\ relSeen' = [relSeen EXCEPT ![s] = FALSE]
    /\ tp' = [tp EXCEPT ![s] = "none"]
    /\ snap' = [snap EXCEPT ![s] = 0]
    /\ here' = [here EXCEPT ![s] = FALSE]
    /\ owed' = [owed EXCEPT ![s] = "no"]
    /\ net' = [net EXCEPT ![s] = IF IsCall(net[s]) THEN net[s] ELSE Idle]
    /\ CountFault
    /\ UNCHANGED <<rec, late, hist>>

----------------------------------------------------------------------------
(* Time.  A frozen server does not act, but its clock keeps counting: the  *)
(* lease relies on that (see the FrozenClockStops variant).                *)

Runs(s) == phase[s] # "dead" /\ ~(Bug = "FrozenClockStops" /\ frozen[s])

Tick ==
    /\ \E d \in [Servers -> Rates] :
        /\ lease' = [s \in Servers |->
              IF Runs(s) /\ phase[s] \in {"active", "releasing", "resolving"}
              THEN Min(lease[s] + d[s], Valid) ELSE lease[s]]
        /\ wait' = [s \in Servers |->
              IF Runs(s) /\ phase[s] = "loading" /\ obs[s] # NoObs
              THEN Min(wait[s] + d[s], Patience) ELSE wait[s]]
        /\ pend' = [s \in Servers |->
              IF Runs(s) /\ net[s] # Idle
              THEN Min(pend[s] + d[s], PendCap) ELSE pend[s]]
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, saveOk, relSeen, tp, snap,
                   player, net, late, faults, hist>>

----------------------------------------------------------------------------
Next ==
    \/ Tick
    \/ \E s \in Servers :
        \/ StartLoad(s) \/ AutoReload(s) \/ Depart(s) \/ SendClaim(s) \/ ReadAdopt(s)
        \/ SendWrite(s)
        \/ Leave(s) \/ Yield(s) \/ Overtake(s) \/ SendRelease(s)
        \/ Teleport(s) \/ Resolve(s) \/ HandleReply(s) \/ ValueExit(s)
        \/ DsApply(s) \/ DsLoseReply(s) \/ DsFail(s) \/ DsTimeout(s) \/ LateLand(s)
        \/ Freeze(s) \/ Resume(s) \/ Crash(s)

Spec == Init /\ [][Next]_vars

\* Fairness for the liveness property: time passes, live servers keep
\* trying, the DataStore answers, frozen servers wake up.  Faults are never
\* fair, and the liveness model bounds them (BoundFaults).
Fairness ==
    /\ WF_vars(Tick)
    /\ \A s \in Servers :
        /\ WF_vars(SendClaim(s))
        /\ WF_vars(ReadAdopt(s))
        /\ WF_vars(SendWrite(s))
        /\ WF_vars(Yield(s))
        /\ WF_vars(SendRelease(s))
        /\ WF_vars(Resolve(s))
        /\ WF_vars(HandleReply(s))
        /\ WF_vars(DsApply(s))
        /\ WF_vars(Resume(s))

FairSpec == Spec /\ Fairness

----------------------------------------------------------------------------
(* Properties.                                                             *)

TypeOK ==
    /\ rec.owner \in Servers \cup {NoOwner}
    /\ rec.epoch \in Nat /\ rec.renewCount \in Nat /\ rec.data \in Nat
    /\ rec.lastRev \in Nat /\ rec.lastRel \in BOOLEAN
    /\ rec.releaseRequested \in BOOLEAN
    /\ \A s \in Servers :
        /\ phase[s] \in {"idle", "loading", "active", "releasing", "resolving", "done", "dead"}
        /\ tp[s] \in {"none", "try", "over"} /\ owed[s] \in {"no", "owed", "auto"}
        /\ here[s] \in BOOLEAN /\ snap[s] \in 0..MaxRev
        /\ lease[s] \in 0..Valid /\ wait[s] \in 0..Patience /\ pend[s] \in 0..PendCap
        /\ rev[s] \in 0..MaxRev

\* P1.  Every committed owned write comes from the owner of the epoch.
OwnedWritesByOwner == ~foreignCommit

\* P2, P3.  Whenever the local lease check passes, the server is the holder
\* in the record, in its own epoch.
LeaseImpliesHolder == \A s \in Servers : LeaseValid(s) => Holds(s)

\* P2, P3.  No value ever left through a server that was not the holder.
NoStaleExit == ~staleExit

\* At most one server passes the local lease check.
OneLease == \A s, t \in Servers : (LeaseValid(s) /\ LeaseValid(t)) => s = t

\* P1, E2.  The record never names as its owner a server whose session is
\* over and that is not loading it again: no lock outlives its session.  A
\* crashed server is left out: its call in flight may still land, and the
\* lease is what frees the record then.
NoGhostLock == \A s \in Servers : rec.owner = s => phase[s] \notin {"idle", "done"}

\* P1.  The epoch never decreases.
EpochNeverDecreases == [][rec'.epoch >= rec.epoch]_vars

\* P1.  The stored data never goes back to an earlier session, and within a
\* session the stored revision never goes back.
DataNeverRegresses ==
    [][/\ rec'.data >= rec.data
       /\ (rec'.epoch = rec.epoch /\ rec'.owner = rec.owner) => rec'.renewCount >= rec.renewCount]_vars

\* E1, P4.  A session told that its release was saved has its final data in
\* the key, written by a release, and no longer holds the record.
SavedMeansFinal == ~falseSaved

\* E1.  A session told that the record was lost does not have its final
\* release in the key.
LostMeansLost == ~falseLost

\* E9.  The thread of a teleport does not send the player once a release was
\* asked for on the session.
SendRespectsRelease == ~badSend

\* P4.  A session whose release was asked for never serves again.
ReleaseSticks ==
    [][\A s \in Servers :
          (phase[s] = "releasing" /\ tp[s] # "try") => phase'[s] \notin {"active", "resolving"}]_vars

\* P4, E9.  No server keeps a record open for a player who has left it.
HeldMeansPresent == \A s \in Servers : phase[s] = "active" => here[s]

\* T6, P1.  A quiet load never asks a holder for its record.
NoQuietRequest == ~quietAsked

\* P4.  A server that started loading ends up holding the record (or dies).
EventuallyLoads ==
    \A s \in Servers : (phase[s] = "loading") ~> (phase[s] \in {"active", "dead"})

\* Sanity (expected to FAIL): these say that a release found in the key and
\* a record loaded again after a teleport are unreachable.  TLC must give a
\* trace for each, or the model would be vacuous.
NeverLanded == \A s \in Servers : net[s].k # "landed"
NeverLoadedAgain ==
    \A s \in Servers : ~(owed[s] = "auto" /\ phase[s] = "loading" /\ net[s].k = "taken")

\* State constraint of the safety models: with unbounded faults two loading
\* servers can take the record from each other for ever.
EpochBound == rec.epoch <= MaxEpoch
Symm == Permutations(Servers \ Quiet)

----------------------------------------------------------------------------
(* View of the safety models.  TLC counts two states as one when their     *)
(* View is equal.  The View blanks a value only where no step and no       *)
(* property can read it again; spec/README.md gives the argument.  It      *)
(* holds for Bug = "none" only: a broken variant keeps every variable,     *)
(* except in the Session_View* configs, which check that it hides no bug.  *)

\* The lease age can still reach LeaseValid: now, or after a teleport is
\* cancelled, which keeps it.
LeaseLive(s) ==
    \/ phase[s] = "active"
    \/ phase[s] = "releasing" /\ tp[s] = "try"
    \/ phase[s] = "releasing" /\ ExitBeforeSnapshot /\ tp[s] = "none" /\ snap[s] = 0

\* "Last write confirmed": every way back to "active" sets it.
SaveOkLive(s) ==
    \/ phase[s] = "active"
    \/ phase[s] = "releasing" /\ ExitBeforeSnapshot /\ tp[s] = "none" /\ snap[s] = 0

\* A release request seen: read only by an active session.
RelSeenLive(s) == phase[s] = "active" \/ (phase[s] = "releasing" /\ tp[s] = "try")

\* The age of the call in flight: read only by a reply that starts a lease.
PendLive(s) == phase[s] \in {"loading", "active", "resolving"}

\* A claim takes over only if the record is still at the <<epoch, renewCount>>
\* it carries, and takes a free record only in its basis epoch.  Both pairs
\* only grow, so once the record moved past them they never match again.
ClaimView(m) ==
    IF m.k # "claim" THEN m
    ELSE LET seen == <<m.e, m.r>> = <<rec.epoch, rec.renewCount>> IN
         ClaimMsg(IF seen THEN m.e ELSE 0, IF seen THEN m.r ELSE 0, m.f,
                  IF m.b < rec.epoch THEN 0 ELSE m.b)

\* What the last owned write left is read only by the session that made it
\* (Final, the "landed" check).  Once no server is in that session, none
\* will be again: a new session has a higher epoch.
LastWriteLive == \E s \in Servers : sess[s] # 0 /\ sess[s] = rec.data

\* The blanked state, whatever the Bug.  Only the configs of broken/ named
\* Session_View* use it with a bug: they show that it does not hide those.
BlankView ==
    <<IF LastWriteLive THEN rec
           ELSE [rec EXCEPT !.data = 0, !.lastRev = 0, !.lastRel = FALSE],
           phase, frozen, sess, rev, obs, wait,
           [s \in Servers |-> IF LeaseLive(s) THEN lease[s] ELSE Valid],
           [s \in Servers |-> IF PendLive(s) THEN pend[s] ELSE 0],
           [s \in Servers |-> saveOk[s] /\ SaveOkLive(s)],
           [s \in Servers |-> relSeen[s] /\ RelSeenLive(s)],
           tp, snap, here, owed,
           [s \in Servers |-> ClaimView(net[s])],
           [s \in Servers |-> ClaimView(late[s])],
           faults, hist>>

View == IF Bug = "none" THEN BlankView ELSE vars
=============================================================================
