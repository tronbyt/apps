# Contributing a station to Radio Station Tracker

You can request a station or send a pull request with the change. Include the call letters (and HD channel, if applicable), frequency and band, city and state or market, format, and a link to the station's public playlist or player. If you know the metadata provider, include the public feed URL or station ID and when you checked it. For a correction, include the existing selection ID if you know it, what changed, and a source for the change.

## Find the metadata feed

Start with the station's own player or playlist. A documented API or public player feed is preferable to parsing a web page. Check that the response is for the exact station or subchannel and compare it with the station's published playlist during a music segment. If you can, check again after a track or program change. In your PR, say whether the feed reports a current track, a last played item, a program, or an unclassified text field. Include a short example with the time checked and timezone if they matter. Leave private credentials, session cookies, and account tokens out of the submission.

## Use an existing provider

Search [stations.star](stations.star) and [providers/](providers/) for the call letters and any existing selection ID. Match the endpoint and response shape to the provider's adapter. Search for an existing entry before adding a new one, since the app combines several station tables.

| Provider or feed | Where to add or update the entry | Feed identifier |
| --- | --- | --- |
| iHeart, Audacy, or Triton | `providers/iheart_stations.star`, `providers/audacy_stations.star`, or `providers/triton_stations.star` | Provider's `id`, using the value type already in the table |
| Townsquare via AmperWave | [providers/townsquare_stations.star](providers/townsquare_stations.star) | Numeric AmperWave `id` |
| SoCast, RadioAPI, TraxDB, or StreamGuys | `providers/socast_stations.star`, `providers/radioapi_stations.star`, `providers/traxdb_stations.star`, or `providers/streamguys_stations.star` | Public metadata `url` |
| Aiir or Radio.co | `providers/aiir_stations.star` or `providers/radio_co_stations.star` | Aiir `mount` and verified field `order`, or Radio.co `id` |
| BBC, Radio France, or RadioKing | [BBC](providers/bbc.star), [Radio France](providers/radio_france.star), or [RadioKing](providers/radioking.star) station map | BBC service ID, numeric Radio France player ID, or RadioKing widget slug |
| K-LOVE network | `providers/klove_stations.star` or `providers/klove_extra_stations.star` | The shared network feed. Verify the station carries that programming. |
| Cadence, standalone AmperWave, or another provider mapped directly | [stations.star](stations.star) under `STATIONS` and `STATION_INFO` | Copy the shape of an existing entry for that provider. Cadence music entries take the widget URL and station timezone. |

The provider tables also supply `frequency`, `market`, and `genre`. If the service has no single broadcast frequency, leave it empty. For a direct entry, add those fields as a tuple in `STATION_INFO` under the same key. Preserve the selection ID when correcting a station's details or switching its feed, since existing installations store that ID. If a station changes providers, move the mapping so one entry owns the ID.

For a translator, simulcast, or alternate frequency that carries the same programming, add a unique selection ID in [providers/station_variants.star](providers/station_variants.star). Point `base` at the existing station and set the local `callsign`, `frequency`, `market`, and `genre`. The display shows the call letters and local details while the adapter uses the base feed. Use a separate feed for an HD channel or other frequency with different programming.

## Support an independent station or a new provider

If the station uses a unique feed, add a module in [providers/stations/](providers/stations/) named for the call letters, following [KHOL's adapter](providers/stations/khol.star) as an example. The app expects the adapter to return `(artist, title, album)` or `None` when there is no usable item. Use an empty string for unavailable fields. Keep the request, parsing, and freshness rules in the adapter. Register the module and its dispatch in [stations.star](stations.star), add the station to `STATIONS` and `STATION_INFO`, and add a provider label in `radio_station_tracker.star` if the default label needs a friendlier name.

If several stations use the same interface, put the reusable adapter in `providers/` and pass the station ID or URL through the registry. Follow the existing adapter's caching pattern and any limits set by the service. Handle non-success responses and missing or malformed fields. Check timestamps when available. A last played item without an end time can be useful, but describe its timing accurately in the PR.

For a feed that reports scheduled programs, see the `cadence_program` entries with `status = "programs"` in [providers/experimental_stations.star](providers/experimental_stations.star). That file also holds explicitly labeled entries that returned no data when checked. If a feed is stale, blocked, or unidentified, share the finding in the issue or PR so it can be revisited.

## Test and submit

Use the Tronbyt Pixlet version in the repository's `PIXLET_VERSION`. From the root of the Tronbyt apps checkout, run the directory check and render your station using its selection ID. Replace `KEXP` in the example with your station's ID.

```sh
pixlet check apps/radiostationtracker
pixlet render apps/radiostationtracker station=KEXP show_frequency=true show_location=true show_genre=true -o /tmp/radiostationtracker-test.webp
```

Verify the dropdown and the rendered call letters, local details, and available track or program fields. For an adapter change, also exercise an unavailable or expired response if you can, and render an existing station that uses the same adapter. In your PR to [tronbyt/apps](https://github.com/tronbyt/apps), include the station information, source links, observed feed behavior, and test results. For requests without code, the same information helps someone pick up the work.
