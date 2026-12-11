--------------------------- MODULE SessionRecord ---------------------------
(***************************************************************************)
(* The record of Session.tla, its two transforms, and the steps of the     *)
(* DataStore: a call runs atomically on the value the key holds, fails,    *)
(* loses its reply, or lands late.  Session.tla extends this module with   *)
(* the servers, their faults and the properties.                           *)
(*                                                                         *)
(* The record holds the owner, an epoch that never decreases, a renewal    *)
(* counter, a release request, and what the last owned write left: the     *)
(* session that made it (data), its revision (lastRev) and whether it      *)
(* released (lastRel).  A takeover leaves those three as they are, which   *)
(* is how a session recognises later that its own release had landed.      *)
(***************************************************************************)
EXTENDS Integers, FiniteSets, TLC

CONSTANTS
    Servers,      \* the game servers (model values)
    NoOwner,      \* the absent lock (model value)
    Lease,        \* lease duration, in local clock units
    Margin,       \* safety margin, in local clock units
    Rates,        \* local clock units a server may count during one Tick
    MaxRenew,     \* bound on the saves of one session (teleport tries included)
    MaxRelease,   \* bound on the tries of the release of one session
    MaxEpoch,     \* the safety models stop exploring past this epoch
    MaxFaults,    \* fault budget, used only when BoundFaults
    BoundFaults,  \* TRUE: at most MaxFaults faults (for liveness)
    Reload,       \* TRUE: a server may load again after its session ended
    LateWrites,   \* TRUE: a call may raise and still land later
    Teleports,    \* TRUE: teleports, releases that overtake them, players who leave a load
    Quiet,        \* servers whose loads never write a release request (the sweep)
    ExitBeforeSnapshot, \* TRUE: value may leave a releasing session until its first release is sent
    Bug           \* "none", or the name of a deliberately broken variant

ASSUME /\ Lease \in Nat /\ Margin \in Nat /\ Lease > Margin
       /\ Rates \subseteq (Nat \ {0}) /\ Rates # {}
       /\ MaxRenew \in Nat /\ MaxEpoch \in Nat /\ MaxFaults \in Nat
       /\ MaxRelease \in Nat \ {0}
       /\ BoundFaults \in BOOLEAN /\ Reload \in BOOLEAN /\ LateWrites \in BOOLEAN
       /\ Teleports \in BOOLEAN /\ ExitBeforeSnapshot \in BOOLEAN
       /\ Quiet \subseteq Servers
       /\ Bug \in {"none", "WallClock", "AbsentLockIsOurs", "NoEpochCheck",
                   "LeaseFromReply", "TakerTimerFromSend", "FrozenClockStops",
                   "NoRevisionGuard", "ExitWhileReleasing", "AdoptWithLease",
                   "ReleaseInRenewal", "ReleaseInRenewalExitsClosed",
                   "TeleportCancelBlind", "NoLandedCheck", "LandedWithoutRevisions",
                   "TeleportBlindToRelease", "OvertakenReopens", "ReloadForGone",
                   "QuietLoadAsks", "LateClaimTakes"}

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
    tp,        \* per holder: none, try (a teleport is not settled), over (a release overtook its write)
    snap,      \* per holder: revision of the first write that carried its final data (0 = none yet)
    here,      \* per server: the player it loads for has not left it
    owed,      \* per server: no, owed (a failed teleport is to be loaded again), auto (that load runs)
    net,       \* per server: its call in flight, or the reply not yet handled
    late,      \* per server: a call that raised and may still land
    faults,    \* number of faults so far (moves only when BoundFaults)
    staleExit,     \* history: value left through a server that was not the holder
    foreignCommit, \* history: owned data was committed by a non-owner
    falseSaved,    \* history: a session was told its release was saved, and it was not
    falseLost,     \* history: a session was told the record was lost, and its release was saved
    badSend,       \* history: a teleport sent a player whose record a release had been asked for
    quietAsked     \* history: a quiet load wrote a release request

hist == <<staleExit, foreignCommit, falseSaved, falseLost, badSend, quietAsked>>
player == <<here, owed>>
vars == <<rec, phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
          relSeen, tp, snap, here, owed, net, late, faults, hist>>

----------------------------------------------------------------------------
Valid   == Lease - Margin   \* a lease is trusted while its age is below this
Patience == Lease + Margin  \* a taker waits this long on an unchanged counter
PendCap == IF Bug = "TakerTimerFromSend" THEN Patience ELSE Valid
MaxRev == MaxRenew + MaxRelease

Min(a, b) == IF a < b THEN a ELSE b
NoObs == <<0, 0>>           \* an owned record always has epoch >= 1

\* b: the epoch of the read a claim was decided on; 0 in every other message.
Msg(k, e, r, f) == [k |-> k, e |-> e, r |-> r, f |-> f, b |-> 0]
ClaimMsg(e, r, f, b) == [k |-> "claim", e |-> e, r |-> r, f |-> f, b |-> b]
Idle == Msg("idle", 0, 0, FALSE)
IsCall(m) == m.k \in {"claim", "write"}

InitRec == [owner |-> NoOwner, epoch |-> 0, renewCount |-> 0, releaseRequested |-> FALSE,
            data |-> 0, lastRev |-> 0, lastRel |-> FALSE]

----------------------------------------------------------------------------
(* Write 1, a load.                                                        *)

\* The last owned write stays as it was: data, lastRev and lastRel.
Taken(s) == [rec EXCEPT !.owner = s, !.epoch = rec.epoch + 1,
                        !.renewCount = 0, !.releaseRequested = FALSE]

Out(r, reply, foreign, asked) == [rec |-> r, reply |-> reply, foreign |-> foreign, asked |-> asked]

\* m.e, m.r: the <<epoch, renewCount>> the taker saw unchanged for Patience,
\* or NoObs.  m.f: steal on a date (only in the WallClock variant).  A quiet
\* load finds a holder and writes nothing: it only observes.
\*
\* m.b: the epoch of the read the claim was decided on.  The record is taken
\* only in that epoch: a claim that raised and lands after the record moved
\* on (taken by the same load's retry and released, or by another server)
\* answers "moved" and takes nothing.  The LateClaimTakes variant drops the
\* check, and its late claim locks the record for a session already over.
ClaimTransform(s, m) ==
    LET asks == s \notin Quiet \/ Bug = "QuietLoadAsks"
        current == m.b = rec.epoch \/ Bug = "LateClaimTakes"
    IN
    IF rec.owner = NoOwner /\ current
    THEN Out(Taken(s), Msg("taken", rec.epoch + 1, 0, FALSE), FALSE, FALSE)
    ELSE IF rec.owner = NoOwner
    THEN Out(rec, Msg("moved", rec.epoch, 0, FALSE), FALSE, FALSE)
    ELSE IF rec.owner = s
    THEN Out(rec, Msg("mine", rec.epoch, rec.renewCount, FALSE), FALSE, FALSE)
    ELSE IF m.f \/ (current /\ <<m.e, m.r>> # NoObs /\ <<m.e, m.r>> = <<rec.epoch, rec.renewCount>>)
    THEN Out(Taken(s), Msg("taken", rec.epoch + 1, 0, FALSE), FALSE, FALSE)
    ELSE Out(IF asks THEN [rec EXCEPT !.releaseRequested = TRUE] ELSE rec,
             Msg("held", rec.epoch, rec.renewCount, FALSE), FALSE, asks /\ s \in Quiet)

----------------------------------------------------------------------------
(* Write 2, an owned write: a save, a renewal, or a save and release when  *)
(* m.f.  It carries the session epoch m.e and a revision m.r that no other *)
(* write of the session has.                                               *)
(*                                                                         *)
(*   mine, revision above the stored one     the record   saved, released  *)
(*   mine, revision not above                nothing      the same answer  *)
(*   not mine, and the last owned write is a nothing      landed           *)
(*     release of this session                                             *)
(*   not mine                                nothing      notowned         *)
(*                                                                         *)
(* "Mine" is the owner and the epoch together.  A revision not above the   *)
(* stored one is a late copy.  "landed" is how a release that landed and   *)
(* raised is told from a record taken away: the try that follows it has a  *)
(* new revision, so the key no longer answers for it.                      *)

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
        landed ==
            CASE Bug = "NoLandedCheck"          -> FALSE
              [] Bug = "LandedWithoutRevisions" -> rec.data = m.e
              [] OTHER                          -> rec.data = m.e /\ rec.lastRel
    IN IF accept
       THEN Out([owner |-> IF rel THEN NoOwner ELSE s,
                 epoch |-> rec.epoch,
                 renewCount |-> m.r,
                 releaseRequested |-> IF rel THEN FALSE ELSE rec.releaseRequested,
                 data |-> m.e, lastRev |-> m.r, lastRel |-> rel],
                IF rel THEN Msg("released", m.e, m.r, FALSE)
                ELSE Msg("saved", m.e, m.r, rec.releaseRequested),
                ~owned, FALSE)
       ELSE IF owned
       THEN Out(rec, IF m.f THEN Msg("released", m.e, m.r, FALSE)
                     ELSE Msg("saved", m.e, m.r, rec.releaseRequested), FALSE, FALSE)
       ELSE IF landed
       THEN Out(rec, Msg("landed", 0, 0, FALSE), FALSE, FALSE)
       ELSE Out(rec, Msg("notowned", 0, 0, FALSE), FALSE, FALSE)

Transform(s, m) == IF m.k = "claim" THEN ClaimTransform(s, m) ELSE WriteTransform(s, m)
----------------------------------------------------------------------------
(* The DataStore.                                                          *)

\* Fault budget.
CanFault == ~BoundFaults \/ faults < MaxFaults
CountFault == faults' = IF BoundFaults THEN faults + 1 ELSE faults

\* The key holds the final data of the session of s, written by a release.
Final(s, r) ==
    /\ snap[s] > 0 /\ r.data = sess[s] /\ r.lastRel /\ r.lastRev >= snap[s]
    /\ ~(r.owner = s /\ r.epoch = sess[s])

\* The call of s runs: atomically on the record.  lost = the write happened
\* and the caller still gets an error.
DsRun(s, lost) ==
    /\ IsCall(net[s])
    /\ LET t == Transform(s, net[s])
           told == ~lost /\ phase[s] # "dead" /\ net[s].k = "write"
       IN /\ rec' = t.rec
          /\ foreignCommit' = (foreignCommit \/ t.foreign)
          /\ quietAsked' = (quietAsked \/ t.asked)
          /\ falseSaved' = (falseSaved \/
                (told /\ t.reply.k \in {"released", "landed"} /\ ~Final(s, t.rec)))
          /\ falseLost' = (falseLost \/ (told /\ t.reply.k = "notowned" /\ Final(s, t.rec)))
          /\ net' = [net EXCEPT ![s] =
                IF phase[s] = "dead" THEN Idle
                ELSE IF lost THEN Msg("error", 0, 0, FALSE) ELSE t.reply]
    /\ UNCHANGED <<phase, frozen, sess, rev, obs, wait, lease, pend, saveOk,
                   relSeen, tp, snap, player, late, staleExit, badSend>>

DsApply(s) == DsRun(s, FALSE) /\ UNCHANGED faults

DsLoseReply(s) == CanFault /\ phase[s] # "dead" /\ DsRun(s, TRUE) /\ CountFault

\* The call fails and writes nothing.  A DataStore outage is a run of these.
DsFail(s) ==
    /\ CanFault /\ IsCall(net[s])
    /\ \E known \in BOOLEAN :
        \* known: the error says the request never left (a full queue, a
        \* refused value).  Only the try of a teleport reads the difference.
        /\ known => (Teleports /\ phase[s] = "releasing" /\ tp[s] # "none")
        /\ net' = [net EXCEPT ![s] =
              IF phase[s] = "dead" THEN Idle
              ELSE Msg(IF known THEN "failed" ELSE "error", 0, 0, FALSE)]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend,
                   saveOk, relSeen, tp, snap, player, late, hist>>

\* The call raises now and may still land later.
DsTimeout(s) ==
    /\ LateWrites /\ CanFault /\ IsCall(net[s]) /\ late[s] = Idle
    /\ late' = [late EXCEPT ![s] = net[s]]
    /\ net' = [net EXCEPT ![s] = IF phase[s] = "dead" THEN Idle ELSE Msg("error", 0, 0, FALSE)]
    /\ CountFault
    /\ UNCHANGED <<rec, phase, frozen, sess, rev, obs, wait, lease, pend,
                   saveOk, relSeen, tp, snap, player, hist>>

LateLand(s) ==
    /\ late[s] # Idle
    /\ LET t == Transform(s, late[s]) IN
        /\ rec' = t.rec
        /\ foreignCommit' = (foreignCommit \/ t.foreign)
        /\ quietAsked' = (quietAsked \/ t.asked)
    /\ late' = [late EXCEPT ![s] = Idle]
    /\ UNCHANGED <<phase, frozen, sess, rev, obs, wait, lease, pend, saveOk, relSeen,
                   tp, snap, player, net, faults, staleExit, falseSaved, falseLost, badSend>>

=============================================================================
