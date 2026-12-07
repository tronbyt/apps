# WHL Scores

Live Western Hockey League scores on your Tronbyt or Tidbyt display.

WHL Scores shows live, upcoming, and final games for all WHL teams, with team colors and logos. Follow the whole league or focus on one team. Scores update every minute, and no API key is needed.

## Display Previews

### Standard Display (64 × 32)

![WHL Scores on a standard 64 × 32 display](whlscores.webp)

### Wide 2× Display (128 × 64)

The wide version uses sharper fonts and larger logos.

![WHL Scores on a wide 128 × 64 display](whlscores@2x.webp)

### Square Display (64 × 64)

Square panels show two games at a time, stacked.

![WHL Scores on a square 64 × 64 display](whlscores@64x64.webp)

## What It Shows

- **Live games:** score, period, and clock, with "END P1"-style text during intermissions
- **Final scores:** labelled Final, Final/OT, or Final/SO, with the winning score in gold
- **Upcoming games:** start time in your device's time zone, with each team's record (W-L-OTL)
- **Postponed games:** marked PPD (or CANC, SUSP, or DELAY)

## Which Games Appear

- **All Teams:** today's games. Until noon it also shows last night's final scores. If there are no games today, it shows the next day that has games.
- **Team Focus:** your team's most recent result and its next game. While your team is playing, only the live game is shown. On a square panel, the result and next game fit on one screen.

## Settings

| Setting | Options | Default |
|---|---|---|
| Location | Optional; shows game times in that location's time zone | Your device's time zone |
| Team Focus | All Teams, or any WHL team | All Teams |
| Rotation Speed | 3 to 15 seconds per game | 5 seconds |
| Display Type | Team Colors, Black, Stadium, Retro | Team Colors |
| Pre-Game | Team Record, Nothing | Team Record |
| Top Display | League Name, Current Time, Game Info Only | League Name |
| Top Display Color | White, Yellow, Red, Blue, Green, Orange | Orange |

### Display Types

- **Team Colors:** each team's row in its colors, with logos
- **Black:** logos on a dark background
- **Stadium:** scoreboard-style panels with team codes, no logos
- **Retro:** yellow text with team nicknames (T-BIRDS, TIPS, CANES and so on), no logos

## Data

Scores, schedules, records, team names, and logos come from the WHL's public HockeyTech (LeagueStat) feed, the same source whl.ca uses. The Team Focus list is loaded from the current regular season, so new and relocated teams appear without an app update.

## Notes

- Wenatchee, Penticton, and Saskatoon logos appear with white backgrounds, because that's how the WHL's logo server provides them.
- Game times use the start times published by the WHL, which reflect B.C., Alberta, and Manitoba's move to permanent daylight time in 2026.
