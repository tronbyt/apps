"""
Applet: Google Health
Summary: Fitbit and Pixel Watch stats
Description: Shows your steps, sleep, heart and weight from the Google Health API, for Fitbit and Pixel Watch.
Author: ivanovart
"""

load("http.star", "http")
load("humanize.star", "humanize")
load("images/bolt.png", BOLT_ICON = "file")
load("images/flame.png", FLAME_ICON = "file")
load("images/heart.png", HEART_ICON = "file")
load("images/moon.png", MOON_ICON = "file")
load("images/pin.png", PIN_ICON = "file")
load("images/scale.png", SCALE_ICON = "file")
load("images/steps.png", STEPS_ICON = "file")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

API_BASE = "https://health.googleapis.com/v4/users/me/dataTypes/"
AUTH_ENDPOINT = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token"
SCOPES = [
    "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
    "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
    "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
]

TODAY_TTL = 300
DAILY_TTL = 1800

VIEWS = ["today", "sleep", "heart", "weight"]

# Fitbit-like palette.
TEAL = "#00B0B9"
TEAL_DIM = "#123B3E"
WHITE = "#FFFFFF"
GREY = "#8A8A8A"
DIM = "#1C1C1C"
HEART_COLOR = "#F0506E"
HEART_FILL = "#4A1A25"
TEAL_FILL = "#0A4A4E"
GOOD_COLOR = "#5FD38D"
BAD_COLOR = "#F0506E"
STAGE_ROWS = {
    "AWAKE": 0,
    "RESTLESS": 1,
    "REM": 1,
    "ASLEEP": 2,
    "LIGHT": 2,
    "DEEP": 3,
}
STAGE_COLORS = {
    "AWAKE": "#FF8A7A",
    "RESTLESS": "#7FD3FF",
    "REM": "#7FD3FF",
    "ASLEEP": "#3C8DFF",
    "LIGHT": "#3C8DFF",
    "DEEP": "#3A3FC8",
}

WIDTH, HEIGHT = canvas.size()
S = 2 if canvas.is2x() else 1
BIG_FONT = "terminus-16" if S == 2 else "tb-8"
SMALL_FONT = "terminus-12" if S == 2 else "tom-thumb"
ICON = 7 * S

def main(config):
    tz = config.get("$tz", "UTC")
    now = time.now().in_location(tz)
    view = config.get("view", "today")
    if view == "rotate":
        view = VIEWS[(now.unix // 60) % len(VIEWS)]

    metric = config.get("units", "metric") == "metric"
    if config.bool("demo"):
        data = demo_data(view, now)
    else:
        token = config.get("google_auth")
        if not token:
            return message(TEAL, STEPS_ICON, "Sign in to Google in the app settings")
        data = fetch(view, token, now, config)
        if type(data) == "string":
            if data == "":
                return []
            return message(GREY, STEPS_ICON, data)

    if view == "sleep":
        return sleep_view(data, tz)
    if view == "heart":
        return heart_view(data)
    if view == "weight":
        return weight_view(data, metric)
    return today_view(data, metric, int_or(config.get("step_goal"), 10000))

# --- Data ---

def fetch(view, token, now, config):
    """Returns the view's data, or a string: an error to show, or "" to skip this render."""
    if view == "sleep":
        return fetch_sleep(token, now)
    if view == "heart":
        return fetch_heart(token, now)
    if view == "weight":
        return fetch_weight(token, now, int_or(config.get("weight_days"), 90))
    return fetch_today(token, now)

def fetch_today(token, now):
    today = civil_date(now)
    tomorrow = civil_date(midnight(now) + time.parse_duration("26h"))
    data = {}
    for data_type, field in [
        ("steps", "steps"),
        ("distance", "distance"),
        ("active-zone-minutes", "activeZoneMinutes"),
        ("total-calories", "totalCalories"),
    ]:
        status, body = api_post(token, data_type + "/dataPoints:dailyRollUp", {
            "range": {"start": {"date": today}, "end": {"date": tomorrow}},
            "windowSizeDays": 1,
        }, TODAY_TTL)
        err = error_for(status, "activity")
        if err != None:
            if data_type == "steps":
                return err
            continue
        points = body.get("rollupDataPoints") or []
        if points:
            data[field] = points[0].get(field) or {}

    steps = data.get("steps", {})
    azm = data.get("activeZoneMinutes", {})
    return {
        "steps": int_or(steps.get("countSum"), 0) if steps else None,
        "distance_mm": int_or(data.get("distance", {}).get("millimetersSum"), -1),
        "azm": sum_fields(azm, ["sumInFatBurnHeartZone", "sumInCardioHeartZone", "sumInPeakHeartZone"]) if azm else -1,
        "kcal": int(data.get("totalCalories", {}).get("kcalSum", -1)),
    }

def fetch_sleep(token, now):
    since = (now - time.parse_duration("36h")).in_location("UTC").format("2006-01-02T15:04:05Z")
    status, body = api_get(token, "sleep/dataPoints", {
        "filter": 'sleep.interval.end_time >= "%s"' % since,
        "pageSize": "10",
    }, DAILY_TTL)
    err = error_for(status, "sleep")
    if err != None:
        return err

    best = None
    best_minutes = -1
    for point in body.get("dataPoints") or []:
        sleep = point.get("sleep")
        if not sleep:
            continue
        minutes = int_or((sleep.get("summary") or {}).get("minutesAsleep"), 0)
        if minutes > best_minutes:
            best = sleep
            best_minutes = minutes
    if best == None:
        return {}

    stages = []
    for stage in best.get("stages") or []:
        stages.append({
            "type": stage.get("type"),
            "start": time.parse_time(stage["startTime"]).unix,
            "end": time.parse_time(stage["endTime"]).unix,
        })
    interval = best.get("interval") or {}
    return {
        "minutes": best_minutes,
        "start": time.parse_time(interval["startTime"]).unix if interval.get("startTime") else None,
        "end": time.parse_time(interval["endTime"]).unix if interval.get("endTime") else None,
        "stages": stages,
    }

def fetch_heart(token, now):
    since = civil_string(now - time.parse_duration("%dh" % (30 * 24)))
    status, body = api_get(token, "daily-resting-heart-rate/dataPoints", {
        "filter": 'daily_resting_heart_rate.date >= "%s"' % since,
    }, DAILY_TTL)
    err = error_for(status, "heart")
    if err != None:
        return err
    resting = []
    for point in body.get("dataPoints") or []:
        value = point.get("dailyRestingHeartRate")
        if value and value.get("beatsPerMinute"):
            resting.append((date_key(value["date"]), int_or(value["beatsPerMinute"], 0)))

    hrv = None
    status, body = api_get(token, "daily-heart-rate-variability/dataPoints", {
        "filter": 'daily_heart_rate_variability.date >= "%s"' % civil_string(now - time.parse_duration("72h")),
    }, DAILY_TTL)
    if status == 200:
        latest = ""
        for point in body.get("dataPoints") or []:
            value = point.get("dailyHeartRateVariability") or {}
            ms = value.get("averageHeartRateVariabilityMilliseconds")
            if ms != None and date_key(value["date"]) > latest:
                latest = date_key(value["date"])
                hrv = int(ms + 0.5)

    return {"resting": sorted(resting), "hrv": hrv}

def fetch_weight(token, now, days):
    since = (now - time.parse_duration("%dh" % (days * 24))).in_location("UTC").format("2006-01-02T15:04:05Z")
    status, body = api_get(token, "weight/dataPoints", {
        "filter": 'weight.sample_time.physical_time >= "%s"' % since,
    }, DAILY_TTL)
    err = error_for(status, "weight")
    if err != None:
        return err
    weights = []
    for point in body.get("dataPoints") or []:
        value = point.get("weight") or {}
        sample = (value.get("sampleTime") or {}).get("physicalTime")
        if value.get("weightGrams") and sample:
            weights.append((time.parse_time(sample).unix, value["weightGrams"]))
    return {"weights": sorted(weights)}

def api_get(token, path, params, ttl):
    resp = http.get(API_BASE + path, params = params, headers = auth_headers(token), ttl_seconds = ttl)
    return resp.status_code, (resp.json() if resp.status_code == 200 else {})

def api_post(token, path, body, ttl):
    resp = http.post(API_BASE + path, json_body = body, headers = auth_headers(token), ttl_seconds = ttl)
    return resp.status_code, (resp.json() if resp.status_code == 200 else {})

def auth_headers(token):
    return {"Authorization": "Bearer " + token, "Accept": "application/json"}

def error_for(status, what):
    if status == 200:
        return None
    if status == 401:
        return "Sign in to Google again in the app settings"
    if status == 403:
        return "No access to %s data. Sign in again and allow it." % what
    print("Google Health API returned %d for %s" % (status, what))

    # Rate limits and server errors are usually temporary: skip this render.
    return ""

# --- Views ---

def today_view(data, metric, goal):
    steps = data.get("steps")
    progress = 0.0
    if steps and goal > 0:
        progress = min(steps / goal, 1.0)
    percent = int(steps * 100 / goal) if steps and goal > 0 else 0

    ring_size = HEIGHT - 4 * S
    track = TEAL_DIM
    ring = render.Stack(children = [
        render.PieChart(
            colors = [TEAL, track] if progress < 1.0 else [TEAL, TEAL],
            weights = [progress, 1.0 - progress] if progress < 1.0 else [1, 0],
            diameter = ring_size,
        ),
        render.Padding(
            pad = 3 * S,
            child = render.Circle(
                color = "#000000",
                diameter = ring_size - 6 * S,
                child = render.Text("%d%%" % percent, font = SMALL_FONT, color = TEAL),
            ),
        ),
    ])

    distance = "--"
    if data["distance_mm"] >= 0:
        if metric:
            distance = "%skm" % one_decimal(data["distance_mm"] / 1000000.0)
        else:
            distance = "%smi" % one_decimal(data["distance_mm"] / 1609344.0)

    stats = render.Column(
        expanded = True,
        main_align = "space_evenly",
        children = [
            render.Text(humanize.comma(steps) if steps != None else "--", font = BIG_FONT, color = WHITE),
            stat_row(BOLT_ICON, str(data["azm"]) if data["azm"] >= 0 else "--"),
            stat_row(FLAME_ICON, humanize.comma(data["kcal"]) if data["kcal"] >= 0 else "--"),
            stat_row(PIN_ICON, distance),
        ],
    )

    return render.Root(child = render.Padding(
        pad = (S, 2 * S, 0, 0),
        child = render.Row(
            expanded = True,
            children = [ring, render.Box(width = 3 * S, height = 1), stats],
        ),
    ))

def stat_row(icon, text):
    return render.Row(
        cross_align = "center",
        children = [
            render.Image(src = icon.readall(), width = ICON, height = ICON),
            render.Box(width = 2 * S, height = 1),
            render.Text(text, font = SMALL_FONT, color = WHITE),
        ],
    )

def sleep_view(data, tz):
    if not data.get("minutes"):
        return message(GREY, MOON_ICON, "No sleep in the last day")

    minutes = data["minutes"]
    wake = ""
    if data.get("end"):
        wake = time.from_timestamp(data["end"]).in_location(tz).format("15:04")
    header = render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(cross_align = "center", children = [
                render.Image(src = MOON_ICON.readall(), width = ICON, height = ICON),
                render.Box(width = 2 * S, height = 1),
                render.Text("%dh%sm" % (minutes // 60, pad(minutes % 60, 2)), font = BIG_FONT, color = WHITE),
            ]),
            render.Text(wake, font = SMALL_FONT, color = GREY),
        ],
    )
    return render.Root(child = render.Column(children = [
        render.Box(height = 9 * S, child = header),
        hypnogram(data, WIDTH, HEIGHT - 9 * S),
    ]))

def hypnogram(data, width, height):
    """Draws sleep stages Fitbit-style: one row per stage, awake at the top."""
    stages = data.get("stages") or []
    row_h = 5 * S
    gap = (height - 4 * row_h) // 3
    children = []
    for row in range(4):
        children.append(render.Padding(
            pad = (0, row * (row_h + gap) + row_h // 2, 0, 0),
            child = render.Box(width = width, height = S, color = DIM),
        ))
    if not stages:
        return render.Stack(children = children)

    start = data.get("start") or stages[0]["start"]
    end = data.get("end") or stages[-1]["end"]
    for stage in stages:
        start = min(start, stage["start"])
        end = max(end, stage["end"])
    span = max(end - start, 1)

    for stage in stages:
        row = STAGE_ROWS.get(stage["type"])
        if row == None:
            continue
        x0 = (stage["start"] - start) * width // span
        x1 = (stage["end"] - start) * width // span
        children.append(render.Padding(
            pad = (x0, row * (row_h + gap), 0, 0),
            child = render.Box(width = max(x1 - x0, 1), height = row_h, color = STAGE_COLORS[stage["type"]]),
        ))
    return render.Stack(children = children)

def heart_view(data):
    resting = data.get("resting") or []
    if not resting:
        return message(GREY, HEART_ICON, "No resting heart rate yet")

    header = render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(cross_align = "end", children = [
                render.Image(src = HEART_ICON.readall(), width = ICON, height = ICON),
                render.Box(width = 2 * S, height = 1),
                render.Text(str(resting[-1][1]), font = BIG_FONT, color = WHITE),
                render.Box(width = S, height = 1),
                render.Text("bpm", font = SMALL_FONT, color = GREY),
            ]),
            render.Text("HRV %d" % data["hrv"] if data.get("hrv") != None else "", font = SMALL_FONT, color = TEAL),
        ],
    )
    return chart_view(header, [v for _, v in resting], HEART_COLOR, HEART_FILL)

def weight_view(data, metric):
    weights = data.get("weights") or []
    if not weights:
        return message(GREY, SCALE_ICON, "No weigh-ins yet")

    divisor = 1000.0 if metric else 453.59237
    values = [grams / divisor for _, grams in weights]
    change = values[-1] - values[0]
    change_text = ""
    if len(values) > 1:
        change_text = ("+" if change >= 0 else "-") + one_decimal(abs(change))
    header = render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(cross_align = "end", children = [
                render.Text(one_decimal(values[-1]), font = BIG_FONT, color = TEAL),
                render.Box(width = S, height = 1),
                render.Text("kg" if metric else "lb", font = SMALL_FONT, color = GREY),
            ]),
            render.Text(change_text, font = SMALL_FONT, color = GOOD_COLOR if change <= 0 else BAD_COLOR),
        ],
    )
    return chart_view(header, values, TEAL, TEAL_FILL)

def chart_view(header, values, color, fill_color):
    plot_h = HEIGHT - 10 * S
    if len(values) < 2:
        values = values + values
    points = [(i, v) for i, v in enumerate(values)]
    low = min(values)
    high = max(values)
    pad = max((high - low) * 0.2, 1)
    return render.Root(child = render.Column(children = [
        render.Box(height = 9 * S, child = render.Padding(pad = (S, 0, S, 0), child = header)),
        render.Box(height = S),
        render.Plot(
            data = points,
            width = WIDTH,
            height = plot_h,
            color = color,
            fill = True,
            fill_color = fill_color,
            y_lim = (low - pad, high + pad),
        ),
    ]))

def message(color, icon, text):
    return render.Root(child = render.Padding(
        pad = 2 * S,
        child = render.Row(
            expanded = True,
            cross_align = "center",
            children = [
                render.Image(src = icon.readall(), width = ICON, height = ICON),
                render.Box(width = 3 * S, height = 1),
                render.WrappedText(text, font = SMALL_FONT, color = color, width = WIDTH - ICON - 7 * S),
            ],
        ),
    ))

# --- Helpers ---

def midnight(t):
    return t - time.parse_duration("%dh%dm%ds" % (t.hour, t.minute, t.second))

def civil_date(t):
    return {"year": t.year, "month": t.month, "day": t.day}

def civil_string(t):
    return t.format("2006-01-02")

def date_key(d):
    return "-".join([pad(int(d.get(k, 0)), n) for k, n in [("year", 4), ("month", 2), ("day", 2)]])

def pad(n, width):
    s = str(n)
    return "0" * (width - len(s)) + s

def int_or(value, default):
    if value == None:
        return default
    s = str(value).strip()
    if not s or not s.isdigit():
        return default
    return int(s)

def sum_fields(d, fields):
    total = 0
    for f in fields:
        total += int_or(d.get(f), 0)
    return total

def one_decimal(v):
    tenths = int(v * 10 + 0.5)
    return "%d.%d" % (tenths // 10, tenths % 10)

def demo_data(view, now):
    if view == "sleep":
        start = midnight(now).unix - 3600
        stages = []
        t = start
        for stage_type, minutes in [
            ("AWAKE", 6),
            ("LIGHT", 28),
            ("DEEP", 52),
            ("LIGHT", 35),
            ("REM", 22),
            ("AWAKE", 3),
            ("LIGHT", 48),
            ("DEEP", 30),
            ("LIGHT", 40),
            ("REM", 35),
            ("LIGHT", 42),
            ("AWAKE", 2),
            ("REM", 38),
            ("LIGHT", 25),
            ("AWAKE", 4),
        ]:
            stages.append({"type": stage_type, "start": t, "end": t + minutes * 60})
            t += minutes * 60
        return {"minutes": 395, "start": start, "end": t, "stages": stages}
    if view == "heart":
        values = [61, 60, 62, 61, 59, 60, 58, 59, 60, 61, 60, 58, 57, 58, 59, 58, 57, 58, 56, 57, 58, 57, 56, 57, 58, 56, 55, 56, 57, 56]
        return {"resting": [(str(i), v) for i, v in enumerate(values)], "hrv": 42}
    if view == "weight":
        grams = [80400, 80300, 80500, 80100, 80000, 79900, 80100, 79700, 79600, 79800, 79400, 79300, 79500, 79100, 79000, 78800, 78900, 78600, 78500, 78400]
        return {"weights": [(i, g) for i, g in enumerate(grams)]}
    return {"steps": 7432, "distance_mm": 5480000, "azm": 24, "kcal": 1845}

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.OAuth2(
                id = "google_auth",
                name = "Google",
                desc = "Sign in with the Google account your Fitbit or Pixel Watch syncs to.",
                icon = "google",
                authorization_endpoint = AUTH_ENDPOINT,
                token_endpoint = TOKEN_ENDPOINT,
                scopes = SCOPES,
                authorization_params = {
                    "access_type": "offline",
                    "prompt": "consent",
                },
            ),
            schema.Dropdown(
                id = "view",
                name = "View",
                desc = "What to show.",
                icon = "eye",
                default = "today",
                options = [
                    schema.Option(display = "Today's activity", value = "today"),
                    schema.Option(display = "Last night's sleep", value = "sleep"),
                    schema.Option(display = "Resting heart rate", value = "heart"),
                    schema.Option(display = "Weight trend", value = "weight"),
                    schema.Option(display = "Rotate through all", value = "rotate"),
                ],
            ),
            schema.Text(
                id = "step_goal",
                name = "Daily step goal",
                desc = "Fills the ring on the Today view.",
                icon = "shoePrints",
                default = "10000",
            ),
            schema.Dropdown(
                id = "units",
                name = "Units",
                desc = "Units for distance and weight.",
                icon = "ruler",
                default = "metric",
                options = [
                    schema.Option(display = "Metric (km, kg)", value = "metric"),
                    schema.Option(display = "Imperial (mi, lb)", value = "imperial"),
                ],
            ),
            schema.Dropdown(
                id = "weight_days",
                name = "Weight period",
                desc = "How far back the weight chart goes.",
                icon = "calendar",
                default = "90",
                options = [
                    schema.Option(display = "30 days", value = "30"),
                    schema.Option(display = "90 days", value = "90"),
                ],
            ),
        ],
    )
