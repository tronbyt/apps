"""
N0NBH band conditions for BandWatch.

Band condition ratings calculated by Paul Herrman, N0NBH, and published at
www.hamqsl.com. The feed is fetched at most once an hour, and the last good
copy is kept for two days and flagged as out of date when N0NBH can't be
reached.

Band Conditions Interface
-------------------------
Any band conditions library for BandWatch provides the same function and
returns the same dictionary, so a different source can be used by changing
only the `load()` line in `bandwatch.star`:

    load("n0nbh.star", "get_band_conditions")

get_band_conditions(config)
    config: the Tronbyt configuration object, passed through so a library
        can read its own settings. N0NBH has none.

    Returns None if there are no band conditions at all, otherwise a dict:

    {
        "source": "N0NBH",    # short name of the source
        "stale": False,       # True if the ratings are out of date
        "day": {              # one entry for each band group
            "80m-40m": "fair",
            "30m-20m": "good",
            "17m-15m": "poor",
            "12m-10m": "poor",
        },
        "night": {...},       # the same band groups
    }

    The band group keys are "80m-40m", "30m-20m", "17m-15m", and "12m-10m".
    The ratings are "good", "fair", "poor", and "unknown". A group that is
    missing from "day" or "night" is shown as unknown.
"""

load("cache.star", "cache")
load("http.star", "http")
load("xpath.star", "xpath")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

N0NBH_URL = "https://www.hamqsl.com/solarxml.php"

HTTP_STATUS_OK = 200

LIBRARY = "n0nbh"  # name shown in log messages

# Cache lifetimes, in seconds.
N0NBH_CACHE_TTL = 60 * 60  # N0NBH updates roughly hourly
RETRY_CACHE_TTL = 5 * 60  # wait this long before retrying a failed source
LAST_GOOD_CACHE_TTL = 2 * 24 * 60 * 60  # keep the last good copy for 2 days

# Band groups and ratings from the band conditions interface. N0NBH uses the
# same band group names in its feed.
BAND_GROUPS = ["80m-40m", "30m-20m", "17m-15m", "12m-10m"]
RATING_GOOD = "good"
RATING_FAIR = "fair"
RATING_POOR = "poor"
RATING_UNKNOWN = "unknown"

#-------------------------------------------------------------------------------
# Utility Functions
#-------------------------------------------------------------------------------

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

#-------------------------------------------------------------------------------
# Parser
#-------------------------------------------------------------------------------

def parse_n0nbh(body):
    """Parse the N0NBH solar XML feed into the band conditions format.

    Args:
        body: The XML body from N0NBH_URL.

    Returns:
        Band conditions dict, or None if the body has no band conditions.
    """
    if "<calculatedconditions>" not in body:
        return None

    doc = xpath.loads(body)
    conditions = {
        "source": "N0NBH",
        "stale": False,
        "day": {},
        "night": {},
    }

    found = 0
    for period in ("day", "night"):
        for group in BAND_GROUPS:
            value = doc.query(
                '//calculatedconditions/band[@name="{}" and @time="{}"]'.format(group, period),
            )
            rating = value.strip().lower() if value else ""
            if rating in (RATING_GOOD, RATING_FAIR, RATING_POOR):
                found += 1
            else:
                rating = RATING_UNKNOWN
            conditions[period][group] = rating

    if found == 0:
        return None

    return conditions

#-------------------------------------------------------------------------------
# API
#-------------------------------------------------------------------------------

def get_band_conditions(_config):
    """Band conditions from N0NBH, in the band conditions interface format.

    N0NBH's <updated> time is when the feed was generated, not when the
    ratings last changed, so the ratings are only out of date when N0NBH
    can't be reached and the last good copy is shown.

    Args:
        _config: A Tronbyt configuration object. N0NBH needs no settings.

    Returns:
        Band conditions dict (see the interface above), or None.
    """
    conditions, fresh = fetch_cached(N0NBH_URL, "n0nbh_xml", N0NBH_CACHE_TTL, parse_n0nbh)
    if conditions != None:
        conditions["stale"] = not fresh
    return conditions
