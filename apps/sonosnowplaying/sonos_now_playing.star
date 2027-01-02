"""
Applet: Sonos Now Playing
Summary: What's playing on a Sonos
Description: Track, artist, album and art from a Sonos speaker, polled directly over the LAN.
Author: nsluke

Talks straight UPnP SOAP to the speaker on port 1400 - the same interface
the SoCo project and every local Sonos controller uses. No cloud account, no
OAuth, no API key. That only works because tronbyt-style servers render on
the same network as the speaker; Tidbyt's cloud renderer never could, which
is why the original app store had no local Sonos app.

Any one speaker's address is enough. #GetZoneGroupState on that speaker lists
every room and how they are grouped, and a grouped or bonded speaker holds no
track data of its own (it answers "x-rincon:<coordinator>"), so the app reads
the group's coordinator. Pixlet has no mDNS or SSDP, and a request to an
address with nothing behind it aborts the render, so that first address cannot
be discovered; it has to be typed once.

Then two calls to the coordinator, POST /MediaRenderer/AVTransport/Control:
  #GetPositionInfo  -> TrackMetaData: a DIDL-Lite XML document that arrives
                       XML-ESCAPED INSIDE the outer XML (&amp;lt; and friends),
                       so it is unescaped one level before the track fields
                       (dc:title, dc:creator, upnp:album, upnp:albumArtURI)
                       are pulled out - and those fields then get a second
                       unescape of their own text.
  #GetTransportInfo -> CurrentTransportState (PLAYING / PAUSED_PLAYBACK /
                       STOPPED / TRANSITIONING).

Both documents are mined with string scanning, not xpath: a malformed body
handed to xpath.loads aborts the render uncatchably, while a substring scan
degrades to empty fields no matter what the speaker sends. Radios put the
station in dc:title, live info in r:streamContent, and junk in dc:creator;
line-in and grouped speakers report TrackMetaData of "NOT_IMPLEMENTED".
albumArtURI is usually relative (/getaa?...) and the art behind it is a
300-640px JPEG with no server-side resize, so the decoded-then-downscaled
bytes are cached hard - but only after a render has proved they decode, and
only from the speaker itself: the art URI is chosen by the payload, not the
user, and both an undecodable body and an unreachable art host abort a render
uncatchably.

Field notes are from public protocol documentation (SoCo et al.). Grouping,
stereo pairs, home theater satellites, music metadata and speaker-served art
have been checked against a real eight-room system; radio and TV against a
local SOAP stub.
"""

load("animation.star", "animation")
load("cache.star", "cache")
load("encoding/base64.star", "base64")
load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")

CONTROL_PATH = "/MediaRenderer/AVTransport/Control"
SERVICE = "urn:schemas-upnp-org:service:AVTransport:1"

FRESH_TTL = 10  # LAN poll pace when the last call worked
RETRY_TTL = 60  # back off after a bad answer
DOWN_TTL = 120  # leave a speaker alone after it aborted a render
PEERS_TTL = 604800  # remember the rest of the household for a week
STALE_TTL = 300  # ride a blip on the last reading; older than 5 min is a lie
ART_TTL = 3600  # art bytes for a given URI don't change

# Type is tb-8 on the small panels: tom-thumb fits more, but at 3px wide its M,
# N, H and W are nearly the same shape, and tb-8 also covers curly quotes and
# Cyrillic.
#
# Square (64x64) panel: the cover becomes the picture and the text runs
# underneath it across the whole panel. 40 + 15 + 1 + 8 = 64.
SQ_ART = 40
SQ_LINE_W = 60

# The embedded assets are 16x16 pixel art, so on a square panel they are drawn
# at an exact 2x and centred in the frame rather than stretched to fill it:
# this renderer scales nearest-neighbour, and an uneven resample visibly breaks
# the speaker cabinet's symmetry.
SQ_ASSET = 32

# 2x (128x64) panel. Square panels are never 2x, so the SQ_* layout above is
# untouched. Halving the frame delay keeps marquees at their 1x on-panel speed
# and doubles the frames that fit in pixlet's 15s animation cap.
IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1
FONT = "terminus-12" if IS_2X else "tb-8"
FRAME_DELAY = 25 if IS_2X else 50
MAX_FRAMES = 15000 // FRAME_DELAY
MAX_ROOMS = 3  # rooms sharing one turn on screen, 5 seconds each
STATUS_H = 14 if IS_2X else 8
ART = 22 * SCALE
ASSET = 16 * SCALE
LINE_W = 80 if IS_2X else 41

# Bytes legal in a URL host besides letters and digits: % - . : [ ] _ ~
HOST_PUNCT = [37, 45, 46, 58, 91, 93, 95, 126]

WHITE = "#FFFFFF"
DIM = "#9C9C9C"
FAINT = "#5E6673"
AMBER = "#FFA33A"
GREEN = "#8FBF9A"
RED = "#FF6B5E"
RULE = "#33363B"

# 16x16 pixel-art assets, embedded so the demo and artless states cost zero
# network. A sunset "album cover" for the demo card and a speaker cabinet for
# tracks that come with no art (radio, line-in).
DEMO_ART = base64.decode("iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAiklEQVR42mNQE3IiCTFYSriQhBh85dxJQgyJKp4kIYZSLR+SEMPZgECSEMO9DHc09P9aDBxhyjK8a7BFRsiqIQhNAcP/GcYoCEMDmgKG/9t9URCmBlQFDJJKTmjoRpMNHGHKMojJWZOEGISlTDARxHisUgyCYrokIQY+ITU0BDQbjYGMGHj4FEhCADsy84HttfByAAAAAElFTkSuQmCC")
SPEAKER = base64.decode("iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAATElEQVR42mNgoATEBDhgRfg0KMlJoSGiNExrSQEiWmog2UmkaYC4B+4qAhqAioSEROAIyCVKw//FVqRpINkGEjSQ7GmSg5W0xEcMAABagVSFzaH52QAAAABJRU5ErkJggg==")

def main(config):
    ip = config.str("ip", "").strip()
    api = config.str("api", "").strip()  # test hook: point at a local stub
    show = config.str("show", TYPED)  # TYPED, FOLLOW, or a speaker id

    # The typed label names one room, so it is wrong once the app follows others.
    room = "" if show == FOLLOW else config.str("room", "").strip()
    label = room if room != "" else "SONOS"

    base = api
    if base == "" and ip != "":
        base = base_url(ip)
    if base == "":
        return render.Root(delay = FRAME_DELAY, child = demo_card())
    if not valid_host(base):
        return render.Root(delay = FRAME_DELAY, child = unreachable_card(base, label, "Check speaker IP"))

    rooms = get_now(base, show)
    if rooms == None:
        return render.Root(delay = FRAME_DELAY, child = unreachable_card(base, label, "Speaker unreachable"))
    if show == FOLLOW:
        # A group is left out only when every room in it is.
        rooms = [d for d in rooms if len([id for id in d["ids"] if not config.bool("skip_" + id, False)]) > 0]
        label = "All rooms"

    # Paused counts as nothing playing: Sonos can leave a room paused for days.
    if config.bool("hide_idle", True) and len([d for d in rooms if d["st"] in ["PLAYING", "TRANSITIONING"]]) == 0:
        return []

    playing = [d for d in rooms if d["st"] != "STOPPED" and d["st"] != "NO_MEDIA_PRESENT"]
    if len(playing) == 0:
        if room == "" and len(rooms) > 0 and rooms[0]["rm"] != "":
            label = rooms[0]["rm"]
        return render.Root(delay = FRAME_DELAY, child = idle_card(label))

    playing = next_rooms(base, playing)
    frames = MAX_FRAMES // len(playing)
    cards = [room_card(d, room, config.bool("remote_art", False), frames) for d in playing]
    if len(cards) == 1:
        return render.Root(delay = FRAME_DELAY, child = cards[0])
    return render.Root(
        delay = FRAME_DELAY,
        child = render.Sequence(
            children = [
                # No keyframes: this only holds each card for its share of the turn.
                animation.Transformation(child = c, duration = frames, keyframes = [])
                for c in cards
            ],
        ),
    )

def room_card(d, room, remote_ok, frames):
    label = room
    if label == "":
        label = d["rm"] if d["rm"] != "" else "SONOS"
    title = d.get("ti", "")
    if title == "":
        title = "(no track info)"
    return panel_card(
        art_widget(art_url(d.get("art", ""), d["bs"], remote_ok)),
        title,
        d.get("ar", ""),
        d.get("al", ""),
        "MUTED" if d.get("mu", False) else d["st"],
        label,
        AMBER,
        d.get("pr", -1),
        frames,
    )

def base_url(ip):
    """Forgive pasted forms: '192.168.1.23', 'http://192.168.1.23/',
    '192.168.1.23:1400' all become http://192.168.1.23:1400. IPv6 literals
    ('fe80::1', '[fe80::1]', '[fe80::1]:1400') get the brackets a URL host
    needs - a bare 'colon means port is present' test would build an
    unparseable URL out of every IPv6 address."""
    h = ip
    if h.find("://") >= 0:
        h = h.split("://")[1]
    h = h.split("/")[0]
    if h.startswith("["):
        # already-bracketed IPv6: add the default port if none follows
        if h.find("]:") < 0:
            h = h + ":1400"
    elif h.count(":") > 1:
        # bare IPv6 literal: every colon is part of the address, not a port
        h = "[" + h + "]:1400"
    elif h.find(":") < 0:
        h = h + ":1400"
    return "http://" + h

def valid_host(base):
    """Does the host survive Go's URL parser? A room name typed into the
    Speaker IP box ('Living Room') builds a URL whose space makes http.post
    abort the render, and Starlark cannot catch that. Unlike a dead speaker
    this is permanent, purely local and free to detect, so anything outside
    the legal host alphabet takes the diagnostic card instead of the abort.
    Deliberately generous: letters (so 'sonos.local' works), digits, and the
    punctuation an IPv4/IPv6/hostname URL is allowed to carry."""
    if not base.startswith("http://") and not base.startswith("https://"):
        return False  # a schemeless API override would abort the same way
    h = base.split("://")[1].split("/")[0]
    if h == "" or len(h) > 255:
        return False
    for o in h.elem_ords():
        alnum = (o >= 48 and o <= 57) or (o >= 65 and o <= 90) or (o >= 97 and o <= 122)
        if not alnum and o not in HOST_PUNCT:
            return False
    return True

# ---------------------------------------------------------------- data layer

def get_now(base, show):
    """One gated poll: find the groups to show, then read each coordinator.
    A handled failure (non-200, non-XML) backs off for RETRY_TTL; a transport
    error is contained per speaker by soap_raw. Returns a list of readings,
    the last good one while it is fresh enough, or None. An empty list means
    the household answered and nothing is playing."""
    ck = "snp:now:" + base + ":" + show
    gate = ck + ":gate"
    if cache.get(gate) != None:
        return stale(ck)
    cache.set(gate, "1", ttl_seconds = FRESH_TTL)

    targets = resolve_targets(base, show)
    if targets == None:
        return stale(ck)
    rooms = [d for d in [read_group(t) for t in targets] if d != None]
    if len(rooms) == 0 and len(targets) > 0:
        cache.set(gate, "1", ttl_seconds = RETRY_TTL)
        return stale(ck)
    cache.set(ck, json.encode(rooms), ttl_seconds = STALE_TTL)
    return rooms

def read_group(t):
    base = t["base"]
    pos = soap_call(base, "GetPositionInfo")
    tr = soap_call(base, "GetTransportInfo") if pos != None else None
    if tr == None or pos.find("GetPositionInfoResponse") < 0 or tr.find("GetTransportInfoResponse") < 0:
        return None

    media = ""
    if is_radio_uri(tag_text(pos, "TrackURI")):
        media = soap_call(base, "GetMediaInfo") or ""

    d = extract(pos, tr, base, media)
    if d["st"] == "PLAYING":
        # Music that nobody can hear is worth telling apart from music.
        mute = soap_raw(base, RENDERING_PATH, RENDERING_SERVICE, "GetGroupMute", "<InstanceID>0</InstanceID>")
        d["mu"] = mute != None and tag_text(mute, "CurrentMute").strip() == "1"
    d["rm"] = t["label"]
    d["ids"] = t["ids"]
    d["bs"] = base
    return d

RENDERING_PATH = "/MediaRenderer/GroupRenderingControl/Control"
RENDERING_SERVICE = "urn:schemas-upnp-org:service:GroupRenderingControl:1"
TOPOLOGY_PATH = "/ZoneGroupTopology/Control"
TOPOLOGY_SERVICE = "urn:schemas-upnp-org:service:ZoneGroupTopology:1"
FOLLOW = "playing"
TYPED = "typed"

def attr(tag, name):
    key = " " + name + "=\""
    i = tag.find(key)
    if i < 0:
        return ""
    start = i + len(key)
    end = tag.find("\"", start)
    return tag[start:end] if end >= 0 else ""

def room_name(zone):
    name = unescape(zone).strip()
    return name[6:] if name.startswith("Sonos ") else name

def topology_groups(base):
    """Every group with a visible room in it, from any reachable speaker:
    coordinator URL and room name, how many rooms are joined, and each
    member's URL, id and room. The hidden half of a stereo pair is a member
    but not a room; home theater satellites are nested tags and are skipped."""
    body = soap_raw(base, TOPOLOGY_PATH, TOPOLOGY_SERVICE, "GetZoneGroupState", "")
    if body == None:
        return []
    groups = []
    for block in unescape(tag_text(body, "ZoneGroupState")).split("<ZoneGroup ")[1:]:
        coordinator = attr(" " + block, "Coordinator")
        g = {"base": "", "room": "", "rooms": 0, "members": []}
        for chunk in block.split("<ZoneGroupMember ")[1:]:
            tag = " " + chunk.split(">")[0]
            location = attr(tag, "Location")
            if not location.startswith("http://"):
                continue
            m = {
                "base": "http://" + location[7:].split("/")[0],
                "id": attr(tag, "UUID"),
                "room": room_name(attr(tag, "ZoneName")),
                "hidden": attr(tag, "Invisible") == "1",
            }
            if not valid_host(m["base"]):
                continue
            g["members"].append(m)
            if not m["hidden"]:
                g["rooms"] += 1
            if m["id"] == coordinator:
                g["base"] = m["base"]
                g["room"] = m["room"]
        if g["base"] != "" and g["rooms"] > 0:
            groups.append(g)
    return groups

def group_label(room, g):
    return room + " +" + str(g["rooms"] - 1) if g["rooms"] > 1 else room

def next_rooms(base, playing):
    """The rooms that share this turn. Up to MAX_ROOMS all fit; with more, the
    next ones after those shown last."""
    if len(playing) <= MAX_ROOMS:
        return playing
    key = "snp:last:" + base
    last = cache.get(key)
    start = 0
    for i in range(len(playing)):
        if playing[i]["bs"] == last:
            start = i + 1
    picked = [playing[(start + i) % len(playing)] for i in range(MAX_ROOMS)]
    cache.set(key, picked[-1]["bs"], ttl_seconds = 3600)
    return picked

def household(base):
    """(groups, id of the typed speaker, whether base itself answered).

    The typed speaker answers for the whole household, but so does any other,
    so the household is remembered under the typed address: if that speaker is
    unplugged another one is asked, and if its address changed it is found
    again by its id."""
    pk = "snp:peers:" + base
    raw = cache.get(pk)
    known = json.decode(raw) if raw != None else {"id": "", "peers": []}

    via = ""
    for b in [base] + known["peers"]:
        if not is_down(b):
            via = b
            break
    groups = topology_groups(via) if via != "" else []
    if len(groups) == 0:
        return [], known["id"], via == base

    members = [m for g in groups for m in g["members"]]
    typed = known["id"]
    for m in members:
        if m["base"] == base:
            typed = m["id"]
    cache.set(pk, json.encode({
        "id": typed,
        "peers": [m["base"] for m in members if m["base"] != base],
    }), ttl_seconds = PEERS_TTL)
    return groups, typed, via == base

def target(g, room):
    return {
        "base": g["base"],
        "label": group_label(room, g),
        "ids": [m["id"] for m in g["members"] if not m["hidden"]],
    }

def resolve_targets(base, show):
    """The groups to read, or None when nobody could be asked."""
    groups, typed, answered = household(base)
    if len(groups) == 0:
        # No usable topology: read the typed speaker on its own, as is.
        return [{"base": base, "label": "", "ids": [typed]}] if answered else None

    if show == FOLLOW:
        playing = []
        for g in groups:
            if is_down(g["base"]):
                continue
            tr = soap_call(g["base"], "GetTransportInfo")
            if tr != None and tag_text(tr, "CurrentTransportState").strip() in ["PLAYING", "TRANSITIONING"]:
                playing.append(target(g, g["room"]))
        return playing

    want = typed if show == TYPED else show
    for g in groups:
        for m in g["members"]:
            if m["id"] == want and not is_down(g["base"]):
                return [target(g, m["room"])]
    return None

def is_radio_uri(uri):
    for prefix in ["x-sonosapi-stream:", "x-sonosapi-radio:", "x-sonosapi-hls:", "x-rincon-mp3radio:", "hls-radio:", "aac:"]:
        if uri.startswith(prefix):
            return True
    return False

def tagged_song(stream):
    """Some stations send 'TYPE=SNG|TITLE x|ARTIST y|ALBUM z' instead of
    plain text. Returns (title, artist), empty when it is not that format."""
    ti, ar = "", ""
    if stream.startswith("TYPE="):
        for part in stream.split("|"):
            if part.startswith("TITLE "):
                ti = part[6:].strip()
            elif part.startswith("ARTIST "):
                ar = part[7:].strip()
    return ti, ar

def looks_like_song(s):
    if s == "" or s.startswith("ZPSTR_") or s.find("=") >= 0 or s.find(" ") < 0:
        return False
    lower = s.lower()
    for ext in [".mp3", ".aac", ".m3u8", ".pls"]:
        if lower.find(ext) >= 0:
            return False
    return True

def usable_artist(s):
    if s == "" or s.startswith("x-sonos") or s.startswith("http://") or s.startswith("https://"):
        return ""
    return s

def stale(ck):
    raw = cache.get(ck)
    return json.decode(raw) if raw != None else None

def soap_call(base, action):
    """One AVTransport SOAP action against the speaker."""
    inner = "<InstanceID>0</InstanceID>"
    if action == "GetPositionInfo":
        inner = inner + "<Channel>Master</Channel>"
    return soap_raw(base, CONTROL_PATH, SERVICE, action, inner)

def down_key(base):
    return "snp:down:" + base

def is_down(base):
    return cache.get(down_key(base)) == "1"

def soap_raw(base, path, urn, action, inner):
    """One UPnP SOAP action against the speaker. Returns the body only when it
    is 200 and smells like XML; None otherwise.

    A transport error aborts the render right here and Starlark cannot catch
    it, so the speaker is marked down BEFORE the request and cleared after. A
    mark that survives means the last request never came back: later renders
    route around that speaker for DOWN_TTL, so one unplugged speaker or
    sleeping portable costs one render instead of the whole app."""
    cache.set(down_key(base), "1", ttl_seconds = DOWN_TTL)
    body = (
        '<?xml version="1.0" encoding="utf-8"?>' +
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" ' +
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">' +
        "<s:Body><u:" + action + ' xmlns:u="' + urn + '">' +
        inner +
        "</u:" + action + "></s:Body></s:Envelope>"
    )
    resp = http.post(
        base + path,
        headers = {
            "SOAPACTION": '"' + urn + "#" + action + '"',
            "Content-Type": 'text/xml; charset="utf-8"',
        },
        body = body,
        ttl_seconds = 5,
    )
    cache.set(down_key(base), "", ttl_seconds = 1)
    if resp.status_code != 200:
        print("snp: " + action + " -> HTTP " + str(resp.status_code))
        return None
    out = resp.body().strip()
    if not out.startswith("<") or out.find("Envelope") < 0:
        print("snp: " + action + " returned non-SOAP body")
        return None
    return out

def clock_seconds(s):
    """Sonos times look like 0:02:31. Anything else is not a usable clock."""
    parts = s.strip().split(":")
    if len(parts) != 3:
        return -1
    for part in parts:
        if part == "":
            return -1
        for i in range(len(part)):
            ch = part[i]
            if ch < "0" or ch > "9":
                return -1
    return int(parts[0]) * 3600 + int(parts[1]) * 60 + int(parts[2])

def progress_frac(pos):
    """Fraction of the track already played, or -1 when there is no duration.
    Radio and TV have no useful length, so those cards keep a plain divider."""
    dur = clock_seconds(tag_text(pos, "TrackDuration"))
    rel = clock_seconds(tag_text(pos, "RelTime"))
    if dur <= 0 or rel < 0:
        return -1
    if rel > dur:
        rel = dur
    return rel * 100 // dur

def extract(pos, tr, base, media):
    """The wire format's one real trick: TrackMetaData is a DIDL-Lite XML doc
    escaped inside the outer XML. Unescape one level to get real DIDL, then
    each field's own text gets a second unescape (a title like
    'Movement &amp;amp; Location' needs both)."""
    st = tag_text(tr, "CurrentTransportState").strip()
    if st == "":
        st = "PLAYING"  # a speaker that answered but omitted state: show, don't hide

    uri = tag_text(pos, "TrackURI")
    ti, ar, al, art = "", "", "", ""
    if uri.startswith("x-rincon:"):
        # A group member the topology could not resolve. It keeps reporting
        # PLAYING after its group has stopped, and never has a track.
        return {"st": "STOPPED"}
    if uri.startswith("x-sonos-htastream:"):
        return {"st": st, "ti": "TV", "ar": "", "al": "", "art": "", "pr": -1}
    if uri.startswith("x-rincon-stream:"):
        return {"st": st, "ti": "Line-In", "ar": "", "al": "", "art": "", "pr": -1}

    meta = unescape(tag_text(pos, "TrackMetaData"))
    radio = is_radio_uri(uri) or tag_text(meta, "upnp:class").find("audioBroadcast") >= 0
    if radio:
        # Position metadata on radio is often empty or an ad filename. The
        # station name and logo live on GetMediaInfo.
        station = ""
        station_art = ""
        if media != "":
            media_meta = unescape(tag_text(media, "CurrentURIMetaData"))
            station = clean(tag_text(media_meta, "dc:title"))
            station_art = clean(tag_text(media_meta, "upnp:albumArtURI"))
        stream = clean(tag_text(meta, "r:streamContent"))
        raw_title = clean(tag_text(meta, "dc:title"))
        creator = usable_artist(clean(tag_text(meta, "dc:creator")))
        song, artist = tagged_song(stream)
        if song == "" and raw_title != "" and creator != "":
            song, artist = raw_title, creator
        if song == "" and looks_like_song(stream):
            song = stream
        if song == "" and looks_like_song(raw_title) and raw_title != station:
            song = raw_title
        if artist == "" and song.find(" - ") > 0:
            # "Artist - Title" is how most stations report the song.
            artist, song = song.split(" - ", 1)
        if song == "":
            ti = station if station != "" else "Radio"
            ar = "Live radio"
        elif artist != "":
            ti, ar, al = song, artist, station
        else:
            ti = song
            ar = station if station != "" else "Live radio"
        art = absolutize(clean(tag_text(meta, "upnp:albumArtURI")), base)
        if art == "":
            art = absolutize(station_art, base)
        return {"st": st, "ti": ti, "ar": ar, "al": al, "art": art, "pr": -1}

    if meta.find("<DIDL") >= 0:
        ti = clean(tag_text(meta, "dc:title"))
        art = absolutize(clean(tag_text(meta, "upnp:albumArtURI")), base)
        ar = usable_artist(clean(tag_text(meta, "dc:creator")))
        al = clean(tag_text(meta, "upnp:album"))
    return {"st": st, "ti": ti, "ar": ar, "al": al, "art": art, "pr": progress_frac(pos)}

def clean(s):
    return unescape(s).strip()

def absolutize(art, base):
    """albumArtURI is usually relative (/getaa?s=1&u=...) - the speaker itself
    serves the bytes on port 1400."""
    if art == "" or art.startswith("http://") or art.startswith("https://"):
        return art
    if art.startswith("/"):
        return base + art
    return base + "/" + art

def art_url(art, base, remote_ok):
    """Which art URIs this app is willing to fetch. Sonos serves its own art
    from :1400/getaa, and that is the default answer: an albumArtURI is chosen
    by the PAYLOAD, not by the user, so an absolute one pointing off the
    speaker (a service CDN, a station logo host) can abort the render of a
    perfectly healthy speaker with a DNS or connect error the moment the
    renderer has no route to it - which on a LAN-only tronbyt server is every
    time. Off-box art therefore falls through to the speaker glyph unless the
    user opts in. The trailing slash in the prefix test matters: it stops
    'http://10.0.0.5:1400.evil.example/' from passing as the speaker."""
    if art == "":
        return ""
    if art == base or art.startswith(base + "/"):
        return art
    return art if remote_ok else ""

def get_art(url):
    """Art bytes, cached base64 and keyed by the art URI, with the SOAP calls'
    gate discipline plus a two-step trust model.

    The envelope sniff below rejects obvious garbage, but Starlark cannot
    decode-test: a standards-valid file that Go's decoder refuses (an
    arithmetic-coded JPEG is the honest example) sails through the sniff and
    then aborts the render inside render.Image. So freshly fetched bytes are
    cached UNPROVEN, and only a render that actually survived the decode
    writes the ':ok' marker (see art_widget - render.Image decodes eagerly, so
    reaching the line after it IS the proof). Bytes without that marker are
    never handed to render.Image again: one undecodable body costs one aborted
    render, not an hour of them, and it can never outlive the speaker's return
    to health."""
    if url == "":
        return None
    ck = "snp:art:" + url
    cached = cache.get(ck)
    if cached != None:
        if cache.get(art_ok_key(url)) == None:
            # Cached but unproven: these bytes aborted the render that fetched
            # them (or an older build wrote them). Don't hand them to
            # render.Image again, and don't refetch either - the speaker would
            # just serve the same bytes. The speaker glyph until the TTL runs
            # out is the cheap, quiet answer.
            return None
        body = base64.decode(cached)
        if looks_like_image(body):
            return body
        return None

    if cache.get(ck + ":gate") != None:
        return None
    cache.set(ck + ":gate", "1", ttl_seconds = RETRY_TTL)

    resp = http.get(url, ttl_seconds = ART_TTL)
    if resp.status_code != 200:
        print("snp: art -> HTTP " + str(resp.status_code))
        return None
    body = resp.body()
    if not looks_like_image(body):
        print("snp: art bytes don't look like an image")
        return None
    cache.set(ck, base64.encode(body), ttl_seconds = ART_TTL)
    return body

def art_ok_key(url):
    """Marker that these art bytes have survived a render.Image decode."""
    return "snp:art:" + url + ":ok"

def looks_like_image(body):
    """Envelope sniff (JPEG/PNG/GIF): magic bytes at the front AND the
    format's end marker near the back. A header-only check waves truncated or
    garbage-after-magic bytes straight into render.Image, which aborts the
    whole render on undecodable data. It is a cheap filter, not a decoder -
    the real containment for 'passed the sniff, still won't decode' is the
    unproven-bytes rule in get_art.

    The end marker is searched across a window rather than demanded at a fixed
    offset, because trailing padding after the marker is common in the wild
    (art lifted out of ID3 APIC frames especially) and Go decodes those fine -
    a stricter sniff than the decoder just throws away art that would have
    rendered. The GIF window is tighter than the others: its trailer is a
    single byte (0x3B), so a wide window would match compressed data by
    accident. Byte values via elem_ords - Starlark string literals can't hold
    raw high bytes."""
    if len(body) < 50:
        return False
    head = list(body[0:4].elem_ords())
    if body.startswith("GIF8"):
        # GIF trailer 0x3B, allowing a little padding behind it
        for o in body[-16:].elem_ords():
            if o == 59:
                return True
        return False
    if head[0:3] == [255, 216, 255]:  # JPEG
        tail = list(body[-256:].elem_ords())
        for i in range(len(tail) - 1):  # EOI marker FF D9
            if tail[i] == 255 and tail[i + 1] == 217:
                return True
        return False
    if head == [137, 80, 78, 71]:  # PNG
        return body[-256:].find("IEND") >= 0
    return False

# ---------------------------------------------------- XML without a parser

def unescape(s):
    """One level of XML entity unescaping. &amp; strictly last, so one call
    peels exactly one layer of Sonos's nested escaping."""
    s = s.replace("&lt;", "<").replace("&gt;", ">")
    s = s.replace("&quot;", '"').replace("&apos;", "'")
    s = s.replace("&#34;", '"').replace("&#39;", "'")
    return s.replace("&amp;", "&")

def tag_text(doc, name):
    """Text of the first <name ...>...</name> element, by substring scan.
    Chosen over xpath.loads deliberately: a truncated or malformed document
    aborts the XML parser (and with it the render), while this returns ""
    for anything it can't find. Skips false prefix hits (<Track vs
    <TrackMetaData) and self-closed tags."""
    start = 0
    for _ in range(25):
        i = doc.find("<" + name, start)
        if i < 0:
            return ""
        after = i + 1 + len(name)
        nxt = doc[after:after + 1]
        if nxt != ">" and nxt != " " and nxt != "\t" and nxt != "\n" and nxt != "/":
            start = i + 1  # matched a longer tag name; keep looking
            continue
        j = doc.find(">", i)
        if j < 0:
            return ""
        if doc[j - 1:j] == "/":
            return ""  # self-closed: no text
        k = doc.find("</" + name + ">", j)
        if k < 0:
            return ""
        return doc[j + 1:k]
    return ""

# -------------------------------------------------------------------- views

def is_square():
    """True on a square panel, false on the 2:1 one.

    Branches on the panel's SHAPE, never its height: an aspect test is right
    at either scale (128x64 is wide, 128x128 is square) where `h == 64` is
    ambiguous between them. The slack keeps a merely tallish panel - 64x40 -
    on the wide branch.

    The SQ_* constants are absolute pixel counts on a 64-unit canvas, which a
    square panel always is: square panels are never 2x, so only the wide card
    scales."""
    w, h = canvas.size()
    return h * 2 > w + 16

def panel_card(art, title, artist, album, state, label, label_color, progress = -1, frames = MAX_FRAMES):
    """One card, two panels. Every state in this app - playing, radio, demo,
    unreachable - is a card, so the shape test lives here once."""
    if is_square():
        return square_card(art, title, artist, state, label, label_color, progress, frames)
    return card(art, title, artist, album, state, label, label_color, progress, frames)

def card(art, title, artist, album, state, label, label_color, progress, frames):
    """Cover on the left edge, text beside it, over the status bar.
    64x32: 22 + 1 + 1 + 8 = 32.
    128x64: 2 + 44 + 2 + 2 + 14 = 64."""
    texts = [line(title, WHITE, frames), line(artist, DIM, frames), line(album, FAINT, frames)]

    return render.Column(
        children = [
            gap(2 if IS_2X else 0),
            render.Row(
                children = [
                    render.Box(width = ART, height = ART, child = art),
                    render.Padding(pad = (SCALE, 0, 0, 0), child = stack_lines(texts)),
                ],
            ),
            gap(SCALE),
            progress_rule(progress),
            status_bar(state, label, label_color, frames),
        ],
    )

def square_card(art, title, artist, state, label, label_color, progress, frames):
    """The 64x64 card: same colours, same font, same status bar - but the
    cover stops being a thumbnail and becomes the picture, with the title and
    artist stacked full-width underneath."""
    return render.Column(
        children = [
            render.Box(width = 64, height = SQ_ART, child = art),
            stack_lines([sq_line(title, WHITE, frames), sq_line(artist, DIM, frames)]),
            progress_rule(progress),
            status_bar(state, label, label_color, frames),
        ],
    )

def stack_lines(lines):
    """Text lines, one pitch apart. tb-8 keeps its top row for accents, so a
    pitch of 7 leaves no row idle."""
    pitch = 16 if IS_2X else 7
    return render.Stack(
        children = [render.Padding(pad = (0, i * pitch, 0, 0), child = lines[i]) for i in range(len(lines))],
    )

def gap(height):
    return render.Padding(pad = (0, height, 0, 0), child = render.Row(children = []))

def progress_rule(progress):
    """One-pixel track progress. Uses the divider row, so the song text keeps
    its space. progress is 0-100, or -1 when the speaker has no duration."""
    width = 64 * SCALE
    height = SCALE
    if progress < 0:
        return render.Box(width = width, height = height, color = RULE)
    filled = width * progress // 100
    if filled <= 0:
        return render.Box(width = width, height = height, color = RULE)
    if filled >= width:
        return render.Box(width = width, height = height, color = GREEN)
    return render.Row(
        children = [
            render.Box(width = filled, height = height, color = GREEN),
            render.Box(width = width - filled, height = height, color = RULE),
        ],
    )

def status_bar(state, label, label_color, frames = MAX_FRAMES):
    """Play-state glyph and room name, one pixel apart."""
    mark, mark_w = glyph(state)
    label_w = 64 * SCALE - mark_w - SCALE
    return render.Box(
        width = 64 * SCALE,
        height = STATUS_H,
        child = render.Row(
            children = [
                render.Padding(pad = (0, SCALE, 0, 0), child = render.Box(width = mark_w, height = 5 * SCALE, child = mark)),
                render.Padding(
                    pad = (SCALE, STATUS_H - (12 if IS_2X else 8), 0, 0),
                    child = scroll(label, label_w, label_color, frames),
                ),
            ],
        ),
    )

def sq_line(text, color, frames):
    return render.Padding(pad = (2, 0, 0, 0), child = scroll(text, SQ_LINE_W, color, frames))

def line(text, color, frames):
    return scroll(text, LINE_W, color, frames)

def scroll(text, width, color, frames):
    return render.Marquee(width = width, child = render.Text(fit(text, width, frames), font = FONT, color = color))

def text_width(s):
    return render.Text(s, font = FONT).size()[0]

def fit(s, view, frames):
    """Elide to what one full marquee pass can actually show. A pass takes
    text width + viewport frames; past the 15s animation cap the marquee
    restarts mid-string and the tail is NEVER on screen, so an ellipsis is
    more honest. Cut on a codepoint boundary, so a unicode title can't be
    sliced into invalid UTF-8.

    A card that shares the turn is cut off by the next one anyway, so there it
    is enough for the end of the text to come into view for a second."""
    room = frames - view if frames == MAX_FRAMES else frames + view - 1000 // FRAME_DELAY
    if text_width(s) <= room:
        return s
    room -= text_width("...")
    out = ""
    for c in s.codepoints():
        room -= text_width(c)
        if room < 0:
            break
        out += c
    return out + "..."

def art_widget(url):
    """The art tile - and the only place bytes are proved decodable.
    render.Image DECODES EAGERLY, inside this call, so a body Go's decoder
    refuses aborts the render right here and the cache.set below never runs.
    Reaching that line is therefore proof the bytes decoded, and it is what
    promotes them from unproven to reusable for the rest of ART_TTL."""
    body = get_art(url)
    if body == None:
        return asset_image(SPEAKER)
    px = SQ_ART if is_square() else ART
    img = render.Image(src = body, width = px, height = px)
    cache.set(art_ok_key(url), "1", ttl_seconds = ART_TTL)
    return img

def asset_image(src):
    """One of the two embedded 16x16 pixel-art tiles, at the size its panel
    wants: 16 on the 2:1 panel, an exact 2x on the square one (SQ_ASSET), so
    the drawn pixels stay square inside the 40px art frame; likewise 32
    inside the 44px frame at 2x."""
    px = SQ_ASSET if is_square() else ASSET
    return render.Image(src = src, width = px, height = px)

def bitmap(rows, color):
    """Pixel art from strings: '#' is lit."""
    return render.Column(
        children = [
            render.Row(
                children = [
                    render.Box(width = SCALE, height = SCALE, color = color if row[i] == "#" else "#0000")
                    for i in range(len(row))
                ],
            )
            for row in rows
        ],
    )

def glyph(state):
    """The status bar's mark, and its width in pixels."""
    if state == "MUTED":  # a speaker with a cross
        rows, color = ["..#....", "###.#.#", "###..#.", "###.#.#", "..#...."], RED
    elif state == "PAUSED_PLAYBACK" or state == "PAUSED_RECORDING":
        rows, color = ["##.##"] * 5, AMBER
    elif state == "STOPPED":
        rows, color = ["....", "####", "####", "####", "####"], DIM
    else:  # PLAYING / TRANSITIONING
        rows, color = ["##..", "###.", "####", "###.", "##.."], GREEN
    return bitmap(rows, color), len(rows[0]) * SCALE

def demo_card():
    """Default config: no speaker address yet. Zero network - the art ships in the
    binary. Looks like the real thing, says so in the status bar."""
    return panel_card(
        asset_image(DEMO_ART),
        "Sunset Interlude",
        "The Analog Hearts",
        "Warm Static",
        "PLAYING",
        "DEMO - SET SPEAKER IP",
        AMBER,
    )

def idle_card(label):
    """Idle stays still: nothing here is worth a moving line."""
    rule = SCALE
    return render.Column(
        children = [
            render.Box(
                width = 64 * SCALE,
                height = canvas.height() - rule - STATUS_H,
                child = render.Text("Not playing", font = FONT, color = DIM),
            ),
            progress_rule(-1),
            status_bar("STOPPED", label, DIM),
        ],
    )

def unreachable_card(base, label, why):
    """Two ways to have no speaker, told apart: nothing answered at an address
    that could exist ('Speaker unreachable'), or the address itself is not one
    ('Check speaker IP' - a room name in the IP box)."""
    host = base.replace("http://", "").replace("https://", "")
    return panel_card(
        asset_image(SPEAKER),
        why,
        host,
        "",
        "STOPPED",
        label,
        DIM,
    )

# ------------------------------------------------------------------- schema

def room_options(ip):
    """Settings built from the household behind the typed address. The form
    calls this on every keystroke, so half-typed addresses are ignored."""
    host = ip.strip()
    if len([p for p in host.split(".") if p != ""]) < (4 if host.replace(".", "").isdigit() else 2):
        return []
    base = base_url(host)
    if not valid_host(base) or is_down(base):
        return []
    groups, _, _ = household(base)
    rooms = {m["id"]: m["room"] for g in groups for m in g["members"] if not m["hidden"]}
    if len(rooms) == 0:
        return []
    rooms = sorted(rooms.items(), key = lambda r: r[1])

    return [
        schema.Dropdown(
            id = "show",
            name = "Show",
            desc = "Follow the music shows whichever room is playing, or each in turn if there are several.",
            icon = "music",
            default = TYPED,
            options = [
                schema.Option(display = "The speaker above", value = TYPED),
                schema.Option(display = "Follow the music", value = FOLLOW),
            ] + [schema.Option(display = name, value = id) for id, name in rooms],
        ),
    ] + [
        schema.Toggle(
            id = "skip_" + id,
            name = "Skip " + name,
            desc = "Leave this room out when following the music.",
            icon = "volumeXmark",
            default = False,
        )
        for id, name in rooms
    ]

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "ip",
                name = "Speaker IP address",
                desc = "You only need one. Enter any Sonos speaker's address, e.g. 192.168.1.23, and your other rooms are listed below. To find it, look for About My System (or About Your System) in the Sonos app's settings, or check your router's device list.",
                icon = "server",
                default = "",
            ),
            schema.Text(
                id = "room",
                name = "Room label",
                desc = "Optional. Replaces the room name from Sonos. Not used when following the music.",
                icon = "tag",
                default = "",
            ),
            schema.Toggle(
                id = "hide_idle",
                name = "Hide when nothing is playing",
                desc = "Skip the app while the music is stopped or paused.",
                icon = "eyeSlash",
                default = True,
            ),
            schema.Toggle(
                id = "remote_art",
                name = "Allow art from the internet",
                desc = "Off by default: only art the speaker serves itself is fetched. Turn on if your stations' logos live on the web and this server has internet access.",
                icon = "globe",
                default = False,
            ),
            schema.Generated(
                id = "rooms",
                source = "ip",
                handler = room_options,
            ),
        ],
    )
