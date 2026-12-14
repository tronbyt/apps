"""
Applet: PWHL Scoreboard
Summary: PWHL scores, NHL Scores style
Description: PWHL game scores in the same stacked layout as NHL Scores. Data fetching and game selection come from PWHL Scores by hiawatha98; the layout follows NHL Scores by LunchBox8484. Data and logos from the PWHL (HockeyTech) feed.
Author: andyrak
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

KEY = "446521baf8c38984"
CLIENT = "pwhl"

# Scorebar: recent + upcoming games (windowed to keep the payload small).
SCOREBAR_URL = (
    "https://lscluster.hockeytech.com/feed/index.php?feed=modulekit&view=scorebar" +
    "&numberofdaysback=21&numberofdaysahead=120&key=" + KEY + "&client_code=" + CLIENT
)

# Season list, used to find the current season for the favorite-team dropdown.
# Hardcoding a season_id goes stale every year (and hides expansion teams).
SEASONS_URL = (
    "https://lscluster.hockeytech.com/feed/index.php?feed=modulekit&view=seasons" +
    "&key=" + KEY + "&client_code=" + CLIENT
)

DEFAULT_LOCATION = '{"timezone": "America/New_York"}'

ISO_FMT = "2006-01-02T15:04:05Z07:00"
LIVE_WINDOW = "5h"  # a started game is only treated as live for this long

# After a game goes final it alternates with the next game until this long
# after its scheduled start. 18h holds a 7 PM game's final until about 1 PM
# the next day; a game that starts sooner takes over once it is live.
FINAL_HOLD = "18h"

# Each frame of the final/next pair is shown this long. Tronbyt cuts an app
# off at its display time (8s by default on this device) unless "show full
# animation" is on, so two 4s frames fit the slot; a longer slot just loops.
PAIR_FRAME_MS = 4000

# HockeyTech publishes no status enum, so match on GameStatusString's text
# rather than on numeric codes. "Unofficial Final" contains "final" and so
# counts as complete, which is what we want: the score is real, only the stats
# are still being verified.
LIVE_STATUS = "2"
DISRUPTED_MARKS = ["postpone", "suspend", "cancel", "delay"]

# Colours follow the NHL Scores app: league name in orange on the top shelf,
# a final's winner in yellow and its loser in slightly dimmed white.
LEAGUE_DISPLAY = "PWHL"
LEAGUE_COLOR = "#FFA500"
WHITE = "#fff"
WINNER = "#ff0"
LOSER = "#fffc"
NEUTRAL_BG = "#222"

# The feed carries no team colours, so the band behind each team comes from
# this table: approximate team colours, darkened where the logo would otherwise
# vanish into its own colour or white text would be hard to read. A team that
# is not listed gets the neutral band.
TEAM_COLORS = {
    "BOS": "#0B241E",
    "DET": "#A81E24",
    "HAM": "#5B1F24",
    "MIN": "#250E62",
    "MTL": "#862633",
    "NY": "#00857D",
    "OTT": "#6E0F1F",
    "SEA": "#0C5256",
    "SJ": "#0E2F52",
    "TOR": "#0067B9",
    "VAN": "#0F4777",
    "VGS": "#14254A",
}

# The NHL Scores app's fonts.
LEAGUE_FONT = "tb-8"
STATUS_FONT = "CG-pixel-3x5-mono"
TEAM_FONT = "Dina_r400-6"

ORDINALS = {1: "1st", 2: "2nd", 3: "3rd"}

def main(config):
    team = config.get("team", "all")
    tz = json.decode(config.get("location", DEFAULT_LOCATION))["timezone"]
    now = time.now().in_location(tz)

    games = fetch_games()
    if games == None:
        return message("No data")

    if team != "all":
        games = [g for g in games if g["HomeID"] == team or g["VisitorID"] == team]

    live, upcoming, past = pick_games(games, now)

    style = config.get("displayType", "colors")

    if live != None:
        return render.Root(child = scoreboard(live, "live", now, tz, style))

    fresh_final = past != None and now - parse_start(past) < time.parse_duration(FINAL_HOLD)
    if fresh_final and upcoming != None:
        return render.Root(
            delay = PAIR_FRAME_MS,
            child = render.Animation(children = [
                scoreboard(past, "final", now, tz, style),
                scoreboard(upcoming, "next", now, tz, style),
            ]),
        )
    if upcoming != None and not fresh_final:
        return render.Root(child = scoreboard(upcoming, "next", now, tz, style))
    if past != None:
        return render.Root(child = scoreboard(past, "final", now, tz, style))
    return message("No games")

def fetch_games():
    resp = http.get(SCOREBAR_URL, ttl_seconds = 60)
    if resp.status_code != 200:
        return None
    return json.decode(resp.body())["SiteKit"]["Scorebar"]

def parse_start(game):
    return time.parse_time(game["GameDateISO8601"], format = ISO_FMT)

def status_text(game):
    return game.get("GameStatusString", "").lower()

def is_final(game):
    return game.get("GameStatus", "") == "4" or "final" in status_text(game)

def is_disrupted(game):
    text = status_text(game)
    for mark in DISRUPTED_MARKS:
        if mark in text:
            return True
    return False

def period_number(game):
    period = game.get("Period", "")
    return int(period) if period.isdigit() else 0

def is_shootout(game):
    return game.get("PeriodNameShort", "").upper() == "SO"

def is_live(game, start, now, window):
    # Require a positive in-progress signal. Treating "started and not final" as
    # live shows postponed and suspended games as though they were being played,
    # with whatever period and clock the feed happens to carry.
    if game.get("GameStatus", "") == LIVE_STATUS:
        return True
    if start > now or now - start >= window:
        return False
    return period_number(game) > 0

def pick_games(games, now):
    # Returns (live, upcoming, past): the earliest-started live game, the
    # soonest upcoming game, and the most recent final. A game that matches
    # none of those - disrupted, or started long ago and never finalised - is
    # left out rather than shown as something it is not.
    window = time.parse_duration(LIVE_WINDOW)
    live = None
    upcoming = None
    past = None
    for g in games:
        if is_disrupted(g):
            continue
        start = parse_start(g)
        if is_final(g):
            if past == None or start > past[0]:
                past = (start, g)
        elif is_live(g, start, now, window):
            if live == None or start < live[0]:
                live = (start, g)
        elif start > now:
            if upcoming == None or start < upcoming[0]:
                upcoming = (start, g)
    return (
        live[1] if live != None else None,
        upcoming[1] if upcoming != None else None,
        past[1] if past != None else None,
    )

# ---------------------------------------------------------------------------
# Labels, worded the way the NHL Scores app words them: "6:49 2nd", "End 2nd",
# "Final/OT", "7:00P", "Dec 15". The feed's PeriodNameShort is a bare
# "1"/"2"/"3" and GameClock is zero-padded ("06:49"), so both are rebuilt here.

def period_label(game):
    if is_shootout(game):
        return "SO"
    n = period_number(game)
    if n in ORDINALS:
        return ORDINALS[n]
    if n == 4:
        return "OT"
    if n > 4:
        return "%dOT" % (n - 3)  # playoff multi-OT: 5 -> 2OT
    return game.get("PeriodNameShort", "")

def clock_label(game):
    clock = game.get("GameClock", "")
    if clock.startswith("0") and len(clock) > 1 and clock[1] != ":":
        clock = clock[1:]  # "06:49" -> "6:49", but "0:42" stays
    return clock

def is_intermission(game):
    # The feed's Intermission flag stays "0" during real intermissions; what it
    # does do is freeze GameClock at "00:00" for the period that just ended.
    if game.get("Intermission", "") == "1":
        return True
    return period_number(game) > 0 and game.get("GameClock", "").replace(":", "").strip("0") == ""

def live_status(game):
    if is_shootout(game):
        return "SO"
    if is_intermission(game):
        return "End " + period_label(game)
    return clock_label(game) + " " + period_label(game)

def final_status(game):
    if is_shootout(game):
        return "Final/SO"
    if period_number(game) > 3:
        return "Final/" + period_label(game)
    return "Final"

def next_status(start, now):
    if start.format("2006-01-02") == now.format("2006-01-02"):
        return start.format("3:04PM")[:-1]  # 7:00P
    return start.format("Jan 2")

def record(game, side):
    # W-L-OTL like the NHL app; the feed splits overtime and shootout losses.
    parts = [game.get(side + key, "") for key in ["Wins", "RegulationLosses", "OTLosses", "ShootoutLosses"]]
    for part in parts:
        if not part.isdigit():
            return ""
    return "%s-%s-%d" % (parts[0], parts[1], int(parts[2]) + int(parts[3]))

# ---------------------------------------------------------------------------
# Layout, taken from the NHL Scores app. Like that app it is drawn at 64x32
# only, so a 128x64 display shows it pixel-doubled with the same fonts.
#   rows 0-7     shelf: league name left, game status right
#   rows 8-19    away team band: 16px logo, abbreviation, score
#   rows 20-31   home team band, same columns
# Before a game the score column holds each team's record instead.

def scoreboard(game, kind, now, tz, style):
    away_value, home_value = game["VisitorGoals"], game["HomeGoals"]
    away_color, home_color = WHITE, WHITE
    value_font = TEAM_FONT

    if kind == "live":
        status = live_status(game)
    elif kind == "final":
        status = final_status(game)
        if away_value.isdigit() and home_value.isdigit() and int(away_value) != int(home_value):
            away_wins = int(away_value) > int(home_value)
            away_color = WINNER if away_wins else LOSER
            home_color = LOSER if away_wins else WINNER
    else:
        status = next_status(parse_start(game).in_location(tz), now)
        away_value, home_value = record(game, "Visitor"), record(game, "Home")
        value_font = STATUS_FONT

    return render.Column(
        expanded = True,
        main_align = "center",
        children = [
            shelf(status),
            team_band(game["VisitorCode"], game["VisitorLogo"], away_value, away_color, value_font, style),
            team_band(game["HomeCode"], game["HomeLogo"], home_value, home_color, value_font, style),
        ],
    )

def shelf(status):
    return render.Box(
        width = canvas.width(),
        height = 8,
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = [
                render.Padding(
                    pad = (1, 0, 0, 0),
                    child = render.Text(content = LEAGUE_DISPLAY, font = LEAGUE_FONT, color = LEAGUE_COLOR),
                ),
                render.Text(content = status, font = STATUS_FONT, color = WHITE),
            ],
        ),
    )

def team_band(code, logo_url, value, color, value_font, style):
    background = NEUTRAL_BG if style == "black" else TEAM_COLORS.get(code, NEUTRAL_BG)
    logo = fetch_logo(logo_url)
    logo_box = render.Box(
        width = 16,
        height = 12,
        child = render.Image(src = logo, width = 16, height = 16) if logo != None else None,
    )
    return render.Box(
        width = canvas.width(),
        height = 12,
        color = background,
        child = render.Row(
            expanded = True,
            main_align = "start",
            cross_align = "center",
            children = [
                logo_box,
                render.Box(
                    width = 24,
                    height = 12,
                    child = render.Text(content = code[:3], font = TEAM_FONT, color = color),
                ),
                render.Box(
                    width = 24,
                    height = 12,
                    child = render.Text(content = value, font = value_font, color = color),
                ),
            ],
        ),
    )

def fetch_logo(url):
    if url == "":
        return None
    resp = http.get(url, ttl_seconds = 86400)
    if resp.status_code != 200:
        return None
    return resp.body()

def message(text):
    return render.Root(
        child = render.Box(
            child = render.WrappedText(content = text, font = STATUS_FONT, align = "center"),
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "team",
                name = "Team",
                desc = "Show only this team, or all teams.",
                icon = "users",
                options = get_team_options(),
                default = "all",
            ),
            schema.Dropdown(
                id = "displayType",
                name = "Display Type",
                desc = "Style of how the scores are displayed.",
                icon = "gear",
                options = [
                    schema.Option(display = "Team Colors", value = "colors"),
                    schema.Option(display = "Black", value = "black"),
                ],
                default = "colors",
            ),
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Used to show game times in your local timezone.",
                icon = "locationDot",
            ),
        ],
    )

def get_team_options():
    options = [schema.Option(display = "All teams", value = "all")]
    for t in fetch_current_teams():
        options.append(schema.Option(display = t["name"], value = t["id"]))
    return options

def teams_url(season_id):
    return (
        "https://lscluster.hockeytech.com/feed/index.php?feed=modulekit&view=teamsbyseason" +
        "&season_id=" + season_id + "&key=" + KEY + "&client_code=" + CLIENT
    )

def fetch_current_teams():
    # Newest season first. A season can be published before its teams are
    # entered, which returns an empty list, so fall back to the previous one.
    for season_id in fetch_season_ids()[:4]:
        resp = http.get(teams_url(season_id), ttl_seconds = 86400)
        if resp.status_code != 200:
            continue
        teams = json.decode(resp.body())["SiteKit"]["Teamsbyseason"]
        if len(teams) > 0:
            return teams
    return []

def fetch_season_ids():
    resp = http.get(SEASONS_URL, ttl_seconds = 86400)
    if resp.status_code != 200:
        return []
    ids = [int(s["season_id"]) for s in json.decode(resp.body())["SiteKit"]["Seasons"]]
    return [str(i) for i in sorted(ids, reverse = True)]
