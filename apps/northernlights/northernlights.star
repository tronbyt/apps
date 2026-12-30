"""
Applet: Northern Lights
Summary: Northern Lights Data
Description: Displays the current Northern Lights data from the NOAA including the KP index, wind speed, Bz, and a brief summary of the most recent NOAA notifications. This data will show you the current space weather conditions for aurora level estimates.
Author: @objectivelabs
"""

load("http.star", "http")
load("images/northern_lights_icon_20px.png", NORTHERN_LIGHTS_ICON_20PX_ASSET = "file")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

# NOAA may reject anonymous clients; identify this community applet.
NOAA_HEADERS = {
    "User-Agent": "TidbytCommunity-NorthernLights/2 (+https://github.com/tidbyt/community)",
    "Accept": "application/json",
}

NORTHERN_LIGHTS_ICON_20PX = NORTHERN_LIGHTS_ICON_20PX_ASSET.readall()

#Noaa data APi urls
kp_url = "https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"
windspeed_url = "https://services.swpc.noaa.gov/products/summary/solar-wind-speed.json"
bz_url = "https://services.swpc.noaa.gov/products/summary/solar-wind-mag-field.json"
alerts_url = "https://services.swpc.noaa.gov/products/alerts.json"

# When to show the app. "Always" is the default.
SHOW_ALWAYS = "always"
SHOW_ALERTS = "alerts"
SHOW_STORMS = "storms"

# NOAA calls it a storm (G1) from Kp 5 up.
STORM_K_INDEX = 5

# An ALERT covers a 3-hour K-index period and carries no end time.
ALERT_HOURS = 3

MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

def fetch_json(url):
    """GET JSON from NOAA; returns None on failure (no fail() so the app still renders)."""
    resp = http.get(url, headers = NOAA_HEADERS, ttl_seconds = 300)
    if resp.status_code != 200:
        print("Request failed ", resp.status_code, " for ", url)
        return None
    return resp.json()

def latest_kp(data):
    """NOAA switched from table rows [[time, kp, ...], ...] to list of objects with Kp key."""
    if data == None or type(data) != "list" or len(data) < 1:
        return None
    row = data[len(data) - 1]
    if type(row) == "dict":
        v = row.get("Kp")
        if v != None:
            return v
    if type(row) == "list" and len(row) > 1:
        return row[1]
    return None

def latest_wind(data):
    """Wind product is now a list of objects with proton_speed; legacy was {WindSpeed: ...}."""
    if data == None:
        return None
    if type(data) == "dict":
        v = data.get("WindSpeed")
        if v != None:
            return v
    if type(data) == "list" and len(data) > 0:
        row = data[len(data) - 1]
        if type(row) == "dict":
            for key in ["proton_speed", "WindSpeed", "speed"]:
                v = row.get(key)
                if v != None:
                    return v
    return None

def latest_bz_nt(data):
    """Bz is now bz_gsm on the latest list row; legacy was top-level Bz."""
    if data == None:
        return None
    if type(data) == "dict":
        v = data.get("Bz")
        if v == None:
            v = data.get("bz_gsm")
        if v != None:
            return v
    if type(data) == "list" and len(data) > 0:
        row = data[len(data) - 1]
        if type(row) == "dict":
            for key in ["bz_gsm", "Bz"]:
                v = row.get(key)
                if v != None:
                    return v
    return None

def fmt_val(v):
    if v == None:
        return "--"
    return str(v)

def is_geomagnetic_alert(alert):
    """Northern Lights cares about geomagnetic storm and K-index products only."""
    return "Geomagnetic" in alert or "K-index" in alert or "K-Index" in alert

def k_index_level(alert):
    for marker in ["K-index of ", "K-Index of "]:
        idx = alert.find(marker)
        if idx == -1:
            continue
        rest = alert[idx + len(marker):]
        digits = ""
        for i in range(len(rest)):
            ch = rest[i]
            if ch >= "0" and ch <= "9":
                digits += ch
            else:
                break
        if digits:
            return "K" + digits
    return None

def is_number(s):
    return s != "" and s.isdigit()

def parse_noaa_time(s):
    """Parse "2026 Dec 30 1802 UTC"; returns None rather than failing on anything else."""
    parts = s.split()
    if len(parts) < 4 or parts[1] not in MONTHS:
        return None
    if not (is_number(parts[0]) and is_number(parts[2]) and is_number(parts[3]) and len(parts[3]) == 4):
        return None
    return time.time(
        year = int(parts[0]),
        month = MONTHS.index(parts[1]) + 1,
        day = int(parts[2]),
        hour = int(parts[3][:2]),
        minute = int(parts[3][2:]),
        location = "UTC",
    )

def field_time(alert, labels):
    """Time from the first "Label: 2026 Dec 30 1802 UTC" line that matches a label."""
    for line in alert.replace("\r", "\n").split("\n"):
        line = line.strip()
        for label in labels:
            if line.startswith(label):
                return parse_noaa_time(line[len(label):])
    return None

def watch_end(alert, issued):
    """End of the last day a WATCH forecasts at G1 or above ("Dec 30:  G1 (Minor)")."""
    words = alert.split()
    end = None
    for i in range(len(words) - 2):
        day = words[i + 1]
        if words[i] not in MONTHS or not day.endswith(":") or not is_number(day[:-1]):
            continue
        if not words[i + 2].startswith("G"):
            continue
        month = MONTHS.index(words[i]) + 1
        year = issued.year
        if month < issued.month:
            year += 1  # Issued in December for January.
        end = time.time(year = year, month = month, day = int(day[:-1]), location = "UTC") + time.parse_duration("24h")
    return end

def is_active(alert, event_type, now):
    """NOAA's feed holds about a month of messages, so check this one is still in effect."""
    issued = field_time(alert, ["Issue Time: "])
    if issued == None:
        return False
    if event_type == "WARNING":
        end = field_time(alert, ["Now Valid Until: ", "Valid To: "])
    elif event_type == "WATCH":
        end = watch_end(alert, issued)
    else:
        end = issued + time.parse_duration("%dh" % ALERT_HOURS)
    return end != None and now < end

def is_storm(alert, event_type):
    """A storm under way or expected now. A WATCH is only a forecast for the coming days."""
    level = k_index_level(alert)
    return event_type != "WATCH" and level != None and int(level[1:]) >= STORM_K_INDEX

# Parse one NOAA message into a short marquee line, or "" when it is not a geomagnetic alert.
def parse_alert_message(alert):
    if not is_geomagnetic_alert(alert):
        return ""

    lines = alert.replace("\r", "\n").split("\n")
    event_type = None
    predicted_level = None

    for line in lines:
        line = line.strip()
        if not line:
            continue

        # Use the headline, not a later "Active Warning" line.
        if event_type == None:
            if line.startswith("EXTENDED WARNING") or line.startswith("WARNING"):
                event_type = "WARNING"
            elif line.startswith("WATCH"):
                event_type = "WATCH"
            elif line.startswith("ALERT") or line.startswith("CONTINUED ALERT"):
                event_type = "ALERT"
            elif "CANCEL" in line:
                return ""

        if line.startswith("NOAA Scale: "):
            predicted_level = line[len("NOAA Scale: "):].strip()

        if event_type == "WATCH" and "WATCH:" in line:
            idx = line.find("Geomagnetic Storm Category ")
            if idx != -1:
                start = idx + len("Geomagnetic Storm Category ")
                end = line.find(" Predicted", start)
                if end != -1:
                    predicted_level = line[start:end].strip()
                else:
                    predicted_level = line[start:].strip()

    if event_type == None:
        return ""

    if predicted_level == None or predicted_level == "" or predicted_level == "None":
        predicted_level = k_index_level(alert)

    if predicted_level == None or predicted_level == "" or predicted_level == "None":
        return event_type + ": Geomagnetic activity"

    # A Marquee only scrolls text wider than the panel, so spell the notice out.
    # Keep it under about 47 characters to finish within the 15-second limit.
    if predicted_level in ["K1", "K2", "K3", "K4"]:
        return event_type + ": " + predicted_level + " geomagnetic activity"
    return event_type + ": " + predicted_level + " geomagnetic storm"

def latest_geomagnetic_alert(alert_data, now, storms_only = False):
    """Newest geomagnetic notice still in effect. Empty string means there is none."""
    if alert_data == None or type(alert_data) != "list":
        return ""
    seen = []
    for entry in alert_data:
        if type(entry) != "dict":
            continue
        msg = entry.get("message", "")
        if not msg or type(msg) != "string" or not is_geomagnetic_alert(msg):
            continue

        # Newest first: a later message extends, replaces, or cancels earlier ones
        # of its product. A new WATCH replaces every earlier WATCH.
        product = "WATCH" if "WATCH: " in msg else entry.get("product_id")
        if product in seen:
            continue
        seen.append(product)

        summary = parse_alert_message(msg)
        if not summary:
            continue
        event_type = summary.split(":")[0]
        if not is_active(msg, event_type, now):
            continue
        if storms_only and not is_storm(msg, event_type):
            continue
        return summary
    return ""

# Main function to fetch data and render the UI
def is_square():
    """True on a 64x64 panel.

    Panels are told apart by SHAPE, never by size: the 128x64 wide panel is
    also 64 tall.
    """
    w, h = canvas.size()
    return h == w

def main(config):
    show = config.get("show", SHOW_ALWAYS)
    alert_text = latest_geomagnetic_alert(fetch_json(alerts_url), time.now(), show == SHOW_STORMS)
    if alert_text:
        print("Alert value: ", alert_text)
    elif show != SHOW_ALWAYS:
        return []

    kp_data = fetch_json(kp_url)
    kp = latest_kp(kp_data)
    if kp != None:
        print("Kp: ", kp)

    windspeed_data = fetch_json(windspeed_url)
    windspeed = latest_wind(windspeed_data)
    if windspeed != None:
        print("WindSpeed: ", windspeed)

    bz_data = fetch_json(bz_url)
    bz = latest_bz_nt(bz_data)
    if bz != None:
        print("Bz: ", bz)

    # Marquee only for a geomagnetic ALERT / WARNING / WATCH. No scroller when there is none.
    column_children = [
        # First Row with just the logo
        render.Row(
            main_align = "center",
            children = [
                render.Image(src = NORTHERN_LIGHTS_ICON_20PX, width = 64, height = 8),
            ],
        ),
        # Second Row with three columns for KP, Wind, Bz
        render.Row(
            main_align = "space_between",
            children = [
                render.Column(
                    cross_align = "center",
                    children = [
                        render.Text(content = "  Kp  ", color = "#ffffff"),
                        render.Text(content = fmt_val(kp), color = "#3abe3e"),
                    ],
                ),
                render.Column(
                    cross_align = "center",
                    children = [
                        render.Text(content = " Wind ", color = "#ffffff"),
                        render.Text(content = fmt_val(windspeed), color = "#3abe3e"),
                    ],
                ),
                render.Column(
                    cross_align = "center",
                    children = [
                        render.Text(content = "  Bz  ", color = "#ffffff"),
                        render.Text(content = fmt_val(bz), color = "#3abe3e"),
                    ],
                ),
            ],
        ),
    ]
    if alert_text:
        column_children.append(
            render.Marquee(
                width = 64,
                child = render.Text(alert_text, color = "#fff"),
            ),
        )

    # The three bands total 32 rows. On a square panel they are spread down
    # the panel rather than stacked against the top edge above a black half.
    if is_square():
        return render.Root(
            child = render.Column(
                expanded = True,
                main_align = "space_evenly",
                children = column_children,
            ),
        )

    return render.Root(
        child = render.Column(children = column_children),
    )

# Define the schema for the applet
def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "show",
                name = "Show app",
                desc = "Always show the app, or hide it until there is a geomagnetic alert or storm.",
                icon = "eye",
                default = SHOW_ALWAYS,
                options = [
                    schema.Option(display = "Always", value = SHOW_ALWAYS),
                    schema.Option(display = "Only during alerts, warnings and watches", value = SHOW_ALERTS),
                    schema.Option(display = "Only during storms (Kp 5+)", value = SHOW_STORMS),
                ],
            ),
        ],
    )
