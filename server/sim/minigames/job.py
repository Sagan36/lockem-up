def advance(game, role, mg, inputs):
    held = inputs.get(role, {}).get("held", ())
    game._work_tick(role, mg, "use" in held, "use" in inputs.get(role, {}).get("press", ()))


def press(game, role, mg, action):
    if mg["station_id"] == "harvest" and action in ("Triangle", "Circle"):
        mg["valve"] = int(action == "Circle")
    return True


def view(game, role, mg):
    job_id = mg["station_id"]
    job = game.catalog["jobs"][job_id]
    progress = game.economy_sys.job_progress[role]
    return {
        "kind": "job",
        "max_misses": game.catalog["work_rules"]["max_misses"],
        "assist": game.assist[role],
        "title": job["name"].upper(),
        "step": mg["step"],
        "station": job_id,
        "bed": mg["bed"],
        "valve": mg["valve"],
        "heat": mg["heat"],
        "tool": job.get("tool", ""),
        **{
            k: mg[k]
            for k in (
                "mode",
                "cursor",
                "center",
                "width",
                "speed",
                "progress",
                "cooldown",
                "result",
                "misses",
            )
        },
        "done": progress["done"] if progress["job_id"] == job_id else 0,
        "quota": job["quota"],
        "pay": job["pay_per_task"],
        "bonus": job["bonus"],
        "cost": job["energy_cost"],
        "feedback": mg["feedback"],
        "hint": (
            "1/2 válvula · E caudal"
            if job_id == "harvest"
            else {
                "strike": "E ou clique para golpear",
                "press": "Manter E ou rato e largar na faixa",
                "balance": "E ou rato para regular o caudal",
            }[mg["mode"]]
        )
        + "   F3 Ajuda   G Sair",
    }
