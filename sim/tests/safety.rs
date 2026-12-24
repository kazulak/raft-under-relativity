use raft_spacetime::{lessons::*, physics::*, sim::*};

/// Random hostile schedules. Everything here is allowed by the assumptions of the paper: clocks
/// within their bound, servers that turn around at any time below their speed limit, elections at
/// any time that the voters' promises allow, crashes with a quick restart, cuts, loss, slow messages.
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
    s.config.write_every = r.range((11.0, 60.0));
    s.config.lease_rule = LeaseRule::DriftAndDoppler;
    s.config.client_gap = r.range((0.0, 5.0));
    let slow = if r.f64() < 0.3 { 60.0 } else { 12.0 };
    s.config.delay = (0.1, slow);
    let n = s.nodes.len();
    let rho = 0.1;
    s.config.rho_bound = rho;
    for node in &mut s.nodes {
        node.clock_rate = r.range((1.0 - rho, 1.0 + rho));
    }
    if special {
        let v = r.range((0.05, 0.4));
        s.config.physics = Physics::Special;
        s.config.delay = (0.1, 0.4 * slow);
        s.config.beta_bound = 2.0 * v / (1.0 + v * v);
        for (i, node) in s.nodes.iter_mut().enumerate() {
            // Out and back, so that the servers stay in reach of each other.
            let (mut t, mut legs) = (0.0, vec![]);
            while t < 2500.0 {
                let (d, u) = (r.range((20.0, 120.0)), r.range((-v, v)));
                legs.extend([(t, u), (t + d, -u)]);
                t += 2.0 * d;
            }
            node.world = Worldline::along_x(3.0 * i as f64, &legs);
        }
    }
    let pick = |r: &mut Rng| (r.f64() * n as f64) as usize;
    for _ in 0..14 {
        let (t, i) = (r.range((150.0, 2300.0)), pick(&mut r));
        let f = match (r.f64() * 5.0) as u32 {
            0 => Fault::Crash(i),
            1 | 2 => Fault::Isolate(i),
            3 => Fault::CutLink(i, (i + 1) % n),
            _ => Fault::HealAll,
        };
        s.faults.push((t, f));
        s.faults.push((t + r.range((50.0, 500.0)), if matches!(f, Fault::Crash(_)) { Fault::Restart(i) } else { Fault::Rejoin(i) }));
    }
    for _ in 0..25 {
        // Several candidates at almost the same moment, and a server that restarts at once.
        let (t, i) = (r.range((150.0, 2300.0)), pick(&mut r));
        for _ in 0..2 {
            s.faults.push((t + r.range((0.0, 6.0)), Fault::TimeOut(pick(&mut r))));
        }
        let c = t + r.range((0.0, 12.0));
        s.faults.push((c, Fault::Crash(i)));
        s.faults.push((c + r.range((0.0, 4.0)), Fault::Restart(i)));
    }
    s
}

#[derive(Debug, Default)]
struct Tally { violations: usize, frame: usize, stale: usize, uncertified: usize, reads: usize, leased: usize, writes: usize, leaders: usize }

impl Tally {
    fn faults(&self) -> [usize; 4] { [self.violations, self.stale, self.frame, self.uncertified] }
    fn clean(&self) -> bool { self.faults() == [0; 4] }
}

fn tally(runs: impl Iterator<Item = Scenario>) -> Tally {
    let mut t = Tally::default();
    for s in runs {
        let r = simulate(&s);
        let p = s.config.physics;
        t.violations += r.violations.len();
        t.stale += r.count(p, Verdict::Stale);
        t.frame += r.count(p, Verdict::FrameDependent);
        t.uncertified += r.uncertified(p);
        t.reads += r.ops.iter().filter(|o| o.is_read && o.resp.is_some()).count();
        t.leased += r.ops.iter().filter(|o| o.is_read && o.by_lease).count();
        t.writes += r.committed_writes();
        t.leaders += r.leaders.len();
    }
    t
}

const RUNS: u64 = 1500;

fn check(special: bool, mode: ReadMode) {
    let t = tally((0..RUNS).map(|i| fuzz(i, special, mode)));
    println!("special={special} {mode:?}: {t:?}");
    // The runs must be busy enough to mean something.
    assert!(t.reads > 50_000 && t.writes > 15_000 && 2 * t.leaders > 3 * RUNS as usize);
    assert!(mode != ReadMode::Lease || t.leased > 30_000);
    assert!(t.clean());
}

#[test] fn newtonian_read_index_is_safe() { check(false, ReadMode::ReadIndex) }
#[test] fn newtonian_lease_is_safe() { check(false, ReadMode::Lease) }
#[test] fn special_read_index_is_safe() { check(true, ReadMode::ReadIndex) }
#[test] fn special_lease_is_safe() { check(true, ReadMode::Lease) }

// The timer rules. `tight` leaves almost no slack, so each rule must pass as it is and fail when the
// lease is 3% longer. Random schedules cannot tell the rules apart; this can.

fn tight_runs(rule: LeaseRule, path: Path, beta: f64, rho: f64, bug: Option<Bug>) -> Tally {
    let physics = if beta == 0.0 { Physics::Newtonian } else { Physics::Special };
    let t = tally((0..12).map(|i| {
        let mut s = tight(physics, rho, beta, path, rule, i);
        s.config.bug = bug;
        s
    }));
    // The old leader answered from its lease, and the new one was elected and committed.
    assert!(t.leaders == 24 && t.leased > 500 && t.writes > 500, "{t:?}");
    t
}

const LONGER: Option<Bug> = Some(Bug::LongLease(1.03));

#[test]
fn drift_margin_is_exact() {
    for rho in [0.0, 0.05, 0.2] {
        assert!(tight_runs(LeaseRule::Drift, Path::Inertial, 0.0, rho, None).clean());
        assert!(tight_runs(LeaseRule::Drift, Path::Inertial, 0.0, rho, LONGER).stale > 0, "{rho}");
    }
}

#[test]
fn doppler_factor_is_exact() {
    // Proposition 2 and Proposition 3 (2), with and without clock error.
    for beta in [0.05, 0.1, 0.3, 0.6, 0.9] {
        for rho in [0.0, 0.1] {
            let run = |bug| tight_runs(LeaseRule::DriftAndDoppler, Path::Inertial, beta, rho, bug);
            assert!(run(None).clean(), "{beta} {rho}");
            assert!(run(LONGER).frame > 0, "{beta} {rho}");
        }
        assert!(tight_runs(LeaseRule::DriftAndDoppler, Path::Returns, beta, 0.1, None).clean(), "{beta}");
    }
}

#[test]
fn time_dilation_factor_is_exact_for_causal_staleness() {
    // Proposition 3 (1) and (3). An inertial leader needs no factor at all.
    for beta in [0.3, 0.6, 0.9] {
        for rho in [0.0, 0.1] {
            let t = tight_runs(LeaseRule::Drift, Path::Inertial, beta, rho, None);
            assert!(t.stale == 0 && t.frame > 0, "{beta} {rho}");
            let run = |bug| tight_runs(LeaseRule::DriftAndDilation, Path::Returns, beta, rho, bug).stale;
            assert_eq!(run(None), 0, "{beta} {rho}");
            assert!(run(LONGER) > 0, "{beta} {rho}");
            assert!(tight_runs(LeaseRule::Drift, Path::Returns, beta, rho, None).stale > 0);
        }
    }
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

// Planted bugs: the checks above must notice each of these.

/// `symptom` names what the bug must break, so that it is not caught for a side reason.
fn fuzz_finds(bug: Bug, symptom: fn(&Tally) -> usize) {
    let mut n = 0;
    let found = (0..RUNS).any(|i| {
        let mut s = fuzz(i, false, ReadMode::ReadIndex);
        s.config.bug = Some(bug);
        n += 1;
        symptom(&tally(std::iter::once(s))) > 0
    });
    println!("{bug:?}: found after {n} runs");
    assert!(found, "{bug:?} goes unnoticed");
}

#[test]
fn small_quorum_is_caught() {
    let t = tally((0..300).map(|i| { let mut s = fuzz(i, false, ReadMode::ReadIndex); s.config.bug = Some(Bug::Quorum(s.nodes.len() / 2)); s }));
    assert!(t.violations > 0);
}
#[test] fn unchecked_reads_are_caught() { assert!(tally((0..300).map(|i| fuzz(i, false, ReadMode::Local))).stale > 0) }
#[test] fn forgotten_vote_is_caught() { fuzz_finds(Bug::ForgetVote, |t| t.violations) }
#[test] fn double_vote_is_caught() { fuzz_finds(Bug::DoubleVote, |t| t.violations) }
#[test] fn missing_log_check_is_caught() { fuzz_finds(Bug::NoLogCheck, |t| t.violations) }

#[test]
fn every_log_check_can_fail() {
    // The fifth check ("misplaced") guards the bookkeeping of the simulator; no planted bug reaches it.
    let said = |bug, text: &str| (0..RUNS).any(|i| {
        let mut s = fuzz(i, false, ReadMode::ReadIndex);
        s.config.bug = Some(bug);
        simulate(&s).violations.iter().any(|v| v.contains(text))
    });
    for (bug, text) in [(Bug::DoubleVote, "two leaders in term"), (Bug::NoLogCheck, "lacks a committed entry"),
        (Bug::NoLogCheck, "overwrites a committed entry"), (Bug::NoLogCheck, "two different entries committed")] {
        assert!(said(bug, text), "{bug:?} never leads to \"{text}\"");
    }
}

#[test]
fn read_index_with_an_old_round_is_caught() {
    // Slow messages and few rounds: S3 can win and commit a write while the answer to S1's previous
    // round is still on its way.
    let run = |bug| tally((0..60_000).map(|i| {
        let mut s = newtonian(3, 700.0);
        s.seed = i;
        let c = &mut s.config;
        (c.election_timeout, c.heartbeat, c.delay) = ((3000.0, 6000.0), 1000.0, (0.1, 60.0));
        (c.write_every, c.read_every, c.clients_from, c.bug) = (100.0, 100.0, 300.0, bug);
        c.client_gap = 20.0;
        let t = 500.0 + (i % 16) as f64;
        s.faults = vec![(t - 0.1, Fault::CutLink(0, 2)), (t, Fault::TimeOut(2))];
        s
    }));
    let (good, bad) = (run(None), run(Some(Bug::OldRound)));
    println!("old round: {} stale reads of {}", bad.stale, bad.reads);
    assert!(good.clean() && good.leaders > 20_000, "{good:?}");
    assert!(bad.stale > 0 && bad.violations == 0);
}
#[test] fn reads_before_the_first_commit_are_caught() { fuzz_finds(Bug::Unsettled, |t| t.stale) }

#[test]
fn short_promise_is_caught() {
    assert!(tight_runs(LeaseRule::Drift, Path::Inertial, 0.0, 0.0, Some(Bug::ShortPromise(0.97))).stale > 0);
}
#[test]
fn restart_that_forgets_the_leader_is_caught() {
    let run = |bug| tally((0..12).map(|i| {
        let mut s = tight(Physics::Newtonian, 0.0, 0.0, Path::Inertial, LeaseRule::Drift, i);
        let cut = s.faults[1].0;
        s.faults.extend([(cut + 1.1, Fault::Crash(1)), (cut + 1.2, Fault::Restart(1))]);
        s.config.bug = bug;
        s
    }));
    assert!(run(None).clean());
    assert!(run(Some(Bug::RestartForgetsLeader)).stale > 0);
}
#[test]
fn lease_without_sticky_votes_is_caught() {
    let mut s = tight(Physics::Newtonian, 0.0, 0.0, Path::Inertial, LeaseRule::Drift, 0);
    s.config.sticky_votes = false;
    assert!(tally(std::iter::once(s)).stale > 0);
}

#[test]
fn a_read_that_is_older_than_another_read_is_caught() {
    // The write is committed and one read returns it, but its client has no answer yet.
    let at = |t| Event::new(t, 0.0);
    let op = |is_read, inv, resp: Option<f64>, writes| Op { node: 0, is_read, inv: at(inv), resp: resp.map(at), index: writes, writes, by_lease: false };
    let run = |second| Run { ops: vec![op(false, 0.0, None, 1), op(true, 1.0, Some(2.0), 1), op(true, second, Some(second + 1.0), 0)], ..Run::default() };
    let (bad, good) = (run(3.0), run(1.5));
    assert_eq!((bad.verdict(Physics::Newtonian, &bad.ops[2]), bad.uncertified(Physics::Newtonian)), (Verdict::Stale, 1));
    assert_eq!((good.verdict(Physics::Newtonian, &good.ops[2]), good.uncertified(Physics::Newtonian)), (Verdict::Fresh, 0));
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
    let w = Worldline::along_x(0.0, &[(0.0, 0.6)]);
    assert!((w.proper_time(100.0) - 80.0).abs() < 1e-9);
    assert!((doppler(0.6) - 2.0).abs() < 1e-12);
    // Light sent from x = 0 at t = 10 to a receiver at 0.6 t: arrives when t - 10 = 0.6 t.
    assert!((w.light_arrival(Event::new(10.0, 0.0)) - 25.0).abs() < 1e-6);
    // Light just reaches x = 5 after 5 ms, in both directions, and not before.
    for x in [5.0, -5.0] {
        let (p, q) = (Event::new(1.0, 2.0), |t| Event::new(t, 2.0 + x));
        assert!(Physics::Special.precedes(p, q(6.0)) && !Physics::Special.precedes(p, q(5.99)));
        assert!(Physics::Newtonian.precedes(p, q(1.0)) && !Physics::Newtonian.precedes(p, q(0.99)));
    }
    // A boost keeps the interval, and so the causal order.
    let e = boost(Event::new(5.0, 3.0), 0.5);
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
        r.newer(last).map(|w| boost(last.inv, beta).t - boost(w, beta).t).fold(f64::MIN, f64::max)
    };
    assert!(gap(0.0) < 0.0 && gap(0.5) > 0.0, "{} {}", gap(0.0), gap(0.5));
}

#[test]
fn space_has_two_dimensions() {
    let e = Event { t: 5.0, x: 3.0, y: -2.0 };
    let square = |e: Event| e.t * e.t - e.x * e.x - e.y * e.y;
    for u in [[0.5, 0.0], [0.0, -0.8], [0.4, 0.6], [0.0, 0.0]] {
        let b = boost_along(e, u);
        assert!((square(b) - square(e)).abs() < 1e-9);
        let back = boost_along(b, [-u[0], -u[1]]);
        assert!((back.t - e.t).abs() < 1e-9 && back.distance(e) < 1e-9);
    }
    let (a, b) = (boost(e, 0.5), boost_along(e, [0.5, 0.0]));
    assert!((a.t - b.t).abs() < 1e-12 && a.distance(b) < 1e-12);
    // Light meets a server that flies sideways, and the clock of that server runs slow.
    let w = Worldline { x0: 3.0, y0: 0.0, legs: vec![(0.0, [0.0, 0.6])], round: 0.0 };
    let t = w.light_arrival(Event::new(0.0, 0.0));
    assert!((t - 3.75).abs() < 1e-6, "{t}");
    assert!((w.proper_time(10.0) - 8.0).abs() < 1e-9);
}

/// The playground must show what its captions say.
#[test]
fn every_scene_shows_what_it_says() {
    for n in COMPUTERS { scenes_show_what_they_say(n); }
}

fn scenes_show_what_they_say(count_of: usize) {
    let list = scenes_with(count_of);
    assert!(list.iter().all(|l| l.scenario.nodes.len() == count_of));
    let runs: Vec<Run> = list.iter().map(|l| simulate(&l.scenario)).collect();
    let count = |i: usize, v: Verdict| runs[i].count(Physics::Special, v);
    for (i, r) in runs.iter().enumerate() { assert!(r.violations.is_empty(), "scene {}: {:?}", i + 1, r.violations); }
    // Just Raft: one leader for the whole time.
    assert_eq!(runs[0].leaders.len(), 1);
    // The crash: a second leader, and S1 has caught up at the end.
    assert!(runs[1].leaders.len() == 2 && runs[1].leaders[1].0 > 400.0);
    assert!(runs[1].snapshot(0, 2000.0).commit > runs[1].snapshot(0, 390.0).commit + 3);
    // Flying away: observers disagree, but no read is old for everyone.
    assert!(count(2, Verdict::FrameDependent) > 0 && count(2, Verdict::Stale) == 0);
    // The twin: old for everyone. Then its radio works again and it follows.
    assert!(count(3, Verdict::Stale) > 0);
    assert_eq!(runs[3].snapshot(0, 1500.0).role, Role::Follower);
    // The shorter lease removes both.
    for i in [2, 3] {
        let mut s = list[i].scenario.clone();
        s.config.lease_rule = LeaseRule::DriftAndDoppler;
        s.config.beta_bound = pair_speed(&s.nodes, SAFE_SPEED);
        let r = simulate(&s);
        assert_eq!(r.count(Physics::Special, Verdict::Stale) + r.count(Physics::Special, Verdict::FrameDependent), 0);
    }
    // Satellites: one leader, slow clocks, and they stay on the circle.
    let sat = &list[4].scenario;
    assert_eq!(runs[4].leaders.len(), 1);
    for n in &sat.nodes {
        assert!((n.world.proper_time(1000.0) - 1000.0 / gamma(0.3)).abs() < 1e-6);
        for t in [0.0, 333.0, 1999.0, 19_000.0] {
            let e = n.world.at(t);
            assert!((e.x.hypot(e.y) - RING).abs() < 0.2, "{e:?}");
        }
    }
    // A satellite that leaves its circle was on the same circle before.
    let (old, mut new) = (&sat.nodes[1].world, sat.nodes[1].world.clone());
    new.turn(1500.0, [0.5, 0.0]);
    for t in [0.0, 100.0, 777.0, 1499.0] { assert!(old.at(t).distance(new.at(t)) < 1e-6); }
    assert!((new.at(1600.0).x - new.at(1500.0).x - 50.0).abs() < 1e-6);
    // Scattering: the last leader loses its place in the end, and nobody follows it.
    let mut s = list[5].scenario.clone();
    s.duration = 6000.0;
    let r = simulate(&s);
    let leads = |t: f64| (0..count_of).any(|i| r.snapshot(i, t).role == Role::Leader);
    assert!(leads(290.0) && r.leaders.len() == 1 && (1000..6000).step_by(10).all(|t| !leads(t as f64)));
}
