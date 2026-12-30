# Roadmap

## Inbox - ideas from Farzad

_Move each item into Next / Later when you take it on._

- **2026-12-30: Notifications and an activity log, like Mira Home's** (Farzad; not now, look at it later).
  So that what the app does by itself is recorded, can be checked afterwards, and reaches the user.
  - **Log:** a history in the app of what happened, when and on which speaker. First case: *Restart
    when it hangs* fixing a speaker. Today only the last restart per speaker is kept, so older
    ones are lost.
  - **Notifications:** a bell with an unread count, and per kind a switch for phone and for email.
  - **Kinds to propose** (Farzad picks before building): speaker restarted by itself, restart failed,
    speaker offline and back, nightly restart missed or skipped, alarm didn't play, arrival or
    departure didn't work, new version.
  - **How:** Mira AI Department `ProjectDocs/NOTIFICATIONS-AND-UPDATES-STANDARD.md`, part B with "B+",
    the bell and history. To solve first: the app has no user accounts and no mail sending, the
    native Android app would need Firebase, and an iPhone only gets notifications in the Home Screen
    web app, while the car pictures need the icon that opens Safari.

- **2026-12-27: "The Weekly Charts", a fun weekly listening report** (Farzad likes the idea; not urgent).
  **What Farzad means by fun:** a small newspaper about the reader's own week. Dry, warm, a bit cheeky;
  numbers turned into characters and awards; one wink per section, after the fact; lines that vary
  from week to week; nice to look at on a phone. Only real numbers, friendly teasing, never shaming.
  Errors, failures and security stay plain and serious. Full guide with examples: Mira AI Department
  `ProjectDocs/FUN-REPORTS-GUIDE.md`. Show Farzad a preview with real data before the first one is sent.
  Ideas: top stations as a chart with climbers and fallers, longest session, song of the week, the
  station that was switched off fastest, which speaker worked hardest.
  Data: today only the list of recent stations is kept, no listening times, so start recording those
  first (small, local, with a limit). The app has no mail sending yet.

- **2026-12-27: Add the "new version" ribbon** (Farzad; with your next release, not urgent).
  This app has none yet. Rules, texts, checklist and files to copy from: Mira AI Department `ProjectDocs/NOTIFICATIONS-AND-UPDATES-STANDARD.md`,
  part A. `/api/version` and the footer already show the version; the page only has to
  notice that it changed.

## Next

- **Watch *Restart when it hangs*** (1.12.0). On for the home SoundTouch 20 since 2026-12-27, off
  for OfficeSounds (Farzad's choice). First real hangs on 2026-12-28: it restarted the home speaker twice, both
  times fine. Keep watching how often it's needed.
- **Watch the next arrivals and alarms** on 1.11.2 or later (the 2026-12-24 failed arrival).
- **Watch the first real arrivals and departures** (1.11), home and office. On 2026-12-23
  arriving home and leaving the office both worked. Live and set up on
  2026-12-22, Home Assistant included ([HOME-ASSISTANT.md](HOME-ASSISTANT.md)). Known: the iPhone reported leaving
  home 10-15 min late on 2026-12-21, so switching off can take 20-25 min. If that annoys, add
  Wi-Fi as a second signal. Later: also start for other people.
- **Remote deploys from the dev PC.** Releases can be started from Telegram `/release`
  since 2026-10-20, but a Claude Code session still can't start one or read the server's
  logs. OpenSSH Server on the Office Server (key login only) would allow that.
- **Browse by genre/country** in Search (radio-browser has tag and country lists), next
  to the name search.

- **Home SoundTouch 20 dropped off the network again, 2026-12-26 evening**, despite that day's
  04:00 restart: it answered 2 of 16 connection tries while the home router answered 32 of 32,
  with "Excellent" 5 GHz signal. *Restart now* failed twice, worked the third time, and then
  31 of 31 tries were fine on the same Wi-Fi, so probably the speaker, not the Wi-Fi. If it
  comes back soon after a restart, try 2.4 GHz.
- **Android app:** native since 2026-12-28 (`mobile/`). Farzad's first test on 2026-12-30 was good; he
  keeps using it and reports back. After that, the site link file and its Cloudflare exception
  can go. Not tried yet: giving Wi-Fi to a speaker in setup mode from the app.
- **Car pictures:** *Car picture test 2* gave no picture for all 15, the control included (DECISIONS.md,
  1.14.4). They do arrive from a Safari or Chrome tab, not from the Home Screen icon. Next: test
  an icon that opens Safari (*Open as Web App* off). In the end remove the test (`static/cartest`, its footer link, `/api/cartest`).
- **Watch the nightly restart on the home SoundTouch 20** (1.10.0). *Restart now* worked on
  2026-12-22 (128 s) and *Restart every night* is on, 04:00. Restarting
  by itself when it hangs came in 1.12.0. Background: on 2026-12-13 the
  home SoundTouch 20 stopped playing anything after 1.5 days up: it took 3-9 s per API
  call, its Spotify library logged "SpPumpEvents() is called too slowly" every 5 s, and
  stations showed their picture for a few seconds, then "service not available". Server,
  relay, VPN and Wi-Fi were fine, and the speaker could download the relay stream itself.
  A reboot over its root shell fixed it (0.12 s replies). Not the cause: the log's
  "Failed connect call for 127.0.0.1:30034 / 40087" errors (~10/s) also appear right after
  a fresh boot, so they're normal on this firmware (likely the dead Alexa/voice service).
  **Again 2026-12-14** after 1 day 14 min up (10-15 s replies, app showed it offline; CPU
  idle, memory normal). After that reboot the speaker took ~9 min to come back and its
  clock was 2015: its NTP client (APServer) logged "Unable to resolve NTP Server" although
  DNS worked from its shell, so it likely read an empty resolv.conf at boot and never
  retried. Fixed by hand (`date -u -s <server UTC>`). So the restart job must check the
  clock afterwards (`/clockTime` UTC below `_SANE_UTC`) and set it, or alarms and the
  display go wrong.
  On 2026-12-16 it was fine after 1 day 17 h up, so the hang doesn't come after a fixed
  time. The 2026-12-14 shell `reboot` may itself have hung (the speaker answered nothing
  for ~9 min, and Farzad was about to pull the plug), so the job also needs a fallback
  and a report when the speaker doesn't come back.

## Later / ideas

- _Parked 2026-12-12 (Farzad): the two wizard items below wait for a real case (a new or reset
  speaker), so they get tested in practice rather than staged._
- **Try 1.5 on a real speaker** (a spare or second-hand one, not the home SoundTouch 20,
  since setup mode resets it): the cable path's Wi-Fi scan and join, the phone
  hand-over in setup mode on an iPhone, and the SoundTouch 30, 10 and Link Adapter button
  drawings (marked as unchecked in the app). Safest first test: remove OfficeSounds in the
  app and add it again (it's on Wi-Fi, so no reset is needed).
- **Re-adding a speaker the app already knows** (e.g. the home SoundTouch 20 after a factory
  reset): the wizard lists it under "Already added" and the address field refuses it, so
  the takeover can't be started from the app. The primary can't be removed either. Until
  that's handled, a reset primary is set up again by restarting the container; and its
  root-shell route needs `remote_services`, which a reset may turn off.
- Alarm snooze, and a gentler wake-up option (longer rise).
- Song titles for Number One FM, if a now-playing source turns up. Looked again on 2026-12-26:
  none in its stream or on its player page.
- Lock-screen media controls on phones for the speakers (Media Session API). Done for
  *This phone* (1.8.0); for a speaker probably not feasible, since phones only show these
  controls while the page itself plays audio.
- **iPhone lock-screen pause on *This phone*: let go** (Farzad, 2026-12-26). After Pause the
  iPhone gives the lock screen to another player; neither 1.9.1 nor 1.11.4 prevented it. Only a
  native app might. The silent track from 1.11.4 stays: 1.13.0 uses it while reconnecting.
- Link your own Spotify to the adapter (its previous owner's login was removed).
- Group the two speakers (multiroom), if the firmware allows it across the tunnel.
- **Speakers without a VPN (only if this ever becomes a product).** Asked 2026-11-05: could
  the Cloudflare tunnel replace WireGuard? Not on its own. Traffic goes both ways, and a
  tunnel only carries the speaker → server half:
  - *Speaker → server* (marge, BMX, relay) could use the Cloudflare hostname, but those
    paths would have to bypass Cloudflare Access (a speaker can't log in) and so become
    public; they serve the speaker's Spotify/Alexa secrets, which is why `main.py` keeps
    them LAN-only today. A secret token in the path (`/marge/<token>/…`) would be the
    minimum. Untested: whether the 2022 firmware trusts Cloudflare's certificates over
    HTTPS, and Cloudflare's limits on long radio streams through the relay.
  - *Server → speaker* (8090 control, 8080 preset listener, 17000/23 setup, alarms, sleep
    timer, clock check) can't go through a tunnel at all: it needs a route into the home
    network.
  - Options: keep router-to-router WireGuard (simplest for two sites, no extra hardware);
    Cloudflare private network routing (`cloudflared` on an always-on box at each site +
    WARP on the server; swaps WireGuard for Cloudflare but adds a box); or a small agent per
    site (e.g. a Raspberry Pi) that connects out to the server and passes its commands to
    the speakers, so no VPN or open ports anywhere. The agent is the product-scale design
    and a real architecture change. Not needed now.

## Done

- 1.14.2 (2026-12-27, live `ed895d8`): picture before title; the car then showed none, undone in 1.14.3.
- 1.14.1 (2026-12-27, live `8324b24`): lock-screen picture is loaded again if it fails; the car needed 1.14.2.
- 1.14.0 (2026-12-27, live `3581009`, tested): clear a preset button; *This phone* reconnects by itself (1.13.0).
- 1.12.0 (2026-12-27, live `95a6b13`): restart a speaker when it hangs; Europa Plus song titles.
- 1.11.5 (2026-12-26, live `9f965ea`, confirmed): Power FM no longer stops after ~20 s on the iPhone.
- 1.11.4 (2026-12-26, live `1ad56d0`): silence while paused on iPhone; didn't help, see Later.
- 1.11.3 (2026-12-25, live `9c4cb0b`, confirmed): Power FM plays again after its stream moved.
- 1.11.2 (2026-12-25, live with 1.11.3): a dropped call no longer fails an arrival or alarm.
- 1.11.1 (2026-12-22, live `2a4f3fc`): a speaker's Settings change that speaker, not the selected one.
- 1.11.0 (2026-12-22, live): radio on arrival, off after leaving, through Home Assistant.
- 1.10.0 (2026-12-22, live): restart a speaker from the app, or every night.
- 1.9.1 (2026-12-13): pausing on the iPhone lock screen keeps the station and song there.
- 1.9.0 (2026-12-13, live, tested): *This phone* step 2: http and HLS stations through `/api/listen`; song on the
  lock screen.
- 1.8.0 (2026-12-12, live, tested on iPhone): *This phone* in the speaker menu: the app plays the radio itself, with lock-screen
  controls (https stations; step 1 of the 2026-12-11 inbox idea).
- 1.7.1 (2026-12-12): clearer standby screen; Play turns the speaker on, Stop hidden in standby.
- 1.7.0 (2026-12-12, live `59fb373`): power button in the player: switch the speaker to standby, or on
  again (from the 2026-12-10 inbox idea; POWER key checked on OfficeSounds first).
- 1.6.1 (2026-11-05, live `d2b379e`): two quick preset presses no longer swap stations forever.
- 1.6.0 (2026-11-05, live with 1.6.1): speaker clocks kept on the right local time by the server (the
  SoundTouch 20's old zone data ran Istanbul an hour behind in winter).
- 1.5.3 (2026-10-24, live `731ab8a`): new Pulse Bars app icon and logo ("Touching" light, "Sounds" bold).
- 1.5.2 (2026-10-23, live `9e73f9a`): search results scroll on iPhone without the bottom bars floating mid-screen.
- 1.5.1 (2026-10-23, live `568e80a`): public repo (MIT), settings in a gitignored `.env`, root README.
- 1.5.0 (2026-10-22, live `d6f5831`): "Add a speaker" wizard (find, cable + Wi-Fi from the
  speaker's own scan, setup-mode guide per model, phone hand-over), automatic takeover,
  Change Wi-Fi, Remove; speakers in `data/devices.json`.
- 1.4.1 (2026-10-22, live with 1.5.0): the cover can't open the previous station's song while a new one tunes in.
- 1.4.0 (2026-10-22, live `d32dd47`): full-screen cover with Share / WhatsApp / find-the-song links;
  top-bar speaker name no longer overlaps the theme button.
- 1.3.1 (2026-10-22, live `0ae1c9e`): light/dark follows the phone in the installed app.
- 1.3.0 (2026-10-21, live `5348e3b`): song titles and covers for internet radio (station feeds, ICY),
  sleep timer, alarms.
- 1.2.0 (2026-10-21, live `bcf7c90`): UI polish: speaker-unreachable state, controls and sources that
  match the device, empty presets pick a station, auto theme, instant "Tuning in…",
  logo-coloured player and cleaner logo framing.
- 1.1.0 (2026-10-19): several speakers in one app (device picker), Wireless Link Adapter
  via console setup.
- 1.0.0 (2026-10-19): station search, favorites, recent, save to preset, logos,
  responsive layout, PWA, Cloudflare guard, `ProdRelease.bat`, ProjectDocs.
- 0.6.0 (2026-10-19): internet radio works again (marge stand-in, https/HLS relay).
