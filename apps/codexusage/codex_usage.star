"""
Applet: Codex Usage
Summary: Track Codex usage limits
Description: Shows five-hour and weekly Codex quotas and reset countdowns.
Author: Haowen Chen
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

USAGE_URL = "https://chatgpt.com/backend-api/wham/usage"
FIVE_HOURS = 5 * 3600
WEEK = 7 * 86400

WIDTH, HEIGHT = canvas.size()
SCALE = 2 if canvas.is2x() else 1
FONT = "terminus-16" if canvas.is2x() else "5x8"
SMALL = "terminus-12" if canvas.is2x() else "tom-thumb"
MINT = "#51F5C2"
MUTED = "#94ADC4"
AMBER = "#FFBF48"

def is_square():
    return WIDTH == HEIGHT

def fetch_limits(token, account_id, now):
    headers = {"Authorization": "Bearer " + token, "Accept": "application/json"}
    if account_id:
        headers["ChatGPT-Account-Id"] = account_id
    response = http.get(USAGE_URL, headers = headers, ttl_seconds = 0)
    if response.status_code == 401:
        return {}, "Check token"
    if response.status_code == 403:
        return {}, "No access"
    if response.status_code != 200:
        return {}, "Unavailable"

    data = json.decode(response.body(), None)
    limits = data.get("rate_limit") if type(data) == "dict" else None
    if type(limits) != "dict":
        return {}, "No limits"

    # Some accounts report only one window. Its position doesn't identify it.
    windows = {}
    for key in ("primary_window", "secondary_window"):
        window = limits.get(key)
        if type(window) != "dict":
            continue
        duration = window.get("limit_window_seconds")
        used = window.get("used_percent")
        if duration in (FIVE_HOURS, WEEK) and type(used) in ("int", "float") and used >= 0:
            reset = window.get("reset_at")
            if type(reset) not in ("int", "float") or reset <= 0:
                reset_after = window.get("reset_after_seconds")
                if type(reset_after) in ("int", "float") and reset_after >= 0:
                    reset = now + reset_after
            windows[duration] = (min(100, int(used)), reset)
    return windows, (None if windows else "No limits")

def countdown(reset, now):
    if type(reset) not in ("int", "float") or reset <= 0:
        return ""
    minutes = (int(reset) - now + 59) // 60
    if minutes <= 0:
        return "now"
    if minutes >= 1440:
        return "%dd %dh" % (minutes // 1440, minutes // 60 % 24)
    if minutes >= 60:
        return "%dh %dm" % (minutes // 60, minutes % 60)
    return "%dm" % minutes

def row(children):
    return render.Padding(
        pad = (SCALE, 0, SCALE, 0),
        child = render.Row(children = children, expanded = True, main_align = "space_between", cross_align = "center"),
    )

def header(demo, remaining):
    items = [render.Text("CODEX" if demo else ">_ CODEX", font = FONT, color = MINT)]
    if demo:
        items.append(render.Text("DEMO", font = SMALL, color = AMBER))
    items.append(render.Text("LEFT" if remaining else "USED", font = SMALL, color = "#FFFFFF"))
    return render.Box(width = WIDTH, height = 9 * SCALE, color = "#0B2832", child = row(items))

def bar(percent, color):
    height = 4 if is_square() else 2 * SCALE
    filled = (WIDTH * percent + 50) // 100
    children = []
    if filled:
        children.append(render.Box(width = filled, height = height, color = color))
    if filled < WIDTH:
        children.append(render.Box(width = WIDTH - filled, height = height, color = "#23364B"))
    return render.Row(children = children)

def quota_row(label, window, remaining, now, color):
    used, reset = window or (None, None)
    value = "--"
    percent = 0
    if used != None:
        if used >= 90:
            color = "#FF605D"
        elif used >= 75:
            color = AMBER
        percent = 100 - used if remaining else used
        value = "%d%%" % percent

    timer = countdown(reset, now)
    items = [render.Text(label, font = FONT)]
    if not is_square():
        items.append(render.Text(timer, font = SMALL, color = MUTED))
    items.append(render.Text(value, font = "6x10" if is_square() else FONT, color = color))
    children = [row(items), bar(percent, color)]
    if is_square():
        reset_text = "Resets now" if timer == "now" else ("Reset in " + timer if timer else "")
        children.append(render.Padding(
            pad = (1, 2, 0, 1),
            child = render.Text(reset_text, font = SMALL, color = MUTED),
        ))
    return render.Column(children = children, cross_align = "start")

def main(config):
    token = config.str("access_token", "").strip()
    if token.lower().startswith("bearer "):
        token = token[7:].strip()
    remaining = config.bool("remaining", True)
    now = time.now().unix
    if token:
        windows, error = fetch_limits(token, config.str("account_id", "").strip(), now)
        if error:
            return render.Root(child = render.Box(width = WIDTH, height = HEIGHT, child = render.Column(
                expanded = True,
                main_align = "center",
                cross_align = "center",
                children = [render.Text("CODEX", font = FONT, color = MINT), render.Text(error, font = FONT, color = AMBER)],
            )))
    else:
        windows = {FIVE_HOURS: (36, now + 8580), WEEK: (68, now + 381600)}

    return render.Root(child = render.Column(
        expanded = True,
        main_align = "space_between",
        children = [
            header(not token, remaining),
            quota_row("5 HOUR" if is_square() else "5H", windows.get(FIVE_HOURS), remaining, now, MINT),
            quota_row("WEEKLY" if is_square() else "WK", windows.get(WEEK), remaining, now, "#6BB5FF"),
        ],
    ))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "access_token",
                name = "Codex access token",
                desc = "Run codex login and sign in with ChatGPT. If Codex stores credentials in ~/.codex/auth.json, copy only the tokens.access_token value. Paste it here without Bearer on a trusted server. Replace it when it expires. Leave blank for a demo.",
                icon = "key",
                secret = True,
            ),
            schema.Text(
                id = "account_id",
                name = "ChatGPT account ID (optional)",
                desc = "Only needed to select a specific workspace.",
                icon = "user",
                secret = True,
            ),
            schema.Toggle(
                id = "remaining",
                name = "Show remaining quota",
                desc = "Display the percentage left in each window instead of the percentage used.",
                icon = "percent",
                default = True,
            ),
        ],
    )
