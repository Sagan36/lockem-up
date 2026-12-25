"""Two-ball drills and five-ball duels. Coordinates are in table pixels, velocity in pixels/second."""

from math import atan2, cos, degrees, dist, hypot, radians, sin
from random import uniform

POCKETS = [(x, y) for x in (0, 200, 400) for y in (0, 180)]


def rack(score=0, shots=0):
    return dict(
        score=score,
        shots=shots,
        stage="aim",
        angle=0,
        power=0.65,
        balls=[[80.0, 90.0], [240.0, 45.0 if not score else 135.0]],
        feedback="Duas bolas em quatro tacadas · 1 para apostar $5 · 2 Milo · 3 Eddie",
    )


def shot(action):
    if not isinstance(action, str) or len(action) > 12:
        return False
    parts = action.split(":")
    return (
        len(parts) == 3
        and parts[0] == "cue"
        and all(p.isascii() and p.isdecimal() for p in parts[1:])
        and int(parts[1]) < 3600
        and 1 <= int(parts[2]) <= 100
    )


def strike(m, action):
    if m["stage"] != "aim" or m.get("cpu"):
        return
    if shot(action):
        _, angle, power = action.split(":")
        m.update(angle=int(angle) / 10, power=int(power) / 100)
    elif action != "use":
        return
    a = radians(m["angle"])
    v = 680 * m["power"]
    m.update(
        stage="roll",
        velocity=[[cos(a) * v, sin(a) * v]] + [[0.0, 0.0] for _ in m["balls"][1:]],
        potted=0,
        touched=False,
        scratch=False,
        feedback="…",
    )


def tick(m, keys, dt):
    if m["stage"] == "aim":
        m["angle"] += (("right" in keys) - ("left" in keys)) * dt * (3 if "crouch" in keys else 30)
        m["power"] = min(
            1.0, max(0.05, m["power"] + (("up" in keys) - ("down" in keys)) * dt * 0.5)
        )
        return
    if m["stage"] == "think":
        m["wait"] -= dt
        if m["wait"] <= 0:
            _opponent(m)
        return
    balls, speeds = m["balls"], m["velocity"]
    for _ in range(8):
        for i, (p, v) in enumerate(zip(balls, speeds, strict=True)):
            if not p:
                continue
            for axis, limit in enumerate((400, 180)):
                p[axis] += v[axis] * dt / 8
                if any(dist(p, h) <= 14 for h in POCKETS):
                    if not m.get("duel"):
                        return "sink" if i else "scratch"
                    p.clear()
                    v[:] = [0.0, 0.0]
                    if i:
                        m["potted"] += 1
                    else:
                        m["scratch"] = True
                    break
                if p[axis] < 8 or p[axis] > limit - 8:
                    p[axis] = max(8, min(p[axis], limit - 8))
                    v[axis] *= -0.78
            drag = max(0, 1 - 245 * dt / 8 / max(0.001, hypot(*v)))
            v[0] *= drag
            v[1] *= drag
        for i, p in enumerate(balls):
            if not p:
                continue
            for j in range(i + 1, len(balls)):
                q = balls[j]
                if not q or not 0 < (d := dist(p, q)) <= 16:
                    continue
                n = [(b - a) / d for a, b in zip(p, q, strict=True)]
                impulse = max(
                    0, sum((a - b) * k for a, b, k in zip(speeds[i], speeds[j], n, strict=True))
                )
                if i == 0 and impulse:
                    m["touched"] = True
                for axis in range(2):
                    speeds[i][axis] -= impulse * n[axis]
                    speeds[j][axis] += impulse * n[axis]
    if not any(any(v) for v in speeds):
        return _turn(m) if m.get("duel") else "miss"


def duel(m, opponent="Milo"):
    m.update(
        duel=True,
        opponent=opponent,
        cpu=False,
        rival=0,
        balls=[
            [80.0, 90.0],
            [240.0, 45.0],
            [240.0, 135.0],
            [290.0, 90.0],
            [310.0, 80.0],
            [310.0, 100.0],
        ],
        feedback=f"{opponent} · vence aos 3 · falta dá ponto ao adversário",
    )


def _turn(m):
    foul = m["scratch"] or not m["touched"]
    own, other = ("rival", "score") if m["cpu"] else ("score", "rival")
    m[other if foul else own] += max(1, m["potted"]) if foul else m["potted"]
    m["shots"] += 1
    if max(m["score"], m["rival"]) >= 3:
        return "won" if m["score"] > m["rival"] else "lost"
    if foul:
        m["balls"][0] = next(
            [x, y]
            for x in range(80, 161, 20)
            for y in range(30, 151, 20)
            if all(not p or dist((x, y), p) > 18 for p in m["balls"][1:])
        )
    if foul or not m["potted"]:
        m["cpu"] = not m["cpu"]
    m.update(
        stage="think" if m["cpu"] else "aim",
        wait=1.2,
        feedback=("Falta · " if foul else "")
        + (m["opponent"] + " a apontar" if m["cpu"] else "A tua vez"),
    )


def _opponent(m):
    cue = m["balls"][0]
    options = []
    for ball in m["balls"][1:]:
        if not ball:
            continue
        for pocket in POCKETS:
            normal = [(b - a) / dist(ball, pocket) for a, b in zip(ball, pocket, strict=True)]
            aim = [b - 16 * n - c for b, n, c in zip(ball, normal, cue, strict=True)]
            alignment = sum(a * n for a, n in zip(aim, normal, strict=True)) / max(
                0.01, hypot(*aim)
            )
            options.append((alignment - 0.001 * dist(ball, pocket), aim))
    _, (dx, dy) = max(options)
    spread = 0.35 if m["opponent"] == "Slick Eddie" else 2.5
    m.update(
        cpu=False, stage="aim", angle=degrees(atan2(dy, dx)) + uniform(-spread, spread), power=0.83
    )
    strike(m, "use")
    m["cpu"] = True
