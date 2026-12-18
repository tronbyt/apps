"""
Applet: Google Health
Summary: Fitbit and Pixel Watch stats
Description: Shows your steps, sleep, heart, weight and last workout from the Google Health API, for Fitbit and Pixel Watch.
Author: ivanovart
"""

load("cache.star", "cache")
load("encoding/json.star", "json")
load("http.star", "http")
load("humanize.star", "humanize")
load("images/bike.png", BIKE_ICON = "file")
load("images/bolt.png", BOLT_ICON = "file")
load("images/dumbbell.png", DUMBBELL_ICON = "file")
load("images/flame.png", FLAME_ICON = "file")
load("images/heart.png", HEART_ICON = "file")
load("images/moon.png", MOON_ICON = "file")
load("images/pin.png", PIN_ICON = "file")
load("images/run.png", RUN_ICON = "file")
load("images/scale.png", SCALE_ICON = "file")
load("images/star.png", STAR_ICON = "file")
load("images/steps.png", STEPS_ICON = "file")
load("images/swim.png", SWIM_ICON = "file")
load("images/walk.png", WALK_ICON = "file")
load("math.star", "math")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")
load("xpath.star", "xpath")

API_ROOT = "https://health.googleapis.com/v4/"
API_BASE = API_ROOT + "users/me/dataTypes/"
AUTH_ENDPOINT = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token"
SCOPES = [
    "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
    "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
    "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
    "https://www.googleapis.com/auth/googlehealth.location.readonly",
]

TODAY_TTL = 300
DAILY_TTL = 1800
WORKOUT_TTL = 900
ROUTE_CACHE_TTL = 30 * 24 * 3600
NO_ROUTE_CACHE_TTL = 3600
WORKOUT_LOOKBACK_DAYS = 89
MAX_ROUTE_POINTS = 400

VIEWS = ["today", "sleep", "heart", "weight", "workout"]

# Workout categories: exercise types, icon, color and label.
WORKOUT_CATEGORIES = {
    "run": (["RUNNING", "TRAIL_RUN", "TREADMILL", "INCLINE_RUN", "TRACK_AND_FIELD", "TRACK_RUN", "ULTRA_RUNNING", "SKYRUNNING", "STROLLER_RUN", "ORIENTEERING"], RUN_ICON, "#FF8A3D", "Run"),
    "walk": (["WALKING", "HIKING", "POWER_WALKING", "NORDIC_WALKING", "TREADMILL_WALK", "INCLINE_WALK", "RUCKING", "STROLLER_WALK", "BACKPACKING", "WALK_WITH_WEIGHTS", "RACE_WALKING", "DOG_WALKING", "SNOWSHOEING"], WALK_ICON, "#00B0B9", "Walk"),
    "ride": (["BIKING", "OUTDOOR_BIKE", "MOUNTAIN_BIKE", "ELECTRIC_BIKE", "STATIONARY_BIKE", "SPINNING", "ASSAULT_BIKE", "HAND_CYCLING", "GRAVEL_BIKING", "TRACK_CYCLING", "CYCLOCROSS", "BMX", "BIKEPACKING"], BIKE_ICON, "#4FC3F7", "Ride"),
    "swim": (["SWIMMING", "SWIMMING_POOL", "SWIMMING_OPEN_WATER", "WATER_JOGGING"], SWIM_ICON, "#3C8DFF", "Swim"),
    "strength": (["STRENGTH_TRAINING", "WEIGHTLIFTING", "OLYMPIC_WEIGHTLIFTING", "WEIGHTS", "FREE_WEIGHTS", "WEIGHT_MACHINES", "POWERLIFTING", "FUNCTIONAL_STRENGTH_TRAINING", "BODY_WEIGHT", "CALISTHENICS", "CROSSFIT", "CORE_TRAINING", "CIRCUIT_TRAINING", "HIIT", "TRX", "RESISTANCE_BANDS", "BOOTCAMP", "TABATA_WORKOUT", "INTERVAL_WORKOUT"], DUMBBELL_ICON, "#B388FF", "Gym"),
}
OTHER_WORKOUT = (STAR_ICON, "#FFC20E")
WORKOUT_FILTERS = {
    "all": None,
    "gps": None,
    "run": ["run"],
    "walk": ["walk"],
    "ride": ["ride"],
    "run_ride": ["run", "ride"],
    "swim": ["swim"],
    "strength": ["strength"],
}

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
        # The extra step every 15 minutes keeps it moving when the render
        # interval is a multiple of len(VIEWS) minutes.
        minutes = now.unix // 60
        view = VIEWS[(minutes + minutes // 15) % len(VIEWS)]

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
    if view == "workout":
        return workout_view(data, metric, tz, config.bool("animate_route", True))
    return today_view(data, metric, int_or(config.get("step_goal"), 10000))

# --- Data ---

def fetch(view, token, now, config):
    """Returns the view's data, or a string: an error to show, or "" to skip this render."""
    if view == "sleep":
        return fetch_sleep(token, now, config.get("$tz", "UTC"))
    if view == "heart":
        return fetch_heart(token, now)
    if view == "weight":
        return fetch_weight(token, now, int_or(config.get("weight_days"), 90))
    if view == "workout":
        return fetch_workout(token, now, config.get("workout_filter", "all"))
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

def fetch_sleep(token, now, tz):
    since = (now - time.parse_duration("36h")).in_location("UTC").format("2006-01-02T15:04:05Z")
    status, body = api_get(token, "sleep/dataPoints", {
        "filter": 'sleep.interval.end_time >= "%s"' % since,
        "pageSize": "10",
    }, DAILY_TTL)
    err = error_for(status, "sleep")
    if err != None:
        return err

    # The window also covers the night before last, so the latest day wins first,
    # then that day's main sleep, then the longest one.
    best = None
    best_minutes = 0
    best_rank = None
    for point in body.get("dataPoints") or []:
        sleep = point.get("sleep")
        if not sleep:
            continue
        minutes = int_or((sleep.get("summary") or {}).get("minutesAsleep"), 0)
        metadata = sleep.get("metadata") or {}
        end_time = (sleep.get("interval") or {}).get("endTime")
        rank = (
            0 if metadata.get("nap") else 1,
            civil_string(time.parse_time(end_time).in_location(tz)) if end_time else "",
            1 if metadata.get("mainSleep") else 0,
            minutes,
        )
        if best_rank == None or rank > best_rank:
            best = sleep
            best_minutes = minutes
            best_rank = rank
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

def fetch_workout(token, now, workout_filter):
    since = civil_string(now - time.parse_duration("%dh" % (WORKOUT_LOOKBACK_DAYS * 24)))
    page_token = ""
    for _ in range(4):
        params = {
            "filter": 'exercise.interval.civil_start_time >= "%s"' % since,
            "pageSize": "25",
        }
        if page_token:
            params["pageToken"] = page_token
        status, body = api_get(token, "exercise/dataPoints", params, WORKOUT_TTL)
        err = error_for(status, "workout")
        if err != None:
            return err

        # Newest first.
        for point in body.get("dataPoints") or []:
            exercise = point.get("exercise")
            if exercise and workout_matches(exercise, workout_filter):
                return workout_data(token, point.get("name"), exercise)
        page_token = body.get("nextPageToken")
        if not page_token:
            break
    return {}

def workout_category(exercise_type):
    for name, category in WORKOUT_CATEGORIES.items():
        if exercise_type in category[0]:
            return name
    return "other"

def workout_matches(exercise, workout_filter):
    if workout_filter == "gps":
        return (exercise.get("exerciseMetadata") or {}).get("hasGps") == True
    categories = WORKOUT_FILTERS.get(workout_filter)
    if categories == None:
        return True
    return workout_category(exercise.get("exerciseType", "")) in categories

def workout_data(token, name, exercise):
    metrics = exercise.get("metricsSummary") or {}
    interval = exercise.get("interval") or {}
    start = time.parse_time(interval["startTime"]).unix if interval.get("startTime") else None
    end = time.parse_time(interval["endTime"]).unix if interval.get("endTime") else None
    duration = seconds_of(exercise.get("activeDuration"))
    if duration == None and start != None and end != None:
        duration = end - start

    route = None
    if name and (exercise.get("exerciseMetadata") or {}).get("hasGps"):
        route = fetch_route(token, name)

    return {
        "type": exercise.get("exerciseType", "OTHER"),
        "display_name": exercise.get("displayName", ""),
        "start": start,
        "duration": duration,
        "distance_mm": float(metrics.get("distanceMillimeters") or 0),
        "kcal": int(float(metrics.get("caloriesKcal") or 0)),
        "hr": int_or(metrics.get("averageHeartRateBeatsPerMinute"), 0),
        "route": route,
    }

def fetch_route(token, name):
    """Returns the workout's GPS route as (x, y) points, or None."""

    # Exercise IDs are unique and a finished workout doesn't change, so keep the
    # thinned-out route rather than downloading the TCX file again.
    key = "route:" + name
    cached = cache.get(key)
    if cached != None:
        # JSON turns the (x, y) tuples into lists; Plot only accepts tuples.
        return [(p[0], p[1]) for p in json.decode(cached)] or None

    resp = http.get(
        API_ROOT + name + ":exportExerciseTcx",
        params = {"alt": "media"},
        headers = {"Authorization": "Bearer " + token},
    )
    if resp.status_code != 200:
        # 403 means the location permission wasn't granted: show the workout without its route.
        print("Google Health API returned %d for the workout route" % resp.status_code)
        return None

    doc = xpath.loads(resp.body())
    lats = doc.query_all("//Trackpoint/Position/LatitudeDegrees")
    lons = doc.query_all("//Trackpoint/Position/LongitudeDegrees")
    count = min(len(lats), len(lons))
    route = []
    if count >= 2:
        step = count // MAX_ROUTE_POINTS + 1
        squash = math.cos(math.radians(float(lats[0])))
        for i in range(0, count, step):
            route.append((float(lons[i]) * squash, float(lats[i])))
        route.append((float(lons[count - 1]) * squash, float(lats[count - 1])))

    # The GPS points can arrive after the workout itself, so look again soon.
    cache.set(key, json.encode(route), ttl_seconds = ROUTE_CACHE_TTL if route else NO_ROUTE_CACHE_TTL)
    return route or None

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
        return "No access to %s data. Sign in again" % what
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

def workout_view(data, metric, tz, animate):
    if not data.get("type"):
        return message(GREY, STAR_ICON, "No matching workouts in the last 90 days")

    category = workout_category(data["type"])
    if category == "other":
        icon, color = OTHER_WORKOUT
    else:
        icon, color = WORKOUT_CATEGORIES[category][1], WORKOUT_CATEGORIES[category][2]

    box = HEIGHT
    route = data.get("route")
    if route and len(route) >= 2:
        left = route_widget(route, box - 2 * S, color, animate)
    else:
        left = render.Image(src = icon.readall(), width = 3 * ICON, height = 3 * ICON)
    left = render.Box(width = box, height = box, child = left)

    when = ""
    if data.get("start"):
        when = when_label(time.from_timestamp(data["start"]).in_location(tz), time.now().in_location(tz))
    rows = [render.Row(cross_align = "center", children = [
        render.Image(src = icon.readall(), width = ICON, height = ICON),
        render.Box(width = 2 * S, height = 1),
        render.Text(when, font = SMALL_FONT, color = color),
    ])]

    distance = data.get("distance_mm", 0)
    if distance > 0:
        km = distance / 1000000.0
        rows.append(render.Text(distance_label(km if metric else km / 1.609344, "km" if metric else "mi"), font = BIG_FONT, color = WHITE))
        rows.append(render.Text(duration_label(data.get("duration")), font = SMALL_FONT, color = WHITE))
        rows.append(render.Text(pace_label(category, data.get("duration"), km, metric), font = SMALL_FONT, color = GREY))
    else:
        rows.append(render.Text(duration_label(data.get("duration")), font = BIG_FONT, color = WHITE))
        if data.get("hr"):
            rows.append(stat_row(HEART_ICON, str(data["hr"])))
        if data.get("kcal"):
            rows.append(stat_row(FLAME_ICON, humanize.comma(data["kcal"])))

    return render.Root(
        delay = 50,
        child = render.Row(
            expanded = True,
            children = [
                left,
                render.Box(width = S, height = 1),
                render.Column(expanded = True, main_align = "space_evenly", children = rows),
            ],
        ),
    )

def route_widget(route, size, color, animate):
    xs = [p[0] for p in route]
    ys = [p[1] for p in route]
    span = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.08
    if span <= 0:
        span = 0.001
    cx = (max(xs) + min(xs)) / 2
    cy = (max(ys) + min(ys)) / 2
    x_lim = (cx - span / 2, cx + span / 2)
    y_lim = (cy - span / 2, cy + span / 2)

    def plot(points):
        return render.Plot(data = points, width = size, height = size, color = color, x_lim = x_lim, y_lim = y_lim)

    final = plot(route)
    if not animate or len(route) < 3:
        return final

    # Draw the route, then hold it.
    frames = []
    steps = min(40, len(route) - 1)
    for i in range(1, steps + 1):
        frames.append(plot(route[:max(2, len(route) * i // steps)]))
    for _ in range(80):
        frames.append(final)
    return render.Animation(children = frames)

def when_label(start, now):
    days = (midnight(now).unix - midnight(start).unix + 3600) // 86400
    if days <= 0:
        return "%d:%s" % (start.hour, pad(start.minute, 2))
    if days == 1:
        return "Yday"
    if days < 7:
        return start.format("Mon")
    return start.format("Jan2")

def distance_label(value, unit):
    if value < 10:
        hundredths = int(value * 100 + 0.5)
        return "%d.%s%s" % (hundredths // 100, pad(hundredths % 100, 2), unit)
    return one_decimal(value) + unit

def duration_label(seconds):
    if seconds == None:
        return "--"
    seconds = int(seconds)
    if seconds >= 3600:
        return "%d:%s:%s" % (seconds // 3600, pad(seconds % 3600 // 60, 2), pad(seconds % 60, 2))
    return "%d:%s" % (seconds // 60, pad(seconds % 60, 2))

def pace_label(category, seconds, km, metric):
    if not seconds or km <= 0:
        return ""
    if category == "ride":
        speed = km / (seconds / 3600.0)
        return one_decimal(speed if metric else speed / 1.609344) + ("kmh" if metric else "mph")
    per = seconds / (km if metric else km / 1.609344)
    per = int(per + 0.5)
    return "%d:%s/%s" % (per // 60, pad(per % 60, 2), "km" if metric else "mi")

def seconds_of(duration):
    if not duration:
        return None
    return int(float(str(duration).rstrip("s")))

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
    if view == "workout":
        # A loop around a park with a run-in from home.
        route = [(0.0, 0.0), (0.2, 0.3), (0.3, 0.7), (0.3, 1.0)]
        for i in range(61):
            a = 2 * math.pi * i / 60 - math.pi / 2
            route.append((0.3 + 1.1 * math.cos(a) + 1.1, 1.0 + 0.9 * math.sin(a) + 0.9 + 0.12 * math.sin(5 * a)))
        route.extend([(0.3, 1.0), (0.2, 0.6), (0.05, 0.2), (0.0, 0.0)])
        return {
            "type": "RUNNING",
            "start": (now - time.parse_duration("26h")).unix,
            "duration": 1935,
            "distance_mm": 5210000,
            "kcal": 412,
            "hr": 152,
            "route": route,
        }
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
                    schema.Option(display = "Last workout", value = "workout"),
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
                id = "workout_filter",
                name = "Workouts",
                desc = "Which workouts count for the Last workout view.",
                icon = "personRunning",
                default = "all",
                options = [
                    schema.Option(display = "All workouts", value = "all"),
                    schema.Option(display = "Workouts with GPS", value = "gps"),
                    schema.Option(display = "Running", value = "run"),
                    schema.Option(display = "Walking and hiking", value = "walk"),
                    schema.Option(display = "Cycling", value = "ride"),
                    schema.Option(display = "Running and cycling", value = "run_ride"),
                    schema.Option(display = "Swimming", value = "swim"),
                    schema.Option(display = "Strength and gym", value = "strength"),
                ],
            ),
            schema.Toggle(
                id = "animate_route",
                name = "Animate route",
                desc = "Draw the workout route before showing it.",
                icon = "route",
                default = True,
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
