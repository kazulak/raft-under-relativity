//! Flat spacetime in one space dimension, with c = 1. Coordinates belong to one inertial "lab" frame.

/// A point in spacetime.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Event {
    pub t: f64,
    pub x: f64,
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
            Physics::Special => q.t - p.t >= (q.x - p.x).abs() - EPS,
        }
    }
}

/// Coordinates of `e` for an observer moving at velocity `beta`.
pub fn boost(e: Event, beta: f64) -> Event {
    let g = gamma(beta);
    Event { t: g * (e.t - beta * e.x), x: g * (e.x - beta * e.t) }
}

pub fn gamma(beta: f64) -> f64 {
    1.0 / (1.0 - beta * beta).sqrt()
}

/// Relativistic Doppler factor for recession at `beta`.
pub fn doppler(beta: f64) -> f64 {
    ((1.0 + beta) / (1.0 - beta)).sqrt()
}

/// A piecewise inertial path: position `x0` at t = 0, then a list of (start time, velocity).
#[derive(Clone, Debug)]
pub struct Worldline {
    pub x0: f64,
    pub legs: Vec<(f64, f64)>,
}

impl Worldline {
    pub fn at_rest(x0: f64) -> Self {
        Self { x0, legs: vec![] }
    }

    /// Calls `f(duration, velocity)` for each leg up to time `t`.
    fn walk(&self, t: f64, mut f: impl FnMut(f64, f64)) {
        let mut from = 0.0;
        let mut v = 0.0;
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

    pub fn x(&self, t: f64) -> f64 {
        let mut x = self.x0;
        self.walk(t, |d, v| x += v * d);
        x
    }

    pub fn at(&self, t: f64) -> Event {
        Event { t, x: self.x(t) }
    }

    pub fn proper_time(&self, t: f64) -> f64 {
        let mut tau = 0.0;
        self.walk(t, |d, v| tau += d / gamma(v));
        tau
    }

    pub fn max_speed(&self) -> f64 {
        self.legs.iter().fold(0.0, |m, l| l.1.abs().max(m))
    }

    /// Time at which light emitted at `e` meets this path.
    pub fn light_arrival(&self, e: Event) -> f64 {
        let behind = |t: f64| t - e.t < (self.x(t) - e.x).abs();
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
