use raft_spacetime::{lessons::*, physics::*, sim::*};

fn fuzz(seed: u64, special: bool, mode: ReadMode) -> Scenario {
    let mut r = Rng(seed.wrapping_mul(0x5851_F42D_4C95_7F2D) + 1);
    let mut s = newtonian(if r.f64() < 0.5 { 3 } else { 5 }, 2500.0);
    s.seed = seed;
    s.config.read_mode = mode;
    s.config.sticky_votes = mode == ReadMode::Lease || r.f64() < 0.5;
    s.config.pre_vote = r.f64() < 0.5;
    s.config.check_quorum = r.f64() < 0.5;
    s.config.loss = 0.15 * r.f64();
    s.config.read_every = 7.0;
    s.config.write_every = 23.0;
    s.config.lease_rule = LeaseRule::DriftAndDoppler;
    s.config.rho_bound = 0.1;
    let n = s.nodes.len();
    for node in &mut s.nodes {
        node.clock_rate = r.range((0.9, 1.1));
    }
    if special {
        // Exactly the assumptions of Proposition 2: ideal clocks, inertial servers, bounded speed.
        // The servers pass each other in the middle of the run.
        const V: f64 = 0.1;
        s.config.physics = Physics::Special;
        s.config.delay = (0.1, 3.0);
        s.config.rho_bound = 0.0;
        s.config.beta_bound = 2.0 * V / (1.0 + V * V);
        for (i, node) in s.nodes.iter_mut().enumerate() {
            let v = r.range((-V, V));
            node.clock_rate = 1.0;
            node.world = Worldline { x0: 3.0 * i as f64 - 1250.0 * v, legs: vec![(0.0, v)] };
        }
    }
    for _ in 0..14 {
        let (t, i) = (r.range((150.0, 2300.0)), (r.f64() * n as f64) as usize);
        let f = match (r.f64() * 5.0) as u32 {
            0 => Fault::Crash(i),
            1 | 2 => Fault::Isolate(i),
            3 => Fault::CutLink(i, (i + 1) % n),
            _ => Fault::HealAll,
        };
        s.faults.push((t, f));
        s.faults.push((t + r.range((50.0, 500.0)), if matches!(f, Fault::Crash(_)) { Fault::Restart(i) } else { Fault::Rejoin(i) }));
    }
    s
}

struct Tally { violations: usize, bad: usize, reads: usize, writes: usize, leaders: usize }

fn tally(runs: impl Iterator<Item = Scenario>) -> Tally {
    let mut t = Tally { violations: 0, bad: 0, reads: 0, writes: 0, leaders: 0 };
    for s in runs {
        let r = simulate(&s);
        let p = s.config.physics;
        t.violations += r.violations.len();
        t.bad += r.count(p, Verdict::Stale) + r.count(p, Verdict::FrameDependent);
        t.reads += r.ops.iter().filter(|o| o.is_read && o.resp.is_some()).count();
        t.writes += r.committed_writes();
        t.leaders += r.leaders.len();
    }
    t
}

const RUNS: u64 = 1500;

fn check(special: bool, mode: ReadMode) {
    let t = tally((0..RUNS).map(|i| fuzz(i, special, mode)));
    println!("special={special} {mode:?}: {} reads, {} writes, {} leaders", t.reads, t.writes, t.leaders);
    // The runs must be busy enough to mean something.
    assert!(t.reads > 50_000 && t.writes > 30_000 && 2 * t.leaders > 3 * RUNS as usize);
    assert_eq!((t.violations, t.bad), (0, 0));
}

#[test] fn newtonian_read_index_is_safe() { check(false, ReadMode::ReadIndex) }
#[test] fn newtonian_lease_is_safe() { check(false, ReadMode::Lease) }
#[test] fn special_read_index_is_safe() { check(true, ReadMode::ReadIndex) }
#[test] fn special_lease_is_safe() { check(true, ReadMode::Lease) }

#[test]
fn classical_lease_of_an_inertial_leader_is_never_stale_for_all() {
    // Proposition 3 (1), with exactly its assumptions: ideal clocks, constant velocities, lease T.
    let (mut stale, mut frame, mut reads) = (0, 0, 0);
    for i in 0..RUNS {
        let mut s = fuzz(i, true, ReadMode::Lease);
        s.config.lease_rule = LeaseRule::Plain;
        let r = simulate(&s);
        stale += r.count(Physics::Special, Verdict::Stale);
        frame += r.count(Physics::Special, Verdict::FrameDependent);
        reads += r.ops.iter().filter(|o| o.is_read && o.by_lease).count();
    }
    println!("lease T: {reads} lease reads, {frame} frame-dependent, {stale} stale for all");
    assert!(reads > 50_000);
    assert_eq!(stale, 0);
}

#[test]
fn only_the_doppler_factor_satisfies_every_observer() {
    let run = |rule| {
        let (mut frame, mut stale, mut led) = (0, 0, 0);
        for i in 0..300 {
            let s = flyby(0.6, rule, i);
            let r = simulate(&s);
            led += (r.snapshot(0, DEPART_AT).role == Role::Leader) as usize;
            frame += (r.count(Physics::Special, Verdict::FrameDependent) > 0) as usize;
            stale += r.count(Physics::Special, Verdict::Stale);
        }
        println!("flyby {rule:?}: leader in {led}, disputed reads in {frame} of 300 runs, stale {stale}");
        assert!(led > 250);
        (frame > 0, stale)
    };
    assert_eq!(run(LeaseRule::Plain), (true, 0));
    assert_eq!(run(LeaseRule::DriftAndDoppler), (false, 0));
}

// Planted faults: the checks above must notice each of these.

#[test]
fn a_quorum_below_a_majority_is_caught() {
    let t = tally((0..300).map(|i| { let mut s = fuzz(i, false, ReadMode::ReadIndex); s.config.quorum = Some(s.nodes.len() / 2); s }));
    assert!(t.violations > 0);
}
#[test]
fn unchecked_reads_are_caught() {
    assert!(tally((0..300).map(|i| fuzz(i, false, ReadMode::Local))).bad > 0);
}
#[test]
fn a_lease_without_sticky_votes_is_caught() {
    // One follower loses only its link to the leader; the leader is cut off somewhat later.
    // Writes are rare, so that the follower's log stays complete and it can win.
    let run = |sticky| tally((0..300).map(move |i| {
        let mut s = partition(ReadMode::Lease, i);
        s.config.sticky_votes = sticky;
        s.config.read_every = 4.0;
        s.config.write_every = 500.0;
        s.faults = vec![(300.0, Fault::CutLink(0, 1)), (400.0 + (i % 250) as f64, Fault::Isolate(0))];
        s
    })).bad;
    assert_eq!(run(true), 0);
    assert!(run(false) > 0);
}

#[test]
fn every_lesson_shows_what_it_says() {
    for l in lessons() {
        let r = simulate(&l.scenario);
        let c = |v| r.count(l.scenario.config.physics, v);
        let (stale, frame, open) = (c(Verdict::Stale), c(Verdict::FrameDependent), c(Verdict::Unanswered));
        println!("{:28} fresh {:3} frame {frame:3} stale {stale:3} open {open:3} elections {:2} leaders {:?} writes {}",
            l.title, c(Verdict::Fresh), r.elections_started, r.leaders, r.committed_writes());
        assert!(r.violations.is_empty());
        match l.title {
            "Unchecked local reads" | "A lease with bad clocks" | "The twin paradox" => assert!(stale > 0, "{}", l.title),
            "The leader flies away" => assert!(frame > 0 && stale == 0),
            _ => assert_eq!((frame, stale), (0, 0), "{}", l.title),
        }
        match l.title {
            "Split votes" | "Light sets the pace" => assert!(r.elections_started > 3 && r.leaders.is_empty()),
            "The leader crashes" | "A server comes back" => assert!(r.leaders.len() > 1, "{}", l.title),
            "A healthy cluster" => assert_eq!(r.leaders.len(), 1),
            _ => {}
        }
    }
}

#[test]
fn suggested_fixes_work() {
    let r = simulate(&comeback(true, 7));
    assert_eq!(r.leaders.len(), 1);
    let r = simulate(&drifting(0.2, LeaseRule::Drift, 11));
    assert_eq!(r.count(Physics::Newtonian, Verdict::Stale), 0);
    let mut s = far_apart(160.0, 7);
    s.config.election_timeout = (800.0, 1600.0);
    assert_eq!(simulate(&s).leaders.len(), 1);
}

#[test]
fn physics_is_right() {
    // 0.6 c for 100 ms: 80 ms of proper time. Doppler factor 2.
    let w = Worldline { x0: 0.0, legs: vec![(0.0, 0.6)] };
    assert!((w.proper_time(100.0) - 80.0).abs() < 1e-9);
    assert!((doppler(0.6) - 2.0).abs() < 1e-12);
    // Light sent from x = 0 at t = 10 to a receiver at 0.6 t: arrives when t - 10 = 0.6 t.
    assert!((w.light_arrival(Event { t: 10.0, x: 0.0 }) - 25.0).abs() < 1e-6);
    // A boost keeps the interval, and so the causal order.
    let e = boost(Event { t: 5.0, x: 3.0 }, 0.5);
    assert!((e.t * e.t - e.x * e.x - 16.0).abs() < 1e-9);
    let c = Clock { rate: 1.0 };
    assert!((c.after(Physics::Special, &w, 0.0, 80.0) - 100.0).abs() < 1e-6);
}
#[test]
fn observers_disagree_about_the_receding_leader() {
    // The text of the lesson: at rest the read comes first, at 0.5 c a missed write does.
    let l = lessons().into_iter().find(|l| l.title == "The leader flies away").unwrap();
    let r = simulate(&l.scenario);
    let gap = |beta: f64| {
        let reads = r.ops.iter().filter(|o| o.is_read && r.verdict(Physics::Special, o) == Verdict::FrameDependent);
        let last = reads.last().unwrap();
        r.ops.iter().filter(|w| !w.is_read && w.index > last.index).filter_map(|w| w.resp)
            .map(|w| boost(last.inv, beta).t - boost(w, beta).t).fold(f64::MIN, f64::max)
    };
    assert!(gap(0.0) < 0.0 && gap(0.5) > 0.0, "{} {}", gap(0.0), gap(0.5));
}
