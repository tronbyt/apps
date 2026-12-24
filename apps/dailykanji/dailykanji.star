"""
Applet: DailyKanji
Summary: Displays a random Kanji
Description: Displays a random Kanji character with translation and stroke order.
Author: Robert Ison
"""

load("cache.star", "cache")
load("encoding/base64.star", "base64")
load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

DEBUG = False
FORCE_FILL = True

STROKE_HOLD_FRAMES = 10  # frames each stroke stays on screen
END_PAUSE_FRAMES = 30  # frames to hold the finished kanji

# Sample fallback kanji data
KANJI_SAMPLE_DATA = """
{
  "character": "同",
  "meaning": {"english": "same, agree, equal"},
  "onyomi": {"romaji": "dou"},
  "kunyomi": {"romaji": "onaji"},
  "strokes": {
    "count": 6,
    "images": [
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_1.svg",
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_2.svg",
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_3.svg",
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_4.svg",
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_5.svg",
      "https://media.kanjialive.com/kanji_strokes/ona(ji)_6.svg"
    ]
  }
}
"""

# URLs
KANJI_IMAGE_LOOKUP_URL = "https://assets.imgix.net/~text?w=150&h=150&txt-size=75&txt-color=ff0&txt-align=left&txt-font=Arial&txt64="
KANJI_ALIVE_URL = "https://kanjialive-api.p.rapidapi.com/api/public/kanji/{}"

# Cache
CACHE_PREFIX = "DailyKanji:v4.1:"
KANJI_TTL = 60 * 60 * 2  # 2 hours

# Stroke SVG color (black would be invisible on the LED matrix)
STROKE_COLOR = "#ffff00"

# Kanji grouped by JLPT level (expandable)
KANJI_BY_LEVEL = {
    5: ["一", "七", "万", "三", "上", "下", "中", "九", "二", "五", "人", "今", "休", "何", "先", "入", "八", "六", "円", "出", "分", "前", "北", "十", "千", "午", "半", "南", "友", "右", "名", "四", "国", "土", "外", "大", "天", "女", "子", "学", "小", "山", "川", "左", "年", "後", "日", "時", "書", "月", "木", "本", "来", "東", "校", "母", "毎", "気", "水", "火", "父", "生", "男", "白", "百", "聞", "行", "西", "見", "話", "語", "読", "車", "金", "長", "間", "雨", "電", "食", "高"],
    4: ["不", "世", "主", "事", "京", "仕", "代", "以", "会", "住", "体", "作", "使", "借", "元", "兄", "公", "写", "冬", "切", "別", "力", "勉", "動", "医", "去", "口", "古", "台", "同", "味", "品", "員", "問", "図", "地", "堂", "場", "売", "夏", "夕", "多", "夜", "妹", "姉", "始", "字", "安", "室", "家", "少", "屋", "工", "帰", "広", "店", "度", "建", "弟", "強", "待", "心", "思", "急", "悪", "意", "手", "持", "教", "文", "料", "新", "方", "旅", "族", "早", "明", "映", "春", "昼", "曜", "有", "服", "朝", "業", "楽", "歌", "止", "正", "歩", "死", "注", "洋", "海", "漢", "牛", "物", "特", "犬", "理", "用", "田", "町", "画", "界", "病", "発", "的", "目", "真", "着", "知", "研", "社", "私", "秋", "究", "空", "立", "答", "紙", "終", "習", "考", "者", "肉", "自", "色", "花", "英", "茶", "親", "言", "計", "試", "買", "貸", "質", "赤", "走", "起", "足", "転", "近", "送", "通", "週", "運", "道", "重", "野", "銀", "開", "院", "集", "青", "音", "題", "風", "飯", "飲", "館", "駅", "験", "魚", "鳥", "黒"],
    3: ["意", "能", "個", "僕", "通", "面", "回", "代", "利", "経", "使", "車", "編", "同", "平", "音", "読", "少", "食", "道", "世", "結", "真", "考", "公", "野"],
    2: ["信", "多", "更", "活", "選", "題", "屋", "論", "済", "有", "身", "線", "味", "著", "顔", "売", "空", "続", "第", "様", "海", "始", "校", "英", "勝"],
    1: ["想", "原", "指", "円", "店", "死", "容", "流", "過", "保", "町", "足", "介", "料", "安", "着", "健", "調", "芸", "違", "研", "古", "参", "番", "館"],
}

# Map dropdown values to JLPT numbers
LEVEL_TO_JLPT = {
    "beginner": 5,
    "elementary": 4,
    "intermediate": 3,
    "advanced": 2,
    "expert": 1,
}

def dbg(msg):
    if DEBUG:
        print("[DailyKanji] " + str(msg))

def get_allowed_kanji(max_jlpt_level):
    """
    Return all kanji for selected level and easier levels.
    """
    allowed = []
    for level, kanji_list in KANJI_BY_LEVEL.items():
        if level >= max_jlpt_level:
            allowed.extend(kanji_list)
    return allowed

def get_random_kanji(allowed_kanji, max_jlpt_level):
    """
    Pseudo-random kanji based on the date, so the same kanji shows all day
    for everyone with the same settings (good for caching).
    """
    if not allowed_kanji:
        return "日"

    now = time.now()
    seed = now.year * 10000 + now.month * 100 + now.day + max_jlpt_level

    x = seed
    x ^= x << 13
    x ^= x >> 17
    x ^= x << 5

    idx = x % len(allowed_kanji)
    return allowed_kanji[idx]

def get_kanji_information(selected_kanji, api_key):
    """
    Fetch kanji info from KanjiAlive API. Returns None if fails.
    """
    res = http.get(
        url = KANJI_ALIVE_URL.format(selected_kanji),
        headers = {
            "X-RapidAPI-Host": "kanjialive-api.p.rapidapi.com",
            "X-RapidAPI-Key": api_key,
        },
    )
    dbg("API status for " + selected_kanji + ": " + str(res.status_code))
    if res.status_code != 200:
        return None
    data = res.json()
    if not data or "kanji" not in data:
        dbg("API response missing 'kanji' key. Top-level keys: " + str(data.keys() if type(data) == "dict" else type(data)))
        return None
    return data["kanji"]

def recolor_svg(svg):
    # Drop XML header / DOCTYPE: start at the <svg tag
    start = svg.find("<svg")
    if start > 0:
        svg = svg[start:]

    # Drop the <metadata> block
    m_start = svg.find("<metadata>")
    m_end = svg.find("</metadata>")
    if m_start >= 0 and m_end > m_start:
        svg = svg[:m_start] + svg[m_end + len("</metadata>"):]

    # "248.000000pt" -> "248.000000" (unitless)
    svg = svg.replace("pt\"", "\"")

    for old in ["#000000", "#000", "black", "rgb(0,0,0)"]:
        svg = svg.replace(old, STROKE_COLOR)

    if FORCE_FILL:
        svg = svg.replace("<svg ", "<svg fill=\"" + STROKE_COLOR + "\" ", 1)
    return svg

def get_stroke_svgs(kanji_data_obj, animate):
    """
    Return a list of recolored SVG strings. Only the final (complete) image
    unless animate is True. Returns [] on any failure.
    """
    strokes = kanji_data_obj.get("strokes", {})
    urls = strokes.get("images", []) if type(strokes) == "dict" else []
    dbg("Stroke image URL count: " + str(len(urls)))
    if not urls:
        return []
    if not animate:
        urls = [urls[-1]]
    svgs = []
    for u in urls:
        r = http.get(u, ttl_seconds = 86400)
        dbg("SVG " + u + " -> " + str(r.status_code))
        if r.status_code != 200:
            return []
        svgs.append(recolor_svg(r.body()))
    return svgs

def build_kanji_widget(svgs, fallback_src, size):
    """
    Build the kanji image widget: static SVG, stroke-by-stroke animation,
    or the fallback text image. Stroke speed follows the Scroll Speed
    setting because timing is counted in frames, not milliseconds.
    """
    if not svgs:
        return render.Image(src = fallback_src, width = size, height = size)

    if len(svgs) == 1:
        return render.Image(src = svgs[0], width = size, height = size)

    frames = []
    for s in svgs:
        for _ in range(STROKE_HOLD_FRAMES):
            frames.append(render.Image(src = s, width = size, height = size))

    for _ in range(END_PAUSE_FRAMES):
        frames.append(frames[-1])

    return render.Animation(children = frames)

def add_padding(element, left = 0, top = 0, right = 0, bottom = 0):
    return render.Padding(pad = (left, top, right, bottom), child = element)

def main(config):
    SCREEN_WIDTH = canvas.width()

    if canvas.is2x():
        FONT = "6x10-rounded"
        FONT_HEIGHT = 10
        V_SPACING = 1
    else:
        FONT = "5x8"
        FONT_HEIGHT = 8
        V_SPACING = 2

    api_key = config.get("api_key", "")
    selected_level = config.get("max_level", "beginner")
    max_jlpt = LEVEL_TO_JLPT.get(selected_level, 5)
    animate = config.bool("animate", True)

    scroll_delay = int(config.get("scroll", "45"))
    delay_ms = scroll_delay // 2 if canvas.is2x() else scroll_delay
    if delay_ms < 1:
        delay_ms = 1

    dbg("API key set: " + str(api_key != "") + " | level: " + selected_level + " | animate: " + str(animate))

    # Cache keys per level (SVG cache also keyed by animate mode)
    cache_key_data = CACHE_PREFIX + "data:" + str(max_jlpt)
    cache_key_image = CACHE_PREFIX + "image:" + str(max_jlpt)
    cache_key_svgs = CACHE_PREFIX + "svgs:" + str(max_jlpt) + (":anim" if animate else ":static")

    # Load cache
    kanji_data_obj = None
    svgs = []
    kanji_image_src = cache.get(cache_key_image)
    cached_data = cache.get(cache_key_data)
    cached_svgs = cache.get(cache_key_svgs)
    if cached_data:
        kanji_data_obj = json.decode(cached_data)
        dbg("Loaded kanji data from cache")
        if cached_svgs:
            svgs = json.decode(cached_svgs)
            dbg("Loaded SVGs from cache: " + str(len(svgs)))

    if kanji_data_obj == None:
        allowed_kanji = get_allowed_kanji(max_jlpt)
        kanji_char = get_random_kanji(allowed_kanji, max_jlpt)
        dbg("Picked kanji: " + kanji_char)

        api_data = None
        if api_key != "":
            api_data = get_kanji_information(kanji_char, api_key)
        if api_data:
            kanji_data_obj = api_data
        else:
            dbg("Using sample data fallback")
            kanji_data_obj = json.decode(KANJI_SAMPLE_DATA)

        cache.set(cache_key_data, json.encode(kanji_data_obj), ttl_seconds = KANJI_TTL)

    dbg("Kanji: " + str(kanji_data_obj.get("character")))
    dbg("Strokes field: " + str(kanji_data_obj.get("strokes", "NO STROKES KEY"))[:300])

    # Fetch stroke SVGs if needed (first load, or animate toggle changed)
    if not svgs:
        svgs = get_stroke_svgs(kanji_data_obj, animate)
        if svgs:
            cache.set(cache_key_svgs, json.encode(svgs), ttl_seconds = KANJI_TTL)

    dbg("SVG count: " + str(len(svgs)))
    if svgs:
        dbg("SVG full: " + svgs[-1])

    # Fallback text image only when there are no SVGs
    if not svgs and not kanji_image_src:
        kanji_image_url = KANJI_IMAGE_LOOKUP_URL + base64.encode(kanji_data_obj["character"])
        kanji_image_src = http.get(kanji_image_url).body()
        cache.set(cache_key_image, kanji_image_src, ttl_seconds = KANJI_TTL)
        dbg("Using imgix fallback image")

    # Prepare rows
    meaning = kanji_data_obj.get("meaning", {}).get("english", "")
    onyomi = kanji_data_obj.get("onyomi", {}).get("romaji", "")
    kunyomi = kanji_data_obj.get("kunyomi", {}).get("romaji", "")

    if meaning == "n/a":
        meaning = ""
    if onyomi == "n/a":
        onyomi = ""
    if kunyomi == "n/a":
        kunyomi = ""

    rows = [meaning, onyomi, kunyomi]

    text_colors = ["#65d0e6", "#f4a306", "#e77c05"]

    display_items = []

    # Vertically center the text block
    num_rows = len(rows)
    total_text_height = (num_rows * FONT_HEIGHT) + ((num_rows - 1) * V_SPACING)
    top_margin = (canvas.height() - total_text_height) // 2

    # Kanji image
    if svgs:
        size = min(canvas.height(), SCREEN_WIDTH // 2)
        display_items.append(add_padding(
            build_kanji_widget(svgs, kanji_image_src, size),
            left = (SCREEN_WIDTH // 2 - size) // 2,
            top = (canvas.height() - size) // 2,
        ))
    else:
        image_width = int(SCREEN_WIDTH + 1)
        widget = build_kanji_widget([], kanji_image_src, image_width)
        if canvas.is2x():
            display_items.append(add_padding(widget, -11, -27))
        else:
            display_items.append(add_padding(widget, -6, -13 if canvas.height() <= 32 else (canvas.height() - image_width) // 2))

    # Meaning / On / Kun
    for i, row_text in enumerate(rows):
        display_items.append(add_padding(
            render.Marquee(width = int(SCREEN_WIDTH / 2), child = render.Text(row_text, color = text_colors[i], font = FONT)),
            left = int(SCREEN_WIDTH / 2),
            top = top_margin + i * (FONT_HEIGHT + V_SPACING),
        ))

    return render.Root(
        render.Stack(children = display_items),
        show_full_animation = True,
        delay = delay_ms,
    )

def get_schema():
    scroll_speed_options = [schema.Option(display = d, value = v) for d, v in [("Slow Scroll", "60"), ("Medium Scroll", "45"), ("Fast Scroll", "30")]]

    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "api_key",
                name = "API Key",
                desc = "Create a RapidApi account and go to https://rapidapi.com/KanjiAlive/api/learn-to-read-and-write-japanese-kanji/playground for key",
                icon = "code",
                default = "",
                secret = True,
            ),
            schema.Dropdown(
                id = "max_level",
                name = "Difficulty Level",
                desc = "Show kanji up to this difficulty",
                icon = "graduationCap",
                options = [
                    schema.Option("Beginner", "beginner"),
                    schema.Option("Elementary", "elementary"),
                    schema.Option("Intermediate", "intermediate"),
                    schema.Option("Advanced", "advanced"),
                    schema.Option("Expert", "expert"),
                ],
                default = "beginner",
            ),
            schema.Toggle(
                id = "animate",
                name = "Animate Strokes",
                desc = "Draw the kanji one stroke at a time",
                icon = "pen",
                default = True,
            ),
            schema.Dropdown(
                id = "scroll",
                name = "Scroll Speed",
                desc = "Speed of the scrolling text",
                icon = "scroll",
                options = scroll_speed_options,
                default = "45",
            ),
        ],
    )
