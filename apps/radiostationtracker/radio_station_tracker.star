load("providers/artwork.star", "album_name", "get_artwork", "search_track")
load("providers/experimental_stations.star", "EXPERIMENTAL_STATIONS")
load("providers/fictional.star", "FICTIONAL_STATIONS")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("scroll_timing.star", "scroll_delays", "scroll_priority", "scroll_stop")
load("stations.star", "STATIONS", "STATION_CALLSIGNS", "STATION_INFO", "get_track")

_PROVIDER_LABELS = {"kutx": "Cadence", "cadence": "Cadence", "chirp": "CHIRP", "kexp": "KEXP", "kmhd": "KMHD", "kqac": "All Classical", "ksds": "KSDS", "nypr": "NYPR", "recently_played": "Lost Coast", "metaradio": "MetaRadio", "northwestern": "Northwestern Media", "radioapi": "RadioAPI", "wicb": "WICB", "wmse": "WMSE", "wpgu": "WPGU", "hubbard": "Hubbard", "socast": "SoCast", "amperwave": "AmperWave", "audacy": "Audacy", "iheart": "iHeart", "triton": "Triton", "streamguys": "StreamGuys"}
_PROVIDER_LABELS.update({"traxdb": "TraxDB", "wfuv": "WFUV", "aiir": "Aiir", "klove": "K-LOVE"})
_PROVIDER_LABELS.update({"radioco": "Radio.co"})
_PROVIDER_LABELS.update({"knlt": "KNLT"})
_PROVIDER_LABELS.update({"wxyc": "WXYC"})
_PROVIDER_LABELS.update({"whav": "WHAV"})
_PROVIDER_LABELS.update({"wtmd_hd2": "AirKast"})
_PROVIDER_LABELS.update({"bbc": "BBC", "radio_france": "Radio France", "radioking": "RadioKing"})

def station_option(name):
    kind = STATIONS[name][0]
    label = _PROVIDER_LABELS.get(kind, "Cadence" if kind == "cadence_program" else kind)
    if kind == "fictional":
        label = FICTIONAL_STATIONS[name]["show"]
    note = ""
    if kind == "khol":
        note = " — feed may be cached; no data between updates"
    if kind == "kfjc":
        note = " — last reported track may no longer be playing"
    if kind == "aiir":
        note = " — metadata may include non-song entries"
    if kind == "radioco":
        note = " — unclassified text may include programs or ads"
    if kind == "knlt":
        note = " — metadata may include non-song entries"
    if kind == "wxyc":
        note = " — recently logged track; timing may vary"
    if kind == "whav":
        note = " — metadata may include non-song entries"
    if kind == "wtmd_hd2":
        note = " — recent playlist; timing may vary"
    if kind == "klove":
        note = " — network feed; timing unavailable"
    if kind == "bbc":
        note = " — may show a recently played track"
    if name in EXPERIMENTAL_STATIONS:
        note = " — program info; songs may be unavailable" if EXPERIMENTAL_STATIONS[name]["status"] == "programs" else " — no data at last check"
    frequency, market, genre = STATION_INFO[name]
    callsign = STATION_CALLSIGNS[name]
    station_label = "%s %s" % (callsign, frequency) if frequency else callsign
    return schema.Option(display = "%s - %s - %s (%s)%s" % (station_label, market, genre, label, note), value = name)

def station_sort_key(name):
    return STATION_CALLSIGNS[name]

def get_schema():
    return schema.Schema(version = "1", fields = [
        schema.Dropdown(
            id = "station",
            name = "Real station",
            desc = "Used when Fictional station is set to None. Some feeds show programs or had no data at the last check.",
            icon = "radio",
            default = "KUTX",
            options = [station_option(name) for name in sorted(STATIONS.keys(), key = station_sort_key) if name not in FICTIONAL_STATIONS],
        ),
        schema.Dropdown(
            id = "fictional_station",
            name = "Fictional station (fake)",
            desc = "Selecting a fictional station overrides the real station above. Choose None to return to the real station.",
            icon = "radio",
            default = "none",
            options = [schema.Option(display = "None — use real station", value = "none")] + [station_option(name) for name in sorted(FICTIONAL_STATIONS.keys(), key = station_sort_key)],
        ),
        schema.Dropdown(id = "artwork_mode", name = "Artwork", desc = "Choose how album artwork appears.", icon = "image", default = "none", options = [
            schema.Option(display = "None", value = "none"),
            schema.Option(display = "Beside text", value = "beside"),
            schema.Option(display = "Before full-width text", value = "before"),
        ]),
        schema.Toggle(id = "show_frequency", name = "Show Frequency", desc = "Include the station frequency on the first line.", icon = "radio", default = False),
        schema.Toggle(id = "show_location", name = "Show Location", desc = "Include the station's market or country on the first line.", icon = "mapPin", default = False),
        schema.Toggle(id = "show_genre", name = "Show Genre", desc = "Include the station format on the first line.", icon = "music", default = False),
    ])

def line_widget(content, color, font, scrolling, delay, viewport, max_movement = None):
    text = render.Text(content, font = font, color = color)
    width = text.size()[0]
    if width <= viewport:
        return text
    if not scrolling:
        # The root clips the stationary text at the screen edge.
        return text
    segment = content + "  -  "
    period = render.Text(segment, font = font).size()[0]
    repeated = render.Text(segment + content, font = font, color = color)
    movement = period if max_movement == None else min(period, max(0, max_movement))

    # Stop as the second copy reaches the start, before the marquee's blank phase.
    return render.Marquee(width = viewport, child = repeated, offset_end = repeated.size()[0] + viewport - movement, delay = delay)

def held_line(content, color, font, viewport, offset):
    """Show the same portion of the repeated text as a stopped marquee."""
    text = render.Text(content + "  -  " + content, font = font, color = color)

    # Animation forwards its frame index to each child; keep the fixed-offset
    # marquee in its initial delay for the entire hold.
    return render.Marquee(width = viewport, child = text, offset_start = -offset, delay = 1000000)

def layout(fields, active, delay = 0, viewport = 64):
    lines = []
    for i in range(len(fields)):
        lines.append(line_widget(fields[i][0], fields[i][1], fields[i][2], i == active, delay if i == active else 0, viewport))
    return render.Column(main_align = "space_evenly", cross_align = "start", children = lines)

def main(config):
    station = config.get("station") or "KUTX"
    fictional_station = config.get("fictional_station")
    if fictional_station in FICTIONAL_STATIONS:
        station = fictional_station
    if station not in STATIONS:
        station = "KUTX"
    track = get_track(STATIONS[station])
    mode = config.get("artwork_mode") or "none"
    artwork = None
    if track and track[0] and track[1] and (not track[2] or mode in ["beside", "before"]):
        match, first = search_track(track)
        if not track[2]:
            track = (track[0], track[1], album_name(match))
        if mode in ["beside", "before"]:
            artwork = get_artwork(match, first)
    frequency, location, genre = STATION_INFO[station]
    header = STATION_CALLSIGNS[station]
    if config.bool("show_frequency") and frequency:
        header += " " + frequency
    if config.bool("show_location") and location:
        header += " - " + location
    if config.bool("show_genre") and genre:
        header += " - " + genre
    fields = [(header, "#ffb000", "tom-thumb")]
    if track:
        colors = ["#ffffff", "#62d9ff", "#a6e89b"]
        for i in range(3):
            if track[i]:
                fields.append((track[i], colors[i], "tb-8"))
    else:
        fields.append(("NO DATA", "#ffffff", "tb-8"))
    viewport = 34 if artwork and mode == "beside" else 64
    transition = None
    if artwork and mode == "before":
        cover = render.Row(children = [
            render.Image(src = artwork, width = 30, height = 30),
            layout(fields, -1),
            render.Box(width = 64, height = 1),
        ], cross_align = "start")
        text_width = max([render.Text(field[0], font = field[2]).size()[0] for field in fields])

        # Move the entire row left by the cover's width, then continue with
        # the same text at the left edge in the full-width layout.
        transition = render.Marquee(width = 64, child = cover, delay = 50, offset_end = text_width + 128)
    widths = [render.Text(field[0], font = field[2]).size()[0] for field in fields]
    scrolling_indices = scroll_priority(widths, viewport)
    cycle_frames = []
    visible_frames = []
    total_cycle_frames = 0

    # Track lines take priority over the station header while their visual
    # positions remain unchanged.
    for i in scrolling_indices:
        frames = line_widget(fields[i][0], fields[i][1], fields[i][2], True, 0, viewport).frame_count()
        cycle_frames.append(frames)
        total_cycle_frames += frames
        visible_frames.append(widths[i] - viewport + 1)
    max_duration = canvas.max_duration_ms()
    budget = max_duration // 40 if max_duration > 0 else 0
    if transition != None and max_duration > 0:
        budget = max(0, budget - transition.frame_count())

    # Reserve about half a second at the end so the final visible frame does
    # not disappear immediately. Extremely short windows retain one motion frame.
    end_hold = 12 if max_duration <= 0 else min(12, max(0, budget - 1))
    motion_budget = max(0, budget - end_hold)
    sequential = max_duration <= 0 or 50 + total_cycle_frames <= motion_budget
    phases = []
    if sequential:
        for i in scrolling_indices:
            text_layout = layout(fields, i, 50 if not phases else 0, viewport)
            phases.append(render.Row(children = [render.Image(src = artwork, width = 30, height = 30), text_layout], cross_align = "center") if viewport == 34 else text_layout)
    if phases:
        child = render.Sequence(children = phases)
        still = layout(fields, -1, viewport = viewport)
        if viewport == 34:
            still = render.Row(children = [render.Image(src = artwork, width = 30, height = 30), still], cross_align = "center")
        child = render.Sequence(children = [child, render.Animation(children = [still] * end_hold)])
    elif scrolling_indices:
        # A zero remaining budget is not the unbounded sentinel here: the
        # artwork introduction already consumed the encoder's time limit.
        delays = scroll_delays(cycle_frames, visible_frames, max(1, motion_budget))
        lines = []
        positions = {scrolling_indices[j]: j for j in range(len(scrolling_indices))}
        for i in range(len(fields)):
            if i in positions:
                scrolling_index = positions[i]

                # Cap motion at the end of the motion window, then hold the
                # exact same visible offset through the end of the display.
                movement = scroll_stop(cycle_frames[scrolling_index], visible_frames[scrolling_index], delays[scrolling_index], motion_budget)
                marquee = line_widget(fields[i][0], fields[i][1], fields[i][2], True, delays[scrolling_index], viewport, movement)
                hold = max(0, budget - marquee.frame_count())
                if hold:
                    still = held_line(fields[i][0], fields[i][1], fields[i][2], viewport, movement)
                    marquee = render.Sequence(children = [marquee, render.Animation(children = [still] * hold)])
                lines.append(marquee)
            else:
                lines.append(line_widget(fields[i][0], fields[i][1], fields[i][2], False, 0, viewport))
        text_layout = render.Column(main_align = "space_evenly", cross_align = "start", children = lines)
        child = render.Row(children = [render.Image(src = artwork, width = 30, height = 30), text_layout], cross_align = "center") if viewport == 34 else text_layout
    else:
        text_layout = layout(fields, -1, viewport = viewport)
        child = render.Row(children = [render.Image(src = artwork, width = 30, height = 30), text_layout], cross_align = "center") if viewport == 34 else text_layout
        if transition != None:
            # Even without scrolling text, keep the artwork's final position
            # visible for the remaining hold window after it slides away.
            static_frames = 12 if max_duration <= 0 else min(12, budget)
            if static_frames:
                child = render.Animation(children = [child] * static_frames)
    if transition != None:
        child = render.Sequence(children = [transition, child])
    return render.Root(delay = 40, max_age = 300, child = child)
