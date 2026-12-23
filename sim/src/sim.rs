//! Raft as a deterministic discrete-event simulation.
//!
//! A run is a pure function of its `Scenario`, so the viewer can scrub through time and replay a
//! changed scenario without the past changing.

use crate::physics::*;
use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet, BinaryHeap};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ReadMode {
    /// The leader answers from its own state, with no check at all. Unsafe.
    Local,
    /// The leader confirms its leadership with one heartbeat round. No clocks.
    ReadIndex,
    /// The leader answers alone while its lease lasts, else falls back to ReadIndex.
    Lease,
}

/// How long a lease may last, as a fraction of the minimum election timeout T.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LeaseRule {
    /// T
    Plain,
    /// T (1 - rho) / (1 + rho)
    Drift,
    /// T (1 - rho) / ((1 + rho) k): enough for every observer
    DriftAndDoppler,
    /// T (1 - rho) / ((1 + rho) gamma): enough for everything that a signal can reveal
    DriftAndDilation,
}

/// Bugs that the tests plant, to show that the checks notice them.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Bug {
    /// Votes and acknowledgements needed, instead of a majority
    Quorum(usize),
    /// The lease is longer than the rule says, by this factor
    LongLease(f64),
    /// A voter withholds its vote for this fraction of T only
    ShortPromise(f64),
    /// A restarted voter forgets that it may have heard from a leader
    RestartForgetsLeader,
    /// A vote is not saved before a crash
    ForgetVote,
    /// A server votes twice in one term
    DoubleVote,
    /// A server votes for candidates whose log is behind its own
    NoLogCheck,
    /// ReadIndex accepts the round before the read
    OldRound,
    /// A new leader reads before it has committed an entry of its own term
    Unsettled,
}

#[derive(Clone, Debug)]
pub struct Config {
    pub physics: Physics,
    pub election_timeout: (f64, f64),
    pub heartbeat: f64,
    /// Newtonian: the whole delay. Special: added on top of the light travel time.
    pub delay: (f64, f64),
    pub loss: f64,
    pub pre_vote: bool,
    /// Ignore vote requests within T of hearing from a leader (Raft thesis, section 4.2.3).
    pub sticky_votes: bool,
    pub check_quorum: bool,
    pub read_mode: ReadMode,
    pub lease_rule: LeaseRule,
    /// Bounds that the lease rule assumes. The simulator does not enforce them.
    pub rho_bound: f64,
    /// Speed used for k: the leader's and the voters' speeds in one inertial frame, combined by the
    /// relativistic addition of velocities. Speed used for gamma: the leader's alone.
    pub beta_bound: f64,
    pub write_every: f64,
    pub read_every: f64,
    pub clients_from: f64,
    /// Each server's client acts this much later than the client of the server before it.
    pub client_gap: f64,
    pub bug: Option<Bug>,
}

impl Config {
    pub fn lease_length(&self) -> f64 {
        let drift = (1.0 - self.rho_bound) / (1.0 + self.rho_bound);
        let bug = if let Some(Bug::LongLease(x)) = self.bug { x } else { 1.0 };
        self.election_timeout.0
            * bug
            * match self.lease_rule {
                LeaseRule::Plain => 1.0,
                LeaseRule::Drift => drift,
                LeaseRule::DriftAndDoppler => drift / doppler(self.beta_bound),
                LeaseRule::DriftAndDilation => drift / gamma(self.beta_bound),
            }
    }
}

#[derive(Clone, Debug)]
pub struct NodeSpec {
    pub name: String,
    pub world: Worldline,
    pub clock_rate: f64,
    /// First election timeout, to choose who leads first.
    pub first_timeout: Option<f64>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Fault {
    Crash(usize),
    Restart(usize),
    /// Cut one server off from all others, in both directions.
    Isolate(usize),
    /// Everything that this server sends is lost, but it still receives.
    Mute(usize),
    /// Undo every cut of this server.
    Rejoin(usize),
    CutLink(usize, usize),
    HealAll,
    /// The election timer of this server fires now. Ignored within T of hearing from a leader when
    /// votes are sticky, so this only chooses among timings that the protocol allows.
    TimeOut(usize),
}

#[derive(Clone, Debug)]
pub struct Scenario {
    pub nodes: Vec<NodeSpec>,
    pub config: Config,
    pub faults: Vec<(f64, Fault)>,
    pub seed: u64,
    pub duration: f64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Entry {
    pub term: u64,
    /// `None` is the no-op that each leader writes at the start of its term.
    pub write: Option<usize>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Role {
    Follower,
    PreCandidate,
    Candidate,
    Leader,
}

#[derive(Clone, Debug)]
pub enum Kind {
    PreVote { term: u64, last: (u64, usize) },
    PreVoteReply { term: u64, granted: bool },
    Vote { term: u64, last: (u64, usize) },
    VoteReply { term: u64, granted: bool },
    Append { term: u64, prev: usize, prev_term: u64, entries: Vec<Entry>, commit: usize, round: usize },
    AppendReply { term: u64, ok: bool, matched: usize, round: usize },
}

#[derive(Clone, Debug)]
pub struct Message {
    pub from: usize,
    pub to: usize,
    pub sent: Event,
    pub received: Event,
    pub lost: bool,
    pub kind: Kind,
}

#[derive(Clone, Debug)]
pub struct Op {
    pub node: usize,
    pub is_read: bool,
    pub inv: Event,
    pub resp: Option<Event>,
    /// Write: its log index once committed. Read: number of committed entries it saw.
    pub index: usize,
    /// Client writes among those entries (for a write, including itself). `usize::MAX` if the
    /// operation has no place in the committed log. Filled in at the end of the run.
    pub writes: usize,
    /// Read answered from a lease, without messages.
    pub by_lease: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Verdict {
    /// Every observer agrees that the read is up to date.
    Fresh,
    /// Some observers say that a missed write had already completed, or that another read had
    /// already returned it. Others disagree.
    FrameDependent,
    /// As above, for all observers: news of it could have reached the reader first.
    Stale,
    Unanswered,
}

/// Everything the viewer shows about one server from time `t` on.
#[derive(Clone, Debug)]
pub struct Snapshot {
    pub t: f64,
    pub alive: bool,
    pub role: Role,
    pub term: u64,
    pub log: Vec<Entry>,
    pub commit: usize,
    pub votes: usize,
    /// Lab times between which the election timer runs.
    pub timer: (f64, f64),
    /// Lab times between which the lease is held.
    pub lease: Option<(f64, f64)>,
    /// Lab times between which a voter ignores vote requests.
    pub promise: Option<(f64, f64)>,
}

#[derive(Clone, Debug)]
pub struct Note {
    pub t: f64,
    pub node: usize,
    pub text: String,
}

#[derive(Clone, Debug, Default)]
pub struct Run {
    pub messages: Vec<Message>,
    pub ops: Vec<Op>,
    pub snaps: Vec<Vec<Snapshot>>,
    pub notes: Vec<Note>,
    /// Broken Raft invariants. Must stay empty for a correct protocol.
    pub violations: Vec<String>,
    pub elections_started: usize,
    pub leaders: Vec<(f64, usize, u64)>,
}

impl Run {
    pub fn snapshot(&self, node: usize, t: f64) -> &Snapshot {
        let s = &self.snaps[node];
        &s[s.partition_point(|s| s.t <= t).max(1) - 1]
    }

    /// When each operation completed that shows a newer state than `read` did: writes that it
    /// missed, and other reads that saw such a write.
    pub fn newer<'a>(&'a self, read: &'a Op) -> impl Iterator<Item = Event> + 'a {
        self.ops.iter().filter(|o| o.writes > read.writes).filter_map(|o| o.resp)
    }

    /// Compares a read with every newer operation, using only signals and never a global clock.
    pub fn verdict(&self, physics: Physics, read: &Op) -> Verdict {
        if read.resp.is_none() {
            return Verdict::Unanswered;
        }
        let mut worst = Verdict::Fresh;
        for done in self.newer(read) {
            // `inv` first: events that coincide count as concurrent, not as stale.
            if physics.precedes(read.inv, done) {
                continue;
            }
            if physics.precedes(done, read.inv) {
                return Verdict::Stale;
            }
            worst = Verdict::FrameDependent;
        }
        worst
    }

    /// Pairs that break condition (2) of the paper: `x` comes before `y` in the order of the proof
    /// of Theorem 1, but `y` can have completed without a signal from the start of `x`. If there are
    /// none, that one order linearizes the whole history for every observer (R3).
    /// Unlike `verdict`, this covers all pairs of operations.
    pub fn uncertified(&self, physics: Physics) -> usize {
        let mut order: Vec<&Op> = self.ops.iter().filter(|o| o.writes != usize::MAX).collect();
        // Log order; a read comes after the last entry it saw; equal reads as their leader served them.
        order.sort_by(|a, b| (a.index, a.is_read).cmp(&(b.index, b.is_read)).then(a.inv.t.total_cmp(&b.inv.t)));
        let mut bad = 0;
        for (j, y) in order.iter().enumerate() {
            let Some(done) = y.resp else { continue };
            bad += order[..j].iter().filter(|x| !physics.precedes(x.inv, done)).count();
        }
        bad
    }

    /// Share of the run during which some server acts as leader.
    pub fn led(&self, duration: f64) -> f64 {
        let mut spans: Vec<(f64, f64)> = vec![];
        for s in &self.snaps {
            for (k, a) in s.iter().enumerate().filter(|(_, a)| a.role == Role::Leader) {
                spans.push((a.t, s.get(k + 1).map_or(duration, |b| b.t)));
            }
        }
        spans.sort_by(|a, b| a.0.total_cmp(&b.0));
        let (mut total, mut end) = (0.0, 0.0_f64);
        for (a, b) in spans {
            total += (b - end.max(a)).max(0.0);
            end = end.max(b);
        }
        total / duration
    }

    pub fn count(&self, physics: Physics, v: Verdict) -> usize {
        self.ops.iter().filter(|o| o.is_read && self.verdict(physics, o) == v).count()
    }

    pub fn committed_writes(&self) -> usize {
        self.ops.iter().filter(|o| !o.is_read && o.resp.is_some()).count()
    }
}

struct Node {
    alive: bool,
    role: Role,
    term: u64,
    voted_for: Option<usize>,
    log: Vec<Entry>,
    commit: usize,
    votes: BTreeSet<usize>,
    next: Vec<usize>,
    matched: Vec<usize>,
    acked: Vec<usize>,
    /// Local clock reading when each heartbeat round was sent, and the lab time for display.
    rounds: Vec<(f64, f64)>,
    /// Latest round acknowledged by a quorum.
    good_round: usize,
    /// Local clock reading when a leader was last heard, and the lab time for display.
    heard: Option<(f64, f64)>,
    /// Pending reads: (operation, round that must be acknowledged).
    waiting: Vec<(usize, usize)>,
    timer: (f64, f64),
    election_gen: u64,
    leader_gen: u64,
}

enum What {
    Deliver(usize),
    ElectionTimer(usize, u64),
    Heartbeat(usize, u64),
    Clients { read: bool },
    Client { node: usize, read: bool },
    Fault(Fault),
}

struct Queued(f64, u64, What);
impl PartialEq for Queued {
    fn eq(&self, o: &Self) -> bool {
        self.cmp(o) == Ordering::Equal
    }
}
impl Eq for Queued {}
impl PartialOrd for Queued {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}
impl Ord for Queued {
    fn cmp(&self, o: &Self) -> Ordering {
        o.0.total_cmp(&self.0).then(o.1.cmp(&self.1))
    }
}

struct Sim<'a> {
    s: &'a Scenario,
    t: f64,
    seq: u64,
    queue: BinaryHeap<Queued>,
    rng: Rng,
    nodes: Vec<Node>,
    cut: Vec<Vec<bool>>,
    out: Run,
    /// First entry seen committed at each index, for checking State Machine Safety.
    committed: Vec<Entry>,
    /// Term of the leader that committed each of them.
    committed_in: Vec<u64>,
    leader_of: BTreeMap<u64, usize>,
}

pub fn simulate(s: &Scenario) -> Run {
    let n = s.nodes.len();
    let node = || Node {
        alive: true,
        role: Role::Follower,
        term: 0,
        voted_for: None,
        log: vec![],
        commit: 0,
        votes: BTreeSet::new(),
        next: vec![0; n],
        matched: vec![0; n],
        acked: vec![0; n],
        rounds: vec![],
        good_round: 0,
        heard: None,
        waiting: vec![],
        timer: (0.0, 0.0),
        election_gen: 0,
        leader_gen: 0,
    };
    let mut sim = Sim {
        s,
        t: 0.0,
        seq: 0,
        queue: BinaryHeap::new(),
        rng: Rng(s.seed),
        nodes: (0..n).map(|_| node()).collect(),
        cut: vec![vec![false; n]; n],
        out: Run { snaps: vec![vec![]; n], ..Run::default() },
        committed: vec![],
        committed_in: vec![],
        leader_of: BTreeMap::new(),
    };
    for i in 0..n {
        let first = s.nodes[i].first_timeout;
        sim.reset_election(i, first);
        sim.snap(i);
    }
    for &(t, f) in &s.faults {
        sim.push(t, What::Fault(f));
    }
    if s.config.write_every > 0.0 {
        sim.push(s.config.clients_from, What::Clients { read: false });
    }
    if s.config.read_every > 0.0 {
        sim.push(s.config.clients_from + 0.5 * s.config.read_every, What::Clients { read: true });
    }
    while let Some(Queued(t, _, what)) = sim.queue.pop() {
        if t > s.duration {
            break;
        }
        sim.t = t;
        sim.handle(what);
    }
    sim.finish()
}

impl Sim<'_> {
    /// Gives every operation its place in the committed log.
    fn finish(mut self) -> Run {
        let mut writes = vec![0; self.committed.len() + 1];
        for (k, e) in self.committed.iter().enumerate() {
            writes[k + 1] = writes[k];
            if let Some(op) = e.write {
                writes[k + 1] += 1;
                let o = &mut self.out.ops[op];
                if o.writes != usize::MAX || (o.resp.is_some() && o.index != k + 1) {
                    self.out.violations.push(format!("write {op} is misplaced in the committed log"));
                }
                (o.index, o.writes) = (k + 1, writes[k + 1]);
            }
        }
        for o in self.out.ops.iter_mut().filter(|o| o.is_read && o.resp.is_some()) {
            o.writes = writes[o.index];
        }
        self.out
    }
    fn has(&self, b: Bug) -> bool {
        self.s.config.bug == Some(b)
    }
    fn n(&self) -> usize {
        self.nodes.len()
    }
    fn quorum(&self) -> usize {
        if let Some(Bug::Quorum(q)) = self.s.config.bug { q } else { self.n() / 2 + 1 }
    }
    fn here(&self, i: usize) -> Event {
        self.s.nodes[i].world.at(self.t)
    }
    fn clock(&self, i: usize) -> f64 {
        let spec = &self.s.nodes[i];
        Clock { rate: spec.clock_rate }.read(self.s.config.physics, &spec.world, self.t)
    }
    fn after(&self, i: usize, from: f64, d: f64) -> f64 {
        let spec = &self.s.nodes[i];
        Clock { rate: spec.clock_rate }.after(self.s.config.physics, &spec.world, from, d)
    }
    fn push(&mut self, t: f64, w: What) {
        self.seq += 1;
        self.queue.push(Queued(t, self.seq, w));
    }
    fn note(&mut self, node: usize, text: String) {
        self.out.notes.push(Note { t: self.t, node, text });
    }

    fn snap(&mut self, i: usize) {
        let lease_on = self.s.config.read_mode == ReadMode::Lease;
        let n = &self.nodes[i];
        let lease = (lease_on && n.role == Role::Leader && n.good_round > 0).then(|| {
            let start = n.rounds[n.good_round - 1].1;
            (start, self.after(i, start, self.s.config.lease_length()))
        });
        let promised = self.s.config.sticky_votes && n.alive && n.role == Role::Follower;
        let promise = n.heard.filter(|_| promised).map(|h| (h.1, self.after(i, h.1, self.s.config.election_timeout.0)));
        let snap = Snapshot {
            t: self.t,
            alive: n.alive,
            role: n.role,
            term: n.term,
            log: n.log.clone(),
            commit: n.commit,
            votes: n.votes.len(),
            timer: n.timer,
            lease,
            promise,
        };
        self.out.snaps[i].push(snap);
    }

    fn reset_election(&mut self, i: usize, fixed: Option<f64>) {
        let d = self.rng.range(self.s.config.election_timeout);
        let at = self.after(i, self.t, fixed.unwrap_or(d));
        self.nodes[i].election_gen += 1;
        self.nodes[i].timer = (self.t, at);
        let g = self.nodes[i].election_gen;
        self.push(at, What::ElectionTimer(i, g));
    }

    fn send(&mut self, from: usize, to: usize, kind: Kind) {
        let c = &self.s.config;
        let extra = self.rng.range(c.delay);
        let dropped = self.rng.f64() < c.loss;
        let sent = self.here(from);
        let w = &self.s.nodes[to].world;
        let at = extra
            + match c.physics {
                Physics::Newtonian => self.t,
                Physics::Special => w.light_arrival(sent),
            };
        let lost = dropped || self.cut[from][to];
        self.out.messages.push(Message { from, to, sent, received: w.at(at), lost, kind });
        if !lost {
            self.push(at, What::Deliver(self.out.messages.len() - 1));
        }
    }

    fn broadcast(&mut self, from: usize, kind: Kind) {
        for to in (0..self.n()).filter(|&j| j != from) {
            self.send(from, to, kind.clone());
        }
    }

    fn last(&self, i: usize) -> (u64, usize) {
        let l = &self.nodes[i].log;
        (l.last().map_or(0, |e| e.term), l.len())
    }

    fn step_down(&mut self, i: usize, term: u64) {
        let n = &mut self.nodes[i];
        let was_leader = n.role == Role::Leader;
        if term > n.term {
            n.term = term;
            n.voted_for = None;
        }
        n.role = Role::Follower;
        n.votes.clear();
        n.waiting.clear();
        if was_leader {
            n.leader_gen += 1;
            self.reset_election(i, None);
            self.note(i, format!("steps down (term {term})"));
        }
    }

    fn start_election(&mut self, i: usize) {
        let n = &mut self.nodes[i];
        n.term += 1;
        n.role = Role::Candidate;
        n.voted_for = Some(i);
        n.votes = BTreeSet::from([i]);
        let term = n.term;
        self.out.elections_started += 1;
        self.note(i, format!("starts an election for term {term}"));
        self.reset_election(i, None);
        let last = self.last(i);
        self.broadcast(i, Kind::Vote { term, last });
        self.maybe_lead(i);
    }

    fn maybe_lead(&mut self, i: usize) {
        if self.nodes[i].role != Role::Candidate || self.nodes[i].votes.len() < self.quorum() {
            return;
        }
        let count = self.n();
        let n = &mut self.nodes[i];
        n.role = Role::Leader;
        n.next = vec![n.log.len(); count];
        n.matched = vec![0; count];
        n.acked = vec![0; count];
        n.rounds.clear();
        n.good_round = 0;
        n.leader_gen += 1;
        n.election_gen += 1;
        let (term, g) = (n.term, n.leader_gen);
        n.log.push(Entry { term, write: None });
        if let Some(&other) = self.leader_of.get(&term) {
            self.out.violations.push(format!("two leaders in term {term}: {other} and {i}"));
        }
        self.leader_of.insert(term, i);
        self.out.leaders.push((self.t, i, term));
        // Leader Completeness: a new leader holds every entry committed in an earlier term. It can win
        // a term after a leader of a later term has already committed; those entries don't count.
        let log = &self.nodes[i].log;
        if self.committed.iter().zip(&self.committed_in).enumerate().any(|(k, (e, &by))| by < term && log.get(k) != Some(e)) {
            self.out.violations.push(format!("leader of term {term} lacks a committed entry"));
        }
        self.note(i, format!("becomes leader of term {term}"));
        self.replicate(i);
        let at = self.after(i, self.t, self.s.config.heartbeat);
        self.push(at, What::Heartbeat(i, g));
    }

    /// Starts a heartbeat round that also carries missing entries.
    fn replicate(&mut self, i: usize) {
        let now = self.clock(i);
        self.nodes[i].rounds.push((now, self.t));
        for to in (0..self.n()).filter(|&j| j != i) {
            self.append_to(i, to);
        }
    }

    fn append_to(&mut self, i: usize, to: usize) {
        let n = &self.nodes[i];
        let prev = n.next[to].min(n.log.len());
        let kind = Kind::Append {
            term: n.term,
            prev,
            prev_term: if prev == 0 { 0 } else { n.log[prev - 1].term },
            entries: n.log[prev..].to_vec(),
            commit: n.commit,
            round: n.rounds.len(),
        };
        self.send(i, to, kind);
    }

    fn set_commit(&mut self, i: usize, to: usize) {
        for k in self.nodes[i].commit..to {
            let e = self.nodes[i].log[k];
            match self.committed.get(k) {
                None => {
                    self.committed.push(e);
                    self.committed_in.push(self.nodes[i].term);
                }
                Some(&c) if c != e => {
                    self.out.violations.push(format!("two different entries committed at index {}", k + 1))
                }
                _ => {}
            }
            // The leader that received the write answers its client.
            if let (Role::Leader, Some(op)) = (self.nodes[i].role, e.write) {
                if self.out.ops[op].node == i && self.nodes[i].term == e.term {
                    self.out.ops[op].index = k + 1;
                    self.out.ops[op].resp = Some(self.here(i));
                }
            }
        }
        self.nodes[i].commit = to;
    }

    /// True once the leader has committed an entry of its own term, so its commit index is current.
    fn settled(&self, i: usize) -> bool {
        let n = &self.nodes[i];
        self.has(Bug::Unsettled) || n.commit > 0 && n.log[n.commit - 1].term == n.term
    }

    fn answer(&mut self, op: usize, by_lease: bool) {
        let i = self.out.ops[op].node;
        let here = self.here(i);
        let o = &mut self.out.ops[op];
        o.index = self.nodes[i].commit;
        o.resp = Some(here);
        o.by_lease = by_lease;
    }

    fn after_ack(&mut self, i: usize) {
        // Largest value reached by a quorum, counting the leader itself.
        let kth = |own: usize, v: &[usize], q: usize| {
            let mut a: Vec<usize> = v.iter().enumerate().map(|(j, &x)| if j == i { own } else { x }).collect();
            a.sort_unstable_by(|x, y| y.cmp(x));
            a[q - 1]
        };
        let q = self.quorum();
        let n = &self.nodes[i];
        let (matched, round) = (kth(n.log.len(), &n.matched, q), kth(n.rounds.len(), &n.acked, q));
        // Only entries of the leader's own term are committed by counting (Raft, section 5.4.2). Here
        // every append reaches the end of the log, which holds the leader's own no-op, so the check
        // never blocks. Protocols that send entries in batches need it.
        if matched > n.commit && n.log[matched - 1].term == n.term {
            self.set_commit(i, matched);
        }
        self.nodes[i].good_round = round;
        if self.settled(i) {
            let (ready, rest): (Vec<_>, Vec<_>) = std::mem::take(&mut self.nodes[i].waiting).into_iter().partition(|w| w.1 <= round);
            self.nodes[i].waiting = rest;
            for (op, _) in ready {
                self.answer(op, false);
            }
        }
    }

    fn within_timeout_of_leader(&self, i: usize) -> bool {
        let n = &self.nodes[i];
        let heard = match n.role {
            Role::Leader => (n.good_round > 0).then(|| n.rounds[n.good_round - 1].0),
            _ => n.heard.map(|h| h.0),
        };
        let part = if let Some(Bug::ShortPromise(x)) = self.s.config.bug { x } else { 1.0 };
        heard.is_some_and(|h| self.clock(i) < h + part * self.s.config.election_timeout.0 - 1e-9)
    }

    fn would_vote(&self, i: usize, last: (u64, usize)) -> bool {
        self.has(Bug::NoLogCheck) || last >= self.last(i)
    }

    fn client(&mut self, i: usize, read: bool) {
        let op = self.out.ops.len();
        let inv = self.here(i);
        self.out.ops.push(Op { node: i, is_read: read, inv, resp: None, index: usize::MAX, writes: usize::MAX, by_lease: false });
        if !read {
            let term = self.nodes[i].term;
            self.nodes[i].log.push(Entry { term, write: Some(op) });
            self.replicate(i);
            return;
        }
        let c = &self.s.config;
        let n = &self.nodes[i];
        let leased = c.read_mode == ReadMode::Lease
            && n.good_round > 0
            && self.clock(i) < n.rounds[n.good_round - 1].0 + c.lease_length();
        if c.read_mode == ReadMode::Local || (leased && self.settled(i)) {
            self.answer(op, leased);
        } else {
            self.replicate(i);
            let round = self.nodes[i].rounds.len() - self.has(Bug::OldRound) as usize;
            self.nodes[i].waiting.push((op, round));
        }
    }

    fn handle(&mut self, what: What) {
        match what {
            What::Deliver(m) => {
                let to = self.out.messages[m].to;
                if self.nodes[to].alive {
                    let (from, kind) = (self.out.messages[m].from, self.out.messages[m].kind.clone());
                    self.receive(from, to, kind);
                    self.snap(to);
                }
            }
            What::ElectionTimer(i, g) => {
                let n = &self.nodes[i];
                if n.alive && n.election_gen == g && n.role != Role::Leader {
                    if self.s.config.pre_vote {
                        let term = n.term + 1;
                        self.nodes[i].role = Role::PreCandidate;
                        self.nodes[i].votes = BTreeSet::from([i]);
                        self.note(i, format!("asks whether it could win term {term} (PreVote)"));
                        self.reset_election(i, None);
                        let last = self.last(i);
                        self.broadcast(i, Kind::PreVote { term, last });
                    } else {
                        self.start_election(i);
                    }
                    self.snap(i);
                }
            }
            What::Heartbeat(i, g) => {
                if self.nodes[i].alive && self.nodes[i].leader_gen == g {
                    if self.s.config.check_quorum && !self.in_contact(i) {
                        self.note(i, "has lost contact with a majority (CheckQuorum)".into());
                        let term = self.nodes[i].term;
                        self.step_down(i, term);
                    } else {
                        self.replicate(i);
                        let at = self.after(i, self.t, self.s.config.heartbeat);
                        self.push(at, What::Heartbeat(i, g));
                    }
                    self.snap(i);
                }
            }
            What::Clients { read } => {
                let c = &self.s.config;
                for node in 0..self.n() {
                    if c.client_gap > 0.0 {
                        self.push(self.t + c.client_gap * node as f64, What::Client { node, read });
                    } else {
                        self.handle(What::Client { node, read });
                    }
                }
                let next = self.t + if read { c.read_every } else { c.write_every };
                self.push(next, What::Clients { read });
            }
            What::Client { node, read } => {
                if self.nodes[node].alive && self.nodes[node].role == Role::Leader {
                    self.client(node, read);
                    self.snap(node);
                }
            }
            What::Fault(f) => self.fault(f),
        }
    }

    /// Has a quorum acknowledged a round sent within the last maximum election timeout?
    fn in_contact(&self, i: usize) -> bool {
        let n = &self.nodes[i];
        let since = n.rounds[n.good_round.max(1) - 1].0;
        self.clock(i) - since < self.s.config.election_timeout.1
    }

    fn fault(&mut self, f: Fault) {
        let all = self.n();
        let mut set = |i: usize, v: bool| (0..all).filter(|&j| j != i).for_each(|j| {
            self.cut[i][j] = v;
            self.cut[j][i] = v;
        });
        match f {
            Fault::Isolate(i) => {
                set(i, true);
                self.note(i, "is cut off from the network".into());
            }
            Fault::Mute(i) => {
                self.cut[i] = vec![true; all];
                self.note(i, "can no longer send".into());
            }
            Fault::Rejoin(i) => {
                set(i, false);
                self.note(i, "is connected again".into());
            }
            Fault::CutLink(i, j) => {
                self.cut[i][j] = true;
                self.cut[j][i] = true;
                self.note(i, format!("loses its link to {}", self.s.nodes[j].name));
            }
            Fault::HealAll => {
                self.cut = vec![vec![false; all]; all];
                self.note(0, "and all others: every link works again".into());
            }
            Fault::TimeOut(i) => {
                let sticky = self.s.config.sticky_votes && self.within_timeout_of_leader(i);
                if !sticky {
                    let g = self.nodes[i].election_gen;
                    self.handle(What::ElectionTimer(i, g));
                }
            }
            Fault::Crash(i) if self.nodes[i].alive => {
                let forget = self.has(Bug::ForgetVote);
                let n = &mut self.nodes[i];
                n.alive = false;
                n.role = Role::Follower;
                n.commit = 0;
                if forget {
                    n.voted_for = None;
                }
                n.votes.clear();
                n.waiting.clear();
                n.election_gen += 1;
                n.leader_gen += 1;
                self.note(i, "crashes".into());
                self.snap(i);
            }
            Fault::Restart(i) if !self.nodes[i].alive => {
                self.nodes[i].alive = true;
                // It may have acknowledged a heartbeat just before the crash, so it waits a full T.
                self.nodes[i].heard = (!self.has(Bug::RestartForgetsLeader)).then(|| (self.clock(i), self.t));
                self.reset_election(i, None);
                self.note(i, "restarts with the term, vote and log it had saved".into());
                self.snap(i);
            }
            Fault::Crash(_) | Fault::Restart(_) => {}
        }
    }

    fn receive(&mut self, from: usize, i: usize, kind: Kind) {
        let sticky = self.s.config.sticky_votes && self.within_timeout_of_leader(i);
        match kind {
            Kind::PreVote { term, last } => {
                let granted = !sticky && term > self.nodes[i].term && self.would_vote(i, last);
                let term = if granted { term } else { self.nodes[i].term };
                self.send(i, from, Kind::PreVoteReply { term, granted });
            }
            Kind::PreVoteReply { term, granted } => {
                if !granted && term > self.nodes[i].term {
                    self.step_down(i, term);
                } else if granted && self.nodes[i].role == Role::PreCandidate && term == self.nodes[i].term + 1 {
                    self.nodes[i].votes.insert(from);
                    if self.nodes[i].votes.len() >= self.quorum() {
                        self.start_election(i);
                    }
                }
            }
            Kind::Vote { term, last } => {
                if sticky && term > self.nodes[i].term {
                    return;
                }
                if term > self.nodes[i].term {
                    self.step_down(i, term);
                }
                let n = &self.nodes[i];
                let free = self.has(Bug::DoubleVote) || n.voted_for.is_none_or(|v| v == from);
                let granted = term == n.term && free && self.would_vote(i, last);
                if granted {
                    self.nodes[i].voted_for = Some(from);
                    self.reset_election(i, None);
                }
                let term = self.nodes[i].term;
                self.send(i, from, Kind::VoteReply { term, granted });
            }
            Kind::VoteReply { term, granted } => {
                if term > self.nodes[i].term {
                    self.step_down(i, term);
                } else if granted && term == self.nodes[i].term && self.nodes[i].role == Role::Candidate {
                    self.nodes[i].votes.insert(from);
                    self.maybe_lead(i);
                }
            }
            Kind::Append { term, prev, prev_term, entries, commit, round } => {
                if term < self.nodes[i].term {
                    let term = self.nodes[i].term;
                    // Round 0: this must not count as an acknowledgement. The sender may since have
                    // become the leader of this newer term, with rounds of its own.
                    self.send(i, from, Kind::AppendReply { term, ok: false, matched: 0, round: 0 });
                    return;
                }
                if term > self.nodes[i].term || self.nodes[i].role != Role::Follower {
                    self.step_down(i, term);
                }
                self.nodes[i].heard = Some((self.clock(i), self.t));
                self.reset_election(i, None);
                let Node { log, commit: known, .. } = &mut self.nodes[i];
                let ok = prev == 0 || log.get(prev - 1).is_some_and(|e| e.term == prev_term);
                let mut matched = log.len().min(prev.saturating_sub(1));
                if ok {
                    matched = prev + entries.len();
                    for (k, e) in entries.into_iter().enumerate() {
                        if log.get(prev + k).is_none_or(|o| o.term != e.term) {
                            if prev + k < *known {
                                self.out.violations.push(format!("server {i} overwrites a committed entry"));
                                *known = prev + k;
                            }
                            log.truncate(prev + k);
                            log.push(e);
                        }
                    }
                    let to = commit.min(matched);
                    if to > self.nodes[i].commit {
                        self.set_commit(i, to);
                    }
                }
                self.send(i, from, Kind::AppendReply { term, ok, matched, round });
            }
            Kind::AppendReply { term, ok, matched, round } => {
                if term > self.nodes[i].term {
                    self.step_down(i, term);
                } else if term == self.nodes[i].term && self.nodes[i].role == Role::Leader {
                    let n = &mut self.nodes[i];
                    n.acked[from] = n.acked[from].max(round);
                    if ok {
                        n.matched[from] = n.matched[from].max(matched);
                        n.next[from] = n.matched[from];
                    } else {
                        n.next[from] = matched.min(n.next[from]);
                        self.append_to(i, from);
                    }
                    self.after_ack(i);
                }
            }
        }
    }
}
