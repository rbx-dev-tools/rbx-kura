------------------------------ MODULE Session ------------------------------
(***************************************************************************)
(* Session ownership of ONE record by several servers (requirements P1 to  *)
(* P4, E1).                                                                *)
(*                                                                         *)
(* The record lives in one DataStore key.  It holds the owner, an epoch    *)
(* that never decreases, a renewal counter and a release request.  Every   *)
(* write is an UpdateAsync: atomic on the key, its transform sees the      *)
(* current value and may cancel.                                           *)
(*                                                                         *)
(* Time.  Wall clocks are not comparable between servers, so the spec has  *)
(* none.  Each server only measures durations on its own clock.  The spec  *)
(* keeps those durations as ages (lease, pend, wait) that grow on every    *)
(* Tick by a rate picked per server in Rates: the ratio between the        *)
(* largest and the smallest rate is the bounded drift.  Ages saturate, so  *)
(* the state space is finite.                                              *)
(*                                                                         *)
(* Platform faults: a call fails without writing (DsFail), writes and      *)
(* still raises (DsLoseReply), or raises and lands later (DsTimeout then   *)
(* LateLand).  Servers freeze and resume, and crash for good (a new        *)
(* process is another server: a JobId is never reused).                    *)
(*                                                                         *)
(* Teleport (requirement E9).  A holder may save and release in ONE try    *)
(* that it can cancel: when the call is known not to have left, the        *)
(* session is active again with no confirmed write; when its outcome is    *)
(* unknown, the session sends ordinary saves (phase "resolving") and no    *)
(* value leaves until one of them is confirmed.                            *)
(***************************************************************************)
EXTENDS Integers, FiniteSets, TLC

CONSTANTS
    Servers,      \* the game servers (model values)
    NoOwner,      \* the absent lock (model value)
    Lease,        \* lease duration, in local clock units
    Margin,       \* safety margin, in local clock units
    Rates,        \* local clock units a server may count during one Tick
    MaxRenew,     \* bound on the owned writes of one session
    MaxEpoch,     \* the safety models stop exploring past this epoch
    MaxFaults,    \* fault budget, used only when BoundFaults
    BoundFaults,  \* TRUE: at most MaxFaults faults (for liveness)
    Reload,       \* TRUE: a server may load again after its session ended
    LateWrites,   \* TRUE: a call may raise and still land later
    Teleports,    \* TRUE: a holder may teleport its player (a release it can cancel)
    Bug           \* "none", or the name of a deliberately broken variant

ASSUME /\ Lease \in Nat /\ Margin \in Nat /\ Lease > Margin
       /\ Rates \subseteq (Nat \ {0}) /\ Rates # {}
       /\ MaxRenew \in Nat /\ MaxEpoch \in Nat /\ MaxFaults \in Nat
       /\ BoundFaults \in BOOLEAN /\ Reload \in BOOLEAN /\ LateWrites \in BOOLEAN
       /\ Teleports \in BOOLEAN
       /\ Bug \in {"none", "WallClock", "AbsentLockIsOurs", "NoEpochCheck",
                   "LeaseFromReply", "TakerTimerFromSend", "FrozenClockStops",
                   "NoRevisionGuard", "ExitWhileReleasing", "AdoptWithLease",
                   "ReleaseInRenewal", "ReleaseInRenewalExitsClosed",
                   "TeleportCancelBlind"}

VARIABLES
    rec,       \* the record in the DataStore
    phase,     \* per server: idle, loading, active, releasing, resolving, done, dead
    frozen,    \* per server: frozen servers take no step
    sess,      \* per server: epoch of its session (0 = none)
    rev,       \* per server: revision of its last owned write in the session
    obs,       \* per loading server: <<epoch, renewCount>> last observed
    wait,      \* per loading server: local time since obs was first seen
    lease,     \* per holder: local age of the confirmed lease
    pend,      \* per server: local time since the call in flight was sent
    saveOk,    \* per holder: the last write was confirmed (not failed, not unknown)
    relSeen,   \* per holder: it has read a release request
    tp,        \* per holder: its release is the one try of a teleport
    net,       \* per server: its call in flight, or the reply not yet handled
    late,      \* per server: a call that raised and may still land
    faults,    \* number of faults so far (moves only when BoundFaults)
    staleExit, \* history: value left through a server that was not the holder
    foreignCommit \* history: owned data was committed by a non-owner

vars == <<rec, phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
          relSeen, tp, net, late, faults, staleExit, foreignCommit>>

----------------------------------------------------------------------------
Valid   == Lease - Margin   \* a lease is trusted while its age is below this
Patience == Lease + Margin  \* a taker waits this long on an unchanged counter
PendCap == IF Bug = "TakerTimerFromSend" THEN Patience ELSE Valid

Min(a, b) == IF a < b THEN a ELSE b
NoObs == <<0, 0>>           \* an owned record always has epoch >= 1

Msg(k, e, r, f) == [k |-> k, e |-> e, r |-> r, f |-> f]
Idle == Msg("idle", 0, 0, FALSE)
IsCall(m) == m.k \in {"claim", "write"}
EndPhase == IF Reload THEN "idle" ELSE "done"

Init ==
    /\ rec = [owner |-> NoOwner, epoch |-> 0, renewCount |-> 0,
              releaseRequested |-> FALSE, data |-> 0]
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
    /\ tp = [s \in Servers |-> FALSE]
    /\ net = [s \in Servers |-> Idle]
    /\ late = [s \in Servers |-> Idle]
    /\ faults = 0
    /\ staleExit = FALSE
    /\ foreignCommit = FALSE

----------------------------------------------------------------------------
(* The transforms, as the DataStore runs them on the current record.       *)

Taken(s) == [rec EXCEPT !.owner = s, !.epoch = rec.epoch + 1,
                        !.renewCount = 0, !.releaseRequested = FALSE]

\* A load.  m.e, m.r: the <<epoch, renewCount>> the taker saw unchanged for
\* Patience, or NoObs.  m.f: steal on a date (only in the WallClock variant).
ClaimTransform(s, m) ==
    IF rec.owner = NoOwner
    THEN [rec |-> Taken(s), reply |-> Msg("taken", rec.epoch + 1, 0, FALSE), foreign |-> FALSE]
    ELSE IF rec.owner = s
    THEN [rec |-> rec, reply |-> Msg("mine", rec.epoch, rec.renewCount, FALSE), foreign |-> FALSE]
    ELSE IF m.f \/ (<<m.e, m.r>> # NoObs /\ <<m.e, m.r>> = <<rec.epoch, rec.renewCount>>)
    THEN [rec |-> Taken(s), reply |-> Msg("taken", rec.epoch + 1, 0, FALSE), foreign |-> FALSE]
    ELSE [rec |-> [rec EXCEPT !.releaseRequested = TRUE],
          reply |-> Msg("held", rec.epoch, rec.renewCount, FALSE), foreign |-> FALSE]

\* An owned write (save, renewal, or save and release when m.f).  It carries
\* the session epoch m.e and the session's write revision m.r.  A write whose
\* revision is not above the stored one is a late copy: it changes nothing.
Owns(s, e) == rec.owner = s /\ rec.epoch = e

\* Variants where a renewal that reads a release request releases by itself,
\* in the same write, before the holder knows it.
ReleasesInRenewal == Bug \in {"ReleaseInRenewal", "ReleaseInRenewalExitsClosed"}

WriteTransform(s, m) ==
    LET owned == Owns(s, m.e)
        fresh == m.r > rec.renewCount
        accept ==
            CASE Bug = "AbsentLockIsOurs" -> (owned /\ fresh) \/ rec.owner = NoOwner
              [] Bug = "NoEpochCheck"     -> rec.owner = s /\ fresh
              [] Bug = "NoRevisionGuard"  -> owned
              [] OTHER                    -> owned /\ fresh
        rel == m.f \/ (ReleasesInRenewal /\ rec.releaseRequested)
    IN IF accept
       THEN [rec |-> [owner |-> IF rel THEN NoOwner ELSE s,
                      epoch |-> rec.epoch,
                      renewCount |-> m.r,
                      releaseRequested |-> IF rel THEN FALSE ELSE rec.releaseRequested,
                      data |-> m.e],
             reply |-> IF rel /\ ~m.f THEN Msg("released", m.e, m.r, FALSE)
                       ELSE Msg("saved", m.e, m.r, rec.releaseRequested),
             foreign |-> ~owned]
       ELSE IF owned
       THEN [rec |-> rec, reply |-> Msg("saved", m.e, m.r, rec.releaseRequested), foreign |-> FALSE]
       ELSE [rec |-> rec, reply |-> Msg("notowned", 0, 0, FALSE), foreign |-> FALSE]

Transform(s, m) == IF m.k = "claim" THEN ClaimTransform(s, m) ELSE WriteTransform(s, m)

----------------------------------------------------------------------------
(* Fault budget.                                                           *)
CanFault == ~BoundFaults \/ faults < MaxFaults
CountFault == faults' = IF BoundFaults THEN faults + 1 ELSE faults

Alive(s) == phase[s] # "dead" /\ ~frozen[s]

----------------------------------------------------------------------------
(* Server steps.                                                           *)

\* The player joins server s.
StartLoad(s) ==
    /\ Alive(s) /\ net[s] = Idle
    /\ phase[s] = "idle"
    /\ phase' = [phase EXCEPT ![s] = "loading"]
    /\ UNCHANGED <<rec, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, net, late, faults, tp, staleExit, foreignCommit>>

\* One load attempt.  It asks for a takeover only when the counter it
\* observed has stayed unchanged for Patience on its own clock.
SendClaim(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "loading"
    /\ \E steal \in BOOLEAN :
        /\ steal => (Bug = "WallClock" /\ obs[s] # NoObs)
        /\ LET due == obs[s] # NoObs /\ wait[s] >= Patience
               exp == IF due THEN obs[s] ELSE NoObs
           IN net' = [net EXCEPT ![s] = Msg("claim", exp[1], exp[2], steal)]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, saveOk,
                   relSeen, late, faults, tp, staleExit, foreignCommit>>

\* A save or a renewal: every owned write carries the whole state and a new
\* revision, and the local lease timer (pend) starts before it is sent.
SendWrite(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "active"
    /\ ~relSeen[s]
    /\ rev[s] < MaxRenew
    /\ rev' = [rev EXCEPT ![s] = rev[s] + 1]
    /\ net' = [net EXCEPT ![s] = Msg("write", sess[s], rev[s] + 1, FALSE)]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, phase, frozen, sess, obs, wait, lease, saveOk,
                   relSeen, late, faults, tp, staleExit, foreignCommit>>

\* Save and release in one write.  From then on no value leaves.  teleport:
\* this is the one try of a teleport, which the holder may cancel.
SendRelease(s, teleport) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "active"
    /\ tp' = [tp EXCEPT ![s] = teleport]
    /\ rev' = [rev EXCEPT ![s] = rev[s] + 1]
    /\ net' = [net EXCEPT ![s] = Msg("write", sess[s], rev[s] + 1, TRUE)]
    /\ phase' = [phase EXCEPT ![s] = "releasing"]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, frozen, sess, obs, wait, lease, saveOk,
                   relSeen, late, faults, staleExit, foreignCommit>>

Leave(s) == SendRelease(s, FALSE) /\ ~relSeen[s]   \* the player leaves
Yield(s) == SendRelease(s, FALSE) /\ relSeen[s]    \* another server asked

\* The game teleports the player: one try to save and release.
Teleport(s) ==
    /\ Teleports /\ ~relSeen[s] /\ rev[s] < MaxRenew
    /\ SendRelease(s, TRUE)

\* The release raised: send the same write again (same revision).
RetryRelease(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ phase[s] = "releasing" /\ ~tp[s]
    /\ net' = [net EXCEPT ![s] = Msg("write", sess[s], rev[s], TRUE)]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, saveOk,
                   relSeen, late, faults, tp, staleExit, foreignCommit>>

\* The one try of a teleport raised and may have landed.  The session sends an
\* ordinary save with a new revision, again until one answers; it is not
\* active meanwhile, so no value leaves.  A save that commits proves the
\* release had not landed, and the revision guard keeps it from landing later.
Resolve(s) ==
    /\ Alive(s) /\ net[s] = Idle /\ tp[s]
    /\ phase[s] \in {"releasing", "resolving"}
    /\ rev[s] < MaxRenew
    /\ rev' = [rev EXCEPT ![s] = rev[s] + 1]
    /\ net' = [net EXCEPT ![s] = Msg("write", sess[s], rev[s] + 1, FALSE)]
    /\ phase' = [phase EXCEPT ![s] = "resolving"]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, frozen, sess, obs, wait, lease, saveOk,
                   relSeen, tp, late, faults, staleExit, foreignCommit>>

EndSession(s) ==
    /\ phase' = [phase EXCEPT ![s] = EndPhase]
    /\ sess' = [sess EXCEPT ![s] = 0]
    /\ rev' = [rev EXCEPT ![s] = 0]
    /\ lease' = [lease EXCEPT ![s] = Valid]
    /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
    /\ relSeen' = [relSeen EXCEPT ![s] = FALSE]
    /\ UNCHANGED <<obs, wait>>

\* The lease starts at the time read BEFORE the call was sent (pend), never
\* at the time the reply arrives.
NewLease(s) == IF Bug = "LeaseFromReply" THEN 0 ELSE Min(pend[s], Valid)

HandleReply(s) ==
    /\ Alive(s) /\ ~IsCall(net[s]) /\ net[s] # Idle
    /\ LET m == net[s] IN
       CASE phase[s] = "loading" /\ m.k = "taken" ->
              /\ phase' = [phase EXCEPT ![s] = "active"]
              /\ sess' = [sess EXCEPT ![s] = m.e]
              /\ rev' = [rev EXCEPT ![s] = 0]
              /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
              /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
              /\ obs' = [obs EXCEPT ![s] = NoObs]
              /\ wait' = [wait EXCEPT ![s] = 0]
              /\ UNCHANGED relSeen
         [] phase[s] = "loading" /\ m.k = "mine" ->
              \* An earlier claim of this server landed after all.  It landed
              \* before THIS call was sent, at a time nobody knows: adopt the
              \* session with no lease, and earn the lease with a confirmed write.
              /\ phase' = [phase EXCEPT ![s] = "active"]
              /\ sess' = [sess EXCEPT ![s] = m.e]
              /\ rev' = [rev EXCEPT ![s] = m.r]
              /\ obs' = [obs EXCEPT ![s] = NoObs]
              /\ wait' = [wait EXCEPT ![s] = 0]
              /\ IF Bug = "AdoptWithLease"
                 THEN /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
                      /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
                 ELSE UNCHANGED <<lease, saveOk>>
              /\ UNCHANGED relSeen
         [] phase[s] = "loading" /\ m.k = "held" ->
              \* The taker's timer starts when the reply ARRIVES, and only
              \* restarts when what it observed changed.
              /\ IF <<m.e, m.r>> = obs[s]
                 THEN UNCHANGED <<obs, wait>>
                 ELSE /\ obs' = [obs EXCEPT ![s] = <<m.e, m.r>>]
                      /\ wait' = [wait EXCEPT ![s] =
                             IF Bug = "TakerTimerFromSend" THEN Min(pend[s], Patience) ELSE 0]
              /\ UNCHANGED <<phase, sess, rev, lease, saveOk, relSeen>>
         [] phase[s] = "active" /\ m.k = "saved" ->
              /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
              /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
              /\ relSeen' = [relSeen EXCEPT ![s] = m.f]
              /\ UNCHANGED <<phase, sess, rev, obs, wait>>
         [] phase[s] = "active" /\ m.k = "error" ->
              \* Failed or unknown: value is frozen until a write is confirmed.
              /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
              /\ UNCHANGED <<phase, sess, rev, obs, wait, lease, relSeen>>
         [] phase[s] = "active" /\ m.k = "released" -> EndSession(s)
         [] phase[s] \in {"active", "releasing"} /\ m.k = "notowned" -> EndSession(s)
         [] phase[s] = "releasing" /\ m.k = "saved" -> EndSession(s)
         [] phase[s] = "releasing" /\ tp[s] /\ m.k = "failed" ->
              \* The try of a teleport is known not to have left: cancelled.
              \* Value stays frozen until a write is confirmed, as after any
              \* failed save.
              /\ phase' = [phase EXCEPT ![s] = "active"]
              /\ saveOk' = [saveOk EXCEPT ![s] = FALSE]
              /\ UNCHANGED <<sess, rev, obs, wait, lease, relSeen>>
         [] phase[s] = "releasing" /\ tp[s] /\ m.k = "error" /\ Bug = "TeleportCancelBlind" ->
              \* Broken: cancel on an unknown outcome and serve on, lease kept.
              /\ phase' = [phase EXCEPT ![s] = "active"]
              /\ UNCHANGED <<sess, rev, obs, wait, lease, saveOk, relSeen>>
         [] phase[s] = "resolving" /\ m.k = "saved" ->
              \* A save committed after the unknown release: the session holds.
              /\ phase' = [phase EXCEPT ![s] = "active"]
              /\ lease' = [lease EXCEPT ![s] = NewLease(s)]
              /\ saveOk' = [saveOk EXCEPT ![s] = TRUE]
              /\ relSeen' = [relSeen EXCEPT ![s] = m.f]
              /\ UNCHANGED <<sess, rev, obs, wait>>
         [] phase[s] = "resolving" /\ m.k = "notowned" -> EndSession(s)
         [] OTHER -> UNCHANGED <<phase, sess, rev, obs, wait, lease, saveOk, relSeen>>
    /\ tp' = [tp EXCEPT ![s] = tp[s] /\ phase'[s] \in {"releasing", "resolving"}]
    /\ net' = [net EXCEPT ![s] = Idle]
    /\ pend' = [pend EXCEPT ![s] = 0]
    /\ UNCHANGED <<rec, frozen, late, faults, staleExit, foreignCommit>>

\* The local check made at the moment a value would leave the profile.
LeaseValid(s) ==
    /\ phase[s] = "active" \/ (Bug = "ExitWhileReleasing" /\ phase[s] = "releasing")
    /\ lease[s] < Valid
    /\ saveOk[s]
    /\ Bug = "ReleaseInRenewalExitsClosed" => net[s] = Idle

Holds(s) == rec.owner = s /\ rec.epoch = sess[s]

\* A value leaves the profile through s (gift, trade, drop, purchase grant).
ValueExit(s) ==
    /\ Alive(s) /\ LeaseValid(s)
    /\ staleExit' = (staleExit \/ ~Holds(s))
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend,
                   saveOk, relSeen, tp, net, late, faults, foreignCommit>>

----------------------------------------------------------------------------
(* The DataStore.                                                          *)

\* The call of s runs: atomically on the record.  lost = the write happened
\* and the caller still gets an error.
DsRun(s, lost) ==
    /\ IsCall(net[s])
    /\ LET t == Transform(s, net[s]) IN
        /\ rec' = t.rec
        /\ foreignCommit' = (foreignCommit \/ t.foreign)
        /\ net' = [net EXCEPT ![s] =
              IF phase[s] = "dead" THEN Idle
              ELSE IF lost THEN Msg("error", 0, 0, FALSE) ELSE t.reply]
    /\ UNCHANGED <<phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, late, tp, staleExit>>

DsApply(s) == DsRun(s, FALSE) /\ UNCHANGED faults

DsLoseReply(s) == CanFault /\ phase[s] # "dead" /\ DsRun(s, TRUE) /\ CountFault

\* The call fails and writes nothing.  A DataStore outage is a run of these.
DsFail(s) ==
    /\ CanFault /\ IsCall(net[s])
    /\ \E known \in BOOLEAN :
        \* known: the error says the request never left (a full queue, a
        \* refused value).  Only the try of a teleport reads the difference.
        /\ known => (Teleports /\ phase[s] = "releasing" /\ tp[s])
        /\ net' = [net EXCEPT ![s] =
              IF phase[s] = "dead" THEN Idle
              ELSE Msg(IF known THEN "failed" ELSE "error", 0, 0, FALSE)]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend,
                   saveOk, relSeen, late, tp, staleExit, foreignCommit>>

\* The call raises now and may still land later.
DsTimeout(s) ==
    /\ LateWrites /\ CanFault /\ IsCall(net[s]) /\ late[s] = Idle
    /\ late' = [late EXCEPT ![s] = net[s]]
    /\ net' = [net EXCEPT ![s] = IF phase[s] = "dead" THEN Idle ELSE Msg("error", 0, 0, FALSE)]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend,
                   saveOk, relSeen, tp, staleExit, foreignCommit>>

LateLand(s) ==
    /\ late[s] # Idle
    /\ LET t == Transform(s, late[s]) IN
        /\ rec' = t.rec
        /\ foreignCommit' = (foreignCommit \/ t.foreign)
    /\ late' = [late EXCEPT ![s] = Idle]
    /\ UNCHANGED <<phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, net, faults, tp, staleExit>>

----------------------------------------------------------------------------
(* Server faults.                                                          *)

Freeze(s) ==
    /\ CanFault /\ Alive(s)
    /\ frozen' = [frozen EXCEPT ![s] = TRUE]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, net, late, tp, staleExit, foreignCommit>>

Resume(s) ==
    /\ frozen[s]
    /\ frozen' = [frozen EXCEPT ![s] = FALSE]
    /\ UNCHANGED <<rec, phase, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, net, late, faults, tp, staleExit, foreignCommit>>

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
    /\ tp' = [tp EXCEPT ![s] = FALSE]
    /\ relSeen' = [relSeen EXCEPT ![s] = FALSE]
    /\ net' = [net EXCEPT ![s] = IF IsCall(net[s]) THEN net[s] ELSE Idle]
    /\ CountFault
    /\ UNCHANGED <<rec, late, staleExit, foreignCommit>>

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
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, saveOk, relSeen, net,
                   late, faults, tp, staleExit, foreignCommit>>

----------------------------------------------------------------------------
Next ==
    \/ Tick
    \/ \E s \in Servers :
        \/ StartLoad(s) \/ SendClaim(s) \/ SendWrite(s) \/ Leave(s) \/ Yield(s)
        \/ Teleport(s) \/ Resolve(s)
        \/ RetryRelease(s) \/ HandleReply(s) \/ ValueExit(s)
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
        /\ WF_vars(SendWrite(s))
        /\ WF_vars(Yield(s))
        /\ WF_vars(RetryRelease(s))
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
    /\ rec.releaseRequested \in BOOLEAN
    /\ \A s \in Servers :
        /\ phase[s] \in {"idle", "loading", "active", "releasing", "resolving", "done", "dead"}
        /\ tp[s] \in BOOLEAN
        /\ lease[s] \in 0..Valid /\ wait[s] \in 0..Patience /\ pend[s] \in 0..PendCap
        /\ rev[s] \in 0..(MaxRenew + 1)

\* P1.  Every committed owned write comes from the owner of the epoch.
OwnedWritesByOwner == ~foreignCommit

\* P2, P3.  Whenever the local lease check passes, the server is the holder
\* in the record, in its own epoch.
LeaseImpliesHolder == \A s \in Servers : LeaseValid(s) => Holds(s)

\* P2, P3.  No value ever left through a server that was not the holder.
NoStaleExit == ~staleExit

\* At most one server passes the local lease check.
OneLease == \A s, t \in Servers : (LeaseValid(s) /\ LeaseValid(t)) => s = t

\* P1.  The epoch never decreases.
EpochNeverDecreases == [][rec'.epoch >= rec.epoch]_vars

\* P1.  The stored data never goes back to an earlier session, and within a
\* session the stored revision never goes back.
DataNeverRegresses ==
    [][/\ rec'.data >= rec.data
       /\ (rec'.epoch = rec.epoch /\ rec'.owner = rec.owner) => rec'.renewCount >= rec.renewCount]_vars

\* P4.  A server that started loading ends up holding the record (or dies).
EventuallyLoads ==
    \A s \in Servers : (phase[s] = "loading") ~> (phase[s] \in {"active", "dead"})

\* State constraint of the safety models: with unbounded faults two loading
\* servers can take the record from each other for ever.
EpochBound == rec.epoch <= MaxEpoch
Symm == Permutations(Servers)
=============================================================================
