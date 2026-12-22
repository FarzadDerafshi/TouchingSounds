"""
maintenance.py — restart a speaker from the app, and nightly if wanted (1.10).

The home SoundTouch 20 hangs after a day or two now and then (2026-12-13,
2026-12-14): every API call takes 3-15 s and stations say "service not
available" until it restarts.  Pulling the plug fixed it; this does the same
from the software.

Per speaker, off by default: "Restart every night" at a time of day (in the
time zone of the phone that set it, like alarms).  At that time the restart
waits while the speaker plays, a sleep timer runs or an alarm is due within
ALARM_GUARD, trying again every POSTPONE until WINDOW has passed; then it
skips that night and says so.  A speaker that answers slowly (the hang) is
restarted even if it says it's playing.  "Restart now" in the app skips all
those checks.

The restart itself, first that makes the speaker go away:
  1. `reboot` over the root shell (speakers with remote_services), or the
     console's `sys reboot` (port 17000, every speaker);
  2. if it's still up after DOWN_WAIT, the console's `sys reboot`;
  3. still up: `reboot -f` over the shell (skips the shutdown scripts).
Then it waits up to BACK_WAIT for /info (the 2026-12-14 boot took ~9 min),
checks the clock (clock.fix_time: the speaker sometimes boots into 2015) and
time zone, and keeps the outcome for the app.

Settings and the last outcome live in TS_DATA_DIR/maintenance.json.
"""

import asyncio
import contextlib
import json
import logging
import os
import time
import xml.etree.ElementTree as ET

import app.alarm as alarm
import app.bose as bose
import app.clock as clock
import app.sleep as sleep
from app.bose import BoseError

log = logging.getLogger("maintenance")

_DATA_DIR = os.getenv("TS_DATA_DIR", "data")
_FILE = os.path.join(_DATA_DIR, "maintenance.json")

DEFAULT_TIME = "04:00"
TICK = 30                 # seconds between schedule checks
POSTPONE = 20 * 60        # busy speaker: try again after this
WINDOW = 3 * 3600         # ... until this long after the set time, then skip the night
ALARM_GUARD = 30 * 60     # don't restart this close before an alarm
SLOW = 5.0                # a /now_playing slower than this counts as hung
DOWN_WAIT = 90            # seconds a restart command gets to take the speaker down
BACK_WAIT = 12 * 60       # seconds it gets to come back
SETTLE = 30               # after /info answers, before the clock check
CLOCK_WAIT = 150          # seconds the speaker gets to sync its own clock first

_settings: dict[str, dict] = {}       # host → {enabled, time, tz, next, retry, last}
_running: dict[str, asyncio.Task] = {}
_step: dict[str, str] = {}             # host → what a running restart is doing
_task: asyncio.Task | None = None


# ── Storage ──────────────────────────────────────────────────────────────────

def _load() -> dict[str, dict]:
    try:
        with open(_FILE, encoding="utf-8") as f:
            data = json.load(f)
        return {h: v for h, v in data.items() if isinstance(v, dict)} if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def _save() -> None:
    os.makedirs(_DATA_DIR, exist_ok=True)
    tmp = _FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(_settings, f, indent=2)
    os.replace(tmp, _FILE)


def _get(h: str) -> dict:
    return _settings.setdefault(h, {"enabled": False, "time": DEFAULT_TIME, "tz": "",
                                    "next": None, "retry": None, "last": None})


def _schedule(s: dict, after: float) -> None:
    s["retry"] = None
    s["next"] = alarm.next_time({"time": s["time"], "tz": s.get("tz") or clock.zone()}, after) \
        if s.get("enabled") else None


# ── The restart ──────────────────────────────────────────────────────────────

async def _answers() -> bool:
    try:
        await bose.info()
        return True
    except BoseError:
        return False


async def _reachable(h: str) -> bool:
    """Whether the speaker accepts a connection.  Not the same as answering: a
    hung speaker still accepts one, so a slow /info mustn't pass for a restart."""
    try:
        _, w = await asyncio.wait_for(asyncio.open_connection(h, int(bose._PORT)), 4)
    except (OSError, asyncio.TimeoutError):
        return False
    w.close()
    with contextlib.suppress(Exception):
        await w.wait_closed()
    return True


async def _goes_down(h: str, timeout: float) -> bool:
    ends = time.time() + timeout
    misses = 0
    while time.time() < ends:
        await asyncio.sleep(3)
        misses = 0 if await _reachable(h) else misses + 1
        if misses == 2:                  # one miss may be the network
            return True
    return False


async def _shell_cmd(h: str, cmd: str) -> bool:
    """Start `cmd` on the root shell in the background, so the shell answers first."""
    try:
        await bose._shell.exec(f"(trap '' HUP; sleep 2; {cmd}) >/dev/null 2>&1 &", timeout=10.0)
        return True
    except BoseError as exc:
        log.warning("Device %s: shell `%s` failed: %s", h, cmd, exc)
        return False
    finally:
        await bose._shell.close()


async def _console_reboot(h: str) -> bool:
    try:
        await bose._query_port17000(h, ["sys reboot"])
        return True
    except (BoseError, OSError, asyncio.TimeoutError) as exc:
        log.warning("Device %s: console `sys reboot` failed: %s", h, exc)
        return False


async def _take_down(h: str) -> str | None:
    """Make speaker `h` restart; returns how, or None if it stayed up."""
    shell = not bose.device(h).fresh
    attempts = []
    if shell:
        attempts.append(("reboot", lambda: _shell_cmd(h, "reboot")))
    attempts.append(("sys reboot", lambda: _console_reboot(h)))
    if shell:
        attempts.append(("reboot -f", lambda: _shell_cmd(h, "sync; reboot -f")))
    for how, run in attempts:
        log.info("Device %s: restarting (%s)", h, how)
        sent = await run()
        if await _goes_down(h, DOWN_WAIT if sent else 10):
            return how
        log.warning("Device %s: still up after %s", h, how)
    return None


async def _comes_back(timeout: float) -> bool:
    ends = time.time() + timeout
    while time.time() < ends:
        await asyncio.sleep(5)
        if await _answers():
            return True
    return False


async def _clock_after(h: str) -> str:
    """Give the speaker CLOCK_WAIT to sync its clock itself, then set it; then the zone."""
    ends = time.time() + CLOCK_WAIT
    state = "failed"
    while True:
        with contextlib.suppress(BoseError, ET.ParseError, ValueError):
            utc = clock.speaker_utc(await bose.clock_time())
            if abs(utc - time.time()) <= clock.DRIFT:
                state = "ok"
                break
        if time.time() >= ends:
            try:
                state = await clock.fix_time(h)
            except (BoseError, ET.ParseError, ValueError) as exc:
                log.warning("Device %s: clock fix failed: %s", h, exc)
            break
        await asyncio.sleep(15)
    await clock.check_and_keep(h)     # the time zone
    return state


async def _restart(h: str, why: str) -> None:
    s = _get(h)
    started = time.time()
    ok, msg = False, ""
    with bose.use_device(h):
        try:
            _step[h] = "restarting"
            if not (await _reachable(h) or await _reachable(h)):
                msg = "It's not reachable, so it couldn't be restarted. Check its power and Wi-Fi."
                return
            how = await _take_down(h)
            if how is None:
                msg = "It didn't restart. Unplug it for 10 seconds."
                return
            _step[h] = "starting"
            if not await _comes_back(BACK_WAIT):
                msg = f"It didn't come back within {BACK_WAIT // 60} minutes. Unplug it for 10 seconds."
                return
            _step[h] = "clock"
            await asyncio.sleep(SETTLE)
            t = await _clock_after(h)
            await bose.refresh_identity(h)
            took = round((time.time() - started) / 60, 1)
            ok = True
            msg = {"ok": "Restarted", "set": "Restarted; its clock was wrong and is set again",
                   "no-shell": "Restarted, but its clock is wrong and can't be set from here",
                   }.get(t, "Restarted, but setting its clock failed")
            log.info("Device %s: restarted (%s, %s) in %.1f min, clock %s", h, why, how, took, t)
        except asyncio.CancelledError:
            msg = "Interrupted: the server stopped during the restart"
            raise
        except Exception as exc:
            log.error("Device %s: restart failed: %s", h, exc)
            msg = f"Failed: {exc}"
        finally:
            if not ok:
                log.warning("Device %s: restart (%s): %s", h, why, msg)
            s["last"] = {"at": round(started), "ok": ok, "msg": msg, "why": why,
                         "took": round(time.time() - started)}
            _step.pop(h, None)
            _running.pop(h, None)
            _save()


def _start_restart(h: str, why: str) -> None:
    if h not in _running:
        _running[h] = asyncio.create_task(_restart(h, why))


# ── Night schedule ───────────────────────────────────────────────────────────

async def _busy(h: str) -> str:
    """Why speaker `h` shouldn't restart now ("" = go ahead)."""
    summ = alarm.summary(h) or {}
    if summ.get("ringing"):
        return "an alarm was playing"
    nxt = summ.get("next")
    if nxt and nxt["at"] - time.time() < ALARM_GUARD:
        return "an alarm was due"
    if sleep.state(h):
        return "a sleep timer was running"
    with bose.use_device(h):
        t0 = time.monotonic()
        try:
            np = ET.fromstring(await bose.now_playing())
        except (BoseError, ET.ParseError):
            return ""                         # not answering: that's what the restart is for
        if time.monotonic() - t0 > SLOW:
            return ""                         # answering slowly: the hang, restart anyway
    if np.get("source", "STANDBY") != "STANDBY" and \
            np.findtext("playStatus", "") in ("PLAY_STATE", "BUFFERING_STATE"):
        return "it was playing"
    return ""


async def _due(h: str, s: dict, now: float) -> None:
    if now - (s.get("retry") or s["next"]) > WINDOW:
        log.warning("Device %s: nightly restart missed (server was off)", h)
        s["last"] = {"at": round(s["next"]), "ok": False, "msg": "Missed: the server was off",
                     "why": "night", "took": 0}
        _schedule(s, now)
        return
    reason = await _busy(h)
    if not reason:
        log.info("Device %s: nightly restart", h)
        _schedule(s, now)
        _start_restart(h, "night")
        return
    if now + POSTPONE - s["next"] <= WINDOW:
        log.info("Device %s: nightly restart postponed, %s", h, reason)
        s["retry"] = now + POSTPONE
    else:
        log.info("Device %s: nightly restart skipped, %s", h, reason)
        s["last"] = {"at": round(now), "ok": False, "msg": f"Skipped tonight: {reason}",
                     "why": "night", "took": 0}
        _schedule(s, now)


async def _loop() -> None:
    while True:
        try:
            now = time.time()
            for h, s in list(_settings.items()):
                if not bose.is_known_host(h) or not s.get("enabled") or not s.get("next") \
                        or h in _running:
                    continue
                if s["next"] <= now and (s.get("retry") or 0) <= now:
                    await _due(h, s, now)
                    _save()
        except Exception as exc:          # never let the schedule stop for good
            log.error("Maintenance check failed: %s", exc)
        await asyncio.sleep(TICK)


# ── API for main.py / setup.py ───────────────────────────────────────────────

def start() -> None:
    global _task
    _settings.clear()
    _settings.update(_load())
    now = time.time()
    for s in _settings.values():
        # A night that's due or was missed while the server was down stays, so
        # the loop runs or reports it; otherwise recompute (zone rules).
        if not (s.get("enabled") and s.get("next") and s["next"] <= now):
            _schedule(s, now)
    _save()
    _task = asyncio.create_task(_loop())
    on = [h for h, s in _settings.items() if s.get("enabled")]
    log.info("Nightly restart: %s", ", ".join(f"{h} at {_settings[h]['time']}" for h in on) or "off")


async def stop_all() -> None:
    tasks = [t for t in [_task, *_running.values()] if t]
    for t in tasks:
        t.cancel()
    await asyncio.gather(*tasks, return_exceptions=True)
    _running.clear()
    _step.clear()


def view(h: str) -> dict:
    s = _get(h)
    return {"enabled": bool(s.get("enabled")), "time": s.get("time", DEFAULT_TIME),
            "tz": s.get("tz") or clock.zone(), "next": s.get("retry") or s.get("next"),
            "last": s.get("last"), "running": h in _running, "step": _step.get(h, ""),
            "can_set_clock": not bose.device(h).fresh}


def update(h: str, data: dict) -> dict:
    s = _get(h)
    if "time" in data:
        t = str(data["time"])
        try:
            hh, mm = (int(x) for x in t.split(":"))
            assert 0 <= hh < 24 and 0 <= mm < 60
        except (ValueError, AssertionError):
            raise ValueError("Time must be HH:MM")
        s["time"] = f"{hh:02d}:{mm:02d}"
    if data.get("tz"):
        if not alarm.valid_zone(data["tz"]):
            raise ValueError(f"Unknown time zone {data['tz']!r}")
        s["tz"] = data["tz"]
    if "enabled" in data:
        s["enabled"] = bool(data["enabled"])
    _schedule(s, time.time())
    _save()
    log.info("Device %s: nightly restart %s", h, f"at {s['time']} ({s['tz']})" if s["enabled"] else "off")
    return view(h)


def restart_now(h: str) -> dict:
    """The app's "Restart now": no busy checks."""
    _start_restart(h, "app")
    return view(h)


def forget(h: str) -> None:
    """Speaker `h` was removed from the app."""
    t = _running.pop(h, None)
    if t:
        t.cancel()
    if _settings.pop(h, None) is not None:
        _save()
