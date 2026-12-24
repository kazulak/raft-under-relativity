//! Flat spacetime with two space dimensions, with c = 1. The lessons and experiments use only `x`. Coordinates belong to one inertial "lab" frame.

/// A point in spacetime.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Event {
    pub t: f64,
    pub x: f64,
    pub y: f64,
}

impl Event {
    /// An event on the x axis.
    pub fn new(t: f64, x: f64) -> Self {
        Self { t, x, y: 0.0 }
    }

    /// Distance in space, in this frame.
    pub fn distance(self, o: Event) -> f64 {
        (self.x - o.x).hypot(self.y - o.y)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Physics {
    /// Absolute time. Message delay does not depend on position.
    Newtonian,
    /// Signals travel at c = 1 or slower, and clocks measure proper time.
    Special,
}

const EPS: f64 = 1e-9;

impl Physics {
    /// Can a signal from `p` reach `q`? With absolute time, this is just "not later".
    pub fn precedes(self, p: Event, q: Event) -> bool {
        match self {
            Physics::Newtonian => q.t >= p.t - EPS,
            Physics::Special => q.t - p.t >= p.distance(q) - EPS,
        }
    }
}

/// Coordinates of `e` for an observer moving at velocity `beta` along x.
pub fn boost(e: Event, beta: f64) -> Event {
    let g = gamma(beta);
    Event { t: g * (e.t - beta * e.x), x: g * (e.x - beta * e.t), y: e.y }
}

/// The same for an observer moving in any direction.
pub fn boost_along(e: Event, u: [f64; 2]) -> Event {
    let b2 = u[0] * u[0] + u[1] * u[1];
    if b2 == 0.0 {
        return e;
    }
    let g = gamma(b2.sqrt());
    let along = u[0] * e.x + u[1] * e.y;
    let k = (g - 1.0) * along / b2 - g * e.t;
    Event { t: g * (e.t - along), x: e.x + k * u[0], y: e.y + k * u[1] }
}

pub fn speed(v: [f64; 2]) -> f64 {
    v[0].hypot(v[1])
}

pub fn gamma(beta: f64) -> f64 {
    1.0 / (1.0 - beta * beta).sqrt()
}

/// Relativistic Doppler factor for recession at `beta`.
pub fn doppler(beta: f64) -> f64 {
    ((1.0 + beta) / (1.0 - beta)).sqrt()
}

/// A piecewise inertial path: position (`x0`, `y0`) at t = 0, then a list of (start time, velocity).
#[derive(Clone, Debug)]
pub struct Worldline {
    pub x0: f64,
    pub y0: f64,
    pub legs: Vec<(f64, [f64; 2])>,
    /// For a closed path that is flown again and again: the time for one round. Otherwise 0.
    pub round: f64,
}

impl Worldline {
    pub fn at_rest(x0: f64) -> Self {
        Self::along_x(x0, &[])
    }

    /// A path on the x axis.
    pub fn along_x(x0: f64, legs: &[(f64, f64)]) -> Self {
        Self { x0, y0: 0.0, legs: legs.iter().map(|&(t, v)| (t, [v, 0.0])).collect(), round: 0.0 }
    }

    /// Time since the current round began.
    pub fn phase(&self, t: f64) -> f64 {
        if self.round > 0.0 && t > 0.0 { t % self.round } else { t }
    }

    /// Calls `f(duration, velocity)` for each leg up to time `t` of one round.
    fn walk(&self, t: f64, mut f: impl FnMut(f64, [f64; 2])) {
        let mut from = 0.0;
        let mut v = [0.0; 2];
        for &(start, next) in &self.legs {
            if start >= t {
                break;
            }
            f(start - from, v);
            from = start;
            v = next;
        }
        f(t - from, v);
    }

    pub fn at(&self, t: f64) -> Event {
        let mut e = Event { t, x: self.x0, y: self.y0 };
        self.walk(self.phase(t), |d, v| {
            e.x += v[0] * d;
            e.y += v[1] * d;
        });
        e
    }

    /// Velocity just after time `t`.
    pub fn velocity(&self, t: f64) -> [f64; 2] {
        let t = self.phase(t);
        self.legs.iter().take_while(|l| l.0 <= t).last().map_or([0.0; 2], |l| l.1)
    }

    /// Forgets every plan from time `t` on and flies at velocity `v` instead.
    pub fn turn(&mut self, t: f64, v: [f64; 2]) {
        if self.round > 0.0 {
            let (one, round) = (std::mem::take(&mut self.legs), self.round);
            let rounds = (t / round) as usize + 1;
            self.legs = (0..rounds).flat_map(|k| one.iter().map(move |l| (l.0 + k as f64 * round, l.1))).collect();
            self.round = 0.0;
        }
        self.legs.retain(|l| l.0 < t);
        self.legs.push((t, v));
    }

    pub fn proper_time(&self, t: f64) -> f64 {
        let mut tau = 0.0;
        let rest = self.phase(t);
        if rest < t {
            self.walk(self.round, |d, v| tau += d / gamma(speed(v)));
            tau *= ((t - rest) / self.round).round();
        }
        self.walk(rest, |d, v| tau += d / gamma(speed(v)));
        tau
    }

    pub fn max_speed(&self) -> f64 {
        self.legs.iter().fold(0.0, |m, l| speed(l.1).max(m))
    }

    /// Time at which light emitted at `e` meets this path.
    pub fn light_arrival(&self, e: Event) -> f64 {
        let behind = |t: f64| t - e.t < self.at(t).distance(e);
        if !behind(e.t) {
            return e.t;
        }
        let (mut lo, mut hi) = (e.t, e.t + 1.0);
        while behind(hi) {
            lo = hi;
            hi = e.t + (hi - e.t) * 2.0;
        }
        bisect(&mut lo, &mut hi, behind);
        hi
    }
}

fn bisect(lo: &mut f64, hi: &mut f64, below: impl Fn(f64) -> bool) {
    for _ in 0..80 {
        let mid = 0.5 * (*lo + *hi);
        if below(mid) { *lo = mid } else { *hi = mid }
    }
}

/// A clock carried along a worldline. `rate` is 1 for an ideal clock.
#[derive(Clone, Debug)]
pub struct Clock {
    pub rate: f64,
}

impl Clock {
    pub fn read(&self, physics: Physics, w: &Worldline, t: f64) -> f64 {
        self.rate * if physics == Physics::Newtonian { t } else { w.proper_time(t) }
    }

    /// Lab time at which the clock will have advanced by `d` since lab time `t`.
    pub fn after(&self, physics: Physics, w: &Worldline, t: f64, d: f64) -> f64 {
        if physics == Physics::Newtonian {
            return t + d / self.rate;
        }
        let goal = self.read(physics, w, t) + d;
        let below = |u: f64| self.read(physics, w, u) < goal;
        let (mut lo, mut hi) = (t, t + d.max(1e-6) / self.rate);
        while below(hi) {
            lo = hi;
            hi = t + (hi - t) * 2.0;
        }
        bisect(&mut lo, &mut hi, below);
        hi
    }
}

/// SplitMix64: small, deterministic, and enough for a simulation.
#[derive(Clone, Debug)]
pub struct Rng(pub u64);

impl Rng {
    pub fn f64(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }
    pub fn range(&mut self, (lo, hi): (f64, f64)) -> f64 {
        lo + (hi - lo) * self.f64()
    }
}
