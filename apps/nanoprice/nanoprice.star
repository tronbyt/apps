"""
Applet: Nano Price
Summary: Nano (XNO) price and 24h chart
Description: Shows the current price of Nano (XNO) in a currency you choose, its change over the last 24 hours and a chart of that day. Data from CoinGecko (one request per refresh, cached for 10 minutes).
Author: dhyabi2
"""

load("http.star", "http")
load("humanize.star", "humanize")
load("render.star", "canvas", "render")
load("schema.star", "schema")

# One request gives both the price (the last point) and the day's change (last vs first):
# CoinGecko's free API answers 429 to bursts, so the app never asks twice per refresh.
CHART_URL = "https://api.coingecko.com/api/v3/coins/nano/market_chart?vs_currency=%s&days=1"
TTL_SECONDS = 600

NANO_BLUE = "#209ce9"
UP_COLOR = "#2ecc71"
DOWN_COLOR = "#e74c3c"
PRICE_COLOR = "#ffffff"

# Display name -> (CoinGecko currency, prefix shown before the price)
CURRENCIES = {
    "USD": ("usd", "$"),
    "EUR": ("eur", "€"),
    "GBP": ("gbp", "£"),
    "CAD": ("cad", "C$"),
    "AUD": ("aud", "A$"),
    "SATS": ("btc", ""),
}
DEFAULT_CURRENCY = "USD"
SATS_PER_BTC = 100000000

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "currency",
                name = "Currency",
                desc = "Currency to show the Nano price in. SATS shows it in satoshis.",
                icon = "moneyBill",
                default = DEFAULT_CURRENCY,
                options = [schema.Option(display = name, value = name) for name in CURRENCIES],
            ),
            schema.Toggle(
                id = "show_chart",
                name = "24h chart",
                desc = "Draw the price over the last 24 hours.",
                icon = "chartLine",
                default = True,
            ),
        ],
    )

def format_price(value, currency):
    vs, prefix = CURRENCIES[currency]
    if vs == "btc":
        return humanize.float("#,###.", value * SATS_PER_BTC) + " sat"
    if value >= 100:
        return prefix + humanize.float("#,###.", value)
    if value >= 1:
        return prefix + humanize.float("#,###.##", value)
    return prefix + humanize.float("#,###.####", value)

def format_change(change):
    sign = "+" if change >= 0 else "-"
    return sign + humanize.float("#,###.#", abs(change)) + "%"

def day_prices(currency):
    """The last 24 hours of Nano prices, oldest first, or None."""
    vs = CURRENCIES[currency][0]
    resp = http.get(CHART_URL % vs, ttl_seconds = TTL_SECONDS)
    if resp.status_code != 200:
        print("price request failed: %s" % resp.status_code)
        return None
    prices = [p[1] for p in resp.json().get("prices", []) if len(p) == 2 and p[1] != None]
    if len(prices) < 2:
        return None
    return prices

def chart_points(prices, columns):
    """Average the day's prices into one point per pixel column.

    Plot draws around y = 0, so each point is relative to the first price:
    a rise is drawn above the axis and a fall below it.
    """
    first = prices[0]
    n = len(prices)
    buckets = min(columns, n)
    points = []
    for i in range(buckets):
        start = i * n // buckets
        end = max((i + 1) * n // buckets, start + 1)
        total = 0.0
        for price in prices[start:end]:
            total += price
        points.append((float(i), float(total / (end - start) - first)))
    return points

def main(config):
    currency = config.get("currency", DEFAULT_CURRENCY)
    if currency not in CURRENCIES:
        currency = DEFAULT_CURRENCY
    prices = day_prices(currency)
    if not prices:
        # No price: skip this cycle rather than show a wrong or empty one.
        return []

    price = prices[-1]
    change = (price / prices[0] - 1) * 100 if prices[0] > 0 else None

    scale = 2 if canvas.is2x() else 1
    width, height = canvas.size()
    font = "terminus-16" if scale == 2 else "tb-8"
    small_font = "terminus-12" if scale == 2 else "CG-pixel-3x5-mono"
    trend_color = UP_COLOR if change == None or change >= 0 else DOWN_COLOR

    header = [render.Text("XNO", font = font, color = NANO_BLUE)]
    if change != None:
        header.append(render.Text(format_change(change), font = small_font, color = trend_color))

    rows = [
        render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = header,
        ),
        render.Marquee(
            width = width,
            child = render.Text(format_price(price, currency), font = font, color = PRICE_COLOR),
        ),
    ]

    show_chart = config.bool("show_chart", True)
    points = chart_points(prices, width) if show_chart else None
    text_height = 2 * (16 if scale == 2 else 8) + scale
    chart_height = height - text_height
    if points and chart_height >= 4:
        rows.append(
            render.Padding(
                pad = (0, scale, 0, 0),
                child = render.Plot(
                    data = points,
                    width = width,
                    height = chart_height - scale,
                    color = UP_COLOR,
                    color_inverted = DOWN_COLOR,
                    fill = True,
                    fill_color = "#0f3d22",
                    fill_color_inverted = "#4a1612",
                ),
            ),
        )

    return render.Root(
        max_age = TTL_SECONDS,
        child = render.Padding(
            pad = (scale, 0, scale, 0) if not points else 0,
            child = render.Column(children = rows),
        ),
    )
