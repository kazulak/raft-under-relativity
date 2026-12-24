//! The lessons shown by the viewer. Each one is a scenario that changes one assumption.
//! Times are in milliseconds and distances in light-milliseconds (1 light-ms is about 300 km).

use crate::physics::*;
use crate::sim::*;

pub const T_MIN: f64 = 150.0;

pub struct Lesson {
    pub chapter: &'static str,
    pub title: &'static str,
    pub idea: &'static str,
    pub watch: &'static str,
    pub scenario: Scenario,
    /// Time shown when the lesson opens.
    pub start: f64,
}

pub fn base_config() -> Config {
    Config {
        physics: Physics::Newtonian,
        election_timeout: (T_MIN, 300.0),
        heartbeat: 40.0,
        delay: (4.0, 12.0),
        loss: 0.0,
        pre_vote: false,
        sticky_votes: false,
        check_quorum: false,
        read_mode: ReadMode::ReadIndex,
        lease_rule: LeaseRule::Plain,
        rho_bound: 0.0,
        beta_bound: 0.0,
        write_every: 60.0,
        read_every: 45.0,
        clients_from: 150.0,
        client_gap: 0.0,
        bug: None,
    }
}

/// `n` servers at rest, `gap` apart. The first one times out first, so it leads.
pub fn cluster(n: usize, gap: f64) -> Vec<NodeSpec> {
    (0..n)
        .map(|i| NodeSpec {
            name: format!("S{}", i + 1),
            world: Worldline::at_rest(i as f64 * gap),
            clock_rate: 1.0,
            first_timeout: (i == 0).then_some(20.0),
        })
        .collect()
}

pub fn newtonian(n: usize, duration: f64) -> Scenario {
    Scenario { nodes: cluster(n, 10.0), config: base_config(), faults: vec![], seed: 7, duration }
}

pub const CUT_AT: f64 = 330.0;

/// The leader is cut off from the others at `CUT_AT`, but its own client keeps reading from it.
pub fn partition(mode: ReadMode, seed: u64) -> Scenario {
    let mut s = newtonian(5, 1000.0);
    s.seed = seed;
    s.config.read_mode = mode;
    s.config.sticky_votes = true;
    s.config.read_every = 12.0;
    s.faults = vec![(CUT_AT, Fault::Isolate(0)), (800.0, Fault::HealAll)];
    s
}

/// Clocks that are wrong by up to `rho`: the leader's is slow and the voters' are fast.
pub fn drifting(rho: f64, rule: LeaseRule, seed: u64) -> Scenario {
    let mut s = partition(ReadMode::Lease, seed);
    s.config.lease_rule = rule;
    s.config.rho_bound = rho;
    s.config.read_every = 4.0;
    s.config.write_every = 20.0;
    for (i, n) in s.nodes.iter_mut().enumerate() {
        n.clock_rate = if i == 0 { 1.0 - rho } else { 1.0 + rho };
    }
    s
}

/// When the leader of the relativistic lessons starts to move.
pub const DEPART_AT: f64 = 300.0;

/// The leader flies away from four voters at speed `beta`, and loses contact soon after.
pub fn receding(beta: f64, rule: LeaseRule, seed: u64) -> Scenario {
    let mut s = Scenario { nodes: cluster(5, 8.0), config: base_config(), faults: vec![], seed, duration: 1000.0 };
    s.nodes[0].world = Worldline::along_x(0.0, &[(DEPART_AT, -beta)]);
    s.config.physics = Physics::Special;
    s.config.delay = (0.2, 1.0);
    s.config.sticky_votes = true;
    s.config.read_mode = ReadMode::Lease;
    s.config.lease_rule = rule;
    s.config.beta_bound = beta;
    s.config.read_every = 4.0;
    s.config.write_every = 10.0;
    s.faults = vec![(DEPART_AT, Fault::Isolate(0))];
    s
}

/// Like `receding`, but the leader keeps one velocity from beginning to end: it flies past the
/// voters. These runs meet the assumptions of Propositions 2 and 3 exactly.
pub fn flyby(beta: f64, rule: LeaseRule, seed: u64) -> Scenario {
    let mut s = receding(beta, rule, seed);
    s.nodes[0].world = Worldline::along_x(beta * DEPART_AT, &[(0.0, -beta)]);
    for (i, n) in s.nodes.iter_mut().enumerate() {
        n.first_timeout = Some(if i == 0 { 100.0 } else { 450.0 });
    }
    s
}

/// The leader flies away and comes back, so its clock shows less elapsed time than the voters'.
pub fn returning(beta: f64, rule: LeaseRule, seed: u64) -> Scenario {
    let mut s = receding(beta, rule, seed);
    let half = 0.5 * T_MIN * gamma(beta);
    s.nodes[0].world = Worldline::along_x(0.0, &[(DEPART_AT, -beta), (DEPART_AT + half, beta), (DEPART_AT + 2.0 * half, 0.0)]);
    s
}

/// A schedule that leaves no slack, to test whether a lease rule is exactly long enough. S1 leads.
/// S2 hears its last heartbeat, and S3 stands next to S2 and asks for its vote again and again. Once
/// S2 may vote, S3 leads and commits writes with no delay, while S1 keeps answering reads.
/// Clocks are off by `rho`, always in the unlucky direction, and `path` moves S1.
pub fn tight(physics: Physics, rho: f64, beta: f64, path: Path, rule: LeaseRule, seed: u64) -> Scenario {
    let cut = 220.0 + seed as f64 * 1.7;
    let mut s = newtonian(3, cut + 420.0);
    s.seed = seed;
    s.nodes = cluster(3, 0.0);
    s.nodes[0].clock_rate = 1.0 - rho;
    s.nodes[1].clock_rate = 1.0 + rho;
    s.nodes[2].clock_rate = 1.0 + rho;
    s.nodes.iter_mut().skip(1).for_each(|n| n.first_timeout = Some(10_000.0));
    if physics == Physics::Special {
        // Back exactly when S2's timer expires.
        let half = 0.5 * T_MIN / (1.0 + rho);
        s.nodes[0].world = match path {
            // It passes the others just before the last heartbeat and moves away from then on.
            Path::Inertial => Worldline::along_x(beta * (cut - 4.0), &[(0.0, -beta)]),
            Path::Returns => Worldline::along_x(0.0, &[(cut, -beta), (cut + half, beta), (cut + 2.0 * half, 0.0)]),
        };
    }
    let c = &mut s.config;
    c.physics = physics;
    c.delay = (0.0, 0.0);
    c.heartbeat = 2.0;
    c.sticky_votes = true;
    c.read_mode = ReadMode::Lease;
    c.lease_rule = rule;
    c.rho_bound = rho;
    c.beta_bound = beta;
    c.clients_from = cut + 1.0;
    c.read_every = 0.5;
    c.write_every = 1.0;
    s.faults = vec![(cut - 1.0, Fault::CutLink(0, 2)), (cut, Fault::Mute(0))];
    s.faults.extend((0..800).map(|k| (cut + 0.5 * k as f64, Fault::TimeOut(2))));
    s
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Path {
    Inertial,
    Returns,
}

/// Servers `gap` light-ms apart, with everything else unchanged.
pub fn far_apart(gap: f64, seed: u64) -> Scenario {
    let mut s = newtonian(5, 3000.0);
    s.nodes = cluster(5, gap);
    s.seed = seed;
    s.config.physics = Physics::Special;
    s.config.delay = (0.2, 1.0);
    s
}

/// A follower is cut off and later returns.
pub fn comeback(pre_vote: bool, seed: u64) -> Scenario {
    let mut s = newtonian(5, 1800.0);
    s.seed = seed;
    s.config.pre_vote = pre_vote;
    s.config.sticky_votes = pre_vote;
    s.faults = vec![(300.0, Fault::Isolate(3)), (1300.0, Fault::Rejoin(3))];
    s
}

/// Radius of the ring of servers in the playground, in light-ms.
pub const RING: f64 = 12.0;
/// With the short lease, the playground does not throw servers faster than this.
pub const SAFE_SPEED: f64 = 0.5;

/// Where server `i` of `n` stands on the ring. The first one is at the top.
pub fn on_ring(i: usize, n: usize) -> (f64, f64) {
    let a = std::f64::consts::TAU * (i as f64 / n as f64 - 0.25);
    (RING * a.cos(), RING * a.sin())
}

/// `n` servers on a ring in space. Everything obeys special relativity, even when nobody moves.
pub fn ring(n: usize, seed: u64) -> Scenario {
    let mut s = newtonian(n, 2000.0);
    s.seed = seed;
    for (i, node) in s.nodes.iter_mut().enumerate() {
        (node.world.x0, node.world.y0) = on_ring(i, n);
    }
    s.config.physics = Physics::Special;
    s.config.delay = (0.2, 1.0);
    s.config.sticky_votes = true;
    s.config.write_every = 100.0;
    s.config.read_every = 50.0;
    s
}

/// The speed for the factor k when any two of the servers may be leader and voter: the two highest
/// speeds, combined by the relativistic addition of velocities.
pub fn pair_speed(nodes: &[NodeSpec], at_least: f64) -> f64 {
    let mut v: Vec<f64> = nodes.iter().map(|n| n.world.max_speed().max(at_least)).collect();
    v.sort_by(|a, b| b.total_cmp(a));
    let (a, b) = (v[0], v.get(1).copied().unwrap_or(0.0));
    (a + b) / (1.0 + a * b)
}

/// How many computers the playground can have.
pub const COMPUTERS: std::ops::RangeInclusive<usize> = 3..=9;

/// The scenes of the playground, with five computers.
pub fn scenes() -> Vec<Lesson> { scenes_with(5) }

/// The scenes of the playground, with `count` computers.
pub fn scenes_with(count: usize) -> Vec<Lesson> {
    let scene = |title, idea, watch, scenario, start| Lesson { chapter: "Playground", title, idea, watch, scenario, start };

    let mut crash = ring(count, 7);
    crash.faults = vec![(400.0, Fault::Crash(0)), (1000.0, Fault::Restart(0))];

    // The leader leaves and its radio fails, so nobody can tell it that it was replaced.
    // The seed is chosen for each size so that the election falls early enough to show the effect.
    // With most seeds, the new leader comes too late for an old answer in the twin scene.
    let seed = match count { 3 => 6, 4 => 26, 5 => 5, 6 => 3, 7 => 173, 8 => 21, _ => 22 };
    let mut away = ring(count, seed);
    away.config.read_mode = ReadMode::Lease;
    away.config.read_every = 6.0;
    // With four computers, all three that stay behind must agree, so there is less time left.
    away.config.write_every = if count == 4 { 12.0 } else { 25.0 };
    away.config.heartbeat = 20.0;
    away.nodes[0].world.legs = vec![(DEPART_AT, [0.0, -0.8])];
    away.faults = vec![(DEPART_AT, Fault::Isolate(0))];

    let mut twin = away.clone();
    // Home again after this time on its own clock, before the lease of 150 ms ends.
    let trip = if count == 4 { 118.0 } else { 110.0 };
    let half = 0.5 * trip * gamma(0.9);
    let back = DEPART_AT + 2.0 * half;
    twin.nodes[0].world.legs = vec![(DEPART_AT, [0.0, -0.9]), (DEPART_AT + half, [0.0, 0.9]), (back, [0.0; 2])];
    twin.faults.push((back + 60.0, Fault::Rejoin(0)));

    // Each server flies along a polygon with 24 sides, which is close to a circle.
    let mut orbit = ring(count, 7);
    let (sides, v) = (24, 0.3);
    let side = 2.0 * RING * (std::f64::consts::PI / sides as f64).sin();
    for (i, n) in orbit.nodes.iter_mut().enumerate() {
        let a = std::f64::consts::TAU * (i as f64 / count as f64 - 0.25);
        let turn = std::f64::consts::TAU / sides as f64;
        n.world.round = sides as f64 * side / v;
        n.world.legs = (0..sides)
            .map(|k| {
                let d = a + (k as f64 + 0.5) * turn + 0.5 * std::f64::consts::PI;
                (k as f64 * side / v, [v * d.cos(), v * d.sin()])
            })
            .collect();
    }

    let mut scatter = ring(count, 7);
    scatter.config.check_quorum = true;
    for (i, n) in scatter.nodes.iter_mut().enumerate() {
        let (x, y) = on_ring(i, count);
        n.world.legs = vec![(DEPART_AT, [0.7 * x / RING, 0.7 * y / RING])];
    }

    vec![
        scene("Just Raft", "Computers in space. One leads, the others copy its log.",
              "Watch the ring around each computer run down and refill. Then grab a computer and throw it!", ring(count, 7), 0.0),
        scene("The leader crashes", "S1 breaks at 400 ms. The others notice only because its heartbeats stop.",
              "The first ring to run out calls an election. S1 comes back later and catches up.", crash, 330.0),
        scene("The leader flies away", "S1 leaves at 80% of light speed and its radio breaks. It still trusts its lease, so it keeps answering reads.",
              "Yellow answers: some observers call them fresh and others call them old. Choose the shorter lease to get rid of them.", away, 250.0),
        scene("There and back again", "The twin paradox. S1 flies out and back at 90% of light speed, so less time passes on its clock.",
              "It returns with a lease that looks valid, but a new leader has already written. Red answers are old for everyone.", twin, 250.0),
        scene("Satellites", "Everyone circles at 30% of light speed and Raft keeps working.",
              "Messages are aimed at where the receiver will be. Compare the clocks with the time below.", orbit, 0.0),
        scene("Everybody scatters", "Everyone flies apart at 70% of light speed.",
              "Every message needs longer than the one before. S1 notices that it lost its majority and steps down. After that, no candidate gets its votes in time.", scatter, 250.0),
    ]
}

/// The playground stops here. A scene that is watched for long is extended up to this time.
pub const MAX_SCENE: f64 = 20_000.0;

pub fn lessons() -> Vec<Lesson> {
    let mut crash = newtonian(5, 1400.0);
    crash.faults = vec![(400.0, Fault::Crash(0)), (900.0, Fault::Restart(0))];

    let mut split = newtonian(4, 1200.0);
    split.config.election_timeout = (150.0, 156.0);
    split.nodes.iter_mut().for_each(|n| n.first_timeout = None);

    let l = |chapter, title, idea, watch, scenario, start| Lesson { chapter, title, idea, watch, scenario, start };
    vec![
        l("Raft", "A healthy cluster",
          "Servers keep identical logs by following one elected leader. A write is committed once a majority has stored it.",
          "S1 asks for votes, wins, then sends its entries with every heartbeat. An entry turns solid when that server knows it is committed.",
          newtonian(5, 900.0), 260.0),
        l("Raft", "The leader crashes",
          "Followers wait a random time without a heartbeat, then stand for election. Votes go only to servers whose log is at least as up to date as the voter's.",
          "After S1 crashes nothing is committed until a follower times out. S1 later returns as a follower and catches up.",
          crash, 720.0),
        l("Raft", "Split votes",
          "Randomised timeouts keep servers from standing at the same moment. Here the random range is only 6 ms, less than one message delay.",
          "Several candidates appear together and split the votes, again and again. Nobody ever wins. Raise the longest timeout to fix it.",
          split, 420.0),
        l("Raft", "A server comes back",
          "A server that is cut off keeps starting elections and raises its term. When it returns, that term forces a healthy leader to step down.",
          "Look at S4's term, then at S1 when S4 returns. Then turn on PreVote and sticky votes: S4 no longer raises its term.",
          comeback(false, 7), 1390.0),
        l("Reads", "Unchecked local reads",
          "A leader that is cut off does not know it was replaced. If it answers reads from its own state, the answers can be old.",
          "Red crosses are stale reads: a newer write had already completed on the other side.",
          partition(ReadMode::Local, 5), 640.0),
        l("Reads", "ReadIndex: ask a majority",
          "Before answering, the leader confirms with a majority that it still leads. This needs no clocks, but costs a round trip per read.",
          "After the cut, S1 stops answering. Hollow marks are reads that never got an answer. None is stale.",
          partition(ReadMode::ReadIndex, 5), 640.0),
        l("Reads", "Leases: trust a clock",
          "Voters promise to wait T = 150 ms after a heartbeat before voting for anyone else. Until then the leader can answer alone, with no messages.",
          "The green band is the lease. It ends before any other server can win.",
          partition(ReadMode::Lease, 5), 480.0),
        l("Reads", "A lease with bad clocks",
          "S1's clock is 20% slow and the others are 20% fast, so S1 thinks its lease still holds after a new leader is elected.",
          "Stale reads return. Change the lease rule to \"T with drift margin\" and they disappear.",
          drifting(0.2, LeaseRule::Plain, 11), 560.0),
        l("Relativity", "Light sets the pace",
          "No message is faster than light. The servers are 160 light-ms apart (48,000 km), so even the middle one needs 320 ms to collect a majority. The longest election timeout is 300 ms.",
          "Messages follow the 45-degree light lines. Every candidate gives up before its votes arrive. Raise both timeouts (800 and 1600 ms work) and a leader appears.",
          far_apart(160.0, 7), 1100.0),
        l("Relativity", "The leader flies away",
          "S1 leaves at 60% of light speed with a perfect clock. Its lease of 150 ms by its own clock lasts longer than the voters' 150 ms.",
          "Yellow diamonds are reads on which observers disagree. Set the observer's speed to 0.5 c: now the missed write completes before the read.",
          receding(0.6, LeaseRule::Plain, 290), 560.0),
        l("Relativity", "The Doppler factor",
          "The lease is divided by k, which is 2 at 60% of light speed. Now every lease read is in the causal past of every voter's timer expiry.",
          "The lease band is half as long, and every observer agrees that the reads are fresh. The rule also holds if the leader turns back.",
          receding(0.6, LeaseRule::DriftAndDoppler, 290), 560.0),
        l("Relativity", "The twin paradox",
          "S1 flies out and back at 90% of light speed. Its perfect clock shows less elapsed time than the voters', so the usual lease is too long.",
          "The red crosses are stale for every observer: news of the missed write could have reached S1 already. Try the lease rules: dividing by gamma removes them, and dividing by k also satisfies observers who move.",
          returning(0.9, LeaseRule::Plain, 5), 640.0),
    ]
}
