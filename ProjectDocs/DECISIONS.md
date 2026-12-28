# Decisions

Why things are built the way they are, not what they do (that's
[ARCHITECTURE.md](ARCHITECTURE.md)). Newest first.

---

## 2026-12-28 — Android: a native app instead of the website in a shell

- **Farzad wants native**, and the shell (below) felt like a website. The price: every screen exists
  twice, and a change to the app needs a new APK.
- **Flutter**, Android only for now; the same code could become an iPhone app. The server is unchanged:
  the app uses the same `/api` as the web app.
- **Same app ID and signing key**, and a higher version code, so it installs over the shell.
- **Playing on the device** is Android's own player: straight from the station, and through the server's
  `/api/listen` only when that fails. The picture goes to the media session as a bitmap, not as a file
  address, which the lock screen may not open.
- **`useProxyForRequestHeaders: false`** in `radio.dart` is needed: just_audio's own proxy breaks HLS
  stations such as Power FM.
- **Signing in** is Cloudflare's page in a browser view; the app sends its cookie with each request.
- **Checked in the emulator** against the dev copy: all screens on phone and tablet, adding a speaker,
  alarm, Power FM with the screen locked, back within 4 s after the connection returned, signing in with a stand-in.
  **Not checked:** the real sign-in, a real tablet, a car, giving Wi-Fi to a speaker in setup mode.

## 2026-12-27 — Android app: a Trusted Web Activity (replaced 2026-12-28)

- **Chrome's engine with the live site**, not a packed copy: web releases reach the app by themselves,
  and playing with the screen off, media controls and pictures come with Chrome.
- **Host and app ID stay out of git** (`android/twa.properties`, `.env`): the repo is public, and the
  ID is the address backwards. The server therefore has no default ID.
- **Checked in the emulator** (Android 16, dev copy): full screen when trusted; with or without the
  address bar, Power FM plays on with the screen off, and reconnects after a lost connection.
- **Not checked:** the Cloudflare login all the way through, a real phone, a car.
- **Tested** (2026-12-28, Samsung tablet): everything works, but it feels like a web app in a shell,
  not a native app. Farzad prefers native, so it was replaced (above).

## 2026-12-27 — 1.14.4: the car takes the picture when the player starts

**Findings** (Farzad, same car, plain Bluetooth): the first test showed no picture for all six ways.
The Spotify app shows every cover. YouTube Music in Safari shows it after **every page reload**, but
mostly not on the next song, though the phone itself does show it. So neither our app, nor live
radio, nor the picture is the cause.

**Explanation** (from WebKit's source, not proven): a reload makes iOS drop the page from its player
and register it again, with the picture there from the start. A new song only updates the player. The
first test never got that fresh start: it began with a title and no picture, and its "restart" only
paused, which keeps the page registered.

**Decision:** a second test tries a fresh start without a reload: a second player, muting for 0.5 s
or 2 s, and unloading for 2 s. The gentlest one that works goes into the app.

**Result** (2026-12-28): no picture in the car for all 15, while the iPhone's lock screen showed every
one. The control (A1, picture set before the sound starts) failed too, so the explanation above isn't
confirmed, and the test can't tell the five ways apart. Next: check in the same car whether the app
itself still shows a cover after closing and reopening it. If so, the test page differs from the app
in something that matters (its pictures, for one: 400 px letters instead of 600 px covers).

**Checked** (2026-12-28, 1.15.0): the app itself shows no cover in the car either, from the first
song on, also after closing and reopening. Spotify does, and the lock screen shows ours. For a normal
start and next song, today's code sends the same as 1.14.0, which did work, so our code alone doesn't
explain it. Untested so far: the app in a Safari tab instead of from its icon (YouTube Music worked in
Safari), and restarting the iPhone.

**Found** (2026-12-28, same car and iPhone, 1.15.0): in a **Safari or Chrome tab** the covers do reach
the car. Now and then one goes missing after a station change or while listening; reloading the page
brings it back every time. From the Home Screen icon none arrive. So the difference is how iOS runs a
Home Screen web app, not our code; why isn't known (no matching WebKit report found). Not tried yet:
an icon that opens Safari (iOS 26: *Add to Home Screen* with *Open as Web App* off).

## 2026-12-27 — 1.14.3: measure what the car accepts

The car is on **plain Bluetooth**, not CarPlay. What it showed: 1.14.0 title and picture, until a
reconnect; 1.14.1 the first picture after opening the app, not the next one; 1.14.2 none at all. So
the explanation under 1.14.2 below is wrong or incomplete.

**Decision:** stop guessing. Song pictures go back to the 1.14.0 way, and a temporary test page
(`static/cartest`, results at `/api/cartest`) tries six ways, three pictures each, in the car. The
first of three only sets the stage; the second and third count. Remove the page, its link and the
endpoint once the answer is in.

## 2026-12-27 — 1.14.2: picture before title

**Finding** (Farzad, in the car, on 1.14.1): on the next song the phone's picture changed, the car's
didn't; reopening the app fixed it until the song after. WebKit's `MediaSession` passes a new title on
at once, without a picture, and adds the picture when it has loaded, even from memory. So setting
both in one `MediaMetadata` (1.14.1) didn't send them together.

**Decision:** the new picture is set under the old title, and the title changes in place a second
later (`ART_LEAD`), which keeps the loaded picture. If the title is the same, a space at the end makes
it a change. For that second the old title has the new picture. That the car fetches the picture only
on a title change is inferred from what the car did.

## 2026-12-27 — 1.14.1: lock-screen picture

After a reconnect the car kept the song's title but lost its picture. Not reproduced on an iPhone;
the likely causes come from WebKit's source:

- `MediaMetadata` loads the picture **once**. If that fails (the signal is only just back), nothing
  retries, and our app didn't set it again until the next song. So the app loads it first and retries.
- iOS identifies the picture by its **address**, so sending the same one again may count as nothing
  new. Each time it gets a new `#n` ending, which doesn't cause another download.
- Title and picture go out **together** (waiting at most 2.5 s), as some cars may only fetch the
  picture when the title changes. That's an assumption, not something we measured.

## 2026-12-27 — 1.14.0: clear a preset button

- The firmware's `/removePreset` (`<preset id="6"></preset>`) works: checked on a Wireless Link
  Adapter, where it emptied only that slot. The app reads the presets again afterwards, to be sure.
- **Speaker first, then our file**, so a speaker that doesn't answer keeps its preset in both places.
- **A default from `PRESET_N_URL`** that was cleared is kept as `null` in `presets.json`; otherwise
  the next start would put it back.
- **A second tap instead of an undo:** a Spotify preset can't be put back by the app.

## 2026-12-27 — 1.13.0: "This phone" reconnects by itself

- **Only a station that has played** (or a phone that is offline) is retried. One that fails straight
  away gets the old "won't play" message, since trying again rarely helps.
- **What counts as dropped:** an audio error, the stream ending, or no progress for 10 s.
- **Two minutes**, then it stays paused: radio starting by itself much later would be a surprise.
  For the same reason, a pause by the phone itself (a call, headphones out) is never undone.
- **The silent track from 1.11.4** plays during the retries on iPhone, because iOS puts a locked page
  without sound to sleep. Whether that's enough with the screen locked needs a real iPhone.

## 2026-12-26 — 1.12.0: restart a speaker when it hangs

The nightly restart wasn't enough: on 2026-12-26 the home SoundTouch 20 hung 15 hours after one. It
answered 2 of 16 connection tries while its router answered all, and a restart cured it.

- **What counts as hung:** 6 bad checks of the last 10, one a minute, with either 4 slow answers
  (over 3 s; normal is 0.1-0.3 s) or at least two separate gaps. One long gap is an unplugged
  speaker or a power cut, which a restart can't help.
- **The router** (guessed as .1 in the speaker's network) is checked too. If it normally answers and
  now doesn't, the network or VPN is down and the checks don't count. A router that never answers
  is ignored, so then a flapping VPN could cause a needless restart; the limits keep that rare.
- **It restarts even if the speaker says it's playing**, because a hung one can say so for hours.
  The station isn't started again afterwards.
- **Limits** (one in 3 hours, three a day): a broken speaker shouldn't restart all day.

## 2026-12-26 — 1.11.5: Power group stations use the main playlist

Power FM stopped after 18-26 s on the iPhone, while speakers played it fine. The saved
`/<station>/256/chunks.m3u8` opens a new session on every refresh, and the session number is part
of each piece's name, so the same pieces keep changing names (49 times in 45 s; 0 times on
`/<station>/abr/playlist.m3u8`). The HLS standard forbids that and iPhones stop; ffmpeg, which
feeds the speakers and Android, doesn't mind. So `_MOVED` rewrites those addresses to the main
playlist. If another HLS station stops on iPhones only, compare its piece names between two
refreshes first.

## 2026-12-26 — 1.11.4: silence while paused, to keep the iPhone's lock screen

**Finding:** iOS gives the lock screen to another active player (an Apple TV remote) as soon as
a page's audio pauses. The page's lock-screen info and `playbackState` don't prevent that.

**Decision:** on iPhone and iPad, a silent looping track plays while the radio is paused. It
isn't muted, because WebKit leaves muted audio off the lock screen. It ends when the radio
plays again, on Stop, or after 10 minutes (battery, and other apps get the lock screen back).

**Cost:** for those 10 minutes the phone counts as playing audio.

**Outcome (2026-12-26):** it didn't work on the real iPhone. Farzad accepted the limit; the code stays
for now. Don't try again in the web app without new information about iOS.

## 2026-12-22 — Home Assistant reports the position, TouchingSounds decides

**Problem:** the radio should start when Farzad arrives and stop after he leaves, at two places.

**Decision:** one Home Assistant automation posts his position, the other people's and the zones' names to
`/api/presence`, on changes and every 5 minutes. All rules and settings are in `arrival.py`.

**Why:** the settings stay in the app, per speaker, next to the alarm code that already knows how
to start a station quietly with backups. Asking Home Assistant instead would have needed a
login token with full access to it on our side. The repeat makes a lost report harmless, and a
gap of over 20 minutes never starts a speaker, since the arrival may be hours old.

---

## 2026-12-13 — The phone's re-stream (`/api/listen`) serves saved stations only

**Problem:** *This phone* (1.8) needs the server to pass on `http://` stations (a secure
page may not play them) and HLS on Android. Unlike `/relay`, that endpoint must work
through Cloudflare, since the phone is often away from home.

**Decision:** `GET /api/listen` (and `GET /api/song`) only accept a URL that is a saved
station: in favorites, recent, or any speaker's presets. Playing a new station on the phone
saves it to Recent first (`POST /api/history`). `https://` stations play straight from the
station and never touch the server.

**Why:** an endpoint that fetches any URL with ffmpeg, reachable from the internet, is an
open proxy, even behind Cloudflare Access. Saved stations cover every real use, and the
save happens anyway when a station is played. Sharing the relay's ffmpeg pipeline
(`_mp3_stream`) keeps one way of re-streaming.

---

## 2026-12-12 — Power on/off only presses POWER when the state differs

**Decision:** `POST /api/power {on}` reads the speaker's source first and sends the POWER
key only if it isn't already in the wanted state (STANDBY or not).

**Why:** the firmware has only a POWER toggle. A plain toggle from the app would let a
double tap, or a second phone, switch the speaker straight back.

---

## 2026-11-05 — Speaker clocks: fixed-offset zones, checked by the server

**Problem:** the speakers' time-zone data is from before 2016. A SoundTouch 20 set to
`Europe/Istanbul` still applies the old rule (`EET-2EEST,M3.5.0/3,M10.5.0/4`), so from
late October to late March its clock is an hour behind. The rootfs zone files can't be
updated sensibly, and Bose's cloud no longer corrects anything.

**Decision:** the server compares the offset each speaker shows (`/clockTime`: UTC time
plus local time) with the real offset from Python's zone data, and only on a mismatch
sets `timezoneInfo` through `POST /clockDisplay` to the matching `Etc/GMT±N` zone, which
every speaker has. Checked every 15 minutes, on add, and when the zone changes. The zone
is `TS_TIME_ZONE`, else the phone that last opened the app, so it works without editing
the server's `.env`.

**Why:** a fixed offset can't be wrong because of stale rules, and the periodic check moves
it along where summer time still exists. A speaker that already shows the right time keeps
its own named zone. `userOffsetMinute` was rejected: on top of the old rule it would be an
hour ahead in summer. Half-hour zones (no `Etc/GMT` name) fall back to the zone's own name.
Cost: a phone abroad that opens the app moves the home speakers' clocks too; set
`TS_TIME_ZONE` to pin them.

---

## 2026-11-02 — `ProdRelease.bat` starts its own new version (release standard v2)

**Ask:** the release standard v2 shared by the author's projects; only the self-relaunch
applies here.

**Decision:** when step 2 changes `ProdRelease.bat`, the running temp copy copies the
new version to a new temp name and runs it in place (`call`), instead of stopping with
"run it again". The new version skips the `data\` backup, appends to the same
`deploy_log_*.txt`, and its exit code is passed on. If it sees the script change once
more, it stops with exit 2, nothing built (loop guard). The original pauses once at the
end when run by hand, never under the Telegram runner.

**Why:** one release instead of two runs (and two backups) whenever the script changes.
A fixed temp name would let the new version overwrite the copy that's still running, so
every copy gets a new name. Delayed expansion stays off: it would strip the `!` from
"Successful!", which the runner looks for. The hand-over (`--from-copy <root>` plus the
`PRODRELEASE_*` variables) is documented in the script header and must stay stable,
because an old copy starts the new version. Nothing here depends on what changed, so
there's no `.last_release_commit`.

---

## 2026-10-22 — 1.5.0: the speakers wizard

**Ask:** connect a speaker to Wi-Fi and to the server in a guided way a non-technical
person can follow. Setup mode differs per model and is hard even for technical users.

**Decision:** an in-app wizard that tries the easiest way in first (already on Wi-Fi →
cable → setup mode), then the same automatic takeover for all. Speakers move from
`BOSE_DEVICES` to `data/devices.json`, so adding one needs no release. Proposal and
mock-up: the "1.5 proposal: guided speaker setup" doc (2026-10-22).

**Why these parts:**
- **Port-8090 sweep, not mDNS/SSDP:** multicast doesn't cross Docker's bridge network
  or the WireGuard tunnel to the home network; a sweep of a /24 takes about 2–4 s.
- **The speaker scans for Wi-Fi, not the phone:** on a cable the server can ask the
  speaker for the networks it hears, so the user only picks one and types the password.
- **Console redirect for new speakers:** it needs no root shell and works on every
  firmware we've met (1.1.0). The root-shell route stays for a speaker whose own
  Spotify/Alexa logins are worth keeping.
- **Naming and presets while it restarts:** the restart takes about a minute; the user
  fills that time instead of waiting.
- **The phone hand-over is a top-level form post:** in setup mode the speaker sits at
  `http://192.0.2.1:8090`, which an https page can't `fetch`. A `text/plain` form can
  reach it, with the XML split across the field's name and value. Kept as *Try it*
  with Bose's app as the fallback until it's tried on an iPhone.
- **Button drawings per model as data:** each model's keys, as laid out on the device,
  are a short list of boxes, so a correction is a one-line change.

---

## 2026-10-21 — 1.3.0: songs from station feeds and ICY, read only while the app is open

**Ask:** show the song playing on the radio, with its cover.

**Findings:** the speaker reports only the station. Of the user's stations, only some
Icecast ones put a title in the stream (ICY); Radyo Voyage, Europa Plus, Детское радио
(101.ru) send empty titles, and the HLS ones (Power FM, Number One) none at all.
Power FM and Radyo Voyage do have now-playing feeds behind their own web players. Europa Plus's
was found on 2026-12-26: `meta.hostingradio.ru/emg/europaplus/history` (needs `date`, Moscow time).

**Decision:** per stream, a known station feed first, else ICY. Feeds are undocumented
endpoints of the stations' sites, so they may change; a failing feed just means no
song. Watchers run only while someone has the app open (started by `/api/status`,
stopped 45 s after the last poll), so an ICY read doesn't double the server's radio
traffic all night. Covers from Deezer (better hit rate than iTunes in a quick test),
iTunes as fallback, with a word-overlap check on artist and title. Audio fingerprinting
(Shazam-style) was not considered worth it.

---

## 2026-10-22 — 1.4.0: sharing a song via the share sheet, plus a WhatsApp button

**Ask:** tap the cover to enlarge it; share the picture and song via WhatsApp or the
phone's share feature.

**Decision:** the Web Share API with the cover as a file is the one way to send the
picture itself (WhatsApp's `wa.me` link takes text only), so *Share* is the main button.
The image is fetched (through `/api/art`) when the viewer opens, because iOS only
allows the share sheet straight from a tap, not after a download. A separate WhatsApp
button covers the common case in one tap, text only. The text carries a YouTube search
link (works for anyone, no account) rather than the app's address, which is private.
Search links rather than exact track links: the stations' feeds give no track IDs.

---

## 2026-10-21 — 1.3.0: alarms on the server, stored, in the phone's time zone

**Ask:** turn the speaker on at a set time. Added to 1.3.0 at the user's request.

**Findings:** the SoundTouch 20 has no alarm of its own we can use; selecting a source
or station wakes it from standby.

**Decision:** the server rings alarms, like the sleep timer, but stores them in
`data/alarms.json` (a release mustn't lose tomorrow's alarm). Each alarm keeps the
IANA time zone of the phone that set it, since the container runs on UTC and setting
`TZ` in docker-compose would tie it to one place. A 15 s clock rings anything due; up
to 5 min late still rings (a restart around the time), later is recorded as missed
rather than waking someone at 07:20. Start at volume 5 and rise over 90 s so the
previous volume never blasts. A station that hasn't started in 25 s falls back to the
device's presets (two at most). Outcomes are kept per alarm and the player flags a
failed one for 12 h, so a silent morning has an explanation.

---

## 2026-10-21 — 1.3.0: sleep timer on the server

**Decision:** the timer runs in the server, not the page, so it fires with the phone
locked. At the end: fade over 60 s, POWER (only if not in standby already), then the
volume back to where it was, so the next start isn't silent; if that wakes the speaker,
POWER again. Kept in memory only; a restart (release) cancels it, which is rare and
visible (the button stops showing the time left).

---

## 2026-10-19 — Office Bluetooth speaker: hardware, not software

**Ask:** play OfficeSounds' radio on a Bluetooth speaker in the office.

**Decision:** not done in software. SoundTouch devices are Bluetooth receivers only (no
transmit), and no setting or firmware command changes that. The way to do it is the
adapter's wired output into the speaker's AUX input, or into a Bluetooth transmitter.
Having the Office Server play to the speaker itself was set aside: it needs Bluetooth on
the server plus a separate player, and it bypasses the adapter. The user chose to leave
it for now.

---

## 2026-10-19 — 1.1.0: one app for several speakers, picker at the top

**Ask:** control the newly added Wireless Link Adapter too, from the same app, choosing
the device at the top (rather than a second copy of the app on another port).

**Decision:** a device registry (`BOSE_DEVICES`), a per-request "current device"
(context variable, set from the app's `X-TS-Device` header), and marge serving each
device its own account by account id / deviceID. Presets and the player are per device;
favorites, history and search are shared, since they're about stations, not speakers.

**Why not a second container:** two apps to open, two sets of favorites, two releases.
The context variable kept most of the speaker code unchanged: functions still say "the
speaker", and the request decides which one.

**Data layout:** the primary device keeps `data/` exactly as before (its Sources.xml
snapshot is the only copy of the Spotify login, so nothing gets moved); other devices
get `data/devices/<ip>/`. Keyed by IP because the IPs are reserved and listed in
`docker-compose.yml` anyway.

---

## 2026-10-19 — The adapter: console setup and a fresh source list

**Problem:** the Wireless Link Adapter (FW 26.0.1) has no `remote_services`, so our
root-shell method can't write `OverrideSdkPrivateCfg.xml` or snapshot Sources.xml. It
also still carries the previous owner's Bose account and linked Spotify/Amazon/Pandora
logins.

**Decision:** for devices marked `:fresh`, set the URLs through the port-17000 console
(`sys configuration` ×4, then `envswitch boseurls set` to persist, then `sys reboot`),
the method AfterTouch documents and field-tested on this adapter model. marge then
serves such a device AUX + internet radio only.

**Why:** it needs no root access and no third-party software on the device. Replacing
the source list is the point for a second-hand unit: the previous owner's accounts
aren't ours to keep. Factory-resetting instead was rejected: it would also unpair the
device's Bose account, and pairing a new one needs Bose's dead cloud. The adapter keeps
the previous owner's account *id*, which is just a number our marge answers
for.

---

## 2026-10-19 — 1.0.0: web app (PWA) rather than native apps

**Ask:** "build the application on other platforms", responsive for mobile, tablet and web.

**Decision:** one responsive web app, installable as an app (PWA) on Android, iOS,
Windows and macOS once it's served over https (the Cloudflare hostname). No native apps.

**Why:** the app is a remote control for one speaker; it needs no offline data, no
background audio and no device APIs that a browser lacks. A PWA gives a home-screen icon,
full-screen window and the same code everywhere, with deployment being the existing
`ProdRelease.bat`. Native apps would mean three codebases and app-store accounts for one
household. Revisit if a feature needs something browsers can't do (e.g. lock-screen media
controls for the speaker).

**Also:** still a single `index.html` with no framework or build step, like 0.5.x. It
keeps the Docker image and the release trivial; the UI is small enough that a framework
would add more than it saves.

---

## 2026-10-19 — Favorites and history on the server, not in the browser

**Decision:** `data/favorites.json` and `data/history.json`, served by `/api/favorites`
and `/api/history`.

**Why:** browser storage is per device and per browser. Favorites saved on a phone should
show up on the tablet and on the installed desktop app. The household is one user, so
there's no per-person split.

---

## 2026-10-19 — Station search via radio-browser.info, proxied by our server

**Decision:** `GET /api/search` calls radio-browser.info's public API (with mirror
fallback) and returns trimmed results.

**Why:** radio-browser is free, community-run, has no API key and lists 50,000+ stations
with direct stream URLs and logos. TuneIn's API is closed and its stream URLs are
short-lived. Going through our server keeps one place to switch mirrors, removes
duplicates, and sends a proper User-Agent as their API asks.

---

## 2026-10-19 — The internet-facing app hides speaker and diagnostic endpoints

**Problem:** the Cloudflare tunnel makes the app reachable from the internet. The same
app also serves the endpoints the speaker uses (marge, BMX, the ffmpeg relay) and
diagnostics that run shell commands on the speaker.

**Decision:** a middleware returns 404 for `/marge`, `/bmx`, `/relay`, `/api/diagnose*`,
`/api/test*` and the API docs when the request carries Cloudflare's `Cf-Connecting-Ip`
header. Authentication itself is done by **Cloudflare Access** in front of the hostname,
not by the app.

**Why:** the speaker only ever talks to the LAN address, so nothing legitimate needs
those paths from outside, and the relay would otherwise be an open ffmpeg proxy. Cloudflare
Access gives a proper login (email code, Google, …) for free, without building accounts,
passwords and sessions into a one-household app.

---

## 2026-10-19 — Presets: one source of truth in `data/presets.json`

**Decision:** presets saved from the app are written to the speaker (`/storePreset`) and
to `data/presets.json`. The `PRESET_N_URL` values in `docker-compose.yml` are only
defaults for slots that were never saved.

**Why:** three places read presets: the startup sync, the marge account the speaker
fetches at boot, and the button-press fallback. Before 1.0.0 they read the environment
only, so a preset changed in the app would have been undone by the next restart.

---

## 2026-10-19 — HTTPS/HLS stations through an ffmpeg relay

**Problem:** the firmware's TLS root certificates are expired, and it can't play HLS.
Some stations (e.g. Number One FM) only stream HLS over https.

**Decision:** `/relay?url=…` runs ffmpeg per listener and re-serves the stream as
plain-HTTP 128 kbps MP3. The station resolver hands the speaker the relay URL whenever
the stream is https or `.m3u8`; plain http streams stay direct.

**Why:** it makes every station playable without touching the speaker's certificate
store (read-only rootfs, and a firmware update would undo it). Cost: about 250 MB more
Docker image and some CPU per listener, which is fine for one speaker.

---

## 2026-10-18 — Our own marge stand-in instead of installing AfterTouch

**Problem:** with Bose's cloud gone, LOCAL_INTERNET_RADIO never registers (error 1005).
Two open-source projects (AfterTouch, STR) fix this.

**Decision:** emulate the needed marge endpoints in our own app (`app/marge.py`) and
redirect `margeServerUrl` via `/mnt/nv/OverrideSdkPrivateCfg.xml`, the same mechanism we
already used for `bmxRegistryUrl`.

**Why:** we already had the speaker access, the BMX stand-in, the web UI and the WireGuard
setup; the only missing piece was marge. Doing it ourselves kept everything in one
container we understand, with no third-party binary on the speaker. AfterTouch stays
documented as plan B in [AFTERTOUCH_INSTALL_PLAN.md](AFTERTOUCH_INSTALL_PLAN.md). The
Sources.xml snapshot gate (marge isn't redirected unless the speaker's original source
list was saved first) protects the Spotify login.
