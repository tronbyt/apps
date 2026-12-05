"""
NOAA Space Weather Prediction Center (SWPC) data for BandWatch.

Fetches, caches, and parses four SWPC products and returns the current space
weather with a trend for each value that has one. Every product is cached
separately, so if one source is down the others still update, and the last
good copy of a source is kept for two days and flagged as out of date.

API:
    get_space_weather(): dict of current readings (see its docstring)
    TREND_UP, TREND_FLAT, TREND_DOWN: trend directions in that dict

Other libraries can load this one too, for example a band conditions library
that calculates ratings from SFI and K. Pixlet loads a library only once per
render, and the cache is shared, so no product is fetched twice.
"""

load("cache.star", "cache")
load("encoding/json.star", "json")
load("http.star", "http")
load("math.star", "math")
load("time.star", "time")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

KP_URL = "https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"
SCALES_URL = "https://services.swpc.noaa.gov/products/noaa-scales.json"
XRAY_URL = "https://services.swpc.noaa.gov/json/goes/primary/xrays-6-hour.json"
DAILY_SOLAR_URL = "https://services.swpc.noaa.gov/text/daily-solar-indices.txt"

HTTP_STATUS_OK = 200

LIBRARY = "swpc"  # name shown in log messages

# Cache lifetimes, in seconds, chosen to match how often each product updates.
KP_CACHE_TTL = 15 * 60  # Kp is issued every 3 hours, estimates more often
SCALES_CACHE_TTL = 10 * 60
XRAY_CACHE_TTL = 10 * 60
DAILY_SOLAR_CACHE_TTL = 3 * 60 * 60  # SFI and sunspot number are daily values
RETRY_CACHE_TTL = 5 * 60  # wait this long before retrying a failed source
LAST_GOOD_CACHE_TTL = 2 * 24 * 60 * 60  # keep the last good copy for 2 days

# Data older than these ages, in seconds, is out of date.
KP_MAX_AGE = 9 * 60 * 60  # three missed 3-hour Kp intervals
XRAY_MAX_AGE = 60 * 60  # GOES reports every minute
DAILY_SOLAR_MAX_AGE = 3 * 24 * 60 * 60  # a day's values are issued the next morning

# Trend directions
TREND_UP = 1
TREND_FLAT = 0
TREND_DOWN = -1

# Trend settings as (recent, baseline, deadband). The mean of the `recent`
# latest values is compared with the mean of the `baseline` values before
# them, and a difference no bigger than `deadband` counts as no change. The
# deadbands are starting points to be tuned against real data.
TREND_SFI = (3, 4, 3.0)  # days, solar flux units
TREND_SN = (3, 4, 8.0)  # days, sunspot number
TREND_KP = (3, 3, 0.5)  # 3-hour readings, Kp
TREND_A = (1, 3, 2.0)  # days, A-index

# X-ray flare classes and the flux, in W/m^2, at which each begins.
XRAY_CLASSES = [("X", 1e-4), ("M", 1e-5), ("C", 1e-6), ("B", 1e-7), ("A", 1e-8)]

#-------------------------------------------------------------------------------
# Utility Functions
#-------------------------------------------------------------------------------

def mean(values):
    """Average of a list of numbers.

    Starlark has no `sum` builtin, so the values are added in a loop.

    Args:
        values: A non-empty list of numbers.

    Returns:
        The arithmetic mean as a float.
    """
    total = 0.0
    for value in values:
        total += value
    return total / len(values)

def trend(series, settings):
    """Find the direction of change of a series using moving averages.

    The mean of the most recent values is compared with the mean of the
    values just before them, so a single noisy reading doesn't flip the
    arrow. If the series is short, the baseline uses whatever values it has.

    Args:
        series: List of readings, oldest first, or None.
        settings: A (recent, baseline, deadband) tuple such as TREND_SFI.

    Returns:
        TREND_UP, TREND_DOWN, or TREND_FLAT, or None if there are not enough
        readings to compare.
    """
    recent, baseline, deadband = settings
    if series == None or len(series) <= recent:
        return None

    change = mean(series[-recent:]) - mean(series[-(recent + baseline):-recent])
    if change > deadband:
        return TREND_UP
    if change < -deadband:
        return TREND_DOWN
    return TREND_FLAT

def fetch_cached(url, cache_key, ttl_seconds, parser):
    """Retrieve a data source through the cache.

    The raw response body is cached for `ttl_seconds`. A body only counts as
    good if `parser` can make sense of it, and the last good body is kept for
    LAST_GOOD_CACHE_TTL. If the source fails, the failure is remembered for
    RETRY_CACHE_TTL so the source is not hit on every render, and the last
    good body is used in the meantime. Each failed fetch is logged with
    `print()`.

    Args:
        url: The URL of the data source.
        cache_key: Key to store the response under.
        ttl_seconds: How long a good response stays fresh.
        parser: Function that takes the body string and returns parsed data,
            or None if the body is not usable.

    Returns:
        A tuple of the parsed data (None if the source has never returned
        good data) and True if it came from a fresh response, or False if it
        is the last good copy.
    """
    last_good_key = cache_key + "_last_good"

    body = cache.get(cache_key)
    if body == None:
        reply = http.get(url)
        if reply.status_code == HTTP_STATUS_OK:
            body = reply.body()
            data = parser(body)
            if data != None:
                cache.set(cache_key, body, ttl_seconds = ttl_seconds)
                cache.set(last_good_key, body, ttl_seconds = LAST_GOOD_CACHE_TTL)
                return data, True
            print("{}: {} returned data that could not be read".format(LIBRARY, url))
        else:
            print("{}: {} returned status {}".format(LIBRARY, url, reply.status_code))

        # An empty string marks a failed fetch until the retry period is over.
        cache.set(cache_key, "", ttl_seconds = RETRY_CACHE_TTL)
        body = ""

    if body != "":
        data = parser(body)
        if data != None:
            return data, True

    last_good = cache.get(last_good_key)
    if last_good == None:
        return None, False
    return parser(last_good), False

def is_stale(fresh, updated, max_age):
    """Decide whether data should be shown as out of date.

    Data is out of date if it is the last good copy from a source that can't
    be reached, or if the source itself has not updated for `max_age`.

    Args:
        fresh: True if the data came from a fresh response.
        updated: Time the source says the data is from, or None if unknown.
        max_age: Oldest acceptable age of the data, in seconds.

    Returns:
        True if the data is out of date.
    """
    if not fresh:
        return True
    if updated == None:
        return False
    return time.now().unix - updated.unix > max_age

def json_or_none(body):
    """Decode a JSON body without failing the app on bad input.

    Starlark has no exception handling, so a cheap check on the first
    character screens out HTML error pages before `json.decode` sees them.

    Args:
        body: Response body string.

    Returns:
        The decoded JSON value, or None.
    """
    text = body.strip()
    if not text or text[0] not in "[{":
        return None
    return json.decode(text)

#-------------------------------------------------------------------------------
# Parsers
#-------------------------------------------------------------------------------

def parse_kp(body):
    """Parse the planetary K-index product.

    Gives every 3-hour Kp in the product (about a week) and the planetary
    A-index for each complete UTC day. A daily A is the mean of the day's
    eight 3-hour ap values, the same way SWPC estimates it.

    Args:
        body: JSON body from KP_URL.

    Returns:
        Dict with kp and a, lists of readings oldest first (a may be empty),
        and updated, the time of the latest Kp, or None.
    """
    data = json_or_none(body)
    if type(data) != "list" or len(data) == 0:
        return None

    readings = [r for r in data if type(r) == "dict" and r.get("Kp") != None]
    if len(readings) == 0:
        return None

    days = {}
    day_order = []
    for reading in readings:
        if reading.get("a_running") == None:
            continue
        day = reading["time_tag"][:10]
        if day not in days:
            days[day] = []
            day_order.append(day)
        days[day].append(float(reading["a_running"]))

    return {
        "kp": [float(r["Kp"]) for r in readings],
        "a": [mean(days[d]) for d in day_order if len(days[d]) == 8],
        "updated": time.parse_time(
            readings[-1]["time_tag"],
            format = "2006-01-02T15:04:05",
        ),
    }

def parse_scales(body):
    """Parse the current NOAA space weather scales.

    Args:
        body: JSON body from SCALES_URL.

    Returns:
        Dict with r, s, g as integers (any may be None), or None.
    """
    data = json_or_none(body)
    if type(data) != "dict" or type(data.get("0")) != "dict":
        return None

    current = data["0"]
    result = {}
    for scale in ("R", "S", "G"):
        level = current.get(scale, {}).get("Scale")
        result[scale.lower()] = int(level) if level != None and level.isdigit() else None
    return result

def parse_xray(body):
    """Parse the GOES long-wavelength (0.1-0.8 nm) X-ray flux.

    Args:
        body: JSON body from XRAY_URL.

    Returns:
        Dict with flux, the latest flux in W/m^2, and updated, its time, or
        None.
    """
    data = json_or_none(body)
    if type(data) != "list":
        return None

    latest = None
    for reading in data:
        if type(reading) == "dict" and reading.get("energy") == "0.1-0.8nm" and \
           reading.get("flux") != None:
            latest = reading
    if latest == None:
        return None

    return {
        "flux": float(latest["flux"]),
        "updated": time.parse_time(latest["time_tag"], format = "2006-01-02T15:04:05Z"),
    }

def parse_daily_solar(body):
    """Parse the Daily Solar Data file (DSD.txt).

    The file covers the last 30 days, one line per day after the "#"
    comment header. The columns used here are: year month day 10.7cm-flux
    SESC-sunspot-number. Missing values are written as -999, which
    `isdigit()` rejects, so a missing day is skipped for that value only.

    Args:
        body: Text body from DAILY_SOLAR_URL.

    Returns:
        Dict with sfi and ssn, lists of daily values oldest first (either
        may be empty), and updated, the start of the latest day in the file,
        or None.
    """
    sfi = []
    ssn = []
    latest_day = None
    for line in body.splitlines():
        fields = line.split()
        if len(fields) < 5 or not fields[0].isdigit():
            continue
        latest_day = " ".join(fields[:3])
        if fields[3].isdigit():
            sfi.append(int(fields[3]))
        if fields[4].isdigit():
            ssn.append(int(fields[4]))

    if len(sfi) == 0 and len(ssn) == 0:
        return None
    return {
        "sfi": sfi,
        "ssn": ssn,
        "updated": time.parse_time(latest_day, format = "2006 1 2"),
    }

def xray_class(flux):
    """Convert an X-ray flux to a flare class string such as "B1.2".

    Args:
        flux: Long-wavelength X-ray flux in W/m^2.

    Returns:
        The class string, or None if there is no flux.
    """
    if flux == None or flux <= 0:
        return None

    index = len(XRAY_CLASSES) - 1
    for i, (_, base) in enumerate(XRAY_CLASSES):
        if flux >= base:
            index = i
            break

    letter, base = XRAY_CLASSES[index]
    tenths = int(math.round(flux / base * 10))

    # Rounding can push a value like B9.97 up to "B10.0"; show that as C1.0.
    # (tenths + 5) // 10 rounds whole tenths to the nearest whole number.
    if tenths >= 100 and index > 0:
        letter = XRAY_CLASSES[index - 1][0]
        tenths = (tenths + 5) // 10

    # X10 and above are shown as whole numbers.
    if letter == "X" and tenths >= 100:
        return "X{}".format((tenths + 5) // 10)
    return "{}{}.{}".format(letter, tenths // 10, tenths % 10)

#-------------------------------------------------------------------------------
# API
#-------------------------------------------------------------------------------

def get_space_weather():
    """Collect the current space weather.

    Returns:
        Dict with these keys. Any value or trend may be None if its source
        has never been reached, or if there are too few readings for a
        trend. A `stale_` flag is True when its values are out of date or
        missing.

            sfi, sfi_trend      10.7 cm solar flux (latest day) and trend
            ssn, ssn_trend      sunspot number (latest day) and trend
            kp, kp_trend        latest planetary K-index, rounded, and trend
            a, a_trend          planetary A-index (last full UTC day), rounded,
                                and trend
            r, s, g             NOAA scale levels, 0-5
            xray                GOES X-ray flare class string, such as "B1.4"
            stale_daily         for sfi and ssn
            stale_kp            for kp and a
            stale_scales        for r, s and g
            stale_xray          for xray

        Trends are TREND_UP, TREND_FLAT, or TREND_DOWN.
    """
    kp, kp_fresh = fetch_cached(KP_URL, "swpc_kp", KP_CACHE_TTL, parse_kp)
    scales, scales_fresh = fetch_cached(SCALES_URL, "swpc_scales", SCALES_CACHE_TTL, parse_scales)
    xray, xray_fresh = fetch_cached(XRAY_URL, "swpc_xray", XRAY_CACHE_TTL, parse_xray)
    daily, daily_fresh = fetch_cached(
        DAILY_SOLAR_URL,
        "swpc_daily_solar",
        DAILY_SOLAR_CACHE_TTL,
        parse_daily_solar,
    )

    stale_kp = kp == None or is_stale(kp_fresh, kp["updated"], KP_MAX_AGE)
    stale_scales = scales == None or is_stale(scales_fresh, None, 0)
    stale_xray = xray == None or is_stale(xray_fresh, xray["updated"], XRAY_MAX_AGE)
    stale_daily = daily == None or is_stale(daily_fresh, daily["updated"], DAILY_SOLAR_MAX_AGE)

    kp = kp or {}
    scales = scales or {}
    xray = xray or {}
    daily = daily or {}

    sfi = daily.get("sfi", [])
    ssn = daily.get("ssn", [])
    kp_values = kp.get("kp", [])
    a_values = kp.get("a", [])

    return {
        "sfi": sfi[-1] if sfi else None,
        "sfi_trend": trend(sfi, TREND_SFI),
        "ssn": ssn[-1] if ssn else None,
        "ssn_trend": trend(ssn, TREND_SN),
        "kp": int(math.round(kp_values[-1])) if kp_values else None,
        "kp_trend": trend(kp_values, TREND_KP),
        "a": int(math.round(a_values[-1])) if a_values else None,
        "a_trend": trend(a_values, TREND_A),
        "r": scales.get("r"),
        "s": scales.get("s"),
        "g": scales.get("g"),
        "xray": xray_class(xray.get("flux")),
        "stale_daily": stale_daily,
        "stale_kp": stale_kp,
        "stale_scales": stale_scales,
        "stale_xray": stale_xray,
    }
