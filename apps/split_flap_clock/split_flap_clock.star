load("random.star", "random")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

# --- Constants ---
CHAR_SET = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'!?[]{}()<> "

# Black & White shuffles through letters, digits and blanks only, never a colour flap.
MONO_CHAR_SET = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'!? "
COLOR_CHARS = "[]{}()<>"
COLOR_MAP = {
    "[": "#E53935",
    "]": "#FB8C00",
    "{": "#FDD835",
    "}": "#43A047",
    "(": "#1E88E5",
    ")": "#3949AB",
    "<": "#8E24AA",
    ">": "#FFFFFF",
}
COLS, ROWS = 7, 3

# Word mode spells the time out like the Word Clock app, so it needs a wider row:
# narrower flaps give 9 columns, enough for "SEVENTEEN" or "HALF PAST".
WORD_COLS = 9
TRANSITION_FRAMES, HOLD_FRAMES = 150, 100  # Longer hold for clock, longer transition to prevent snapping
CYCLE_FRAMES = TRANSITION_FRAMES + HOLD_FRAMES

# Every image runs 700 frames at 50ms, 35s. The server cuts the animation at the app's
# display time, so with Flip Once any slot up to 35s gets one flip and then a still
# board, and a minute change inside the slot gets its own flip at the right moment.
FRAME_MS = 50
TOTAL_FRAMES = 700

# Time in words, after Word Clock's American English tables.
NUMBERS = [
    "",
    "one",
    "two",
    "three",
    "four",
    "five",
    "six",
    "seven",
    "eight",
    "nine",
    "ten",
    "eleven",
    "twelve",
    "thirteen",
    "fourteen",
    "fifteen",
    "sixteen",
    "seventeen",
    "eighteen",
    "nineteen",
]
TENS = ["", "", "twenty", "thirty", "forty", "fifty"]

# --- UI Components ---
def render_flap(char, scale, width, height, translucent_split):
    font = "terminus-16" if scale == 2 else ("5x8" if width < 9 else "tb-8")
    inner_w, inner_h = width - 2 * scale, height - 2 * scale
    color = COLOR_MAP.get(char)
    plate_color = color if color else "#222"
    split_color = "#00000088" if translucent_split else "#000"

    stack_children = [render.Box(width = inner_w, height = inner_h)]
    if not color:
        stack_children.append(render.Box(child = render.Text(content = char, font = font, color = "#eee")))

    # Split line
    stack_children.append(
        render.Padding(
            pad = (0, inner_h // 2, 0, 0),
            child = render.Box(width = inner_w, height = 1, color = split_color),
        ),
    )

    return render.Box(
        width = width,
        height = height,
        padding = 1 * scale,
        color = "#111",
        child = render.Box(width = inner_w, height = inner_h, color = plate_color, child = render.Stack(children = stack_children)),
    )

# --- Logic Helpers ---
def center_text(text, width):
    text = text.strip()
    if not text:
        return " " * width
    pad = width - len(text)
    if pad <= 0:
        return text[:width]
    left = pad // 2
    return (" " * left + text + " " * (pad - left))[:width]

def number_words(n):
    if n < 20:
        return NUMBERS[n]
    if n % 10 == 0:
        return TENS[n // 10]
    return TENS[n // 10] + "-" + NUMBERS[n % 10]

def hour_word(hour):
    h = hour % 12
    return NUMBERS[12 if h == 0 else h]

def minute_phrasings(minute):
    """Ways to say the minutes, as (words, says the next hour, comes before the hour)."""
    if minute == 0:
        return [(["o'clock"], False, False), ([], False, False)]
    out = []
    if minute < 10:
        out.append((["oh " + NUMBERS[minute]], False, False))
    else:
        out.append(([number_words(minute)], False, False))
    if minute < 11 or minute == 15:
        word = "quarter" if minute == 15 else NUMBERS[minute]
        out.append(([word + " past"], False, True))
        out.append(([word + " after"], False, True))
    if minute == 30:
        out.append((["half past"], False, True))
        out.append((["half"], False, True))
    if minute in (40, 45) or minute >= 50:
        word = "quarter" if minute == 45 else number_words(60 - minute)
        out.append(([word + " til"], True, True))
        out.append(([word + " to"], True, True))
    return out

def word_time(now, random_phrasing):
    """The current time as words, like Word Clock: basic reads "three forty-five",
    random may read "quarter til four" or "three forty-five"."""
    hour, minute = now.hour, now.minute
    if minute == 0 and hour % 12 == 0:
        special = "noon" if hour == 12 else "midnight"
        if not random_phrasing:
            return [special]
        return [[special], ["twelve"], ["twelve", "o'clock"]][random.number(0, 2)]

    options = minute_phrasings(minute)
    if random_phrasing:
        words, next_hour, before = options[random.number(0, len(options) - 1)]
    else:
        words, next_hour, before = options[0]

    hw = hour_word(hour + 1 if next_hour else hour)
    return words + [hw] if before else [hw] + words

def layout_words(words, cols, rows):
    """Puts each phrase on its own rows, wrapping a long one (hyphenated numbers break
    at the hyphen), and centers the result."""
    lines = []
    for phrase in words:
        line = ""
        for t in phrase.upper().replace("-", " ").split():
            if line and len(line) + 1 + len(t) <= cols:
                line = line + " " + t
            else:
                if line:
                    lines.append(line)
                line = t
        if line:
            lines.append(line)
    lines = lines[:rows]

    top = (rows - len(lines)) // 2
    lines = [""] * top + lines + [""] * (rows - top - len(lines))
    return [center_text(line, cols) for line in lines]

def use_colors(config):
    return config.bool("random_colors") and config.get("theme", "classic") != "bw"

def color_spaces(line):
    processed = ""
    for c in line.elems():
        processed += COLOR_CHARS[random.number(0, 7)] if c == " " else c
    return processed

def prepare_word_message(config, now):
    lines = layout_words(word_time(now, config.get("word_style", "basic") == "random"), WORD_COLS, ROWS)
    message = ""
    for line in lines:
        message += color_spaces(line) if use_colors(config) else line
    return message

def prepare_clock_message(config, now):
    t_str = now.format("15:04" if config.bool("24h") else "3:04")

    line1 = now.format("Jan 02").upper()
    line2 = t_str
    line3 = now.format("Monday").upper()
    if len(line3) > COLS:
        line3 = now.format("Mon").upper()

    message = ""
    for line in [line1, line2, line3]:
        line = center_text(line, COLS)
        if use_colors(config):
            line = color_spaces(line)
        message += line
    return message

# --- Main Logic ---
def main(config):
    SCALE = 2 if canvas.is2x() else 1
    words = config.get("display", "date_time") == "words"
    cols = WORD_COLS if words else COLS
    FLAP_W, FLAP_H = (7 if words else 9) * SCALE, 10 * SCALE

    mono = config.get("theme", "classic") == "bw"
    char_set = MONO_CHAR_SET if mono else CHAR_SET
    n = cols * ROWS

    def message_at(t):
        return prepare_word_message(config, t) if words else prepare_clock_message(config, t)

    # The image is rendered once and then shown for a while, so if the minute changes
    # while it is up, the board flips to the next minute at that moment.
    # If the minute turns before the opening flip would settle, open on the next
    # minute instead: a few seconds early beats a minute late.
    now = time.now()
    boundary = (60 - now.second) * 1000 // FRAME_MS
    if boundary < TRANSITION_FRAMES:
        now = now + time.second * (60 - now.second)
        boundary += 60 * 1000 // FRAME_MS
    target_message = message_at(now)
    next_message = message_at(now + time.second * (60 - now.second))

    def board(chars):
        # Word mode's small letters lose a whole row to a solid split line, so it is
        # translucent there: the letter shows through, a little darker.
        rows = []
        for r in range(ROWS):
            row_flaps = [render_flap(chars[r * cols + c], SCALE, FLAP_W, FLAP_H, words) for c in range(cols)]
            rows.append(render.Row(children = row_flaps))
        return render.Box(child = render.Column(children = rows))

    if config.bool("no_animation"):
        if boundary >= TOTAL_FRAMES:
            return render.Root(child = board(target_message))
        first, second = board(target_message), board(next_message)
        frames = [first] * boundary + [second] * (TOTAL_FRAMES - boundary)
        return render.Root(delay = FRAME_MS, child = render.Animation(children = frames))

    speed_map = {"fast": 1, "slow": 4, "medium": 2}
    speed = speed_map.get(config.get("flip_speed", "medium"), 2)
    reveal_type = config.get("reveal_type", "random")

    def flip(i, start_char, target_char, full):
        """One flap's frames for a flip: a full shuffle from a random card, or, at a
        minute change, only as far as the next card it needs."""
        r, c = i // cols, i % cols
        if not full and start_char == target_char:
            return [target_char] * TRANSITION_FRAMES

        curr_idx = random.number(0, len(char_set) - 1) if full else max(char_set.find(start_char), 0)
        if reveal_type == "row":
            delay = r * 10
        elif reveal_type == "wave":
            delay = c * 5
        else:
            delay = random.number(0, 20)
        seq = [char_set[curr_idx]] * delay

        target_idx = max(char_set.find(target_char), 0)
        min_flips = 15 if full else 1
        flips = 0
        for _ in range(300):
            curr_idx = (curr_idx + 1) % len(char_set)
            flips += 1
            for _ in range(speed):
                if len(seq) < TRANSITION_FRAMES:
                    seq.append(char_set[curr_idx])
            if (curr_idx == target_idx and flips >= min_flips) or len(seq) >= TRANSITION_FRAMES:
                break
        return seq + [target_char] * (TRANSITION_FRAMES - len(seq))

    # Timeline of flips: (start frame, full shuffle?). The board flips on arrival and,
    # unless Flip Once is on, re-shuffles every cycle like the original app.
    events = [(0, True)]
    if not config.bool("flip_once"):
        for k in range(1, TOTAL_FRAMES // CYCLE_FRAMES + 1):
            start = k * CYCLE_FRAMES
            if start < TOTAL_FRAMES and abs(start - boundary) >= TRANSITION_FRAMES:
                events.append((start, True))
    if boundary < TOTAL_FRAMES:
        events.append((boundary, False))
    events = sorted(events)

    flap_seqs = []
    for i in range(n):
        seq = []
        for e, (start, full) in enumerate(events):
            current = seq[-1] if seq else " "
            target = next_message[i] if start >= boundary else target_message[i]
            seq += [current] * (start - len(seq))
            end = events[e + 1][0] if e + 1 < len(events) else TOTAL_FRAMES
            seq += flip(i, current, target, full)[:end - start]
        seq += [seq[-1]] * (TOTAL_FRAMES - len(seq))
        flap_seqs.append(seq)

    # Composite. Identical boards are built once; the encoder merges repeated frames.
    frames = []
    cache = {}
    for f in range(TOTAL_FRAMES):
        chars = [seq[f] for seq in flap_seqs]
        key = "".join(chars)
        if key not in cache:
            cache[key] = board(chars)
        frames.append(cache[key])

    return render.Root(delay = FRAME_MS, child = render.Animation(children = frames))

def word_options(display):
    if display != "words":
        return []
    return [
        schema.Dropdown(
            id = "word_style",
            name = "Wording",
            desc = "Basic times vs. surprise me.",
            icon = "shuffle",
            default = "basic",
            options = [schema.Option(display = "Basic", value = "basic"), schema.Option(display = "Random", value = "random")],
        ),
    ]

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "display",
                name = "Display",
                desc = "Date and time, or the time in words like Word Clock.",
                icon = "font",
                default = "date_time",
                options = [schema.Option(display = "Date & Time", value = "date_time"), schema.Option(display = "Time in Words", value = "words")],
            ),
            schema.Generated(id = "word_options", source = "display", handler = word_options),
            schema.Dropdown(
                id = "theme",
                name = "Colors",
                desc = "Black & White never shows a colour flap, even while flipping.",
                icon = "circleHalfStroke",
                default = "classic",
                options = [schema.Option(display = "Classic", value = "classic"), schema.Option(display = "Black & White", value = "bw")],
            ),
            schema.Toggle(id = "no_animation", name = "No Animation", desc = "Show the final board without flipping.", icon = "stop", default = False),
            schema.Toggle(id = "flip_once", name = "Flip Once", desc = "Flip once, then hold until the next rotation.", icon = "pause", default = False),
            schema.Toggle(id = "random_colors", name = "Random Colors", desc = "Replace spaces with color flaps (Classic colors only).", icon = "palette", default = False),
            schema.Toggle(id = "24h", name = "24h Format", desc = "Use 24-hour time (Date & Time only).", icon = "clock", default = False),
            schema.Dropdown(
                id = "flip_speed",
                name = "Flip Speed",
                desc = "Mechanical speed.",
                icon = "gauge",
                default = "medium",
                options = [schema.Option(display = "Fast", value = "fast"), schema.Option(display = "Medium", value = "medium"), schema.Option(display = "Slow", value = "slow")],
            ),
            schema.Dropdown(
                id = "reveal_type",
                name = "Reveal Style",
                desc = "Transition pattern.",
                icon = "stairs",
                default = "random",
                options = [schema.Option(display = "Random", value = "random"), schema.Option(display = "Row by Row", value = "row"), schema.Option(display = "Left-to-Right Wave", value = "wave")],
            ),
        ],
    )
