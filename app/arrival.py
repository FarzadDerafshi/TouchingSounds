"""
arrival.py — play when you arrive, switch off when you leave (1.11).

Home Assistant knows where the owner's phone is; it reports that here
(POST /api/presence {place, others, zones}, LAN only) on every change and every
few minutes.  It decides nothing: all rules are here, per speaker, and the
app needs no Home Assistant login.  See ProjectDocs/HOME-ASSISTANT.md.

Each speaker has a location, one of Home Assistant's zones, and follows only
that one: arriving at the office never touches the speaker at home.  Without a
location nothing can be switched on.  Both switches are off by default.

Arriving (the owner only): the speaker's last radio station starts quietly
and rises to the set volume, with a fixed station and then the presets as
backup.  Not when the owner was away for less than AWAY_MIN (a phone that
loses its position for a moment), in the quiet hours, when somebody else was
there already, or when the speaker is playing.

Leaving: the speaker goes to standby once the place has been empty for
`leave_after` minutes: nobody Home Assistant tracks is there any more.  Once per departure, so a speaker
started from afar later on stays on.

A report after a gap longer than STALE (server or Home Assistant was down)
never starts a speaker: the arrival may have been hours ago.

State and settings live in TS_DATA_DIR/arrival.json.
"""

import asyncio
import json
import logging
import os
import time
import xml.etree.ElementTree as ET
from datetime import datetime
from zoneinfo import ZoneInfo

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

import app.alarm as alarm
import app.bose as bose
import app.clock as clock
import app.maintenance as maintenance
import app.sleep as sleep
from app.bose import BoseError

log = logging.getLogger("arrival")
router = APIRouter()

_FILE = os.path.join(os.getenv("TS_DATA_DIR", "data"), "arrival.json")

DEFAULT_ZONES = ["Home", "Office"]    # offered until Home Assistant sends its own
AWAY_MIN = 30 * 60       # shorter absences don't count as arriving
TOGETHER = 10 * 60       # others there for less than this arrived with the owner
STALE = 20 * 60          # reports come every 5 minutes; a longer gap is an outage
TICK = 15
TRIES = 5                # a speaker that doesn't answer (VPN, restarting)
TRY_GAP = 30
RAMP = 30                # seconds from quiet to the set volume

_DEFAULTS = {"on_arrive": False, "off_leave": False, "place": "", "volume": 20,
             "leave_after": 10, "quiet_from": "23:00", "quiet_to": "08:00", "tz": "",
             "station": None, "last": None}

_presence: dict = {}                    # {place, zones, at}
_places: dict[str, dict] = {}           # place → {left, empty, others_since, done: [hosts switched off]}
_speakers: dict[str, dict] = {}
_running: dict[str, asyncio.Task] = {}  # host → arriving or leaving
_task: asyncio.Task | None = None


# ── Storage ──────────────────────────────────────────────────────────────────

def _load() -> None:
    try:
        with open(_FILE, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    for target, key in ((_presence, "presence"), (_places, "places"), (_speakers, "speakers")):
        target.clear()
        target.update(data.get(key) or {})


def _save() -> None:
    os.makedirs(os.path.dirname(_FILE) or ".", exist_ok=True)
    with open(_FILE + ".tmp", "w", encoding="utf-8") as f:
        json.dump({"presence": _presence, "places": _places, "speakers": _speakers},
                  f, indent=2, ensure_ascii=False)
    os.replace(_FILE + ".tmp", _FILE)


def _get(h: str) -> dict:
    return {**_DEFAULTS, **_speakers.get(h, {})}


def _result(h: str, ok: bool, msg: str) -> None:
    log.info("Device %s: %s", h, msg)
    if h in _speakers:
        _speakers[h]["last"] = {"at": round(time.time()), "ok": ok, "msg": msg}
        _save()


# ── Where the owner is ───────────────────────────────────────────────────────

def report(place: str, others: list[str], zones: list[str]) -> None:
    """The owner is at `place`, the other people at `others`; `zones` are all places' names."""
    now = time.time()
    prev = dict(_presence)
    stale = not prev or now - prev["at"] > STALE
    _presence.update(place=place, at=now, zones=zones or prev.get("zones") or [])
    if place != prev.get("place"):
        log.info("Owner is at %r (was %r)", place, prev.get("place"))
    arrived = None
    known = {z.lower() for z in _presence["zones"]} | {_get(h)["place"] for h in _speakers} | {place}
    for p in known - {"", "not_home"}:
        new = p not in _places
        st = _places.setdefault(p, {"left": None, "empty": None, "others_since": None, "done": []})
        here, was = place == p, prev.get("place") == p
        if was and not here:
            st["left"] = prev["at"] if stale else now
        if p not in others:
            st["others_since"] = None
        elif not st["others_since"]:
            st["others_since"] = now
        if here or p in others:
            st["empty"], st["done"] = None, []
        elif not st["empty"]:
            # A place's first report says it's empty, not that anyone just left.
            st["empty"], st["done"] = now, list(_speakers) if new else []
        if here and not was and not stale and now - (st["left"] or 0) >= AWAY_MIN:
            arrived = p
    for h in list(_speakers):
        s = _get(h)
        doing = _running[h].get_name() if h in _running else ""
        if doing == ("leave" if place == s["place"] else "arrive"):
            _running[h].cancel()              # left again, or came back, meanwhile
        if arrived and arrived == s["place"] and s["on_arrive"] and bose.is_known_host(h):
            reason = _not_now(s, now)
            if reason:
                _result(h, True, f"You arrived; not started, {reason}")
            else:
                _start(h, "arrive", _arrive(h))
    _save()


def _not_now(s: dict, now: float) -> str:
    since = _places[s["place"]]["others_since"]
    if since and now - since > TOGETHER:
        return "somebody was there already"
    if quiet(s, now):
        return "quiet hours"
    return ""


def quiet(s: dict, at: float) -> bool:
    t = datetime.fromtimestamp(at, ZoneInfo(s["tz"] or clock.zone() or "UTC")).strftime("%H:%M")
    a, b = s["quiet_from"], s["quiet_to"]
    return a <= t < b if a <= b else t >= a or t < b


# ── Playing and switching off ────────────────────────────────────────────────

def _start(h: str, name: str, coro) -> None:
    old = _running.pop(h, None)
    if old:
        old.cancel()
    task = asyncio.create_task(coro, name=name)
    _running[h] = task
    task.add_done_callback(lambda t: _running.pop(h, None) if _running.get(h) is t else None)


async def last_station(h: str) -> dict | None:
    """The radio station speaker `h` played last, from its own list of recents."""
    with bose.use_device(h):
        root = ET.fromstring(await bose.recents())
    for r in sorted(root.iter("recent"), key=lambda r: int(r.get("utcTime") or 0), reverse=True):
        ci = r.find("contentItem")
        st = bose.decode_orion_location(ci.get("location", "")) if ci is not None else None
        if st and st.get("streamUrl"):
            return {"name": st.get("name") or ci.findtext("itemName", "") or "Radio",
                    "url": st["streamUrl"], "favicon": st.get("imageUrl", "")}
    return None


async def _when_reachable(h: str) -> ET.Element | None:
    """The speaker's now-playing, giving one that's restarting or offline some time."""
    for i in range(TRIES):
        if i:
            await asyncio.sleep(TRY_GAP)
        for _ in range(40):              # a restart takes 2-10 minutes: wait for it
            if not maintenance.view(h)["running"]:
                break
            await asyncio.sleep(TRY_GAP)
        with bose.use_device(h):
            try:
                return ET.fromstring(await bose.now_playing())
            except (BoseError, ET.ParseError):
                pass
    return None


async def _arrive(h: str) -> None:
    s = _get(h)
    try:
        np = await _when_reachable(h)
        if np is None:
            return _result(h, False, "You arrived, but the speaker didn't answer")
        if np.get("source") != "STANDBY" and np.findtext("playStatus", "") in ("PLAY_STATE", "BUFFERING_STATE"):
            return _result(h, True, "You arrived; it was playing already")
        try:
            last = await last_station(h)
        except (BoseError, ET.ParseError, ValueError):
            last = None
        stations = [x for x in (last, s["station"]) if x] or alarm.backups(h, "")[:1]
        if not stations:
            return _result(h, False, "You arrived, but there's no station to play yet")
        # The same quiet start, volume rise and fallbacks as an alarm.
        ring = {"id": f"arrival-{h}", "device": h, "station": stations[0], "backup": stations[1:],
                "volume": s["volume"], "ramp": RAMP}
        await alarm.ring(ring, time.time())
        ok, msg = ring["last"]["ok"], ring["last"]["msg"]
        if msg.startswith("Played"):
            msg = f"played {stations[0]['name']}{msg[len('Played'):]}"
        _result(h, ok, f"You arrived: {msg}")
    except Exception as exc:
        log.exception("Arrival on %s failed", h)
        _result(h, False, f"You arrived, but it failed: {exc}")


async def _leave(h: str) -> None:
    try:
        np = await _when_reachable(h)
        if np is None:
            return _result(h, False, "You left, but the speaker didn't answer")
        if np.get("source") == "STANDBY":
            return
        sleep.cancel(h)
        with bose.use_device(h):
            src = await bose.set_power(False)
        ok = src == "STANDBY"
        _result(h, ok, "Switched off after you left" if ok else "You left, but it didn't switch off")
    except Exception as exc:
        log.exception("Leaving on %s failed", h)
        _result(h, False, f"You left, but switching off failed: {exc}")


def _check_empty(now: float) -> None:
    for h in list(_speakers):
        s = _get(h)
        st = _places.get(s["place"])
        if s["off_leave"] and st and st["empty"] and h not in st["done"] and bose.is_known_host(h) \
                and now - st["empty"] >= s["leave_after"] * 60:
            st["done"].append(h)
            _save()
            _start(h, "leave", _leave(h))


async def _loop() -> None:
    while True:
        try:
            _check_empty(time.time())
        except Exception as exc:          # never let it stop for good
            log.error("Arrival check failed: %s", exc)
        await asyncio.sleep(TICK)


# ── For main.py / setup.py ───────────────────────────────────────────────────

def start() -> None:
    global _task
    _load()
    _task = asyncio.create_task(_loop())


async def stop_all() -> None:
    tasks = [t for t in [_task, *_running.values()] if t]
    for t in tasks:
        t.cancel()
    await asyncio.gather(*tasks, return_exceptions=True)
    _running.clear()


def forget(h: str) -> None:
    """Speaker `h` was removed from the app."""
    if h in _running:
        _running[h].cancel()
    if _speakers.pop(h, None) is not None:
        _save()


# ── API ──────────────────────────────────────────────────────────────────────

class PresenceBody(BaseModel):
    place: str                    # Home Assistant's state: home, not_home or a zone name
    others: list[str] = []        # the same for every other person
    zones: list[str] = []         # the zones' names, for the location setting


class ArrivalBody(BaseModel):
    on_arrive: bool | None = None
    off_leave: bool | None = None
    place: str | None = None
    volume: int | None = None
    leave_after: int | None = None
    quiet_from: str | None = None
    quiet_to: str | None = None
    tz: str | None = None
    station: dict | None = None   # backup {name, url, favicon}; {} = none


@router.post("/api/presence")
async def presence(body: PresenceBody):
    """From Home Assistant.  LAN only (main.py)."""
    place = body.place.strip().lower()
    if place in ("", "unknown", "unavailable", "none"):
        return {"ok": False, "detail": "ignored: position unknown"}
    report(place, [o.strip().lower() for o in body.others], [z.strip() for z in body.zones if z.strip()])
    return {"ok": True}


def places() -> list[dict]:
    """The locations a speaker can have: {id, name}."""
    return [{"id": z.lower(), "name": z} for z in _presence.get("zones") or DEFAULT_ZONES]


def view(h: str) -> dict:
    at = _presence.get("at")
    return {**_get(h), "running": h in _running, "places": places(),
            "presence": {"place": _presence["place"], "at": round(at),
                         "ok": time.time() - at <= STALE} if at else None}


@router.get("/api/arrival")
async def get_arrival():
    return view(bose.host())


@router.put("/api/arrival")
async def put_arrival(body: ArrivalBody):
    h = bose.host()
    new = body.model_dump(exclude_none=True)
    try:
        for k in ("quiet_from", "quiet_to"):
            if k in new:
                new[k] = datetime.strptime(new[k], "%H:%M").strftime("%H:%M")
        if "place" in new and new["place"] not in {p["id"] for p in places()}:
            raise ValueError("Unknown location")
        if (new.get("on_arrive") or new.get("off_leave")) and not (new.get("place") or _get(h)["place"]):
            raise ValueError("Choose the speaker's location first")
        if "tz" in new and not alarm.valid_zone(new["tz"]):
            raise ValueError("Unknown time zone")
        if "station" in new:
            st = new["station"]
            if st:
                if not st.get("url") or not st.get("name"):
                    raise ValueError("Pick a station")
                bose.validate_playable_url(st["url"])
                st = {"name": str(st["name"]), "url": str(st["url"]), "favicon": str(st.get("favicon") or "")}
            new["station"] = st or None
    except (ValueError, BoseError) as exc:
        raise HTTPException(400, detail=str(exc))
    if "volume" in new:
        new["volume"] = max(1, min(100, new["volume"]))
    if "leave_after" in new:
        new["leave_after"] = max(1, min(120, new["leave_after"]))
    was = _get(h)
    _speakers[h] = s = {**was, **new}
    if s["place"] in _places and s["off_leave"] and (not was["off_leave"] or s["place"] != was["place"]):
        # Turned on while the place is empty: that counts from the next departure.
        done = _places[s["place"]]["done"]
        if h not in done:
            done.append(h)
    _save()
    return view(h)


@router.post("/api/arrival/test")
async def test_arrival():
    """The app's "Try it": what arriving does, without the quiet hours and other checks."""
    h = bose.host()
    _speakers.setdefault(h, _get(h))
    _start(h, "test", _arrive(h))
    return view(h)
