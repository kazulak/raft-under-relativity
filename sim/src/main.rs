//! The interactive viewer. Run with `cargo run --release`.
//!
//! `--shot FILE --lesson N --time T --observer B` saves one picture and exits. `--scene N` opens a scene
//! of the playground, `--live` shows a lesson in the live view, `--ride N` rides along with server N,
//! and `--computers N` sets how many computers the playground has.

use eframe::egui::*;
use raft_spacetime::physics::{Clock, Event, Physics, boost, doppler, gamma};
use raft_spacetime::sim::{Fault, Kind, LeaseRule, ReadMode, Role, Run, Scenario, Snapshot, Verdict, simulate};
use raft_spacetime::lessons::{Lesson, lessons, receding, returning, scenes_with, COMPUTERS};

mod live;

const SURFACE: Color32 = Color32::from_rgb(0x19, 0x19, 0x19);
const PANEL: Color32 = Color32::from_rgb(0x21, 0x21, 0x21);
const INK: Color32 = Color32::from_rgb(0xef, 0xef, 0xef);
const DIM: Color32 = Color32::from_rgb(0x9c, 0x9c, 0x9c);
const GRID: Color32 = Color32::from_rgb(0x38, 0x38, 0x38);
const BLUE: Color32 = Color32::from_rgb(0x33, 0x8c, 0xed);
const ORANGE: Color32 = Color32::from_rgb(0xe7, 0x66, 0x24);
const AQUA: Color32 = Color32::from_rgb(0x00, 0xa8, 0x88);
const VIOLET: Color32 = Color32::from_rgb(0x98, 0x87, 0xef);
const RED: Color32 = Color32::from_rgb(0xec, 0x4c, 0x4d);
const AMBER: Color32 = Color32::from_rgb(0xfb, 0xb3, 0x15);

struct Shot { path: String, frames: u32 }

struct Viewer {
    lessons: Vec<Lesson>,
    current: usize,
    s: Scenario,
    run: Run,
    verdicts: Vec<Verdict>,
    now: f64,
    playing: bool,
    /// Playing speed, as a multiple of the usual one. It stays the same when another page opens.
    pace: f64,
    /// How many computers the playground has.
    count: usize,
    window: f64,
    observer: f64,
    show_acks: bool,
    shot: Option<Shot>,
    live: live::Live,
}

fn verdicts(s: &Scenario, run: &Run) -> Vec<Verdict> {
    run.ops.iter().map(|o| if o.is_read { run.verdict(s.config.physics, o) } else { Verdict::Fresh }).collect()
}

impl Viewer {
    fn new(lesson: usize) -> Self {
        let lessons: Vec<Lesson> = scenes_with(5).into_iter().chain(lessons()).collect();
        let s = lessons[lesson].scenario.clone();
        let run = simulate(&s);
        let mut v = Self {
            verdicts: verdicts(&s, &run), now: 0.0, playing: true, pace: 1.0, count: 5, window: 420.0, observer: 0.0,
            show_acks: true, shot: None, live: live::Live::default(), current: lesson, s, run, lessons,
        };
        v.open(lesson);
        v
    }

    fn open(&mut self, i: usize) {
        self.current = i;
        self.s = self.lessons[i].scenario.clone();
        self.now = self.lessons[i].start;
        self.observer = 0.0;
        self.window = if self.s.nodes.last().unwrap().world.x0 > 300.0 { 900.0 } else { 420.0 };
        // The playground plays at once.
        let scene = self.is_scene();
        self.playing = scene;
        self.live = live::Live { on: scene || self.live.on, ..Default::default() };
        self.rerun();
    }

    /// Simulated milliseconds per second of watching. The playground is a little slower than the lessons.
    fn speed(&self) -> f64 { self.pace * if self.is_scene() { 40.0 } else { 60.0 } }

    /// Twice as fast, or half as fast.
    fn change_pace(&mut self, by: f64) { self.pace = (self.pace * by).clamp(1.0 / 16.0, 8.0); }

    fn rerun(&mut self) {
        self.run = simulate(&self.s);
        self.verdicts = verdicts(&self.s, &self.run);
    }

    /// Lab time at which server `i` is, for the chosen observer, simultaneous with "now".
    fn local_now(&self, v: &View, i: usize) -> f64 {
        let w = &self.s.nodes[i].world;
        let f = |t: f64| v.frame(w.at(t)).t;
        let (mut lo, mut hi) = (self.now - 5000.0, self.now + 5000.0);
        for _ in 0..60 {
            let mid = 0.5 * (lo + hi);
            if f(mid) < 0.0 { lo = mid } else { hi = mid }
        }
        hi.clamp(0.0, self.s.duration)
    }
}

/// Maps events to the screen, for one observer. Time runs to the right.
struct View { rect: Rect, now_x: f32, scale: (f64, f64), mid: f64, pivot: Event, beta: f64 }

impl View {
    /// Coordinates for the observer, relative to the pivot event.
    fn frame(&self, e: Event) -> Event {
        boost(Event::new(e.t - self.pivot.t, e.x - self.pivot.x), self.beta)
    }
    fn pos(&self, e: Event) -> Pos2 {
        let f = self.frame(e);
        pos2(
            self.now_x + (f.t * self.scale.0) as f32,
            self.rect.center().y + ((f.x - self.mid) * self.scale.1) as f32,
        )
    }
}

fn mix(c: Color32, a: f32) -> Color32 { c.gamma_multiply(a) }

fn message_color(k: &Kind) -> Color32 {
    match k {
        Kind::Append { .. } => BLUE,
        Kind::AppendReply { .. } => DIM,
        _ => ORANGE,
    }
}

fn describe(k: &Kind) -> String {
    match k {
        Kind::PreVote { term, .. } => format!("PreVote: could I win term {term}?"),
        Kind::PreVoteReply { granted, .. } => format!("PreVote answer: {}", if *granted { "yes" } else { "no" }),
        Kind::Vote { term, .. } => format!("Vote for me in term {term}"),
        Kind::VoteReply { term, granted } => format!("Vote in term {term}: {}", if *granted { "yes" } else { "no" }),
        Kind::Append { term, entries, .. } if entries.is_empty() => format!("Heartbeat, term {term}"),
        Kind::Append { term, entries, .. } => format!("Heartbeat with {} log entries, term {term}", entries.len()),
        Kind::AppendReply { ok: true, matched, .. } => format!("Stored up to entry {matched}"),
        Kind::AppendReply { ok: false, .. } => "Refused: newer term, or missing entries".into(),
    }
}

/// Role name and colour. The name is always written out, so colour is never the only cue.
fn role(s: &Snapshot) -> (&'static str, Color32) {
    match (s.alive, s.role) {
        (false, _) => ("Crashed", RED),
        (_, Role::Leader) => ("Leader", BLUE),
        (_, Role::Candidate) => ("Candidate", ORANGE),
        (_, Role::PreCandidate) => ("PreVote", ORANGE),
        _ => ("Follower", DIM),
    }
}

fn read_mark(p: &Painter, at: Pos2, v: Verdict) {
    match v {
        Verdict::Fresh => { p.circle(at, 4.0, AQUA, Stroke::new(1.5, SURFACE)); }
        Verdict::FrameDependent => {
            let d = 6.5;
            p.add(Shape::convex_polygon(vec![at + vec2(0.0, -d), at + vec2(d, 0.0), at + vec2(0.0, d), at + vec2(-d, 0.0)], AMBER, Stroke::new(1.5, SURFACE)));
        }
        Verdict::Stale => {
            for s in [Stroke::new(6.0, SURFACE), Stroke::new(3.0, RED)] {
                p.line_segment([at + vec2(-5.0, -5.0), at + vec2(5.0, 5.0)], s);
                p.line_segment([at + vec2(-5.0, 5.0), at + vec2(5.0, -5.0)], s);
            }
        }
        Verdict::Unanswered => { p.circle(at, 4.0, SURFACE, Stroke::new(1.5, DIM)); }
    }
}

fn legend(ui: &mut Ui, lease: bool, special: bool) {
    ui.horizontal_wrapped(|ui| {
        ui.spacing_mut().item_spacing.x = 5.0;
        let mut item = |text: &str, draw: &dyn Fn(&Painter, Rect)| {
            let (r, _) = ui.allocate_exact_size(vec2(20.0, 14.0), Sense::hover());
            draw(ui.painter(), r);
            ui.label(RichText::new(text).size(12.0).color(DIM));
            ui.add_space(8.0);
        };
        let line = |c: Color32, w: f32| move |p: &Painter, r: Rect| { p.line_segment([r.left_center(), r.right_center()], Stroke::new(w, c)); };
        item("entries / heartbeat", &line(BLUE, 1.5));
        item("votes", &line(ORANGE, 1.5));
        item("acknowledgement", &line(DIM, 1.0));
        if lease {
            item("lease", &line(mix(AQUA, 0.55), 9.0));
            item("voter waits", &line(mix(VIOLET, 0.45), 9.0));
        }
        item("write done", &|p, r| { p.rect_filled(Rect::from_center_size(r.center(), Vec2::splat(8.0)), 2.0, INK); });
        item("fresh read", &|p, r| read_mark(p, r.center(), Verdict::Fresh));
        item("stale read", &|p, r| read_mark(p, r.center(), Verdict::Stale));
        if special { item("depends on observer", &|p, r| read_mark(p, r.center(), Verdict::FrameDependent)); }
        item("no answer", &|p, r| read_mark(p, r.center(), Verdict::Unanswered));
    });
}

impl Viewer {
    fn view(&self, rect: Rect) -> View {
        let special = self.s.config.physics == Physics::Special;
        let plot = Rect::from_min_max(rect.min + vec2(84.0, 26.0), rect.max - vec2(16.0, 28.0));
        // The pivot sits with the last server, which never moves in the lessons.
        let pivot = self.s.nodes.last().unwrap().world.at(self.now);
        let now_x = plot.left() + plot.width() * 0.8;
        let mut v = View { rect: plot, now_x, scale: (1.0, 1.0), mid: 0.0, pivot, beta: 0.0 };
        // Fit all servers over the visible stretch of time, as seen in the lab.
        let range = |v: &View, from: f64, to: f64| {
            let (mut lo, mut hi) = (f64::MAX, f64::MIN);
            for n in &self.s.nodes {
                for k in 0..=40 {
                    let x = v.frame(n.world.at((from + (to - from) * k as f64 / 40.0).max(0.0))).x;
                    lo = lo.min(x);
                    hi = hi.max(x);
                }
            }
            (lo, hi)
        };
        let mut tx = plot.width() as f64 / self.window;
        for _ in 0..6 {
            let (lo, hi) = range(&v, self.now - (now_x - plot.left()) as f64 / tx, self.now + (plot.right() - now_x) as f64 / tx);
            v.mid = 0.5 * (lo + hi);
            let ty = (plot.height() as f64 - 24.0) / (hi - lo).max(1.0);
            // With relativity, both axes share one scale, so light always runs at 45 degrees.
            v.scale = if special { let k = tx.min(ty); (k, k) } else { (tx, ty) };
            tx = v.scale.0;
        }
        if special && self.observer != 0.0 {
            // Same scale for every observer. Keep what is happening now in view.
            v.beta = self.observer;
            let xs = (0..self.s.nodes.len()).map(|i| v.frame(self.s.nodes[i].world.at(self.local_now(&v, i))).x);
            let (lo, hi) = xs.fold((f64::MAX, f64::MIN), |(l, h), x| (l.min(x), h.max(x)));
            v.mid = 0.5 * (lo + hi);
        }
        v
    }

    fn diagram(&self, ui: &mut Ui, rect: Rect) {
        let p = ui.painter_at(rect);
        p.rect_filled(rect, 8.0, SURFACE);
        let v = self.view(rect);
        let clip = p.with_clip_rect(v.rect.expand2(vec2(4.0, 5.0)));
        let special = self.s.config.physics == Physics::Special;
        let mouse = ui.input(|i| i.pointer.hover_pos()).filter(|m| v.rect.contains(*m));

        // Time grid in the observer's own time.
        let per_px = 1.0 / v.scale.0;
        let step = [10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0].into_iter().find(|s| s / per_px >= 80.0).unwrap_or(2000.0);
        let mut t = ((self.now - (v.now_x - v.rect.left()) as f64 * per_px) / step).ceil() * step;
        while v.now_x as f64 + (t - self.now) * v.scale.0 <= v.rect.right() as f64 {
            let x = v.now_x + ((t - self.now) * v.scale.0) as f32;
            p.line_segment([pos2(x, v.rect.top()), pos2(x, v.rect.bottom())], Stroke::new(1.0, mix(GRID, 0.7)));
            if t >= 0.0 { p.text(pos2(x, v.rect.bottom() + 8.0), Align2::CENTER_TOP, format!("{:.0} ms", t.abs()), FontId::proportional(11.0), DIM); }
            t += step;
        }

        let local: Vec<f64> = (0..self.s.nodes.len()).map(|i| self.local_now(&v, i)).collect();
        let span = (v.rect.width() as f64 / v.scale.0) * gamma(v.beta) * 1.5 + 50.0;
        let path = |i: usize, a: f64, b: f64| -> Vec<Pos2> {
            let w = &self.s.nodes[i].world;
            let mut ts = vec![a];
            ts.extend(w.legs.iter().map(|l| l.0).filter(|t| *t > a && *t < b));
            ts.push(b);
            ts.into_iter().map(|t| v.pos(w.at(t))).collect()
        };

        for i in 0..self.s.nodes.len() {
            let snaps = &self.run.snaps[i];
            let (from, now) = ((local[i] - span).max(0.0), local[i]);
            clip.add(Shape::line(path(i, now, now + span), Stroke::new(1.0, GRID)));
            for (k, s) in snaps.iter().enumerate() {
                let end = snaps.get(k + 1).map_or(f64::MAX, |n| n.t);
                if end < from || s.t > now { continue; }
                let (a, b) = (s.t.max(from), end.min(now));
                // Bands: the leader's lease, and the time during which a voter refuses to vote.
                for (band, c) in [(s.lease, AQUA), (s.promise, VIOLET)] {
                    let Some((x, y)) = band else { continue };
                    let strength = if c == AQUA { 0.55 } else { 0.32 };
                    if y.min(b) > x.max(a) {
                        clip.add(Shape::line(path(i, x.max(a), y.min(b)), Stroke::new(13.0, mix(c, strength))));
                    }
                    // The part still to come, if nothing changes.
                    if end > now && y > now {
                        clip.add(Shape::line(path(i, now, y), Stroke::new(13.0, mix(c, strength * 0.4))));
                    }
                }
                if s.alive {
                    let (_, c) = role(s);
                    let w = if s.role == Role::Leader { 3.0 } else { 1.5 };
                    clip.add(Shape::line(path(i, a, b), Stroke::new(w, c)));
                } else {
                    clip.extend(Shape::dashed_line(&path(i, a, b), Stroke::new(1.0, mix(RED, 0.7)), 3.0, 5.0));
                }
            }
        }

        let mut tip: Option<(f32, String)> = None;
        let mut consider = |d: f32, reach: f32, text: &dyn Fn() -> String| {
            if d < reach && tip.as_ref().is_none_or(|t| d < t.0) { tip = Some((d, text())); }
        };

        for m in &self.run.messages {
            let ack = matches!(m.kind, Kind::AppendReply { .. });
            if (ack && !self.show_acks) || v.frame(m.sent).t > 0.0 { continue; }
            let (a, b) = (v.pos(m.sent), v.pos(m.received));
            if b.x < v.rect.left() || a.x > v.rect.right() { continue; }
            let c = message_color(&m.kind);
            let done = b.x <= v.now_x;
            let part = if done { 1.0 } else { (v.now_x - a.x) / (b.x - a.x) };
            let stop = if m.lost { part.min(0.45) } else { part };
            let tip_at = a.lerp(b, stop);
            clip.line_segment([a, tip_at], Stroke::new(if ack { 0.8 } else { 1.3 }, mix(c, if ack { 0.4 } else { 0.75 })));
            if m.lost && stop >= 0.45 {
                for d in [vec2(3.0, 3.0), vec2(3.0, -3.0)] { clip.line_segment([tip_at - d, tip_at + d], Stroke::new(1.5, mix(c, 0.9))); }
            } else if !done {
                clip.circle(tip_at, 4.0, c, Stroke::new(1.5, SURFACE));
            }
            if let Some(h) = mouse {
                let ab = tip_at - a;
                let near = a + ab * ((h - a).dot(ab) / ab.length_sq().max(1.0)).clamp(0.0, 1.0);
                consider(h.distance(near) + 3.0, 9.0, &|| format!("{} to {}: {}{}", self.s.nodes[m.from].name, self.s.nodes[m.to].name, describe(&m.kind), if m.lost { " (lost)" } else { "" }));
            }
        }

        let mut ops: Vec<_> = self.run.ops.iter().zip(&self.verdicts).collect();
        ops.sort_by_key(|(o, _)| !o.is_read); // writes on top
        for (o, verdict) in ops {
            if v.frame(o.inv).t > 0.0 { continue; }
            let answered = o.resp.filter(|e| v.frame(*e).t <= 0.0);
            let at = v.pos(answered.unwrap_or(o.inv));
            if !v.rect.expand(8.0).contains(at) { continue; }
            let what = match (o.is_read, answered.is_some()) {
                (true, true) => { read_mark(&clip, at, *verdict); true }
                (true, false) => { read_mark(&clip, at, Verdict::Unanswered); true }
                (false, true) => {
                    let r = Rect::from_center_size(at, Vec2::splat(9.0));
                    clip.rect(r, 2.0, INK, Stroke::new(1.5, SURFACE), StrokeKind::Outside);
                    true
                }
                _ => false,
            };
            if let (true, Some(h)) = (what, mouse) {
                consider(h.distance(at), 10.0, &|| match (o.is_read, answered.is_some()) {
                    (true, true) => format!("Read at {}: saw {} log entries. {}{}", self.s.nodes[o.node].name, o.index,
                        match verdict { Verdict::Fresh => "Fresh.", Verdict::Stale => "Stale: something newer had already been written or read.", _ => "Observers disagree whether something newer had already been written or read." },
                        if o.by_lease { " Served from the lease, with no messages." } else { "" }),
                    (true, false) => format!("Read at {}: waiting for a majority", self.s.nodes[o.node].name),
                    _ => format!("Write finished at {}: log entry {}", self.s.nodes[o.node].name, o.index),
                });
            }
        }

        // The light cone of the latest read that observers disagree about.
        if special {
            if let Some((r, w)) = self.disputed(&v) {
                let len = 4000.0;
                let (a, b) = (v.pos(r), v.pos(w));
                for (dt, dx) in [(1.0, 1.0), (1.0, -1.0), (-1.0, 1.0), (-1.0, -1.0)] {
                    let far = v.pos(Event::new(r.t + dt * len, r.x + dx * len));
                    clip.extend(Shape::dashed_line(&[a, far], Stroke::new(1.0, mix(AMBER, 0.65)), 5.0, 4.0));
                }
                for q in [a, b] { clip.circle_stroke(q, 11.0, Stroke::new(1.5, AMBER)); }
            }
        }

        p.line_segment([pos2(v.now_x, v.rect.top() - 6.0), pos2(v.now_x, v.rect.bottom())], Stroke::new(1.5, mix(INK, 0.6)));
        p.text(pos2(v.now_x, v.rect.top() - 8.0), Align2::CENTER_BOTTOM, if v.beta == 0.0 { "now" } else { "now, for this observer" }, FontId::proportional(12.0), INK);
        p.text(rect.left_top() + vec2(12.0, 8.0), Align2::LEFT_TOP, "position", FontId::proportional(11.0), DIM);
        p.text(rect.right_top() + vec2(-14.0, 8.0), Align2::RIGHT_TOP, "time runs right", FontId::proportional(11.0), DIM);

        // Names at the left edge, moved apart where the servers are close together.
        // For a moving observer the paths run diagonally, so the names go beside the "now" line.
        let tilted = v.beta != 0.0;
        let mut names: Vec<(f32, usize)> = (0..self.s.nodes.len())
            .map(|i| {
                let w = &self.s.nodes[i].world;
                if tilted { return (v.pos(w.at(local[i])).y, i); }
                let (mut lo, mut hi) = (local[i] - 4.0 * span, local[i]);
                for _ in 0..50 {
                    let mid = 0.5 * (lo + hi);
                    if v.pos(w.at(mid)).x < v.rect.left() { lo = mid } else { hi = mid }
                }
                (v.pos(w.at(hi)).y, i)
            })
            .collect();
        names.sort_by(|a, b| a.0.total_cmp(&b.0));
        let floor = v.rect.bottom() - 15.0 * (names.len() - 1) as f32;
        let mut last = f32::MIN;
        for (k, (y, i)) in names.iter().enumerate() {
            let y = y.max(last + 15.0).min(floor + 15.0 * k as f32);
            last = y;
            let (x, side) = if tilted { (v.now_x + 12.0, Align2::LEFT_CENTER) } else { (v.rect.left() - 14.0, Align2::RIGHT_CENTER) };
            p.text(pos2(x, y), side, &self.s.nodes[*i].name, FontId::proportional(13.0), INK);
        }

        if let (Some((_, text)), Some(h)) = (tip, mouse) {
            let g = p.layout(text, FontId::proportional(12.5), INK, 260.0);
            let size = g.size() + vec2(16.0, 12.0);
            let mut at = h + vec2(14.0, 14.0);
            if at.x + size.x > rect.right() { at.x = h.x - size.x - 10.0; }
            if at.y + size.y > rect.bottom() { at.y = h.y - size.y - 10.0; }
            p.rect(Rect::from_min_size(at, size), 6.0, PANEL, Stroke::new(1.0, GRID), StrokeKind::Inside);
            p.galley(at + vec2(8.0, 6.0), g, INK);
        }
    }

    /// The latest visible read whose verdict depends on the observer, with the end of a newer operation.
    fn disputed(&self, v: &View) -> Option<(Event, Event)> {
        let ph = self.s.config.physics;
        self.run.ops.iter().zip(&self.verdicts).rev()
            .filter(|(o, d)| **d == Verdict::FrameDependent && v.frame(o.inv).t <= 0.0)
            .find_map(|(o, _)| {
                self.run.newer(o)
                    .find(|w| !ph.precedes(o.inv, *w) && v.frame(*w).t <= 0.0)
                    .map(|w| (o.inv, w))
            })
    }

    fn logs(&self, ui: &mut Ui, v: &View) {
        // All rows skip the same number of old entries, so that equal positions line up.
        let fit = ((ui.available_width() - 250.0) / 22.0).max(1.0) as usize;
        let longest = (0..self.s.nodes.len()).map(|i| self.run.snapshot(i, self.local_now(v, i)).log.len()).max().unwrap_or(0);
        let skip = longest.saturating_sub(fit);
        for (i, node) in self.s.nodes.iter().enumerate() {
            let s = self.run.snapshot(i, self.local_now(v, i));
            let (name, c) = role(s);
            ui.horizontal(|ui| {
                ui.spacing_mut().item_spacing.x = 2.0;
                let (r, _) = ui.allocate_exact_size(vec2(196.0, 20.0), Sense::hover());
                let p = ui.painter();
                p.text(r.left_center() + vec2(4.0, 0.0), Align2::LEFT_CENTER, &node.name, FontId::proportional(13.5), INK);
                p.circle_filled(r.left_center() + vec2(38.0, 0.0), 4.0, c);
                p.text(r.left_center() + vec2(48.0, 0.0), Align2::LEFT_CENTER, name, FontId::proportional(13.0), INK);
                let detail = if matches!(s.role, Role::Candidate | Role::PreCandidate) { format!("term {}, votes: {}", s.term, s.votes) } else { format!("term {}", s.term) };
                p.text(r.left_center() + vec2(114.0, 0.0), Align2::LEFT_CENTER, detail, FontId::proportional(12.0), DIM);
                if skip > 0 { ui.label(RichText::new(format!("+{skip}")).size(11.0).color(DIM)); }
                for (k, e) in s.log.iter().enumerate().skip(skip) {
                    let (r, resp) = ui.allocate_exact_size(vec2(20.0, 18.0), Sense::hover());
                    let known = k < s.commit;
                    let p = ui.painter();
                    if known { p.rect_filled(r, 3.0, Color32::from_rgb(0x17, 0x57, 0xac)); }
                    else { p.rect_stroke(r, 3.0, Stroke::new(1.0, DIM), StrokeKind::Inside); }
                    p.text(r.center(), Align2::CENTER_CENTER, e.term, FontId::proportional(11.5), if known { INK } else { DIM });
                    resp.on_hover_text(format!("Entry {} from term {}: {}. {}", k + 1, e.term,
                        if e.write.is_some() { "a client's write" } else { "the empty entry that starts a term" },
                        if known { "This server knows it is committed." } else { "Not known to be committed here." }));
                }
            });
        }
    }

    fn settings(&mut self, ui: &mut Ui) {
        let mut changed = false;
        let c = &mut self.s.config;
        let head = |ui: &mut Ui, t: &str| { ui.add_space(10.0); ui.label(RichText::new(t).strong().color(INK)); };

        head(ui, "Reads");
        for (m, t) in [(ReadMode::Local, "Local, no check"), (ReadMode::ReadIndex, "ReadIndex: ask a majority"), (ReadMode::Lease, "Lease: trust the clock")] {
            changed |= ui.radio_value(&mut c.read_mode, m, t).changed();
        }
        if c.read_mode == ReadMode::Lease {
            ComboBox::from_id_salt("rule").width(230.0)
                .selected_text(match c.lease_rule { LeaseRule::Plain => "Lease = T", LeaseRule::Drift => "T with drift margin",
                    LeaseRule::DriftAndDilation => "T with drift margin, divided by gamma", LeaseRule::DriftAndDoppler => "T with drift margin, divided by k" })
                .show_ui(ui, |ui| {
                    changed |= ui.selectable_value(&mut c.lease_rule, LeaseRule::Plain, "Lease = T").changed();
                    changed |= ui.selectable_value(&mut c.lease_rule, LeaseRule::Drift, "T with drift margin").changed();
                    changed |= ui.selectable_value(&mut c.lease_rule, LeaseRule::DriftAndDilation, "T with drift margin, divided by gamma").changed();
                    changed |= ui.selectable_value(&mut c.lease_rule, LeaseRule::DriftAndDoppler, "T with drift margin, divided by k").changed();
                });
            ui.label(RichText::new(format!("Lease length: {:.0} ms on the leader's clock", c.lease_length())).size(12.0).color(DIM));
        }

        head(ui, "Elections");
        changed |= ui.add(Slider::new(&mut c.election_timeout.0, 60.0..=1000.0).logarithmic(true).suffix(" ms").text("shortest, T").fixed_decimals(0)).changed();
        changed |= ui.add(Slider::new(&mut c.election_timeout.1, 60.0..=2000.0).logarithmic(true).suffix(" ms").text("longest").fixed_decimals(0)).changed();
        c.election_timeout.1 = c.election_timeout.1.max(c.election_timeout.0);
        changed |= ui.checkbox(&mut c.pre_vote, "PreVote").on_hover_text("Ask whether an election could be won before raising the term").changed();
        changed |= ui.checkbox(&mut c.sticky_votes, "Sticky votes").on_hover_text("Refuse to vote within T of hearing from a leader. Leases need this.").changed();
        changed |= ui.checkbox(&mut c.check_quorum, "CheckQuorum").on_hover_text("A leader that has lost its majority steps down").changed();

        head(ui, "Network");
        changed |= ui.add(Slider::new(&mut c.loss, 0.0..=0.6).text("message loss").custom_formatter(|v, _| format!("{:.0}%", v * 100.0))).changed();
        changed |= ui.add(Slider::new(&mut c.heartbeat, 10.0..=200.0).suffix(" ms").text("heartbeat").fixed_decimals(0)).changed();

        head(ui, "Physics");
        let special = c.physics == Physics::Special;
        ui.label(RichText::new(if special { "Special relativity: light sets the fastest signal, and moving clocks run slow." } else { "Absolute time: one \"now\" for everyone." }).size(12.0).color(DIM));
        let mut rho = c.rho_bound;
        if ui.add(Slider::new(&mut rho, 0.0..=0.4).text("clock error").custom_formatter(|v, _| format!("{:.0}%", v * 100.0)))
            .on_hover_text("S1's clock is slow by this much and all others are fast by this much").changed() {
            c.rho_bound = rho;
            for (i, n) in self.s.nodes.iter_mut().enumerate() { n.clock_rate = if i == 0 { 1.0 - rho } else { 1.0 + rho }; }
            changed = true;
        }
        let moving = self.s.nodes[0].world.max_speed();
        if moving > 0.0 {
            let mut b = moving;
            if ui.add(Slider::new(&mut b, 0.05..=0.95).text("speed of S1 (c)").fixed_decimals(2)).changed() {
                let turns = self.s.nodes[0].world.legs.len() > 1;
                let plan = if turns { returning(b, LeaseRule::Plain, 0) } else { receding(b, LeaseRule::Plain, 0) };
                self.s.nodes[0].world = plan.nodes[0].world.clone();
                self.s.config.beta_bound = b;
                changed = true;
            }
            ui.label(RichText::new(format!("Doppler factor k = {:.2}", doppler(b))).size(12.0).color(DIM));
        }

        head(ui, "Break something at the current time");
        let now = self.now;
        for i in 0..self.s.nodes.len() {
            let alive = self.run.snapshot(i, now).alive;
            ui.horizontal(|ui| {
                ui.label(RichText::new(&self.s.nodes[i].name).color(INK));
                let mut add = |ui: &mut Ui, text: &str, f: Fault| if ui.small_button(text).clicked() { self.s.faults.push((now, f)); changed = true; };
                if alive { add(ui, "Crash", Fault::Crash(i)) } else { add(ui, "Restart", Fault::Restart(i)) }
                add(ui, "Cut off", Fault::Isolate(i));
                add(ui, "Reconnect", Fault::Rejoin(i));
            });
        }
        ui.add_space(10.0);
        ui.horizontal(|ui| {
            if ui.button("Reset lesson").clicked() { let t = self.now; self.open(self.current); self.now = t; }
            if ui.button("New random seed").clicked() { self.s.seed += 1; changed = true; }
        });
        ui.checkbox(&mut self.show_acks, "Show acknowledgements");
        if changed { self.rerun(); }
    }
}

impl eframe::App for Viewer {
    fn ui(&mut self, ui: &mut Ui, _: &mut eframe::Frame) { self.page(ui) }
}

impl Viewer {
    fn page(&mut self, ui: &mut Ui) {
        let ctx = ui.ctx().clone();
        if ctx.input(|i| i.key_pressed(Key::Space)) { self.playing = !self.playing; }
        let nudge = ctx.input(|i| i.key_pressed(Key::ArrowRight) as i32 - i.key_pressed(Key::ArrowLeft) as i32);
        self.now += 10.0 * nudge as f64;
        if ctx.input(|i| i.key_pressed(Key::ArrowUp)) { self.change_pace(2.0); }
        if ctx.input(|i| i.key_pressed(Key::ArrowDown)) { self.change_pace(0.5); }
        self.extend();
        if self.playing {
            self.now += ctx.input(|i| i.stable_dt as f64).min(0.1) * self.speed();
            if self.now >= self.s.duration { self.playing = false; }
            ctx.request_repaint();
        }
        self.now = self.now.clamp(0.0, self.s.duration);

        let pad = |c: Color32| Frame::new().fill(c).inner_margin(Margin::same(14));
        Panel::left("lessons").exact_size(212.0).resizable(false).frame(pad(PANEL)).show(ui, |ui| {
            ui.label(RichText::new("Raft in spacetime").size(19.0).strong().color(INK));
            let mut chapter = "";
            for i in 0..self.lessons.len() {
                if self.lessons[i].chapter != chapter {
                    chapter = self.lessons[i].chapter;
                    ui.add_space(12.0);
                    ui.label(RichText::new(chapter).size(12.0).color(DIM));
                }
                if ui.add(Button::selectable(self.current == i, RichText::new(if chapter == "Playground" { self.lessons[i].title.to_string() } else { format!("{}. {}", i + 1 - self.scene_count(), self.lessons[i].title) })).min_size(vec2(184.0, 24.0))).clicked() {
                    self.open(i);
                }
            }
            ui.with_layout(Layout::bottom_up(Align::LEFT), |ui| {
                ui.label(RichText::new("AI-written, part of an AI-driven study. Space plays, left and right step, up and down change the speed.").size(11.0).color(DIM));
            });
        });
        Panel::right("settings").exact_size(272.0).resizable(false).frame(pad(PANEL)).show(ui, |ui| {
            let scene = self.is_scene();
            ui.label(RichText::new(if scene { "Play" } else { "Change the assumptions" }).size(15.0).strong().color(INK));
            ScrollArea::vertical().show(ui, |ui| if scene { self.toys(ui) } else { self.settings(ui) });
        });
        CentralPanel::default().frame(pad(Color32::from_rgb(0x12, 0x12, 0x12))).show(ui, |ui| {
            let special = self.s.config.physics == Physics::Special;
            let l = &self.lessons[self.current];
            let scene = self.is_scene();
            ui.horizontal(|ui| {
                ui.label(RichText::new(l.title).size(21.0).strong().color(INK));
                if !scene {
                    ui.add_space(16.0);
                    ui.selectable_value(&mut self.live.on, true, "Live");
                    ui.selectable_value(&mut self.live.on, false, "Diagram");
                }
            });
            ui.label(RichText::new(l.idea).size(14.0).color(INK));
            ui.label(RichText::new(l.watch).size(14.0).color(DIM));
            ui.add_space(4.0);
            let live = self.live.on;
            if live { self.live_legend(ui) } else { legend(ui, self.s.config.read_mode == ReadMode::Lease, special) }

            let below = if live { 34.0 } else { 24.0 * self.s.nodes.len() as f32 + if special { 165.0 } else { 135.0 } };
            let (rect, _) = ui.allocate_exact_size(vec2(ui.available_width(), (ui.available_height() - below).max(160.0)), Sense::hover());
            if live { self.stage(ui, rect) } else { self.diagram(ui, rect) }

            ui.horizontal(|ui| {
                if ui.add_sized([64.0, 24.0], Button::new(if self.playing { "Pause" } else { "Play" })).clicked() {
                    if self.now >= self.s.duration { self.now = 0.0; }
                    self.playing = !self.playing;
                }
                ui.spacing_mut().slider_width = (ui.available_width() - 400.0).max(100.0);
                // The slider rounds its value in every frame. On the clock itself, that would stop a slow film.
                let mut t = self.now.round();
                if ui.add(Slider::new(&mut t, 0.0..=self.s.duration).suffix(" ms").fixed_decimals(0)).changed() { self.now = t; }
                if ui.add_enabled(self.pace > 1.0 / 16.0, Button::new("Slower").min_size(vec2(60.0, 24.0))).clicked() { self.change_pace(0.5); }
                let words = if self.pace < 1.0 { format!("1/{:.0} speed", 1.0 / self.pace) } else { format!("{:.0}x speed", self.pace) };
                if ui.add_sized([78.0, 24.0], Button::new(RichText::new(words).color(INK)).frame(false))
                    .on_hover_text(format!("1 second here is {:.1} ms there. Click for the usual speed.", self.speed())).clicked() { self.pace = 1.0; }
                if ui.add_enabled(self.pace < 8.0, Button::new("Faster").min_size(vec2(60.0, 24.0))).clicked() { self.change_pace(2.0); }
            });
            if live { return; }
            if special {
                ui.horizontal(|ui| {
                    ui.spacing_mut().slider_width = 220.0;
                    ui.label(RichText::new("Observer's speed").color(INK));
                    ui.add(Slider::new(&mut self.observer, -0.9..=0.9).suffix(" c").fixed_decimals(2));
                    if ui.button("At rest").clicked() { self.observer = 0.0; }
                    let v = self.view(rect);
                    if let Some((r, w)) = self.disputed(&v) {
                        let d = v.frame(r).t - v.frame(w).t;
                        ui.label(RichText::new(if d > 0.0 { format!("Circled: the write completes {d:.0} ms before the read, so the read is stale here.") }
                            else { format!("Circled: the read comes {:.0} ms before the write, so it is fine here.", -d) }).color(AMBER));
                    }
                });
            }
            ui.separator();
            let v = self.view(rect);
            self.logs(ui, &v);
            ui.separator();
            let recent: Vec<_> = self.run.notes.iter().filter(|n| v.frame(self.s.nodes[n.node].world.at(n.t)).t <= 0.0).collect();
            for n in recent.iter().rev().take(3) {
                ui.label(RichText::new(format!("{:>5.0} ms   {} {}", n.t, self.s.nodes[n.node].name, n.text)).size(12.5).color(DIM));
            }
        });
        self.screenshot(&ctx);
    }
}

impl Viewer {
    fn screenshot(&mut self, ctx: &Context) {
        let Some(shot) = &mut self.shot else { return };
        shot.frames += 1;
        ctx.request_repaint();
        if shot.frames == 5 {
            let path = shot.path.clone();
            let ctx2 = ctx.clone();
            ctx.request_screenshot(move |img| {
                save_png(&path, &img);
                ctx2.send_viewport_cmd(ViewportCommand::Close);
            });
        }
    }
}

fn save_png(path: &str, img: &ColorImage) {
    let file = std::io::BufWriter::new(std::fs::File::create(path).expect("cannot create the picture"));
    let mut e = png::Encoder::new(file, img.resolution()[0] as u32, img.resolution()[1] as u32);
    e.set_color(png::ColorType::Rgba);
    e.write_header().unwrap().write_image_data(img.as_raw()).unwrap();
}

fn main() -> eframe::Result {
    let args: Vec<String> = std::env::args().collect();
    let get = |k: &str| args.iter().position(|a| a == k).and_then(|i| args.get(i + 1)).cloned();
    let num = |k: &str| get(k).and_then(|v| v.parse::<f64>().ok());
    let first = scenes_with(5).len();
    let page = match num("--lesson") {
        Some(l) => first + (l as usize).clamp(1, lessons().len()) - 1,
        None => (num("--scene").unwrap_or(1.0) as usize).clamp(1, first) - 1,
    };
    let mut v = Viewer::new(page);
    if let Some(n) = num("--computers") { v.set_count(n as usize); }
    v.live.on |= args.iter().any(|a| a == "--live");
    v.live.ride = num("--ride").map(|i| (i as usize).clamp(1, v.s.nodes.len()) - 1);
    if let Some(t) = num("--time") { v.now = t; }
    if let Some(b) = num("--observer") { v.observer = b.clamp(-0.9, 0.9); }
    v.shot = get("--shot").map(|path| Shot { path, frames: 0 });
    v.playing &= v.shot.is_none();
    let options = eframe::NativeOptions { viewport: ViewportBuilder::default().with_inner_size([1440.0, 900.0]).with_min_inner_size([1000.0, 640.0]), ..Default::default() };
    eframe::run_native("Raft in spacetime", options, Box::new(move |cc| {
        cc.egui_ctx.set_theme(Theme::Dark);
        Ok(Box::new(v))
    }))
}
