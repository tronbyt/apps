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

# Standings, for the four-part record. The scorebar only carries total wins,
# so it cannot tell a regulation win (3 points) from an overtime one (2).
STANDINGS_URL = (
    "https://lscluster.hockeytech.com/feed/index.php?feed=modulekit&view=statviewtype" +
    "&stat=conference&type=standings&key=" + KEY + "&client_code=" + CLIENT + "&season_id="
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

# The NHL Scores app's other display types: Stadium is a green scoreboard with
# a grey frame, Retro is amber text with full team names and no logos.
STADIUM_BG = "#0f3027"
STADIUM_BORDER = "#345252"
STADIUM_FONT = "tb-8"
RETRO_TEXT = "#ffe065"
LOGO_SHADE = "#000a"
RETRO_NAME_MAX = 10  # letters that fit beside the narrowest score column

# The NHL Scores app's fonts.
LEAGUE_FONT = "tb-8"
STATUS_FONT = "CG-pixel-3x5-mono"
TEAM_FONT = "Dina_r400-6"

# Columns right of the 16px logo: the abbreviation, then a score or record.
SCORE_WIDTH = 24
MAX_RECORD_WIDTH = 30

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
    record_type = config.get("recordType", "four")

    if live != None:
        return render.Root(child = scoreboard(live, "live", now, tz, style, record_type))

    fresh_final = past != None and now - parse_start(past) < time.parse_duration(FINAL_HOLD)
    if fresh_final and upcoming != None:
        return render.Root(
            delay = PAIR_FRAME_MS,
            child = render.Animation(children = [
                scoreboard(past, "final", now, tz, style, record_type),
                scoreboard(upcoming, "next", now, tz, style, record_type),
            ]),
        )
    if upcoming != None and not fresh_final:
        return render.Root(child = scoreboard(upcoming, "next", now, tz, style, record_type))
    if past != None:
        return render.Root(child = scoreboard(past, "final", now, tz, style, record_type))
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

def fetch_standings(season_id):
    # Team ID -> [RW, OTW, OTL, RL], or {} when the feed has nothing usable.
    if not season_id:
        return {}
    resp = http.get(STANDINGS_URL + season_id, ttl_seconds = 300)
    if resp.status_code != 200:
        return {}
    records = {}
    for row in json.decode(resp.body()).get("SiteKit", {}).get("Statviewtype", []):
        parts = [row.get(key, "") for key in ["regulation_wins", "non_reg_wins", "non_reg_losses", "losses"]]
        if "team_id" in row and all_digits(parts):
            records[row["team_id"]] = parts
    return records

def all_digits(parts):
    for part in parts:
        if not part.isdigit():
            return False
    return True

def record(game, side, standings):
    # The PWHL awards 3-2-1-0 points, so its own record has four parts:
    # regulation wins, overtime/shootout wins, overtime/shootout losses and
    # regulation losses. That needs the standings; without them (or when the
    # three-part record is chosen) this is the scorebar's W-L-OTL, which has
    # three parts and so cannot be mistaken for it.
    parts = standings.get(game.get(side + "ID", ""))
    if parts != None:
        return parts
    parts = [game.get(side + key, "") for key in ["Wins", "RegulationLosses", "OTLosses", "ShootoutLosses"]]
    if not all_digits(parts):
        return []
    return [parts[0], parts[1], str(int(parts[2]) + int(parts[3]))]

def record_geometry(records, room):
    # Four numbers and three dashes outgrow the 24px score column once a
    # count reaches double digits, so both bands share a dash width and a
    # column width sized for the longer record. If that is wider than the
    # room there is, the dashes shrink to dots. Returns (dash, column).
    digits = max([len("".join(parts)) for parts in records])
    count = max([len(parts) for parts in records])
    if count == 3 and digits <= 5:
        dash = 3
    else:
        dash = 2 if digits <= 5 else 1
    width = digits * 4 + (count - 1) * (dash + 1)
    if width > room:
        dash = 1
        width = digits * 4 + (count - 1) * (dash + 1)
    return dash, min(max(width, SCORE_WIDTH), MAX_RECORD_WIDTH)

def record_widget(parts, dash, color):
    children = []
    for i, part in enumerate(parts):
        if i > 0:
            children.append(render.Padding(
                pad = (0, 0, 1, 0),
                child = render.Box(width = dash, height = 1, color = color),
            ))
        children.append(render.Text(content = part, font = STATUS_FONT, color = color))
    return render.Row(cross_align = "center", children = children)

# ---------------------------------------------------------------------------
# Layouts, taken from the NHL Scores app. Like that app they are drawn at
# 64x32 only, so a 128x64 display shows them pixel-doubled with the same fonts.
# Every display type has the same 8px shelf on top: league name left, game
# status right. Below it, by display type:
#   colors, black  two 12px bands: 16px logo, abbreviation, score
#   logos          two 12px bands: a 30px logo cropped to the band, score
#   horizontal     two 32x24 tiles side by side: logo with the score over it
#   stadium        two framed rows: abbreviation and score cells
#   retro          two 12px bands: team name and score, no logo
# Before a game the score is replaced by each team's record, which takes up
# to 6px from the column beside it when the record needs it.

def scoreboard(game, kind, now, tz, style, record_type):
    away_value, home_value = game["VisitorGoals"], game["HomeGoals"]
    away_color, home_color = WHITE, WHITE
    value_width = SCORE_WIDTH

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

    if style == "retro":
        away_color, home_color = RETRO_TEXT, RETRO_TEXT

    if kind == "next":
        standings = fetch_standings(game.get("SeasonID", "")) if record_type == "four" else {}
        away_record, home_record = record(game, "Visitor", standings), record(game, "Home", standings)
        room = MAX_RECORD_WIDTH
        if style == "retro":
            # Leave room for the longer team name, which has no smaller font.
            longest = max([len(game.get(side + "Nickname", "")) for side in ["Visitor", "Home"]])
            room = canvas.width() - 4 * min(longest, RETRO_NAME_MAX)
        dash, value_width = record_geometry([away_record, home_record], room)
        away_value = record_widget(away_record, dash, away_color)
        home_value = record_widget(home_record, dash, home_color)
    else:
        value_font = STATUS_FONT if style == "retro" else TEAM_FONT
        away_value = render.Text(content = away_value, font = value_font, color = away_color)
        home_value = render.Text(content = home_value, font = value_font, color = home_color)

    teams = [
        struct(code = game["VisitorCode"], name = game.get("VisitorNickname", ""), logo_url = game["VisitorLogo"], value = away_value, color = away_color),
        struct(code = game["HomeCode"], name = game.get("HomeNickname", ""), logo_url = game["HomeLogo"], value = home_value, color = home_color),
    ]

    if style == "horizontal":
        body = [render.Row(children = [logo_tile(team) for team in teams])]
    elif style == "stadium":
        body = stadium_rows(teams)
    elif style == "retro":
        body = [retro_band(team, value_width) for team in teams]
    elif style == "logos":
        body = [logo_band(team) for team in teams]
    else:
        body = [team_band(team, value_width, style) for team in teams]

    return render.Column(
        expanded = True,
        main_align = "center",
        children = [shelf(status, style)] + body,
    )

def shelf(status, style):
    return render.Box(
        width = canvas.width(),
        height = 8,
        color = STADIUM_BORDER if style == "stadium" else "#000",
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = [
                render.Padding(
                    pad = (1, 0, 0, 0),
                    child = render.Text(
                        content = LEAGUE_DISPLAY,
                        font = LEAGUE_FONT,
                        color = RETRO_TEXT if style == "retro" else LEAGUE_COLOR,
                    ),
                ),
                render.Text(content = status, font = STATUS_FONT, color = RETRO_TEXT if style == "retro" else WHITE),
            ],
        ),
    )

def band_color(code, style):
    return NEUTRAL_BG if style in ["black", "retro"] else TEAM_COLORS.get(code, NEUTRAL_BG)

def logo_image(team, size):
    logo = fetch_logo(team.logo_url)
    if logo == None:
        return render.Box(width = size, height = size)
    return render.Image(src = logo, width = size, height = size)

def band(color, children):
    return render.Box(
        width = canvas.width(),
        height = 12,
        color = color,
        child = render.Row(expanded = True, main_align = "start", cross_align = "center", children = children),
    )

def team_band(team, value_width, style):
    return band(band_color(team.code, style), [
        render.Box(width = 16, height = 12, child = logo_image(team, 16)),
        render.Box(
            width = canvas.width() - 16 - value_width,
            height = 12,
            child = render.Text(content = team.code[:3], font = TEAM_FONT, color = team.color),
        ),
        render.Box(width = value_width, height = 12, child = team.value),
    ])

def logo_band(team):
    return band(band_color(team.code, "logos"), [
        render.Box(width = 30, height = 12, child = logo_image(team, 30)),
        render.Box(width = canvas.width() - 30, height = 12, child = team.value),
    ])

def logo_tile(team):
    width = canvas.width() // 2
    return render.Box(
        width = width,
        height = 24,
        color = band_color(team.code, "horizontal"),
        child = render.Stack(children = [
            render.Box(width = width, height = 24, child = logo_image(team, 32)),
            render.Padding(
                pad = (0, 16, 0, 0),
                child = render.Box(width = width, height = 8, color = LOGO_SHADE, child = team.value),
            ),
        ]),
    )

def stadium_cell(child):
    return render.Box(
        width = 31,
        height = 10,
        child = render.Box(width = 29, height = 10, color = STADIUM_BG, child = child),
    )

def stadium_row(team, height):
    return render.Box(
        width = canvas.width(),
        height = height,
        color = STADIUM_BORDER,
        child = render.Row(
            expanded = True,
            main_align = "center",
            cross_align = "center",
            children = [
                stadium_cell(render.Text(content = team.code[:3], font = STADIUM_FONT, color = team.color)),
                stadium_cell(team.value),
            ],
        ),
    )

def stadium_rows(teams):
    # 12 + 1 + 10 + 1 rows, as in NHL Scores: the frame is 1px around the
    # cells and 2px between the two teams.
    line = render.Box(width = canvas.width(), height = 1, color = STADIUM_BORDER)
    return [stadium_row(teams[0], 12), line, stadium_row(teams[1], 10), line]

def retro_band(team, value_width):
    # A name that does not fit beside the record is cut short and marked.
    name_width = canvas.width() - value_width
    name = team.name.upper() or team.code
    limit = name_width // 4
    if len(name) > limit:
        name = name[:limit - 1] + "_"
    return band(band_color(team.code, "retro"), [
        render.Box(width = name_width, height = 12, child = render.Text(content = name, font = STATUS_FONT, color = team.color)),
        render.Box(width = value_width, height = 12, child = team.value),
    ])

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
                    schema.Option(display = "Logos", value = "logos"),
                    schema.Option(display = "Horizontal", value = "horizontal"),
                    schema.Option(display = "Stadium", value = "stadium"),
                    schema.Option(display = "Retro", value = "retro"),
                ],
                default = "colors",
            ),
            schema.Dropdown(
                id = "recordType",
                name = "Record",
                desc = "Team record shown before a game.",
                icon = "listOl",
                options = [
                    schema.Option(display = "RW-OTW-OTL-RL (3-2-1-0 points)", value = "four"),
                    schema.Option(display = "W-L-OTL", value = "three"),
                ],
                default = "four",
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
