"""
Applet: Grades Reviews
Summary: Star rating and new reviews
Description: Shows a business's star rating, review count, how many reviews need a reply and the newest review from Grades.com, a review management platform.
Author: Grades.com
"""

load("encoding/base64.star", "base64")
load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "render")
load("schema.star", "schema")

API_BASE = "https://app.grades.com/api/v1"
KEY_PAGE = "my.grades.com/connect"

# Polite caching: the business list rarely changes, ratings and reviews are rechecked every 10 minutes.
COMPANIES_TTL = 60 * 60
STATS_TTL = 10 * 60
REVIEWS_TTL = 10 * 60

PURPLE = "#8f6cff"
GOLD = "#fbbf24"
DIM = "#3a3a3a"
WHITE = "#ffffff"
GRAY = "#a9b3c7"
ORANGE = "#ff8c1a"
RED = "#ff5050"

SNIPPET_LIMIT = 140
UUID_CHARS = "0123456789abcdefABCDEF-"

# Shown when no API key is set. Every screen built from it says SAMPLE.
SAMPLE = {
    "name": "Sample Dental",
    "rating": 4.7,
    "total": 1234,
    "unanswered": 3,
    "review": {
        "rating": 5,
        "author": "Jane D.",
        "text": "Friendly team, quick visit and a clear explanation of every step.",
    },
}

# 5x5 star icons (gold, half gold, dim) as PNG.
STAR_IMAGES = {
    "full": base64.decode("iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAAHklEQVR4nGNggILf+1X+MyADkAAMYwjglEARQGYDAAG7LdEGOZopAAAAAElFTkSuQmCC"),
    "half": base64.decode("iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAAJUlEQVR4nGNggILf+1X+MyADkAAIW1lZ/UcRgAliSGAIgNgwlQAMwiaxrouA+QAAAABJRU5ErkJggg=="),
    "empty": base64.decode("iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAAHUlEQVR4nGNggAIrK6v/DMgAJADDGAI4JVAEkNkAmq8a0SiZJmsAAAAASUVORK5CYII="),
}

# ---------------------------------------------------------------------------
# Pure helpers (no network): tested by the repo's offline test harness.
# ---------------------------------------------------------------------------

def clean(text, limit = 0):
    """Customer-written text as one plain line, cut to limit characters."""
    if text == None:
        return ""
    words = str(text).split()
    out = " ".join(words)
    if limit and len(out) > limit:
        out = out[:limit - 3].rstrip() + "..."
    return out

def valid_uuid(value):
    if type(value) != "string" or len(value) < 8 or len(value) > 64:
        return False
    for ch in value.elems():
        if ch not in UUID_CHARS:
            return False
    return True

def to_number(value):
    """A float from an int, float or numeric string, or None."""
    if value == None or type(value) == "bool":
        return None
    if type(value) in ("int", "float"):
        return float(value)
    if type(value) == "string":
        s = value.strip()
        if s == "":
            return None
        digits = s.replace(".", "", 1)
        if digits.startswith("-"):
            digits = digits[1:]
        if not digits.isdigit():
            return None
        return float(s)
    return None

def to_int(value):
    n = to_number(value)
    if n == None:
        return 0
    return int(n)

def fmt_rating(value):
    n = to_number(value)
    if n == None:
        return "-.-"
    tenths = int(n * 10 + 0.5)
    return "%d.%d" % (tenths // 10, tenths % 10)

def fmt_count(value):
    """1234 -> "1,234"."""
    n = to_int(value)
    if n < 0:
        n = 0
    s = str(n)
    parts = []
    for _ in range(10):
        if len(s) <= 3:
            break
        parts.insert(0, s[-3:])
        s = s[:-3]
    parts.insert(0, s)
    return ",".join(parts)

def star_fills(rating):
    """Five values, each "full", "half" or "empty", for a rating rounded to the nearest half star."""
    n = to_number(rating)
    halves = 0
    if n != None:
        halves = int(n * 2 + 0.5)
    halves = max(0, min(10, halves))
    fills = []
    for i in range(5):
        left = halves - i * 2
        if left >= 2:
            fills.append("full")
        elif left == 1:
            fills.append("half")
        else:
            fills.append("empty")
    return fills

def business_name(company):
    name = clean(company.get("name") or "Business", 60)
    nick = clean(company.get("location_nickname") or "", 40)
    if nick and nick.lower() not in name.lower():
        name = "%s (%s)" % (name, nick)
    return name

def pick_company(companies, wanted):
    """The company with uuid wanted, or the first one when wanted is empty. None when not found."""
    usable = [c for c in companies if type(c) == "dict" and valid_uuid(c.get("uuid"))]
    if not usable:
        return None
    if not wanted:
        return usable[0]
    for c in usable:
        if c.get("uuid") == wanted:
            return c
    return None

def review_snippet(review):
    """One line for the newest review, e.g. "5/5 Jane D.: Great service"."""
    if type(review) != "dict":
        return ""
    rating = to_number(review.get("rating"))
    if rating != None:
        lead = "%d/5" % int(rating + 0.5)
    elif review.get("recommendation") == "positive":
        lead = "Recommends"
    elif review.get("recommendation") == "negative":
        lead = "Does not recommend"
    else:
        lead = "Review"
    who = clean(review.get("author") or "A customer", 30)
    text = clean(review.get("text"), SNIPPET_LIMIT)
    if text:
        return "%s %s: %s" % (lead, who, text)
    return "%s %s" % (lead, who)

def reply_text(unanswered, count_text = ""):
    """The reply count label, shortened when it would not fit next to the review count."""
    if unanswered <= 0:
        return ""
    label = "%s to reply" % fmt_count(unanswered)
    if len(count_text) + len(label) > 15:
        label = "%s reply" % fmt_count(unanswered)
    return label

def build_model(company, stats, unanswered, newest, sample = False):
    """Everything the screen shows, as plain strings and numbers."""
    total = to_int(stats.get("total"))
    model = {
        "header": "SAMPLE DATA" if sample else business_name(company),
        "header_color": GOLD if sample else PURPLE,
        "rating": fmt_rating(stats.get("average_rating")) if total > 0 else "-.-",
        "stars": star_fills(stats.get("average_rating") if total > 0 else None),
        "count": fmt_count(total),
        "count_label": "review" if total == 1 else "reviews",
        "reply": reply_text(unanswered, fmt_count(total)),
        "snippet": review_snippet(newest) if newest else "No reviews yet",
        "sample": sample,
    }
    if sample:
        model["snippet"] = "SAMPLE " + model["snippet"]
    return model

def sample_model():
    return build_model(
        {"name": SAMPLE["name"]},
        {"total": SAMPLE["total"], "average_rating": SAMPLE["rating"]},
        SAMPLE["unanswered"],
        SAMPLE["review"],
        sample = True,
    )

def error_for_status(status):
    if status == 401:
        return "API key not accepted"
    if status == 403:
        return "Key needs companies:read and reviews:read"
    if status == 404:
        return "Business not found"
    if status == 429:
        return "Busy, will retry soon"
    return "Grades.com error %d" % status

# ---------------------------------------------------------------------------
# Grades.com Reviews API (read-only)
# ---------------------------------------------------------------------------

def api_get(api_key, path, ttl):
    resp = http.get(
        API_BASE + path,
        headers = {
            "Authorization": "Bearer " + api_key,
            "Accept": "application/json",
        },
        ttl_seconds = ttl,
    )
    if resp.status_code != 200:
        return None, error_for_status(resp.status_code)
    body = json.decode(resp.body(), None)
    if type(body) != "dict":
        return None, "Unreadable answer"
    return body, None

def list_companies(api_key):
    body, err = api_get(api_key, "/companies?limit=100", COMPANIES_TTL)
    if err:
        return None, err
    data = body.get("data")
    if type(data) != "list":
        return [], None
    return data, None

def load_model(api_key, wanted, show_reply, show_newest):
    """(model, error message). Makes at most four cached requests."""
    companies, err = list_companies(api_key)
    if err:
        return None, err
    company = pick_company(companies, wanted)
    if company == None:
        if wanted and companies:
            return None, "Business not found on this key"
        return None, "No businesses on this key yet"

    path = "/companies/" + company["uuid"]
    body, err = api_get(api_key, path + "/stats", STATS_TTL)
    if err:
        return None, err
    stats = body.get("data")
    if type(stats) != "dict":
        stats = {}

    unanswered = 0
    if show_reply:
        body, err = api_get(api_key, path + "/reviews?needs_reply=true&limit=1&include_total_quantity=true", REVIEWS_TTL)
        if err:
            return None, err
        meta = body.get("meta")
        if type(meta) == "dict":
            unanswered = to_int(meta.get("total"))

    newest = None
    if show_newest:
        body, err = api_get(api_key, path + "/reviews?limit=1", REVIEWS_TTL)
        if err:
            return None, err
        data = body.get("data")
        if type(data) == "list" and data:
            newest = data[0]

    model = build_model(company, stats, unanswered, newest)
    if not show_newest:
        model["snippet"] = ""
    return model, None

# ---------------------------------------------------------------------------
# Screens
# ---------------------------------------------------------------------------

def stars_widget(fills):
    children = []
    for i, fill in enumerate(fills):
        if i > 0:
            children.append(render.Box(width = 1, height = 5))
        children.append(render.Image(src = STAR_IMAGES[fill], width = 5, height = 5))
    return render.Row(children = children)

def line(text, color, font = "tom-thumb", height = 7, scroll = False):
    widget = render.Text(content = text, font = font, color = color)
    if scroll:
        widget = render.Marquee(width = 64, child = widget, offset_start = 0, offset_end = 0)
    return render.Box(width = 64, height = height, child = render.Padding(pad = (1, 0, 0, 0), child = widget), padding = 0)

def main_screen(model):
    header = render.Box(
        width = 64,
        height = 7,
        child = render.Row(
            expanded = True,
            main_align = "start",
            children = [render.Padding(pad = (1, 0, 0, 0), child = render.Marquee(
                width = 63,
                child = render.Text(content = model["header"], font = "tom-thumb", color = model["header_color"]),
            ))],
        ),
    )

    rating_row = render.Box(
        width = 64,
        height = 9,
        child = render.Row(
            expanded = True,
            main_align = "start",
            cross_align = "center",
            children = [
                render.Padding(pad = (1, 0, 2, 0), child = render.Text(content = model["rating"], font = "tb-8", color = WHITE)),
                stars_widget(model["stars"]),
            ],
        ),
    )

    count_children = [render.Text(content = model["count"], font = "tom-thumb", color = WHITE)]
    if model["reply"]:
        count_children.append(render.Text(content = model["reply"], font = "tom-thumb", color = ORANGE))
    else:
        count_children.append(render.Text(content = model["count_label"], font = "tom-thumb", color = GRAY))
    count_row = render.Box(
        width = 64,
        height = 7,
        child = render.Padding(pad = (1, 0, 1, 0), child = render.Row(
            expanded = True,
            main_align = "space_between",
            children = count_children,
        )),
    )

    rows = [header, rating_row, count_row]
    if model["snippet"]:
        rows.append(render.Box(width = 64, height = 9, child = render.Marquee(
            width = 64,
            offset_start = 32,
            offset_end = 0,
            child = render.Text(content = model["snippet"], font = "tb-8", color = GRAY),
        )))
    return render.Root(delay = 60, show_full_animation = True, child = render.Column(children = rows))

def message_screen(message, color = RED):
    return render.Root(
        child = render.Column(
            children = [
                render.Padding(pad = (1, 0, 0, 1), child = render.Text(content = "Grades.com", font = "tom-thumb", color = PURPLE)),
                render.Padding(pad = (1, 0, 0, 0), child = render.WrappedText(
                    content = message,
                    font = "tom-thumb",
                    color = color,
                    width = 62,
                )),
            ],
        ),
    )

def main(config):
    api_key = (config.str("api_key", "") or "").strip()
    if not api_key:
        return main_screen(sample_model())

    wanted = (config.str("business", "") or "").strip()
    if wanted and not valid_uuid(wanted):
        wanted = ""
    model, err = load_model(
        api_key,
        wanted,
        config.bool("show_reply", True),
        config.bool("show_newest", True),
    )
    if err:
        return message_screen(err)
    return main_screen(model)

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

def business_options(api_key):
    """Generated field: a business picker filled from the key's businesses."""
    api_key = (api_key or "").strip()
    if not api_key:
        return []
    companies, err = list_companies(api_key)
    if err or not companies:
        return []
    options = []
    for c in companies:
        if type(c) == "dict" and valid_uuid(c.get("uuid")):
            options.append(schema.Option(display = business_name(c), value = c["uuid"]))
    if not options:
        return []
    return [
        schema.Dropdown(
            id = "business",
            name = "Business",
            desc = "The business to show.",
            icon = "store",
            default = options[0].value,
            options = options,
        ),
    ]

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "api_key",
                name = "Grades.com API key",
                desc = "Create a key with companies:read and reviews:read at " + KEY_PAGE + ". Without a key the app shows sample data.",
                icon = "key",
                secret = True,
            ),
            schema.Generated(
                id = "business",
                source = "api_key",
                handler = business_options,
            ),
            schema.Toggle(
                id = "show_reply",
                name = "Reviews to reply to",
                desc = "Show how many reviews need a reply.",
                icon = "reply",
                default = True,
            ),
            schema.Toggle(
                id = "show_newest",
                name = "Newest review",
                desc = "Scroll the newest review along the bottom.",
                icon = "comment",
                default = True,
            ),
        ],
    )
