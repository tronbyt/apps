"""
Applet: Muni Board
Summary: SF Muni arrivals for two stops
Description: Two San Francisco Muni lines at a glance. Each line gets a colored route badge, the stop
and where the bus or train is headed, the direction (IN/OUT or an arrow) and minutes until the next
three arrivals. Pick stops by searching a location in settings. Needs a free 511.org API key.
Author: Bobby Schimm
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("math.star", "math")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

# ---- tokens -------------------------------------------------------------------------------------
NIGHT = "#000000"
WHITE = "#FFFFFF"
DEFAULT_COLORS = ["#FF4F6E", "#2EC4F0"]

# Muni Metro and streetcar lines: name and color (brightened a little to read on LEDs).
RAIL = {
    "J": ("CHURCH", "#F0961E"),
    "K": ("INGLESIDE", "#5FB0D8"),
    "L": ("TARAVAL", "#B65BD0"),
    "M": ("OCEANVIEW", "#1FB866"),
    "N": ("JUDAH", "#3D8BE6"),
    "T": ("THIRD ST", "#F0304F"),
    "F": ("MARKET", "#F2D64B"),
}

AGENCY = "SF"
FETCH_TTL = 180  # seconds per stop; 2 stops -> 40 requests/hour, under 511's 60/hour per key
SHOWN = 3
MARGIN = 2  # left margin, px
TOP = 0  # top margin, px
PLATE_W = 15
PLATE_H = 13
TEXT_X = MARGIN + PLATE_W + 2  # where names and times start
PAUSE_FRAMES = 40  # stop name holds still 2 s (40 x 50 ms) before it scrolls
STACK_X = MARGIN + 14  # text start in the stacked layout (small plates)

# Muni's own line names (from its public GTFS feed), used for the "Line name" option.
ROUTE_NAMES = {
    "1": "CALIFORNIA",
    "12": "FOLSOM-PACIFIC",
    "14": "MISSION",
    "14R": "MISSION RAPID",
    "15": "BAYVIEW HUNTERS POINT EXPRESS",
    "18": "46TH AVENUE",
    "19": "POLK",
    "1X": "CALIFORNIA EXPRESS",
    "2": "SUTTER",
    "22": "FILLMORE",
    "23": "MONTEREY",
    "24": "DIVISADERO",
    "25": "TREASURE ISLAND",
    "27": "BRYANT",
    "28": "19TH AVENUE",
    "28R": "19TH AVENUE RAPID",
    "29": "SUNSET",
    "30": "STOCKTON",
    "30X": "MARINA EXPRESS",
    "31": "BALBOA",
    "33": "ASHBURY-18TH ST",
    "35": "EUREKA",
    "36": "TERESITA",
    "37": "CORBETT",
    "38": "GEARY",
    "38R": "GEARY RAPID",
    "39": "COIT",
    "43": "MASONIC",
    "44": "O'SHAUGHNESSY",
    "45": "UNION-STOCKTON",
    "48": "QUINTARA-24TH STREET",
    "49": "VAN NESS-MISSION",
    "5": "FULTON",
    "52": "EXCELSIOR",
    "54": "FELTON",
    "55": "DOGPATCH",
    "56": "RUTLAND",
    "57": "PARKMERCED",
    "58": "LAKE MERCED",
    "5R": "FULTON RAPID",
    "6": "HAYES-PARNASSUS",
    "66": "QUINTARA",
    "67": "BERNAL HEIGHTS",
    "7": "HAIGHT-NORIEGA",
    "714": "BART EARLY BIRD",
    "8": "BAYSHORE",
    "8AX": "BAYSHORE A EXPRESS",
    "8BX": "BAYSHORE B EXPRESS",
    "9": "SAN BRUNO",
    "90": "SAN BRUNO OWL",
    "91": "3RD-19TH AVE OWL",
    "9R": "SAN BRUNO RAPID",
    "CA": "CALIFORNIA STREET CABLE CAR",
    "F": "MARKET & WHARVES",
    "J": "CHURCH",
    "K": "INGLESIDE",
    "L": "TARAVAL",
    "LOWL": "OWL TARAVAL",
    "M": "OCEAN VIEW",
    "N": "JUDAH",
    "NOWL": "OWL JUDAH",
    "PH": "POWELL-HYDE CABLE CAR",
    "PM": "POWELL-MASON CABLE CAR",
    "T": "THIRD",
}

# ---- data ---------------------------------------------------------------------------------------
def _parse_time(ts):
    """Parse 511's RFC3339 timestamps (they may carry fractional seconds)."""
    if not ts:
        return None
    t = ts.find("T")
    if t < 0:
        return None
    tail = ts[t:]
    dot = tail.find(".")
    if dot >= 0:
        end = dot + 1
        for _ in range(12):
            if end < len(tail) and tail[end].isdigit():
                end += 1
        tail = tail[:dot] + tail[end:]
    return time.parse_time(ts[:t] + tail)

def _first(v):
    if type(v) == "list":
        return v[0] if v else ""
    return v or ""

def _visits(body):
    i = body.find("{")  # 511 prefixes a byte-order mark
    if i < 0:
        return None
    data = json.decode(body[i:])
    sd = data.get("ServiceDelivery") or (data.get("Siri") or {}).get("ServiceDelivery") or {}
    smd = sd.get("StopMonitoringDelivery") or {}
    if type(smd) == "list":
        smd = smd[0] if smd else {}
    return smd.get("MonitoredStopVisit") or []

def _arrivals(visits, line):
    """Buses for one line: (arrival_unix, 'IN'/'OUT'/'', published name, destination, stop name)."""
    out = []
    for v in visits:
        mvj = v.get("MonitoredVehicleJourney") or {}
        ref = str(mvj.get("LineRef") or "").upper()
        if line and ref != line.upper():
            continue
        call = mvj.get("MonitoredCall") or {}
        t = _parse_time(call.get("ExpectedArrivalTime") or call.get("ExpectedDepartureTime") or call.get("AimedArrivalTime"))
        if t == None:
            continue
        d = str(mvj.get("DirectionRef") or "").upper()
        d = "IN" if d.startswith("I") else ("OUT" if d.startswith("O") else "")
        out.append((
            t.unix,
            d,
            str(_first(mvj.get("PublishedLineName"))),
            str(_first(mvj.get("DestinationName"))),
            str(_first(call.get("StopPointName"))),
            ref,
        ))
    return sorted(out, key = lambda a: a[0])

def _fetch(api_key, stop, line):
    url = "https://api.511.org/transit/StopMonitoring?api_key=%s&agency=%s&stopCode=%s&format=json" % (api_key, AGENCY, stop)
    resp = http.get(url, ttl_seconds = FETCH_TTL)
    if resp.status_code != 200:
        return None
    visits = _visits(resp.body() or "")
    if visits == None:
        return None
    return _arrivals(visits, line)

def _demo(n, now):
    """Sample arrivals for previews (config demo=1, or demo=leave to show the blink)."""
    base = now.unix
    if n == 1:
        return [(base + s, "IN", "", "Embarcadero Station", "Duboce Ave & Church St", "N") for s in [180, 660, 1320]]
    return [(base + s, "OUT", "", "Ocean Beach", "Geary Blvd & Masonic Ave", "38R") for s in [240, 900, 1740]]

# ---- view ---------------------------------------------------------------------------------------
def _at(x, y, child):
    return render.Padding(pad = (x, y, 0, 0), child = child)

def _px(x, y, w, h, c):
    return _at(x, y, render.Box(width = w, height = h, color = c))

def _arrow(d, c):
    """5x5 arrow: right = inbound, left = outbound, nothing if 511 gave no direction."""
    if d not in ("IN", "OUT"):
        return render.Box(width = 5, height = 5)
    head = 3 if d == "IN" else 1
    return render.Stack(children = [
        render.Box(width = 5, height = 5),
        _px(0, 2, 5, 1, c),
        _px(head, 1, 1, 3, c),
        _px(2, 0, 1, 1, c),
        _px(2, 4, 1, 1, c),
    ])

# Hand-drawn 5x5 letters for the rail badges: the 3x5 font makes N, M and H look alike.
GLYPHS = {
    "J": ["XXXXX", "...X.", "...X.", "X..X.", ".XX.."],
    "K": ["X...X", "X..X.", "XXX..", "X..X.", "X...X"],
    "L": ["X....", "X....", "X....", "X....", "XXXXX"],
    "M": ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"],
    "N": ["X...X", "XX..X", "X.X.X", "X..XX", "X...X"],
    "T": ["XXXXX", "..X..", "..X..", "..X..", "..X.."],
    "F": ["XXXXX", "X....", "XXXX.", "X....", "X...."],
}

def _glyph(letter, c):
    kids = [render.Box(width = 5, height = 5)]
    for y, row in enumerate(GLYPHS[letter]):
        for x in range(5):
            if row[x] == "X":
                kids.append(_px(x, y, 1, 1, c))
    return render.Stack(children = kids)

def _ink_for(c):
    """White letter on most colors; dark on very light ones like the F's yellow."""
    h = c.lstrip("#")
    if len(h) != 6:
        return WHITE
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return NIGHT if (299 * r + 587 * g + 114 * b) // 1000 > 180 else WHITE

def _lighter(c):
    """The plate's border: the line color mixed halfway toward white."""
    h = c.lstrip("#")
    if len(h) != 6:
        return c
    v = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
    hexd = "0123456789ABCDEF"
    out = "#"
    for x in v:
        m = x + (255 - x) // 2
        out += hexd[m // 16] + hexd[m % 16]
    return out

def _plate(route, c, text_style, edge_style = "light"):
    """15x13 plate with rounded corners and a lighter edge; big number or train letter.
    text_style 'white' = white (dark on very light colors like the F's yellow); 'dark' = always dark."""
    ink = NIGHT if text_style == "dark" else _ink_for(c)
    edge = {"white": WHITE, "none": c}.get(edge_style, _lighter(c))
    w, h = PLATE_W, PLATE_H
    if len(route) <= 2:
        font, cw, top = "6x10", 6, 2
    elif len(route) == 3:
        font, cw, top = "5x8", 5, 3
    else:
        font, cw, top = "tom-thumb", 4, 4
    tw = cw * len(route) - 1
    return render.Stack(children = [
        render.Box(width = w, height = h),
        _px(1, 0, w - 2, h, edge),
        _px(0, 1, w, h - 2, edge),
        _px(1, 1, w - 2, h - 2, c),
        _at(max(0, (w - tw) // 2), top, render.Text(route, font = font, color = ink)),
    ])

def _plate_small(route, c, text_style):
    """11x7 plate for the stacked layout. Trains get a hand-drawn 5x5 letter, buses their number."""
    ink = NIGHT if text_style == "dark" else _ink_for(c)
    if len(route) == 1 and route in GLYPHS:
        mark = _at(3, 1, _glyph(route, ink))
    else:
        ink_w = 4 * len(route) - 1
        mark = _at(max(0, (11 - ink_w) // 2), 1, render.Text(route, font = "tom-thumb", color = ink))
    return render.Stack(children = [
        render.Box(width = 11, height = 7, color = c),
        _px(0, 0, 1, 1, NIGHT),
        _px(10, 0, 1, 1, NIGHT),
        _px(0, 6, 1, 1, NIGHT),
        _px(10, 6, 1, 1, NIGHT),
        mark,
    ])

def _blink(child, w, h):
    # 0.5 s on / 0.5 s off at 50 ms per frame.
    return render.Animation(children = [child] * 10 + [render.Box(width = w, height = h)] * 10)

SUFFIXES = [" STREET", " ST", " AVENUE", " AVE", " BOULEVARD", " BLVD", " DRIVE", " DR", " WAY", " TERRACE", " TER"]

def _sign(place):
    """Shorten a street name the way Muni signs do: 'Duboce Ave & Church St' -> 'DUBOCE/CHURCH'."""
    s = place.upper().replace(" & ", "/").replace(" + ", "/").replace("&", "/")
    parts = []
    for p in s.split("/"):
        p = p.strip()
        for suf in SUFFIXES:
            if p.endswith(suf) and len(p) > len(suf):
                p = p[:-len(suf)]
                break
        parts.append(p)
    return "/".join([p for p in parts if p])

# Muni line endpoints (from Muni's GTFS headsigns) -> the neighborhood people know them by.
# Each entry: words that must all appear in 511's destination, then the area to show.
AREAS = [
    (["MASONIC"], "HAIGHT-ASHBURY"),
    (["TWIN PEAKS"], "TWIN PEAKS"),
    (["POTRERO", "25TH"], "MISSION"),
    (["SACRAMENTO", "CHERRY"], "PRESIDIO HEIGHTS"),
    (["ARGUELLO"], "INNER RICHMOND"),
    (["EMBARCADERO"], "DOWNTOWN"),
    (["BALBOA PARK"], "BALBOA PARK"),
    (["ZOO"], "SF ZOO"),
    (["OCEAN BEACH"], "OCEAN BEACH"),
    (["CALTRAIN"], "CALTRAIN"),
    (["BALLPARK"], "CALTRAIN"),
    (["23RD", "THIRD"], "DOGPATCH"),
    (["MARIN", "THIRD"], "BAYVIEW"),
    (["SUNNYDALE"], "VISITACION VALLEY"),
    (["CHINATOWN"], "CHINATOWN"),
    (["FISHERMAN"], "FISHERMAN'S WHARF"),
    (["WHARF"], "FISHERMAN'S WHARF"),
    (["CASTRO"], "CASTRO"),
    (["DUBOCE"], "DUBOCE TRIANGLE"),
    (["WEST PORTAL"], "WEST PORTAL"),
    (["WESTPORTAL"], "WEST PORTAL"),
    (["FOLSOM"], "SOMA"),
]

def _area(dest):
    """Neighborhood for a destination; falls back to the shortened street name."""
    d = dest.upper()
    for words, area in AREAS:
        hit = True
        for w in words:
            if w not in d:
                hit = False
        if hit:
            return area
    return _sign(dest)

def _headline(name, color, font = "tom-thumb", cw = 4, x = TEXT_X):
    """Stop name in the line color; scrolls like a destination sign when it doesn't fit,
    after holding still for PAUSE_FRAMES so you can read the start."""
    text = render.Text(name, font = font, color = color)
    w = 64 - x
    if cw * len(name) - 1 <= w:
        return text

    # Tronbyt shows each app ~15 s (300 frames); shorten the pause for very long names so the scroll finishes.
    size = cw * len(name)
    pause = max(0, min(PAUSE_FRAMES, 290 - w - size))
    return render.Marquee(width = w, child = text, offset_start = 0, delay = pause)

def _band(y, route, name, color, direction, times, message, leave_now, opts):
    """Classic layout (from the original app): big plate; stop name on top; direction and times below."""
    kids = [
        _at(MARGIN, y + 1, _plate(route, color, opts["text"], opts["edge"])),
        _at(TEXT_X, y + 2, _headline(name, color)),
    ]
    if message:
        kids.append(_at(TEXT_X, y + 9, render.Text(message, font = "tom-thumb", color = WHITE)))
        return kids

    parts = []
    if direction in ("IN", "OUT"):
        if opts["dir"] == "arrows":
            parts.append(render.Padding(pad = (0, 0, 0, 1), child = _arrow(direction, WHITE)))
        else:
            parts.append(render.Text(direction, font = "tom-thumb", color = WHITE))
    for i, m in enumerate(times):
        if parts:
            parts.append(render.Box(width = 3, height = 1))
        text = render.Text(m, font = "tom-thumb", color = color)
        if i == 0 and leave_now:
            text = _blink(text, 4 * len(m), 6)
        parts.append(text)
    kids.append(_at(TEXT_X, y + 9, render.Row(children = parts)))
    return kids

def _band_stacked(y, route, name, color, direction, times, message, leave_now, opts):
    """Stacked layout: small plate and big name on top; arrow or IN/OUT under the plate; big white times."""
    y = y + 1
    kids = [
        _at(MARGIN, y, _plate_small(route, color, opts["text"])),
        _at(STACK_X, y - 1, _headline(name, color, "5x8", 5, STACK_X)),
    ]
    if direction in ("IN", "OUT"):
        if opts["dir"] == "arrows":
            kids.append(_at(MARGIN + 3, y + 9, _arrow(direction, color)))
        else:
            tw = 4 * len(direction) - 1
            kids.append(_at(MARGIN + (11 - tw) // 2, y + 9, render.Text(direction, font = "tom-thumb", color = WHITE)))
    if message:
        kids.append(_at(STACK_X, y + 7, render.Text(message, font = "5x8", color = WHITE)))
        return kids

    # Times flow from under the name: 3 px gap, colored dot, 3 px gap.
    x = STACK_X
    for i, m in enumerate(times):
        if i > 0:
            kids.append(_px(x + 3, y + 11, 1, 1, color))
            x += 7
        w = 5 * len(m) - 1
        text = render.Text(m, font = "5x8", color = WHITE)
        if i == 0 and leave_now:
            text = _blink(text, w + 1, 8)
        kids.append(_at(x, y + 7, text))
        x += w
    return kids

def is_square():
    """True on a 64x64 panel. Panels are told apart by shape, never by size (128x64 is also 64 tall)."""
    w, h = canvas.size()
    return h == w

def _dest_row(y, text, x):
    """Square panels: where it's headed gets its own row under the times."""
    label = render.Text(text, font = "tom-thumb", color = WHITE)
    w = 64 - x
    if 4 * len(text) - 1 > w:
        label = render.Marquee(width = w, child = label, offset_start = 0, delay = PAUSE_FRAMES)
    return _at(x, y, label)

STOP_DATA = """14675;Folsom St & 22nd St;3775595;-12241433;12I
14676;Folsom St & 22nd St;3775546;-12241448;12O
14677;Folsom St & 24th St;3775276;-12241402;12I
14680;Folsom St & 25th St;3775100;-12241405;12O,67O
14681;Folsom St & 25th St;3775083;-12241384;12I,67I
14686;Folsom St & Bessie St;3774687;-12241362;67O
14687;Folsom St & Cortland Ave;3773888;-12241330;67I
14688;Folsom St & Cortland Ave;3773880;-12241337;67O
14689;Folsom St & Crescent Ave;3773494;-12241365;67I
14690;Folsom St & Crescent Ave;3773483;-12241372;67O
14695;Folsom St & Ogden St;3773605;-12241352;67I
14696;Folsom St & Ogden St;3773579;-12241364;67O
14697;Folsom St & Precita Ave;3774710;-12241349;67I
14698;Folsom St & Stoneman St;3774532;-12241336;67I
14699;Folsom St & Stoneman St;3774521;-12241345;67O
14700;Folsom St & Tompkins St;3773718;-12241344;67I
14701;Folsom St & Tompkins St;3773716;-12241352;67O
14702;Font & Tapia/Arballo-SFSU;3772166;-12248205;57I
14703;Font & Arballo / Tapia-SFSU;3772195;-12248262;57O
14704;Font Blvd & Chumasero Dr;3771519;-12247309;57I
14705;Font Blvd & Cambon Dr;3771586;-12247423;57I
14706;Font Blvd & Cambon Dr;3771595;-12247472;57O
14707;Font Blvd & Gonzalez Dr;3771675;-12247571;57I
14709;Font Blvd & Juan Bautista Cir;3771768;-12247716;57I
14710;Font Blvd & Serrano Dr;3771955;-12247954;57I
14712;Font & Holloway/Tapia-SFSU;3772060;-12248081;57I
14714;Frederick St & Arguello Blvd;3776606;-12245760;7O
14715;Frederick St & Ashbury St;3776726;-12244669;6O
14716;Frederick St & Ashbury St;3776714;-12244646;6I
14717;Frederick St & Clayton St;3776710;-12244792;6O
14718;Frederick St & Stanyan St;3776641;-12245326;7O
14719;Frederick St & Willard St;3776621;-12245491;7O
14720;Frederick St & Willard St;3776609;-12245470;7I
14723;Fremont St & Mission St;3779038;-12239645;25I
14725;Fremont St & Market St;3779165;-12239815;5O,7O,38O,38RO,5RO
14726;Don Chee Way/Steuart St;3779398;-12239356;FO,FBUSO,LOWLO,NOWLO
14727;Don Chee Way/Steuart St;3779392;-12239344;FI,FBUSI,LOWLI
14729;Marina Blvd & Laguna St;3780512;-12243218;43O
14730;Fulton St & 4th Ave;3777395;-12246166;5O
14731;Fulton St & 4th Ave;3777384;-12246125;5I
14732;Fulton St & 6th Ave;3777364;-12246385;5O,5RO
14733;Fulton St & 6th Ave;3777353;-12246384;5I,5RI
14734;Fulton St & 8th Ave;3777347;-12246605;5O,5RO
14735;Fulton St & 8th Ave;3777332;-12246574;5I,5RI
14736;Fulton St & 10th Ave;3777335;-12246839;5O,5RO
14737;Fulton St & 10th Ave;3777325;-12246761;5I,5RI
14742;Fulton St & 18th Ave;3777296;-12247678;5O,5RO
14746;Fulton St & 22nd Ave;3777276;-12248134;5O,5RO
14747;Fulton St & 22nd Ave;3777266;-12248061;5I,5RI
14748;Fulton St & 25th Ave;3777259;-12248431;5O,5RO
14749;Fulton St & 25th Ave;3777255;-12248410;5I,5RI
14751;Fulton St & 28th Ave;3777235;-12248717;5I,5RI
14753;Fulton St & 30th Ave;3777224;-12248919;5I,5RI
14755;Geary Blvd & Park Presidio Blvd;3778067;-12247280;38O,38RO
14756;Geary Blvd & Park Presidio Blvd;3778064;-12247183;38I,38RI
14757;Geary St & Powell St/Union Square;3778740;-12240839;38O,38RO
14758;Geary Blvd & Presidio Ave;3778254;-12244669;38O,38RO
14760;Geary Blvd & Scott St;3778385;-12243776;38O
14761;Geary Blvd & Scott St;3778362;-12243767;38I
14762;Geary Blvd & Spruce St;3778185;-12245308;38O
14763;Geary Blvd & Spruce St;3778160;-12245326;38I
14764;Geary Blvd & Stanyan St;3778126;-12245643;38I
14765;Geary Blvd & St Joseph'S Ave;3778280;-12244254;38I
14766;Geary St & Stockton St/Union Square;3778763;-12240657;38O,38RO
14767;Geary St & Taylor St;3778698;-12241168;38O
14768;Geary Blvd & Van Ness Ave;3778574;-12242158;38O,38RO
14769;Geary Blvd & Webster St/Japantown;3778464;-12243102;38O
14771;Concourse Dr at Acad of Sciences;3777044;-12246615;44I
14772;Tea Garden Dr/DeYoung Museum;3777053;-12246892;44O
14773;Golden Gate Bridge/Parking Lot;3780756;-12247502;28I,28O
14776;Golden Gate Br Tunnel/Merchant Rd;3780667;-12247587;28I,28O
14779;Great Hwy near Beach Chalet;3776788;-12251028;18I
14780;Great Hwy near Beach Chalet;3776737;-12251046;18O
14781;Lower Great Hwy & Rivera St;3774544;-12250755;48I
14783;Gilman Ave & 3rd St;3772246;-12239542;29I
14784;Gilman Ave & Griffith St;3771823;-12238827;29I
14785;Gilman Ave & Ingalls St;3772035;-12239173;29I
14786;Gilman Ave & Jennings St;3772141;-12239360;29I
14787;San Jose Ave/Glen Park Station;3773253;-12243342;JI
14788;San Jose Ave/Glen Park Station;3773240;-12243386;JO
14792;Gennessee St & Flood Ave;3772995;-12245120;43O
14795;1650 Geneva Ave;3771187;-12242819;8O,91O,8BXO
14796;1650 Geneva Ave;3771174;-12242829;8I,91I,8BXI
14798;1721 Geneva Ave;3771108;-12242627;8O,91O,8BXO
14799;1750 Geneva Ave;3771072;-12242576;8I,91I,8BXI
14803;Geneva Ave/Balboa Park BART;3772080;-12244674;8O,43I,54O,91O,8BXO
14805;Geneva Ave/Balboa Park BART;3772095;-12244738;8I,43O,54I,91I,714I,8BXI
14808;Geneva Ave & Castillo St;3770794;-12241827;9O,9RO
14809;Geneva Ave & Castillo St;3770770;-12241841;9I,9RI
14810;Geneva Ave & Cayuga Ave;3771893;-12244355;8O,43I,54O,91O,8BXO
14811;Geneva Ave & Cayuga Ave;3771872;-12244355;8I,43O,54I,91I,8BXI
14817;Kiska Rd & Reardon Rd;3773004;-12237711;15I,15O,54I
14818;Kearny St & Bush St;3779100;-12240398;8I,8AXI,8BXI
14819;Kearny St & California St;3779288;-12240436;8I,8AXI,8BXI
14820;Kearny St & Clay St/Chinatown;3779470;-12240474;8I,8AXI,8BXI
14821;Kearny St & Geary St;3778805;-12240346;8I,30O,45O,91I,8AXI,8BXI,TBUSO
14822;Kearny St & Jackson St/Chinatown;3779613;-12240503;8I,8AXI,8BXI
14823;Kearny St & North Point St;3780718;-12240721;8O,8BXO
14824;Kearny St & Pacific Ave;3779733;-12240527;8AXO
14826;Kearny St & Sutter St;3778975;-12240372;8I,8AXI,8BXI
14827;Kiska Rd & Dormitory Rd;3772988;-12237527;15I,15O,54I
14828;LAKE MERCED & JOHN MUIR;3770822;-12248553;58O
14829;JOHN MUIR & LAKE MERCED;3770854;-12248580;58I
14833;Lake Merced Blvd & Font Blvd;3772454;-12248476;57I
14836;Lake Merced Blvd & Lake Merced Hills Blvd;3771187;-12248524;58O
14837;Lake Merced Blvd & Lake Merced Hills Blvd;3771108;-12248551;58I
14838;Lake Merced & Middlefield Dr;3772963;-12248640;18I,29I,58O
14839;Lake Merced & Middlefield Dr;3772944;-12248629;18O,29O,58I
14840;Lake Merced Blvd/SFSU;3772606;-12248434;57O
14842;La Playa St & Cabrillo St;3777321;-12250999;5O,5RO
14843;La Playa St & Cabrillo St;3777321;-12251006;5I,18O,5RI
14844;La Playa St & Fulton St;3777169;-12250984;5O,18I,5RO
14845;Larkin St & Beach St;3780635;-12242208;19I
14846;Larkin St & Eddy St;3778323;-12241742;19I
14847;Larkin St & Golden Gate Ave;3778169;-12241711;19I
14848;Larkin St & Grove St;3777890;-12241654;19I
14851;Larkin St & O'Farrell St;3778508;-12241779;19I
14852;Lawton St & 7th Ave;3775861;-12246409;43I,44I
14853;Lawton St & 7th Ave;3775847;-12246388;43O,44O
14854;Lawton St & 9th Ave;3775852;-12246580;43I,44I
14855;Lawton St & 9th Ave;3775839;-12246605;66I
14856;Lawton St & 11th Ave;3775840;-12246793;66O
14857;Lawton St & 11th Ave;3775824;-12246812;66I
14858;Lawton St & Funston Ave;3775830;-12247008;66O
14859;Lawton St & Funston Ave;3775820;-12247003;66I
14860;Lawton St & Lomita Ave;3775913;-12247227;66O
14861;Lawton St & Lomita Ave;3775916;-12247269;66I
14862;Leavenworth St & Bush St;3778915;-12241527;27I
14863;Leavenworth St & California St;3779109;-12241567;27I
14864;Leavenworth St & Clay St;3779295;-12241604;27I
14865;Leavenworth St & Geary St;3778643;-12241470;27I
14866;Leavenworth St & Jackson St;3779465;-12241638;27I
14867;Leavenworth St & O'Farrell St;3778550;-12241453;27I
14868;Leavenworth St & Pine St;3779016;-12241548;27I
14869;Leavenworth St & Post St;3778731;-12241488;27I
14870;Leavenworth St & Sacramento St;3779206;-12241586;27I
14871;Leavenworth St & Sutter St;3778825;-12241509;27I
14873;Legion of Honor;3778502;-12249959;18O
14874;Legion of Honor;3778498;-12249969;18O
14876;Laguna Honda Blvd & Balceta Ave;3774537;-12245709;43I
14877;Laguna Honda Blvd & Balceta Ave;3774529;-12245718;43O
14878;Laguna Honda Blvd & Clarendon Ave;3775112;-12246135;36I,43O,44O
14881;Geneva Ave & Howth St;3772212;-12244998;8O,43I,91O,8BXO
14882;Geneva Ave & Howth St;3772198;-12245007;8I,43O,91I,8BXI
14883;Geneva Ave & Madrid St;3771477;-12243759;8I,43O,54I,91I,8BXI
14884;Geneva Ave & Madrid St;3771514;-12243803;8O,43I,54O,91O,8BXO
14886;Geneva Ave & Mission St;3771647;-12244087;8O,43I,54O,91O,8BXO
14888;Geneva Ave & Munich St;3771295;-12243303;8I,91I,8BXI
14889;Geneva Ave & Moscow St;3771333;-12243396;8O,54O,91O,8BXO
14890;Geneva Ave & Naples St;3771436;-12243634;8O,54O,91O,8BXO
14891;Geneva Ave & Naples St;3771403;-12243596;8I,54I,91I,8BXI
14894;Geneva Ave & Prague St;3771288;-12243207;8O,91O,8BXO
14895;Geneva Ave & Rio Verde St;3770694;-12241553;9I,9RI
14899;Geneva Ave & Santos St / Cow Palace;3770837;-12241989;9O,9RO
14900;Geneva Ave & Santos St / Cow Palace;3770848;-12242035;8O,91O,8BXO
14901;Geneva Ave & Santos St / Cow Palace;3770821;-12242002;8I,9I,91I,8BXI,9RI
14905;Gough St & Sacramento St;3779104;-12242577;1I
14908;Grafton Ave & Capitol Ave;3771995;-12245929;29O
14910;Grafton Ave & Granada Ave;3771996;-12245725;29O
14911;Grafton Ave & Harold Ave;3772008;-12245300;54O
14912;Grafton Ave & Jules Ave;3771995;-12246133;29O
14913;Grafton Ave & Lee St;3771999;-12245421;54I
14915;Grafton Ave & Plymouth Ave;3771996;-12245623;29O
14920;Grove St & Gough St;3777775;-12242331;6I
14921;Grove St & Laguna St;3777738;-12242632;6I
14923;Grove St & Van Ness Ave;3777819;-12241974;6I
14924;Grand View Ave & 21st St;3775504;-12244043;35I
14934;Gateview Ave & Bayside Dr;3782985;-12237525;25I
14935;Gateview Ave & Mason Ct;3782818;-12237722;25I
14936;Gateview Ave & Northpoint Dr;3782982;-12237348;25I
14937;Hahn St & Sunnydale Ave;3771201;-12241590;91I
14938;Hahn St & Sunnydale Ave;3771202;-12241605;8O,56O,91O,8BXO
14940;Haight St & Baker St;3777089;-12244068;7O,NOWLO
14941;Haight St & Buchanan St;3777256;-12242736;7O
14942;Haight St & Buchanan St;3777243;-12242732;7I
14943;Haight St & Buena Vista East Ave;3777075;-12244055;7I,NOWLI
14946;Haight St & Clayton St;3776984;-12244873;7O,33I,37O,43O,NOWLO
14947;Haight St & Clayton St;3776978;-12244843;7I,33O,37I,43I,NOWLI
14950;Haight St & Divisadero St;3777129;-12243737;7O,NOWLO
14951;Haight St & Divisadero St;3777123;-12243674;7I,NOWLI
14952;Haight St & Fillmore St;3777214;-12243076;7O,NOWLO
14953;Haight St & Fillmore St;3777210;-12243035;7I
14954;Haight St & Gough St;3777318;-12242255;7O
14955;Haight St & Laguna St;3777276;-12242584;7O
14957;Haight St & Masonic Ave;3777023;-12244548;7O,NOWLO
14958;Haight St & Masonic Ave;3777020;-12244529;7I,NOWLI
14960;Haight St & Pierce St;3777172;-12243404;7O,NOWLO
14961;Haight St & Pierce St;3777163;-12243354;7I,NOWLI
14962;Haight St & Stanyan St;3776933;-12245284;7O,33I
14963;Haight St & Stanyan St;3776917;-12245308;7I,33O
14964;Hampshire St & 24th St;3775283;-12240722;33I
14966;Harrison St & 2nd St;3778419;-12239545;12O
14967;Harrison St & 3rd St;3778244;-12239768;12O
14968;Harrison St & 4th St;3778067;-12239991;8O,12O,45I,8AXO,8BXO
14969;Harrison St & 5th St;3777891;-12240214;8O,12O,8AXO,8BXO
14970;Harrison St & 6th St;3777715;-12240436;8O,12O,8AXO,8BXO
14971;Harrison St & 7th St;3777550;-12240644;12O
14972;Harrison St & 8th St;3777387;-12240851;12O
14973;Harrison St & 9th St;3777240;-12241037;12O,27O
14976;Hawes St & Gilman Ave;3771920;-12239001;29I
14979;Hayes St & Baker St;3777457;-12244150;6O
14980;Hayes St & Baker St;3777451;-12244126;6I
14983;Hayes St & Buchanan St;3777626;-12242827;6O
14984;Hayes St & Buchanan St;3777624;-12242756;6I
14985;Hayes St & Central Ave;3777420;-12244430;6O
14991;Hayes St & Divisadero St;3777500;-12243794;6O
14992;Hayes St & Divisadero St;3777490;-12243791;6I
14993;Hayes St & Fillmore St;3777584;-12243156;6O
14994;Hayes St & Fillmore St;3777580;-12243083;6I
14996;Hayes St & Gough St;3777689;-12242333;6O
14997;Hayes St & Larkin St;3777771;-12241685;6O
14998;Hayes St & Laguna St;3777653;-12242615;6O
15000;Hayes St & Lyon St;3777429;-12244286;6I
15001;Hayes St & Masonic Ave;3777398;-12244599;6O
15002;Hayes St & Masonic Ave;3777393;-12244600;6I
15003;Hayes St & Pierce St;3777547;-12243444;6O
15004;Hayes St & Pierce St;3777541;-12243418;6I
15011;Hayes St & Steiner St;3777563;-12243320;6O
15012;Hayes St & Steiner St;3777563;-12243248;6I
15013;Hayes St & Van Ness Ave;3777729;-12242019;6O
15014;Hayes St & Webster St;3777606;-12242988;6O
15015;Hayes St & Webster St;3777604;-12242919;6I
15017;Hermann St & Fillmore St;3777031;-12242993;22I,NOWLO
15018;Hermann St & Fillmore St;3777025;-12242970;22O,NOWLI
15020;Halleck St/Army Headquarters;3780201;-12245450;43O,43I
15029;Holyoke St & Wayland St;3772522;-12240812;54O
15030;Holyoke St & Wayland St;3772507;-12240798;54I
15031;Hoffman Ave & 22nd St;3775401;-12244089;35I
15032;Hoffman Ave & 23rd St;3775241;-12244074;35I
15034;Holloway Ave & Beverly St;3772161;-12247180;29O
15036;Holloway Ave & Junipero Serra Blvd;3772159;-12247295;29I
15037;Holloway Ave & Junipero Serra Blvd;3772148;-12247271;29O
15038;Howth St & Geneva Ave;3772193;-12245028;54O
15039;Howth St & Mt Vernon Ave;3771978;-12245164;54O
15040;Howth St & Niagra Ave;3772063;-12245110;54O
15041;Hudson Ave & 3rd St;3774034;-12238872;44I
15042;Hudson Ave & Ardath Ct;3773454;-12238300;54I
15043;Hudson Ave & Cashmere St;3773596;-12238354;15O,54I
15044;Hudson Ave & Ingalls St;3773250;-12237991;15I,44I
15045;Hudson Ave & Ingalls St;3773239;-12237969;15O,44O,54I
15046;Hudson Ave & Keith St;3773770;-12238412;15I,54I
15047;Hudson Ave & Keith St;3773759;-12238416;15O,54I
15048;Hudson Ave & Mendell St;3773896;-12238628;15I,54I
15049;Hudson Ave & Mendell St;3773900;-12238654;15O,54I
15050;Hudson Ave & Whitney Young Cir;3773332;-12238184;15I,44I
15051;Hudson Ave & Whitney Young Cir;3773336;-12238212;15O,44O,54I
15056;Howard St & Main St;3779039;-12239354;30XI
15059;Hyde St & Bay St;3780480;-12242010;PHO
15060;Hyde St & Bay St;3780478;-12242026;PHI
15061;Hyde St & Broadway;3779650;-12241858;PHI
15062;Hyde St & Broadway;3779634;-12241840;PHO
15063;Hyde St & Beach St;3780690;-12242107;PHI
15065;Hyde St & California St;3779111;-12241747;27O
15066;Hyde St & Chestnut St;3780284;-12241970;PHO
15067;Hyde St & Chestnut St;3780291;-12241988;PHI
15068;Hyde St & Clay St;3779287;-12241784;27O
15069;Hyde St & Filbert St;3780017;-12241916;PHO
15070;Hyde St & Filbert St;3780021;-12241933;PHI
15071;Hyde St & Grove St;3777935;-12241516;6O,19O,27O
15072;Hyde St & Greenwich St;3780101;-12241949;PHI
15073;Hyde St & Greenwich St;3780099;-12241932;PHO
15074;Hyde St & Green St;3779831;-12241878;PHO
15075;Hyde St & Green St;3779834;-12241896;PHI
15076;Hyde St & Jackson St;3779454;-12241819;PHI
15077;Hyde St & Lombard St;3780191;-12241956;PHO
15078;Hyde St & Lombard St;3780186;-12241966;PHI
15079;Hyde St & Mcallister St;3778078;-12241542;19O
15080;Hyde St & North Point St;3780563;-12242027;PHO
15081;Hyde St & North Point St;3780571;-12242046;PHI
15082;Hyde St & Pacific Ave;3779540;-12241820;PHO
15083;Hyde St & Pacific Ave;3779535;-12241836;PHI
15084;Hyde St & Pine St;3779017;-12241730;27O
15087;Hyde St & Turk St;3778265;-12241580;19O
15088;Hyde St & Union St;3779924;-12241898;PHO
15089;Hyde St & Union St;3779918;-12241914;PHI
15090;Hyde St & Vallejo St;3779744;-12241863;PHO
15091;Hyde St & Vallejo St;3779741;-12241877;PHI
15092;Industrial St & Bay Shore Blvd;3773815;-12240654;24I
15093;Industrial St & Bay Shore Blvd;3773794;-12240678;24O
15094;Industrial St & Elmira St;3773879;-12240373;24O
15095;Industrial St & Palou Ave;3773955;-12240101;24O
15096;Industrial St & Revere Ave;3773913;-12240305;24I
15097;Innes Ave & Earl St;3772988;-12237187;19I
15098;Innes Ave & Earl St;3772987;-12237213;19O
15099;Innes Ave & Arelious Walker Dr;3773094;-12237376;19I
15100;Innes Ave & Fitch St;3773093;-12237404;19O
15101;Innes Ave & Griffith St;3773200;-12237561;19I
15102;Innes Ave & Griffith St;3773199;-12237588;19O
15103;Innes Ave & Hunters Point Blvd;3773292;-12237723;19I
15104;Innes Ave & Hunters Point Blvd;3773271;-12237717;19O
15106;Ingalls St & Beatrice Ln;3773058;-12238034;54I
15107;Ingalls St & Harbor Rd;3773347;-12238002;44I
15108;Ingalls St & Harbor Rd;3773330;-12237984;44O
15110;Ingalls St & Revere Ave;3772837;-12238460;54I
15111;Ingalls St & Thomas Ave;3772735;-12238563;54O
15112;Ingalls St & Thomas Ave;3772711;-12238572;54I
15113;Ingalls St & Van Dyke Ave;3772604;-12238668;54I
15114;Ingalls St & Van Dyke Ave;3772611;-12238677;54O
15115;Ingerson Ave & Griffith St;3771701;-12238921;29I
15116;Ingerson Ave & Hawes St;3771804;-12239100;29I
15118;Irving St & 2nd Ave;3776444;-12245864;NO,NBUSO,NOWLO
15124;Irving St & Arguello Blvd;3776437;-12245802;NI,NBUSI,NOWLI
15125;515 John Muir Dr;3771624;-12249534;58I
15126;515 John Muir Dr;3771607;-12249539;58O
15129;655 John Muir Ave;3771701;-12249777;58I
15130;655 John Muir Ave;3771677;-12249766;58O
15131;John Muir Dr & Skyline Blvd;3771900;-12250003;58I
15132;John Muir Dr & Skyline Blvd;3771874;-12249991;58O
15134;Junipero Serra Blvd & Brotherhood Way;3771355;-12247126;28I
15135;Junipero Serra Blvd / S.F. Golf Club;3771071;-12247132;28O
15136;Junipero Serra Blvd & Font Blvd;3771463;-12247191;28O
15138;Junipero Serra Blvd & Ocean Ave;3773136;-12247167;57I,91O,KBUSI
15139;Junipero Serra Blvd & Ocean Ave;3773124;-12247186;57O
15140;Junipero Serra Blvd & Palmetto Av;3771091;-12247099;28I
15141;Junipero Serra Blvd & Sloat Blvd;3773431;-12247168;57O,KBUSO
15145;Jackson St & Divisadero St;3779172;-12244089;24O
15147;Jackson St & Fillmore St;3779253;-12243468;24O
15150;Jackson St & Hyde St;3779464;-12241799;PHO
15151;Jackson St & Hyde St;3779460;-12241829;27I
15152;Jackson St & Jones St;3779504;-12241484;PHO
15154;Jackson St & Leavenworth St;3779485;-12241637;PHO
15156;Jackson St & Mason St  / Cable Car Museum;3779545;-12241171;PHO
15158;Jackson St & Polk St;3779419;-12242129;27I
15160;Jackson St & Scott St;3779193;-12243924;24O
15161;Jackson St & Scott St;3779177;-12243961;24I
15162;Jackson St & Steiner St;3779235;-12243611;24O
15163;Jackson St & Steiner St;3779220;-12243632;24I
15164;Jackson St & Taylor St;3779525;-12241320;PHO
15165;Jackson St & Van Ness Ave;3779400;-12242287;12O
15167;Jackson St & Webster St;3779272;-12243302;24O
15170;Juan Bautista Cir & Font Blvd;3771869;-12247843;57I
15171;Judson Ave & Gennessee St / City College;3772846;-12245117;43O
15172;Judson Ave & Gennessee St / City College;3772829;-12245127;43I
15173;Jefferson St & Divisadero St;3780456;-12244389;30O,30XI
15174;Jefferson St & Powell St;3780859;-12241336;FI,FBUSI,LOWLI
15175;Jefferson St & Taylor St;3780832;-12241551;FI,FBUSI,LOWLI
15184;Jones St & Beach St;3780713;-12241732;FO,FBUSO,LOWLO
15185;Jones St & Geary St;3778686;-12241325;27O
15186;Jones St & Post St;3778781;-12241344;27O
15187;Jones St & Sutter St;3778869;-12241361;27O
15189;Judah St & 5th Ave;3776230;-12246200;6I,43I
15190;Judah St & 6th Ave;3776240;-12246285;6O,43O
15191;Judah St & 7th Ave;3776233;-12246435;6O,43O
15192;Judah St & 7th Ave;3776220;-12246414;6I,43I
15193;Judah St & 9th Ave;3776223;-12246669;NO,NBUSO,NOWLO
15194;Judah St & 9th Ave;3776214;-12246631;NI,NBUSI,NOWLI
15195;Judah St & 12th Ave;3776207;-12246932;NO,NBUSO,NOWLO
15196;Judah St & 12th Ave;3776199;-12246953;NI,NBUSI,NOWLI
15197;Judah St & 15th Ave;3776185;-12247278;NI,NBUSI,NOWLI
15198;Judah St & 16th Ave;3776194;-12247363;NO,NBUSO,NOWLO
15199;Judah St & 19th Ave;3776174;-12247692;NO,NBUSO,NOWLO
15200;Judah St & 19th Ave;3776165;-12247719;NI,NBUSI,NOWLI
15201;Judah St & 22nd Ave;3776153;-12247986;NI,NBUSI,NOWLI
15202;Judah St & 23rd Ave;3776155;-12248116;NO,NBUSO,NOWLO
15203;Judah St & 25th Ave;3776145;-12248330;NO,NBUSO,NOWLO
15204;Judah St & 25th Ave;3776137;-12248356;NI,NBUSI,NOWLI
15205;Judah St & 28th Ave;3776131;-12248651;NO,NBUSO,NOWLO
15206;Judah St & 28th Ave;3776123;-12248676;NI,NBUSI,NOWLI
15207;Judah St & 31st Ave;3776117;-12248972;NO,NBUSO,NOWLO
15208;Judah St & 31st Ave;3776110;-12248950;NI,NBUSI,NOWLI
15209;Judah St & 34th Ave;3776103;-12249293;NO,NBUSO,NOWLO
15210;Judah St & 34th Ave;3776096;-12249320;NI,NBUSI,NOWLI
15211;Judah St & 40th Ave;3776074;-12249936;NO,NBUSO,NOWLO
15212;Judah St & 40th Ave;3776068;-12249915;NI,NBUSI,NOWLI
15213;Judah St & 43rd Ave;3776060;-12250257;NO,NBUSO,NOWLO
15214;Judah St & 43rd Ave;3776052;-12250284;NI,NBUSI,NOWLI
15215;Judah St & 46th Ave;3776049;-12250583;NO,NBUSO,NOWLO
15216;Judah St & 46th Ave;3776039;-12250606;NI,NBUSI,NOWLI
15219;Judah St & Funston Ave;3776208;-12247033;NO,NBUSO,NOWLO
15220;Judah St & Funston Ave;3776195;-12247057;NI,NBUSI,NOWLI
15221;Judah/La Playa/Ocean Beach;3776036;-12250901;NBUSO,NOWLO
15223;Judah/La Playa/Ocean Beach;3776030;-12250818;NI,NBUSI,NOWLI
15224;Judah St & Sunset Blvd;3776092;-12249567;NO,NBUSO,NOWLO
15225;Judah St & Sunset Blvd;3776085;-12249580;NI,NBUSI,NOWLI
15227;Kansas St & 23rd St;3775443;-12240248;19I,48O
15228;Kansas St & 25th St;3775189;-12240222;19I,48O
15229;Kansas St & 26th St;3775083;-12240212;19I,48O
15232;Keith St & Oakdale Ave;3773258;-12238663;44I
15233;Keith St & Oakdale Ave;3773237;-12238661;44O
15234;King St & 2nd St;3777972;-12238987;NI
15235;King St & 2nd St;3777960;-12238955;NBUSO,NOWLO
15236;King St & 2nd St;3777980;-12238994;NBUSI,NOWLI
15237;King St & 2nd St;3777962;-12238982;NO
15240;King St & 4th St;3777627;-12239408;NO
15242;Kiska Rd & Ingalls St;3773113;-12237949;15I,15O,54I
15243;Laguna Honda Blvd & Clarendon Ave;3775071;-12246092;36I,43I,44I
15244;Laguna Honda Blvd & Dewey Blvd;3774723;-12245908;36I,43I,44I,52I
15245;Laguna Honda Blvd/opp Forest Hill;3774833;-12245884;36I,43I,44I
15247;Laguna Honda Blvd/Forest Hill Sta;3774812;-12245887;36O,43O,44O,52O
15249;Laguna Honda Blvd & Idora Ave;3774400;-12245641;43I
15250;Laguna Honda Blvd & Idora Ave;3774415;-12245663;43O
15253;7th Ave & Laguna Honda;3775489;-12246368;36I,43O,44O
15254;Laguna Honda Blvd & Portola Dr;3774311;-12245548;43O
15255;Laguna Honda Blvd & Ulloa St;3774347;-12245578;43I
15256;Laguna Honda Blvd & Vasquez Ave;3774602;-12245816;43O
15257;Laguna St & Chestnut St;3780151;-12243142;43O
15258;Laguna St & Chestnut St;3780135;-12243123;43I
15260;Laguna St & Hayes St;3777675;-12242627;6I
15261;Legion Of Honor Dr & Clement St;3778165;-12249462;18O
15263;Lincoln Blvd & Bowley St;3778839;-12248246;29I
15269;Lincoln Blvd & Pershing Dr;3779209;-12248097;29I
15272;Lombard St & Divisadero St;3779897;-12244248;28I,43I,91O
15273;Lombard St & Divisadero St;3779908;-12244286;28O,43O,91I
15274;Lombard St & Fillmore St;3779982;-12243588;28I,43I,91O
15275;Lombard St & Fillmore St;3779984;-12243627;28O,43O,91I
15276;Lombard St & Grant Ave;3780350;-12240807;39I
15277;Lombard St & Grant Ave;3780338;-12240804;39O
15278;Lombard St & Kearny St;3780370;-12240651;39I
15279;Lombard St & Kearny St;3780356;-12240652;39O
15280;Lombard St & Laguna St;3780050;-12243133;28O,91I
15281;Lombard St & Laguna St;3780044;-12243094;28I,91O
15282;Lombard St & Lyon St;3779854;-12244716;43O
15283;Lombard St & Lyon St;3779840;-12244753;43I
15284;Lombard St & Pierce St;3779940;-12243916;28I,43I,91O
15285;Lombard St & Pierce St;3779948;-12243956;28O,43O,91I
15286;Lombard St & Stockton St;3780328;-12240963;39I
15288;La Salle Ave & Ingalls St;3773077;-12238140;54I
15289;La Salle Ave & Newcomb Ave;3773298;-12238479;54I
15290;La Salle Ave & Osceola Dr;3773246;-12238374;54I
15291;Louisburg St & Geneva Ave;3772163;-12244935;54I
15292;Louisburg St & Niagra Ave;3772039;-12245013;54I
15293;Letterman Dr/Tides Bldg;3779938;-12245185;43O
15294;Letterman Dr & Lincoln Blvd;3779922;-12245172;43I
15295;Lincoln Way & 3rd Ave;3776612;-12246014;7I
15296;Lincoln Way & 5th Ave;3776618;-12246246;7O
15297;Lincoln Way & 5th Ave;3776605;-12246189;7I
15300;Lincoln Way & 9th Ave;3776600;-12246675;7O
15301;Lincoln Way & 9th Ave;3776586;-12246623;7I
15304;Lincoln Way & 15th Ave;3776572;-12247322;7O
15305;Lincoln Way & 15th Ave;3776556;-12247305;7I
15306;Lincoln Way & 17th Ave;3776562;-12247542;7O
15307;Lincoln Way & 17th Ave;3776546;-12247524;7I
15309;Lincoln Way & 19th Ave;3776553;-12247761;7O,29O
15310;Lincoln Way & 21st Ave;3776543;-12247970;7O,29O
15311;Lincoln Way & 21st Ave;3776528;-12247949;7I,29I
15314;Lincoln Way & 25th Ave;3776522;-12248399;29O
15315;Lincoln Way & 25th Ave;3776510;-12248336;29I
15316;Lincoln Way & 27th Ave;3776513;-12248614;29O
15317;Lincoln Way & 27th Ave;3776502;-12248551;29I
15318;Lincoln Way & 29th Ave;3776503;-12248827;29O
15319;Lincoln Way & 30th Ave;3776488;-12248871;29I
15320;Lincoln Way & 31st Ave;3776494;-12249042;29O
15321;Lincoln Way & 33rd Ave;3776484;-12249256;29O
15323;Lincoln Way & 35th Ave;3776475;-12249471;29O
15324;Lincoln Way & 47th Ave;3776419;-12250740;18I
15325;Lincoln Way & Arguello Blvd;3776598;-12245796;7I
15326;Lincoln Way & Funston Ave;3776581;-12247103;7O
15327;Lincoln Way & Funston Ave;3776565;-12247086;7I
15328;Lincoln Way & Martin Luther King Jr DR;3776415;-12250930;18I
15329;Lincoln Way & La Playa St;3776393;-12250957;18O
15330;Lyell St & Alemany Blvd;3773064;-12243133;44O,52O
15331;Lyon St & Greenwich St;3779743;-12244721;45I
15334;Main St & Howard St;3779112;-12239396;12I
15335;Main St & Mission St;3779199;-12239503;9RO
15336;Main St & Market St;3779253;-12239567;12I,14I,14RI
15337;Mansell St & Brussels St;3772110;-12240307;29I
15338;Mansell St & Brussels St;3772093;-12240312;29O
15339;Mansell St & Dartmouth St;3771958;-12240889;29I,56O
15340;Mansell St & Dartmouth St;3771938;-12240906;29O,56O
15341;Mansell St & Goettingen St;3772068;-12240410;29O
15342;Mansell St & Goettingen St;3772077;-12240434;29I
15343;Mansell St & Hamilton St;3772010;-12240692;29I,56O
15344;Mansell St & Hamilton St;3771989;-12240709;29O,56O
15347;Mansell St & John F Shelley Dr;3771876;-12241830;29I
15348;Mansell St & John F Shelley Dr;3771862;-12241826;29O
15349;Mansell St & San Bruno Ave;3772144;-12240115;29O
15350;Mansell St & San Bruno Ave;3772154;-12240139;29I
15351;Mansell St & Somerset St;3772042;-12240509;9I,29O,56O
15352;Mansell St & Somerset St;3772057;-12240515;29I,56O
15353;Mansell St & University St;3771896;-12241126;29I,56O
15354;Mansell St & Visitacion Ave;3771877;-12241136;29O,56O
15355;Mason St & Broadway;3779721;-12241182;PMO
15356;Mason St & Broadway;3779735;-12241201;PMI
15358;Mason St & Filbert St;3780096;-12241258;PMO
15359;Mason St & Filbert St;3780090;-12241273;PMI
15360;Mason St & Greenwich St;3780193;-12241278;PMO
15361;Mason St & Greenwich St;3780183;-12241292;PMI
15362;Mason St & Green St;3779910;-12241220;PMO
15363;Mason St & Green St;3779902;-12241235;PMI
15364;Mason St & Jackson St / Cable Car Museum;3779551;-12241154;PMO
15365;Mason St & Jackson St;3779560;-12241167;PMI
15366;Mason St & Pacific Ave;3779620;-12241162;PMO
15367;Mason St & Pacific Ave;3779612;-12241177;PMI
15368;Mason St & Union St;3780004;-12241240;PMO
15369;Mason St & Union St;3779997;-12241255;PMI
15370;Mason St & Vallejo St;3779820;-12241202;PMO
15371;Mason St & Vallejo St;3779824;-12241219;PMI
15372;Washington St & Mason St / Cable Car Museum;3779449;-12241125;PHI,PMI
15384;Mcallister St & Baker St;3777740;-12244166;5O
15385;Mcallister St & Baker St;3777731;-12244185;5I
15389;Mcallister St & Divisadero St;3777782;-12243829;5O,5RO
15390;Mcallister St & Divisadero St;3777773;-12243851;5I,5RI
15391;Mcallister St & Fillmore St;3777864;-12243207;5O,5RO
15392;Mcallister St & Fillmore St;3777862;-12243174;5I,5RI
15393;Mcallister St & Gough St;3777971;-12242388;5O
15394;Mcallister St & Gough St;3777963;-12242325;5I
15395;Mcallister St & Hyde St;3778073;-12241569;5O
15396;Mcallister St & Hyde St;3778061;-12241587;5I,6I
15397;Mcallister St & Larkin St;3778051;-12241741;5O
15398;Mcallister St & Laguna St;3777930;-12242717;5O,5RO
15399;Mcallister St & Laguna St;3777921;-12242701;5I,5RI
15400;Mcallister St & Pierce St;3777824;-12243504;5O
15401;Mcallister St & Pierce St;3777815;-12243519;5I
15404;Mcallister St & Van Ness Ave;3778009;-12242071;5O,5RO
15405;Mcallister St & Van Ness Ave;3778005;-12242018;5I,5RI
15417;Metro Powell Station/Downtown;3778465;-12240709;JI,KI,LI,MI,NI
15418;Balboa Park BART/Mezzanine Level;3772181;-12244742;MI
15419;Metro Van Ness Station;3777513;-12241925;JI,KI,LI,MI,NI
15420;Monterey Blvd & Acadia St;3773167;-12243777;23O,36I
15422;Monterey Blvd & Baden St;3773167;-12243964;23O,36I
15423;Monterey Blvd & Baden St;3773152;-12243985;23I,36O
15424;Monterey Blvd & Congo St;3773166;-12244192;23O,36I
15425;Monterey Blvd & Congo St;3773151;-12244213;23I,36O
15426;Monterey Blvd & Detroit St;3773164;-12244461;23O,36I
15427;Monterey Blvd & Detroit St;3773151;-12244398;23I,36O
15428;Monterey Blvd & Edna St;3773163;-12244647;23O,36I
15429;Monterey Blvd & Edna St;3773148;-12244669;23I,36O
15430;Monterey Blvd & El Verano Way;3773008;-12246150;23O
15431;Monterey Blvd & Faxon Ave;3773069;-12245908;23I
15432;Monterey Blvd & Foerster St;3773162;-12244917;23O,43I
15433;Monterey Blvd & Foerster St;3773148;-12244854;23I,36O
15434;Monterey Blvd & Gennessee St;3773147;-12245124;23I,43O
15435;Monterey Blvd & Gennessee St;3773162;-12245144;23O,43I
15436;Monterey Blvd & Northgate Dr;3772997;-12246186;23I
15437;Monterey Blvd & Plymouth Ave;3773112;-12245732;23O,43I
15438;Monterey Blvd & Plymouth Ave;3773087;-12245765;23I
15439;Monterey Blvd & Ridgewood Ave;3773162;-12245329;23O,43I
15440;Monterey Blvd & Ridgewood Ave;3773147;-12245308;23I,43O
15441;Monterey Blvd & Saint Elmo WayE;3773055;-12246043;23O
15442;Monterey Blvd & San Aleso Ave;3773228;-12246455;23I
15443;Monterey Blvd & San Jacinto Way;3773203;-12246396;23O
15444;Monterey Blvd & Valdez Ave;3773144;-12245565;23O,43I
15445;Monterey Blvd & Valdez Ave;3773127;-12245583;23I,43O
15446;Mt Vernon Ave & Howth St;3771969;-12245177;54I
15447;Mt Vernon Ave & Louisburg St;3771937;-12245094;54I
15450;555 Myra Way;3773818;-12245071;36I,36O
15451;555 Myra Way;3773820;-12245088;36I,36O
15452;Myra Way & Dalewood Way;3773671;-12245379;36I,36O
15453;Myra Way & Molimo Dr;3773782;-12245149;36I,36O
15454;Myra Way & Molimo Dr;3773773;-12245173;36I,36O
15455;Myra Way & Omar Way;3773924;-12245036;36I,36O
15456;Myra Way & Omar Way;3773923;-12245053;36I,36O
15458;North Point St & Hyde St;3780580;-12242023;28O,30O,91I
15459;North Point St & Hyde St;3780563;-12242047;28I,30I,91O
15460;North Point St & Jones St;3780617;-12241740;28O
15461;North Point St & Jones St;3780605;-12241718;28I
15462;North Point St & Kearny St;3780735;-12240790;8O,8BXO
15466;North Point St & Mason St;3780656;-12241424;28O
15467;North Point St & Mason St;3780652;-12241346;28I
15468;North Point St & Polk St;3780531;-12242399;28O,30O,91I
15469;North Point St & Polk St;3780524;-12242349;19I,28I,30I,91O
15470;North Point St & Stockton St;3780704;-12241038;8O,8BXO
15471;North Point St & Stockton St;3780688;-12241059;39O
15472;North Point St & Van Ness Ave;3780504;-12242495;30I,91O
15474;Naples St & Athens St;3771246;-12243735;43I
15475;Naples St & Brunswick St;3771180;-12243799;43O
15476;Naples St & Brazil Ave;3772251;-12243002;52O
15477;Naples St & Curtis St;3771108;-12243850;43O
15482;Naples St & Rolph St;3771346;-12243663;43I
15483;Naples St & Rolph St;3771364;-12243668;43O
15485;Naples St & Seville St;3771167;-12243790;43I
15486;Newcomb Ave & Keith St;3773315;-12238598;44I
15487;Newcomb Ave & Keith St;3773300;-12238605;44O
15488;Newcomb Ave & La Salle Ave;3773304;-12238486;44O
15489;Newcomb Ave & La Salle Ave;3773320;-12238505;44I
15490;Newcomb Ave & Newhall St;3773630;-12239152;24I
15491;Newhall St & Oakdale Ave;3773580;-12239218;24I
15500;Middle Point Rd & Innes Ave;3773417;-12237954;19O,44I
15501;Middle Point Rd & Acacia Ave;3773701;-12237932;19I,44O
15503;Middle Point Rd & Fairfax Ave;3773516;-12237932;19I,44O
15504;Middle Point Rd & Fair Fax Ave;3773502;-12237947;19O,44I
15505;Mendell St & Cargo Way;3774370;-12238317;91I
15507;Mendell St & Newhall St;3774254;-12238370;91I
15508;Mendell St & Newhall St;3774253;-12238393;91O
15509;Mendell St/US Post Office;3774106;-12238444;91I
16333;Sansome St & Sacramento St;3779406;-12240131;12I
16337;Sansome St & Washington St;3779597;-12240165;12I
16348;3800 San Bruno Ave;3771479;-12240061;8O,9O,90O,8AXO
16350;3801 San Bruno Ave;3771482;-12239994;8I,9I,56I,90I,8AXI
16352;San Bruno Ave & Arleta Ave;3771246;-12240230;8I,9I,56I,90I,8AXI,9RI
16355;San Bruno Ave & Bacon St;3772797;-12240367;8I,9I,90I,8AXI,9RI
16357;San Bruno Ave & Bacon St;3772754;-12240368;8O,9O,90O,8AXO,9RO
16358;San Bruno Ave & Dwight St;3772410;-12240226;8O,9O,90O,8AXO,9RO
16360;San Bruno Ave & Mansell St;3772110;-12240083;8I,9I,90I,8AXI
16361;San Bruno Ave & Mansell St;3772175;-12240127;8O,9O,90O,8AXO
16362;San Bruno Ave & Paul Ave;3772418;-12240210;8I,9I,90I,8AXI,9RI
16363;San Bruno Ave & Paul Ave;3772365;-12240186;29O
16364;San Bruno Ave & Silver Ave;3773202;-12240535;8I,9I,90I,8AXI,9RI
16365;San Bruno Ave & Silver Ave;3773223;-12240563;9O,90O,9RO
16366;San Bruno Ave & Somerset St;3771385;-12240216;8O,9O,90O,8AXO
16367;San Bruno Ave & Thornton Ave;3773026;-12240462;8I,9I,90I,8AXI
16369;San Bruno Ave & Ward St;3771907;-12240054;8O,9O,90O,8AXO
16371;San Bruno Ave & Wilde Ave;3771677;-12239995;8O,9O,90O,8AXO,9RO
16372;San Bruno Ave & Woolsey St;3772531;-12240275;9O,90O
16373;San Bruno Ave & Wayland St;3772637;-12240301;8I,9I,90I,8AXI
16374;Santa Clara Ave & Monterey Blvd;3773320;-12246580;23I
16375;Santa Clara Ave & Saint Francis Blvd;3773486;-12246615;23O
16382;Schwerin St & Garrison Ave;3770934;-12241204;9O,9RO
16383;Schwerin St & Garrison Ave;3770916;-12241193;9I,9RI
16384;Schwerin St & Geneva Ave;3770657;-12241326;9O,9RO
16385;Schwerin St & Macdonald Ave;3770690;-12241294;9I,9RI
16386;Schwerin St & Sunnydale Ave;3771049;-12241136;8I,9I,8BXI,9RI
16387;Schwerin St & Sunnydale Ave;3771034;-12241160;8O,9O,8BXO,9RO
16388;Schwerin St & Velasco Ave;3770826;-12241234;9I,9RI
16389;Schwerin St & Velasco Ave;3770815;-12241257;9O,9RO
16393;Silver Ave & Alemany Blvd;3772979;-12243326;44I,52I
16394;Silver Ave & Alemany Blvd;3772959;-12243318;44O,52O
16395;Silver Ave & Augusta St;3773433;-12240257;44I
16396;Silver Ave & Boylston St;3773091;-12241084;44I
16397;Silver Ave & Bay Shore Blvd;3773305;-12240436;44O
16398;Silver Ave & Cambridge St;3772913;-12241940;44I
16399;Silver Ave & Cambridge St;3772901;-12241917;44O
16400;Silver Ave & Charter Oak Ave;3773328;-12240430;44I
16401;Silver Ave & Congdon St;3772871;-12242587;44I
16402;Silver Ave & Congdon St;3772856;-12242608;44O
16404;Silver Ave & Dartmouth St;3772993;-12241298;44O
16405;Silver Ave & Dartmouth St;3772984;-12241361;44I
16406;Silver Ave & Gambier St;3772890;-12242257;44I
16407;Silver Ave & Gambier St;3772875;-12242279;44O
16408;Silver Ave & Holyoke St;3773097;-12241020;44O
16410;Silver Ave & Lisbon St;3772847;-12242879;44O
16411;Silver Ave & Merrill St;3773150;-12240885;44I
16412;Silver Ave & Merrill St;3773133;-12240899;44O
16413;Silver Ave & Mission St;3772890;-12243140;52I
16414;Silver Ave & Mission St;3772878;-12243111;44I
16415;Silver Ave & Mission St;3772866;-12243122;44O
16416;Silver Ave & Palou Ave;3773710;-12239663;44O
16417;Silver Ave & Princeton St;3772901;-12241611;44I
16418;Silver Ave & Princeton St;3772883;-12241627;44O
16419;Silver Ave & Revere Ave;3773632;-12239862;44O
16420;Silver Ave & Revere Ave;3773636;-12239889;44I
16421;Silver Ave & San Bruno Ave;3773241;-12240567;44O
16422;Silver Ave & San Bruno Ave;3773245;-12240568;44I
16424;Silver Ave & Topeka Ave;3773527;-12240106;44I
16425;Starr King Way & Gough St;3778505;-12242408;38I
16426;Skyview Way & Aquavista Way;3775122;-12245009;36I
16427;Skyview Way & City View Way;3774892;-12245045;36I
16428;Skyview Way & Gladeview Dr;3774994;-12245034;36I
16429;Skyline Blvd & Zoo Rd;3772822;-12250170;58I
16431;Skyline Blvd & Harding Rd;3772639;-12250245;58I
16432;Skyline Blvd & Lake Merced Blvd;3773115;-12249922;58I
16433;Skyline Blvd & Sloat Blvd;3773369;-12249667;18I
16434;Skyline Blvd & Sloat Blvd;3773313;-12249752;18O,58O
16435;Sloat Blvd & 19th Ave;3773478;-12247449;23O
16436;Sloat Blvd & 19th Ave;3773449;-12247527;23I
16437;Sloat Blvd & 21st Ave;3773475;-12247738;23O
16438;Sloat Blvd & 21st Ave;3773448;-12247724;23I
16439;Sloat Blvd & 23rd Ave;3773440;-12247962;23I
16440;Sloat Blvd & 26th Ave;3773429;-12248218;23I
16441;Sloat Blvd & 34th Ave;3773414;-12249161;23O
16442;Sloat Blvd & 36th Ave;3773405;-12249342;23O,58O
16443;Sloat Blvd & 36th Ave;3773379;-12249345;23I
16445;Sloat Blvd & 39th Ave;3773391;-12249677;23O
16446;Sloat Blvd & 41st Ave;3773457;-12249929;18I,23O
16447;Sloat Blvd & 41st Ave;3773413;-12249896;18O,23I
16450;Sloat Blvd & 45th Ave;3773560;-12250341;18I,23O
16451;Sloat Blvd & 45th Ave;3773537;-12250278;18O,23I
16453;Sloat Blvd & 47th Ave;3773564;-12250573;23I
16454;Sloat Blvd & Clearfield Dr;3773385;-12249160;23I
16455;Sloat Blvd & Constanso Way;3773424;-12248926;23O
16456;Sloat Blvd & Crestlake Dr;3773465;-12248006;23O
16457;Sloat Blvd & El Mirasol Pl;3773438;-12248624;23O
16458;Sloat Blvd & Everglade Dr;3773396;-12248968;23I
16459;Sloat Blvd & Forest View Dr;3773422;-12248394;23I
16460;Sloat Blvd & Paraiso Pl;3773456;-12248224;23O
16461;Sloat Blvd & Skyline Blvd;3773368;-12249649;23I
16462;Sloat Blvd & Sylvan Dr;3773412;-12248583;23I
16463;Sloat Blvd & Vale Ave;3773448;-12248396;23O
16464;Sloat Blvd & West Portal Ave;3773478;-12247187;23O
16465;Sloat Blvd & West Portal Ave;3773458;-12247188;23I
16467;Santiago St & 14th Ave;3774508;-12247049;48I
16468;Santiago St & 17th Ave;3774507;-12247350;48O
16469;South Hill Blvd & Chicago Way;3771071;-12243151;43I
16470;South Hill Blvd & Prague St;3771215;-12243218;43O
16471;South Hill Blvd & Rolph St;3771123;-12243177;43O
16472;South Hill Blvd & Rolph St;3771170;-12243210;43I
16475;Spear St & Market St;3779340;-12239528;2I,9I,12O,9RI,KBUSI
16478;Stanyan St & Frederick St;3776645;-12245291;7I
16479;Stanyan St & Fulton St;3777460;-12245471;33O
16480;Stanyan St & Hayes St;3777282;-12245419;33I
16481;Stanyan St & Hayes St;3777277;-12245434;33O
16482;Stanyan St & Oak St;3777086;-12245378;33I
16483;Stanyan St & Waller St;3776833;-12245346;7O
16484;St Charles Ave & Alemany Blvd;3771028;-12246933;54O
16485;St Charles Ave & Belle Ave;3770874;-12246932;54O
16486;Steiner St & California St;3778884;-12243561;1O
16487;Steiner St & Green St;3779586;-12243686;22I
16488;Steiner St & Green St;3779606;-12243707;22O
16489;Steiner St & Sacramento St;3778933;-12243556;1I
16490;Steiner St & Union St;3779678;-12243705;22I
16491;Steiner St & Union St;3779668;-12243721;22O
16492;Steiner St & Vallejo St;3779491;-12243667;22I
16493;Steiner St & Vallejo St;3779490;-12243685;22O
16497;Steuart St & Mission St;3779428;-12239442;2O,KBUSO
16498;Steuart St & Mission St;3779330;-12239344;14O,14RI,NOWLI
16501;Steuart St & Market St;3779441;-12239454;2O,KBUSO,LOWLO,NBUSO,NOWLO
16503;West Portal/Sloat/St Francis Circle;3773481;-12247162;91I,KO,KBUSO,MO
16504;Saint Francis Blvd & Santa Clara Ave;3773486;-12246636;23I
16505;Saint Francis Blvd & Santa Ana Ave;3773494;-12246785;23O
16506;Saint Francis Blvd & Santa Ana Ave;3773479;-12246807;23I
16507;Saint Francis Blvd & San Fernando Way;3773486;-12246958;23O
16508;Saint Francis Blvd & San Fernando Way;3773471;-12246980;23I
16509;Still St & Lyell St;3773182;-12243151;44I,52I
16511;Stockton St & Clay St/Chinatown;3779381;-12240779;30O,45O,91I
16512;Stockton St & Columbus Ave;3779913;-12240887;30O,45O,91I
16513;Stockton St & Columbus Ave;3779928;-12240905;8O,30I,45I,91O,8BXO
16515;Stockton St & Filbert St;3780142;-12240946;39I
16516;Stockton St & Geary St;3778770;-12240673;8O,15O,30I,45I,91O,8AXO,8BXO,TBUSI
16517;Stockton St & Greenwich St;3780235;-12240966;39I
16518;Stockton St & Greenwich St;3780221;-12240950;39O
16519;Stockton St & Lombard St;3780313;-12240969;39O
16520;Stockton St & Pacific Ave/Chinatown;3779631;-12240830;30O,45O,91I
16521;Stockton St & Pacific Ave/Chinatown;3779716;-12240862;8O,30I,45I,91O,8AXO,8BXO
16522;Stockton St & Sacramento St/Chinatown;3779348;-12240788;8O,30I,45I,91O,8AXO,8BXO
16523;Stockton St & Sutter St;3779013;-12240705;30O,45O,91I,TBUSO
16524;Stockton St & Sutter St;3778997;-12240716;8O,30I,45I,91O,8AXO,8BXO
16525;Stockton St & Union St;3780054;-12240928;39I
16526;Stockton St & Washington St/Chinatown;3779471;-12240812;8O,30I,45I,91O,8AXO,8BXO,TBUSI
16529;Sunset Blvd & Judah St;3776066;-12249590;29O
16530;Sunset Blvd & Judah St;3776114;-12249565;29I
16535;Sunset Blvd & Lawton St;3775688;-12249565;29O
16536;Sunset Blvd & Lawton St;3775740;-12249538;29I
16539;Sunset Blvd & Noriega St;3775316;-12249537;29O
16540;Sunset Blvd & Noriega St;3775370;-12249512;29I
16541;Sunset Blvd & Ocean Ave;3773171;-12249387;29O,58I
16542;Sunset Blvd & Ocean Ave;3773183;-12249362;29I,58O
16543;Sunset Blvd & Ortega St;3775180;-12249502;29I
16544;Sunset Blvd & Ortega St;3775131;-12249517;29O
16547;Sunset Blvd & Quintara St;3774807;-12249477;29I
16548;Sunset Blvd & Quintara St;3774771;-12249495;29O,48O
16549;Sunset Blvd & Rivera St;3774607;-12249482;48O
16550;Sunset Blvd & Rivera St;3774630;-12249458;29I
16555;Sunset Blvd & Taraval St;3774197;-12249459;29O
16556;Sunset Blvd & Taraval St;3774251;-12249434;29I
16559;Sunset Blvd & Vicente St;3773824;-12249434;29O
16560;Sunset Blvd & Vicente St;3773874;-12249407;29I
16563;Sunset Blvd & Yorba St;3773485;-12249378;29I,58O
16564;Sunset Blvd & Yorba St;3773478;-12249406;29O
16569;Sunnydale Ave & Bay Shore Blvd;3770901;-12240545;9O,9RO
16570;Sunnydale Ave & Cora St;3770996;-12240937;9I,56O,9RI
16571;Sunnydale Ave & Cora St;3771020;-12240961;9O,9RO
16573;Sunnydale Ave & Garrison Ave;3771098;-12241302;8O,56O,8BXO
16575;Sunnydale Ave / McLaren School;3771410;-12242410;9I,9RI
16576;Sunnydale Ave & Rutland St;3770986;-12240851;9O,9RO
16580;Sunnydale Ave & Sawyer St;3771163;-12241521;8O,56O,8BXO
16582;Sunnydale Ave & Schwerin St;3771059;-12241150;56O
16583;Sunnydale Ave & Talbert St;3770935;-12240669;9O,9RO
16584;Sunnydale Ave & Talbert St;3770935;-12240700;9I,9RI
16585;Sutter St & Baker St;3778489;-12244307;2O
16586;Sutter St & Baker St;3778477;-12244331;2I
16587;Sutter St & Buchanan St/Japantown;3778658;-12242986;2O
16588;Sutter St & Buchanan St/Japantown;3778650;-12242961;2I
16589;Sutter St & Divisadero St;3778531;-12243973;2O
16590;Sutter St & Divisadero St;3778526;-12243943;2I
16591;Sutter St & Fillmore St;3778616;-12243315;2O
16592;Sutter St & Fillmore St;3778609;-12243283;2I
16593;Sutter St & Gough St;3778721;-12242492;2O
16594;Sutter St & Hyde St;3778822;-12241691;2O
16595;Sutter St & Jones St;3778864;-12241362;2O
16596;Sutter St & Kearny St;3778982;-12240438;2O,30O,45O,91I
16597;Sutter St & Larkin St;3778801;-12241854;2O
16598;Sutter St & Leavenworth St;3778843;-12241527;2O
16599;Sutter St & Laguna St/Japantown;3778672;-12242871;2O
16600;Sutter St & Laguna St/Japantown;3778665;-12242846;2I
16601;Sutter St & Mason St;3778906;-12241032;2O
16602;Sutter St & Octavia St;3778693;-12242706;2O
16603;Sutter St & Polk St;3778780;-12242020;2O
16604;Sutter St & Powell St;3778927;-12240868;2O
16605;Sutter St & Presidio Ave;3778438;-12244618;2I
16606;Sutter St & Sansome St;3779021;-12240134;2O,15O
16607;Sutter St & Scott St;3778552;-12243808;2O
16608;Sutter St & Scott St;3778540;-12243832;2I
16609;Sutter St & Steiner St;3778594;-12243479;2O
16610;Sutter St & Steiner St;3778579;-12243503;2I
16611;Sutter St & Stockton St;3778948;-12240703;2O
16612;Sutter St & Taylor St;3778886;-12241196;2O
16613;Sutter St & Van Ness Ave;3778763;-12242154;2O
16615;Taraval St & 17th Ave;3774313;-12247331;LI,LOWLI
16616;Taraval St & 19th Ave;3774311;-12247544;LO,LOWLO
16617;Taraval St & 19th Ave;3774297;-12247582;LI,LOWLI
16619;Taraval St & 22nd Ave;3774289;-12247843;LI,LOWLI
16620;Taraval St & 23rd Ave;3774287;-12248045;LO,LOWLO
16622;Taraval St & 26th Ave;3774278;-12248308;LO,LOWLO
16623;Taraval St & 26th Ave;3774268;-12248338;LI,LOWLI
16626;Taraval St & 30th Ave;3774259;-12248734;LO,LOWLO
16627;Taraval St & 30th Ave;3774249;-12248768;LI,LOWLI
16628;Taraval St & 32nd Ave;3774249;-12248950;LO,LOWLO
16629;Taraval St & 32nd Ave;3774240;-12248980;LI,LOWLI
16632;Taraval St & 40th Ave;3774212;-12249806;LO,LOWLO
16633;Taraval St & 40th Ave;3774199;-12249832;LI,LOWLI
16634;Taraval St & 42nd Ave;3774202;-12250020;LO,LOWLO
16635;Taraval St & 42nd Ave;3774190;-12250046;LI,LOWLI
16636;Taraval St & 44th Ave;3774192;-12250235;LO,LOWLO
16637;Taraval St & 44th Ave;3774180;-12250261;LI,LOWLI
16638;Taraval St & 46th Ave;3774182;-12250449;LO,LOWLO
16640;Taraval St & Sunset Blvd;3774229;-12249436;LO,LOWLO
16641;Taraval St & Sunset Blvd;3774219;-12249451;LI,LOWLI
16644;Taylor St & Bay St;3780526;-12241531;PMI
16645;Taylor St & Columbus Ave;3780376;-12241500;PMI
16646;Taylor St & Francisco St;3780438;-12241495;PMO
16651;115 Telegraph Hill Blvd;3780177;-12240568;39O
16652;225 Telegraph Hill Blvd;3780301;-12240679;39O
16653;225 Telegraph Hill Blvd;3780299;-12240664;39I
16654;Telegraph Hill Blvd & Filbert St;3780185;-12240574;39I
16655;Telegraph Hill Blvd & Greenwich St;3780272;-12240662;39O
16656;Telegraph Hill Blvd & Greenwich St;3780260;-12240646;39I
16658;636 Teresita Blvd;3773679;-12244567;36I
16659;636 Teresita Blvd;3773684;-12244587;36O
16660;900 Teresita Blvd;3773395;-12244636;36O
16661;900 Teresita Blvd;3773399;-12244664;36I
16662;Teresita Blvd & Bella Vista Way;3773770;-12244663;36O
16663;Teresita Blvd & El Sereno Ct;3773893;-12244605;36I
16664;Teresita Blvd & El Sereno Ct;3773897;-12244624;36O
16665;Teresita Blvd & Evelyn Way;3774306;-12245118;36O
16666;Teresita Blvd & Foerster St;3773569;-12244646;36O
16667;Teresita Blvd & Foerster St;3773434;-12244878;36O
16668;Teresita Blvd & Foerster St;3773552;-12244632;36I
16669;Teresita Blvd & Fowler Ave;3774349;-12245139;36I
16670;Teresita Blvd & Gaviota Way;3773989;-12244773;36I
16671;Teresita Blvd & Gaviota Way;3773985;-12244801;36O
16672;Teresita Blvd & Isola Way;3774184;-12245047;36I
16673;Teresita Blvd & Isola Way;3774173;-12245053;36O
16675;Teresita Blvd & Marietta Dr;3773748;-12244634;36I
16676;Teresita Blvd & Marietta Dr;3774260;-12245066;36I
16677;Teresita Blvd & Portola Dr;3774508;-12245210;36I
16678;Teresita Blvd & Reposa Way;3774098;-12244922;36I
16679;Teresita Blvd & Reposa Way;3774071;-12244918;36O
16680;Teresita Blvd & Stillings Ave;3773447;-12244528;36I
16681;Teresita Blvd & Stillings Ave;3773457;-12244550;36O
16695;Townsend St & 4th St/Caltrain;3777658;-12239549;45I,NBUSO,NOWLO
16702;Topeka Ave & Bridge View Dr;3773330;-12239762;54O
16703;Topeka Ave & Newhall St;3773180;-12239555;54O
16704;Topeka Ave & Thornton Ave;3773117;-12239527;54I
16705;Topeka Ave & Venus St;3773201;-12239592;54I
16709;Turk St & Arguello Blvd;3777715;-12245818;31I
16710;Turk St & Baker St;3777929;-12244217;31O
16711;Turk St & Baker St;3777916;-12244215;31I
16712;Turk St & Broderick St;3777951;-12244030;31O
16713;Turk St & Broderick St;3777936;-12244049;31I
16714;Turk St & Chabot Ter;3777809;-12245170;31O
16715;Turk St & Chabot Ter;3777801;-12245137;31I
16716;Turk St & Central Ave;3777891;-12244525;31O
16717;Turk St & Central Ave;3777876;-12244544;31I
16718;Turk St & Hyde St;3778262;-12241586;31O
16719;Turk St & Jones St;3778304;-12241258;31O
16720;Turk St & Larkin St;3778246;-12241720;31O
16721;Turk St & Leavenworth St;3778284;-12241422;31O
16722;Turk St & Lyon St;3777911;-12244360;31O
16723;Turk St & Lyon St;3777896;-12244379;31I
16724;Turk St & Masonic Ave;3777866;-12244721;31O
16725;Turk St & Masonic Ave;3777855;-12244714;31I
16727;Turk St & Parker Ave;3777790;-12245328;31O
16728;Turk St & Parker Ave;3777775;-12245348;31I
16729;Turk St & Roselyn Ter;3777824;-12244959;31I
16730;Turk St & Roselyn Ter;3777834;-12244992;31O
16731;Turk St & Stanyan St;3777764;-12245537;31O
16732;Turk St & Stanyan St;3777756;-12245504;31I
16733;Turk St & Taylor St;3778348;-12240938;31O
16735;Ulloa St & 30th Ave;3774072;-12248722;66I
16736;Ulloa St & Forest Side Ave;3774154;-12246847;48O,LOWLO
16737;Ulloa St & Forest Side Ave;3774144;-12246880;48I,LOWLI
16738;Ulloa St & Lenox Way;3774112;-12246616;48O,LO,LOWLO
16739;West Portal Station;3774139;-12246553;KO,LO,MO
16740;West Portal Station;3774152;-12246522;KI,LI,MI
16744;Ulloa St & West Portal Ave;3774101;-12246617;57O,MO
16745;Union St & Baker St;3779590;-12244531;45O
16746;Union St & Baker St;3779575;-12244551;45I
16748;Union St & Buchanan St;3779743;-12243230;45I
16750;Union St & Columbus Ave;3780041;-12241008;39I,45O
16751;Union St & Columbus Ave;3780028;-12241031;39O,45I
16752;Union St & Divisadero St;3779632;-12244199;45O
16753;Union St & Divisadero St;3779617;-12244218;45I
16754;Union St & Fillmore St;3779712;-12243566;22O,45O
16755;Union St & Fillmore St;3779704;-12243533;45I
16756;Union St & Gough St;3779821;-12242718;45O
16757;Union St & Gough St;3779806;-12242737;45I
16758;Union St & Grant Ave;3780068;-12240750;39I
16759;Union St & Grant Ave;3780060;-12240769;39I
16760;Union St & Hyde St;3779927;-12241896;45O
16761;Union St & Hyde St;3779912;-12241915;45I
16762;Union St & Jones St;3779969;-12241566;45O
16763;Union St & Jones St;3779954;-12241586;45I
16764;Union St & Kearny St;3780091;-12240596;39I
16765;Union St & Kearny St;3780076;-12240610;39I
16766;Union St & Larkin St;3779907;-12242061;45O
16767;Union St & Larkin St;3779895;-12242053;45I
16768;Union St & Leavenworth St;3779945;-12241754;45O
16769;Union St & Leavenworth St;3779932;-12241751;45I
16770;Union St & Laguna St;3779779;-12243046;45O
16771;Union St & Laguna St;3779764;-12243065;45I
16773;Union St & Mason St;3780011;-12241237;45O
16774;Union St & Mason St;3779996;-12241257;45I
16775;Union St & Montgomery St;3780109;-12240447;39I
16776;Union St & Montgomery St;3780096;-12240451;39I
16777;Union St & Pierce St;3779674;-12243869;45O
16778;Union St & Pierce St;3779659;-12243888;45I
16779;Union St & Polk St;3779880;-12242250;45O
16780;Union St & Polk St;3779868;-12242243;45I
16782;Union St & Stockton St;3780037;-12240927;39O
16783;Union St & Taylor St;3779990;-12241402;45O
16785;Union St & Taylor St;3779974;-12241422;45I
16786;Union St & Van Ness Ave;3779859;-12242424;45O
16787;Union St & Van Ness Ave;3779847;-12242415;45I
16788;University St & Bacon St;3772514;-12241354;54I
16789;University St & Bacon St;3772499;-12241339;54O
16792;University St & Felton St;3772739;-12241439;54O
16793;University St & Woolsey St;3772273;-12241253;54I
16796;Upper Ter & Buena Vista Ave West;3776582;-12244280;37I
16797;Upper Ter & Masonic Ave;3776545;-12244338;37I
16800;Van Ness Ave & Chestnut St;3780258;-12242464;28I,49I,90I,91O
16801;Van Ness Ave & Chestnut St;3780243;-12242490;28O,30O,49O,90O,91I
16806;Van Ness Ave & Bay St;3780429;-12242500;28I,30I,49I,90I,91O
16819;Van Ness Ave & North Point St;3780485;-12242546;28O,30O,49O,91I
16835;Vicente St & 30th Ave;3773876;-12248713;66I
16839;Van Dyke Ave & Jennings St;3772703;-12238854;54O
16840;Van Dyke Ave & Jennings St;3772707;-12238883;54I
16841;Van Dyke Ave & Keith St;3772808;-12239042;54O
16842;Van Dyke Ave & Keith St;3772789;-12239027;54I
16844;Vesta St & Phelps St;3773037;-12239991;54O
16845;Visitacion Ave & Britton St;3771276;-12241237;8O,91O,8BXO
16846;Visitacion Ave & Britton St;3771273;-12241263;91I
16847;Visitacion Ave & Bay Shore Blvd;3771057;-12240449;8O,91O,8BXO
16848;Visitacion Ave & Cora St;3771168;-12240898;8I,91I,8BXI
16850;Visitacion Ave & Rutland St;3771149;-12240779;8O,91O,8BXO
16851;Visitacion Ave & Rutland St;3771147;-12240827;8I,91I,8BXI
16852;Visitacion Ave & Sawyer St;3771328;-12241424;8O,91O,8BXO
16853;Visitacion Ave & Sawyer St;3771324;-12241453;91I
16854;Visitacion Ave & Schwerin St;3771225;-12241050;8O,91O,8BXO
16855;Visitacion Ave & Schwerin St;3771218;-12241085;8I,91I,8BXI
16877;Valencia St & 24th St;3775186;-12242074;27I
16879;Valencia St & 25th St;3775028;-12242059;27I
16882;Valencia St & Cesar Chavez St;3774666;-12242025;12I
16896;West Portal Ave & 14th Ave;3773785;-12246914;57I
16898;West Portal Ave & 14th Ave;3773786;-12246904;91O,KI,KBUSI,MI
16899;West Portal Ave & 15th Ave;3773648;-12247052;57I
16904;West Portal Ave & Vicente St;3773984;-12246698;57O
16907;117 Warren Dr;3775368;-12245798;36I
16908;345 Warren Dr E;3775540;-12246131;36I
16909;400 Warren Dr E;3775691;-12246148;36I
16910;455 Warren Dr;3775772;-12246190;36I
16911;Warren Dr & Christopher Dr;3775376;-12245997;36I
16912;Warren Dr & Devonshire Way;3775447;-12246108;36I
16913;Warren Dr & Locksley Ave;3775869;-12246314;36I
16914;Warren Dr & Oakpark Dr;3775534;-12245635;36I
16920;Washington St & Jones St;3779404;-12241469;PHI
16921;Washington St & Larkin St;3779341;-12241980;27O
16922;Washington St & Leavenworth St;3779383;-12241629;PHI
16924;Washington St & Mason St;3779453;-12241136;PHI
16927;Washington St & Powell St/Chinatown;3779463;-12241004;PHI,PMI
16929;Washington St & Taylor St;3779426;-12241301;PHI
16931;Washington St & Webster St;3779172;-12243284;24I
16932;Wawona/46th Ave /SF Zoo;3773612;-12250435;LI,LOWLI
16933;Woodside Ave & Balceta Ave;3774649;-12245644;36O,44O,52O,LOWLI
16934;Woodside Ave & Hernandez Ave;3774638;-12245535;36I,44I,52I,LOWLO
16935;Woodside Ave & Hernandez Ave;3774628;-12245559;36O,44O,52O,LOWLI
16937;Woodside Ave & Portola Dr;3774577;-12245243;36I,44I,52I,KBUSO,LOWLO
16938;Woodside Ave & Portola Dr;3774562;-12245222;36O,52O,LOWLI
16939;Woodside Ave & Ulloa St;3774577;-12245383;36I,44I,52I,LOWLO
16940;Woodside Ave & Ulloa St;3774570;-12245406;36O,44O,52O,LOWLI
16942;356 Wilde Ave;3771705;-12240438;56I
16944;Wilde Ave & Brussels St;3771636;-12240124;56I
16945;Wilde Ave & Delta St;3771782;-12240718;56I
16946;Wilde Ave & Girard St;3771661;-12240025;56I
16949;Wilde Ave & Goettingen St;3771629;-12240230;56I
16950;Winston Dr & 20th Ave/Stonestown;3772702;-12247592;29I
16951;Winston Dr & 20th Ave /Stonestown;3772688;-12247574;18O,29O,58I
16952;Winston Dr & Buckingham/Stonestown;3772806;-12247849;18I,29I,58O
16953;Winston Dr & Buckingham/Stonestown;3772829;-12247893;18O,29O,58I
16954;Winston Dr & Lake Merced Blvd;3772712;-12248330;18I,29I,57O,58O
16955;Winston Dr & Lake Merced Blvd;3772704;-12248296;18O,29O,57I,58I
16961;Wisconsin St & 25th St;3775229;-12239856;19I
16964;Wisconsin St & Connecticut St;3775345;-12239867;19I
16968;Williams Ave & 3rd St;3772938;-12239295;54O
16969;Williams Ave & 3rd St;3772925;-12239285;54I
16970;Williams Ave & Reddy St;3772973;-12239525;54O
16971;Woolsey St & Bowdoin St;3772349;-12240941;54O
16972;Woolsey St & Bowdoin St;3772338;-12240961;54I
16978;Woolsey St & Hamilton St;3772374;-12240841;54O
16979;Woolsey St & Hamilton St;3772362;-12240864;54I
16980;Woolsey St & University St;3772271;-12241238;54O
16982;Whitney Young Cir & Progress St;3773334;-12238332;44I
16983;Whitney Young Cir & Progress St;3773325;-12238308;44O
16984;Cross Over Dr & Fulton St;3777235;-12248408;29I
16985;Yerba Buena Ave & Brentwood Ave;3773360;-12245896;43I
16986;Yerba Buena Ave & Brentwood Ave;3773370;-12245919;43O
16987;Yerba Buena Ave & Hazelwood Ave;3773456;-12245966;43I
16988;Yerba Buena Ave & Hazelwood Ave;3773439;-12245970;43O
16989;Yerba Buena Ave & Ravenwood Dr;3773531;-12246055;43I
16990;Yerba Buena Ave & Saint Elmo Way;3773262;-12245872;43O
16991;Metro Castro Station/Outbound;3776268;-12243529;KO,LO,MO
16992;Metro Embarcadero Station;3779313;-12239643;KI,LI,MI,NI
16993;Forest Hill Station Outbound;3774817;-12245919;KO,LO,MO
16994;Metro Montgomery Station/Outbound;3778879;-12240213;JO,KO,LO,MO,NO
16995;Metro Powell Station/Outbound;3778430;-12240782;JO,KO,LO,MO,NO
16996;Van Ness Station Outbound;3777523;-12241934;JO,KO,LO,MO,NO
16997;Metro Civic Center Station/Outbd;3777924;-12241422;JO,KO,LO,MO,NO
16998;Metro Church Station/Outbound;3776733;-12242932;KO,LO,MO
16999;7th St & Bryant St;3777459;-12240500;19I
17004;Avenue B & 9th Ave;3782324;-12237499;25I
17006;Blanken Ave & Gillette Ave;3771097;-12239661;56O
17007;Blanken Ave & Gillette Ave;3771100;-12239636;56O,56I
17008;Blanken Ave & Nueva Ave;3771121;-12239723;56O,56I
17009;Blanken Ave & Nueva Ave;3771119;-12239747;56O
17010;Blanken Ave & Peninsula Ave;3771159;-12239919;56O
17011;Blanken Ave & Peninsula Ave;3771162;-12239896;56O,56I
17012;Blanken Ave & Tunnel Ave;3771201;-12240092;56O
17020;Crestline Dr & Burnett Ave;3774930;-12244508;37O
17023;831 Ellsworth St;3773327;-12241526;67O
17024;Folsom St & 2nd St;3778546;-12239678;12I
17025;Frederick St & Masonic St;3776735;-12244482;6I
17026;Hahn St & Visitacion Ave;3771330;-12241549;8O,56O,91O,8BXO
17027;Lincoln Blvd & Girard Rd;3780055;-12245389;43O,43I
17028;Lombard & Richardson Ave;3779867;-12244511;43I
17032;Oakdale Ave & Loomis St;3774253;-12240416;23O
17036;Ocean Ave & Geneva Ave / City College;3772303;-12245245;29O,91I,KBUSO
17038;Powell St & Beach St;3780764;-12241214;28O
17039;Rutland St & Arleta Ave;3771385;-12240672;56I
17041;Rutland St & Campbell Ave;3771534;-12240619;56I
17044;Rutland St & Sunnydale Ave;3770990;-12240854;56O
17046;Rutland St & Visitacion Ave;3771135;-12240793;56O
17056;Union St & Buchanan St;3779758;-12243211;45O
17057;Visitacion Valley Middle School;3771621;-12241394;56O
17061;Wilde Ave & Rutland St;3771735;-12240521;56I
17065;19th Ave & Holloway/SF State;3772134;-12247518;MI
17067;Cayuga Ave & Onondaga Ave;3772208;-12243996;8I,29O
17073;Church St & Market St;3776751;-12242893;22I,JI
17074;Church St & Duboce Ave;3776932;-12242903;22I,NOWLO
17075;Duboce Ave & Noe St;3776922;-12243365;NBUSO
17077;Evans Ave & Mendell St;3774090;-12238456;19I,44O
17078;Juan Bautista Cir & Font Blvd;3771749;-12247744;57O
17099;Mission St & San Jose Ave;3770637;-12245998;14I
17109;West Portal/Sloat/St Francis Circle;3773482;-12247145;KI,MI
17113;Junipero Serra Blvd & Ocean Ave;3773163;-12247171;KI
17114;Junipero Serra Blvd & Ocean Ave;3773127;-12247182;KO
17123;Market St & Sanchez St;3776563;-12243122;FI
17125;West Portal Ave & 14th Ave;3773806;-12246898;91I,KO,KBUSO,MO
17127;Geneva Ave & Rio Verde St;3770714;-12241571;9O,9RO
17128;Tioga Ave & Rutland St;3771660;-12240572;56I
17129;Mission St & 7th St;3777935;-12241050;14I
17142;California St & Van Ness Ave;3779041;-12242224;CAI
17145;The Embarcadero & Brannan St;3778463;-12238798;NO
17149;One Letterman;3779805;-12245013;43I
17151;Portola Ave & Claremont Ave;3773985;-12246504;48O
17160;California St & 8th Ave;3778479;-12246682;1O,1XO
17164;San Jose Ave & Geneva Ave;3772063;-12244655;MI
17166;4th St & King St;3777628;-12239386;TO
17171;3rd St & Paul Ave;3772226;-12239584;91O,TBUSI
10390;19th Avenue & Holloway/SF State;3772119;-12247515;28I,29I,91O,28RI
10913;Dublin St & La Grande Ave;3771919;-12242580;52I
13016;3rd St & 4th St;3777262;-12238979;91O,TBUSI
13018;Bacon St & San Bruno Ave;3772786;-12240299;54O
13019;Bacon St & San Bruno Ave;3772765;-12240327;54I
13020;Bacon St & Somerset St;3772667;-12240746;54O
13021;Bacon St & Somerset St;3772654;-12240766;54I
13023;Baker Beach Parking Lot SW;3779025;-12248226;29O,29I
13024;Baker St & Greenwich St;3779761;-12244569;45O
13031;Bay St & Midway St;3780609;-12240916;8I,8BXI
13032;Balboa St & 4th Ave;3777740;-12246175;31O
13033;Balboa St & 4th Ave;3777726;-12246197;31I
13034;Balboa St & 6th Ave;3777729;-12246416;31O
13035;Balboa St & 6th Ave;3777717;-12246385;31I
13036;Balboa St & 8th Ave;3777720;-12246604;31O
13037;Balboa St & 8th Ave;3777706;-12246626;31I
13038;Balboa St & 10th Ave;3777710;-12246817;31O
13039;Balboa St & 10th Ave;3777697;-12246839;31I
13040;Balboa St & 12th Ave;3777700;-12247031;31O
13041;Balboa St & 12th Ave;3777687;-12247053;31I
13043;Balboa St & 17th Ave;3777676;-12247577;31O
13044;Balboa St & 17th Ave;3777663;-12247599;31I
13045;Balboa St & 19th Ave;3777666;-12247791;31O
13046;Balboa St & 19th Ave;3777653;-12247813;31I
13047;Balboa St & 21st Ave;3777656;-12248006;31O
13048;Balboa St & 21st Ave;3777643;-12248027;31I
13049;Balboa St & 23rd Ave;3777647;-12248219;31O
13050;Balboa St & 23rd Ave;3777633;-12248242;31I
13051;Balboa St & 25th Ave;3777636;-12248461;31O
13052;Balboa St & 25th Ave;3777624;-12248430;31I
13053;Balboa St & 28th Ave;3777622;-12248755;31O
13054;Balboa St & 28th Ave;3777609;-12248777;31I
13055;Balboa St & 30th Ave;3777611;-12248996;31O
13056;Balboa St & 30th Ave;3777599;-12248991;31I
13057;Balboa St & 32nd Ave;3777602;-12249184;31O
13058;Balboa St & 32nd Ave;3777589;-12249206;31I
13059;Balboa St & 34th Ave;3777579;-12249420;18I,31I
13060;Balboa St & 35th Ave;3777590;-12249458;18O,31O
13061;Balboa St & 37th Ave;3777578;-12249720;18O,31O
13062;Balboa St & 37th Ave;3777565;-12249742;18I,31I
13063;Balboa St & 40th Ave;3777564;-12250040;18O,31O
13064;Balboa St & 40th Ave;3777550;-12250062;18I,31I
13065;Balboa St & 43rd Ave;3777548;-12250362;18O,31O
13066;Balboa St & 43rd Ave;3777535;-12250384;18I,31I
13067;Balboa St & Arguello Blvd;3777747;-12245886;31O
13070;Balboa St & Park Presidio Blvd;3777690;-12247223;31O
13071;Balboa St & Park Presidio Blvd;3777679;-12247241;31I
13072;Broderick St & Bay St;3780154;-12244480;30O
13074;Broderick St & Beach St;3780342;-12244518;30O
13075;Broderick St & Francisco St;3780062;-12244460;30O
13076;Broderick St & Jefferson St;3780434;-12244536;30O
13077;Broderick St & North Point St;3780248;-12244498;30O
13082;Broadway & Columbus Ave;3779783;-12240634;12O
13084;Broadway & Montgomery St;3779813;-12240396;12O
13085;Broadway & Steiner St;3779413;-12243644;22I
13086;Broadway & Steiner St;3779406;-12243628;22O
13087;Broadway & Stockton St/Chinatown;3779759;-12240829;12O
13089;Beale St & Mission St;3779194;-12239688;5I,7I,38I,30XI,38RI,5RI
13092;Beach St & Mason St;3780741;-12241412;FO,FBUSO,LOWLO
13093;Beach St & Polk St;3780638;-12242320;19O
13095;Beach St & Stockton St;3780784;-12241081;FO,FBUSO,LOWLO
13096;Bemis St & Moffitt St;3773666;-12243118;35O
13103;3rd St & 20th St;3776079;-12238846;15I,91I,TBUSO
13104;3rd St & 20th St;3776061;-12238873;15O,91O,TBUSI
13107;3rd St & 23rd St;3775569;-12238790;91I,TBUSO
13108;3rd St & 23rd St;3775506;-12238810;91O,TBUSI
13113;3rd St & Bayview St;3773220;-12239173;91O,TBUSI
13114;3rd St & Brannan St;3777928;-12239318;15I,30O,45O,91I,TBUSO
13115;3rd St & Carroll Ave;3772567;-12239430;91O,TBUSI
13116;3rd St & Carroll Ave;3772530;-12239420;91I,TBUSO
13123;3rd St & Evans Ave;3774244;-12238815;15O,91O,TBUSI
13124;3rd St & Folsom St / Moscone Center;3778420;-12239933;8I,30O,45O,91I,8AXI,8BXI,TBUSO
13127;3rd St & Hudson Ave;3774012;-12238870;54I,91I,TBUSO
13129;3rd St & Innes Ave;3773932;-12238926;54O,91O,TBUSI
13134;3rd St & La Salle Ave;3773721;-12238980;54I,91I,TBUSO
13135;3rd St & Kirkwood Ave;3773793;-12238962;54O,91O,TBUSI
13136;3rd St & Mission St / Moscone Center;3778637;-12240211;8I,15I,30O,45O,91I,8AXI,8BXI
13141;3rd St & Palou Ave;3773409;-12239093;24I,54I,91I,TBUSO
13143;3rd St & Oakdale Ave;3773479;-12239072;54O,91O,TBUSI
13144;3rd St & Bryant St;3778165;-12239620;8I,30O,45O,91I,8AXI,8BXI
13145;3rd St & Revere Ave;3773225;-12239146;91I,TBUSO
13146;3rd St & Salinas Ave;3772086;-12239646;91O,TBUSI
13149;3rd St & Van Dyke Ave;3772924;-12239259;91I
13150;3rd St & Williams Ave;3772917;-12239278;91O,TBUSI
13153;4th St & 3rd St;3777297;-12238969;91I,TBUSO
13156;4th St & Brannan St;3777831;-12239660;91O,TBUSI
13158;4th St & Folsom St / Moscone Center;3778208;-12240133;8O,30I,45I,91O,8AXO,8BXO,TBUSI
13160;4th St & Mission St / Moscone Center;3778426;-12240412;8O,15O,30I,45I,91O,8AXO,8BXO
13161;4th St & Market St;3778541;-12240553;5O,8O,15O,30I,45I,91O,8AXO,8BXO,TBUSI
13163;4th St & Townsend St/Caltrain;3777711;-12239514;15O
13164;4th St & Townsend St/Caltrain;3777689;-12239490;91O
13177;6th Ave & Balboa St;3777715;-12246392;44I
13178;6th Ave & Balboa St;3777699;-12246409;44O
13180;6th Ave & Clement St;3778305;-12246438;44I
13181;6th Ave & Clement St;3778303;-12246453;44O
13183;6th Ave & Fulton St;3777381;-12246374;5O
13184;6th Ave & Geary Blvd;3778088;-12246418;44I
13185;6th Ave & Geary Blvd;3778077;-12246435;44O
13188;1697 7th Ave;3775660;-12246374;36I,43O,44O
13189;1697 7th Ave;3775677;-12246357;43I,44I
13191;7th St & Brannan St;3777327;-12240337;19I
13192;7th St & Folsom St;3777686;-12240790;19I,27I
13193;7th St & Harrison St;3777573;-12240646;19I
13194;7th St & Howard St;3777794;-12240922;19I,27I
13195;7th St & Mission St;3777933;-12241103;19I,27I
13196;7th St & Market St;3778031;-12241240;19I
13201;8th Ave & Fulton St;3777364;-12246581;44I
13202;8th Ave & Fulton St;3777348;-12246598;44O
13203;8th St & Brannan St;3777118;-12240539;19O
13204;8th St & Bryant St;3777245;-12240693;19O
13205;8th St & Folsom St;3777477;-12240992;19O,27O
13206;8th St & Harrison St;3777354;-12240838;19O
13208;8th St & Mission St;3777724;-12241303;19O,27O
13209;8th St & Market St;3777850;-12241460;19O,27O
13211;9th Ave & Irving St;3776429;-12246624;44I
13213;9th Ave & Irving St;3776380;-12246639;44O
13214;9th Ave & Judah St;3776209;-12246608;6I,43I,44I
13215;9th Ave & Judah St;3776204;-12246624;6O,43O,44O,66O
13216;9th Ave & Kirkham St;3776041;-12246615;6O,43O,44O,66O
13217;9th Ave & Kirkham St;3776024;-12246595;6I,43I,44I
13218;9th Ave & Lawton St;3775853;-12246602;6O,43O,44O,66O
13219;9th Ave & Lawton St;3775836;-12246583;6I
13220;9th Ave & Lincoln Way;3776585;-12246634;44I
13221;9th Ave & Lincoln Way;3776569;-12246652;44O
13222;9th Ave & Moraga St;3775668;-12246588;6O
13223;9th Ave & Moraga St;3775651;-12246569;6I
13224;9th Ave & Noriega St;3775480;-12246576;6O
13225;9th Ave & Noriega St;3775463;-12246555;6I
13226;9th Ave & Ortega St;3775294;-12246563;6O
13229;9th St & Avenue H;3782520;-12237006;25I
13230;10th Ave & Ortega St;3775272;-12246650;6I
13231;10th Ave & Pacheco St;3775086;-12246638;6I
13232;10th Ave & Pacheco St;3775070;-12246655;6O
13233;10th Ave & Quintara St;3774932;-12246626;6I
13234;10th Ave & Quintara St;3774916;-12246643;6O
13235;11th St & Bryant St;3776981;-12241130;9I,90I
13238;11th St & Harrison St;3777069;-12241253;9I,12O,27O,90I,9RI
13239;11th St & Harrison St;3777056;-12241249;9O,90O,9RO
13240;11th St & Howard St;3777333;-12241573;9I,90I
13241;11th St & Howard St;3777283;-12241538;9O,90O
13243;11th St & Mission St;3777404;-12241689;9O,90O
13245;11th St & Market St;3777537;-12241858;9O,9RO
13247;14th Ave & Quintara St;3774888;-12247071;6I
13248;14th Ave & Santiago St;3774503;-12247030;48O
13249;14th Ave & Taraval St;3774340;-12247030;48I
13250;14th Ave & Taraval St;3774317;-12247017;48O
13251;14th Ave & Ulloa St;3774160;-12247004;48O
13252;14th Ave & Ulloa St;3774153;-12247018;48I
13253;14th St & Alpine Ter;3776730;-12243721;37I
13254;14th St & Church St;3776777;-12242909;37I
13255;14th St & Church St;3776767;-12242913;37O
13256;14th St & Castro St;3776738;-12243584;37I
13257;14th St & Castro St;3776728;-12243578;37O
13258;14th St & Noe St;3776751;-12243327;37I
13259;14th St & Noe St;3776740;-12243356;37O
13260;14th St & Sanchez St;3776767;-12243110;37I
13261;14th St & Sanchez St;3776754;-12243128;37O
13262;15th Ave & Noriega St;3775411;-12247217;66O
13263;15th Ave & Ortega St;3775268;-12247206;66O
13264;15th Ave & Pacheco St;3775081;-12247196;66O
13265;15th Ave & Quintara St;3774891;-12247183;66O
13266;15th Ave & Taraval St;3774312;-12247130;LO,LOWLO
13267;15th Ave & Taraval St;3774297;-12247139;LOWLI
13270;15th Ave & West Portal Ave;3773639;-12247038;57O
13272;16th Ave & Lawton St;3775811;-12247367;66I
13273;16th Ave & Lawton St;3775930;-12247370;66O
13275;16th Ave & Lomita Ave;3775697;-12247351;66O
13276;16th Ave & Moraga St;3775630;-12247361;66I
13277;16th Ave & Moraga St;3775636;-12247368;66O
13278;16th Ave & Noriega St;3775425;-12247321;66I
13279;16th Ave & Ortega St;3775240;-12247309;66I
13280;16th Ave & Pacheco St;3775054;-12247295;66I
13281;16th St & Bryant St;3776566;-12241029;22I,33I,55I
13282;16th St & Bryant St;3776559;-12241041;22O,33O,55O
13283;16th St & Church St;3776458;-12242852;22I
13284;16th St & Dolores St;3776471;-12242652;22I
13285;16th St & Dolores St;3776461;-12242629;22O
13291;16th St & Mission St;3776515;-12241961;22I,55I
13292;16th St & Mission St;3776502;-12241928;33O
13293;16th St & Mission St;3776498;-12241984;22O,55O
13295;16th St & Potrero Ave;3776580;-12240762;22I,33I,55I
13296;16th St & Potrero Ave;3776576;-12240761;22O,33O,55O
13299;16th St & Shotwell St;3776522;-12241605;22O,33O,55O
13300;16th St & Valencia St;3776499;-12242175;22I
13301;16th St & Valencia St;3776485;-12242206;22O
13304;17th Ave & Rivera St;3774698;-12247391;48I
13305;17th Ave & Rivera St;3774674;-12247371;48O
13306;17th Ave & Santiago St;3774511;-12247374;48I
13307;17th St & Belvedere St;3776176;-12244768;37I
13309;17th St & Clayton St;3776185;-12244670;37I
13310;17th St & Cole St;3776168;-12244898;37I
13311;17th St & Castro St;3776258;-12243498;FI,FBUSI
13314;17th St & Diamond St;3776241;-12243749;37O
13322;18th St & Church St;3776137;-12242820;33I
13323;18th St & Church St;3776125;-12242814;33O
13325;18th St & Castro St;3776095;-12243515;33I
13326;18th St & Castro St;3776085;-12243484;33O
13327;18th St & Danvers St;3776035;-12244354;33I
13328;18th St & Danvers St;3776024;-12244349;33O
13329;18th St & Diamond St;3776070;-12243729;33O
13330;18th St & Dolores St;3776149;-12242624;33I
13331;18th St & Dolores St;3776139;-12242593;33O
13332;18th St & Eureka St;3776076;-12243815;33I
13333;18th St & Guerrero St;3776162;-12242396;33I
13334;18th St & Guerrero St;3776152;-12242365;33O
13335;18th St & Hattie St;3776059;-12244109;33I
13336;18th St & Hattie St;3776049;-12244078;33O
13338;18th St & Mission St;3776190;-12241951;33I
13339;18th St & Market St;3775979;-12244444;33I
13340;18th St & Noe St;3776109;-12243269;33I
13341;18th St & Noe St;3776096;-12243290;33O
13344;18th St & Sanchez St;3776123;-12243046;33I
13345;18th St & Sanchez St;3776109;-12243068;33O
13348;18th St & Valencia St;3776176;-12242173;33I
13349;18th St & Valencia St;3776166;-12242142;33O
13352;19th Ave & Buckingham/Stonestown;3772590;-12247524;18I
13354;19th Ave & Eucalyptus Dr;3773081;-12247501;28O,91I,28RO
13355;19th Ave & Eucalyptus Dr;3773130;-12247476;28I,91O,28RI
13356;19th Ave & Holloway/SF State;3772111;-12247530;28O,29O,28RO
13358;19th Ave & Holloway/SF State;3772134;-12247524;MO
13359;19th Ave & Irving St;3776368;-12247731;28O,91I
13360;19th Ave & Irving St;3776343;-12247704;28I,91O
13361;19th Ave & Junipero Serra Blvd;3771689;-12247228;MI
13362;19th Ave & Junipero Serra Blvd;3771805;-12247318;28I
13363;19th Ave & Junipero Serra Blvd;3771732;-12247297;28O
13364;19th Ave & Judah St;3776177;-12247696;28I,91O,28RI
13365;19th Ave & Judah St;3776140;-12247711;28O,91I,28RO
13368;19th Ave & Lawton St;3775808;-12247663;28I,91O
13369;19th Ave & Lawton St;3775789;-12247678;28O,91I
13371;19th Ave & Lincoln Way;3776538;-12247740;28O,91I,28RO
13374;19th Ave & Noriega St;3775432;-12247637;28I,91O,28RI
13375;19th Ave & Noriega St;3775392;-12247653;28O,91I,28RO
13376;19th Ave & Randolph St;3771620;-12247167;MO
13379;19th Ave & Ortega St;3775272;-12247619;28I,91O
13380;19th Ave & Ortega St;3775206;-12247640;28O,91I
13383;19th Ave & Quintara St;3774853;-12247590;28I,91O,28RI
13384;19th Ave & Quintara St;3774830;-12247614;28O,91I,28RO
13385;19th Ave & Randolph St;3771486;-12247025;MI
13387;19th Ave & Randolph St;3771444;-12247000;MO
13388;19th Ave & Rivera St;3774715;-12247583;28I,91O
13389;19th Ave & Rivera St;3774647;-12247601;28O,91I
13390;19th Ave & Sloat Blvd;3773456;-12247520;28O,91I
13391;19th Ave & Sloat Blvd;3773472;-12247497;28I,91O
13394;19th Ave & Taraval St;3774331;-12247554;28I,91O,28RI
13395;19th Ave & Taraval St;3774259;-12247574;28O,91I,28RO
13398;19th Ave & Vicente St;3773955;-12247531;28I,91O
13399;19th Ave & Vicente St;3773901;-12247553;28O,91I
13402;19th Ave & Winston/Stonestown;3772719;-12247468;28I,91O,28RI
13403;19th Ave & Winston/Stonestown;3772702;-12247494;MO
13406;20th Av/Stonestown Mall;3772956;-12247595;57I
13408;20th Ave & Winston/Stonestown;3772687;-12247594;18I,57I,58O
13409;20th Ave & Winston/Stonestown;3772634;-12247613;57O
13410;20th St & 3rd St;3776054;-12238871;55I
13414;20th St & Collingwood St;3775768;-12243597;35O
13415;20th St & Eureka St;3775756;-12243787;35O
13424;21st St & Douglass St;3775536;-12243901;35I
13425;22nd Ave & Irving St;3776368;-12248027;7I
13426;22nd Ave & Judah St;3776146;-12248011;7I
13427;22nd Ave & Kirkham St;3775959;-12247998;7I
13428;22nd Ave & Lawton St;3775775;-12247985;7I
13429;22nd Ave & Lincoln Way;3776519;-12248037;7I
13430;22nd Ave & Moraga St;3775590;-12247971;7I
13431;22nd Ave & Noriega St;3775434;-12247961;7I
13435;22nd St Caltrain Station/Iowa;3775775;-12239227;48O,55I
13436;22nd St & Minnesota St;3775787;-12239008;55I
13437;22nd St & Minnesota St;3775781;-12239027;48I,55O
13439;22nd St Caltrain Station/Iowa;3775767;-12239231;48I,55O
13441;23rd Ave & Irving St;3776313;-12248148;7O
13442;23rd Ave & Judah St;3776161;-12248138;7O
13443;23rd Ave & Kirkham St;3775974;-12248124;7O
13444;23rd Ave & Lawton St;3775787;-12248111;7O
13445;23rd Ave & Lincoln Way;3776503;-12248161;7O
13446;23rd Ave & Moraga St;3775601;-12248099;7O
13447;23rd Ave & Noriega St;3775414;-12248086;7O
13450;23rd St & Kansas St;3775445;-12240267;48I
13452;23rd St & Rhode Island St;3775451;-12240169;19I,48I
13453;23rd St & Utah St;3775442;-12240494;48O
13454;23rd St & Utah St;3775430;-12240530;48I
13458;24th St & Bryant St;3775285;-12240928;48O
13459;24th St & Bryant St;3775276;-12240897;48I
13460;24th St & Church St;3775178;-12242733;48O
13461;24th St & Church St;3775164;-12242754;48I
13462;24th St & Castro St;3775136;-12243425;48I
13463;24th St & Castro St;3775126;-12243394;48I
13465;24th St & Diamond St;3775109;-12243640;35O
13466;24th St & Dolores St;3775190;-12242531;48O
13467;24th St & Dolores St;3775179;-12242526;48I
13468;24th St & Douglass St;3775110;-12243836;35I
13469;24th St & Folsom St;3775256;-12241424;48O,67I
13470;24th St & Folsom St;3775246;-12241393;48I
13471;24th St & Guerrero St;3775205;-12242277;48O
13472;24th St & Guerrero St;3775191;-12242298;48I
13473;24th St & Harrison St;3775269;-12241205;48O
13474;24th St & Harrison St;3775259;-12241174;48I
13475;24th St & Hoffman Ave;3775098;-12244050;35I
13476;24th St & Mission St;3775232;-12241833;27I,48O,67O
13477;24th St & Mission St;3775218;-12241855;48I
13478;24th St & Noe St;3775151;-12243177;48O
13480;24th St & Potrero Ave;3775299;-12240669;48O
13481;24th St & Sanchez St;3775165;-12242955;48O
13482;24th St & Sanchez St;3775151;-12242977;48I
13483;24th St & South Van Ness Ave;3775244;-12241616;48O,67I
13484;24th St & South Van Ness Ave;3775231;-12241637;48I
13485;24th St & Valencia St;3775218;-12242056;48O
13486;24th St & Valencia St;3775206;-12242051;48I
13489;25th Ave & Balboa St;3777642;-12248456;29O
13490;25th Ave & Balboa St;3777619;-12248436;29I
13492;25th Ave & California St;3778381;-12248485;29I
13495;25th Ave & Clement St;3778215;-12248498;29O
13496;25th Ave & Clement St;3778195;-12248471;29I
13497;25th Ave & El Camino Del Mar;3778754;-12248514;29I
13498;25th Ave & El Camino Del Mar;3778737;-12248536;29O,29I
13499;25th Ave & Fulton St;3777269;-12248430;29O
13500;25th Ave & Geary Blvd;3778025;-12248484;29O
13501;25th Ave & Geary Blvd;3777992;-12248462;29I
13504;25th St & Connecticut St;3775236;-12239634;48O
13505;25th St & Connecticut St;3775224;-12239662;19O,48I
13507;25th St & Dakota St;3775250;-12239483;48O
13510;25th St & Noe St;3774973;-12243162;48I
13511;25th St & Potrero Ave;3775141;-12240668;33I
13512;25th St & Wisconsin St;3775224;-12239831;48O
13513;Wisconsin St &  25th St;3775204;-12239839;19O,48I
13514;26th St & Castro St;3774815;-12243363;24I
13516;26th St & De Haro St;3775086;-12240015;19I,48O
13517;26th St & De Haro St;3775075;-12240002;19O,48I
13520;26th St & Noe St;3774827;-12243177;24I
13521;26th St & Noe St;3774817;-12243164;24O
13522;26th St & Rhode Island St;3775072;-12240112;19I,48O
13524;26th St & Wisconsin St;3775111;-12239866;19I,48O
13525;29th Ave & Vicente St;3773896;-12248611;66I
13526;30th Ave & Quintara St;3774799;-12248780;66I
13527;30th Ave & Quintara St;3774808;-12248793;66O
13528;30th Ave & Rivera St;3774636;-12248780;66O
13529;30th Ave & Rivera St;3774616;-12248767;66I
13530;30th Ave & Santiago St;3774451;-12248765;66O
13531;30th Ave & Santiago St;3774427;-12248756;66I
13532;30th Ave & Taraval St;3774265;-12248754;66O
13533;30th Ave & Taraval St;3774241;-12248743;66I
13534;30th Ave & Ulloa St;3774077;-12248739;66O
13535;30th St & Church St;3774216;-12242637;24I
13536;30th St & Church St;3774204;-12242676;24O
13537;30th St & Dolores St;3774230;-12242403;24I,36I,JI
13538;30th St & Dolores St;3774217;-12242446;24O,36O,JO
13540;30th St & Mission St;3774241;-12242204;24I,36I
13541;30th St & Mission St;3774231;-12242217;14O,24O
13542;30th St & Noe St;3774188;-12243079;24I
13543;30th St & Sanchez St;3774202;-12242860;24I
13544;30th St & Sanchez St;3774191;-12242902;24O
13546;32nd Ave & California St;3778342;-12249244;1I,1XI
13547;32nd Ave & California St;3778343;-12249255;1O,1XO
13548;32nd Ave & Clement St;3778200;-12249234;1I,1XI
13549;32nd Ave & Clement St;3778180;-12249242;1O,1XO
13550;32nd Ave & Geary Blvd;3777994;-12249230;1O
13551;33rd Ave & Anza St;3777786;-12249325;18O,38O
13552;33rd Ave & Anza St;3777769;-12249308;18I
13553;33rd Ave & Balboa St;3777603;-12249297;18I
13554;33rd Ave & Balboa St;3777600;-12249313;18O,38O
13555;33rd Ave & Clement St;3778154;-12249335;1I,18O,18I,1XI
13556;33rd Ave & Clement St;3778150;-12249352;18O,1XO
13557;33rd Ave & Geary Blvd;3777982;-12249323;1XI
13558;33rd Ave & Geary Blvd;3777982;-12249339;18O
13559;33rd Ave & Geary Blvd;3777955;-12249322;18O,18I
13560;33rd Ave & Geary Blvd;3777957;-12249338;38O
13561;36th Ave & Lincoln Way;3776456;-12249537;29I
13562;37th Ave & Lincoln Way;3776436;-12249662;29O
13563;39th Ave & Quintara St;3774762;-12249742;48O
13564;39th Ave & Rivera St;3774596;-12249731;48O
13565;39th Ave & Rivera St;3774596;-12249747;48I
13566;42nd Ave & Clement St;3778109;-12250299;38O
13567;43rd Ave & Clement St;3778101;-12250423;38I,38O
13568;43rd Ave & Point Lobos Ave;3777978;-12250414;38I,38O
13570;45th Ave & Balboa St;3777524;-12250580;18I,31I
13571;45th Ave & Balboa St;3777521;-12250596;18O,31O
13572;45th Ave & Cabrillo St;3777357;-12250567;18I,31I
13573;45th Ave & Cabrillo St;3777354;-12250583;18O,31O
13574;46th Ave & Irving St;3776238;-12250614;18O
13575;46th Ave & Irving St;3776221;-12250597;18I
13576;46th Ave & Judah St;3776052;-12250602;18O
13577;46th Ave & Judah St;3776040;-12250590;18I
13578;46th Ave & Kirkham St;3775865;-12250589;18O
13579;46th Ave & Kirkham St;3775848;-12250572;18I
13580;46th Ave & Lawton St;3775678;-12250575;18O
13581;46th Ave & Lawton St;3775661;-12250558;18I
13582;46th Ave & Lincoln Way;3776404;-12250611;18I
13583;46th Ave & Lincoln Way;3776405;-12250627;18O
13584;46th Ave & Moraga St;3775492;-12250562;18O
13585;46th Ave & Moraga St;3775476;-12250545;18I
13586;46th Ave & Noriega St;3775283;-12250532;18I
13587;46th Ave & Noriega St;3775284;-12250548;18O
13588;46th Ave & Ortega St;3775119;-12250537;18O
13589;46th Ave & Ortega St;3775102;-12250519;18I
13590;46th Ave & Pacheco St;3774933;-12250524;18O
13591;46th Ave & Pacheco St;3774916;-12250507;18I
13592;46th Ave & Quintara St;3774746;-12250510;18O
13593;46th Ave & Quintara St;3774729;-12250493;18I,48I
13594;46th Ave & Rivera St;3774559;-12250497;18O
13595;46th Ave & Rivera St;3774542;-12250480;18I
13596;46th Ave & Santiago St;3774374;-12250483;18O
13597;46th Ave & Santiago St;3774357;-12250466;18I
13598;46th Ave & Taraval St;3774185;-12250471;18O
13599;46th Ave & Taraval St;3774168;-12250453;18I,LI,LOWLI
13600;46th Ave & Ulloa St;3774000;-12250458;18O,LO,LOWLO
13601;46th Ave & Ulloa St;3773983;-12250441;18I,LI,LOWLI
13602;46th Ave & Vicente St;3773814;-12250444;18O,LO,LOWLO
13603;46th Ave & Vicente St;3773797;-12250427;18I,LI,LOWLI
13604;46th Ave & Wawona St;3773611;-12250414;18I
13606;47th Ave & Wawona St;3773602;-12250537;18O
13608;48th Ave & Point Lobos Ave;3777902;-12250941;38I,38RI
13612;Cyril Magnin St & Market St;3778401;-12240821;31O
13613;46 Addison St;3773774;-12243101;35I
13614;164 Addison  St;3773817;-12243281;35I
13615;Addison St & Diamond Heights Blvd;3774004;-12243572;35O
13616;Addison  St & Digby St;3774000;-12243361;35I
13617;Addison  St & Farnum St;3774019;-12243422;35I
13618;Addison  St & Farnum St;3774006;-12243443;35O
13619;Alana Way & Thomas Mellon Cir;3770914;-12239329;56O,56I
13621;Alemany Blvd & Arch St;3771163;-12246690;54O
13622;Alemany Blvd & Arch St;3771142;-12246717;54I
13628;Alemany Blvd & St Charles Ave;3771036;-12246946;54I,57I,58I
13630;Alemany Blvd & Victoria St;3771183;-12246507;54O
13631;Alemany Blvd & Victoria St;3771170;-12246519;54I
13641;Arch St & Alemany Blvd;3771166;-12246711;57O,58O
13642;Arguello Blvd & Balboa St;3777708;-12245864;33O
13643;Arguello Blvd & California St;3778560;-12245909;33I
13644;Arguello Blvd & California St;3778556;-12245925;33O
13645;Arguello Blvd & Clement St;3778307;-12245907;33O
13647;Arguello Blvd & Euclid Ave;3778374;-12245896;33I
13648;Arguello Blvd & Fulton St;3777442;-12245830;33I
13649;Arguello Blvd & Geary Blvd;3778143;-12245896;33O
13650;Arguello Blvd & Geary Blvd;3778108;-12245876;33I
13651;Arguello Blvd & Turk St;3777748;-12245852;33I
13656;Ashbury St & Clifford Ter;3776428;-12244595;33I
13657;Ashbury St & Clifford Ter;3776430;-12244610;33O
13659;Ashbury St & Clayton St;3776298;-12244680;33I
13661;Ashbury St & Frederick St;3776715;-12244628;33I
13662;Ashbury St & Haight St;3776994;-12244685;33I,37O
13663;Ashbury St & Piedmont St;3776530;-12244607;33O
13664;Ashbury St & Piedmont St;3776515;-12244588;33I
13665;Ashbury St & Waller St;3776916;-12244685;33O
13666;Ashbury St & Waller St;3776901;-12244666;33I
13670;Avenue B & Gateview Ave;3782695;-12237740;25I
13680;Avalon Ave & La Grande Ave;3772474;-12242422;54I
13681;Avalon Ave & La Grande Ave;3772487;-12242413;54O
13682;Avalon Ave & Peru Ave;3772508;-12242342;54I
13685;Bacon St & Girard St;3772744;-12240451;54O
13686;Bacon St & Girard St;3772732;-12240470;54I
13687;Bacon St & Goettingen St;3772691;-12240648;54O
13688;Bacon St & Goettingen St;3772680;-12240667;54I
13689;Beverly St & Garfield St;3771973;-12247174;29O
13690;Bernal Heights Blvd & Bradford St;3774183;-12240978;67O
13691;Bernal Heights Blvd & Powhattan Ave;3774151;-12241067;67I
13692;Blanken Ave & Tunnel Ave;3771202;-12240068;56O,56I
13693;Bemis St & Addison  St;3773772;-12242953;35O
13694;Bosworth St & Elk St;3773487;-12244007;44O
13695;Bosworth St & Diamond St;3773360;-12243401;44I,52I
13696;Bosworth St & Diamond St;3773349;-12243408;35I,44O,52O
13697;Bosworth St & Elk St;3773500;-12244009;44I
13698;Bosworth St & Lippard Ave;3773392;-12243571;44I
13699;Bosworth St & Lippard Ave;3773383;-12243597;44O
13700;Bosworth St & Marsily St;3773347;-12242794;23I
13701;Bosworth St & Milton St;3773349;-12242933;23O
13702;Bosworth St & Milton St;3773332;-12242952;23I
13703;Bosworth St & Mission St;3773372;-12242670;23O
13704;Bosworth St & Rotteck St;3773321;-12243130;23O
13705;Lincoln Blvd & Bowley St;3778846;-12248262;29O,29I
13706;Bowley St & Lincoln Blvd;3779208;-12248158;29O,29I
13708;Bradford St & Bernal Heights Blvd;3774201;-12240940;67I
13710;Bradford St & Esmeralda Ave;3774285;-12240934;67I
13712;Burnett Ave & Crestline Dr;3774912;-12244494;37I
13713;Burnett Ave & Dawnview Way;3774808;-12244509;37I
13715;Broad St & Capitol Ave;3771319;-12245892;MI
13716;Broad St & Capitol Ave;3771315;-12245916;MO
13717;Broad St & Orizaba Ave;3771318;-12246233;MI
13718;Broad St & Plymouth Ave;3771322;-12245593;MI
13719;Broad St & Plymouth Ave;3771316;-12245618;MO
13721;Bridge View Dr & Scotia Ave;3773184;-12239940;54O
13722;Bridge View Dr & Topeka Ave;3773320;-12239769;54I
13723;Bryant St & 4th St;3777900;-12239867;8I,8AXI,8BXI
13724;Bryant St & 5th St;3777795;-12239995;8I,8AXI,8BXI
13725;Bryant St & 6th St;3777616;-12240223;8I,8AXI,8BXI
13730;Bryant St & 16th St;3776549;-12241040;27I
13731;Bryant St & 16th St;3776530;-12241054;27O
13732;Bryant St & 17th St;3776422;-12241028;27I
13733;Bryant St & 17th St;3776402;-12241041;27O
13734;Bryant St & 18th St;3776187;-12241020;27O
13735;Bryant St & 18th St;3776167;-12241004;27I
13736;Bryant St & 19th St;3776058;-12241008;27O
13737;Bryant St & 19th St;3776038;-12240991;27I
13738;Bryant St & 20th St;3775933;-12240993;27O
13739;Bryant St & 20th St;3775911;-12240966;27I
13740;Bryant St & 21st St;3775751;-12240950;27I
13741;Bryant St & 21st St;3775740;-12240961;27O
13742;Bryant St & 22nd St;3775621;-12240942;27I
13743;Bryant St & 22nd St;3775572;-12240949;27O
13744;Bryant St & 23rd St;3775431;-12240919;27I
13745;Bryant St & 23rd St;3775415;-12240932;27O
13746;Bryant St & 24th St;3775291;-12240909;27I
13747;Bryant St & 24th St;3775273;-12240918;27O
13748;Bryant St & 25th St;3775130;-12240907;27O
13749;Bryant St & 25th St;3775111;-12240889;27I
13750;Bryant St & 26th St;3774969;-12240891;27O
13751;Bryant St & 26th St;3774951;-12240873;27I
13756;Bryant St & Mariposa St;3776314;-12241032;27O
13757;Bryant St & Mariposa St;3776294;-12241016;27I
13758;Brazil Ave & Athens St;3772162;-12242829;52I
13759;Brazil Ave & Athens St;3772166;-12242857;52O
13760;Brazil Ave & Madrid St;3772314;-12243151;52I
13761;Brazil Ave & Mission St;3772472;-12243465;52I
13762;Brazil Ave & Moscow St;3772122;-12242748;52I
13763;Brazil Ave & Moscow St;3772128;-12242776;52O
13764;Brazil Ave & Munich St;3772090;-12242699;52O
13765;Brazil Ave & Naples St;3772238;-12242990;52I
13766;Brazil Ave & Paris St;3772396;-12243308;52I
13767;Brazil Ave & Prague St;3772052;-12242616;52O
13768;240 Bayshore Blvd;3774435;-12240458;9O,90O
13771;Bayshore Blvd & Alemany Blvd;3773773;-12240700;9O,90O
13772;Bayshore Blvd & Arleta Ave;3771212;-12240317;8O,9O,91O,8AXO,8BXO,9RO,TBUSI
13773;Bayshore Blvd & Augusta St;3773425;-12240558;9O,90O
13775;Bayshore Blvd & Boutwell St;3773488;-12240588;9I,90I
13778;Bayshore Blvd & Cortland Ave;3773986;-12240677;9I,23I,90I,9RI
13779;Bayshore Blvd & Cortland Ave;3773946;-12240712;9O,23O,90O,9RO
13781;Bayshore Blvd & Hester Ave;3771355;-12240007;91I,TBUSO
13783;Bayshore Blvd & Leland Ave;3771099;-12240404;9O,9RO
13788;Bayshore Blvd & Silver Ave;3773321;-12240472;9I,90I
13789;Bayshore Blvd & Silver Ave;3773296;-12240479;9O,90O
13792;Bayshore Blvd & Tunnel Ave;3771290;-12240102;91O
13793;Bayshore Blvd & Visitacion Ave;3771062;-12240389;8I,9I,91I,8BXI,9RI,TBUSO
13794;Buchanan St & Bay St;3780343;-12243334;43I
13797;90 Buckingham Way;3772599;-12247687;57O
13798;91 Buckingham Way;3772597;-12247714;57I
13799;170 Buckingham Way;3772594;-12247889;57O
13800;190 Buckingham Way;3772587;-12247879;57I
13801;280 Buckingham Way;3772691;-12248004;57I
13802;281 Buckingham Way;3772748;-12248004;57O
13803;Buckingham Way & Winston/Stonestown;3772803;-12247913;57I
13812;Bush St & Hyde St;3778915;-12241658;27O
13814;Bush St & Leavenworth St;3778931;-12241504;27O
13815;Bush St & Montgomery St;3779092;-12240212;1XI
13818;Buena Vista Ave E & Buena Vista Ter;3776773;-12244021;37I
13819;Buena Vista Ter & Buena Vista Ave E;3776883;-12243833;37I
13820;Buena Vista Ter & Roosevelt Way;3776674;-12243808;37I
13822;California St & 4th Ave;3778535;-12246229;1O,1XO
13823;California St & 4th Ave;3778528;-12246218;1I,1XI
13824;California St & 6th Ave;3778507;-12246464;1O,1XO,28RO
13825;California St & 6th Ave;3778490;-12246471;1I,1XI
13826;California St & 7th Ave;3778482;-12246543;28RO
13827;California St & 8th Ave;3778463;-12246682;1I,1XI
13828;California St & 10th Ave;3778466;-12246916;1O,1XO
13830;California St & 10th Ave;3778455;-12246896;1I,1XI
13831;California St & 12th Ave;3778459;-12247085;1O,1XO
13832;California St & 12th Ave;3778445;-12247110;1I,1XI,28RI
13833;California St & 16th Ave;3778439;-12247523;1O,1XO
13834;California St & 16th Ave;3778425;-12247550;1I,1XI
13835;California St & 19th Ave;3778424;-12247845;1O,1XO
13836;California St & 19th Ave;3778411;-12247871;1I,1XI
13837;California St & 22nd Ave;3778410;-12248166;1O,1XO
13838;California St & 22nd Ave;3778394;-12248189;1I,1XI
13839;California St & 25th Ave;3778395;-12248482;1O,1XO
13840;California St & 25th Ave;3778381;-12248529;1I,1XI
13841;California St & 28th Ave;3778380;-12248807;1O,1XO
13842;California St & 28th Ave;3778366;-12248846;1I,1XI
13843;California St & 30th Ave;3778367;-12249051;1O,1XO
13844;California St & 30th Ave;3778358;-12249009;1I,1XI
13845;California St & Arguello Blvd;3778570;-12245929;1O,1XO
13846;California St & Arguello Blvd;3778566;-12245904;1I,1XI
13847;California St & Baker St;3778774;-12244363;1O
13848;California St & Baker St;3778762;-12244338;1I
13849;California St & Battery St;3779330;-12239981;CAO
13851;California St & Battery St;3779314;-12239987;1XI,30XI
13852;California St & Cherry St;3778604;-12245684;1O,33O,1XO
13853;California St & Cherry St;3778597;-12245633;1I,1XI
13855;California St & Davis St;3779359;-12239746;CAO
13857;California St & Davis St;3779342;-12239775;CAI
13858;California St & Divisadero St;3778809;-12244087;1O
13859;California St & Divisadero St;3778795;-12244072;1I
13860;California St & Drumm St;3779368;-12239637;CAO
13863;California St & Front St;3779344;-12239864;CAO
13864;California St & Front St;3779327;-12239892;CAI
13865;California St & Grant Ave/Chinatown;3779250;-12240596;CAO
13866;California St & Grant Ave/Chinatown;3779238;-12240594;CAI
13867;California St & Hyde St;3779102;-12241756;CAO
13868;California St & Hyde St;3779090;-12241754;CAI
13869;California St & Jones St;3779147;-12241412;CAO
13870;California St & Jones St;3779135;-12241410;CAI
13871;California St & Kearny St;3779272;-12240427;CAO
13872;California St & Kearny St;3779259;-12240425;CAI
13873;California St & Larkin St;3779087;-12241889;CAO
13874;California St & Larkin St;3779070;-12241916;CAI
13875;California St & Laurel St;3778692;-12244996;1O,1XO
13876;California St & Laurel St;3778680;-12244998;1I,1XI
13877;California St & Leavenworth St;3779128;-12241561;CAO
13878;California St & Leavenworth St;3779113;-12241575;CAI
13880;California St & Mason St;3779187;-12241098;CAO
13881;California St & Mason St;3779175;-12241096;CAI
13882;California St & Montgomery St;3779276;-12240291;CAI
13883;California St & Montgomery St;3779293;-12240262;CAO
13884;California St & Pierce St;3778852;-12243748;1O
13885;California St & Pierce St;3778846;-12243681;1I
13886;California St & Park Presidio Blvd;3778451;-12247295;1O,1XO
13887;California St & Park Presidio Blvd;3778436;-12247276;1I,1XI
13888;California St & Polk St;3779066;-12242054;CAO
13889;California St & Polk St;3779049;-12242083;CAI
13890;California St & Powell St;3779207;-12240942;CAO
13891;California St & Powell St;3779195;-12240934;CAI
13892;California St & Presidio Ave;3778726;-12244696;1O,2O,1XO
13893;California St & Presidio Ave;3778721;-12244693;1I,1XI
13894;California St & Sansome St;3779315;-12240098;CAO
13895;California St & Sansome St;3779298;-12240127;CAI
13896;California St & Spruce St;3778646;-12245352;1O,1XO
13897;California St & Spruce St;3778638;-12245327;1I,1XI
13899;California St & Stockton St;3779231;-12240755;CAO
13900;California St & Stockton St;3779218;-12240753;CAI
13901;California St & Taylor St;3779171;-12241232;CAO
13902;California St & Taylor St;3779154;-12241261;CAI
13909;Carl St & Cole St;3776586;-12244980;NO
13911;Carl St & Cole St;3776575;-12245013;NI,NBUSI,NOWLI
13912;Carl St & Hillway Ave;3776500;-12245656;NO,NBUSO,NOWLO
13913;Carl St & Hillway Ave;3776493;-12245651;NI,NBUSI,NOWLI
13914;Carl St & Stanyan St;3776550;-12245259;NO,NBUSO,NOWLO
13915;Carl St & Stanyan St;3776537;-12245293;NI,NBUSI,NOWLI
13920;Cashmere St & Hudson Ave;3773573;-12238354;54I
13921;Cashmere St & La Salle Ave;3773585;-12238695;54I
13922;Cashmere St & Whitney Young Cir;3773660;-12238588;54I
13924;Cabrillo St & 47th Ave;3777342;-12250777;18O,31O
13925;Cabrillo St & 47th Ave;3777329;-12250798;18I,31I
13927;Cabrillo St & La Playa St;3777356;-12250998;5I,31I,5RI
13930;Cesar Chavez St & Florida St;3774823;-12240976;27I
13931;Cesar Chavez St & Folsom St;3774834;-12241398;12O,27O
13932;Cesar Chavez St & Folsom St;3774815;-12241382;27I
13934;Cesar Chavez St & Harrison St;3774820;-12241163;27I
13935;Cesar Chavez St & Mission St;3774823;-12241837;12O
13936;Cesar Chavez St & South Van Ness Ave;3774830;-12241576;12O,27O
13940;Chestnut St & Divisadero St;3780005;-12244275;30O
13941;Chestnut St & Fillmore St;3780085;-12243624;30O
13942;Chestnut St & Fillmore St;3780074;-12243637;30I,30XI
13947;Chestnut St & Laguna St;3780149;-12243148;30O
13948;Chestnut St & Laguna St;3780137;-12243141;30I,30XI
13952;Chestnut St & Pierce St;3780051;-12243935;30O
13953;Chestnut St & Pierce St;3780031;-12243962;30I,30XI
13957;Chestnut St & Van Ness Ave;3780220;-12242489;30I,30XI
13958;Chestnut St & Webster St;3780110;-12243450;30O
13959;Chestnut St & Webster St;3780095;-12243470;30I,30XI
13960;Chicago Way & Cordova Ave;3770887;-12243422;43O
13961;Chicago Way & Cordova Ave;3770897;-12243434;43I
13962;Chicago Way & Naylor St;3770983;-12243244;43I
13963;Chicago Way & Naylor St;3770963;-12243250;43O
13964;Chicago Way & South Hill Blvd;3771057;-12243138;43O
13965;Chenery St & 30th St;3774202;-12242575;36O
13966;Chenery St & 30th St;3774191;-12242582;36I
13967;Chenery St & Castro St;3773460;-12243233;35O,36I
13968;Chenery St & Fairmount St;3773890;-12242579;36O
13969;Chenery St & Mateo St;3773646;-12242894;35O,36I
13970;Chenery St & Mateo St;3773633;-12242900;35I,36O
13971;Chenery St & Miguel St;3773714;-12242775;35I,36O
13972;Chenery St & Miguel St;3773711;-12242792;35O,36I
13973;Chenery St & Natick St;3773458;-12243191;35I,36O
13974;Chenery St & Randall St;3773993;-12242569;36I
13975;Chenery St & Randall St;3773962;-12242550;36O
13976;Chenery St & Roanoke St;3773563;-12243020;35O,36I
13977;Chenery St & Roanoke St;3773548;-12243028;35I,36O
13978;Brotherhood Way & Chumasero Dr;3771294;-12247258;57I
13979;Chumasero Dr & Brotherhood Way;3771310;-12247278;57O
13981;Chumasero Dr & Font Blvd;3771465;-12247338;57O
13984;Church St & 16th St;3776462;-12242872;22O,JO
13985;Church St & 16th St;3776438;-12242861;JI
13987;Church St & 18th St;3776147;-12242842;JO
13994;Church St & 22nd St;3775474;-12242764;JI
13995;Church St & 24th St;3775180;-12242750;JO
13996;Church St & 24th St;3775159;-12242735;JI
13999;Church St & 29th St;3774359;-12242658;JI
14000;Church St & 30th St;3774222;-12242646;JI
14004;Church St & Day St;3774281;-12242665;JO
14005;Church St & Duboce Ave;3776950;-12242917;22O,NOWLI
14006;Church St & Duboce Ave;3776930;-12242909;JI,JO
14015;Clay St & Drumm St;3779532;-12239747;1O
14016;Clay St & Franklin St;3779191;-12242446;1I
14017;Clay St & Front St;3779512;-12239910;1I,12O
14018;Clay St & Grant Ave/Chinatown;3779426;-12240597;1I
14019;Clay St & Hyde St;3779276;-12241790;1I
14020;Clay St & Jones St;3779317;-12241462;1I
14021;Clay St & Kearny St;3779448;-12240441;1I
14022;Clay St & Larkin St;3779253;-12241959;1I
14023;Clay St & Leavenworth St;3779296;-12241630;1I
14024;Clay St & Mason St;3779365;-12241082;1I
14025;Clay St & Montgomery St;3779468;-12240277;1I,30XI
14026;Clay St & Polk St;3779236;-12242101;1I
14027;Clay St & Powell St;3779383;-12240959;1I
14028;Clay St & Sansome St;3779478;-12240132;1I,12O
14029;Clay St & Stockton St/Chinatown;3779408;-12240756;1I
14030;Clay St & Taylor St;3779336;-12241274;1I
14031;Clay St & Van Ness Ave;3779211;-12242291;1I
14032;Clarendon Ave & Clarendon Woods S;3775171;-12245839;36I
14033;Clarendon Ave & Galewood Circle;3775307;-12245586;36I
14035;Clarendon Ave & Olympia Way;3775163;-12245618;36I
14037;Clarendon Ave & Panorama Dr;3775368;-12245551;36I
14069;Clement St & Legion Of Honor Dr;3778164;-12249440;18O,18I
14070;Clayton St & Twin Peaks Blvd;3776086;-12244648;33O
14071;Clipper St & Diamond Heights Blvd;3774689;-12244396;48O
14072;Clipper St & Portola Dr;3774670;-12244500;48I,52O
14073;Clayton St & Carl St;3776629;-12244778;6I
14074;Clayton St & Carl St;3776615;-12244794;6O
14075;Clayton St & Corbett Ave;3775879;-12244594;33I
14076;Clayton St & Corbett Ave;3775867;-12244587;33O
14078;Clayton St & Frederick St;3776694;-12244792;6I
14079;Clayton St & Market St;3775838;-12244448;33I
14080;Clayton St & Market St;3775822;-12244432;33O
14081;Clayton St & Parnassus Ave;3776540;-12244761;6I
14082;Clayton St & Parnassus Ave;3776523;-12244776;6O
14087;Coit Tower;3780266;-12240579;39I
14088;Cole St & 17th St;3776171;-12244921;37O
14089;Cole St & Alma St;3776326;-12244953;37O
14090;Cole St & Alma St;3776313;-12244938;37I
14091;Cole St & Carl St;3776594;-12244991;37I,43I
14092;Cole St & Carl St;3776556;-12244996;37O,43O
14093;Cole St & Carmel St;3776093;-12244905;37O
14094;Cole St & Frederick St;3776683;-12245020;37O,43O,NOWLO
14095;Cole St & Haight St;3776946;-12245061;37I,43I,NOWLI
14096;Cole St & Haight St;3776945;-12245077;37O,43O,NOWLO
14097;Cole St & Parnassus Ave;3776477;-12244971;37I
14098;Cole St & Parnassus Ave;3776462;-12244978;37O
14099;Cole St & Waller St;3776853;-12245043;37I,43I,NOWLI
14100;Columbus Ave & Bay St;3780551;-12241784;30I,91O
14101;Columbus Ave & Broadway;3779812;-12240690;8I,8BXI
14103;Columbus Ave & Chestnut St;3780379;-12241514;30O,91I
14104;Columbus Ave & Chestnut St;3780341;-12241459;PMO
14105;Columbus Ave & Filbert St;3780119;-12241160;30I,91O
14106;Columbus Ave & Francisco St;3780452;-12241617;30O,91I
14107;Columbus Ave & Francisco St;3780421;-12241597;30I,91O
14108;Columbus Ave & Green St;3779939;-12240872;8I,8BXI
14111;Columbus Ave & Kearny St;3779732;-12240574;8I,8BXI
14113;Columbus Ave & Lombard St;3780269;-12241353;PMO
14114;Columbus Ave & Lombard St;3780260;-12241365;30I,91O
14115;Columbus Ave & Mason St;3780209;-12241266;30O,91I
14116;Columbus Ave & North Point St;3780549;-12241759;30O,91I
14118;Columbus Ave & Taylor St;3780329;-12241464;30I,91O
14119;Columbus Ave & Union St;3780050;-12241036;8I,30O,91I,8BXI
14120;Columbus Ave & Union St;3780038;-12241050;8O,30I,91O,8BXO
14122;General Managers Office;3775390;-12239734;19I
14123;Connecticut St & 17th St;3776498;-12239766;55I
14124;Connecticut St & 17th St;3776475;-12239778;55O
14125;Connecticut St & 18th St;3776261;-12239757;55O
14126;Connecticut St & 18th St;3776243;-12239741;55I
14127;Connecticut St & 19th St;3776115;-12239733;55I
14128;Connecticut St & 25th St;3775229;-12239648;19I
14129;Connecticut St & 26th St;3775133;-12239638;19I
14130;Connecticut St & 26th St;3775103;-12239649;19O
14131;Connecticut St & Cesar Chavez St;3775000;-12239622;19I
14132;Connecticut St & Cesar Chavez St;3774987;-12239638;19O
14137;Cordova Ave & Prague St;3771018;-12243487;43I
14138;Cordova Ave & Winding Way;3770964;-12243483;43O
14139;Cordova Ave & Winding Way;3770950;-12243459;43I
14142;Cortland Ave & Andover St;3773909;-12241639;24I
14143;Cortland Ave & Andover St;3773904;-12241658;24O
14145;Cortland Ave & Bocana St;3773930;-12241846;24I
14146;Cortland Ave & Bocana St;3773931;-12241872;24O
14147;Cortland Ave & Bradford St;3773979;-12240975;24I
14148;Cortland Ave & Bayshore Blvd;3773957;-12240703;24O,24I
14149;Cortland Ave & Elsie St;3773992;-12241997;24I
14150;Cortland Ave & Elsie St;3773970;-12241969;24O
14151;Cortland Ave & Ellsworth St;3773892;-12241455;24I
14152;Cortland Ave & Ellsworth St;3773883;-12241462;24O
14153;Cortland Ave & Folsom St;3773900;-12241366;24I
14154;Cortland Ave & Folsom St;3773892;-12241343;24O
14155;Cortland Ave & Hilton St;3773969;-12240781;24I
14156;Cortland Ave & Mission St;3774101;-12242267;24I
14157;Cortland Ave & Mission St;3774085;-12242251;24O
14158;Cortland Ave & Prentiss St;3773978;-12241199;24I,67O
14159;Cortland Ave & Prentiss St;3773957;-12241211;24O,67I
14160;Cortland Ave & Prospect Ave;3774029;-12242090;24I
14161;Cortland Ave & Prospect Ave;3774020;-12242093;24O
14162;210 Corbett Ave;3776180;-12244284;37O
14163;211 Corbett Ave;3776165;-12244294;37I
14164;328 Corbett Ave;3775993;-12244533;37O
14165;341 Corbett Ave;3775991;-12244508;37I
14166;539 Corbett Ave;3775750;-12244415;37I
14167;795 Corbett Ave;3775412;-12244301;37O
14168;800 Corbett Ave;3775399;-12244300;37I
14169;925 Corbett Ave;3775208;-12244341;37I
14170;956 Corbett Ave;3775168;-12244371;37O
14171;Corbett Ave & Clayton St;3775894;-12244614;37O
14172;Corbett Ave & Clayton St;3775866;-12244590;37I
14173;Corbett Ave & Cuesta Ct;3775085;-12244396;37I
14174;Corbett Ave & Danvers St;3776120;-12244404;37I
14175;Corbett Ave & Danvers St;3776133;-12244408;37O
14176;Corbett Ave & Douglass St;3776208;-12243962;37I
14177;Corbett Ave & Graystone Ter;3775641;-12244328;37I
14178;Corbett Ave & Graystone Ter;3775645;-12244342;37O
14179;Corbett Ave & Hattie St;3776171;-12244112;37O
14180;Corbett Ave & Hattie St;3776161;-12244112;37I
14181;Corbett Ave & Hopkins Ave;3775287;-12244382;37O
14182;Corbett Ave & Iron Aly;3775783;-12244474;37O
14183;Corbett Ave & Mars St;3776047;-12244439;37I
14184;Corbett Ave & Mars St;3776048;-12244448;37O
14185;Corbett Ave & Ord St;3776190;-12244022;37O
14186;Corbett Ave & Romain St;3775548;-12244280;37I
14187;Corbett Ave & Romain St;3775535;-12244283;37O
14188;Crescent Ave & Agnon Ave;3773507;-12242182;23I
14189;Crescent Ave & Andover St;3773497;-12241672;23O
14190;Crescent Ave & Andover St;3773483;-12241694;23I
14191;Crescent Ave & Arnold Ave;3773497;-12241973;23I
14192;Crescent Ave & College Ave;3773525;-12242406;23I
14195;Crescent Ave & Folsom St;3773480;-12241359;23O
14196;Crescent Ave & Folsom St;3773467;-12241380;23I
14197;Crescent Ave & Leese St;3773524;-12242257;23O
14198;Crescent Ave & Mission St;3773542;-12242446;23O
14199;Crescent Ave & Murray St;3773514;-12242013;23O
14200;Crescent Ave & Porter St;3773490;-12241821;23I
14201;Crescent Ave & Putnam St;3773482;-12241170;23O
14202;Crescent Ave & Putnam St;3773491;-12241128;23I,67O
14203;Crescent Ave & Roscoe St;3773506;-12241863;23O
14204;Carmel St & Belvedere St;3776092;-12244763;37O
14205;Carmel St & Twin Peaks Blvd;3776094;-12244663;37O
14207;Crespi Dr & Varela Ave;3772010;-12247594;29O
14209;40 Crestline Dr;3775039;-12244658;37O
14210;74 Crestline Dr;3775176;-12244620;37O
14211;Fulton St & 33rd Ave;3777223;-12249318;5O,5RO
14212;Fulton St & 33rd Ave;3777210;-12249288;5I,5RI
14213;Fulton St & 36th Ave;3777208;-12249634;5O,5RO
14215;Fulton St & 37th Ave;3777192;-12249679;5I,5RI
14218;Fulton St & 40th Ave;3777179;-12249991;5I,5RI
14221;Fulton St & 46th Ave;3777159;-12250704;5O,5RO
14222;Fulton St & 46th Ave;3777148;-12250631;5I,5RI
14223;Fulton St & Arguello Blvd;3777435;-12245842;5O,5RO
14224;Fulton St & Arguello Blvd;3777428;-12245800;5I,33O,5RI
14225;Fulton St & Clayton St;3777541;-12244977;5O
14226;Fulton St & Clayton St;3777537;-12244929;5I
14227;Fulton St & Great Hwy;3777142;-12251079;18O
14228;Fulton St & La Playa St;3777134;-12250939;5I,5RI
14229;Fulton St & Masonic Ave;3777584;-12244640;5O,5RO
14230;Fulton St & Masonic Ave;3777577;-12244629;5I,5RI
14231;Fulton St & Park Presidio Blvd;3777319;-12247218;5O,5RO
14232;Fulton St & Park Presidio Blvd;3777307;-12247170;5I,5RI
14233;Fulton St & Parker Ave;3777501;-12245287;5O,5RO
14234;Fulton St & Shrader St;3777499;-12245238;5I,5RI
14235;Fulton St & Stanyan St;3777476;-12245452;5I
14236;Fulton St & Stanyan StW;3777477;-12245474;5O,33I
14238;Fowler Ave & Portola Dr;3774436;-12245323;36O
14245;Garfield St & Beverly St;3771972;-12247153;29I
14246;Garfield St & Bright St;3771999;-12246346;29I
14247;Garfield St & Bright St;3771979;-12246364;29O
14248;Garfield St & Byxbee St;3771974;-12246974;29I
14253;Garfield St & Vernon St;3771975;-12246794;29I
14254;Garfield St & Victoria St;3771961;-12246545;29O
14255;Geary Blvd & 3rd Ave;3778118;-12246130;38O
14256;Geary Blvd & 3rd Ave;3778104;-12246116;38I
14257;Geary Blvd & 6th Ave;3778109;-12246449;38O,38RO
14258;Geary Blvd & 6th Ave;3778100;-12246412;38I,38RI
14259;Geary Blvd & 9th Ave;3778098;-12246764;38O
14260;Geary Blvd & 9th Ave;3778078;-12246732;38I
14263;Geary Blvd & 17th Ave;3778060;-12247604;38O
14264;Geary Blvd & 17th Ave;3778046;-12247598;38I
14265;Geary Blvd & 20th Ave;3778036;-12247960;38O,38RO
14266;Geary Blvd & 20th Ave;3778032;-12247923;38I,38RI
14267;Geary Blvd & 22nd Ave;3778025;-12248175;38O
14268;Geary Blvd & 23rd Ave;3778017;-12248243;38I
14269;Geary Blvd & 25th Ave;3778022;-12248461;38O,38RO
14270;Geary Blvd & 25th Ave;3778008;-12248456;38I,38RI
14271;Geary Blvd & 28th Ave;3778001;-12248781;38O
14272;Geary Blvd & 28th Ave;3777986;-12248805;38I
14273;Geary Blvd & 30th Ave;3777996;-12248997;38O
14274;Geary Blvd & 30th Ave;3777973;-12249019;38I
14275;Geary Blvd & 32nd Ave;3777963;-12249171;38I
14277;Geary Blvd & 33rd Ave;3777974;-12249311;1I
14278;Geary Blvd & 33rd Ave;3777980;-12249344;38O,38RO
14279;Geary Blvd & 33rd Ave;3777957;-12249340;38I,38RI
14280;Geary Blvd & 36th Ave;3777967;-12249640;38O,38RO
14281;Geary Blvd & 36th Ave;3777944;-12249662;38I,38RI
14282;Geary Blvd & 39th Ave;3777947;-12250068;38O,38RO
14283;Geary Blvd & 39th Ave;3777929;-12249983;38I,38RI
14285;Geary Blvd & 42nd Ave;3777915;-12250278;38I,38RI
14286;Geary Blvd & 45th Ave;3777904;-12250626;38I,38RI
14288;Geary Blvd & Arguello Blvd;3778115;-12245869;38I,38RI
14289;Geary Blvd & Baker St;3778297;-12244296;38O
14290;Geary Blvd & Collins St;3778224;-12244999;38O
14291;Geary Blvd & Collins St;3778203;-12244991;38I
14292;Geary Blvd & Commonwealth St;3778153;-12245568;38O
14293;Geary Blvd & Divisadero St;3778343;-12243937;38O,38RO
14294;Geary Blvd & Divisadero St;3778318;-12243957;38I,38RI
14295;Geary Blvd & Fillmore St;3778439;-12243305;38O,38RO
14298;Geary Blvd & Gough St;3778543;-12242508;38O
14300;Geary St & Jones St;3778677;-12241333;38O
14301;Geary St & Kearny St;3778800;-12240366;38O,38RO
14302;Geary St & Larkin St;3778614;-12241825;19I,38O
14303;Geary St & Leavenworth St;3778656;-12241497;38O,38RO
14304;Geary Blvd & Laguna St/Japantown;3778503;-12242781;38O,38RO
14305;Geary Blvd & Laguna St/Japantown;3778485;-12242816;38I,38RI
14307;Castro St & 14th St;3776761;-12243558;24I
14308;Castro St & 14th St;3776742;-12243571;24O
14309;Castro St & 15th St;3776583;-12243557;24O
14310;Castro St & 15th St;3776561;-12243538;24I
14311;Castro St & 16th St;3776416;-12243525;24I
14312;Castro St & 16th St;3776427;-12243544;24O
14313;Castro St & 17th St;3776237;-12243508;24I
14314;Castro St & 18th St;3776084;-12243493;24I
14315;Castro St & 18th St;3776086;-12243505;24O,35O
14316;Castro St & 19th St;3775939;-12243491;24O,35O
14317;Castro St & 19th St;3775916;-12243479;24I
14318;Castro St & 20th St;3775778;-12243477;24O,35O
14319;Castro St & 20th St;3775763;-12243464;24I
14320;Castro St & 21st St;3775596;-12243446;24I
14321;Castro St & 21st St;3775610;-12243462;24O
14322;Castro St & 22nd St;3775464;-12243448;24O
14323;Castro St & 22nd St;3775441;-12243431;24I
14324;Castro St & 23rd St;3775278;-12243416;24I
14325;Castro St & 23rd St;3775290;-12243432;24O
14326;Castro St & 24th St;3775120;-12243401;24I
14327;Castro St & 24th St;3775132;-12243411;24O,48O
14328;Castro St & 25th St;3774981;-12243404;24O,48O
14329;Castro St & 25th St;3774960;-12243383;24I
14330;Castro St & Duboce Ave;3776918;-12243596;24O
14331;Castro St & Duboce Ave;3776895;-12243571;24I
14332;Castro St & Elizabeth St;3775189;-12243405;24I
14333;Castro St & Elizabeth St;3775208;-12243425;24O
14334;Castro St & Market St;3776240;-12243527;24O,35O
14335;City View Way & Knollview Way;3774890;-12245138;36I
14336;Curtis St & Prague St;3771004;-12243747;43O
14337;Cargo Way & 3rd St;3774606;-12238695;91I
14338;Cargo Way & 3rd St;3774577;-12238665;91O
14341;Daly City BART Stop B3;3770596;-12246902;28I,57I,58I,714I,28RI
14347;Davis St & Pine St;3779261;-12239753;30XI
14350;De Haro St & 16th St;3776606;-12240163;19I
14351;De Haro St & 17th St;3776476;-12240152;19I
14352;De Haro St & 18th St;3776221;-12240124;19I
14353;De Haro St & 19th St;3776093;-12240112;19I
14354;De Haro St & 20th St;3775967;-12240103;19I
14355;De Haro St & 22nd St;3775744;-12240082;19I
14356;De Haro St & 23rd St;3775488;-12240057;19I
14357;De Haro St & Mariposa St;3776350;-12240137;19I
14358;De Haro St & Southern Heights Ave;3775802;-12240087;19I
14359;5157 Diamond Heights Blvd;3774693;-12244020;52I
14360;Diamond Heights Blvd & Addison St;3774020;-12243576;35I,52I
14361;Diamond Heights Blvd & Berkeley;3773867;-12243668;52I
14362;Diamond Heights Blvd & Berkeley Way;3773860;-12243690;52O
14363;Diamond Heights Blvd & Diamond St;3774185;-12243566;52I
14364;Diamond Heights Blvd & Diamond St;3774170;-12243577;52O
14366;Diamond Heights Blvd & Duncan St;3774524;-12243985;52I
14367;Diamond Heights Blvd & Gold Mine Dr;3774363;-12243751;52I
14368;Diamond Heights Blvd & Gold Mine Dr;3774029;-12243588;52O
14369;Diamond Heights Blvd & Gold Mine Dr;3774359;-12243786;52O
14371;Diamond St & 24th St;3775108;-12243622;35I,48I
14372;Diamond St & 25th St;3774965;-12243621;35O
14373;Diamond St & 25th St;3774949;-12243606;35I,48I
14374;Diamond St & 26th St;3774789;-12243591;35I
14375;Diamond St & 26th St;3774785;-12243607;35O
14376;Diamond St & 27th St;3774629;-12243576;35I
14377;Diamond St & 27th St;3774626;-12243592;35O
14378;Diamond St & 28th St;3774469;-12243560;35I
14379;Diamond St & 28th St;3774465;-12243576;35O
14380;Diamond St & 29th St;3774325;-12243566;35O
14381;Diamond St & 29th St;3774308;-12243549;35I
14382;Diamond St & Arbor St;3773868;-12243447;52I
14383;Diamond St & Arbor St;3773826;-12243467;52O
14384;Diamond St & Cesar Chavez St;3774710;-12243584;35I
14385;Diamond St & Cesar Chavez St;3774707;-12243599;35O
14386;Diamond St & Bosworth St;3773351;-12243415;23I,36O,714I
14387;Diamond St & Bosworth St;3773345;-12243422;23O,36I,714O
14388;Diamond St & Chenery St;3773446;-12243384;35I,36O,52I
14389;Diamond St & Chenery St;3773447;-12243395;35O,36I,52O
14390;Diamond St & Clipper St;3774885;-12243616;35O
14391;Diamond St & Clipper St;3774868;-12243599;35I
14392;Diamond St & Conrad St;3773830;-12243630;52I
14393;Diamond St & Conrad St;3773841;-12243593;52O
14394;Diamond St & Diamond Heights Blvd;3774160;-12243535;35I
14395;Diamond St & Diamond Heights Blvd;3773822;-12243726;52I
14397;Diamond St & Diamond Heights Blvd;3774192;-12243548;35O
14398;Diamond St & Duncan St;3774564;-12243586;35O
14399;Diamond St & Duncan St;3774547;-12243569;35I
14400;Diamond St & Moffitt St;3773880;-12243463;52O
14401;Diamond St & Moffitt St;3773889;-12243460;52I
14402;Diamond St & Surrey St;3773623;-12243444;52O
14403;Diamond St & Surrey St;3773608;-12243433;52I
14404;Diamond St & Sussex St;3773726;-12243465;52I
14405;Diamond St & Sussex St;3773731;-12243475;52O
14407;Divisadero St & Beach St;3780377;-12244370;30I,30O,30XI
14408;Divisadero St & Bush St;3778628;-12244000;24I
14409;Divisadero St & California St;3778818;-12244038;24I
14410;Divisadero St & California St;3778799;-12244050;24O
14411;Divisadero St & Chestnut St;3780009;-12244296;30I,30XI
14412;Divisadero St & Clay St;3778998;-12244074;24I
14413;Divisadero St & Clay St;3778997;-12244089;24O
14414;Divisadero St & Eddy St;3778059;-12243894;24I
14415;Divisadero St & Eddy St;3778059;-12243894;24O,31O
14418;Divisadero St & Francisco St;3780097;-12244314;30I,30O,30XI
14421;Divisadero St & Geary Blvd;3778338;-12243941;24I
14422;Divisadero St & Geary Blvd;3778316;-12243953;24O
14423;Divisadero St & Haight St;3777133;-12243698;24I
14424;Divisadero St & Haight St;3777105;-12243710;24O
14425;Divisadero St & Hayes St;3777506;-12243774;24I
14426;Divisadero St & Hayes St;3777489;-12243786;24O
14427;Divisadero St & Jackson St;3779154;-12244108;24I
14428;Divisadero St & Mcallister St;3777786;-12243830;24I
14429;Divisadero St & Mcallister St;3777768;-12243842;24O
14430;Divisadero St & North Point St;3780284;-12244351;30I,30O,30XI
14431;Divisadero St & Oak St;3777318;-12243735;24I
14432;Divisadero St & Oak St;3777305;-12243749;24O
14433;Divisadero St & Pine St;3778700;-12244032;24O
14434;Divisadero St & Sutter St;3778534;-12243981;24I
14435;Divisadero St & Sutter St;3778515;-12243994;24O
14436;Division St & Bryant St;3776934;-12241074;9O,90O
14437;Division St & Rhode Island St;3776976;-12240315;19O
14438;Division St & Townsend St;3776989;-12240330;19I
14439;Delta St & Tioga Ave;3771729;-12240773;56I
14440;Donahue St & Innes Ave;3772900;-12236991;19O
14443;Douglass St & 24th St;3775112;-12243854;35O
14444;Douglass St & Alvarado St;3775352;-12243875;35O
14445;Drumm St & California St;3779398;-12239635;12I
14447;Duboce Ave & Church St;3776947;-12242941;NO,NBUSO
14448;Duboce Ave & Church St;3776941;-12242940;NI
14451;Duboce Ave & Noe St;3776911;-12243370;NBUSI
14453;Duncan St & Amber Dr;3774520;-12244141;52O
14454;Duncan St & Cameo Way;3774519;-12244304;52O
14455;Duncan St & Diamond Heights Blvd;3774526;-12244029;52O
14456;Earl St & Kirkwood Ave;3772878;-12237313;54I
14472;Eddy St & Buchanan St;3778192;-12242895;31O
14473;Eddy St & Buchanan St;3778177;-12242914;31I
14474;Eddy St & Divisadero St;3778055;-12243876;31I
14475;Eddy St & Fillmore St;3778150;-12243224;31O
14476;Eddy St & Fillmore St;3778135;-12243243;31I
14477;Eddy St & Gough St;3778252;-12242427;31O
14478;Eddy St & Gough St;3778240;-12242420;31I
14479;Eddy St & Hyde St;3778348;-12241572;31I
14480;Eddy St & Jones St;3778388;-12241243;31I
14481;Eddy St & Larkin St;3778335;-12241769;31O
14482;Eddy St & Larkin St;3778327;-12241736;19O,31I
14483;Eddy St & Leavenworth St;3778368;-12241396;31I
14484;Eddy St & Laguna St;3778213;-12242730;31O
14485;Eddy St & Laguna St;3778202;-12242723;31I
14487;Eddy St & Pierce St;3778108;-12243552;31O
14488;Eddy St & Pierce St;3778093;-12243571;31I
14489;Eddy St & Polk St;3778318;-12241904;31O
14490;Eddy St & Polk St;3778306;-12241902;19O,31I
14491;Eddy St & Scott St;3778088;-12243716;31O
14492;Eddy St & Scott St;3778072;-12243736;31I
14493;Eddy St & Taylor St;3778417;-12241014;31I
14494;Eddy St & Van Ness Ave;3778299;-12242061;31O
14495;Eddy St & Van Ness Ave;3778286;-12242059;31I
14501;The Embarcadero & Bay St;3780694;-12240628;FI,FBUSI,LOWLI
14502;The Embarcadero & Bay St;3780663;-12240603;FO,FBUSO,LOWLO
14503;The Embarcadero & Broadway;3779955;-12239787;FI,FBUSI,LOWLI
14504;The Embarcadero & Broadway;3779890;-12239743;FO,FBUSO,LOWLO
14506;The Embarcadero & Brannan St;3778436;-12238814;NI
14508;The Embarcadero & Folsom St;3779073;-12238977;NBUSO,NOWLO
14509;The Embarcadero & Folsom St;3779048;-12238969;NI
14510;The Embarcadero & Folsom St;3779075;-12238984;KO,LO,MO,NO
14511;The Embarcadero & Folsom St;3779056;-12238990;NBUSI,NOWLI
14513;The Embarcadero & Ferry Building;3779489;-12239355;FI,FBUSI,LOWLI
14515;The Embarcadero & Greenwich St;3780326;-12240111;FI,FBUSI,LOWLI
14516;The Embarcadero & Greenwich St;3780296;-12240103;FO,FBUSO,LOWLO
14517;The Embarcadero & Green St;3780126;-12239937;FI,FBUSI,LOWLI
14518;The Embarcadero & Green St;3780060;-12239892;FO,FBUSO,LOWLO
14520;The Embarcadero & Howard St;3779216;-12239107;NOWLI
14529;The Embarcadero & Sansome St;3780502;-12240331;FO,FBUSO,LOWLO
14530;The Embarcadero & Stockton St;3780835;-12241029;39O,FI,FBUSI,LOWLI
14531;The Embarcadero & Townsend St;3778360;-12238832;NBUSI,NOWLI
14532;The Embarcadero & Washington St;3779709;-12239567;FI,FBUSI,LOWLI
14534;The Embarcadero & Washington St;3779636;-12239518;FO,FBUSO,LOWLO
14535;Eureka St & 18th St;3776063;-12243819;35I
14536;Eureka St & 19th St;3775903;-12243804;35I
14537;Eureka St & 20th St;3775741;-12243788;35I
14538;Eureka St & 21st St;3775597;-12243790;35O
14539;Eureka St & 21st St;3775581;-12243773;35I
14540;Eureka St & 22nd St;3775437;-12243774;35O
14543;Eureka St & Market St;3776159;-12243828;35I
14544;Eucalyptus Dr & 19th Ave;3773116;-12247474;57O
14545;Eucalyptus Dr & 19th Ave;3773104;-12247454;57I
14546;Eucalyptus Dr & Junipero Serra Blvd;3773099;-12247244;57I
14547;Evans Ave & 3rd St;3774263;-12238786;19O,44I,91I
14548;Evans Ave & Marin St;3774826;-12239654;19I
14549;Evans Ave & Cesar Chavez St;3774829;-12239671;19O
14550;Evans Ave & Keith St;3773877;-12238080;19I,44O
14551;Evans Ave & Keith St;3773876;-12238108;19O,44I
14552;Evans Ave & Middle Point Rd;3773767;-12237925;19O,44I
14553;Evans Ave & Mendell St;3774070;-12238451;19O,44I
14555;Evans Ave & Newhall St;3774195;-12238641;19I,91O
14558;Evans Ave & USPO;3774000;-12238297;19I,44O
14559;Evans Ave & Phelps St;3774299;-12238831;19I
14560;Evans Ave & Phelps St;3774298;-12238860;19O
14561;Evans Ave & Quint St;3774424;-12239053;19I
14562;Evans Ave & Selby St;3774603;-12239396;19O
14564;Evans Ave Opposite US Post Office;3773972;-12238281;19O,44I
14565;909 Ellsworth St;3773284;-12241679;67O
14566;945 Ellsworth St;3773281;-12241776;67O
14567;989 Ellsworth St;3773262;-12241893;67O
14568;Ellsworth St & Crescent Ave;3773471;-12241491;67I
14571;Excelsior Ave & Madrid St;3772475;-12243059;52O
14572;Excelsior Ave & Mission St;3772616;-12243358;52O
14573;Excelsior Ave & Naples St;3772399;-12242899;52O
14574;Excelsior Ave & Paris St;3772552;-12243219;52O
14575;50 Thomas Mellon Dr;3770983;-12239289;56O,56I
14576;Executive Park Blvd & Blanken Ave;3771088;-12239476;56O,56I
14579;Farnum St & Moffitt St;3773833;-12243407;35O
14581;Felton St & Amherst St;3772702;-12241634;54O
14582;Felton St & Amherst St;3772688;-12241653;54I
14583;Felton St & Cambridge St;3772640;-12241874;54O
14584;Felton St & Cambridge St;3772637;-12241851;54I
14587;Felton St & Harvard St;3772597;-12242028;54O
14588;Felton St & Harvard St;3772586;-12242046;54I
14589;Felton St & Madison St;3772560;-12242204;54O
14590;Felton St & Madison St;3772543;-12242211;54I
14593;Felton St & Peru Ave;3772520;-12242324;54O
14596;Felton St & University St;3772740;-12241457;54I
14603;Fillmore St & Bay St;3780258;-12243668;22O
14604;Fillmore St & Broadway;3779416;-12243484;22I
14605;Fillmore St & Broadway;3779380;-12243488;22O
14606;Fillmore St & Beach St;3780442;-12243713;22O
14608;Fillmore St & Chestnut St;3780109;-12243623;22I
14609;Fillmore St & Chestnut St;3780089;-12243647;22O
14610;Fillmore St & Cervantes Blvd;3780282;-12243681;22O
14611;Fillmore St & Eddy St;3778173;-12243233;22I
14612;Fillmore St & Eddy St;3778152;-12243240;22O
14613;Fillmore St & Golden Gate Ave;3777986;-12243196;22I
14614;Fillmore St & Geary Blvd/Japantown;3778440;-12243281;22I
14615;Fillmore St & Geary Blvd/Japantown;3778436;-12243306;22O
14616;Fillmore St & Grove St;3777700;-12243137;22I
14617;Fillmore St & Grove St;3777686;-12243147;22O
14618;Fillmore St & Haight St;3777220;-12243054;22O
14620;Fillmore St & Haight St;3777203;-12243035;22I
14621;Fillmore St & Hayes St;3777611;-12243120;22I
14622;Fillmore St & Hayes St;3777560;-12243121;22O
14623;Fillmore St & Jackson St;3779276;-12243456;22I
14624;Fillmore St & Jackson St;3779239;-12243461;22O
14625;Fillmore St & Jefferson St;3780561;-12243721;22O
14626;Fillmore St & Lombard St;3779971;-12243595;22I
14627;Fillmore St & Lombard St;3779959;-12243605;22O
14628;Fillmore St & Mcallister St;3777854;-12243169;22I
14629;Fillmore St & Mcallister St;3777834;-12243176;22O
14630;Fillmore St & North Point St;3780355;-12243679;22O
14631;Fillmore St & Oak St;3777427;-12243082;22I
14632;Fillmore St & Oak St;3777376;-12243087;22O
14633;Fillmore St & O'Farrell St;3778319;-12243263;22I
14634;Fillmore St & O'Farrell St;3778302;-12243270;22O
14635;Fillmore St & Pine St;3778805;-12243356;22I
14636;Fillmore St & Pine St;3778772;-12243366;22O
14637;Fillmore St & Sacramento St;3778992;-12243410;22O
14638;Fillmore St & Sacramento St;3778974;-12243395;22I
14640;Fillmore St & Sutter St;3778605;-12243324;22I
14641;Fillmore St & Sutter St;3778581;-12243327;22O
14642;Fillmore St & Turk St;3778020;-12243214;22O
14643;Fillmore St & Union St;3779739;-12243549;22I
14645;Fitzgerald Ave & Hawes St;3771992;-12238959;29I
14646;Fitzgerald Ave & Ingalls St;3772097;-12239145;29I
14647;Fitzgerald Ave & Jennings St;3772203;-12239332;29I
14648;Fitzgerald Ave & Keith St;3772290;-12239484;29I
14649;Foerster St & Flood Ave;3772980;-12244876;43I
14650;Foerster St & Judson Ave;3772849;-12244875;43I
14651;Foerster St & Mangels Ave;3773315;-12244895;36O
14652;Foerster St & Mangels Ave;3773299;-12244879;36I
14654;Foerster St & Teresita Blvd;3773419;-12244880;36I
14655;Folsom St & 1st St;3778732;-12239433;12I
14657;Folsom St & 3rd St;3778387;-12239868;12I
14658;Folsom St & 4th St / Moscone Center;3778204;-12240110;12I
14659;Folsom St & 5th St;3778039;-12240310;12I
14660;Folsom St & 6th St;3777863;-12240532;12I
14661;Folsom St & 7th St;3777664;-12240785;12I
14662;Folsom St & 8th St;3777512;-12240977;12I,27I
14663;Folsom St & 9th St;3777389;-12241132;12I,27I
14664;Folsom St & 11th St;3777190;-12241396;12I,27I
14665;Folsom St & 11th St;3777183;-12241413;12O,27O
14666;Folsom St & 14th St;3776846;-12241567;12O,27O
14667;Folsom St & 14th St;3776846;-12241553;12I,27I
14668;Folsom St & 16th St;3776557;-12241524;12I,27I
14669;Folsom St & 16th St;3776523;-12241542;12O
14671;Folsom St & 18th St;3776221;-12241491;12I
14672;Folsom St & 18th St;3776186;-12241509;12O
15510;Mendell St Opposite US Post Office;3774106;-12238468;91O
15511;V.A. Hospital;3778183;-12250411;38I,38O
15513;126 Miraloma Dr;3773774;-12246146;43O
15514;Miraloma Dr & Bengal Aly;3773787;-12246131;43I
15515;Miraloma Dr & Juanita Way;3773938;-12246008;43O
15516;Miraloma Dr & Juanita Way;3773920;-12246003;43I
15517;Miraloma Dr & Marne Ave;3774008;-12245922;43I
15518;Miraloma Dr & Marne Ave;3774021;-12245927;43O
15519;Miraloma Dr & Yerba Buena Ave;3773551;-12246080;43O
15528;Mission St & 1st St;3778992;-12239749;14O,14RO
15529;Mission St & 2nd St;3778775;-12240024;14O,14RO
15530;Mission St & 2nd St;3778787;-12239985;14I,14RI
15531;Mission St & 3rd St;3778651;-12240157;14I,14RI
15532;Mission St & 3rd St;3778597;-12240249;14O,14RO
15533;Mission St & 4th St / Moscone Center;3778464;-12240393;14I,14RI
15534;Mission St & 4th St / Moscone Center;3778436;-12240452;14O,14RO
15535;Mission St & 5th St;3778272;-12240652;14I,714I,14RI
15536;Mission St & 5th St;3778272;-12240664;14O,714O,14RO
15537;Mission St & 6th St;3778119;-12240831;14I
15538;Mission St & 6th St;3778075;-12240910;14O
15539;Mission St & 7th St;3777897;-12241135;14O
15540;Mission St & 8th St;3777723;-12241355;14O,714O,14RO
15541;Mission St & 8th St;3777770;-12241273;14I,714I,14RI
15542;Mission St & 9th St;3777645;-12241431;14I
15543;Mission St & 9th St;3777594;-12241518;14O
15544;Mission St & 11th St;3777491;-12241628;14I,14RI
15545;Mission St & 11th St;3777431;-12241729;14O,90I,14RO
15546;Mission St & 13th St;3777047;-12241978;14I,49I
15547;Mission St & 14th St;3776862;-12241993;14I,49I
15548;Mission St & 14th St;3776780;-12242002;14O,49O
15551;Mission St & 16th St;3776512;-12241967;14I,49I,714I,14RI
15552;Mission St & 16th St;3776480;-12241974;14O,33I,49O,714O,14RO
15553;Mission St & 18th St;3776264;-12241935;14I,33O,49I
15554;Mission St & 18th St;3776176;-12241946;14O,49O
15557;Mission St & 20th St;3775911;-12241902;14I,49I,14RI
15558;Mission St & 20th St;3775817;-12241909;14O,49O,14RO
15561;Mission St & 22nd St;3775582;-12241871;14I,49I
15562;Mission St & 22nd St;3775517;-12241880;14O,49O
15565;Mission St & 24th St;3775236;-12241840;14I,49I,714I,14RI
15566;Mission St & 24th St;3775196;-12241853;14O,49O,714O,14RO
15567;Mission St & 26th St;3774951;-12241810;14I,49I
15568;Mission St & 26th St;3774857;-12241818;14O,49O
15571;Mission St & 30th St;3774241;-12242194;14I,36O,49I,14RI
15572;Mission St & 30th St;3774242;-12242199;14O,49O,14RO
15573;4080 Mission St;3773217;-12242800;14O,49O
15574;Mission St & Acton St;3770881;-12245258;14I,14RI
15575;Mission St & Allison St;3771448;-12244264;14I
15577;Mission St & Appleton Ave;3773887;-12242387;14I,49I
15578;Mission St & Appleton Ave;3773899;-12242404;14O,49O
15579;Mission St & Beale St;3779114;-12239592;14O,14RO
15580;Mission St & Bosworth St;3773334;-12242682;14O,49O
15583;Mission St & Cortland Ave;3774105;-12242276;14I,49I
15584;Mission St & Cortland Ave;3774108;-12242287;14O,49O
15585;Mission St & Evergreen St;3770741;-12245653;14I,14RI
15586;Mission St & Excelsior Ave;3772636;-12243351;14I,49I,52I
15588;Mission St & Flournoy St;3770682;-12245906;14O,14RO
15589;Mission St & Foote Ave;3771285;-12244462;14O
15590;Mission St & Francis St;3772635;-12243365;14O,49O
15592;Mission St & Geneva Ave;3771646;-12244115;14O,14RO
15593;Mission St & Geneva Ave;3771664;-12244078;14I,14RI
15594;Mission St & GoeThe St;3770736;-12245708;14O,14RO
15595;Mission St & Guttenberg St;3771251;-12244475;14I
15596;Mission St & Highland Ave;3773745;-12242396;14I,49I
15597;Mission St & Highland Ave;3773706;-12242420;14O,49O
15598;Mission St & Italy Ave;3771915;-12243909;14O
15599;Mission St & Italy Ave;3771865;-12243926;14I
15600;Mission St & Lawrence Ave;3770950;-12245087;14O
15601;Mission St & Lowell St;3771147;-12244629;14I,14RI
15602;Mission St & Lowell St;3771143;-12244649;14O,14RO
15603;Mission St & Main St;3779196;-12239493;14RO
15604;Mission St & Mt Vernon Ave;3771470;-12244265;14O
15605;Mission St & Murray St;3773404;-12242592;14I,23I,49I
15608;Mission St & Oliver St;3770962;-12245006;14I
15609;Mission St & Onondaga Ave;3772128;-12243748;14O
15610;Mission St & Persia Ave;3772338;-12243568;14I,14RI
15613;Mission St & Richland Ave;3773591;-12242442;14I,49I,14RI
15614;Mission St & Richland Ave;3773562;-12242470;14O,49O,14RO
15615;Mission St & Russia Ave;3772147;-12243712;14I
15616;Mission St & Persia St;3772326;-12243597;14O,14RO
15619;Mission St & Sickles Ave;3770866;-12245332;14O,14RO
15620;Mission St & Silver Ave;3772872;-12243132;14I,49I,14RI
15621;Mission St & Silver Ave;3772872;-12243135;14O,49O,52O,14RO
15623;Mission St & Spear St;3779239;-12239435;14O
15624;Mission St & Trumbull St;3773066;-12242927;14I,49I
15625;Mission St & Trumbull St;3773045;-12242971;14O,49O
15626;Mission St & Valencia St;3774508;-12242030;14O,36I,49O
15627;Mission St & Whittier St;3771048;-12244834;14O
15628;Mission St & Whittier St;3771022;-12244845;14I
15630;Munich St & Cordova Ave;3771094;-12243544;43I
15631;Munich St & Geneva Ave;3771293;-12243295;43I
15632;Munich St & Naples St;3771116;-12243824;43I
15633;Galvez Ave & Hill Ave;3772880;-12236703;19I
15634;33 Moffitt St;3773683;-12243219;35O
15638;Market St & 1st St;3779048;-12239972;5I,7I,38I,38RI,5RI
15639;Market St & 2nd St;3778935;-12240131;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15640;Market St & 3rd St;3778752;-12240352;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15641;Market St & 3rd St;3778767;-12240336;5I,7I,38I,38RI,5RI
15642;Market St Between 4th & 3rd St;3778660;-12240459;5I,7I,5RI
15643;Market St & 4th St;3778570;-12240585;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15644;Market St Between 5th & 4th St;3778484;-12240683;5I,7I,5RI
15645;Market St & 5th St;3778389;-12240814;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15646;Market St & 5th St;3778340;-12240866;5I,7I,5RI
15647;Market St & 6th St;3778210;-12241040;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15648;Market St & 6th St;3778129;-12241133;7I
15649;Market St & 7th St;3777981;-12241319;7I
15650;Market St & 7th St;3778036;-12241261;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15651;Market St & 8th St;3777861;-12241483;7I,9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15652;Market St & 9th St;3777741;-12241634;7I,9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15653;Market St & 15th St;3776569;-12243140;37O
15654;Market St & 16th St;3776391;-12243366;37O,KBUSO,LOWLO
15655;Market St & 5th  St;3778408;-12240799;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15656;Market St & 7th St;3778057;-12241244;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15657;Market St & Battery St;3779111;-12239907;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15658;Market St & Beale St;3779257;-12239702;2I,9I,9RI,KBUSI,LOWLI,NBUSI,NOWLI
15659;Market St & Buchanan St;3776979;-12242615;FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15661;Market St & Church St;3776770;-12242878;FO,FBUSO,KBUSO,LOWLO
15662;Market St & Church St;3776725;-12242921;FI,FBUSI
15663;Market St & Clayton St;3775841;-12244406;33O,KBUSI,LOWLI
15665;Market St & Castro St;3776259;-12243529;37I,KBUSI,LOWLI
15667;Market St & 17th St;3776302;-12243498;37O,KBUSO,LOWLO
15668;Market St & Dolores St;3776888;-12242710;FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15669;Market St & Drumm St;3779347;-12239618;2O,9O,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15671;Market St & Front St;3779192;-12239815;2O
15672;Market St & Gough St;3777327;-12242177;FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15673;Market St & Gough St;3777288;-12242199;FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15674;Market St & Grant Ave;3778639;-12240516;5O,5RO
15675;Market St & Guerrero St;3777057;-12242497;FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15676;Market St & Hyde St;3777910;-12241438;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15678;Market St & Kearny St;3778773;-12240337;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15680;Market St & Larkin St;3777760;-12241624;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO
15681;Market St & Laguna St;3777095;-12242467;FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15682;Market St & Main St;3779298;-12239663;FI,FBUSI
15683;Market St & Mason St;3778285;-12240964;5O,5RO
15684;Market St & Montgomery St;3778849;-12240248;5O,38O,38RO,5RO
15685;Market St & New Montgomery St;3778861;-12240216;9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15686;Market St & Noe St;3776449;-12243281;FO,FBUSO
15687;Market St & Noe St;3776396;-12243332;37I,FI,FBUSI,KBUSI,LOWLI
15688;Market St & Powell St;3778447;-12240754;5O,5RO
15689;Market St & Sansome St;3779001;-12240049;5O,38O,38RO,5RO
15690;Market St & Sanchez St;3776618;-12243071;FO,FBUSO,KBUSO,LOWLO
15691;Market St & Sanchez St;3776569;-12243114;37I,FBUSI,KBUSI,LOWLI
15692;Market St & South Van Ness Ave;3777506;-12241932;7I,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
15693;Market St & Steuart St;3779426;-12239491;14I,14RI,NBUSI,NOWLI
15694;Market St & Stockton St;3778578;-12240586;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15695;Market St & Taylor St;3778232;-12241023;7O,9O,9RO,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15696;Market St & Van Ness Ave;3777520;-12241925;7O,FO,FBUSO,KBUSO,LOWLO,NBUSO,NOWLO
15697;Marview Way & Panorama Dr;3775362;-12245054;36I
15698;Moscow St & Brazil Ave;3772136;-12242762;54O
15699;Moscow St & Excelsior Ave;3772290;-12242647;54O
15700;Moscow St & France Ave;3771669;-12243113;54O
15702;Moscow St & Italy Ave;3771513;-12243230;54O
15703;Moscow St & Persia Ave;3771982;-12242876;54O
15704;Masonic Ave & Frederick St;3776751;-12244485;6O
15705;Masonic Ave & Fulton St;3777558;-12244655;43O
15706;Masonic Ave & Fulton St;3777571;-12244636;43I
15709;Masonic Ave & Geary Blvd;3778216;-12244736;43I
15710;Masonic Ave & Geary Blvd;3778214;-12244757;43O
15711;Masonic Ave & Haight St;3777015;-12244538;6O,37O
15712;Masonic Ave & Haight St;3777031;-12244542;43O
15713;Masonic Ave & Haight St;3777035;-12244530;6I,43I
15714;Masonic Ave & Hayes St;3777406;-12244605;43I
15715;Masonic Ave & Hayes St;3777402;-12244624;43O
15716;Masonic Ave & Oak St;3777196;-12244562;6I,43I
15717;Masonic Ave & Oak St;3777173;-12244573;6O,43O
15718;Masonic Ave & Turk St;3777877;-12244700;43I
15719;Masonic Ave & Turk St;3777876;-12244716;43O
15726;Metro Church Station/Downtown;3776719;-12242917;KI,LI,MI
15727;Metro Civic Center Station/Downtn;3777971;-12241335;JI,KI,LI,MI,NI
15728;Metro Castro Station/Downtown;3776262;-12243523;KI,LI,MI
15730;Metro Forest Hill Station/Downtown;3774835;-12245862;KI,LI,MI
15731;Metro Montgomery Station/Downtown;3778922;-12240135;JI,KI,LI,MI,NI
15732;Noe St & 27th St;3774668;-12243148;24O
15733;Noe St & 27th St;3774654;-12243132;24I
15734;Noe St & 28th St;3774519;-12243134;24O
15735;Noe St & 28th St;3774493;-12243117;24I
15736;Noe St & 29th St;3774331;-12243118;24O
15737;Noe St & 29th St;3774330;-12243104;24I
15738;Noe St & 30th St;3774201;-12243101;24O
15739;Noriega St & 16th Ave;3775526;-12247312;66O
15741;Noriega St & 24th Ave;3775404;-12248277;7O
15742;Noriega St & 25th Ave;3775388;-12248301;7I
15744;Noriega St & 27th Ave;3775378;-12248517;7I
15745;Noriega St & 28th Ave;3775390;-12248599;7O
15746;Noriega St & 29th Ave;3775369;-12248731;7I
15747;Noriega St & 30th Ave;3775375;-12248920;7O
15748;Noriega St & 31st Ave;3775359;-12248945;7I
15751;Noriega St & 34th Ave;3775362;-12249243;7O
15752;Noriega St & 34th Ave;3775346;-12249265;7I
15753;Noriega St & 38th Ave;3775343;-12249672;7O
15754;Noriega St & 39th Ave;3775321;-12249801;7I
15755;Noriega St & 40th Ave;3775333;-12249885;7O
15756;Noriega St & 41st Ave;3775312;-12250017;7I
15757;Noriega St & 42nd Ave;3775324;-12250100;7O
15758;Noriega St & 43rd Ave;3775303;-12250231;7I
15759;Noriega St & 44th Ave;3775316;-12250309;7O
15761;Noriega St & 46th Ave;3775303;-12250571;7O
15762;Noriega St & 46th Ave;3775289;-12250557;7I
15763;Noriega St & 48th Ave;3775293;-12250785;7O
15764;Noriega St & Sunset Blvd;3775349;-12249506;7O
15765;Noriega St & Sunset Blvd;3775339;-12249527;7I
15766;Northridge Rd & Dormitory Rd;3773025;-12237448;15I,15O,54I
15767;Northridge Rd & Harbor Rd;3773098;-12237701;15I,15O,54I
15768;Northridge Rd & Ingalls St;3773163;-12237896;15I,15O,54I
15769;Nevada St & Cortland Ave;3774007;-12241131;67I
15770;Nevada St & Cortland Ave;3773992;-12241141;67O
15774;Oakdale Ave & Barneveld Ave;3774189;-12240334;23I
15775;Oakdale Ave & Baldwin Ct;3772938;-12238137;23I
15776;Oakdale Ave & Griffith St;3772822;-12237932;23I
15777;Oakdale Ave & Ingalls St;3773015;-12238268;23I
15779;Ocean Ave & Aptos Ave;3772828;-12246756;91O,KI,KBUSI
15780;Ocean Ave & Aptos Ave;3772838;-12246787;91I,KO,KBUSO
15781;Ocean Ave/Balboa Park Bart Station;3772294;-12244749;29O,49I
15782;Ocean Ave & Cayuga Ave;3772367;-12243867;29I,49O
15783;Ocean Ave & Cayuga Ave;3772357;-12243853;29O,49I
15784;Ocean Ave/CCSF Pedestrian Bridge;3772304;-12245145;KI
15785;Ocean Ave/CCSF Pedestrian Bridge;3772295;-12245087;KO
15787;Ocean Ave & Dorado Ter;3772496;-12246106;91O,KI,KBUSI
15788;Ocean Ave & Fairfield Way;3772601;-12246407;91O,KI,KBUSI
15790;Ocean Ave & Howth St / City College;3772302;-12244978;29I,49O
15791;Ocean Ave & Howth St / City College;3772286;-12244929;29O,49I
15792;Ocean Ave & Junipero Serra Blvd;3773095;-12247169;91I,KBUSO
15793;Ocean Ave & Jules Ave;3772496;-12246139;91I,KO,KBUSO
15794;Ocean Ave & Lee St;3772346;-12245400;29I,91O,KI,KBUSI
15795;Ocean Ave & Lee St;3772340;-12245442;91I,KO,KBUSO
15796;Ocean Ave & Mission St;3772389;-12243614;49O
15797;Ocean Ave & Miramar Ave;3772439;-12245808;91O,KI,KBUSI
15798;Ocean Ave & Miramar Ave;3772426;-12245831;91I,KO,KBUSO
15800;Ocean Ave & Otsego Ave;3772326;-12244124;29O,49I
15801;Ocean Ave & Persia Ave;3772382;-12243589;49I
15804;Ocean Ave & San Jose Ave;3772300;-12244495;29I,49O
15805;Ocean Ave & San Jose St;3772290;-12244440;29O,49I
15806;Ocean Ave & San Leandro Way;3772999;-12246910;91O,KI,KBUSI
15807;Ocean Ave & San Leandro Way;3772994;-12246948;91I,KO,KBUSO
15808;Ocean Ave & Victoria St;3772603;-12246434;91I,KO,KBUSO
15810;O'Farrell St & Grant Ave;3778664;-12240563;38I,38RI
15813;O'Farrell St & Larkin St;3778514;-12241770;38I
15814;O'Farrell St & Leavenworth St;3778554;-12241444;38I
15817;O'Farrell St & Powell St/Union Square;3778632;-12240814;38I,38RI
15818;O'Farrell St & Van Ness Ave;3778466;-12242142;38I,38RI
15820;Oakpark Dr & Forest Knolls Dr;3775530;-12245541;36I
15821;Olympia Way & Clarendon Ave;3775149;-12245622;36I
15822;Olympia Way & Dellbrook Ave;3775134;-12245439;36I
15823;Olympia Way & Dellbrook Ave;3775128;-12245307;36I
15824;Olympia Way & Panorama Dr;3775130;-12245227;36I
15825;Orizaba Ave & Broad St;3771333;-12246258;MO
15826;Ortega St & 9th Ave;3775278;-12246563;6I
15827;Ortega St & 10th Ave;3775288;-12246648;6O
15828;Ortega St & 48th Ave;3775098;-12250750;7I
15829;O'Shaughnessy Blvd - SF School of the Arts;3774448;-12245068;44I
15830;O'Shaughnessy Blvd & Del Vale Ave;3774138;-12244603;44I
15831;O'Shaughnessy Blvd & Del Vale Ave;3774108;-12244597;44O
15832;O'Shaughnessy Blvd & Malta Dr;3773661;-12244330;44I
15833;O'Shaughnessy Blvd & Malta Dr;3773648;-12244378;44O
15834;O'Shaughnessy Blvd & Portola Dr;3774500;-12245131;44O
15836;Otis St & 12th St;3777281;-12241917;14O,49O
15837;Pacific Ave & Grant Ave/Chinatown;3779698;-12240674;12I
15838;Pacific Ave & Hyde St;3779555;-12241820;12I
15839;Pacific Ave & Hyde St;3779538;-12241840;12O
15840;Pacific Ave & Jones St;3779596;-12241491;12I
15841;Pacific Ave & Jones St;3779579;-12241510;12O
15842;Pacific Ave & Kearny St;3779717;-12240522;12I
15843;Pacific Ave & Larkin St;3779533;-12241986;12I
15844;Pacific Ave & Larkin St;3779515;-12242004;12O
15845;Pacific Ave & Leavenworth St;3779576;-12241655;12I
15846;Pacific Ave & Leavenworth St;3779559;-12241674;12O
15847;Pacific Ave & Mason St;3779638;-12241162;12I
15848;Pacific Ave & Mason St;3779621;-12241181;12O
15849;Pacific Ave & Montgomery St;3779739;-12240358;12I
15850;Pacific Ave & Polk St;3779511;-12242148;12I
15851;Pacific Ave & Polk St;3779500;-12242125;12O
15852;Pacific Ave & Powell St/Chinatown;3779656;-12240999;12I
15853;Pacific Ave & Powell St/Chinatown;3779640;-12241018;12O
15854;Pacific Ave & Sansome St;3779754;-12240237;12I
15856;Pacific Ave & Taylor St;3779616;-12241327;12I
15857;Pacific Ave & Taylor St;3779600;-12241346;12O
15859;Pacific Ave & Van Ness Ave;3779478;-12242290;12O,27O
15863;Palou Ave & 3rd St;3773402;-12239082;23O,44I
15864;Palou Ave & 3rd St;3773385;-12239086;15I,23I,44O
15865;Palou Ave & Crisp Rd.;3772798;-12238019;23I
15866;Palou Ave & Hawes St;3772868;-12238142;23I
15867;Palou Ave & Industrial St;3773953;-12240055;23O,24I
15868;Palou Ave & Ingalls St;3772942;-12238273;23I
15869;Palou Ave & Ingalls St;3772973;-12238358;15I,23I
15870;Palou Ave & Jennings St;3773080;-12238515;23I
15871;Palou Ave & Jennings St;3773082;-12238542;23I
15872;Palou Ave & Keith St;3773186;-12238705;15O,23I
15873;Palou Ave & Keith St;3773206;-12238737;44I
15874;Palou Ave & Keith St;3773185;-12238731;15I,23I,44O
15875;Palou Ave & Lane St;3773292;-12238889;23I,44I
15876;Palou Ave & Lane St;3773291;-12238918;23I,44O
15877;Palou Ave & Newhall St;3773503;-12239292;23I,24O,44O
15878;Palou Ave & Newhall St;3773503;-12239266;23O,44I
15879;Palou Ave & Phelps St;3773610;-12239454;23O,24I,44I
15880;Palou Ave & Phelps St;3773610;-12239481;23I,24O,44O
15881;Palou Ave & Quint St;3773716;-12239637;23O,24I,44I
15882;Palou Ave & Quint St;3773722;-12239672;23I,24O
15883;Palou Ave & Rankin St;3773821;-12239824;23O,24I
15884;Palou Ave & Rankin St;3773825;-12239853;23I,24O
15885;Parnassus Ave & 4th Ave;3776273;-12246074;6O,43O
15887;500 Parnassus Ave;3776331;-12245875;6O,43O
15889;Parnassus Ave & Cole St;3776490;-12245008;6O,43O
15890;Parnassus Ave & Cole St;3776479;-12244985;6I,43I
15891;Parnassus Ave & Hillway Ave;3776381;-12245697;6O,43O
15892;Parnassus Ave & Hillway Ave;3776372;-12245674;43I
15893;Parnassus Ave & Shrader St;3776477;-12245110;6O,43O
15894;Parnassus Ave & Shrader St;3776460;-12245130;6I,43I
15895;Parnassus Ave & Stanyan St;3776455;-12245288;6O,43O
15896;Parnassus Ave & Stanyan St;3776443;-12245265;6I,43I
15897;Parnassus Ave & Willard St;3776435;-12245453;6O,43O
15898;Parnassus Ave & Willard St;3776424;-12245430;6I,43I
15899;Paul Ave & Bay Shore Blvd;3772365;-12240059;29I
15900;Paul Ave & Carr St;3772248;-12239634;29O
15901;Paul Ave & Crane St;3772329;-12239908;29I
15902;Paul Ave & Gould St;3772301;-12239795;29I
15903;Paul Ave & Gould St;3772273;-12239738;29O
15904;Paul Ave & San Bruno Ave;3772388;-12240158;29I
15905;Paul Ave & Wheat St;3772340;-12240020;29O
15906;Persia Ave & Athens St;3772012;-12242976;29O
15907;Persia Ave & Athens St;3772011;-12242947;29I
15908;Persia Ave & Brazil Ave;3771778;-12242250;29O
15909;Persia Ave & Brazil Ave;3771779;-12242278;29I
15910;Persia Ave & Madrid St;3772164;-12243267;29I
15911;Persia Ave & Madrid St;3772161;-12243296;29O
15912;Persia Ave & Mission St;3772315;-12243584;29I
15913;Persia Ave & Mission St;3772294;-12243576;29O
15914;Persia Ave & Moscow St;3771973;-12242868;29I,54I
15915;Persia Ave & Moscow St;3771970;-12242896;29O
15916;Persia Ave & Naples St;3772088;-12243107;29I
15917;Persia Ave & Naples St;3772085;-12243136;29O
15918;Persia Ave & Paris St;3772241;-12243428;29I
15919;Persia Ave & Paris St;3772238;-12243456;29O
15920;Persia Ave & Prague St;3771896;-12242706;29I
15921;Persia Ave & Prague St;3771893;-12242735;29O,54O
15922;Frida Khalo & Ocean Ave/City College Welcome Center;3772410;-12245226;43I
15923;Frida Khalo & Ocean Ave/City College Welcome Center;3772385;-12245243;43O
15924;Frida Khalo Way & Judson Ave / City College;3772692;-12245227;43I
15925;Frida Khalo Way & Judson Ave / City College;3772685;-12245244;43O
15926;City College Terminal;3772372;-12245259;8I,49I,8BXI
15930;Phelps St & Carroll Ave;3772910;-12240088;54I
15931;Phelps St & Carroll Ave;3772912;-12240101;54O
15932;Phelps St & Donner Ave;3772847;-12240144;54I
15933;Phelps St & Egbert Ave;3772808;-12240193;54O
15940;Phelps St & Williams Ave;3773019;-12239988;54I
15944;Pine St & Montgomery St;3779194;-12240254;1XO
15946;Park Presidio Blvd & Balboa St;3777724;-12247192;28I,91O
15947;Park Presidio Blvd & Balboa St;3777648;-12247214;28O,91I
15948;Park Presidio & California Street;3778410;-12247274;28O,91I,28RO
15949;Park Presidio Blvd & California St;3778450;-12247253;28I,91O
15950;Park Presidio Blvd & Fulton St;3777322;-12247165;28I,91O,28RI
15951;Park Presidio Blvd & Fulton St;3777327;-12247191;28O,91I,28RO
15952;Park Presidio Blvd & Geary Blvd;3778027;-12247248;28O,91I,28RO
15953;Park Presidio Blvd & Geary Blvd;3778078;-12247222;28I,91O,28RI
15954;Plymouth Ave & Broad St;3771334;-12245601;54I
15955;Gilman Ave & Bill Walsh Way;3771750;-12238699;29I
15958;Plymouth Ave & Grafton Ave;3771988;-12245602;54I
15960;Plymouth Ave & Grafton Ave;3772011;-12245622;29I
15961;Plymouth Ave & Holloway Ave;3772193;-12245623;29I
15962;Plymouth Ave & Holloway Ave;3772177;-12245610;29O
15963;Plymouth Ave & Lakeview Ave;3771817;-12245606;54I
15964;Plymouth Ave & Lakeview Ave;3771845;-12245621;54O
15965;Plymouth Ave & Lobos St;3771501;-12245613;54O
15966;Plymouth Ave & Lobos St;3771484;-12245605;54I
15967;Plymouth Ave & Mangels Ave;3773209;-12245765;43I
15968;Plymouth Ave & Mangels Ave;3773224;-12245777;43O
15971;Plymouth Ave & Montana St;3771655;-12245605;54I
15972;Plymouth Ave & Montana St;3771666;-12245613;54O
15973;Plymouth Ave & Monterey Blvd;3773111;-12245753;43O
15974;Plymouth Ave & Ocean Ave;3772377;-12245605;29O
15975;Plymouth Ave & Ocean Ave;3772364;-12245623;29I
15976;Plymouth Ave & Sagamore St;3771170;-12245599;54I
15977;Plymouth Ave & Sagamore St;3771155;-12245608;54O
15978;Plymouth Ave & Thrift St;3771757;-12245614;54O
15979;Plymouth Ave & Thrift St;3771773;-12245607;54I
15980;Plymouth Ave & Yerba Buena Ave;3773261;-12245851;43I
15981;Panorama Dr & Dellbrook Ave;3775346;-12245263;36I
15982;Panorama Dr & Starview Way;3774926;-12245203;36I
15983;Polk St & Broadway;3779618;-12242173;19I
15984;Polk St & Broadway;3779568;-12242181;19O
15987;Polk St & Francisco St;3780365;-12242323;19I
15988;Polk St & Francisco St;3780353;-12242341;19O
15990;Polk St & Lombard St;3780167;-12242303;19O
15991;Polk St & Lombard St;3780148;-12242280;19I
15992;Polk St & North Point St;3780502;-12242370;19O
15993;Polk St & O'Farrell St;3778507;-12241969;19O
15995;Polk St & Pine St;3778977;-12242043;19I
15996;Polk St & Pine St;3778936;-12242053;19O
15997;Polk St & Post St;3778703;-12241990;19I
15999;Polk St & Sacramento St;3779174;-12242083;19I
16000;Polk St & Sacramento St;3779193;-12242106;19O
16002;Polk St & Sutter St;3778766;-12242021;19O
16003;Polk St & Union St;3779901;-12242233;19I
16004;Polk St & Union St;3779893;-12242247;19O
16006;Polk St & Washington St;3779350;-12242119;19I
16007;Polk St & Washington St;3779370;-12242141;19O,27O
16008;6 Portola Dr;3774995;-12244348;37O,LOWLO
16009;120 Portola Dr;3774897;-12244396;37O,LOWLO
16010;Portola Dr & Burnett Ave;3774703;-12244487;37O,KBUSO,LOWLO
16011;Portola Dr & Claremont Blvd;3773969;-12246512;48I
16012;Portola Dr & Clipper St;3774715;-12244420;37I,KBUSI,LOWLI
16013;Portola Dr & Del Sur Ave;3774197;-12245578;43I,48I
16014;Portola Dr & Dorchester Way;3774010;-12246344;48O
16015;Portola Dr & Glenview Dr;3774646;-12244792;48O,52I,LOWLO
16016;Post St & Larkin St;3778705;-12241772;2I
16017;Post St & Leavenworth St;3778745;-12241459;2I
16018;Post St & Laguna St/Japantown;3778577;-12242768;2I
16019;Post St & Kearny St;3778896;-12240274;2I
16020;Post St & Octavia St;3778591;-12242665;2I
16021;Post St & Polk St;3778680;-12241956;2I
16022;Post St & Powell St/Union Square;3778830;-12240793;2I
16023;Post St & Taylor St;3778788;-12241132;2I
16024;Post St & Van Ness Ave;3778658;-12242145;2I
16026;Potrero Ave & 16th St;3776603;-12240747;9I,90I,9RI
16027;Potrero Ave & 16th St;3776549;-12240769;9O,90O,9RO
16034;Potrero Ave & 21st St;3775750;-12240694;9O,33O,90O
16037;Potrero Ave & 23rd St;3775506;-12240670;9O,33O,90O,9RO
16038;Potrero Ave & 24th St;3775342;-12240625;9I,33I,48I,90I,9RI
16039;Potrero Ave & 24th St;3775267;-12240649;9O,33O,90O,9RO
16040;Potrero Ave & 25th St;3775164;-12240608;9I,90I
16043;Potrero Ave & Alameda St;3776826;-12240797;9O,90O
16045;Powell St & Bay St;3780574;-12241183;8I,39I,8BXI
16046;Powell St & Beach St;3780803;-12241251;39O
16047;Powell St & Bush St;3779016;-12240871;PHO,PMO
16048;Powell St & Bush St;3779014;-12240887;PHI,PMI
16049;Powell St & California St;3779230;-12240914;PHO,PMO
16050;Powell St & California St;3779221;-12240929;PHI,PMI
16051;Powell St & Clay St;3779375;-12240946;PHO,PMO
16052;Powell St & Clay St;3779384;-12240963;PHI,PMI
16054;Powell St & Filbert St;3780131;-12241110;8O,39O,8BXO
16055;Powell St & Francisco St;3780506;-12241191;8O,39O,8BXO
16056;Powell St & Francisco St;3780477;-12241166;8I,39I,8BXI
16057;Powell St & Geary St/Union Square;3778746;-12240832;PHI,PMI
16058;Powell St & Geary St/Union Square;3778727;-12240813;PHO,PMO
16059;Powell St & Jackson St / Chinatown;3779514;-12240974;PHO,PMO
16060;Powell St & Lombard St;3780294;-12241127;8I,39I,8BXI
16061;Powell St & Lombard St;3780281;-12241146;8O,39O,8BXO
16063;Powell St & Market St;3778470;-12240768;PHO,PMO
16065;Powell St & North Point St;3780667;-12241204;39I
16066;Powell St & North Point St;3780650;-12241218;8O,39O,8BXO
16067;Powell St & O'Farrell St;3778651;-12240814;PHI,PMI
16068;Powell St & O'Farrell St;3778632;-12240793;PHO,PMO
16069;Powell St & Pine St;3779110;-12240890;PHO,PMO
16070;Powell St & Pine St;3779108;-12240907;PHI,PMI
16071;Powell St & Post St/Union Square;3778839;-12240850;PHI,PMI
16072;Powell St & Post St/Union Square;3778820;-12240830;PHO,PMO
16073;Powell St & Sacramento St;3779288;-12240926;PHO,PMO
16074;Powell St & Sacramento St;3779296;-12240944;PHI,PMI
16075;Powell St & Sutter St;3778913;-12240849;PHO,PMO
16076;Powell St & Sutter St;3778906;-12240864;PHI,PMI
16080;Prague St & Cordova Ave;3771016;-12243507;43O
16082;Prague St & Persia Ave;3771903;-12242718;52O
16083;Prague St & Persia Ave;3771884;-12242722;54I
16084;Prague St & Russia Ave;3771756;-12242820;54I
16085;Prague St & Russia Ave;3771748;-12242835;54O
16086;Parkridge Dr & Burnett Ave;3775041;-12244578;37I
16087;Parkridge Dr & Crestline Dr;3775235;-12244608;37O
16088;Presidio Ave & California St;3778738;-12244674;43I
16089;Presidio Ave & California St;3778768;-12244696;2I,43O
16090;Presidio Ave & Clay St;3778918;-12244726;43O
16091;Presidio Ave & Clay St;3778897;-12244704;43I
16092;Presidio Ave & Geary Blvd;3778271;-12244580;43I
16093;Presidio Ave & Geary Blvd;3778267;-12244593;43O
16094;Presidio Ave & Jackson St;3779090;-12244761;43O
16095;Presidio Ave & Jackson St;3779071;-12244740;43I
16098;Presidio Ave & Sutter St;3778454;-12244620;2O,43I
16099;Presidio Ave & Sutter St;3778439;-12244629;43O
16104;Presidio Blvd & Letterman Dr;3779904;-12245254;43O
16106;Presidio Blvd & Simonds Loop;3779648;-12245152;43I
16107;Presidio Blvd & Sumner Ave;3779671;-12245170;43O
16109;Point Lobos Ave & 42nd Ave;3777965;-12250286;38O,38RO
16111;Point Lobos Ave & 44th Ave;3777984;-12250501;38O,38RO
16112;Portola Dr & Glenview Dr;3774636;-12244764;48I,52O,LOWLI
16113;Portola Dr & Laguna Honda Blvd;3774310;-12245526;48O
16114;Portola Dr & Laguna Honda Blvd;3774287;-12245524;48I
16116;Portola Dr & San Pablo Ave;3774040;-12246107;48O
16117;Portola Dr & San Pablo Ave;3774023;-12246083;48I
16118;Portola Dr & Rex Ave;3774088;-12245752;43I,48I
16119;Potrero Ave At SF General Hospital;3775541;-12240647;9I,33I,90I,9RI
16120;Portola Dr & San Lorenzo Ave;3773993;-12246368;48I
16121;Portola Dr & O'Shaughnessy Blvd;3774532;-12245190;48I,KBUSI
16122;Portola Dr & Waithman Way;3774163;-12245652;43O,48O
16123;Portola Dr & Woodside Ave;3774533;-12245238;48O
16124;Post St & Gough St;3778617;-12242476;2I
16125;Post St & Grant Ave;3778855;-12240599;2I
16126;Post St & Hyde St;3778724;-12241626;2I
16127;Post St & Jones St;3778765;-12241295;2I
16129;Point Lobos Ave & 46th Ave;3778004;-12250744;38O,38RO
16135;Quintara St & 12th Ave;3774904;-12246837;6O
16136;Quintara St & 12th Ave;3774887;-12246856;6I
16137;Quintara St & 16th Ave;3774872;-12247298;66I
16139;Quintara St & 17th Ave;3774867;-12247408;48I,66I
16140;Quintara St & 19th Ave;3774871;-12247584;48O,66O
16141;Quintara St & 19th Ave;3774858;-12247622;48I,66I
16142;Quintara St & 22nd Ave;3774855;-12247917;48O,66O
16143;Quintara St & 22nd Ave;3774845;-12247943;48I,66I
16144;Quintara St & 24th Ave;3774846;-12248131;48O,66O
16145;Quintara St & 24th Ave;3774836;-12248157;48I,66I
16146;Quintara St & 26th Ave;3774838;-12248345;48O,66O
16147;Quintara St & 26th Ave;3774828;-12248347;48I,66I
16148;Quintara St & 27th Ave;3774832;-12248458;48O,66O
16149;Quintara St & 27th Ave;3774822;-12248477;48I,66I
16150;Quintara St & 28th Ave;3774827;-12248560;48O,66O
16151;Quintara St & 28th Ave;3774816;-12248586;48I,66I
16152;Quintara St & 29th Ave;3774822;-12248666;48O,66O
16153;Quintara St & 29th Ave;3774812;-12248692;48I,66I
16154;Quintara St & 31st Ave;3774814;-12248881;48O
16155;Quintara St & 31st Ave;3774800;-12248905;48I
16156;Quintara St & 33rd Ave;3774805;-12249095;48O
16157;Quintara St & 33rd Ave;3774791;-12249121;48I
16158;Quintara St & 35th Ave;3774796;-12249310;48O
16159;Quintara St & 35th Ave;3774783;-12249334;48I
16160;Quintara St & 36th Ave;3774776;-12249440;48I
16161;Quintara St & 39th Ave;3774763;-12249763;48I
16162;Quintara St & 41st Ave;3774768;-12249952;48O
16163;Quintara St & 41st Ave;3774754;-12249981;48I
16165;Quintara St & 44th Ave;3774742;-12250304;48I
16166;Quintara St & 46th Ave;3774743;-12250487;48O
16167;Quintara St & 48th Ave;3774734;-12250700;48O
16168;Quintara St & Cragmont Ave;3774909;-12246768;6O
16169;Quintara St & Cragmont Ave;3774898;-12246705;6I
16170;Quintara St & Funston Ave;3774898;-12246942;6O
16171;Quintara St & Funston Ave;3774883;-12246964;6I
16172;Randolph St & Arch St;3771434;-12246698;MI
16173;Randolph St & Arch St;3771420;-12246722;MO
16174;Randolph St & Bright St;3771435;-12246339;MI
16175;Randolph St & Bright St;3771425;-12246368;MO
16181;Richardson Ave & Francisco St;3780041;-12244745;28I,91O
16182;Richardson Ave & Francisco St;3780033;-12244695;28O,91I
16184;Reddy St & Thornton Ave;3773098;-12239504;54O
16185;Reddy St & Williams Ave;3772979;-12239540;54I
16186;1076 Rhode Island St;3775617;-12240184;19O
16187;Rhode Island St & 15th St;3776749;-12240299;19O
16188;Rhode Island St & 15th St;3776725;-12240273;19I
16189;Rhode Island St & 16th St;3776644;-12240266;19I
16190;Rhode Island St & 16th St;3776621;-12240288;19O
16191;Rhode Island St & 17th St;3776489;-12240271;19O
16192;Rhode Island St & 18th St;3776199;-12240240;19O
16193;Rhode Island St & 19th St;3776088;-12240233;19O
16195;Rhode Island St & 20th St;3775943;-12240218;19O
16196;Rhode Island St & 22nd St;3775688;-12240191;19O
16197;Rhode Island St & 23rd St;3775433;-12240167;19O
16198;Rhode Island St & 24th St;3775352;-12240161;19O,48I
16199;Rhode Island St & 25th St;3775211;-12240147;19O,48I
16200;Rhode Island St & 26th St;3775073;-12240134;19O,48I
16201;Rhode Island St & Alameda St;3776878;-12240307;19O
16202;Rhode Island St & Alameda St;3776857;-12240284;19I
16203;Rhode Island St & Mariposa St;3776327;-12240256;19O
16204;Rhode Island St & Southern Heights Ave;3775850;-12240207;19O
16208;Ripley St & Alabama St;3774437;-12241046;67I
16210;Ripley St & Folsom St;3774418;-12241315;67I
16212;Rousseau St & Cayuga Ave;3773140;-12242965;44I,52I
16213;Right Of Way/18th St;3776119;-12242818;JI
16214;Right Of Way/20th St;3775826;-12242792;JO
16215;Right Of Way/20th St;3775823;-12242780;JI
16216;Right Of Way/21st St;3775664;-12242692;JO
16217;Right Of Way/21st St;3775644;-12242682;JI
16218;Church St & 22nd St;3775461;-12242775;JO
16219;Right Of Way/Eucalyptus Dr;3773119;-12247435;MO
16220;Right Of Way/Eucalyptus Dr;3773099;-12247437;MI
16221;Right Of Way/Liberty St;3775745;-12242700;JO
16222;Right Of Way/Liberty St;3775724;-12242687;JI
16223;Right Of Way/Ocean Ave;3773202;-12247372;MO
16224;Right Of Way/Ocean Ave;3773181;-12247382;MI
16228;Reposa Way & Myra Way;3774020;-12245061;36I,36O
16229;Reposa Way & Teresita Blvd;3774082;-12244936;36I,36O
16230;414 Roosevelt Way;3776449;-12244330;37I
16231;415 Roosevelt Way;3776449;-12244314;37O
16232;Roosevelt Way & 14th St;3776716;-12243722;37O
16233;Roosevelt Way & 15th St;3776649;-12243950;37O
16234;Roosevelt Way & 17th St;3776197;-12244537;37I
16235;Roosevelt Way & 17th St;3776195;-12244521;37O
16236;Roosevelt Way & Clifford Ter;3776373;-12244291;37O
16237;Roosevelt Way & Clifford Ter;3776373;-12244301;37I
16238;Roosevelt Way & Lower Ter;3776342;-12244370;37I
16239;Roosevelt Way & Lower Ter;3776324;-12244379;37O
16240;Roosevelt Way & Museum Way/Randall Museum;3776536;-12244102;37O
16241;Russia Ave & Moscow St;3771814;-12242985;54O
16243;Rutland St & Leland Ave;3771245;-12240739;56O
16245;Rivera St & 37th Ave;3774585;-12249536;48I
16246;Rivera St & 46th Ave;3774543;-12250504;48I
16247;Rivera St & 48th Ave;3774535;-12250670;48I
16248;Revere Ave & 3rd St;3773241;-12239135;54I
16249;Revere Ave & 3rd St;3773220;-12239123;54O
16250;Revere Ave & Ingalls St;3772850;-12238469;54O
16251;Revere Ave & Jennings St;3772953;-12238630;54I
16252;Revere Ave & Jennings St;3772956;-12238656;54O
16253;Revere Ave & Lane St;3773165;-12239004;54I
16254;Revere Ave & Lane St;3773169;-12239029;54O
16257;San Jose Ave & Farallones St;3771415;-12245215;MI
16259;San Jose Ave & Farallones St;3771396;-12245228;MO
16260;San Jose Ave & Geneva Ave;3772083;-12244647;KBUSI
16262;San Jose Ave & Geneva Ave;3772010;-12244720;MI
16265;San Jose Ave & Lakeview Ave;3771633;-12245037;MI
16266;San Jose Ave & Lakeview Ave;3771608;-12245044;MO
16274;San Jose Ave & Ocean Ave;3772308;-12244470;JO
16275;San Jose Ave & Ocean Ave;3772286;-12244479;JI
16277;San Jose Ave & Randall St;3773974;-12242416;JI
16280;San Jose Ave & Randall St;3773938;-12242432;JO
16284;San Jose Ave & Santa Rosa Ave;3772899;-12243992;JI
16285;San Jose Ave & Santa Rosa Ave;3772900;-12244002;JO
16287;San Jose Ave & Santa Ynez Ave;3772588;-12244236;JO
16288;San Jose Ave & Santa Ynez Ave;3772568;-12244244;JI
16290;Sacramento St & Battery St;3779418;-12240028;1O,12I,1XO
16291;Sacramento St & Buchanan St;3779036;-12243060;1O
16292;Sacramento St & Buchanan St;3779019;-12243086;1I
16293;Sacramento St & Cherry St;3778691;-12245656;33O
16294;Sacramento St & Davis St;3779455;-12239760;1O,12I,1XO
16295;Sacramento St & Fillmore St;3778988;-12243429;1O
16296;Sacramento St & Fillmore St;3778981;-12243382;1I
16297;Sacramento St & Franklin St;3779118;-12242407;1O
16298;Sacramento St & Gough St;3779092;-12242613;1O
16299;Sacramento St & Grant Ave/Chinatown;3779341;-12240631;1O
16300;Sacramento St & Hyde St;3779199;-12241749;1O
16301;Sacramento St & Jones St;3779242;-12241420;1O
16302;Sacramento St & Kearny St;3779362;-12240482;1O
16303;Sacramento St & Larkin St;3779175;-12241950;1O
16304;Sacramento St & Leavenworth St;3779221;-12241587;1O
16305;Sacramento St & Laguna St;3779057;-12242888;1O
16306;Sacramento St & Laguna St;3779040;-12242930;1I
16307;Sacramento St & Montgomery St;3779382;-12240310;1O
16309;Sacramento St & Octavia St;3779076;-12242746;1O
16310;Sacramento St & Octavia St;3779061;-12242760;1I
16311;Sacramento St & Polk St;3779155;-12242118;1O
16312;Sacramento St & Powell St;3779305;-12240926;1O
16313;Sacramento St & Presidio Ave;3778818;-12244706;1I
16314;Sacramento St & Sansome St;3779406;-12240145;1O
16315;Sacramento St & Sproule Ln;3779271;-12241190;1O
16316;Sacramento St & Stockton St/Chinatown;3779328;-12240755;1O
16317;Sacramento St & Van Ness Ave;3779141;-12242227;1O
16319;Sacramento St & Webster St;3779013;-12243225;1O
16320;Sacramento St & Webster St;3778999;-12243250;1I
16321;274 Sagamore St;3771144;-12246156;54O
16322;Sagamore St & Capitol Ave;3771149;-12245888;54O
16323;Sagamore St & Capitol Ave;3771129;-12245913;54I
16324;Sagamore St & Orizaba Ave;3771128;-12246198;54I
16327;Sansome St & California St;3779318;-12240122;30XI
16328;Sansome St & Clay St;3779447;-12240149;30XI
16332;Sansome St & Pine St;3779202;-12240086;1XI
17181;Columbus Ave & Lombard St;3780283;-12241398;PMI
17185;Broadway & Grant Ave;3779785;-12240734;8AXO
17186;Lincoln Way & 19th Ave;3776544;-12247721;7I
17187;Middle Point Rd & Memory Lane;3773439;-12237936;19I,44O
17191;San Bruno Ave & Somerset St;3771340;-12240200;8I,9I,56I,90I,8AXI
17193;Grafton Ave & Plymouth Ave;3772010;-12245703;29I
17194;Grafton Ave & Capitol Ave;3772010;-12245907;29I
17195;Grafton Ave & Jules Ave;3772010;-12246111;29I
17196;Garfield St & Victoria St;3771976;-12246523;29I
17204;Cabrillo St & La Playa St;3777321;-12250988;18I,31I
17205;West Portal Ave & Sloat Blvd;3773504;-12247134;57I,91O,KBUSI
17208;Sloat Blvd & 47th Ave;3773539;-12250493;18O,23I
17209;Crescent Ave & Ellsworth St;3773473;-12241505;23I
17211;20th Ave/Stonestown Mall;3772925;-12247610;57O
17213;Cortland Ave & Bronte St;3773971;-12241017;24O
17217;Metro Embarcadero Station;3779271;-12239715;JO,KO,LO,MO,NO
17220;Ashbury St & Clayton St;3776301;-12244697;33O
17227;Market St & Steuart St;3779445;-12239492;9O
17228;Duncan St & Amber Dr;3774602;-12244348;52O
17229;Diamond Heights Blvd & Duncan St;3774668;-12244321;52I
17230;Plymouth Ave & Broad St;3771328;-12245617;54O
17231;16th Avenue & Lawton Street;3775802;-12247379;66O
17236;Font Blvd & Gonzalez Dr;3771678;-12247618;57O
17248;Brazil Ave & Prague St;3772052;-12242588;52I
17249;Grafton Ave at Plymouth Ave;3772014;-12245592;54O
17251;Diamond St (south)/Diamond Hts;3773820;-12243742;52O
17252;Duboce St/Noe St/Duboce Park;3776936;-12243356;NO
17253;Market St & Castro St;3776232;-12243574;35O
17263;24th St & Noe St;3775138;-12243199;48I
17264;Market St & 1st St;3779094;-12239920;2I,9I,9RI,FI,FBUSI,KBUSI,LOWLI,NBUSI,NOWLI
17281;Embarcadero & Sansome St;3780515;-12240323;FI,FBUSI,LOWLI
17282;Cole St & Carl St;3776591;-12245007;NBUSO,NOWLO
17283;The Embarcadero & Ferry Building;3779483;-12239377;FO,FBUSO,LOWLO
17285;Evans Ave & Quint St;3774404;-12239047;19O
17286;Evans Ave & Selby St;3774616;-12239392;19I
17287;Larkin St & McAllister St;3778038;-12241684;19I
17288;Silver Ave & Santa Fe Ave;3773477;-12240159;44O
17289;16th St & Folsom St;3776540;-12241543;22I,33I,55I
17290;Castro St & 26th St;3774820;-12243389;24O
17294;California St & Davis St;3779353;-12239680;CAI
17295;Ashbury St & Frederick St;3776730;-12244647;33O
17297;Sunnydale Ave & Bay Shore Blvd;3770880;-12240525;9I,9RI
17298;Potrero Ave&15th St;3776733;-12240762;9I,90I
17299;Mission St & South Van Ness Ave;3777299;-12241848;14I
17300;Geneva Ave & Carter St;3770931;-12242322;8O,91O,8BXO
17301;O'Farrell St & Taylor St;3778585;-12241198;38I,38RI
17304;Geneva Ave&Carter St;3770908;-12242310;8I,91I,8BXI
17306;West Portal Ave & 14th Ave;3773809;-12246904;57O
17307;Myra Way & Reposa Way;3774004;-12245054;36I,36O
17308;7th Ave & Lawton St;3775843;-12246386;36I
17310;Roosevelt Way & Buena Vista Ter;3776670;-12243828;37O
17312;Folsom St & 24th St;3775244;-12241413;12O,67O
17313;Bayshore Blvd & Alemany Blvd;3773837;-12240731;23O
17318;Sunset Tunnel East Portal;3776929;-12243351;NI
17320;3rd St & Fitzgerald Ave;3772313;-12239524;91I,TBUSO
17321;3rd St & Warriors Way / Chase Center;3776905;-12238923;15I,22O,91I,TBUSO
17324;3rd St & Gene Friend Way / Chase Center;3776871;-12238938;15O,22I,91O,TBUSI
17325;Garfield St & Byxbee St;3771958;-12246995;29O
17326;Garfield St & Vernon St;3771959;-12246816;29O
17327;Ocean Ave & Lee Ave;3772340;-12245428;29O
17328;Leland Ave & Alpha St;3771190;-12240578;56O
17329;Leland Ave & Bayshore Blvd;3771114;-12240379;56O
17330;Raymond Ave & Rutland St;3771334;-12240715;56I
17331;Raymond Ave & Delta St;3771384;-12240905;56I
17332;Raymond Ave & Sawyer St;3771503;-12241347;56I
17333;Sawyer St & Visitacion Ave;3771334;-12241444;56I
17334;Bayshore Blvd & Blanken Ave;3771223;-12240218;56O,91I,8BXI,TBUSO
17335;Raymond Ave & Elliot St;3771442;-12241121;56I
17342;Third Street/Gilman/Paul;3772220;-12239578;TI
17343;Third Street & Carroll Ave;3772549;-12239422;TO
17344;Third Street & Carroll Ave;3772524;-12239439;TI
17345;Third Street & Williams Ave;3772929;-12239260;TO
17346;Third Street & Williams Ave;3772921;-12239268;TI
17347;Third Street/Gilman/Paul;3772245;-12239561;TO
17352;Third Street & Evans Ave;3774273;-12238792;TO
17353;Third Street & Marin St;3774900;-12238744;TO
17354;Third Street & 23rd St;3775541;-12238800;TO
17355;Third Street & 20th St;3776052;-12238856;TO
17356;UCSF Medical Center (Mariposa);3776439;-12238885;TO
17357;UCSF / Chase Center (16th St);3776850;-12238918;TO
17358;Third Street & Mission Rock St;3777298;-12238968;TO
17359;Third Street & Mission Rock St;3777283;-12238972;TI
17360;UCSF / Chase Center (16th Street);3776824;-12238937;TI
17361;UCSF Medical Center (Mariposa);3776424;-12238886;TI
17362;Third Street & 20th St;3776037;-12238859;TI
17363;Third Street & 23rd St;3775526;-12238805;TI
17364;Third Street & Marin St;3774910;-12238752;TI
17365;Third Street & Evans Ave;3774273;-12238803;TI
17366;4th St & Berry St;3777582;-12239361;91O,TBUSI
17376;Third St & Le Conte Ave;3771876;-12239746;91I,TBUSO
17377;Third St & Marin St;3774895;-12238741;15I,91I,TBUSO
17378;Third St & Marin St;3774910;-12238757;15O,91O,TBUSI
17381;Third St & Mariposa St;3776443;-12238876;91I,TBUSO
17382;Third St & Mariposa St.;3776418;-12238894;91O,TBUSI
17383;Presidio Transit Center;3780230;-12245576;43O,43I
17390;Third Street/Hudson/Innes;3773993;-12238893;TI
17391;Third Street/Kirkwood/La Salle;3773765;-12238973;TI
17392;Third Street/Oakdale/Palou;3773435;-12239089;TI
17393;Third Street/Revere/Shafter;3773229;-12239160;TI
17394;Third Street & Le Conte Ave;3771864;-12239770;TI
17395;Bayshore Blvd & Blanken Ave;3771225;-12240232;TI
17397;4th St & King St;3777613;-12239383;TI
17398;Bayshore Blvd & Sunnydale Ave;3770894;-12240504;TO
17399;Bayshore Blvd & Areta Ave;3771223;-12240234;TO
17400;Third Street & Le Conte Ave;3771881;-12239747;TO
17401;Third Street/Revere/Shafter;3773226;-12239150;TO
17402;Third Street/Oakdale/Palou;3773436;-12239084;TO
17403;Third Street/Kirkwood/La Salle;3773764;-12238969;TO
17404;Third Street/Hudson/Innes;3773992;-12238888;TO
17405;4th St & King St/Caltrain;3777625;-12239393;91I,TBUSO
17423;Market St & Hyde St;3777878;-12241472;19I
17425;Monterey Blvd & San Anselmo Ave;3773315;-12246550;23O
17428;Newhall St & Fairfax Ave;3774141;-12238715;44O
17431;Silver Ave & Lisbon St;3772861;-12242857;44I
17444;California St & Battery St;3779313;-12240010;CAI
17447;The Embarcadero & Brannan St;3778455;-12238795;NBUSO,NOWLO
17448;19th Ave & Winston Dr;3772726;-12247510;28O,91I,28RO
17449;19th Ave & Winston Dr;3772720;-12247485;MI
17473;3rd St & 22nd St;3775807;-12238824;55O
17476;Van Ness Ave & North Point St;3780484;-12242535;90O
17520;Bayshore Blvd & Visitacion Ave;3770962;-12240465;9I,TBUSO
17522;Geneva Street & Schwerin Street;3770630;-12241308;8I,8AXI
17523;Pennsylvania Avenue & 23rd Street;3775516;-12239301;48O
17524;Pennsylvania Avenue & 25th Street;3775262;-12239276;48O
17525;25th Avenue & Dakota Street;3775235;-12239470;48I
17526;Pennsylvania Avenue & 25th Street;3775246;-12239277;48I
17527;Pennsylvania Avenue & 23rd Street;3775502;-12239279;48I
17528;Foerster Street & Monterey Blvd;3773170;-12244875;36I
17529;Francisco Street & Polk Street;3780348;-12242337;28O
17532;South Van Ness Ave & 24th St;3775227;-12241617;67O
17538;Cabrillo St & 7th Ave;3777538;-12246483;5O,44O
17539;Cabrillo St & 7th Ave;3777526;-12246501;44I
17544;Connecticut St & 19th St;3776133;-12239747;55O
17551;Cesar Chavez St & Mission St;3774810;-12241808;12I,27I
17552;Folsom St & Cesar Chavez St;3774848;-12241364;12I,67I
17554;Mission St & Flournoy;3770662;-12245926;58I,14RI
17558;Avenue H & 13th St;3782828;-12237176;25I
17560;9th St & Avenue D;3782405;-12237280;25I
17563;McAllister St & Jones St;3778117;-12241219;5O,27O,5RO
17568;Divisadero St & Bay St;3780191;-12244333;30I,30O,30XI
17572;17th Ave & Quintara St;3774859;-12247383;48O
17573;Quintara St & 17th Ave;3774883;-12247380;66O
17577;Bernal Heights Blvd & Powhattan St;3774145;-12241122;67O
17592;Cesar Chavez St. & Valencia St.;3774806;-12242006;27I,36I
17606;Daly City BART Stop A2;3770643;-12246916;54I
17622;5th St & Brannan St;3777624;-12239852;45I
17624;Zoo Rd & Amory Rd (Janet Pomeroy Center);3773070;-12250159;58O
17626;Alemany Blvd & Flosom St;3773327;-12241392;67O
17632;Mendell St & Cargo Way;3774380;-12238331;91O
17635;McAllister St & Leavenworth St;3778089;-12241359;5I,5RI
17636;Haight St & Fillmore St;3777205;-12243059;NOWLI
17638;Ocean Ave & Otsego Ave;3772343;-12244082;29I,49O
17671;Geneva Ave & Mission St;3771642;-12244101;8I,43O,54I,91I,8BXI
17677;8th St & Howard;3777613;-12241161;19O,27O
17685;Burnett Ave & Dawnview Way;3774806;-12244490;37O
17687;Parnassus Ave &4th Ave;3776252;-12246095;6I,43I
17688;513 Parnassus Ave;3776330;-12245821;6I,43I
17689;Crescent Ave & Anderson St;3773489;-12241568;23O
17719;Middle Point & Acacia;3773707;-12237952;19O,44I
17720;Fulton St & 43rd Ave;3777161;-12250330;5I,5RI
17721;Fulton St & 18th Ave;3777283;-12247652;5I,5RI
17727;Fulton S t& 28th Ave;3777247;-12248750;5O,5RO
17728;Fulton S t& 30th Ave;3777237;-12248962;5O,5RO
17729;Fulton St & 40th Ave;3777188;-12250034;5O,5RO
17730;Fulton St & 43rd Ave;3777174;-12250354;5O,5RO
17732;Folsom St & 20St;3775876;-12241479;12O
17733;Folsom St & 20th St;3775899;-12241462;12I
17737;Pacific Ave & Stockton St/Chinatown;3779673;-12240858;12I
17742;Morse St & Lowell St;3771102;-12244621;14RI
17743;Persia St & Mission St;3772337;-12243625;14I
17746;Folsom St & Cesar Chavez St;3774832;-12241376;67O
17747;Executive Park Blvd & Thomas Mellon Dr;3771124;-12239358;56O
17750;C. Chavez St&Florida St;3774837;-12240956;27O
17751;C. Chavez St&Harrison St;3774834;-12241138;27O
17756;Palou Ave & Newhall St;3773516;-12239289;24I
17757;Haight St & Gough St;3777308;-12242230;7I
17758;Crossover Dr & Lincoln St;3776554;-12247724;28I,29I,91O,28RI
17760;Thornton Dr & Scotia Ave;3773167;-12239946;54I
17761;16th St& Rhode Island St;3776599;-12240286;22O,55O
17762;16th St & Wisconsin St;3776620;-12239991;22O,55O
17763;16th St & Missouri St;3776638;-12239702;22O
17764;16th St & 4th St;3776676;-12239072;22O
17765;Mission Bay North & 4th St;3777106;-12239087;22I
17766;Mission Bay South & 4th St SE-FS/ BZ;3777051;-12239104;22I
17767;16th Street & 4th Street;3776686;-12239089;22I
17768;16th Street & Missouri St;3776649;-12239701;22I
17769;16th Street & Wisconsin St;3776629;-12239984;22I,55I
17770;16th Street & Rhode Island St;3776611;-12240282;22I,55I
17772;Newhall St & Hudson;3773997;-12238840;54O
17778;San Jose Ave & Geneva Ave;3772124;-12244622;JI,KI
17783;Presidio Blvd & Letterman Dr;3779912;-12245242;43I
17787;Lombard St & Gough St;3780086;-12242768;28I,91O
17788;Font Blvd & Tapia Dr;3772073;-12248123;57O
17789;Font Blvd & Serrano Dr;3771967;-12248002;57O
17790;Font Blvd & Juan Bautisa Cir;3771848;-12247869;57O
17792;Brotherhood Way & Chumasero Dr;3771315;-12247302;58I
17793;Brotherhood Way & Summit Way;3771380;-12247461;58I
17796;Brotherhood Way & Grace Community Church;3771445;-12248003;58O
17797;Brotherhood Way & Church Access Rd;3771414;-12247573;58O
17798;Brotherhood Way & Summit Way;3771352;-12247449;58O
17800;Lombard St & Gough St;3780094;-12242807;28O,91I
17801;Brotherhood Way & Grace Community Church;3771464;-12248015;58I
17804;Ocean Ave & I-280 On Ramp;3772303;-12244693;29I,49O
17805;Chumasero Dr & Galindo Ave;3771415;-12247316;57I
17806;Font & Mary Ward Hall/Mashouf Wellness Center;3772270;-12248330;57I
17807;Winston Dr & Buckingham/Stonestown;3772855;-12247910;57O
17808;Font & Mary Ward Hall/Mashouf Wellness Center;3772303;-12248393;57O
17815;Skyline Blvd & Sloat Blvd;3773351;-12249648;58I
17820;Arch St & Alemany St;3771159;-12246700;57I,58I
17835;37th AVE & Ortega St;3775130;-12249556;29O
17836;30th Ave & Geary Blvd;3778077;-12249006;38I
17837;32ND AVE & ANZA St;3777774;-12249200;38I
17838;Girard ST & Burrows ST;3772799;-12240494;44O,54I
17839;Arguello Blvd & Geary Blvd;3778187;-12245881;38I
17841;Mission St & Power St;3774624;-12241940;12I,14I,49I
17842;Daly City BART Stop C1;3770627;-12246863;58O,14RI
17843;Bemis St & Addison St;3773793;-12242946;35I
17844;California St & 6th Ave;3778501;-12246428;44O
17849;Pennslvania Ave & 20th St;3776018;-12239335;55I
17851;Lake Merced & Lakeshore;3772942;-12249406;18O
17852;Lake Merced & Lakeshore;3772949;-12249409;18I
17853;Lincoln Way & 34th Ave;3776471;-12249341;29I
17854;Geary Blvd & Arguello Blvd;3778131;-12245896;38O,38RO
17856;Chestnut St & Gough St;3780182;-12242810;30I,30XI
17857;Chestnut St & Gough St;3780191;-12242796;30O
17860;Donahue St & Innes Ave;3772890;-12237015;19I
17862;Broadway & Sansome St;3779839;-12240234;12O
17863;Sansome St & Jackson St;3779653;-12240191;12O
17865;16th Street & Owen St;3776672;-12239280;22I
17866;16th St & Owen St;3776665;-12239253;22O
17867;Miguel St & Laidley St;3773776;-12242829;35O
17868;Miguel St & Laidley St;3773775;-12242825;35I
17870;Otis & McCoppin St;3777160;-12242036;14O,49O
17872;4th & Brannan Southbound;3777834;-12239661;TI
17873;Yerba Buena/Moscone Station Southbound;3778238;-12240173;TI
17874;Union Square/Market St Station Southbound;3778713;-12240652;TI
17876;Chinatown - Rose Pak Station;3779481;-12240808;TI
17877;Union Square/Market St Station Northbound;3778715;-12240648;TO
17878;Yerba Buena/Moscone Station Northbound;3778236;-12240155;TO
17879;Fourth Street & Brannan Northbound;3777840;-12239659;TO
17885;Quintra St & 43rd Ave;3774758;-12250158;48O
17886;Bayshore Blvd & Flower St;3774238;-12240561;9I,23I,90I,9RI
17887;201 Bayshore Blvd E;3774462;-12240419;9I,90I
17888;Bayshore Blvd & Oakdale Ave;3774305;-12240540;9O,90O,9RO
17892;46th Ave & Taraval St;3774167;-12250470;LOWLO
17899;San Bruno Ave & Harkness Ave;3771804;-12240011;8I,9I,90I,8AXI,9RI
17900;San Bruno Ave & Felton St;3772991;-12240463;8O,9O,90O,8AXO
17902;Valencia St & Mission St;3774594;-12241998;36I
17908;Potrero Ave & 21st St;3775786;-12240672;9I,33I,90I
17909;Potrero Ave & 19th St;3776074;-12240702;9I,33I,90I
17910;Potrero Ave & Mariposa St;3776328;-12240726;9I,33I,90I
17911;Potrero Ave & Mariposa St;3776313;-12240741;9O,33O,90O
17912;Potrero Ave & 19th St;3776061;-12240717;9O,33O,90O
17914;Transit Center Bay B;3779009;-12239569;5O,5RO
17915;Transit Center Bay C;3778996;-12239549;714O,38RO
17916;Transit Center Bay D;3778998;-12239521;38O
17917;Transit Center Bay E;3779007;-12239549;7O,25O
17918;Transit Center Bay 27;3778992;-12239615;25I
17919;Pacific Ave & Van Ness Ave;3779474;-12242347;27O
17921;Clipper St & Diamond St;3774883;-12243593;48O
17923;Folsom St & Ripley St;3774426;-12241339;67O
17924;Bernal Heights Blvd & Bradford St;3774297;-12240950;67O
17925;Daly City BART Stop D4;3770588;-12246876;28I,28RI
17926;8th Ave & Judah Ave;3776215;-12246505;66I
17938;Hudson Ave & Newhall St;3773990;-12238812;15O
17945;Mission st & Fremont St;3779026;-12239679;14I,14RI
17948;Transit Center Bay 29;3778999;-12239605;25O
17951;Zoo Rd & Skyline Blvd;3772857;-12250185;58O
17953;Geary Blvd & Masonic St;3778220;-12244703;38I,38RI
17954;Geary Blvd & Fillmore St/Japantown;3778438;-12243205;38I,38RI
17957;Townsend St & 5th St/Caltrain;3777565;-12239667;NBUSO,NOWLO
17960;Townsend St & 7th St;3777114;-12240238;19I
17961;3rd Street & Evans Ave;3774252;-12238790;15I,TBUSO
17976;Ulloa St & West Portal Ave;3774073;-12246564;48I,91I,KBUSI,LOWLI
17977;Jones St & O'Farrell St;3778574;-12241302;27O
17979;Moscow St & Geneva Ave;3771323;-12243356;54I
17980;Moscow St & Italy Ave;3771493;-12243231;54I
17981;Moscow St & France Ave;3771648;-12243114;54I
17982;Moscow St & Russia Ave;3771804;-12242996;54I
17983;Moscow St & Brazil St;3772114;-12242762;54I
17984;Moscow St & Excelsior Ave;3772272;-12242645;54I
17985;Moscow St & Avalon Ave;3772428;-12242528;54I
17992;Main St & Folsom St;3778981;-12239229;12I
17993;Essex St & Folsom St;3778623;-12239556;12O
17994;Spear St & Mission St;3779244;-12239405;12O
17995;Spear St & Folsom St;3779019;-12239122;12O
17996;Irving St & 8th Ave;3776404;-12246543;NI,NBUSI,NOWLI
17999;9th Ave & Irving St;3776331;-12246634;NO,NBUSO,NOWLO
18000;Clipper Cove Way & Treasure Island Rd;3781606;-12237098;25I
18002;Folsom St & Beale St;3778840;-12239326;12O
18003;Oakdale Ave & Toland St;3774097;-12240142;23O
18012;Lyon St & Union St;3779572;-12244696;45I
18013;Oakdale Ave & Toland St;3774097;-12240162;23I
18014;Ocean Ave & Geneva Ave / City College;3772312;-12245213;KBUSI
18015;Market St & Clayton St;3775849;-12244448;KBUSO,LOWLO
18018;Shoreline Access Road;3781670;-12237197;25I
18023;Mason St - Yacht/Girard;3780502;-12244850;30O
18024;Mason St - Tunnel Top Park;3780429;-12245417;30O
18027;Mason St - Tunnel Top Park;3780415;-12245442;30I
18028;Mason St - Yacht/Girard;3780482;-12244895;30I
18031;Irving St & 5th Ave;3776418;-12246214;NI,NBUSI,NOWLI
18032;Irving St & 6th Ave;3776424;-12246299;NO,NBUSO,NOWLO
18034;Clipper St & Douglass St;3774873;-12243843;48O
18035;Clipper St & Douglass St;3774862;-12243837;48I
18039;Ulloa St & Claremont St;3774076;-12246541;KBUSO
18040;Bayshore Blvd &L eland Ave;3771130;-12240368;8O,91O,8BXO
18045;20th St & Missouri St;3775995;-12239641;55O
18046;20th St & Pennsylvania Ave;3776015;-12239353;55O
18047;7th St & Market St;3778072;-12241274;27I
18048;Leavenworth St & Turk St;3778269;-12241397;27I
18049;Jones St & Ellis St;3778481;-12241283;27O
18050;Jones St & Turk St;3778296;-12241246;27O
18051;Jerrold Ave & Donahue St;3772819;-12237081;15I,15O
18052;Kirkwood Ave & Earl St;3772866;-12237309;15I,15O
18053;Ingalls St & LaSalle Ave;3773063;-12238139;15O
18054;Ingalls St & Oakdale Ave;3773043;-12238291;15O
18056;Ingalls St & Oakdale Ave;3773029;-12238289;15I
18057;Ingalls St & LaSalle Ave;3773054;-12238153;15I
18058;Ingalls St & Kiska Rd;3773104;-12237956;15I
18059;Church St & Market St;3776729;-12242905;22O,JO
18061;Duboce Ave & Church St;3776937;-12242935;NBUSI
18062;Market St & Church St;3776728;-12242910;KBUSI,LOWLI
18064;20th St & Missouri St;3776009;-12239617;55I
18066;Ingalls St & Palou Ave;3772988;-12238345;15O
18067;Clipper St & Grand View Ave;3774829;-12244245;48O
18080;San Jose Ave & Geneva Ave;3772102;-12244651;714O
18081;Cortland Ave & Bayshore Blvd;3773968;-12240777;24I
18088;South Van Ness Ave & Market St;3777510;-12241924;49I,90I
18089;Van Ness Ave & McAllister St;3778004;-12242022;49I,90I
18090;Van Ness Ave & Eddy St;3778285;-12242078;49I,90I
18091;Van Ness Ave & Geary Blvd;3778565;-12242137;49I,90I
18092;Van Ness Ave & Bush St;3778845;-12242192;49I,90I
18093;Van Ness Ave & Clay St;3779213;-12242266;49I,90I
18094;Van Ness Ave & Pacific St;3779478;-12242320;49I,90I
18095;Van Ness Ave & Vallejo St;3779680;-12242360;49I,90I
18096;Van Ness Ave & Union St;3779851;-12242396;49I,90I
18097;Van Ness Ave & Union St;3779858;-12242404;49O,90O
18098;Van Ness Ave & Vallejo St;3779672;-12242366;49O,90O
18099;Van Ness Ave & Jackson St;3779396;-12242310;49O,90O
18100;Van Ness Ave & Sacramento St;3779131;-12242257;49O,90O
18101;Van Ness Ave & Sutter St;3778757;-12242178;49O,90O
18102;Van Ness Ave & O'Farrell St;3778478;-12242121;49O,90O
18103;Van Ness Ave & Eddy St;3778292;-12242086;49O,90O
18104;Van Ness Ave & McAllister St;3778010;-12242030;49O,90O
18105;Van Ness Ave & Market St;3777517;-12241931;49O,90O
18106;Hudson Ave & Newhall St;3774005;-12238813;15I
18109;Townsend St & Lusk St/Caltrain;3777788;-12239391;30O
18110;Townsend St & Lusk St/Caltrain;3777800;-12239375;45O
18116;Stockton St & Washington St/Chinatown;3779486;-12240801;30O,45O,91I
18117;Stockton St & Washington St;3779488;-12240804;TBUSO
18118;Pacific Ave & Powell St;3779662;-12240937;TBUSI
18121;Seven Seas Ave & Bruton St;3781977;-12237134;25I
18122;Seven Seas Ave & Bruton St;3781910;-12237109;25I
18133;22nd St & Illinois St;3775796;-12238752;48I
18134;23rd St & 3rd St;3775548;-12238781;48I
18135;25th Ave & California St;3778361;-12248508;29O
18136;Ulloa St & 14th Ave;3774150;-12246997;LO
18137;Ulloa St & 14th Ave;3774136;-12247021;LI
18147;Hudson Ave & Cashmere St;3773565;-12238335;15I
18149;Seven Seas Ave & Johnson St;3782196;-12237298;25I
18151;Mason St - Sports Basement;3780368;-12245887;30O
18152;Mason St - Sports Basement;3780356;-12245897;30I
18153;Crissy Field Terminal;3780278;-12246155;30I
18154;Clay St & Davis St;3779528;-12239785;12O
18155;Church St & 26th St;3774842;-12242706;JI
18156;Church St & 26th St;3774860;-12242726;JO
18157;Church St & 28th St;3774522;-12242674;JI
18158;Church St & 28th St;3774540;-12242696;JO
18159;Sunset Blvd & Rivera St;3774584;-12249481;29O
18160;Sunnyvale Ave & W.Access RD;3771359;-12242215;9I,9RI
18161;Brookdale Ave & Blythdale Ave;3771133;-12242229;9I,9RI
18162;Brookdale Ave & Blythdale Ave;3771130;-12242223;9O,9RO
18163;Western Access Road & Sunnyvale Ave;3771346;-12242191;9O,9RO
18164;Clayton St & Deming St;3776030;-12244630;33I
18165;11th St & Market St;3777514;-12241801;9I,9RI
18175;Buckingham Ave & 19th Ave;3772574;-12247537;58O"""

PICK_RADIUS_M = 600
PICK_MAX = 60

def _pick(config, n):
    """The stop picked in settings as (route, stop code, stop name), or None."""
    raw = config.get("pick%d" % n) or ""
    if raw.startswith("{"):
        raw = json.decode(raw).get("value", "") or ""
    parts = raw.split("|")
    if len(parts) != 3 or not parts[0] or not parts[1]:
        return None
    return parts

def _near_options(location, config, n):
    loc = json.decode(location)
    lat = float(loc.get("lat", "0"))
    lng = float(loc.get("lng", "0"))
    found = []
    for row in STOP_DATA.split("\n"):
        p = row.split(";")
        if len(p) != 5:
            continue
        dy = (float(p[2]) / 100000 - lat) * 111000
        dx = (float(p[3]) / 100000 - lng) * 88000
        d2 = dy * dy + dx * dx
        if d2 <= PICK_RADIUS_M * PICK_RADIUS_M:
            found.append((d2, p))
    found = sorted(found, key = lambda f: f[0])

    options = [schema.Option(display = "Choose a stop from this list", value = "none")]
    for f in found:
        p = f[1]
        walk = max(1, int(math.sqrt(f[0]) / 80 + 0.5))
        for rd in p[4].split(","):
            route, d = rd[:-1], rd[-1:]
            if route.endswith("BUS"):
                continue  # temporary rail-replacement shuttles
            word = "inbound" if d == "I" else "outbound"
            options.append(schema.Option(
                display = "%s (%s) - %s %s, %d min walk" % (p[1], p[0], route, word, walk),
                value = "%s|%s|%s" % (route, p[0], p[1]),
            ))
        if len(options) > PICK_MAX:
            break

    # Keep the stop that's already picked even if it isn't near this location,
    # so opening settings elsewhere doesn't silently drop it.
    cur = config.get("pick%d" % n) or ""
    if cur.startswith("{"):
        c = json.decode(cur)
        if c.get("value") and c.get("value") not in [o.value for o in options]:
            options.insert(1, schema.Option(display = c.get("display", c["value"]), value = c["value"]))
    return options

def stops_near1(location, config):
    return _near_options(location, config, 1)

def stops_near2(location, config):
    return _near_options(location, config, 2)

def main(config):
    api_key = (config.get("api_key") or "").strip()
    demo = config.get("demo") or ""
    now = time.now()
    kids = [render.Box(width = 64, height = 32)]
    opts = {
        "text": config.get("badge_text") or "white",
        "edge": config.get("plate_edge") or "light",
        "dir": config.get("direction_style") or "words",
    }
    layout = config.get("layout") or "classic"
    top_line = config.get("top_line") or "stop"
    show_dest = config.bool("show_dest", True)
    dest_style = config.get("dest_style") or "area"

    square = is_square()
    if square:
        kids = [render.Box(width = 64, height = 64)]

    for n in [1, 2]:
        # A stop picked in settings, else the line and stop code saved by the older Muni Departures app.
        route = (config.get("route_filter_%d" % n) or "").strip().upper()
        stop = (config.get("stop_code_%d" % n) or "").strip()
        picked = _pick(config, n)
        if picked:
            route, stop = picked[0].upper(), picked[1]
        if demo:
            route = "N" if n == 1 else "38R"
        rail = RAIL.get(route)
        color = (config.get("color%d" % n) or (rail[1] if rail else DEFAULT_COLORS[n - 1])).strip()
        if rail and color.upper() == DEFAULT_COLORS[n - 1].upper():
            color = rail[1]  # train lines get Muni's color unless you chose your own
        name = rail[0] if rail else ""

        message = None
        if demo:
            buses = _demo(n, now)
            if demo == "leave" and n == 2:
                buses = [(now.unix + s, "OUT", "", "Ocean Beach", "Geary Blvd & Masonic Ave", "38R") for s in [40, 900]]
        elif not stop:
            buses = []
            message = "PICK A STOP"
        elif not api_key:
            buses = []
            message = "ADD KEY"
        else:
            buses = _fetch(api_key, stop, route)
            if buses == None:
                buses = []
                message = "NO DATA"

        # Plain arrival times at the stop (no walk time); minutes are recomputed on every redraw.
        catchable = [b for b in buses if b[0] - now.unix >= 0]
        if not message and not catchable:
            message = "NONE SOON"

        direction = catchable[0][1] if catchable else (buses[0][1] if buses else "")
        if not route and buses:
            route = buses[0][5]  # no line chosen: show whichever line comes next
        if not name:
            name = (buses[0][2] if buses else "") or route
            for sep in ["-", "/", " "]:
                i = name.find(sep)
                if i > 0:
                    name = name[:i]
            name = name.upper()

        # Top line: the stop ("DUBOCE/CHURCH") or the line ("JUDAH"), then optionally where it's headed:
        # "DUBOCE/CHURCH INBOUND TO DOWNTOWN" (or "... TO ..." when arrows show the direction).
        lead = catchable[0] if catchable else (buses[0] if buses else None)
        if top_line == "line":
            name = (config.get("name%d" % n) or "").strip().upper() or ROUTE_NAMES.get(route, name)
        elif lead and lead[4]:
            name = _sign(lead[4])
        dest_text = ""
        if show_dest and lead:
            dest = (config.get("area%d" % n) or "").strip().upper()
            if not dest and lead[3]:
                dest = _area(lead[3]) if dest_style == "area" else _sign(lead[3])
            words = {"IN": "INBOUND", "OUT": "OUTBOUND"}.get(lead[1], "") if opts["dir"] == "words" else ""
            if dest:
                dest_text = "%s TO %s" % (words, dest) if words else "TO %s" % dest
            elif words:
                dest_text = words
            if dest_text and not square:
                name += " " + dest_text

        times = [str(min(99, (b[0] - now.unix) // 60)) for b in catchable[:SHOWN]]
        leave_now = bool(catchable) and (catchable[0][0] - now.unix) < 60  # blink when it's arriving
        if square:
            y = 32 * (n - 1) + 3
            if layout == "stacked":
                kids += _band_stacked(y - 1, route, name, color, direction, times, message, leave_now, opts)
                if dest_text and not message:
                    kids.append(_dest_row(y + 18, dest_text, STACK_X))
            else:
                kids += _band(y, route, name, color, direction, times, message, leave_now, opts)
                if dest_text and not message:
                    kids.append(_dest_row(y + 17, dest_text, TEXT_X))
        elif layout == "stacked":
            kids += _band_stacked(16 * (n - 1), route, name, color, direction, times, message, leave_now, opts)
        else:
            kids += _band(TOP + 17 * (n - 1), route, name, color, direction, times, message, leave_now, opts)

    return render.Root(
        delay = 50,
        max_age = 120,
        child = render.Stack(children = kids),
    )

def edge_options(layout):
    """Badge edge only matters for the Classic layout's big badges, so only offer it there."""
    if layout == "stacked":
        return schema.Schema(version = "1", fields = [])
    return schema.Schema(version = "1", fields = [
        schema.Dropdown(
            id = "plate_edge",
            name = "Badge edge",
            desc = "Edge around each route badge",
            icon = "square",
            default = "light",
            options = [
                schema.Option(display = "Lighter shade", value = "light"),
                schema.Option(display = "White", value = "white"),
                schema.Option(display = "None", value = "none"),
            ],
        ),
    ])

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(id = "api_key", name = "511.org API key", desc = "Free key from 511.org/open-data/token", icon = "key", secret = True),
            schema.Dropdown(
                id = "layout",
                name = "Layout",
                desc = "Classic: big route badges, like the original app. Stacked: big times.",
                icon = "tableCells",
                default = "classic",
                options = [
                    schema.Option(display = "Classic", value = "classic"),
                    schema.Option(display = "Stacked", value = "stacked"),
                ],
            ),
            schema.Generated(id = "edge_options", source = "layout", handler = edge_options),
            schema.Dropdown(
                id = "direction_style",
                name = "Direction",
                desc = "Show inbound/outbound as words or arrows",
                icon = "arrowsLeftRight",
                default = "words",
                options = [
                    schema.Option(display = "IN / OUT", value = "words"),
                    schema.Option(display = "Arrows", value = "arrows"),
                ],
            ),
            schema.Dropdown(
                id = "top_line",
                name = "Top line",
                desc = "The stop (CHURCH/DUBOCE) or the line's name (JUDAH)",
                icon = "signHanging",
                default = "stop",
                options = [
                    schema.Option(display = "Stop name", value = "stop"),
                    schema.Option(display = "Line name", value = "line"),
                ],
            ),
            schema.Toggle(id = "show_dest", name = "Show where it's headed", desc = "Adds where it's going, like INBOUND TO DOWNTOWN", icon = "locationArrow", default = True),
            schema.Dropdown(
                id = "dest_style",
                name = "Headed to",
                desc = "A neighborhood, or the bus's last stop",
                icon = "mapLocationDot",
                default = "area",
                options = [
                    schema.Option(display = "Neighborhood", value = "area"),
                    schema.Option(display = "Last stop", value = "stop"),
                ],
            ),
            schema.Dropdown(
                id = "badge_text",
                name = "Route badge text",
                desc = "Color of the number or letter on each route badge",
                icon = "font",
                default = "white",
                options = [
                    schema.Option(display = "White", value = "white"),
                    schema.Option(display = "Dark", value = "dark"),
                ],
            ),
            schema.LocationBased(id = "pick1", name = "Line 1: find a stop", desc = "Search an address or intersection, then pick the stop and line", icon = "locationDot", handler = stops_near1),
            schema.Text(id = "name1", name = "Line 1: name", desc = "Optional; shown when Top line is Line name. Blank = Muni's name", icon = "font", default = ""),
            schema.Text(id = "area1", name = "Line 1: headed to", desc = "Optional; blank = the neighborhood the bus ends in", icon = "locationDot", default = ""),
            schema.Text(id = "color1", name = "Line 1: color", desc = "Hex color; blank = automatic (train lines use Muni's colors)", icon = "palette", default = DEFAULT_COLORS[0]),
            schema.LocationBased(id = "pick2", name = "Line 2: find a stop", desc = "Search an address or intersection, then pick the stop and line", icon = "locationDot", handler = stops_near2),
            schema.Text(id = "name2", name = "Line 2: name", desc = "Optional; shown when Top line is Line name. Blank = Muni's name", icon = "font", default = ""),
            schema.Text(id = "area2", name = "Line 2: headed to", desc = "Optional; blank = the neighborhood the bus ends in", icon = "locationDot", default = ""),
            schema.Text(id = "color2", name = "Line 2: color", desc = "Hex color; blank = automatic (train lines use Muni's colors)", icon = "palette", default = DEFAULT_COLORS[1]),
        ],
    )
