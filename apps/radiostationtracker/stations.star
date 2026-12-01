load("providers/aiir.star", aiir_track = "get_track")
load("providers/aiir_stations.star", "AIIR_STATIONS")
load("providers/amperwave.star", amperwave_track = "get_track")
load("providers/audacy.star", audacy_track = "get_track")
load("providers/audacy_stations.star", "AUDACY_STATIONS")
load("providers/bbc.star", "BBC_STATIONS", bbc_track = "get_track")
load("providers/cadence.star", cadence_program = "get_current_or_program", cadence_track = "get_track")
load("providers/experimental_stations.star", "EXPERIMENTAL_STATIONS")
load("providers/fictional.star", "FICTIONAL_STATIONS", fictional_track = "get_track")
load("providers/hubbard.star", hubbard_track = "get_track")
load("providers/iheart.star", iheart_track = "get_track")
load("providers/iheart_stations.star", "IHEART_STATIONS")
load("providers/klove.star", klove_track = "get_track")
load("providers/klove_extra_stations.star", "KLOVE_EXTRA_STATIONS")
load("providers/klove_stations.star", "KLOVE_STATIONS")
load("providers/metaradio.star", metaradio_track = "get_track")
load("providers/nypr.star", nypr_track = "get_track")
load("providers/radio_co_stations.star", "RADIO_CO_STATIONS")
load("providers/radio_france.star", "RADIO_FRANCE_STATIONS", radio_france_track = "get_track")
load("providers/radioapi.star", radioapi_track = "get_track")
load("providers/radioapi_stations.star", "RADIOAPI_STATIONS")
load("providers/radioco.star", radioco_track = "get_track")
load("providers/radioking.star", "RADIOKING_STATIONS", radioking_track = "get_track")
load("providers/recently_played.star", recently_played_track = "get_track")
load("providers/socast.star", socast_track = "get_track")
load("providers/socast_stations.star", "SOCAST_STATIONS")
load("providers/station_variants.star", "STATION_VARIANTS")
load("providers/stations/kexp.star", kexp_track = "get_track")
load("providers/stations/kfjc.star", kfjc_track = "get_track")
load("providers/stations/khol.star", khol_track = "get_track")
load("providers/stations/kmhd.star", kmhd_track = "get_track")
load("providers/stations/knlt.star", knlt_track = "get_track")
load("providers/stations/kqac.star", kqac_track = "get_track")
load("providers/stations/ksds.star", ksds_track = "get_track")
load("providers/stations/wcxp_lp.star", chirp_track = "get_track")
load("providers/stations/wfuv.star", wfuv_track = "get_track")
load("providers/stations/whav.star", whav_track = "get_track")
load("providers/stations/wicb.star", wicb_track = "get_track")
load("providers/stations/wmse.star", wmse_track = "get_track")
load("providers/stations/wpgu.star", wpgu_track = "get_track")
load("providers/stations/wtmd_hd2.star", wtmd_hd2_track = "get_track")
load("providers/stations/wxyc.star", wxyc_track = "get_track")
load("providers/streamguys.star", streamguys_track = "get_track")
load("providers/streamguys_stations.star", "STREAMGUYS_STATIONS")
load("providers/townsquare_stations.star", "TOWNSQUARE_STATIONS")
load("providers/traxdb.star", traxdb_track = "get_track")
load("providers/traxdb_stations.star", "TRAXDB_STATIONS")
load("providers/triton.star", triton_track = "get_track")
load("providers/triton_stations.star", "TRITON_STATIONS")

STATIONS = {
    "WFUV": ("wfuv", ""),
    "KFJC": ("kfjc", ""),
    "KNLT": ("knlt", ""),
    "WXYC": ("wxyc", ""),
    "WHAV-LP": ("whav", ""),
    "WTMD-HD2": ("wtmd_hd2", ""),
    "KHOL": ("khol", ""),
    "KEXP": ("kexp", None),
    "KMHD": ("kmhd", None),
    "KNEK-FM": ("socast", "https://socast-public.s3.amazonaws.com/player/np_3344_3145.js"),
    "KWPZ": ("socast", "https://socast-public.s3.amazonaws.com/player/np_948_818.js"),
    "KTBL": ("socast", "https://socast-public.s3.amazonaws.com/player/np_3264_3061.js"),
    "KVNE": ("radioapi", "https://onair.radioapi.io/erfeasttexas/eb1e5977-c2b2-4a71-a583-b9b9ca3eadf7/onair.json"),
    "WICB": ("wicb", None),
    "WMSE": ("wmse", None),
    "WPGU": ("wpgu", None),
    "WTMX": ("hubbard", "https://live.wtmx.com/wp-content/plugins/hubbard-listen-live/api/hll_widget_nowplaying_cues.php"),
    "KQAC": ("kqac", None),
    "KHUM": ("recently_played", "https://khum.com/common/scripts/fetch/fetch_recently_played.php?station=KHUM"),
    "KSLG": ("recently_played", "https://kslg.com/common/scripts/fetch/fetch_recently_played.php?station=KSLG"),
    "KMOJ-HD2": ("metaradio", ("https://theicemn.org/wp/wp-json/metaradio/v1/stationnow/?station=1", "America/Chicago")),
    "KBSU": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/920c20f6-16aa-4dab-92bb-20427b056cb6?format=json", "America/Boise")),
    "KPBS-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/827b89fe-59ec-4651-bf04-c8a1b9a46472?format=json", "America/Los_Angeles")),
    "KUER-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/b78faa56-8492-4b11-98ab-e919adfd0519?format=json", "America/Denver")),
    "WLRN": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/f4363122-21f2-4754-aa6f-2217ea3d4ad5?format=json", "America/New_York")),
    "WLRN-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/8bb3c015-655e-40f4-bc10-c627a48158ab?format=json", "America/New_York")),
    "WYPR-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/26cbe6ae-721b-47b7-b830-43e94a9871c1?format=json", "America/New_York")),
    "WHAD": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/30ec5dd9-90b2-442f-a528-027915d4ce31?format=json", "America/Chicago")),
    "KSDS": ("ksds", None),
    "KUAF-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/a04965fe-fa0f-4842-9f3c-0a355ba80da3?format=json", "America/Chicago")),
    "KUAF-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/806707aa-0b95-49e9-a95e-fc5ccabe51de?format=json", "America/Chicago")),
    "KAMU-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/30b9a777-0458-40f7-9ef2-78bf6120a9bf?format=json", "America/Chicago")),
    "KUTX": ("kutx", None),
    "WBGO": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/cdfdb56e-fb92-4c34-adbc-3797f96e98b0?format=json", "America/New_York")),
    "WBJC": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/aec9dd59-a7ce-4524-b1fe-2a4c8f3fb42d?format=json", "America/New_York")),
    "WFIU": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/d076f6d3-c019-4237-af65-5c8b1966f196?format=json", "America/Indiana/Indianapolis")),
    "WBAA-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/eb62050a-f7c7-48d2-9068-44d7dcc98fbb?format=json", "America/Indiana/Indianapolis")),
    "WKMS-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/a499546c-fcc0-45c6-a425-d1c6f20f2903?format=json", "America/Chicago")),
    "WMOT": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/7a234791-0a81-4493-b0e7-d6a6d594dd3e?format=json", "America/Chicago")),
    "WRRB": ("amperwave", 3683),
    "WSAK": ("amperwave", 3814),
    "WUOL": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/34a023ee-4c74-4c18-b96d-46074bdda2c8?format=json", "America/Kentucky/Louisville")),
    "WYMS": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/8d499a14-4313-4b41-8ba9-474d69f98b89?format=json", "America/Chicago")),
    "WYSU": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/0fdb8884-c0ea-45f3-ba6e-1167a7e722d1?format=json", "America/New_York")),
    "WSHU": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/37a7fa28-9659-43db-8fe1-eae9b5131cbd?format=json", "America/New_York")),
    "WUFT-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/88498255-ca17-4820-959e-4af401694876?format=json", "America/New_York")),
    "WWFM-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/7166b306-5099-4edc-b32d-a802fce6df6a?format=json", "America/New_York")),
    "WFAE-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/886b4986-5c4a-4377-a205-2d0e7b65a6ab?format=json", "America/New_York")),
    "WMFE-HD2": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/05f3a915-b282-4862-a347-b1b3ea0404bf?format=json", "America/New_York")),
    "WPSU-HD3": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/0efaf311-1b50-4b83-8544-96a89dc65cb2?format=json", "America/New_York")),
    "WCBH": ("socast", "https://socast-public.s3.amazonaws.com/player/np_229_772.js"),
    "WCXP-LP": ("chirp", None),
    "WCRB": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/3adfc9d0-293b-4f41-80b5-a6e9a1c71385?format=json", "America/New_York")),
    "WEXT": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/40a54b80-8f93-418b-8141-44ad19daf42e?format=json", "America/New_York")),
    "WFPK": ("cadence", ("https://cadence.nprstations.org/api/cadence/widget/71fdc4e3-653f-4a1b-a341-3dba6a3e2bf7?format=json", "America/Kentucky/Louisville")),
    "WQXR": ("nypr", "wqxr"),
    "WXRT": ("amperwave", 7077),
}
for name, details in IHEART_STATIONS.items():
    STATIONS[name] = ("iheart", details["id"])

for fictional_name in FICTIONAL_STATIONS:
    STATIONS[fictional_name] = ("fictional", fictional_name)

for socast_name, socast_details in SOCAST_STATIONS.items():
    if socast_name not in STATIONS:
        STATIONS[socast_name] = ("socast", socast_details["url"])
for klove_name, klove_details in KLOVE_STATIONS.items():
    if klove_name not in STATIONS:
        STATIONS[klove_name] = ("klove", "")
for klove_extra_name, klove_extra_details in KLOVE_EXTRA_STATIONS.items():
    if klove_extra_name not in STATIONS:
        STATIONS[klove_extra_name] = ("klove", "")
for aiir_name, aiir_details in AIIR_STATIONS.items():
    if aiir_name not in STATIONS:
        STATIONS[aiir_name] = ("aiir", (aiir_details["mount"], aiir_details["order"]))
for radioco_name, radioco_details in RADIO_CO_STATIONS.items():
    if radioco_name not in STATIONS:
        STATIONS[radioco_name] = ("radioco", radioco_details["id"])
for trax_name, trax_details in TRAXDB_STATIONS.items():
    if trax_name not in STATIONS:
        STATIONS[trax_name] = ("traxdb", trax_details["url"])
for radioapi_name, radioapi_details in RADIOAPI_STATIONS.items():
    if radioapi_name not in STATIONS:
        STATIONS[radioapi_name] = ("radioapi", radioapi_details["url"])

for audacy_name, audacy_details in AUDACY_STATIONS.items():
    STATIONS[audacy_name] = ("audacy", audacy_details["id"])

for triton_name, triton_details in TRITON_STATIONS.items():
    STATIONS[triton_name] = ("triton", triton_details["id"])

for town_name, town_details in TOWNSQUARE_STATIONS.items():
    STATIONS[town_name] = ("amperwave", town_details["id"])

for sg_name, sg_details in STREAMGUYS_STATIONS.items():
    if sg_name not in STATIONS:
        STATIONS[sg_name] = ("streamguys", sg_details["url"])

STATION_INFO = {
    "WFUV": ("90.7", "New York, NY", "Adult Alternative"),
    "KFJC": ("89.7", "Los Altos Hills, CA", "College / Freeform"),
    "KNLT": ("95.5", "Palmer, AK", "Adult Alternative"),
    "WXYC": ("89.3", "Chapel Hill, NC", "College / Freeform"),
    "WHAV-LP": ("97.9 FM", "Haverhill, MA", "Oldies / News"),
    "WTMD-HD2": ("89.7 HD2", "Towson, MD", "Local Music"),
    "KHOL": ("89.1", "Jackson, WY", "Community / Variety"),
    "KEXP": ("90.3", "Seattle, WA", "Alternative / Independent"),
    "KMHD": ("89.1", "Portland, OR", "Jazz"),
    "KNEK-FM": ("104.7", "Lafayette, LA", "Urban Adult Contemporary"),
    "KWPZ": ("106.5", "Lynden, WA", "Christian Contemporary"),
    "KTBL": ("1050 AM", "Albuquerque, NM", "Active Rock"),
    "KVNE": ("89.5", "Tyler, TX", "Christian Contemporary"),
    "WICB": ("91.7", "Ithaca, NY", "College / Alternative"),
    "WMSE": ("91.7", "Milwaukee, WI", "College / Freeform"),
    "WPGU": ("107.1", "Urbana, IL", "College / Alternative"),
    "WTMX": ("101.9", "Chicago, IL", "Hot Adult Contemporary"),
    "KQAC": ("89.9", "Portland, OR", "Classical"),
    "KHUM": ("104.7", "Humboldt County, CA", "Adult Alternative"),
    "KSLG": ("93.1", "Humboldt County, CA", "Alternative Rock"),
    "KMOJ-HD2": ("89.9 HD2", "Minneapolis, MN", "Hip Hop / R&B"),
    "KBSU": ("90.3", "Boise, ID", "Classical"),
    "KSDS": ("88.3", "San Diego, CA", "Jazz"),
    "KUAF-HD2": ("91.3 HD2", "Fayetteville, AR", "Classical"),
    "KUAF-HD3": ("91.3 HD3", "Fayetteville, AR", "Jazz"),
    "KAMU-HD2": ("90.9 HD2", "College Station, TX", "Classical"),
    "KUTX": ("98.9", "Austin, TX", "Adult Alternative"),
    "WBGO": ("88.3", "Newark, NJ", "Jazz"),
    "WBJC": ("91.5", "Baltimore, MD", "Classical"),
    "WFIU": ("103.7", "Bloomington, IN", "Classical / Public"),
    "WBAA-HD3": ("101.3 HD3", "West Lafayette, IN", "Jazz"),
    "WKMS-HD3": ("91.3 HD3", "Murray, KY", "Alternative / Independent"),
    "WMOT": ("89.5", "Murfreesboro, TN", "Americana / Roots"),
    "WRRB": ("96.9", "Arlington, NY", "Alternative"),
    "WSAK": ("102.1", "Hampton, NH", "Classic Hits"),
    "WUOL": ("90.5", "Louisville, KY", "Classical"),
    "WYMS": ("88.9", "Milwaukee, WI", "Alternative / Independent"),
    "WYSU": ("88.5", "Youngstown, OH", "Classical / Public"),
    "WSHU": ("91.1", "Fairfield, CT", "Classical / Public"),
    "WUFT-HD2": ("89.1 HD2", "Gainesville, FL", "Classical"),
    "WWFM-HD2": ("89.1 HD2", "Trenton, NJ", "Jazz"),
    "WFAE-HD2": ("90.7 HD2", "Charlotte, NC", "Jazz"),
    "KPBS-HD2": ("89.5 HD2", "San Diego, CA", "Classical"),
    "KUER-HD3": ("90.1 HD3", "Salt Lake City, UT", "Classical"),
    "WLRN": ("91.3", "Miami, FL", "News / Jazz"),
    "WLRN-HD2": ("91.3 HD2", "Miami, FL", "Classical"),
    "WYPR-HD3": ("88.1 HD3", "Baltimore, MD", "Classical"),
    "WHAD": ("90.7", "Milwaukee, WI", "Classical / Jazz / Folk"),
    "WMFE-HD2": ("90.7 HD2", "Orlando, FL", "Classical"),
    "WPSU-HD3": ("91.5 HD3", "State College, PA", "Jazz / Variety"),
    "WCBH": ("104.3", "Casey, IL", "Top 40 / Pop"),
    "WCXP-LP": ("107.1", "Chicago, IL", "Alternative / Independent"),
    "WCRB": ("99.5", "Boston, MA", "Classical"),
    "WEXT": ("97.7", "Amsterdam, NY", "Alternative / Independent"),
    "WFPK": ("91.9", "Louisville, KY", "Adult Alternative"),
    "WQXR": ("105.9", "New York, NY", "Classical"),
    "WXRT": ("93.1", "Chicago, IL", "Adult Alternative / Rock"),
}
for info_name, info_details in IHEART_STATIONS.items():
    STATION_INFO[info_name] = (info_details["frequency"], info_details["market"], info_details["genre"])

for fictional_info_name, fictional_info in FICTIONAL_STATIONS.items():
    STATION_INFO[fictional_info_name] = (fictional_info["frequency"], fictional_info["market"], fictional_info["genre"])

for socast_info_name, socast_info in SOCAST_STATIONS.items():
    if STATIONS[socast_info_name][0] == "socast":
        STATION_INFO[socast_info_name] = (socast_info["frequency"], socast_info["market"], socast_info["genre"])
for klove_info_name, klove_info in KLOVE_STATIONS.items():
    if STATIONS[klove_info_name][0] == "klove":
        STATION_INFO[klove_info_name] = (klove_info["frequency"], klove_info["market"], klove_info["genre"])
for klove_extra_info_name, klove_extra_info in KLOVE_EXTRA_STATIONS.items():
    if STATIONS[klove_extra_info_name][0] == "klove":
        STATION_INFO[klove_extra_info_name] = (klove_extra_info["frequency"], klove_extra_info["market"], klove_extra_info["genre"])
for aiir_info_name, aiir_info in AIIR_STATIONS.items():
    if STATIONS[aiir_info_name][0] == "aiir":
        STATION_INFO[aiir_info_name] = (aiir_info["frequency"], aiir_info["market"], aiir_info["genre"])
for radioco_info_name, radioco_info in RADIO_CO_STATIONS.items():
    if STATIONS[radioco_info_name][0] == "radioco":
        STATION_INFO[radioco_info_name] = (radioco_info["frequency"], radioco_info["market"], radioco_info["genre"])
for trax_info_name, trax_info in TRAXDB_STATIONS.items():
    if STATIONS[trax_info_name][0] == "traxdb":
        STATION_INFO[trax_info_name] = (trax_info["frequency"], trax_info["market"], trax_info["genre"])
for radioapi_info_name, radioapi_info in RADIOAPI_STATIONS.items():
    if STATIONS[radioapi_info_name][0] == "radioapi":
        STATION_INFO[radioapi_info_name] = (radioapi_info["frequency"], radioapi_info["market"], radioapi_info["genre"])

for audacy_info_name, audacy_info in AUDACY_STATIONS.items():
    STATION_INFO[audacy_info_name] = (audacy_info["frequency"], audacy_info["market"], audacy_info["genre"])

for triton_info_name, triton_info in TRITON_STATIONS.items():
    STATION_INFO[triton_info_name] = (triton_info["frequency"], triton_info["market"], triton_info["genre"])

for town_info_name, town_info in TOWNSQUARE_STATIONS.items():
    STATION_INFO[town_info_name] = (town_info["frequency"], town_info["market"], town_info["genre"])

for sg_info_name, sg_info in STREAMGUYS_STATIONS.items():
    if STATIONS[sg_info_name][0] == "streamguys":
        STATION_INFO[sg_info_name] = (sg_info["frequency"], sg_info["market"], sg_info["genre"])

# Existing selection IDs continue to double as display call signs. A variant
# gets its own ID and local details while reusing the base station's feed.
STATION_CALLSIGNS = {name: name for name in STATIONS.keys()}
for iheart_display_name, iheart_display_info in IHEART_STATIONS.items():
    if STATIONS[iheart_display_name][0] == "iheart":
        STATION_CALLSIGNS[iheart_display_name] = iheart_display_info.get("callsign", iheart_display_name)
for europe_provider, europe_stations in [("bbc", BBC_STATIONS), ("radio_france", RADIO_FRANCE_STATIONS), ("radioking", RADIOKING_STATIONS)]:
    for europe_id, (feed_id, display_name, frequency, market, genre) in europe_stations.items():
        STATIONS[europe_id] = (europe_provider, feed_id)
        STATION_CALLSIGNS[europe_id] = display_name
        STATION_INFO[europe_id] = (frequency, market, genre)
for variant_id, variant in STATION_VARIANTS.items():
    base = variant["base"]
    if variant_id not in STATIONS and base in STATIONS:
        STATIONS[variant_id] = STATIONS[base]
        STATION_CALLSIGNS[variant_id] = variant["callsign"]
        STATION_INFO[variant_id] = (variant["frequency"], variant["market"], variant["genre"])

EXTRA_IDS = []
for extra_id, extra in EXPERIMENTAL_STATIONS.items():
    STATIONS[extra_id] = (extra["provider"], extra["id"])
    STATION_INFO[extra_id] = (extra["frequency"], extra["market"], extra["genre"])
    STATION_CALLSIGNS[extra_id] = extra["callsign"]
    EXTRA_IDS.append(extra_id)

def get_track(station):
    provider, station_id = station
    if provider == "fictional":
        return fictional_track(station_id)
    if provider == "kutx":
        return cadence_track()
    if provider == "cadence":
        return cadence_track(station_id[0], station_id[1])
    if provider == "cadence_program":
        return cadence_program(station_id)
    if provider == "chirp":
        return chirp_track()
    if provider == "kexp":
        return kexp_track()
    if provider == "khol":
        return khol_track()
    if provider == "kfjc":
        return kfjc_track()
    if provider == "knlt":
        return knlt_track()
    if provider == "wxyc":
        return wxyc_track()
    if provider == "whav":
        return whav_track()
    if provider == "wtmd_hd2":
        return wtmd_hd2_track()
    if provider == "wfuv":
        return wfuv_track()
    if provider == "kmhd":
        return kmhd_track()
    if provider == "kqac":
        return kqac_track()
    if provider == "recently_played":
        return recently_played_track(station_id)
    if provider == "metaradio":
        return metaradio_track(station_id[0], station_id[1])
    if provider == "klove":
        return klove_track()
    if provider == "aiir":
        return aiir_track(station_id[0], station_id[1])
    if provider == "radioco":
        return radioco_track(station_id)
    if provider == "traxdb":
        return traxdb_track(station_id)
    if provider == "hubbard":
        return hubbard_track(station_id)
    if provider == "radioapi":
        return radioapi_track(station_id)
    if provider == "radio_france":
        return radio_france_track(station_id)
    if provider == "bbc":
        return bbc_track(station_id)
    if provider == "radioking":
        return radioking_track(station_id)
    if provider == "wicb":
        return wicb_track()
    if provider == "wmse":
        return wmse_track()
    if provider == "wpgu":
        return wpgu_track()
    if provider == "ksds":
        return ksds_track()
    if provider == "nypr":
        return nypr_track(station_id)
    if provider == "socast":
        return socast_track(station_id)
    if provider == "amperwave":
        return amperwave_track(station_id)
    if provider == "triton":
        return triton_track(station_id)
    if provider == "audacy":
        return audacy_track(station_id)
    if provider == "streamguys":
        return streamguys_track(station_id)
    if provider == "iheart":
        track = iheart_track(station_id)
        return (track["artist"], track["title"], track["album"]) if track else None
    return None
