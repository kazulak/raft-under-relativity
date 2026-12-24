"""Numerical check of the lease condition in Appendix A of the paper. No dependencies.

Setting: Minkowski spacetime, c = 1, ideal clocks. The leader L sends a heartbeat at A, the
origin. A voter V receives it at B, at or inside the future light cone of A, restarts its election
timer, and may vote for a new leader once its own clock has advanced by T, at event C. Any write by
a new leader completes at an event E that is causally after C; E = C is the worst case. L serves a
lease read at D, at its own proper time t_D < lease after A. All worldlines are piecewise inertial.

Claims tested, for ideal clocks (rho = 0). Speeds are measured in one inertial frame; bL bounds the
leader's speed from A to D and bV the voter's from B to C. k(b) = sqrt((1+b)/(1-b)).
  Prop. 2      if t_D < T / (k(bL) k(bV)), then D is in the causal past of C.
  Prop. 3 (1)  if t_D < T sqrt(1 - bL^2), then C is never in the causal past of D (no read misses a
               write that a signal could have told it about), for any voter.
  Prop. 3 (2)  for an inertial leader, a voter receding radially at speed bV and a light-speed
               heartbeat, every t_D in (T/k(bV), T) makes C and D spacelike separated.
  Prop. 3 (3)  for a leader that flies out and back at speed bL and a voter at rest, every t_D above
               T sqrt(1 - bL^2), taken at the return, puts C in the causal past of D.

This is numerical evidence, not proof; the proofs are in the paper and in proofs/. Theorem 1
(linearizability of whole histories) and gravity are NOT tested here. Written by an AI agent
(Claude Code), 2026-12-23. Every check has a failure control: the same decision code is run on a
deliberately wrong bound and must report violations. The program exits non-zero on any failure.
"""
import math
import random
import sys

EPS = 1e-9
N = 100_000


def k(beta):
    return math.sqrt((1 + beta) / (1 - beta))


def causal(p, q, tol=EPS):
    """True if q is in the causal future of p (3+1 dimensions)."""
    dt = q[0] - p[0]
    dx = math.dist(q[1:], p[1:])
    return dt >= dx - tol


def random_unit(rng):
    while True:
        v = [rng.gauss(0, 1) for _ in range(3)]
        n = math.sqrt(sum(a * a for a in v))
        if n > 1e-12:
            return [a / n for a in v]


def travel(rng, start, tau, beta_max, segments, direction=None):
    """End of a piecewise inertial path of proper time tau with speeds <= beta_max."""
    ev = list(start)
    for _ in range(segments):
        w = direction or random_unit(rng)
        s = beta_max * (rng.random() ** 0.3)
        g = 1 / math.sqrt(1 - s * s)
        d = tau / segments
        ev = [ev[0] + g * d] + [ev[i + 1] + g * s * w[i] * d for i in range(3)]
    return ev


def receive(rng, near):
    """Return the event B and the direction from the leader to the voter."""
    u = random_unit(rng)
    d = 0.0 if near else rng.uniform(0, 5)
    queue = 0.0 if rng.random() < 0.5 else rng.uniform(0, 0.5)
    return [d + queue] + [d * a for a in u], u


ORIGIN = (0.0, 0.0, 0.0, 0.0)


def outside_past(rng, lease, moving):
    """Prop. 2: count reads with t_D < lease(bL, bV) * T that are NOT in the causal past of C."""
    bad = 0
    for _ in range(N):
        bv = rng.uniform(0, 0.95)
        bl = rng.uniform(0, 0.95) if moving else 0.0
        b, u = receive(rng, near=False)
        away = rng.random() < 0.5  # half of the runs are the hard case: straight apart
        c = travel(rng, b, 1.0, bv, rng.randint(1, 4), u if away else None)
        back = [-a for a in u] if away else None
        d = travel(rng, ORIGIN, rng.random() * lease(bl, bv), bl, rng.randint(1, 4), back)
        bad += not causal(d, c)
    return bad


def causally_stale(rng, lease, moving):
    """Prop. 3 (1): count reads with t_D < lease(bL) * T that have C in their causal past."""
    bad = 0
    for _ in range(N):
        bl = rng.uniform(0, 0.95) if moving else 0.0
        near = rng.random() < 0.5
        b, _ = receive(rng, near)
        c = travel(rng, b, 1.0, 0.0 if near else 0.95, rng.randint(1, 4))
        t_d = rng.random() ** 0.3 * lease(bl)
        if moving and rng.random() < 0.5:  # out and back, the hard case
            d = [t_d / math.sqrt(1 - bl * bl), 0.0, 0.0, 0.0]
        else:
            d = travel(rng, ORIGIN, t_d, bl, rng.randint(1, 4))
        bad += causal(c, d, tol=-EPS)
    return bad


def not_stale_on_return(rng, lo, hi):
    """Prop. 3 (3): voter at rest beside the leader's start, leader back at t_D in (lo, hi) * T."""
    bad = 0
    for _ in range(N):
        bl = rng.uniform(0.05, 0.95)
        g = 1 / math.sqrt(1 - bl * bl)
        t_d = lo(bl) + (hi(bl) - lo(bl)) * rng.uniform(0.001, 0.999)
        out = [t_d / 2 * g, t_d / 2 * g * bl, 0.0, 0.0]
        d = [out[0] + t_d / 2 * g, out[1] - t_d / 2 * g * bl, 0.0, 0.0]
        bad += not causal([1.0, 0.0, 0.0, 0.0], d, tol=0)
    return bad


def not_spacelike_p3(rng, lo, hi):
    """Receding voter, light-speed heartbeat, t_D in (lo, hi): count pairs that are not spacelike."""
    bad = 0
    for _ in range(N):
        beta = rng.uniform(0.01, 0.95)
        d = rng.uniform(0, 5)
        g = 1 / math.sqrt(1 - beta * beta)
        C = (d + g, d + g * beta, 0.0, 0.0)
        a, b = lo(beta), hi(beta)
        D = (a + (b - a) * rng.uniform(0.001, 0.999), 0.0, 0.0, 0.0)
        bad += causal(D, C, tol=0) or causal(C, D, tol=0)
    return bad


def main():
    rng = random.Random(20261223)
    ok = True

    def check(name, value, expect_zero):
        nonlocal ok
        good = (value == 0) if expect_zero else (value > 0)
        ok &= good
        role = "check  " if expect_zero else "control"
        print(f"{'PASS' if good else 'FAIL'} {role} {name}: {value} of {N}")

    def dil(b):
        return math.sqrt(1 - b * b)

    check("Prop. 2, inertial leader, lease T/k(bV)",
          outside_past(rng, lambda bl, bv: 1 / k(bv), False), True)
    check("  with no factor must fail", outside_past(rng, lambda bl, bv: 1.0, False), False)
    check("  with gamma instead of k must fail",
          outside_past(rng, lambda bl, bv: dil(bv), False), False)
    check("Prop. 2, accelerating leader, lease T/(k(bL) k(bV))",
          outside_past(rng, lambda bl, bv: 1 / (k(bl) * k(bv)), True), True)
    check("  without the leader's factor must fail",
          outside_past(rng, lambda bl, bv: 1 / k(bv), True), False)
    check("Prop. 3 (1), inertial leader, lease T", causally_stale(rng, lambda bl: 1.0, False), True)
    check("  with lease 1.05T must fail", causally_stale(rng, lambda bl: 1.05, False), False)
    check("Prop. 3 (1), accelerating leader, lease T/gamma(bL)",
          causally_stale(rng, dil, True), True)
    check("  with lease T must fail", causally_stale(rng, lambda bl: 1.0, True), False)
    check("Prop. 3 (2), t_D in (T/k, T), pairs not spacelike",
          not_spacelike_p3(rng, lambda b: 1 / k(b), lambda b: 1.0), True)
    check("  with t_D in (0, T) must fail",
          not_spacelike_p3(rng, lambda b: 0.0, lambda b: 1.0), False)
    check("Prop. 3 (3), returning leader, t_D in (T/gamma, T), reads not stale",
          not_stale_on_return(rng, dil, lambda b: 1.0), True)
    check("  with t_D in (0, T) must fail",
          not_stale_on_return(rng, lambda b: 0.0, lambda b: 1.0), False)

    print("\nExposed window W = T (1 - 1/k(beta)), and W/T:")
    for name, beta, T in (("LEO-LEO, head-on speeds", 5e-5, 10.0),
                          ("Earth orbital speed", 1e-4, 10.0),
                          ("Earth orbital speed", 1e-4, 3600.0)):
        f = 1 - 1 / k(beta)
        print(f"  {name}: beta = {beta:g}, T = {T:g} s, W = {T * f:.4g} s, W/T = {f:.4g}")

    # Free fall does not maximise proper time in curved spacetime: a leader on a circular
    # geodesic against a voter held static at the same radius (Schwarzschild), per orbit.
    GM, c, r = 3.986004418e14, 299792458.0, 7.0e6
    m = GM / (c * c * r)
    period = 2 * math.pi * math.sqrt(r ** 3 / GM)
    # sqrt(1-3m) - sqrt(1-2m), written without cancellation
    diff = -m / (math.sqrt(1 - 3 * m) + math.sqrt(1 - 2 * m))
    print(f"\nCircular geodesic at r = {r / 1e3:.0f} km, coordinate period {period:.0f} s:")
    print(f"  orbiting clock minus static clock per orbit = {period * diff * 1e6:.3f} microseconds")
    ok &= diff < 0
    print("\nALL CHECKS PASSED" if ok else "\nFAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
