# Muni Board

Live San Francisco Muni arrivals for two stops, styled like a departure board.

![Muni Board](muni_departures.webp)

Each line shows a route badge in Muni's colors, the stop and where the bus or train is headed (scrolling when long), the direction, and minutes until the next three arrivals. The first time blinks when a vehicle is less than a minute away.

## Setup

1. Get a free API key at [511.org/open-data/token](https://511.org/open-data/token) and paste it into **511.org API key**.
2. For each line, use **find a stop**: search a place, then pick the stop and line from the list. Each choice shows the stop name, its stop code and the direction.

Settings from the older Muni Departures version (line and stop code) keep working until you pick a stop.

## Display options

| Setting | Choices |
|---|---|
| Layout | Classic (big route badges) or Stacked (small badges, big times) |
| Direction | IN / OUT words or arrows |
| Top line | Stop name (DUBOCE/CHURCH) or line name (JUDAH) |
| Show where it's headed | On or off |
| Headed to | Neighborhood (DOWNTOWN) or the vehicle's last stop |
| Route badge text | White or dark |
| Badge edge | Lighter shade, white or none (Classic layout) |

Each line can also have its own name, destination label and color.

## Notes

- 511.org allows 60 requests an hour per key. The app asks once every 3 minutes per stop (about 40 an hour), so use one key per display.
- Square 64x64 panels get the destination on its own row.
