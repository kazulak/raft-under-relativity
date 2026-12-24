//! The live view: the computers themselves, where they are, at one moment of time.
//!
//! Nothing here is staged. Positions, clocks, messages and timers come from the simulator, and the
//! picture is computed again for each moment. "At one moment" needs an observer: either someone at
//! rest in space, or someone who rides along with a server.

use super::*;
use raft_spacetime::lessons::{MAX_SCENE, SAFE_SPEED, RING, on_ring, pair_speed};
use raft_spacetime::physics::{boost_along, speed};
use std::f32::consts::{FRAC_PI_2, TAU};

#[derive(Default)]
pub struct Live {
    pub on: bool,
    /// Whose view this is. `None`: at rest in space.
    pub ride: Option<usize>,
    /// Smoothed centre and scale of the picture.
    pub cam: Option<(Vec2, f32)>,
    pub grab: Option<usize>,
    /// Where the stage was drawn last.
    pub rect: Option<Rect>,
}

/// The observer's coordinates: `t = 0` is now.
struct Eye { u: [f64; 2], pivot: Event }

impl Eye {
    fn see(&self, e: Event) -> Event {
        boost_along(Event { t: e.t - self.pivot.t, x: e.x - self.pivot.x, y: e.y - self.pivot.y }, self.u)
    }
}

/// Maps the observer's space to the screen.
struct Stage { rect: Rect, mid: Vec2, scale: f32 }

impl Stage {
    fn pos(&self, e: Event) -> Pos2 { self.rect.center() + (vec2(e.x as f32, e.y as f32) - self.mid) * self.scale }
}

const TERMS: [Color32; 5] = [
    Color32::from_rgb(0x17, 0x57, 0xac), Color32::from_rgb(0x9c, 0x43, 0x12), Color32::from_rgb(0x00, 0x72, 0x5c),
    Color32::from_rgb(0x64, 0x52, 0xc4), Color32::from_rgb(0x8f, 0x62, 0x00),
];

fn text(p: &Painter, at: Pos2, a: Align2, s: impl ToString, size: f32, c: Color32) -> Rect { p.text(at, a, s, FontId::proportional(size), c) }

fn arc(p: &Painter, c: Pos2, r: f32, part: f32, s: Stroke) {
    let n = 48;
    let pts = (0..=n).map(|k| c + r * Vec2::angled(-FRAC_PI_2 + TAU * part.clamp(0.0, 1.0) * k as f32 / n as f32)).collect();
    p.add(Shape::line(pts, s));
}

fn bubble(p: &Painter, tip: Pos2, words: &str, c: Color32, a: f32) {
    let g = p.layout_no_wrap(words.into(), FontId::proportional(13.0), INK.gamma_multiply(a));
    let r = Rect::from_center_size(tip - vec2(0.0, 20.0), g.size() + vec2(16.0, 9.0));
    p.add(Shape::convex_polygon(vec![tip + vec2(-5.0, -9.0), tip + vec2(5.0, -9.0), tip], c.gamma_multiply(a), Stroke::NONE));
    p.rect_filled(r, 9.0, c.gamma_multiply(a));
    p.galley(r.center() - g.size() * 0.5, g, INK);
}

/// How a computer is drawn: its centre, half its width, and how much motion shortens it.
struct Body { c: Pos2, s: f32, dir: Vec2, shrink: f32 }

impl Body {
    fn at(&self, x: f32, y: f32) -> Pos2 {
        let v = vec2(x, y) * self.s;
        self.c + v - self.dir * (v.dot(self.dir) * (1.0 - self.shrink))
    }
    fn poly(&self, p: &Painter, pts: &[(f32, f32)], fill: Color32, s: Stroke) {
        p.add(Shape::convex_polygon(pts.iter().map(|q| self.at(q.0, q.1)).collect(), fill, s));
    }
    fn line(&self, p: &Painter, pts: &[(f32, f32)], s: Stroke) {
        p.add(Shape::line(pts.iter().map(|q| self.at(q.0, q.1)).collect(), s));
    }
    /// A box with cut corners.
    fn plate(&self, p: &Painter, (x0, y0, x1, y1): (f32, f32, f32, f32), k: f32, fill: Color32, s: Stroke) {
        self.poly(p, &[(x0 + k, y0), (x1 - k, y0), (x1, y0 + k), (x1, y1 - k), (x1 - k, y1), (x0 + k, y1), (x0, y1 - k), (x0, y0 + k)], fill, s);
    }

    fn draw(&self, p: &Painter, snap: &Snapshot, unplugged: bool, now: f64) {
        let (_, c) = role(snap);
        let w = (self.s * 0.06).max(1.0);
        let shell = Color32::from_rgb(0x3a, 0x3d, 0x44);
        self.poly(p, &[(-0.16, 0.5), (0.16, 0.5), (0.24, 0.84), (-0.24, 0.84)], shell, Stroke::NONE);
        self.line(p, &[(-0.42, 0.86), (0.42, 0.86)], Stroke::new(w * 1.8, shell));
        // Antenna.
        let radio = if unplugged || !snap.alive { RED } else { AQUA };
        self.line(p, &[(0.62, -0.7), (0.8, -1.12)], Stroke::new(w, shell));
        p.circle_filled(self.at(0.8, -1.12), self.s * 0.09, radio);
        if unplugged {
            self.line(p, &[(0.62, -1.3), (0.98, -0.94)], Stroke::new(w, RED));
            self.line(p, &[(0.62, -0.94), (0.98, -1.3)], Stroke::new(w, RED));
        }
        self.plate(p, (-1.0, -0.74, 1.0, 0.54), 0.12, shell, Stroke::new(w, c));
        let screen = if snap.alive { SURFACE.lerp_to_gamma(c, 0.32) } else { Color32::from_rgb(0x0c, 0x0c, 0x0c) };
        self.plate(p, (-0.86, -0.6, 0.86, 0.4), 0.08, screen, Stroke::NONE);

        // A face, because this is a playground. It shows the role and nothing else.
        let ink = Stroke::new(w * 1.3, if snap.alive { INK } else { mix(RED, 0.8) });
        let blink = snap.alive && (now / 90.0 + self.c.x as f64 * 0.013).fract() < 0.05;
        for x in [-0.34_f32, 0.34] {
            if !snap.alive {
                self.line(p, &[(x - 0.11, -0.31), (x + 0.11, -0.09)], ink);
                self.line(p, &[(x - 0.11, -0.09), (x + 0.11, -0.31)], ink);
            } else if blink {
                self.line(p, &[(x - 0.1, -0.2), (x + 0.1, -0.2)], ink);
            } else {
                p.circle_filled(self.at(x, -0.2), self.s * 0.095, INK);
            }
        }
        let curve = |bend: f32| (0..=8).map(|k| { let q = k as f32 / 4.0 - 1.0; (0.24 * q, 0.13 + bend * (1.0 - q * q)) }).collect::<Vec<_>>();
        match (snap.alive, snap.role) {
            (false, _) => self.line(p, &curve(-0.1), ink),
            (_, Role::Leader) => self.line(p, &curve(0.13), ink),
            (_, Role::Follower) => self.line(p, &curve(0.03), ink),
            _ => { p.circle_stroke(self.at(0.0, 0.17), self.s * 0.1, ink); }
        }
        if snap.alive && snap.role == Role::Leader {
            for x in [-0.36, 0.0, 0.36] { self.poly(p, &[(x - 0.2, -0.84), (x + 0.2, -0.84), (x, -1.26)], AMBER, Stroke::NONE); }
            self.plate(p, (-0.56, -0.96, 0.56, -0.78), 0.02, AMBER, Stroke::NONE);
        }
    }

    /// The engine burns only while the velocity changes.
    fn flame(&self, p: &Painter, push: Vec2, power: f32, now: f64) {
        let back = -push.normalized();
        let side = back.rot90();
        let from = self.c + back * self.s * 1.05;
        for (k, (len, wide, c)) in [(1.7, 0.42, ORANGE), (1.1, 0.27, AMBER), (0.6, 0.13, INK)].into_iter().enumerate() {
            let wobble = 1.0 + 0.16 * ((now * 1.3 + k as f64 * 2.0).sin() as f32);
            let (a, b) = (side * self.s * wide, back * self.s * len * power * wobble);
            p.add(Shape::convex_polygon(vec![from + a, from + b, from - a], mix(c, 0.9), Stroke::NONE));
        }
    }
}

fn tick(p: &Painter, c: Pos2, yes: bool, s: Stroke) {
    if yes {
        p.add(Shape::line(vec![c + vec2(-3.5, 0.0), c + vec2(-1.0, 3.0), c + vec2(4.0, -3.5)], s));
    } else {
        for q in [vec2(3.0, 3.0), vec2(3.0, -3.0)] { p.line_segment([c - q, c + q], s); }
    }
}

impl Viewer {
    fn is_special(&self) -> bool { self.s.config.physics == Physics::Special }

    fn eye(&self) -> Eye {
        match self.live.ride.filter(|&i| i < self.s.nodes.len() && self.is_special()) {
            Some(i) => { let w = &self.s.nodes[i].world; Eye { u: w.velocity(self.now), pivot: w.at(self.now) } }
            None => Eye { u: [0.0; 2], pivot: Event::new(self.now, 0.0) },
        }
    }

    /// Lab time at which server `i` is "now" for this observer.
    fn moment(&self, eye: &Eye, i: usize) -> f64 {
        if eye.u == [0.0; 2] { return self.now; }
        let w = &self.s.nodes[i].world;
        let reach = 10.0 + w.at(self.now).distance(eye.pivot) * 20.0;
        let (mut lo, mut hi) = (self.now - reach, self.now + reach);
        for _ in 0..60 {
            let mid = 0.5 * (lo + hi);
            if eye.see(w.at(mid)).t < 0.0 { lo = mid } else { hi = mid }
        }
        hi.clamp(0.0, self.s.duration)
    }

    /// The place to draw server `i`. With absolute time, distance plays no part in the simulation, so
    /// those lessons use a ring as well.
    fn place(&self, eye: &Eye, i: usize, t: f64) -> Event {
        if self.is_special() { return eye.see(self.s.nodes[i].world.at(t)); }
        let (x, y) = on_ring(i, self.s.nodes.len());
        Event { t: t - self.now, x, y }
    }

    /// Cut off from the others? Read from the list of faults.
    fn unplugged(&self, i: usize, t: f64) -> bool {
        let mut f: Vec<_> = self.s.faults.iter().filter(|f| f.0 <= t).collect();
        f.sort_by(|a, b| a.0.total_cmp(&b.0));
        f.iter().fold(false, |cut, f| match f.1 {
            Fault::Isolate(j) | Fault::Mute(j) if j == i => true,
            Fault::Rejoin(j) if j == i => false,
            Fault::HealAll => false,
            _ => cut,
        })
    }

    /// The earliest time at which a change leaves everything on the screen as it is.
    fn act_time(&self) -> f64 {
        let eye = self.eye();
        (0..self.s.nodes.len()).map(|i| self.moment(&eye, i)).fold(self.now, f64::max)
    }

    fn cap(&self) -> f64 { if self.s.config.lease_rule == LeaseRule::DriftAndDoppler { SAFE_SPEED } else { 0.95 } }

    pub fn fly(&mut self, i: usize, v: [f64; 2]) {
        let t = self.act_time();
        self.s.nodes[i].world.turn(t, v);
        self.set_pair_speed();
        self.rerun();
    }

    /// Back to where it started, in a straight line, and then stop.
    fn bring_home(&mut self, i: usize) {
        let t = self.act_time();
        let w = &mut self.s.nodes[i].world;
        let (e, home) = (w.at(t), Event { t, x: w.x0, y: w.y0 });
        let d = e.distance(home);
        let v = speed(w.velocity(t)).clamp(0.3, 0.95);
        if d < 1e-6 { return self.fly(i, [0.0; 2]); }
        w.turn(t, [(home.x - e.x) / d * v, (home.y - e.y) / d * v]);
        w.legs.push((t + d / v, [0.0; 2]));
        self.set_pair_speed();
        self.rerun();
    }

    fn set_pair_speed(&mut self) {
        if self.is_scene() { self.s.config.beta_bound = pair_speed(&self.s.nodes, SAFE_SPEED); }
    }

    pub fn is_scene(&self) -> bool { self.lessons[self.current].chapter == "Playground" }

    pub fn scene_count(&self) -> usize { self.lessons.iter().filter(|l| l.chapter == "Playground").count() }

    /// Another number of computers. The size of the majority changes with it, so the scene starts again.
    /// (Raft can add a server to a running cluster, but that needs a protocol step that is not simulated.)
    pub fn set_count(&mut self, n: usize) {
        self.count = n.clamp(*COMPUTERS.start(), *COMPUTERS.end());
        let scenes = self.scene_count();
        self.lessons.splice(..scenes, scenes_with(self.count));
        if !self.is_scene() { return; }
        let old = self.s.config.clone();
        self.open(self.current);
        // Keep what was chosen in the panel.
        let c = &mut self.s.config;
        (c.read_mode, c.lease_rule, c.loss) = (old.read_mode, old.lease_rule, old.loss);
        self.set_pair_speed();
        self.rerun();
    }

    /// Scenes go on for as long as someone watches.
    pub fn extend(&mut self) {
        if self.is_scene() && self.now > self.s.duration - 600.0 && self.s.duration < MAX_SCENE {
            self.s.duration = (self.s.duration + 3000.0).min(MAX_SCENE);
            self.rerun();
        }
    }

    pub fn stage(&mut self, ui: &mut Ui, rect: Rect) {
        let special = self.is_special();
        let n = self.s.nodes.len();
        let eye = self.eye();
        let at: Vec<f64> = (0..n).map(|i| self.moment(&eye, i)).collect();
        let spots: Vec<Event> = (0..n).map(|i| self.place(&eye, i, at[i])).collect();

        // Camera: keep everyone in the picture, and move smoothly while the film runs.
        let all = spots.iter().fold(Rect::NOTHING, |r, e| r.union(Rect::from_pos(pos2(e.x as f32, e.y as f32))));
        let room = (rect.size() - vec2(230.0, 235.0)).max(vec2(80.0, 80.0));
        let goal = (all.center().to_vec2(), (room.x / all.width().max(0.1)).min(room.y / all.height().max(0.1)).min(17.0 * (n as f32 / 5.0).max(1.0)));
        let dt = ui.input(|i| i.stable_dt).min(0.1);
        let k = 1.0 - (-6.0 * dt).exp();
        let cam = match self.live.cam {
            Some((c, z)) => (c + (goal.0 - c) * k, z * (goal.1 / z).powf(k)),
            None => goal,
        };
        if (cam.0 - goal.0).length() * goal.1 > 0.3 || (cam.1 / goal.1 - 1.0).abs() > 0.002 { ui.ctx().request_repaint(); }
        self.live.cam = Some(cam);
        let st = Stage { rect: rect.translate(vec2(0.0, -6.0)), mid: cam.0, scale: cam.1 };
        // More computers on the ring leave less room for each.
        let gap = 2.0 * RING as f32 * (std::f32::consts::PI / n as f32).sin();
        let size = ((0.18 * gap).min(2.55) * cam.1).clamp(11.0, 44.0);
        let big = size > 22.0;
        self.live.rect = Some(rect);

        let hand = ui.interact(rect, ui.scope_id().with("stage"), Sense::click_and_drag());
        let p = ui.painter_at(rect);
        p.rect_filled(rect, 8.0, Color32::from_rgb(0x0b, 0x0d, 0x14));

        // Stars are at rest in space, so they drift past someone who rides along.
        let mut r = raft_spacetime::physics::Rng(11);
        let drift = vec2(eye.pivot.x as f32, eye.pivot.y as f32) + cam.0;
        for k in 0..150 {
            let depth = 0.08 + 0.25 * (k % 3) as f32;
            let q = vec2(r.f64() as f32 * rect.width(), r.f64() as f32 * rect.height()) - drift * depth * 6.0;
            let q = rect.min + vec2(q.x.rem_euclid(rect.width()), q.y.rem_euclid(rect.height()));
            p.circle_filled(q, 0.6 + depth, INK.gamma_multiply(0.12 + 0.5 * depth));
        }

        // The wave of light that each broadcast sends out. It stays centred on the place where it was
        // sent, for every observer.
        let mut last = (usize::MAX, -1.0);
        for m in &self.run.messages {
            let c = match m.kind { Kind::Append { .. } => BLUE, Kind::Vote { .. } | Kind::PreVote { .. } => ORANGE, _ => continue };
            if !special || (m.from, m.sent.t) == last || (m.sent.t - self.now).abs() > 400.0 { continue; }
            last = (m.from, m.sent.t);
            let e = eye.see(m.sent);
            let age = -e.t as f32;
            if (0.0..45.0).contains(&age) {
                p.circle_stroke(st.pos(e), age * cam.1, Stroke::new(1.2, mix(c, 0.32 * (1.0 - age / 45.0))));
            }
        }

        // Trails.
        for i in 0..n {
            if !special || (speed(self.s.nodes[i].world.velocity(at[i])) == 0.0 && eye.u == [0.0; 2]) { continue; }
            let pts: Vec<Pos2> = (0..=30).map(|k| st.pos(self.place(&eye, i, (at[i] - 4.0 * k as f64).max(0.0)))).collect();
            for (k, q) in pts.windows(2).enumerate() {
                p.line_segment([q[0], q[1]], Stroke::new(size * 0.22 * (1.0 - k as f32 / 30.0), mix(role(self.run.snapshot(i, at[i])).1, 0.3 * (1.0 - k as f32 / 30.0))));
            }
        }

        let mut tip = None;
        let mouse = hand.hover_pos();
        let mut near = 14.0;
        for m in &self.run.messages {
            let ack = matches!(m.kind, Kind::AppendReply { .. });
            if ack && !self.show_acks { continue; }
            let (a, b) = if special { (eye.see(m.sent), eye.see(m.received)) } else { (self.place(&eye, m.from, m.sent.t), self.place(&eye, m.to, m.received.t)) };
            if a.t > 0.0 || b.t < 0.0 { continue; }
            let f = (-a.t / (b.t - a.t).max(1e-9)) as f32;
            let (a, b) = (st.pos(a), st.pos(b));
            let c = message_color(&m.kind);
            if m.lost && f > 0.45 {
                if f < 0.7 { tick(&p, a.lerp(b, 0.45), false, Stroke::new(1.8, mix(c, (0.7 - f) / 0.25))); }
                continue;
            }
            let q = a.lerp(b, f);
            p.line_segment([a.lerp(b, (f - 0.18).max(0.0)), q], Stroke::new(if ack { 1.5 } else { 3.0 }, mix(c, 0.35)));
            let ball = if big { 1.0 } else { 0.65 };
            match &m.kind {
                Kind::Append { entries, .. } if !entries.is_empty() => {
                    let e = entries.last().unwrap();
                    p.rect(Rect::from_center_size(q, Vec2::splat(15.0 * ball)), 3.0, TERMS[e.term as usize % 5], Stroke::new(1.5, BLUE), StrokeKind::Outside);
                    if big { text(&p, q, Align2::CENTER_CENTER, e.term, 11.0, INK); }
                }
                Kind::Append { .. } => { p.circle_filled(q, 5.0 * ball, BLUE); }
                Kind::AppendReply { .. } => { p.circle_filled(q, 3.0 * ball, DIM); }
                Kind::Vote { .. } | Kind::PreVote { .. } => {
                    p.circle_filled(q, 8.0 * ball, ORANGE);
                    if big { text(&p, q, Align2::CENTER_CENTER, "?", 12.0, INK); }
                }
                Kind::VoteReply { granted, .. } | Kind::PreVoteReply { granted, .. } => {
                    p.circle(q, 8.0 * ball, SURFACE, Stroke::new(1.5, ORANGE));
                    if big { tick(&p, q, *granted, Stroke::new(1.8, INK)); }
                }
            }
            if let Some(d) = mouse.map(|h| h.distance(q)).filter(|d| *d < near) {
                near = d;
                tip = Some(format!("{} to {}: {}", self.s.nodes[m.from].name, self.s.nodes[m.to].name, describe(&m.kind)));
            }
        }

        // What happened in the last moments, long enough to read at any playing speed.
        let recent = (1.4 * self.speed()).clamp(8.0, 400.0);
        let mut speech = vec![];
        for i in 0..n {
            let snap = self.run.snapshot(i, at[i]);
            let w = &self.s.nodes[i].world;
            let c = st.pos(spots[i]);
            // Velocity for this observer, from two nearby points of the path.
            let (a, b) = (self.place(&eye, i, at[i]), self.place(&eye, i, at[i] + 1e-3));
            let v = if special { vec2(((b.x - a.x) / (b.t - a.t)) as f32, ((b.y - a.y) / (b.t - a.t)) as f32) } else { Vec2::ZERO };
            let fast = v.length().min(0.999);
            let body = Body { c, s: size, dir: v.normalized(), shrink: (1.0 - fast * fast).sqrt() };
            if special {
                if let Some(k) = w.legs.iter().rposition(|l| l.0 <= w.phase(at[i])) {
                    let before = if k == 0 && w.round > 0.0 { w.legs.last().unwrap().1 } else if k == 0 { [0.0; 2] } else { w.legs[k - 1].1 };
                    let push = vec2((w.legs[k].1[0] - before[0]) as f32, (w.legs[k].1[1] - before[1]) as f32);
                    let age = (w.phase(at[i]) - w.legs[k].0) as f32;
                    if push.length() > 0.02 && age < 40.0 { body.flame(&p, push, (0.5 + push.length()) * (1.0 - age / 40.0), self.now); }
                }
            }

            // Rings: the election timer runs down; the leader has its lease instead.
            let ring = size * 1.62;
            if snap.alive {
                p.circle_stroke(c, ring, Stroke::new(1.0, mix(DIM, 0.3)));
                let left = |(from, to): (f64, f64)| ((to - at[i]) / (to - from).max(1e-9)).clamp(0.0, 1.0) as f32;
                if snap.role == Role::Leader {
                    if let Some(l) = snap.lease.filter(|l| l.1 > at[i]) { arc(&p, c, ring, left(l), Stroke::new(4.0, AQUA)); }
                } else {
                    let f = left(snap.timer);
                    arc(&p, c, ring, f, Stroke::new(3.0, if f < 0.25 { RED } else if f < 0.5 { AMBER } else { DIM }));
                }
            }
            body.draw(&p, snap, self.unplugged(i, at[i]), self.now);

            // Names.
            let below = c + vec2(0.0, ring + 5.0);
            let (name, colour) = role(snap);
            if big {
                let r = text(&p, below, Align2::CENTER_TOP, format!("{}  {}, term {}", self.s.nodes[i].name, name.to_lowercase(), snap.term), 14.0, INK);
                let mut y = r.bottom() + 1.0;
                if special {
                    let clock = Clock { rate: self.s.nodes[i].clock_rate }.read(Physics::Special, w, at[i]);
                    let flying = if fast > 0.005 { format!(", flying at {fast:.2} c") } else { String::new() };
                    y = text(&p, pos2(c.x, y), Align2::CENTER_TOP, format!("its clock: {clock:.0} ms{flying}"), 12.0, if fast > 0.005 { AMBER } else { DIM }).bottom() + 3.0;
                }
                // The end of the log. Solid blocks are known to be committed.
                let show = snap.log.len().min(7);
                for (k, e) in snap.log.iter().enumerate().skip(snap.log.len() - show) {
                    let j = k + show - snap.log.len();
                    let r = Rect::from_min_size(pos2(c.x + 15.0 * (j as f32 - show as f32 / 2.0), y), Vec2::splat(13.0));
                    let col = TERMS[e.term as usize % 5];
                    if k < snap.commit { p.rect_filled(r, 2.5, col); } else { p.rect_stroke(r, 2.5, Stroke::new(1.5, col.lerp_to_gamma(INK, 0.35)), StrokeKind::Inside); }
                    text(&p, r.center(), Align2::CENTER_CENTER, e.term, 10.0, INK);
                }
            } else {
                let alone = (0..n).all(|j| j == i || st.pos(spots[j]).distance(c) > size * 7.0);
                let words = if special && alone {
                    let clock = Clock { rate: self.s.nodes[i].clock_rate }.read(Physics::Special, w, at[i]);
                    if fast > 0.005 { format!("{}: {clock:.0} ms, {fast:.2} c", self.s.nodes[i].name) } else { format!("{}: {clock:.0} ms", self.s.nodes[i].name) }
                } else { self.s.nodes[i].name.clone() };
                let g = p.layout_no_wrap(words, FontId::proportional(12.5), if snap.role == Role::Leader { colour.lerp_to_gamma(INK, 0.5) } else { INK });
                let at = below - vec2(g.size().x * 0.5, 0.0);
                p.rect_filled(Rect::from_min_size(at, g.size()).expand(2.0), 3.0, Color32::from_rgba_unmultiplied(0x0b, 0x0d, 0x14, 200));
                p.galley(at, g, INK);
            }

            // Answers to clients float up from the computer that gave them.
            let mut bad = None;
            for (o, verdict) in self.run.ops.iter().zip(&self.verdicts).filter(|(o, _)| o.node == i) {
                let Some(e) = o.resp else { continue };
                let age = -(if special { eye.see(e).t } else { e.t - self.now });
                if age < 0.0 || age > recent { continue; }
                let f = (age / recent) as f32;
                let q = c + vec2(ring + 10.0, -ring * (0.2 + 0.9 * f));
                if o.is_read { read_mark(&p, q, *verdict); } else { p.rect_filled(Rect::from_center_size(q + vec2(14.0, 0.0), Vec2::splat(8.0)), 2.0, mix(INK, 1.0 - f)); }
                match verdict {
                    Verdict::Stale => bad = Some(("Old answer!", RED)),
                    Verdict::FrameDependent if bad.is_none() => bad = Some(("Fresh or old? Depends who you ask", AMBER)),
                    _ => {}
                }
            }
            if let Some((words, c2)) = bad { text(&p, c + vec2(ring + 24.0, -ring * 0.55), Align2::LEFT_CENTER, words, 14.0, c2); }

            // Speech.
            let ago = |t: f64| -(if special { eye.see(w.at(t)).t } else { t - self.now });
            let fresh = |a: &f64| (0.0..recent).contains(a);
            let said = self.run.notes.iter().filter(|m| m.node == i).filter_map(|m| {
                let words = [("starts an election", "Vote for me!"), ("asks whether", "Would you vote for me?"), ("becomes leader", "I lead now!"), ("steps down", "OK, I follow"),
                    ("restarts", "I'm back!"), ("is cut off", "Hello? Anyone?"), ("is connected", "I can hear you again!")];
                let line = words.iter().find(|q| m.text.starts_with(q.0))?.1;
                Some((ago(m.t), line)).filter(|q| fresh(&q.0))
            });
            let voted = self.run.messages.iter().filter(|m| m.from == i).filter_map(|m| match m.kind {
                Kind::VoteReply { granted, .. } => Some((ago(m.sent.t), if granted { "You have my vote" } else { "No" })).filter(|q| fresh(&q.0)),
                _ => None,
            });
            if let Some((age, words)) = said.chain(voted).min_by(|a, b| a.0.total_cmp(&b.0)) {
                let f = (age / recent) as f32;
                // From far away, or among many, there is room only for the loud ones.
                if big && n <= 6 || !words.contains("vote") && words != "No" || words == "Vote for me!" { speech.push((c - vec2(0.0, ring + 2.0), words, ((1.0 - f) * 3.0).min(1.0))); }
            }
            if mouse.is_some_and(|h| h.distance(c) < size * 1.2) && self.live.grab.is_none() {
                tip = Some(format!("{}: {}, term {}, {} log entries, {} of them known to be committed.{}", self.s.nodes[i].name, name.to_lowercase(), snap.term, snap.log.len(), snap.commit,
                    if special { " Drag to throw it." } else { "" }));
                ui.ctx().set_cursor_icon(if special { CursorIcon::Grab } else { CursorIcon::Default });
            }
        }

        for (at, words, a) in speech { bubble(&p, at, words, Color32::from_rgb(0x36, 0x3b, 0x4d), a); }

        // Throwing.
        if hand.drag_started() && special {
            let from = ui.input(|i| i.pointer.press_origin());
            self.live.grab = from.and_then(|h| (0..n).filter(|&i| st.pos(spots[i]).distance(h) < size * 1.5).min_by(|&a, &b| st.pos(spots[a]).distance(h).total_cmp(&st.pos(spots[b]).distance(h))));
        }
        if let (Some(i), Some(h)) = (self.live.grab, hand.interact_pointer_pos()) {
            let c = st.pos(spots[i]);
            let pull = h - c;
            let v = (((pull.length() - size).max(0.0) / 190.0) as f64).min(1.0) * self.cap();
            let dir = pull.normalized();
            if v > 0.0 {
                p.line_segment([c + dir * size, h], Stroke::new(3.0, AMBER));
                for a in [0.45, -0.45] { p.line_segment([h, h - emath::Rot2::from_angle(a) * dir * 15.0], Stroke::new(3.0, AMBER)); }
                text(&p, h + vec2(14.0, -16.0), Align2::LEFT_CENTER, format!("{v:.2} c, clock at {:.0}%", 100.0 / gamma(v)), 14.0, AMBER);
            }
            if hand.drag_stopped() {
                self.live.grab = None;
                if v > 0.02 {
                    // From this observer's velocity to the one in the lab.
                    let e = boost_along(Event { t: 1.0, x: v * dir.x as f64, y: v * dir.y as f64 }, [-eye.u[0], -eye.u[1]]);
                    let mut u = [e.x / e.t, e.y / e.t];
                    let top = speed(u) / self.cap();
                    if top > 1.0 { u = [u[0] / top, u[1] / top]; }
                    self.fly(i, u);
                    self.playing = true;
                }
            }
        } else if hand.drag_stopped() { self.live.grab = None; }

        // Scale, time and story.
        if special {
            let l = [1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0].into_iter().find(|l| l * cam.1 >= 70.0).unwrap_or(10_000.0);
            let q = rect.left_bottom() + vec2(16.0, -18.0);
            p.line_segment([q, q + vec2(l * cam.1, 0.0)], Stroke::new(2.0, DIM));
            text(&p, q + vec2(0.0, -6.0), Align2::LEFT_BOTTOM, format!("{} km: light needs {l:.0} ms", thousands(l as f64 * 300.0)), 12.0, DIM);
        }
        let watcher = match self.live.ride.filter(|_| special) { Some(i) => format!("Riding with {}", self.s.nodes[i].name), None => "Watching from space".into() };
        text(&p, rect.right_top() + vec2(-14.0, 10.0), Align2::RIGHT_TOP, format!("{watcher}   {:.0} ms", self.now), 14.0, INK);
        let story = self.story(&at);
        text(&p, rect.left_top() + vec2(14.0, 10.0), Align2::LEFT_TOP, story, 15.0, INK);

        if let (Some(t), Some(h)) = (tip.filter(|_| self.live.grab.is_none()), mouse) {
            let g = p.layout(t, FontId::proportional(12.5), INK, 260.0);
            let s = g.size() + vec2(16.0, 12.0);
            let q = pos2((h.x + 14.0).min(rect.right() - s.x - 4.0), (h.y + 14.0).min(rect.bottom() - s.y - 4.0));
            p.rect(Rect::from_min_size(q, s), 6.0, PANEL, Stroke::new(1.0, GRID), StrokeKind::Inside);
            p.galley(q + vec2(8.0, 6.0), g, INK);
        }
    }

    /// One sentence about what is going on.
    fn story(&self, at: &[f64]) -> String {
        let name = |i: usize| &self.s.nodes[i].name;
        let snaps: Vec<_> = at.iter().enumerate().map(|(i, t)| self.run.snapshot(i, *t)).collect();
        let mut lead: Vec<usize> = (0..snaps.len()).filter(|&i| snaps[i].alive && snaps[i].role == Role::Leader).collect();
        lead.sort_by_key(|&i| std::cmp::Reverse(snaps[i].term));
        let ask = (0..snaps.len()).find(|&i| snaps[i].alive && matches!(snaps[i].role, Role::Candidate | Role::PreCandidate));
        match (lead.as_slice(), ask) {
            ([new, old, ..], _) => format!("{} was elected in term {}, but {} still thinks it leads: the news has not reached it.", name(*new), snaps[*new].term, name(*old)),
            ([_], Some(c)) => format!("{} has not heard from the leader and asks for votes.", name(c)),
            ([l], None) if self.unplugged(*l, at[*l]) => format!("{} still leads, but its radio is off, so nobody hears its heartbeats.", name(*l)),
            ([l], None) => format!("{} leads. Each heartbeat refills the others' rings.", name(*l)),
            ([], Some(c)) => format!("No leader. {} asks everyone for a vote and needs {} of {}.", name(c), snaps.len() / 2 + 1, snaps.len()),
            ([], None) => "No leader. The first ring to run out calls an election.".into(),
        }
    }

    pub fn live_legend(&self, ui: &mut Ui) {
        ui.horizontal_wrapped(|ui| {
            ui.spacing_mut().item_spacing.x = 5.0;
            let mut item = |words: &str, draw: &dyn Fn(&Painter, Pos2)| {
                let (r, _) = ui.allocate_exact_size(vec2(18.0, 16.0), Sense::hover());
                draw(ui.painter(), r.center());
                ui.label(RichText::new(words).size(12.0).color(DIM));
                ui.add_space(8.0);
            };
            item("heartbeat", &|p, c| { p.circle_filled(c, 5.0, BLUE); });
            item("entries", &|p, c| { p.rect(Rect::from_center_size(c, Vec2::splat(11.0)), 2.5, TERMS[1], Stroke::new(1.5, BLUE), StrokeKind::Outside); });
            item("vote for me?", &|p, c| { p.circle_filled(c, 7.0, ORANGE); text(p, c, Align2::CENTER_CENTER, "?", 11.0, INK); });
            item("vote", &|p, c| { p.circle(c, 7.0, SURFACE, Stroke::new(1.5, ORANGE)); tick(p, c, true, Stroke::new(1.6, INK)); });
            item("reply", &|p, c| { p.circle_filled(c, 3.0, DIM); });
            item("time to election", &|p, c| arc(p, c, 6.5, 0.7, Stroke::new(2.5, DIM)));
            if self.s.config.read_mode == ReadMode::Lease { item("lease", &|p, c| arc(p, c, 6.5, 0.7, Stroke::new(3.0, AQUA))); }
            item("fresh answer", &|p, c| read_mark(p, c, Verdict::Fresh));
            item("old answer", &|p, c| read_mark(p, c, Verdict::Stale));
            if self.is_special() { item("observers disagree", &|p, c| read_mark(p, c, Verdict::FrameDependent)); }
        });
    }

    /// The short panel of the playground.
    pub fn toys(&mut self, ui: &mut Ui) {
        let head = |ui: &mut Ui, t: &str| { ui.add_space(12.0); ui.label(RichText::new(t).strong().color(INK)); };
        let small = |t: &str| RichText::new(t).size(12.0).color(DIM);
        ui.label(RichText::new("Grab a computer and throw it. The longer the arrow, the faster it flies.").size(14.0).color(AMBER));

        head(ui, "Computers");
        ui.horizontal(|ui| {
            let mut n = self.count;
            if ui.add_enabled(n > *COMPUTERS.start(), Button::new("Remove one")).clicked() { n -= 1; }
            ui.label(RichText::new(n.to_string()).size(16.0).strong().color(INK));
            if ui.add_enabled(n < *COMPUTERS.end(), Button::new("Add one")).clicked() { n += 1; }
            if n != self.count { self.set_count(n); }
        });
        let most = self.count / 2 + 1;
        ui.label(small(&format!("{most} of {} must agree, so {} can fail. A new number starts the scene again.", self.count, self.count - most)));
        let (eye, t) = (self.eye(), self.act_time());
        for i in 0..self.s.nodes.len() {
            let here = self.moment(&eye, i);
            // Satellites turn all the time. They have no use for "Stop" and "Home".
            let circling = self.s.nodes[i].world.round > 0.0;
            let (alive, cut, v) = (self.run.snapshot(i, here).alive, self.unplugged(i, here), speed(self.s.nodes[i].world.velocity(here)));
            ui.horizontal(|ui| {
                ui.spacing_mut().item_spacing.x = 5.0;
                ui.label(RichText::new(&self.s.nodes[i].name).color(INK));
                let mut fault = None;
                if ui.small_button(if alive { "Crash" } else { "Restart" }).clicked() { fault = Some(if alive { Fault::Crash(i) } else { Fault::Restart(i) }); }
                if ui.small_button(if cut { "Radio on" } else { "Radio off" }).clicked() { fault = Some(if cut { Fault::Rejoin(i) } else { Fault::Isolate(i) }); }
                if let Some(f) = fault { self.s.faults.push((t, f)); self.rerun(); }
                if v > 0.0 && !circling && ui.small_button("Stop").clicked() { self.fly(i, [0.0; 2]); }
                let w = &self.s.nodes[i].world;
                if w.at(here).distance(Event { t: 0.0, x: w.x0, y: w.y0 }) > 0.5 && !circling && ui.small_button("Home").on_hover_text("Fly back to where it started").clicked() { self.bring_home(i); }
            });
        }

        head(ui, "Who is watching?");
        let before = self.live.ride;
        ui.horizontal_wrapped(|ui| {
            ui.radio_value(&mut self.live.ride, None, "Someone in space");
            for i in 0..self.s.nodes.len() { ui.radio_value(&mut self.live.ride, Some(i), &self.s.nodes[i].name); }
        });
        if before != self.live.ride { self.live.cam = None; }
        ui.label(small("Ride with a flying computer: it stands still, everyone else flies, and their clocks are the slow ones."));

        head(ui, "How the leader answers reads");
        let c = &mut self.s.config;
        let mut mode = (c.read_mode, c.lease_rule);
        if mode.0 == ReadMode::ReadIndex { mode.1 = LeaseRule::Plain; }
        let old = mode;
        for (m, words) in [((ReadMode::ReadIndex, LeaseRule::Plain), "Ask the others first"), ((ReadMode::Lease, LeaseRule::Plain), "Trust the clock (a lease)"), ((ReadMode::Lease, LeaseRule::DriftAndDoppler), "Shorter lease, safe in flight")] {
            ui.radio_value(&mut mode, m, words);
        }
        if mode != old {
            (c.read_mode, c.lease_rule) = mode;
            self.set_pair_speed();
            self.rerun();
        }
        if self.s.config.read_mode == ReadMode::Lease {
            ui.label(small(&format!("The lease lasts {:.0} ms on the leader's clock.{}", self.s.config.lease_length(),
                if mode.1 == LeaseRule::DriftAndDoppler { format!(" It must be set before anyone flies, so throws are limited to {SAFE_SPEED} c.") } else { String::new() })));
        }

        head(ui, "Network");
        if ui.add(Slider::new(&mut self.s.config.loss, 0.0..=0.6).text("messages lost").custom_formatter(|v, _| format!("{:.0}%", v * 100.0))).changed() { self.rerun(); }
        ui.checkbox(&mut self.show_acks, "Show the replies");
        ui.add_space(12.0);
        if ui.button("Start over").clicked() { self.open(self.current); self.playing = true; }
        ui.add_space(8.0);
        ui.label(small(&format!("Slowed down a lot: 1 second here is {} ms there. Computers are drawn far too big, but distances, speeds and clocks are to scale.", (self.speed() * 10.0).round() / 10.0)));
    }
}

fn thousands(x: f64) -> String {
    let s = format!("{x:.0}");
    let mut o = String::new();
    for (k, c) in s.chars().enumerate() {
        if k > 0 && (s.len() - k) % 3 == 0 { o.push(','); }
        o.push(c);
    }
    o
}

#[cfg(test)]
mod tests {
    use super::*;
    use eframe::egui;

    /// Runs one frame without a window.
    fn frame(ctx: &Context, v: &mut Viewer, events: Vec<egui::Event>) -> FullOutput {
        let input = RawInput { screen_rect: Some(Rect::from_min_size(Pos2::ZERO, vec2(1440.0, 900.0))), events, ..Default::default() };
        ctx.run_ui(input, |ui| v.page(ui))
    }

    fn drag(ctx: &Context, v: &mut Viewer, from: Pos2, to: Pos2) {
        let button = |pos, pressed| egui::Event::PointerButton { pos, button: PointerButton::Primary, pressed, modifiers: Modifiers::NONE };
        frame(ctx, v, vec![egui::Event::PointerMoved(from)]);
        frame(ctx, v, vec![button(from, true)]);
        for k in 1..=4 { frame(ctx, v, vec![egui::Event::PointerMoved(from.lerp(to, k as f32 / 4.0))]); }
        frame(ctx, v, vec![button(to, false)]);
    }

    /// Clicks the button with these words.
    fn click(ctx: &Context, v: &mut Viewer, words: &str) {
        let out = frame(ctx, v, vec![]);
        let at = out.shapes.iter().find_map(|s| match &s.shape {
            Shape::Text(t) if t.galley.text() == words => Some(t.visual_bounding_rect().center()),
            _ => None,
        }).unwrap_or_else(|| panic!("no button {words}"));
        drag(ctx, v, at, at);
    }

    /// Everything that has happened up to time `t`.
    fn past(r: &Run, t: f64) -> String {
        let m: Vec<_> = r.messages.iter().filter(|m| m.sent.t < t).map(|m| (m.from, m.to, m.sent, m.lost, format!("{:?}", m.kind))).collect();
        let s: Vec<_> = r.snaps.iter().flatten().filter(|s| s.t < t).map(|s| (s.t, s.alive, s.role, s.term, s.log.len(), s.commit, s.votes)).collect();
        format!("{m:?}{s:?}")
    }

    #[test]
    fn a_dragged_computer_flies_and_the_past_stays() {
        for ride in [None, Some(0), Some(2)] {
            let ctx = Context::default();
            let mut v = Viewer::new(0);
            v.fly(2, [0.0, 0.4]);
            (v.now, v.playing, v.live.ride) = (700.0, false, ride);
            frame(&ctx, &mut v, vec![]);
            let before = past(&v.run, v.now);
            // Where S2 is on the screen.
            let eye = v.eye();
            let e = v.place(&eye, 1, v.moment(&eye, 1));
            let rect = v.live.rect.unwrap();
            let c = Stage { rect: rect.translate(vec2(0.0, -6.0)), mid: v.live.cam.unwrap().0, scale: v.live.cam.unwrap().1 }.pos(e);
            drag(&ctx, &mut v, c, c + vec2(120.0, 0.0));
            let (t, u) = *v.s.nodes[1].world.legs.last().expect("S2 should fly");
            assert!(t >= 700.0 && speed(u) > 0.1 && speed(u) <= 0.95, "{ride:?}: {u:?}");
            if ride.is_none() { assert!(u[0] > 0.1 && u[1].abs() < 1e-6, "{u:?}"); }
            assert_eq!(before, past(&v.run, 700.0), "throwing must not change the past");
        }
    }

    #[test]
    fn every_page_draws_at_every_time() {
        let ctx = Context::default();
        let mut v = Viewer::new(0);
        for page in 0..v.lessons.len() {
            v.open(page);
            for live in [true, false] {
                for ride in [None, Some(0), Some(3)] {
                    for k in 0..12 {
                        if v.is_scene() && !live { continue; }
                        (v.live.on, v.live.ride, v.now, v.playing) = (live, ride, 130.0 * k as f64, false);
                        frame(&ctx, &mut v, vec![]);
                        if live { let (c, z) = v.live.cam.unwrap(); assert!(c.x.is_finite() && c.y.is_finite() && z > 0.0); }
                    }
                }
            }
        }
    }

    #[test]
    fn computers_come_and_go() {
        let ctx = Context::default();
        let mut v = Viewer::new(0);
        (v.now, v.playing) = (700.0, false);
        click(&ctx, &mut v, "Trust the clock (a lease)");
        for n in [6, 7, 8, 9, 9] {
            click(&ctx, &mut v, "Add one");
            assert_eq!((v.count, v.s.nodes.len(), v.run.snaps.len()), (n, n, n));
        }
        assert!(v.now < 100.0 && v.s.config.read_mode == ReadMode::Lease, "starts again and keeps the choice");
        // Every scene draws with every size, also for someone who rides along.
        for n in (3..=9).rev() {
            for page in 0..v.scene_count() {
                v.open(page);
                for k in 0..24 {
                    (v.live.ride, v.now, v.playing) = ([None, Some(0), Some(n - 1)][k % 3], 80.0 * k as f64, false);
                    frame(&ctx, &mut v, vec![]);
                }
            }
            v.open(0);
            click(&ctx, &mut v, "Remove one");
            assert_eq!(v.s.nodes.len(), (n - 1).max(3));
        }
        // The lessons keep their own number.
        v.open(v.scene_count());
        assert_eq!(v.s.nodes.len(), 5);
    }

    #[test]
    fn slower_and_faster() {
        let ctx = Context::default();
        let mut v = Viewer::new(0);
        // One frame lasts 1/60 s here.
        let step = |v: &mut Viewer| { (v.now, v.playing) = (100.0, true); frame(&ctx, v, vec![]); v.now - 100.0 };
        let usual = step(&mut v);
        assert!((usual - 40.0 / 60.0).abs() < 1e-3, "{usual}");
        for _ in 0..2 { click(&ctx, &mut v, "Slower"); }
        let slow = step(&mut v);
        assert!((slow / usual - 0.25).abs() < 1e-6, "{slow} {usual} {}", v.pace);
        for _ in 0..9 { click(&ctx, &mut v, "Faster"); }
        assert!((step(&mut v) / usual - 8.0).abs() < 1e-6);
        v.open(3);
        assert_eq!(v.pace, 8.0, "another scene keeps the speed");
        click(&ctx, &mut v, "8x speed");
        let key = egui::Event::Key { key: Key::ArrowDown, physical_key: None, pressed: true, repeat: false, modifiers: Modifiers::NONE };
        frame(&ctx, &mut v, vec![key]);
        assert_eq!(v.pace, 0.5);
    }

    #[test]
    fn home_is_where_it_started() {
        let mut v = Viewer::new(0);
        v.now = 500.0;
        v.fly(1, [0.3, -0.5]);
        v.now = 640.0;
        v.bring_home(1);
        let w = &v.s.nodes[1].world;
        let end = w.at(5000.0);
        assert!(end.distance(Event { t: 0.0, x: w.x0, y: w.y0 }) < 1e-6 && w.velocity(5000.0) == [0.0; 2]);
    }

    /// The longest scene must stay quick enough to extend while it plays.
    #[test]
    fn long_scenes_are_quick() {
        for n in [5, *COMPUTERS.end()] {
            for (i, l) in scenes_with(n).into_iter().enumerate() {
                let mut s = l.scenario;
                s.duration = MAX_SCENE;
                let t = std::time::Instant::now();
                let run = simulate(&s);
                let v = verdicts(&s, &run);
                let ms = t.elapsed().as_millis();
                println!("{n} computers, scene {}: {ms} ms, {} messages, {} operations", i + 1, run.messages.len(), v.len());
                assert!(cfg!(debug_assertions) || ms < 4000, "too slow to extend while it plays");
            }
        }
    }
}
