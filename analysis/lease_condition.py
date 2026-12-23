"""Numerical check of the lease condition in Section 7 of the paper. No dependencies.

Setting: Minkowski spacetime, c = 1, ideal clocks. The leader L is inertial and at rest at
x = 0 in the coordinates used. It sends a heartbeat at A = (0, 0). A voter V receives it at B,
at or inside the future light cone of A, restarts its election timer, and may vote for a new
leader once its own clock has advanced by T, at event C. Any write by a new leader
completes at an event E that is causally after C; E = C is the worst case. L serves a lease
read, invoked at D, at its own proper time t_D < lease.

Claims tested, for ideal clocks (rho = 0):
  P1  Proposition 3 (1): if D has t_D < T, then C is never in the causal past of D (no causally stale read);
      holds for any timelike voter worldline between B and C.
  P2  Proposition 2: if t_D < T / k(beta), k = sqrt((1+beta)/(1-beta)), beta >= the voter's speed
      relative to L, then D is in the causal past of C.
  P3  Proposition 3 (2): for a voter receding radially at speed beta and light-speed
      heartbeat, every t_D in (T/k, T) makes C and D spacelike separated.

This is numerical evidence, not proof; the proofs are in the paper. Theorem 1 (linearizability of
whole histories) is NOT tested here. Written by an AI agent (Claude Code), 2026-12-23.
Every check has a failure control: the same decision code is run on a deliberately
wrong bound and must report violations. The program exits non-zero on any failure.
"""
import math
import random
import sys

EPS = 1e-9
N = 200_000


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


def sample(rng, beta_max, segments, radial=False):
    """Return (T, C). The voter's path from B is piecewise inertial with speeds <= beta_max."""
    T = 1.0
    u = random_unit(rng)
    d = rng.uniform(0, 5)
    queue = 0.0 if rng.random() < 0.5 else rng.uniform(0, 0.5)
    ev = [d + queue] + [d * a for a in u]
    for _ in range(segments):
        w = u if radial else random_unit(rng)
        s = beta_max * (rng.random() ** 0.3)
        g = 1 / math.sqrt(1 - s * s)
        tau = T / segments
        ev = [ev[0] + g * tau] + [ev[i + 1] + g * s * w[i] * tau for i in range(3)]
    return T, ev


def violations_p1(rng, lease):
    """Count causally stale reads (C in the causal past of D) for t_D < lease * T."""
    bad = 0
    for _ in range(N):
        T, C = sample(rng, 0.95, rng.randint(1, 4))
        D = (rng.random() * lease * T, 0.0, 0.0, 0.0)
        bad += causal(C, D, tol=-EPS)
    return bad


def violations_p2(rng, divisor):
    """Count reads with t_D < T / divisor(beta) that are NOT in the causal past of C."""
    bad = 0
    for _ in range(N):
        beta = rng.uniform(0, 0.95)
        T, C = sample(rng, beta, rng.randint(1, 4), radial=rng.random() < 0.5)
        D = (rng.random() * T / divisor(beta), 0.0, 0.0, 0.0)
        bad += not causal(D, C)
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

    check("P1 lease = T, causally stale reads", violations_p1(rng, 1.0), True)
    check("P1 with an unsafe lease = 4T must find stale reads", violations_p1(rng, 4.0), False)
    check("P2 lease = T/k, reads outside J-(C)", violations_p2(rng, k), True)
    check("P2 with no factor (lease = T) must fail", violations_p2(rng, lambda b: 1.0), False)
    check("P2 with gamma instead of k must fail",
          violations_p2(rng, lambda b: 1 / math.sqrt(1 - b * b)), False)
    check("P3 t_D in (T/k, T), pairs not spacelike",
          not_spacelike_p3(rng, lambda b: 1 / k(b), lambda b: 1.0), True)
    check("P3 with t_D in (0, T) must include causal pairs",
          not_spacelike_p3(rng, lambda b: 0.0, lambda b: 1.0), False)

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
