"""
Applet: Real Facts
Summary: Absurd facts that sound real
Description: Uses Google Gemini to make up an amusing, absurd fact that sounds real but isn't. Needs your own Gemini API key. If Gemini doesn't answer, the app is skipped.
Author: Jeremy Blaker
"""

load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")

TITLE = "#1 Real Facts"

GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent"

# Lite, not flash-latest: flash is a slow thinking model that often hangs or
# 503s on the free tier, which makes the render time out.

# Cache answers so a free-tier key isn't spent on every render.
CACHE_TTL = 600

PROMPT = (
    "Write one amusing, absurd, completely made-up fact that sounds real but is false. " +
    "Mix up the topic each time: animals, history, food, science, geography, famous people or everyday objects. " +
    "State it confidently like a trivia fact. Under 140 characters, one sentence, plain text, no quotes, no markdown, no preamble."
)

WIDTH, HEIGHT = canvas.size()
SCALE = 2 if canvas.is2x() else 1
TITLE_FONT = "terminus-12" if canvas.is2x() else "tom-thumb"
BODY_FONT = "terminus-16" if canvas.is2x() else "tb-8"
TITLE_HEIGHT = 8 * SCALE

def main(config):
    """Render a fake fact from Gemini, or skip the app if none is available.

    Args:
        config: App config holding the user's Gemini API key.

    Returns:
        A render.Root, or [] to skip this cycle.
    """
    fact = fetch_fact(config.get("api_key"))
    if not fact:
        return []

    return render.Root(
        delay = 100 // SCALE,
        show_full_animation = True,
        child = render.Column(
            children = [
                render.Box(
                    width = WIDTH,
                    height = TITLE_HEIGHT,
                    color = "#8B0000",
                    child = render.Text(TITLE, font = TITLE_FONT, color = "#FFD700"),
                ),
                render.Marquee(
                    width = WIDTH,
                    height = HEIGHT - TITLE_HEIGHT,
                    scroll_direction = "vertical",
                    offset_start = HEIGHT - TITLE_HEIGHT,
                    child = render.WrappedText(fact, width = WIDTH, font = BODY_FONT),
                ),
            ],
        ),
    )

def fetch_fact(api_key):
    """Ask Gemini for a fake fact.

    Args:
        api_key: The user's Gemini API key; may be None or empty.

    Returns:
        The fact as a string, or None on any failure (no key, HTTP error,
        timeout, quota, blocked or malformed response).
    """
    if not api_key:
        return None

    resp = http.post(
        GEMINI_URL,
        headers = {"x-goog-api-key": api_key, "Content-Type": "application/json"},
        json_body = {
            "contents": [{"parts": [{"text": PROMPT}]}],
            "generationConfig": {"temperature": 1.5, "maxOutputTokens": 200},
        },
        ttl_seconds = CACHE_TTL,
    )
    if resp.status_code != 200:
        return None

    # Untrusted response: walk it defensively since Starlark can't catch errors.
    body = resp.json()
    candidates = body.get("candidates") if type(body) == "dict" else None
    if type(candidates) != "list" or not candidates or type(candidates[0]) != "dict":
        return None
    content = candidates[0].get("content")
    parts = content.get("parts") if type(content) == "dict" else None
    if type(parts) != "list":
        return None

    text = "".join([p["text"] for p in parts if type(p) == "dict" and type(p.get("text")) == "string"])
    text = " ".join(text.split()).strip("\"' ")
    return text or None

def get_schema():
    """Define the app's settings.

    Returns:
        A schema.Schema with the Gemini API key field.
    """
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "api_key",
                name = "Gemini API key",
                desc = "Free key from aistudio.google.com/apikey",
                icon = "key",
                secret = True,
            ),
        ],
    )
