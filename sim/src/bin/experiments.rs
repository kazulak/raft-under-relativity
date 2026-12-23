//! Runs the experiments and writes `results/*.csv`, `results/*.svg` and `results/README.md`.
//! Every number in the output comes from the simulator. Runs are deterministic: same code, same files.

use raft_spacetime::{lessons::*, physics::*, sim::*};
use std::fmt::Write as _;
use std::fs;

const RUNS: u64 = 1000;

/// Runs `f` for every seed on up to twelve threads, leaving some cores free, keeping the order.
fn over_seeds<T: Send>(f: impl Fn(u64) -> T + Sync) -> Vec<T> {
    let threads = std::thread::available_parallelism().map_or(4, |n| n.get().saturating_sub(4).clamp(1, 12)) as u64;
    std::thread::scope(|s| {
        let hs: Vec<_> = (0..threads)
            .map(|k| {
                let f = &f;
                s.spawn(move || (k * RUNS / threads..(k + 1) * RUNS / threads).map(f).collect::<Vec<_>>())
            })
            .collect();
        hs.into_iter().flat_map(|h| h.join().unwrap()).collect()
    })
}

/// A share with its 95% Wilson interval.
#[derive(Clone, Copy)]
struct Share { p: f64, lo: f64, hi: f64 }

fn share(hits: usize, n: usize) -> Share {
    let (n, z) = (n as f64, 1.96_f64);
    let p = hits as f64 / n;
    let d = 1.0 + z * z / n;
    let mid = (p + z * z / (2.0 * n)) / d;
    let half = z * (p * (1.0 - p) / n + z * z / (4.0 * n * n)).sqrt() / d;
    Share { p, lo: (mid - half).max(0.0), hi: (mid + half).min(1.0) }
}

struct Series { name: &'static str, points: Vec<(f64, Share)> }

fn csv(path: &str, x: &str, series: &[Series]) {
    let mut out = format!("series,{x},share,low95,high95\n");
    for s in series {
        for (v, q) in &s.points {
            writeln!(out, "{},{v:.3},{:.4},{:.4},{:.4}", s.name, q.p, q.lo, q.hi).unwrap();
        }
    }
    fs::write(path, out).unwrap();
}

/// A line chart with 95% bands. Shares go from 0 to 100%.
fn svg(path: &str, title: &str, sub: &str, xlabel: &str, series: &[Series]) {
    const COLORS: [&str; 4] = ["#257de0", "#f47230", "#00b894", "#f2a600"];
    let (w, h, l, r, t, b) = (760.0, 420.0, 56.0, 24.0, 104.0, 52.0);
    let xs: Vec<f64> = series[0].points.iter().map(|p| p.0).collect();
    let (x0, x1) = (xs[0], xs[xs.len() - 1]);
    let px = |x: f64| l + (x - x0) / (x1 - x0) * (w - l - r);
    let py = |y: f64| h - b - y * (h - t - b);
    let mut o = format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {w} {h}\" font-family=\"system-ui,sans-serif\" font-size=\"12\">\
         <rect width=\"{w}\" height=\"{h}\" fill=\"#ffffff\"/>\
         <text x=\"16\" y=\"28\" font-size=\"17\" font-weight=\"600\" fill=\"#191919\">{title}</text>\
         <text x=\"16\" y=\"48\" fill=\"#666666\">{sub}</text>\n"
    );
    for k in 0..=4 {
        let y = k as f64 / 4.0;
        writeln!(o, "<path d=\"M{l} {0:.1}H{1}\" stroke=\"#e4e4e4\"/><text x=\"{2}\" y=\"{3:.1}\" text-anchor=\"end\" fill=\"#666666\">{4}%</text>",
            py(y), w - r, l - 8.0, py(y) + 4.0, k * 25).unwrap();
    }
    for x in xs.iter().step_by((xs.len() / 7).max(1)) {
        writeln!(o, "<text x=\"{:.1}\" y=\"{}\" text-anchor=\"middle\" fill=\"#666666\">{}</text>", px(*x), h - b + 20.0, (x * 100.0).round() / 100.0).unwrap();
    }
    writeln!(o, "<text x=\"{}\" y=\"{}\" text-anchor=\"middle\" fill=\"#666666\">{xlabel}</text>", (l + w - r) / 2.0, h - 12.0).unwrap();
    let mut lx = 16.0;
    for (i, s) in series.iter().enumerate() {
        let c = COLORS[i];
        writeln!(o, "<path d=\"M{lx} 72h18\" stroke=\"{c}\" stroke-width=\"3\"/><text x=\"{}\" y=\"76\" fill=\"#191919\">{}</text>", lx + 24.0, s.name).unwrap();
        lx += 44.0 + 6.3 * s.name.len() as f64;
        let pt = |x: f64, y: f64| format!("{:.1} {:.1}", px(x), py(y));
        let up: Vec<_> = s.points.iter().map(|(x, q)| pt(*x, q.hi)).collect();
        let down: Vec<_> = s.points.iter().rev().map(|(x, q)| pt(*x, q.lo)).collect();
        let mid: Vec<_> = s.points.iter().map(|(x, q)| pt(*x, q.p)).collect();
        writeln!(o, "<path d=\"M{}L{}Z\" fill=\"{c}\" opacity=\".14\"/><path d=\"M{}\" fill=\"none\" stroke=\"{c}\" stroke-width=\"2\" stroke-linejoin=\"round\"/>",
            up.join("L"), down.join("L"), mid.join("L")).unwrap();
        for (x, q) in &s.points {
            writeln!(o, "<circle cx=\"{:.1}\" cy=\"{:.1}\" r=\"4\" fill=\"{c}\" stroke=\"#ffffff\" stroke-width=\"2\"><title>{}: {:.1}% at {x:.3}</title></circle>",
                px(*x), py(q.p), s.name, 100.0 * q.p).unwrap();
        }
    }
    let flat: Vec<_> = series.iter().filter(|s| s.points.iter().all(|p| p.1.p == 0.0)).map(|s| format!("\"{}\"", s.name)).collect();
    if flat.len() > 1 {
        writeln!(o, "<text x=\"{}\" y=\"{}\" fill=\"#191919\">{} are 0% throughout and overlap</text>", l + 8.0, py(0.0) - 12.0, flat.join(" and ")).unwrap();
    }
    o.push_str("</svg>\n");
    fs::write(path, o).unwrap();
}

/// Share of runs with at least one read of the given verdict.
fn runs_with(v: Verdict, make: impl Fn(u64) -> Scenario + Sync) -> Share {
    let hits = over_seeds(|seed| {
        let s = make(seed);
        simulate(&s).count(s.config.physics, v) > 0
    });
    share(hits.iter().filter(|&&h| h).count(), hits.len())
}

fn sweep(name: &'static str, xs: &[f64], f: impl Fn(f64) -> Share) -> Series {
    Series { name, points: xs.iter().map(|&x| (x, f(x))).collect() }
}

fn main() {
    let started = std::time::Instant::now();
    fs::create_dir_all("results").unwrap();
    let mut md = format!(
        "# Experiment results\n\nGenerated by `cargo run --release --no-default-features --bin experiments`. Do not edit by hand.\n\n\
         This is AI-written code and part of an AI-driven study. The numbers describe this simulator with these settings, \
         not a production system. Every point uses {RUNS} seeded runs, and shaded bands are 95% Wilson intervals. \
         T, the shortest election timeout, is 150 ms.\n"
    );

    // 1. What each way of reading costs and risks.
    md.push_str("\n## 1. Reading from a leader that has been cut off\n\n\
        Five servers, absolute time. The leader is cut off at 330 ms and its client keeps reading from it. \
        Only reads at that server between 330 and 800 ms are counted.\n\n\
        | How reads work | Reads | Fresh | Stale | Never answered | Runs with a stale read |\n|---|---:|---:|---:|---:|---:|\n");
    let mut table = String::from("mode,reads,fresh,stale,unanswered,runs_with_stale,runs\n");
    type Make = Box<dyn Fn(u64) -> Scenario + Sync>;
    let modes: [(&str, Make); 5] = [
        ("Local, unchecked", Box::new(|s| partition(ReadMode::Local, s))),
        ("ReadIndex", Box::new(|s| partition(ReadMode::ReadIndex, s))),
        ("Lease, ideal clocks", Box::new(|s| partition(ReadMode::Lease, s))),
        ("Lease, clocks off by 20%", Box::new(|s| drifting(0.2, LeaseRule::Plain, s))),
        ("Lease with drift margin, clocks off by 20%", Box::new(|s| drifting(0.2, LeaseRule::Drift, s))),
    ];
    for (name, make) in &modes {
        let rows = over_seeds(|seed| {
            let mut s = make(seed);
            // Same load for every row.
            s.config.read_every = 12.0;
            s.config.write_every = 20.0;
            let r = simulate(&s);
            let mut c = [0usize; 3];
            for o in r.ops.iter().filter(|o| o.is_read && o.node == 0 && (CUT_AT..800.0).contains(&o.inv.t)) {
                match r.verdict(s.config.physics, o) {
                    Verdict::Fresh => c[0] += 1,
                    Verdict::Unanswered => c[2] += 1,
                    _ => c[1] += 1,
                }
            }
            c
        });
        let sum = |k: usize| rows.iter().map(|c| c[k]).sum::<usize>();
        let (f, st, u) = (sum(0), sum(1), sum(2));
        let bad = rows.iter().filter(|c| c[1] > 0).count();
        writeln!(md, "| {name} | {} | {f} | {st} | {u} | {bad} of {RUNS} |", f + st + u).unwrap();
        writeln!(table, "\"{name}\",{},{f},{st},{u},{bad},{RUNS}", f + st + u).unwrap();
    }
    fs::write("results/reads.csv", table).unwrap();

    // 2. Distance.
    let gaps: Vec<f64> = (0..=14).map(|k| 15.0 * k as f64).collect();
    let led = |lo: f64, hi: f64| move |gap: f64| {
        let v = over_seeds(|seed| {
            let mut s = far_apart(gap, seed);
            s.config.election_timeout = (lo, hi);
            s.nodes.iter_mut().for_each(|n| n.first_timeout = None);
            simulate(&s).ops.iter().any(|o| !o.is_read && o.resp.is_some())
        });
        share(v.iter().filter(|&&x| x).count(), v.len())
    };
    let s = [sweep("Timeout 150-300 ms", &gaps, led(150.0, 300.0)), sweep("Timeout 800-1600 ms", &gaps, led(800.0, 1600.0))];
    csv("results/distance.csv", "gap_light_ms", &s);
    svg("results/distance.svg", "Distance stops elections unless timeouts grow with it",
        "Share of 3-second runs that commit at least one write. Five servers in a line, signals at light speed.",
        "Distance between neighbours (light-ms; 1 light-ms is about 300 km)", &s);
    md.push_str("\n## 2. Distance\n\n![Distance](distance.svg)\n\n\
        The middle server is nearest to a majority: its votes come back after twice the distance between neighbours. \
        When that exceeds the longest timeout (300 ms at 150 light-ms), no server can win. \
        The longer timeouts also fall off, because three seconds leave room for only a few attempts.\n");

    // 3. Clock drift.
    let rhos: Vec<f64> = (0..=10).map(|k| 0.03 * k as f64).collect();
    let s = [
        sweep("Lease T", &rhos, |r| runs_with(Verdict::Stale, |i| drifting(r, LeaseRule::Plain, i))),
        sweep("Lease T(1-rho)/(1+rho)", &rhos, |r| runs_with(Verdict::Stale, |i| drifting(r, LeaseRule::Drift, i))),
    ];
    csv("results/drift.csv", "rho", &s);
    svg("results/drift.svg", "Clock drift makes a plain lease unsafe",
        "Share of runs with a stale read. The leader's clock is slow by rho and the voters' clocks are fast by rho.",
        "Clock rate error rho", &s);
    md.push_str("\n## 3. Clock drift, absolute time\n\n![Drift](drift.svg)\n\n\
        A share of zero at small rho does not mean the plain lease is safe there. A new leader needs time to be elected \
        and commit a write, and in these runs that hides a small excess.\n");

    // 4. Speed, inertial leader.
    let betas: Vec<f64> = (0..=9).map(|k| 0.1 * k as f64).collect();
    let s = [
        sweep("Lease T: observers disagree", &betas, |b| runs_with(Verdict::FrameDependent, |i| flyby(b, LeaseRule::Plain, i))),
        sweep("Lease T: stale for all", &betas, |b| runs_with(Verdict::Stale, |i| flyby(b, LeaseRule::Plain, i))),
        sweep("Lease T/k: either", &betas, |b| {
            let v = over_seeds(|i| {
                let r = simulate(&flyby(b, LeaseRule::DriftAndDoppler, i));
                r.count(Physics::Special, Verdict::Stale) + r.count(Physics::Special, Verdict::FrameDependent) > 0
            });
            share(v.iter().filter(|&&x| x).count(), v.len())
        }),
    ];
    csv("results/speed.csv", "beta", &s);
    svg("results/speed.svg", "A fast leader: old reads that only some observers see",
        "Share of runs with at least one such read. Perfect clocks; the leader flies past at constant speed and loses contact.",
        "Speed of the leader (fraction of light speed)", &s);
    md.push_str("\n## 4. Speed: the leader flies past and does not return\n\n![Speed](speed.svg)\n\n\
        A read counts if it missed a write that had been acknowledged, or a write that another read had already returned. \
        With the classical lease T, no read is stale for all observers, but some are stale for \
        some observers. Dividing the lease by the Doppler factor k removes both, as Proposition 2 of the paper says. \
        The zeros at low speed have the same cause as in section 3; section 6 shows that the classical lease can fail there too.\n\n\
        The leader keeps one velocity throughout and the clocks are ideal.\n");

    // 5. Speed, accelerating leader.
    let s = [
        sweep("Lease T: stale for all", &betas, |b| runs_with(Verdict::Stale, |i| returning(b, LeaseRule::Plain, i))),
        sweep("Lease T/gamma: stale for all", &betas, |b| runs_with(Verdict::Stale, |i| returning(b, LeaseRule::DriftAndDilation, i))),
        sweep("Lease T/k: either", &betas, |b| {
            let v = over_seeds(|i| {
                let r = simulate(&returning(b, LeaseRule::DriftAndDoppler, i));
                r.count(Physics::Special, Verdict::Stale) + r.count(Physics::Special, Verdict::FrameDependent) > 0
            });
            share(v.iter().filter(|&&x| x).count(), v.len())
        }),
    ];
    csv("results/twin.csv", "beta", &s);
    svg("results/twin.svg", "A leader that returns can serve reads that are stale for everyone",
        "Share of runs with a stale read. Perfect clocks; the leader flies out and back (twin paradox).",
        "Speed of the leader (fraction of light speed)", &s);
    md.push_str("\n## 5. Speed: the leader turns back\n\n![Twin](twin.svg)\n\n\
        A leader that turns back collects less time on its own clock than the voters, so the classical lease is too long for everyone. \
        Dividing by the time-dilation factor gamma is enough to remove reads that are stale for all observers (Proposition 3), and dividing by k \
        also satisfies observers who move (Proposition 2).\n");

    // 6. The longest safe lease, measured on a schedule without slack.
    let longest = |beta: f64, path: Path, bad: &[Verdict]| {
        let safe = |x: f64| (0..12).all(|i| {
            let mut s = tight(Physics::Special, 0.0, beta, path, LeaseRule::Plain, i);
            s.config.bug = Some(Bug::LongLease(x));
            let r = simulate(&s);
            bad.iter().all(|&v| r.count(Physics::Special, v) == 0)
        });
        let (mut lo, mut hi) = (0.1, 1.2);
        assert!(safe(lo) && !safe(hi));
        for _ in 0..10 {
            let mid = 0.5 * (lo + hi);
            if safe(mid) { lo = mid } else { hi = mid }
        }
        lo
    };
    let measured = |path, bad: &'static [Verdict]| -> Vec<f64> {
        std::thread::scope(|t| {
            let hs: Vec<_> = betas.iter().map(|&b| t.spawn(move || longest(b, path, bad))).collect();
            hs.into_iter().map(|h| h.join().unwrap()).collect()
        })
    };
    let k = measured(Path::Inertial, &[Verdict::FrameDependent, Verdict::Stale]);
    let g = measured(Path::Returns, &[Verdict::Stale]);
    let exact = |p: f64| Share { p, lo: p, hi: p };
    let line = |name, v: Vec<f64>| Series { name, points: betas.iter().zip(v).map(|(&b, p)| (b, exact(p))).collect() };
    let s = [
        line("No disputed read: measured", k.clone()),
        line("1/k", betas.iter().map(|&b| 1.0 / doppler(b)).collect()),
        line("No read stale for all: measured", g.clone()),
        line("1/gamma", betas.iter().map(|&b| 1.0 / gamma(b)).collect()),
    ];
    let mut out = String::from("beta,measured_no_disputed_read,one_over_k,measured_no_read_stale_for_all,one_over_gamma\n");
    md.push_str("\n## 6. The longest safe lease\n\n![Limit](limit.svg)\n\n\
        Sections 3 to 5 use random schedules, which hide small excesses. Here the schedule leaves almost no slack: another server asks for the voter's vote \
        every 0.5 ms and commits a write as soon as it wins. The table gives the longest lease, as a share of T, without a bad read in 12 runs, \
        found by bisection. The formulas are the limits proved in the paper. The measured values lie slightly above them because reads, writes and vote requests \
        come in steps of 0.5 to 1 ms and heartbeats in steps of 2 ms, against T = 150 ms.\n\n\
        | Leader's speed | No disputed read, leader flies past | 1/k | No read stale for all, leader returns | 1/gamma |\n|---:|---:|---:|---:|---:|\n");
    for (i, &b) in betas.iter().enumerate() {
        let (x, y) = (1.0 / doppler(b), 1.0 / gamma(b));
        writeln!(out, "{b:.1},{:.4},{x:.4},{:.4},{y:.4}", k[i], g[i]).unwrap();
        writeln!(md, "| {b:.1} | {:.3} | {x:.3} | {:.3} | {y:.3} |", k[i], g[i]).unwrap();
    }
    fs::write("results/limit.csv", out).unwrap();
    svg("results/limit.svg", "The proved limits are where the simulator starts to fail",
        "Longest lease without a bad read, as a share of T. Perfect clocks; a schedule that leaves almost no slack.",
        "Speed of the leader (fraction of light speed)", &s);

    fs::write("results/README.md", md).unwrap();
    println!("wrote results/ in {:.1} s", started.elapsed().as_secs_f64());
}
