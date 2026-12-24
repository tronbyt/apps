# IFPA Events

Display a list of upcoming International Flipper Pinball Association events based on location.

![IFPA Events](ifpaevents.webp)

## Setup

The app needs your own IFPA API key. Request one from the [IFPA](https://www.ifpapinball.com/), then enter it in the app's **IFPA API Key** setting.

## Settings

- **Location**: where to look for events.
- **Max Distance**: how far away to look, in miles. Defaults to 50.
- **IFPA API Key**: your IFPA API key.

## Testing changes

Before submitting a change, render the app in these cases and check each one:

- No API key: shows a message asking for the key.
- An invalid API key: shows that IFPA did not accept the key.
- A location with no events nearby: shows "No events within N miles".
- A location with fewer than 3 events (e.g. Max Distance `9` from the default location): shows just those events.
- The default location: 3 scrolling events, date first.
- A 64x64 panel (`pixlet render -w 64 -t 64 ...`): 6 events.
- Max Distance set to something that isn't a number: falls back to 50 miles.
