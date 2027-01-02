"""
Applet: WHL Scores
Summary: Live Western Hockey League scores
Description: Displays live, upcoming, and final scores for the Western Hockey League (WHL), with team colors, logos, and a team-focus mode. Layout and options follow the NHL Scores app; data comes from the WHL's public HockeyTech scorebar feed.
Author: maulsrobotlegs
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

CACHE_TTL_SECONDS = 60
LOGO_TTL_SECONDS = 86400

# Public HockeyTech (LeagueStat) feed. The key is the public one whl.ca uses
# in the browser. Teams, codes, nicknames, logos, records and scores all come
# from this feed.
HOCKEYTECH_URL = "https://lscluster.hockeytech.com/feed/index.php"
CLIENT_CODE = "whl"
API_KEY = "41b145a848f4bd67"
TEAMS_TTL_SECONDS = 86400

LEAGUE_DISPLAY = CLIENT_CODE.upper()
LEAGUE_DISPLAY_OFFSET = -4

DISRUPTED_KEYWORDS = ("postpone", "cancel", "suspend", "delay")

# Optional (background, text) colors by team code. The feed has no color data,
# so this is the one per-team table; a team not listed here (an expansion
# team, a renamed code) still works and gets the neutral default colors.
# Text colors are brightened or swapped for white where the raw secondary has
# poor contrast on an LED matrix.
TEAM_COLORS = {
    "BDN": ("#1A1A1A", "#E6BF2E"),  # Brandon Wheat Kings - black / gold
    "CGY": ("#C8262B", "#FFFFFF"),  # Calgary Hitmen - red / white
    "EDM": ("#041E42", "#FF7A33"),  # Edmonton Oil Kings - navy / orange
    "EVT": ("#045B41", "#D8DDE0"),  # Everett Silvertips - green / silver
    "KAM": ("#032C62", "#F26A3D"),  # Kamloops Blazers - blue / orange
    "KEL": ("#006B78", "#FFFFFF"),  # Kelowna Rockets - teal / white
    "LET": ("#CC1D30", "#FFFFFF"),  # Lethbridge Hurricanes - red / white
    "MH": ("#1A1A1A", "#F07A2E"),  # Medicine Hat Tigers - black / orange
    "MJ": ("#B30000", "#FFFFFF"),  # Moose Jaw Warriors - red / white
    "PEN": ("#003087", "#FFFFFF"),  # Penticton Vees - blue / white
    "POR": ("#1A1A1A", "#FF4D5A"),  # Portland Winterhawks - black / red
    "PA": ("#0B6E34", "#EADBA8"),  # Prince Albert Raiders - green / wheat
    "PG": ("#8C1219", "#E9C49A"),  # Prince George Cougars - dark red / tan
    "RD": ("#900028", "#FFFFFF"),  # Red Deer Rebels - red / white
    "REG": ("#1A3668", "#FFFFFF"),  # Regina Pats - blue / white
    "SAS": ("#262266", "#FFCD36"),  # Saskatoon Blades - navy / gold
    "SEA": ("#003876", "#3CCB8A"),  # Seattle Thunderbirds - blue / green
    "SPO": ("#C41230", "#FFFFFF"),  # Spokane Chiefs - red / white
    "SC": ("#026937", "#FFFFFF"),  # Swift Current Broncos - green / white
    "TC": ("#0D1D41", "#FF5A6A"),  # Tri-City Americans - navy / red
    "VAN": ("#97002E", "#E6C597"),  # Vancouver Giants - red / tan
    "VIC": ("#013974", "#FFFFFF"),  # Victoria Royals - blue / white
    "WEN": ("#002F87", "#FFFFFF"),  # Wenatchee Wild - blue / white
}

# Optional short forms for long nicknames in the "Retro" style. Any nickname
# not listed is used as-is, truncated to fit.
SHORT_NAMES = {
    "Americans": "AMS",
    "Hurricanes": "CANES",
    "Oil Kings": "OIL KNGS",
    "Silvertips": "TIPS",
    "Thunderbirds": "T-BIRDS",
    "Wheat Kings": "W. KINGS",
    "Winterhawks": "W-HAWKS",
}

DEFAULT_BG = "#222222"
DEFAULT_FG = "#FFFFFF"

def pad_zero(val):
    s = str(val)
    if len(s) < 2:
        return "0" + s
    return s

def date_key(t):
    return "%d-%s-%s" % (t.year, pad_zero(t.month), pad_zero(t.day))

def to_int(val, default = 0):
    s = str(val).strip()
    if s == "" or not s.isdigit():
        return default
    return int(s)

# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------

def feed_url(view, extra = ""):
    return "%s?feed=modulekit&view=%s&client_code=%s&key=%s&fmt=json&lang=en%s" % (
        HOCKEYTECH_URL,
        view,
        CLIENT_CODE,
        API_KEY,
        extra,
    )

def fetch_feed_list(view, key, extra = "", ttl = CACHE_TTL_SECONDS):
    """Fetches a modulekit view and returns SiteKit[key] as a list ([] on any failure)."""
    res = http.get(feed_url(view, extra), ttl_seconds = ttl)
    if res.status_code != 200:
        return []
    data = res.json()
    if type(data) != "dict":
        return []
    items = data.get("SiteKit", {}).get(key, [])
    if type(items) != "list":
        return []
    return items

def fetch_games():
    return fetch_feed_list("scorebar", "Scorebar", "&numberofdaysback=2&numberofdaysahead=7")

def parse_game_time(game):
    """Returns the game's start time, or None if the date is TBD.

    Uses the feed's own UTC offset rather than rebuilding the time from the
    IANA zone name. B.C., Alberta and Manitoba moved to permanent daylight
    time in 2026, and HockeyTech already reflects that; a Tronbyt server with
    older tz data would not.
    """
    if str(game.get("DateTbd", "0")) == "1":
        return None
    iso = game.get("GameDateISO8601", "")
    if len(iso) < 20 or "T" not in iso:
        return None
    return time.parse_time(iso, format = "2006-01-02T15:04:05Z07:00")

def status_text(game):
    return (game.get("GameStatusString", "") + " " + game.get("GameStatusStringLong", "")).lower()

def is_disrupted(game):
    s = status_text(game)
    for kw in DISRUPTED_KEYWORDS:
        if kw in s:
            return True
    return False

def is_final(game):
    return "final" in status_text(game) or str(game.get("GameStatus", "")) in ("3", "4")

def is_live(game):
    if is_disrupted(game) or is_final(game):
        return False
    s = game.get("GameStatusString", "").lower()
    if "am" in s or "pm" in s or "sched" in s:
        return False
    if str(game.get("GameStatus", "")) == "2" or str(game.get("Intermission", "0")) == "1":
        return True
    if "progress" in s or "live" in s or "intermission" in s:
        return True
    clock = game.get("GameClock", "")
    return clock not in ("", "0:00", "00:00")

def team_record(game, prefix):
    wins = to_int(game.get(prefix + "Wins", "0"))
    losses = to_int(game.get(prefix + "RegulationLosses", "0"))
    otl = to_int(game.get(prefix + "OTLosses", "0")) + to_int(game.get(prefix + "ShootoutLosses", "0"))
    return "%d-%d-%d" % (wins, losses, otl)

def format_clock_time(t):
    hr = t.hour % 12
    if hr == 0:
        hr = 12
    return "%d:%s%s" % (hr, pad_zero(t.minute), "a" if t.hour < 12 else "p")

def format_status(game, tz, now):
    if is_disrupted(game):
        s = status_text(game)
        if "postpone" in s:
            return "PPD"
        if "cancel" in s:
            return "CANC"
        if "suspend" in s:
            return "SUSP"
        return "DELAY"

    if is_final(game):
        s = (status_text(game) + " " + game.get("PeriodNameShort", "")).upper()
        if "SO" in s or "SHOOTOUT" in s:
            return "Final/SO"
        if "OT" in s or "OVERTIME" in s:
            return "Final/OT"
        return "Final"

    if is_live(game):
        period = str(game.get("Period", ""))
        ps = game.get("PeriodNameShort", "").upper()
        if "SO" in ps or period == "5":
            name = "SO"
        elif "OT" in ps:
            name = ps
        elif period == "4":
            name = "OT"
        else:
            name = "P" + period
        if str(game.get("Intermission", "0")) == "1" or "intermission" in status_text(game):
            return "END " + name
        clock = game.get("GameClock", "")
        if clock.startswith("0") and len(clock) == 5:
            clock = clock[1:]
        if clock and clock not in ("0:00", "00:00"):
            return name + " " + clock
        return name

    gt = parse_game_time(game)
    if gt == None:
        return "TBD"
    local = gt.in_location(tz)
    if str(game.get("TimeTbd", "0")) == "1":
        return "%d/%d TBD" % (local.month, local.day)
    if date_key(local) == date_key(now):
        return format_clock_time(local)
    return local.format("Mon") + " " + format_clock_time(local)

# ---------------------------------------------------------------------------
# Game selection
# ---------------------------------------------------------------------------

def select_games(games, team, tz, now):
    today = date_key(now)
    yesterday = date_key(now - time.hour * 24)

    def local_day(g):
        gt = parse_game_time(g)
        return date_key(gt.in_location(tz)) if gt != None else ""

    if team != "all":
        mine = [g for g in games if team in (g.get("HomeCode", ""), g.get("VisitorCode", ""))]
        live = [g for g in mine if is_live(g)]
        if live:
            return live[:1]

        # Most recent final (within the last two days) plus the next game.
        selected = []
        finals = [g for g in mine if is_final(g) and local_day(g) >= yesterday]
        if finals:
            selected.append(finals[-1])
        upcoming = [g for g in mine if not is_final(g) and local_day(g) >= today]
        if upcoming:
            selected.append(upcoming[0])
        return selected

    # All teams: today's slate, plus last night's finals until noon.
    selected = []
    for g in games:
        day = local_day(g)
        if day == today:
            selected.append(g)
        elif day == yesterday and now.hour < 12 and is_final(g):
            selected.append(g)

    if not [g for g in selected if not is_final(g) or local_day(g) == today]:
        # Nothing on today: show the next day with games.
        future = [g for g in games if local_day(g) > today and not is_final(g)]
        if future:
            next_day = local_day(future[0])
            selected = selected + [g for g in future if local_day(g) == next_day]

    return selected

# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

def team_colors(code, display_type):
    if display_type in ("black", "retro", "stadium"):
        return (DEFAULT_BG, DEFAULT_FG)
    return TEAM_COLORS.get(code, (DEFAULT_BG, DEFAULT_FG))

def get_logo(url, cache):
    if not url:
        return None
    if url in cache:
        return cache[url]
    res = http.get(url, ttl_seconds = LOGO_TTL_SECONDS)
    data = res.body() if res.status_code == 200 else None
    cache[url] = data
    return data

def short_name(nickname, code):
    if nickname in SHORT_NAMES:
        return SHORT_NAMES[nickname]
    if not nickname:
        return code
    name = nickname.upper()
    if len(name) > 8:
        name = name[:7] + "_"
    return name

def top_bar(cfg, index, status, status_color, border_color, s):
    display_top = cfg["displayTop"]
    time_color = cfg["timeColor"]
    font_header = "terminus-16" if s == 2 else "tb-8"
    font_sub = "6x13" if s == 2 else "CG-pixel-3x5-mono"

    if display_top == "gameinfo":
        return render.Box(
            width = 64 * s,
            height = 8 * s,
            color = border_color,
            child = render.Text(content = status, color = time_color, font = font_sub),
        )

    time_box = 20 * s
    if display_top == "league":
        label = LEAGUE_DISPLAY
        time_box += LEAGUE_DISPLAY_OFFSET * s
    else:
        # Advance the clock per frame so it stays accurate while scores rotate.
        t = cfg["now"] + time.second * (index * cfg["rotation"])
        hr = t.hour % 12
        if hr == 0:
            hr = 12
        label = "%d:%s" % (hr, pad_zero(t.minute))
        if len(label) > 4:
            time_box += 4 * s

    return render.Row(
        children = [
            render.Box(
                width = time_box,
                height = 8 * s,
                color = border_color,
                child = render.Padding(pad = (s, 0, 0, 0), child = render.Text(content = label, color = time_color, font = font_header)),
            ),
            render.Box(
                width = 64 * s - time_box,
                height = 8 * s,
                color = border_color,
                child = render.Row(
                    expanded = True,
                    main_align = "end",
                    cross_align = "center",
                    children = [
                        render.Padding(pad = (0, 0, s, 0), child = render.Text(content = status, color = status_color, font = font_sub)),
                    ],
                ),
            ),
        ],
    )

def team_row_standard(t, value, value_color, is_record, cfg, s, logo_cache):
    bg, fg = team_colors(t["code"], cfg["displayType"])
    logo_size = 12 * s
    team_font = "6x13" if s == 2 else "Dina_r400-6"
    if is_record:
        value_font = "6x13" if s == 2 else "CG-pixel-3x5-mono"
    else:
        value_font = "6x13" if s == 2 else "Dina_r400-6"

    logo_bytes = get_logo(t["logo"], logo_cache)
    if logo_bytes:
        logo = render.Image(src = logo_bytes, width = logo_size, height = logo_size)
    else:
        logo = render.Box(width = logo_size, height = logo_size)

    return render.Box(
        width = 64 * s,
        height = 12 * s,
        color = bg,
        child = render.Row(
            expanded = True,
            main_align = "start",
            cross_align = "center",
            children = [
                render.Box(width = 14 * s, height = 12 * s, child = logo),
                render.Box(
                    width = 20 * s,
                    height = 12 * s,
                    child = render.Row(
                        expanded = True,
                        main_align = "start",
                        cross_align = "center",
                        children = [render.Text(content = t["code"][:3], color = fg, font = team_font)],
                    ),
                ),
                render.Box(
                    width = 30 * s,
                    height = 12 * s,
                    child = render.Row(
                        expanded = True,
                        main_align = "end",
                        cross_align = "center",
                        children = [
                            render.Padding(pad = (0, 0, 2 * s, 0), child = render.Text(content = value, color = value_color, font = value_font)),
                        ],
                    ),
                ),
            ],
        ),
    )

def team_row_retro(t, value, s):
    text_color = "#ffe065"
    font = "6x13" if s == 2 else "CG-pixel-3x5-mono"
    return render.Box(
        width = 64 * s,
        height = 12 * s,
        color = DEFAULT_BG,
        child = render.Row(
            expanded = True,
            main_align = "start",
            cross_align = "center",
            children = [
                render.Box(width = 36 * s, height = 12 * s, child = render.Text(content = short_name(t["nickname"], t["code"]), color = text_color, font = font)),
                render.Box(width = 28 * s, height = 12 * s, child = render.Text(content = value, color = text_color, font = font)),
            ],
        ),
    )

def team_row_stadium(t, value, value_color, is_record, s, height):
    border = "#345252"
    panel = "#0f3027"
    code_font = "terminus-16" if s == 2 else "tb-8"
    value_font = ("6x13" if s == 2 else "CG-pixel-3x5-mono") if is_record else code_font
    return render.Box(
        width = 64 * s,
        height = height * s,
        color = border,
        child = render.Row(
            expanded = True,
            main_align = "space_evenly",
            cross_align = "center",
            children = [
                render.Box(width = 30 * s, height = 10 * s, color = panel, child = render.Text(content = t["code"][:3], color = value_color, font = code_font)),
                render.Box(width = 30 * s, height = 10 * s, color = panel, child = render.Text(content = value, color = value_color, font = value_font)),
            ],
        ),
    )

def game_frame(game, index, cfg, s, logo_cache):
    tz = cfg["tz"]
    now = cfg["now"]
    display_type = cfg["displayType"]

    away = {
        "code": game.get("VisitorCode", "") or "TBD",
        "nickname": game.get("VisitorNickname", ""),
        "logo": game.get("VisitorLogo", ""),
    }
    home = {
        "code": game.get("HomeCode", "") or "TBD",
        "nickname": game.get("HomeNickname", ""),
        "logo": game.get("HomeLogo", ""),
    }

    live = is_live(game)
    final = is_final(game)
    disrupted = is_disrupted(game)
    status = format_status(game, tz, now)

    away_goals = to_int(game.get("VisitorGoals", "0"))
    home_goals = to_int(game.get("HomeGoals", "0"))

    if (live or final) and not disrupted:
        away_val, home_val = str(away_goals), str(home_goals)
        is_record = False
    elif cfg["pregame"] == "record" and not disrupted:
        away_val, home_val = team_record(game, "Visitor"), team_record(game, "Home")
        is_record = True
    else:
        away_val, home_val = "", ""
        is_record = True

    _, away_fg = team_colors(away["code"], display_type)
    _, home_fg = team_colors(home["code"], display_type)
    away_val_color, home_val_color = away_fg, home_fg
    if final and not disrupted and away_goals != home_goals:
        if away_goals > home_goals:
            away_val_color, home_val_color = "#FFD700", "#BBBBBB"
        else:
            away_val_color, home_val_color = "#BBBBBB", "#FFD700"
        if display_type == "stadium":
            away_val_color = "#FFD700" if away_goals > home_goals else "#FFFFFF"
            home_val_color = "#FFD700" if home_goals > away_goals else "#FFFFFF"

    status_color = "#00FF00" if live else "#FFFFFF"

    if display_type == "retro":
        status_color = "#ffe065"
        header = top_bar(cfg, index, status, status_color, "#000", s)
        rows = [team_row_retro(away, away_val, s), team_row_retro(home, home_val, s)]
    elif display_type == "stadium":
        header = top_bar(cfg, index, status, status_color, "#345252", s)
        rows = [
            team_row_stadium(away, away_val, away_val_color if final else "#FFFFFF", is_record, s, 12),
            team_row_stadium(home, home_val, home_val_color if final else "#FFFFFF", is_record, s, 12),
        ]
    else:
        header = top_bar(cfg, index, status, status_color, "#000", s)
        rows = [
            team_row_standard(away, away_val, away_val_color, is_record, cfg, s, logo_cache),
            team_row_standard(home, home_val, home_val_color, is_record, cfg, s, logo_cache),
        ]

    return render.Column(children = [header] + rows)

def is_square():
    w, h = canvas.size()
    return w == h

def main(config):
    s = 2 if canvas.is2x() else 1

    # Optional location setting first, then the device's own time zone.
    location = config.get("location", "")
    loc = json.decode(location) if location.startswith("{") else {}
    tz = loc.get("timezone") or config.get("$tz") or time.tz()
    now = time.now().in_location(tz)

    cfg = {
        "tz": tz,
        "now": now,
        "displayType": config.get("displayType", "colors"),
        "displayTop": config.get("displayTop", "league"),
        "pregame": config.get("pregameDisplay", "record"),
        "timeColor": config.get("displayTimeColor", "#FFA500"),
        "rotation": to_int(config.get("rotationSpeed", "5"), 5),
    }
    team = config.get("selectedTeam", "all")

    games = fetch_games()
    if not games:
        return []

    selected = select_games(games, team, tz, now)
    if not selected:
        return []

    logo_cache = {}
    if is_square():
        # Square (64x64) panels: stack two games per screen.
        frames = []
        for i in range(0, len(selected), 2):
            pair = [game_frame(g, i // 2, cfg, s, logo_cache) for g in selected[i:i + 2]]
            frames.append(render.Column(children = pair))
    else:
        frames = [game_frame(g, i, cfg, s, logo_cache) for i, g in enumerate(selected)]

    return render.Root(
        delay = cfg["rotation"] * 1000,
        show_full_animation = True,
        child = render.Animation(children = frames) if len(frames) > 1 else frames[0],
    )

# ---------------------------------------------------------------------------
# Schema
# ---------------------------------------------------------------------------

def fetch_current_teams():
    """Returns the teams for the newest regular season that has teams entered.

    HockeyTech treats preseason, regular season, playoffs and showcase events
    as separate seasons, so the newest season can be the playoffs (only the
    teams that made it) or a just-published season with no teams yet. Regular
    seasons are the ones marked career=1, playoff=0.
    """
    seasons = fetch_feed_list("seasons", "Seasons", ttl = TEAMS_TTL_SECONDS)
    regular = [
        x
        for x in seasons
        if str(x.get("career", "")) == "1" and str(x.get("playoff", "")) == "0" and x.get("season_id", "")
    ]
    regular = sorted(regular, key = lambda x: x.get("start_date", ""), reverse = True)

    for season in regular[:2]:
        teams = fetch_feed_list("teamsbyseason", "Teamsbyseason", "&season_id=" + str(season["season_id"]), TEAMS_TTL_SECONDS)
        if teams:
            return teams

    # Last resort: whatever season HockeyTech currently treats as the default.
    return fetch_feed_list("teamsbyseason", "Teamsbyseason", ttl = TEAMS_TTL_SECONDS)

def get_team_options():
    """Builds the Team Focus list from the current season's teams in the feed."""
    options = [schema.Option(display = "All Teams", value = "all")]
    for t in sorted(fetch_current_teams(), key = lambda t: t.get("name", "")):
        code = t.get("code", "")
        name = t.get("name", "")
        if code and name:
            options.append(schema.Option(display = name, value = code))
    return options

ROTATION_OPTIONS = [schema.Option(display = "%d seconds" % n, value = str(n)) for n in range(3, 16)]

DISPLAY_OPTIONS = [
    schema.Option(display = "Team Colors", value = "colors"),
    schema.Option(display = "Black", value = "black"),
    schema.Option(display = "Stadium", value = "stadium"),
    schema.Option(display = "Retro", value = "retro"),
]

PREGAME_OPTIONS = [
    schema.Option(display = "Team Record", value = "record"),
    schema.Option(display = "Nothing", value = "nothing"),
]

DISPLAY_TOP_OPTIONS = [
    schema.Option(display = "League Name", value = "league"),
    schema.Option(display = "Current Time", value = "time"),
    schema.Option(display = "Game Info Only", value = "gameinfo"),
]

COLOR_OPTIONS = [
    schema.Option(display = "White", value = "#FFF"),
    schema.Option(display = "Yellow", value = "#FF0"),
    schema.Option(display = "Red", value = "#F00"),
    schema.Option(display = "Blue", value = "#00F"),
    schema.Option(display = "Green", value = "#0F0"),
    schema.Option(display = "Orange", value = "#FFA500"),
]

def get_schema():
    team_options = get_team_options()

    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Optional. Shows game times in this location's time zone instead of your device's.",
                icon = "locationDot",
            ),
            schema.Dropdown(
                id = "selectedTeam",
                name = "Team Focus",
                desc = "Only show scores for the selected team.",
                icon = "hockeyPuck",
                default = team_options[0].value,
                options = team_options,
            ),
            schema.Dropdown(
                id = "rotationSpeed",
                name = "Rotation Speed",
                desc = "Seconds each score is displayed.",
                icon = "clock",
                default = "5",
                options = ROTATION_OPTIONS,
            ),
            schema.Dropdown(
                id = "displayType",
                name = "Display Type",
                desc = "Style of how the scores are displayed.",
                icon = "palette",
                default = DISPLAY_OPTIONS[0].value,
                options = DISPLAY_OPTIONS,
            ),
            schema.Dropdown(
                id = "pregameDisplay",
                name = "Pre-Game",
                desc = "What to show in the score area before the game starts.",
                icon = "gear",
                default = PREGAME_OPTIONS[0].value,
                options = PREGAME_OPTIONS,
            ),
            schema.Dropdown(
                id = "displayTop",
                name = "Top Display",
                desc = "What to show on the top shelf.",
                icon = "gear",
                default = DISPLAY_TOP_OPTIONS[0].value,
                options = DISPLAY_TOP_OPTIONS,
            ),
            schema.Dropdown(
                id = "displayTimeColor",
                name = "Top Display Color",
                desc = "Color of the top display.",
                icon = "brush",
                default = COLOR_OPTIONS[5].value,
                options = COLOR_OPTIONS,
            ),
        ],
    )
