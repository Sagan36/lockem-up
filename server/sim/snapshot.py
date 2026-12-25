"""Per-role network snapshot serializer."""

import math

from . import foundations
from .protocol import HZ, NAV, SMUG
from .rules import (
    BLACKOUT_FOV_DEG,
    FOCUS_READY_TICKS,
    GAME,
    HEAT_LABELS,
    REUNION_HOLD_TICKS,
    TRAY_ALIBI_TICKS,
    VOICE_RANGE_2D,
)


def _rpos(pos):
    return (round(pos[0], 3), round(pos[1], 3))


class Snapshot:
    def effort(self, role):
        mg = self.minigames[role] or {}
        if mg.get("station_id") in ("gym", "kitchen", "workshop") and "cursor" in mg:
            return round(mg["cursor"], 3)
        if mg.get("station_id") == "mining":
            return round(math.sin(min(1.0, mg["cooldown"] / 0.32) * math.pi), 3)
        if mg.get("kind") == "boat_pressure":
            return round(mg["pressure"], 3)
        return -1

    def activity_pose(self, role):
        if self.bulky[role]:
            return "carry"
        if role in self.sleeping:
            return "sleeping"
        if self.tunnel_digger == role or self.ticks < self.swing_until[role]:
            return "mining"
        activity = self.minigames[role] or {}
        if activity.get("kind") in ("job", "gym"):
            return activity["station_id"]
        if self.tray_cover_ticks[role] > TRAY_ALIBI_TICKS - 2 * HZ:
            return "eating"
        return activity.get("kind", "")

    def _hud_access(self, role, player, hud):
        dialogue = self.active_dialogue[role]
        hud["dialogue"] = (
            {
                **{k: v for k, v in dialogue.items() if k != "ticks"},
                "ttl": round(dialogue["ticks"] / HZ, 2),
            }
            if dialogue
            else {}
        )
        if role == NAV:
            hud["clue"] = " → ".join(self.clue_sequence) if self.tattoo_open else ""
        else:
            hud.update(panel=self.panel, near_panel=self.near_panel())
        if self.reunited:
            if mark := self.near_access(player.pos):
                hud["access"] = self.doors[mark]["id"]
            if inspection := self.near_inspection(player.pos):
                hud["inspection"] = inspection
                hud["reading"] = self.reading.get(role) == inspection

    def _hud(self, role, player, tile, phase):
        inv_view, hotbar_view = self.inv_sys.build_view(role)
        vitals_view, stats_view = self.vitals_sys.view(role)
        hud = {
            "in_cell": tile == ".",
            "near_door": self.near_starting_door(role),
            "signal_menu": player.signal_menu,
            "pipe_connected": self.pipe_connected(),
            "received": player.received,
            "feedback": player.feedback,
            "crouching": self.crouching[role],
            "focusing": role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS,
            "inventory": inv_view,
            "selected_slot": hotbar_view["selected"],
            "hotbar": hotbar_view,
            "bulky": self.items[self.bulky[role]]["name"] if self.bulky[role] else "",
            "masked": self.is_masked(player.pos),
            "frisked": self.is_being_frisked(role),
            "strength": round(self.strength_ticks[role] / HZ, 1),
            "meal_alibi": round(self.tray_cover_ticks[role] / HZ, 1),
            "favors": self.favors[role],
            "vitals": vitals_view,
            "stats": stats_view,
            "prompt": self.context_prompt(role, phase),
            "objective": self.objective(role),
            "panel_repaired": self.panel_repaired,
            "panel_progress": self.panel_progress,
            "panel_length": len(self.clue_sequence),
            "panel_entered": list(self.panel_entered),
            "clue_sequence": list(self.clue_sequence) if role == NAV and self.tattoo_open else [],
            "reunion_ready": self.reunion_ready(),
            "reunion_hold": round(min(1.0, self.reunion_hold_ticks / REUNION_HOLD_TICKS), 3),
        }
        self._hud_access(role, player, hud)
        return hud

    def _population(self, role):
        visible_prisoners = {npc.id: _rpos(npc.pos) for npc in self.npcs if npc.cell_bound}
        npc_list = [
            {
                "id": npc.id,
                "name": npc.name,
                "archetype": npc.archetype,
                "pos": _rpos(npc.pos),
                "dir": (round(npc.dir_x, 3), round(npc.dir_z, 3)),
                "state": npc.state,
                "speech": npc.speech if npc.speech_ticks > 0 else "",
                "speech_ttl": round(npc.speech_ticks / HZ, 2),
                "can_talk": self.can_talk(role, npc),
            }
            for npc in self.npcs
        ]
        return visible_prisoners, npc_list

    def _patrols(self, role, blackout_on):
        focus_ready = role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS
        visible_guards = {}
        for guard in self.guards:
            gview = {
                "name": guard.name,
                "pos": _rpos(guard.pos),
                "dir": (round(guard.dir_x, 3), round(guard.dir_z, 3)),
                "state": guard.state,
                "suspicion": round(guard.suspicion, 2),
                "vision_range": round(guard.vision_range * (0.84 if blackout_on else 1.0), 2),
                "fov_deg": BLACKOUT_FOV_DEG if blackout_on else guard.fov_deg,
                "flashlight": blackout_on,
                "radioing": guard.radio_ticks > 0,
            }
            if focus_ready:
                chasing = guard.state in ("curious", "investigating") and guard.target is not None
                gview["patrol_preview"] = {
                    "next": _rpos(guard.target if chasing else guard.waypoints[guard.wp_index]),
                    "chasing": chasing,
                    "pause_left": round(guard.pause_ticks / HZ, 1),
                }
            visible_guards[guard.id] = gview
        return visible_guards

    def _world_items_and_storage(self):
        return {
            "items": [
                {
                    "id": item["id"],
                    "item_id": item.get("item_id", item["id"]),
                    "name": item["name"],
                    "category": item["category"],
                    "pos": _rpos(item["position"]),
                }
                for item in self.items.values()
                if item["state"] == "world"
            ],
            "stashes": [
                {
                    "id": s["id"],
                    "name": s["name"],
                    "pos": s["position"],
                    "items": [self.items[iid]["name"] for iid in s["items"]],
                }
                for s in self.stashes.values()
            ],
            "pass_throughs": [
                {
                    "id": pt["id"],
                    "name": pt["name"],
                    "pos": pt["position"],
                    "item_id": pt["item"],
                    "item": self.items[pt["item"]]["name"] if pt["item"] else "",
                }
                for pt in self.pass_throughs.values()
            ],
        }

    def _objects(self, _role, _player):
        return {
            **self._world_items_and_storage(),
            "distractors": [
                {
                    "id": d["id"],
                    "name": d["name"],
                    "pos": d["position"],
                    "radius": d["radius"],
                    "active": d["active_ticks"] > 0,
                    "cooldown": round(d["cd_ticks"] / HZ, 1),
                }
                for d in self.distractors.values()
            ],
            "ambient_masks": [
                {
                    "id": m["id"],
                    "name": m["name"],
                    "pos": m["position"],
                    "radius": m["radius"],
                    "active": self.ambient_mask_active(m),
                }
                for m in self.ambient_masks
            ],
            "noises": [
                {
                    "pos": _rpos(n["pos"]),
                    "radius": round(n["radius"], 2),
                    "kind": n["kind"],
                    "masked": n["masked"],
                    "alpha": round(n["ttl"] / n["max_ttl"], 2),
                }
                for n in self.noises
            ],
        }

    def _partner(self, role, player, result):
        other = SMUG if role == NAV else NAV
        other_player = self.players[other]
        clarity, p_dist = self.voice_clarity(role, other)
        result["partner_in_sight"] = self.partner_visible()
        if result["partner_in_sight"] or (
            self.reunited and self.can_see(player.pos, other_player.pos)
        ):
            result["partner"] = _rpos(other_player.pos)
            result["partner_pose"] = self.activity_pose(other)
            result["partner_effort"] = self.effort(other)
        result["exchange"] = self.exchange_view(role, other, result["partner_in_sight"])
        result["partner_info"] = {
            "role": other,
            "sector": self.sectors.get(self.tile_at(other_player.pos), "cell_block"),
            "inventory": [
                {
                    "id": iid,
                    "name": self.items[iid]["name"],
                    "category": self.items[iid]["category"],
                }
                for iid in self.inventory[other]
            ],
            "bulky": self.items[self.bulky[other]]["name"] if self.bulky[other] else "",
            "crouching": self.crouching[other],
            "talking": self.speaking[other],
            "strength": round(self.strength_ticks[other] / HZ, 1),
            "favors": self.favors[other],
        }
        result["voice"] = {
            "range": VOICE_RANGE_2D,
            "distance": round(p_dist, 1),
            "in_range": p_dist < VOICE_RANGE_2D,
            "clarity": round(clarity, 2),
            "talking": self.speaking[role],
            "partner_talking": self.speaking[other],
            "guard_risk": self.voice_guard_risk(role),
        }

    def _security_view(self, blackout_on):
        return {
            "cameras": [
                {
                    "id": cam.id,
                    "name": cam.name,
                    "kind": cam.kind,
                    "pos": cam.pos,
                    "dir": (round(cam.dir_x, 3), round(cam.dir_z, 3)),
                    "range": cam.range,
                    "fov_deg": cam.fov_deg,
                    "powered": not blackout_on,
                    "alert": round(cam.alert, 2),
                }
                for cam in self.cameras
            ],
            "power": (
                {
                    "pos": self.power_station["position"],
                    "blackout": blackout_on,
                    "remaining": round(self.blackout_ticks / HZ, 1),
                    "cooldown": round(self.power_cd_ticks / HZ, 1),
                }
                if self.power_station
                else {}
            ),
            "heat": {
                "level": self.heat_level(),
                "value": round(self.heat, 2),
                "label": HEAT_LABELS[self.heat_level()],
            },
            "camera_alarms": self.camera_alarms,
            "radio_dispatches": self.radio_dispatches,
        }

    def _routine_and_life(self, role, phase, remaining, access):
        return {
            "routine": {
                "phase": phase,
                "remaining": round(remaining, 1),
                "access": access,
                "clock": self.prison_clock(),
                "following": role in self.follow,
                "absent": role in self.absent,
                "delivery": self.delivery(),
                "shift": self.shift[role],
                "emergency": max(0, (self.emergency_until - self.ticks) // HZ),
                "alert": max(0, (self.alert_until.get(self.sector_of(role), 0) - self.ticks) // HZ),
                "permit": max(0, (self.permits[role] - self.ticks) // HZ),
            },
            "life": {
                "warning": self.life.alert(self, role),
                "strikes": self.life.strikes[role],
                "shift": self.life.shift,
                "impound": len(self.impound[role]),
                "linen": max(0, (self.linen[role] - self.ticks) // HZ),
                "reputation": self.economy_sys.get_opinion(role, "hustler_1"),
                "clues": sorted(self.clues[role]),
                "logbook": self.logbook[-1:],
            },
        }

    def _escapes_view(self, result):
        if self.tunnel:
            result["tunnel"] = {
                "entry": self.tunnel["entry"],
                "exit": self.tunnel["exit"],
                "stage": self.tunnel_stage,
                "stages": self.tunnel["stages"],
                "progress": round(self.tunnel_stage_progress, 3),
                "open": self.tunnel_open,
                "covered": self.tunnel_covered,
                "digging": bool(self.tunnel_digger),
                "digger": self.tunnel_digger,
                "mode": self.tunnel_mode,
                "ready": list(self.tunnel_ready),
            }
        if self.boat:
            result["boat"] = {
                "hull_station": self.boat["hull_station"],
                "test_station": self.boat["test_station"],
                "board_pos": self.boat["board_pos"],
                "timber_delivered": self.boat_timber_delivered,
                "slot": self.boat_slot,
                "positions": self.boat["positions"],
                "test_result": self.boat_test_result,
                "repaired": self.boat_repaired,
                "boarded": sorted(self.boat_boarded),
            }

    def _shared_snapshot(self, blackout_on):
        key = (
            self.ticks,
            blackout_on,
            self.guards_disabled,
            self.doors_override,
            self.reunited,
            self.captures,
            self.brawl_active_ticks,
            len(self.noises),
            len(self.events),
            self.effective_doors(),
        )
        if getattr(self, "_shared_view_key", None) == key:
            return self._shared_view_cache
        shared = {
            "guards_disabled": self.guards_disabled,
            "doors_override": self.doors_override,
            "game": GAME,
            "map_version": self.map_version,
            "mode": self.mode,
            "victory": self.victory,
            "activities": self._static_activities,
            "brawl": (
                {
                    "active": self.brawl_active_ticks > 0,
                    "remaining": round(self.brawl_active_ticks / HZ, 1),
                    "pos": self.brawl_spec["position"],
                }
                if self.brawl_spec
                else {}
            ),
            **self._security_view(blackout_on),
            **self._objects(None, None),
            "doors": sorted(self.effective_doors()),
            "reunited": self.reunited,
            "captures": self.captures,
            "events": [
                {"text": e["text"], "level": e["level"]}
                for e in self.events
                if self.ticks - e["tick"] < 8 * HZ
            ],
        }
        self._escapes_view(shared)
        self._shared_view_key = key
        self._shared_view_cache = shared
        return shared

    def view(self, role):
        player = self.players[role]
        tile = self.tile_at(player.pos)
        phase, remaining = self.routine_state()
        access = self.sector_access(role, phase)
        blackout_on = self.blackout_ticks > 0
        visible_prisoners, npc_list = self._population(role)
        result = {
            **self._shared_snapshot(blackout_on),
            "pose": self.activity_pose(role),
            "effort": self.effort(role),
            "role": role,
            "position": _rpos(player.pos),
            "prisoners": visible_prisoners,
            "npcs": npc_list,
            "guards": self._patrols(role, blackout_on),
            "footprints": [
                (round(x, 2), round(z, 2), round(1 - (self.ticks - t) / (5 * HZ), 2))
                for x, z, t in self.footprints
                if self.ticks - t < 5 * HZ and math.dist(player.pos, (x, z)) < 12
            ],
            **self._routine_and_life(role, phase, remaining, access),
            "foundations": foundations.snapshot(self) if self.underground(role) else {},
            "pipe": self.pipe_message[role] if self.signal_until[role] > self.ticks else "",
            "layer": -1 if self.underground(role) else 1,
            "hud": self._hud(role, player, tile, phase),
            "sector": self.sectors.get(tile, "cell_block"),
        }
        if mg_view := self.minigame_view(role):
            result["minigame"] = mg_view
        self._partner(role, player, result)
        return result
