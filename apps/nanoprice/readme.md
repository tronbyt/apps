# Nano Price

Shows the price of [Nano (XNO)](https://nano.org), a feeless cryptocurrency, together with its change over the
last 24 hours and a chart of that day.

- The first line shows `XNO` and the 24-hour change, in green when the price is up and red when it is down.
- The second line shows the current price in the currency you pick: USD, EUR, GBP, CAD, AUD, or satoshis (`SATS`).
- The chart shows the last 24 hours relative to the price a day ago. The line is green above that level and red
  below it. It can be switched off.

## Data

Prices come from CoinGecko's free public API (`/coins/nano/market_chart`, no key). The app makes one request per
refresh. The current price is the last point of the day's series, and the change compares it with the first point,
so the number and the chart always agree. Responses are cached for 10 minutes. If CoinGecko does not answer, the
app skips that cycle instead of showing an old or empty price.

On 2x (128x64) displays the text uses larger fonts and the chart has one point per column. On square (64x64)
displays the chart takes the extra height.
