"""Fake SoundTouch speaker for development (docker-compose.dev.yml). KIND=home|adapter|new.

Covers the REST calls the app uses and a small port-17000 console; no root shell (port 23).
POST /_down?on=1|0 simulates an outage, GET /_state shows what the app did to it."""
import asyncio, base64, json, os, re, struct, zlib
import xml.etree.ElementTree as ET
from fastapi import FastAPI, Request, Response

KIND = os.getenv("KIND", "home")
app = FastAPI()
S = {"source": "LOCAL_INTERNET_RADIO", "station": "Radyo Voyage", "play": "PLAY_STATE",
     "vol": 34, "muted": False, "presets": {}, "down": False, "track": "", "artist": "", "loc": "", "prev": "", "log": []}
DEV_ID = {"home": "AAAA00000001", "adapter": "AAAA00000002"}.get(KIND, "AAAA00000003")
HOST = os.getenv("FAKE_HOST", "127.0.0.2")
BIND = os.getenv("FAKE_BIND", HOST)  # 0.0.0.0 in a container
NAMES = {"home": "Living Room", "adapter": "Office"}
TYPES = {"home": "SoundTouch 20", "adapter": "SoundTouch Wireless Link Adapter"}
S["name"] = NAMES.get(KIND, "Bose SoundTouch 9F21")
S["wifi"] = {"home": "Example Wi-Fi 5G", "adapter": "Office 5G"}.get(KIND, "")  # "" = on the cable
S["profiles"] = []
S["cfg"] = {"margeServerUrl": "https://streaming.bose.com", "bmxRegistryUrl": "https://content.api.bose.io/bmx/registry/v1/services",
            "statsServerUrl": "https://events.api.bosecm.com", "swUpdateUrl": "https://worldwide.bose.com/updates/soundtouch"}


def png(w, h, fn):
    raw = b"".join(b"\x00" + b"".join(bytes(fn(x, y)) for x in range(w)) for y in range(h))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))

LOGOS = {
    # opaque red background with a white square: plate should become red, glow red
    "red.png": png(200, 200, lambda x, y: (255, 255, 255, 255) if 60 < x < 140 and 60 < y < 140 else (200, 30, 40, 255)),
    # small transparent logo with a blue disc: small + light plate + blue glow
    "blue.png": png(64, 64, lambda x, y: (30, 90, 220, 255) if (x - 32) ** 2 + (y - 32) ** 2 < 600 else (0, 0, 0, 0)),
    # black on white, no colour: white plate, default glow
    "mono.png": png(180, 180, lambda x, y: (20, 20, 20, 255) if 40 < x < 140 and 80 < y < 100 else (255, 255, 255, 255)),
}


@app.middleware("http")
async def down(request: Request, call_next):
    if S["down"] and not request.url.path.startswith(("/_", "/logo")):
        await asyncio.sleep(9)   # longer than the app's read timeout
    return await call_next(request)


@app.post("/_down")
async def set_down(on: int = 1):
    S["down"] = bool(on); return {"down": S["down"]}

@app.post("/_set")
async def set_state(request: Request):
    S.update(await request.json()); return S

@app.get("/_state")
async def state():
    return S


@app.get("/logo/{name}")
async def logo(name: str):
    return Response(LOGOS[name], media_type="image/png")


def xml(s): return Response(s, media_type="application/xml")


@app.get("/info")
async def info():
    typ = TYPES.get(KIND, "SoundTouch 20")
    acct = {"home": "111", "adapter": "222"}.get(KIND, "333")
    return xml(f'<info deviceID="{DEV_ID}"><name>{S["name"]}</name><type>{typ}</type>'
               f'<margeAccountUUID>{acct}</margeAccountUUID></info>')


@app.get("/name")
async def get_name():
    return xml(f'<name>{S["name"]}</name>')

@app.post("/name")
async def post_name(request: Request):
    S["name"] = ET.fromstring(await request.body()).text or S["name"]
    S["log"].append(f"name {S['name']}"); return await info()


@app.get("/networkInfo")
async def network_info():
    if S["wifi"]:
        itf = (f'<interface type="WIFI_INTERFACE" name="wlan0" ipAddress="{HOST}" ssid="{S["wifi"]}" '
               f'state="NETWORK_WIFI_CONNECTED" signal="GOOD_SIGNAL" mode="STATION" />')
    else:
        itf = (f'<interface type="ETHERNET_INTERFACE" name="eth0" ipAddress="{HOST}" />'
               f'<interface type="WIFI_INTERFACE" name="wlan0" state="NETWORK_WIFI_DISCONNECTED" />')
    return xml(f'<networkInfo wifiProfileCount="{len(S["profiles"])}"><interfaces>{itf}</interfaces></networkInfo>')


@app.get("/performWirelessSiteSurvey")
async def survey():
    await asyncio.sleep(2)
    items = "".join(f'<item ssid="{n}" signalStrength="{sig}" secure="true"><securityTypes><type>wpa_or_wpa2</type></securityTypes></item>'
                    for n, sig in [("Example Wi-Fi 5G", -48), ("Example Wi-Fi", -55), ("Neighbour", -83), ("Example Wi-Fi 5G", -70), ("Cafe Guest", -65)])
    return xml(f'<PerformWirelessSiteSurveyResponse error="none"><items>{items}</items></PerformWirelessSiteSurveyResponse>')


@app.post("/addWirelessProfile")
async def add_profile(request: Request):
    pr = ET.fromstring(await request.body()).find("profile")
    S["profiles"].append({"ssid": pr.get("ssid"), "password": pr.get("password"), "sec": pr.get("securityType")})
    S["log"].append(f"profile {pr.get('ssid')}")
    return xml("<status>/addWirelessProfile</status>")


@app.get("/now_playing")
async def now_playing():
    src = S["source"]
    if src == "LOCAL_INTERNET_RADIO":
        loc = S["loc"].replace("&", "&amp;").replace('"', "&quot;")
        body = (f'<ContentItem source="{src}" location="{loc}"><itemName>{S["station"]}</itemName></ContentItem>'
                f'<track>{S["station"]}</track><artist></artist><album></album>'
                f'<stationName>{S["station"]}</stationName><art artImageStatus="SHOW_DEFAULT_IMAGE" />')
    elif src == "BLUETOOTH":
        body = f'<track>{S["track"] or "Some Song"}</track><artist>{S["artist"] or "Some Artist"}</artist><album></album><stationName></stationName><art/>'
    else:
        body = '<track></track><artist></artist><album></album><stationName></stationName><art/>'
    return xml(f'<nowPlaying deviceID="{DEV_ID}" source="{src}">{body}<playStatus>{S["play"]}</playStatus></nowPlaying>')


@app.get("/volume")
async def get_volume():
    return xml(f'<volume deviceID="{DEV_ID}"><targetvolume>{S["vol"]}</targetvolume><actualvolume>{S["vol"]}</actualvolume>'
               f'<muteenabled>{"true" if S["muted"] else "false"}</muteenabled></volume>')

@app.post("/volume")
async def post_volume(request: Request):
    S["vol"] = int(ET.fromstring(await request.body()).text)
    S["log"].append(f"vol {S['vol']} ({S['source']})"); return xml("<status>/volume</status>")


@app.get("/sources")
async def sources():
    items = '<sourceItem source="AUX" sourceAccount="AUX" status="READY" isLocal="true">AUX IN</sourceItem>'
    if KIND == "home":
        items += ('<sourceItem source="SPOTIFY" sourceAccount="someone" status="READY" isLocal="false">x</sourceItem>'
                  '<sourceItem source="BLUETOOTH" status="UNAVAILABLE" isLocal="true" />')
    items += '<sourceItem source="LOCAL_INTERNET_RADIO" status="READY" isLocal="false" />'
    return xml(f'<sources deviceID="{DEV_ID}">{items}</sources>')


async def later(fn, delay=2.0):
    await asyncio.sleep(delay); fn()


def name_from(ci):
    return ci.findtext("itemName", "") or "?"


@app.post("/select")
async def select(request: Request):
    ci = ET.fromstring(await request.body())
    src = ci.get("source")
    if src == "LOCAL_INTERNET_RADIO":
        nm = name_from(ci)
        S["play"] = "BUFFERING_STATE"
        loc = ci.get("location", "")
        def done(): S.update(source=src, station=nm, play="PLAY_STATE", loc=loc)
        asyncio.create_task(later(done, 2.5))
    else:
        S.update(source=src, play="PLAY_STATE")
    return xml("<status>/select</status>")


@app.post("/key")
async def key(request: Request):
    k = ET.fromstring(await request.body())
    if k.get("state") != "release":
        return xml("<status>/key</status>")
    name = k.text
    if name == "PLAY": S["play"] = "PLAY_STATE"
    elif name == "PAUSE": S["play"] = "PAUSE_STATE"
    elif name == "STOP": S["play"] = "STOP_STATE"
    elif name == "MUTE": S["muted"] = not S["muted"]
    elif name == "POWER":
        if S["source"] == "STANDBY": S.update(source=S["prev"] or "LOCAL_INTERNET_RADIO", play="PLAY_STATE")
        else: S.update(prev=S["source"], source="STANDBY", play="STOP_STATE")
        S["log"].append(f"POWER -> {S['source']}")
    elif name.startswith("PRESET_"):
        p = S["presets"].get(name[7:])
        if p:
            S["play"] = "BUFFERING_STATE"
            asyncio.create_task(later(lambda: S.update(source="LOCAL_INTERNET_RADIO", station=p["name"], play="PLAY_STATE", loc=ET.fromstring(p["xml"]).get("location", "")), 2.5))
    return xml("<status>/key</status>")


@app.get("/presets")
async def presets():
    out = "".join(f'<preset id="{i}">{p["xml"]}</preset>' for i, p in sorted(S["presets"].items()))
    return xml(f"<presets>{out}</presets>")


@app.post("/storePreset")
async def store_preset(request: Request):
    body = (await request.body()).decode()
    pr = ET.fromstring(body)
    ci = pr.find("ContentItem")
    S["presets"][pr.get("id")] = {"name": name_from(ci), "xml": ET.tostring(ci, encoding="unicode")}
    return xml(body)


@app.post("/removePreset")
async def remove_preset(request: Request):
    S["presets"].pop(ET.fromstring(await request.body()).get("id"), None)
    return await presets()


# -- Fake port-17000 console (FAKE_CONSOLE_PORT) --
NL = chr(13) + chr(10)
async def console(reader, writer):
    writer.write((NL + "->").encode()); await writer.drain()
    while line := await reader.readline():
        cmd = line.decode().strip()
        out = ""
        if cmd == "getpdo CurrentSystemConfiguration":
            out = chr(10).join(f'{k} {{ text: "{v}" }}' for k, v in S["cfg"].items())
        elif cmd.startswith("sys configuration "):
            m = re.match(r'sys configuration (\w+) "(.*)"', cmd)
            S["cfg"][m.group(1)] = m.group(2); out = "OK"
        elif cmd.startswith("envswitch"):
            out = "OK"
        elif cmd == "sys reboot":
            S["log"].append("reboot"); S["down"] = True
            async def up():
                await asyncio.sleep(10); S["down"] = False
            asyncio.create_task(up()); out = "rebooting"
        else:
            out = "Command not found"
        S["log"].append(f"console {cmd[:60]}")
        writer.write((out + NL + "->").encode()); await writer.drain()
    writer.close()


@app.on_event("startup")
async def start_console():
    port = int(os.getenv("FAKE_CONSOLE_PORT", "0"))
    if port:
        app.state.console = await asyncio.start_server(console, BIND, port)
