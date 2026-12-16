# Roadmap

## Inbox - ideas from Farzad

_Added by the Mira AI Department session on Farzad's behalf (rule: Mira AI Department
`ProjectDocs/SESSION-RULES.md`). Move each item into Next / Later when you take it on._

- **2026-12-12: Start the radio automatically when Farzad arrives home or at the office.**
  When he comes into the house or the office, the speaker that is available there turns on and
  plays a default radio station, or the station that was playing last. Idea: use Home Assistant
  for the "arrived" part (it already runs on the office server and knows home/away from the
  family's phones; it is LAN/VPN only). To discuss with Farzad before building: whether it's
  feasible and how (e.g. a Home Assistant automation calling the app's API or the SoundTouch
  speaker directly; how the office is detected; default station vs. last played; quiet hours;
  not starting when someone is already home).

## Next

- **Remote deploys from the dev PC.** Releases can be started from Telegram `/release`
  since 2026-10-20, but a Claude Code session still can't start one or read the server's
  logs. OpenSSH Server on the Office Server (key login only) would allow that.
- **Browse by genre/country** in Search (radio-browser has tag and country lists), next
  to the name search.
- **Clear a preset slot** from the app. Not done yet because the firmware's remove-preset
  call hasn't been verified on this speaker; slots can be overwritten meanwhile.

- **Nightly maintenance restart of the speakers** (Farzad, 2026-12-13). On 2026-12-13 the
  home SoundTouch 20 stopped playing anything after 1.5 days up: it took 3-9 s per API
  call, its Spotify library logged "SpPumpEvents() is called too slowly" every 5 s, and
  stations showed their picture for a few seconds, then "service not available". Server,
  relay, VPN and Wi-Fi were fine, and the speaker could download the relay stream itself.
  A reboot over its root shell fixed it (0.12 s replies). Not the cause: the log's
  "Failed connect call for 127.0.0.1:30034 / 40087" errors (~10/s) also appear right after
  a fresh boot, so they're normal on this firmware (likely the dead Alexa/voice service).
  Plan: a scheduled restart (e.g. 04:00 local, configurable, skipped if something is
  playing or an alarm is near) per speaker, via the root shell (`reboot`) where
  `remote_services` is on; otherwise POWER standby isn't enough, so report it. Maybe also a
  health check that restarts when `/now_playing` gets slow.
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
- Song titles for Number One FM and Europa Plus, if a now-playing source turns up
  (Europa Plus's site API has a playlist call that came back empty).
- Lock-screen media controls on phones for the speakers (Media Session API). Done for
  *This phone* (1.8.0); for a speaker probably not feasible, since phones only show these
  controls while the page itself plays audio.
- **iPhone lock-screen pause on *This phone*.** Reported 2026-12-13: after Pause on the
  iPhone lock screen, the station disappears and Play starts something else on the phone.
  Fine on the Samsung tablet. 1.9.1 tries a fix (keeps the lock-screen info unchanged while
  paused); if the iPhone still loses it after 1.9.1 is live, look at it when there's time.
  Not urgent (Farzad, 2026-12-13).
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
