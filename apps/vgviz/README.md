# VGViz

VGViz plays short stretches of SNES and Sega Genesis runs on a 64×32 display.

![An excerpt from a Super Mario World run](vgviz.webp)

## In rotation

Set **Render Interval** to **0** for a fresh draw each turn. Try **60 seconds**
for **Display Time**.

- **Games** — Check the games you want. New titles use the catalog's recommendation
  until you save their checkboxes.
- **Routes** — Skip chapters marked with warps or major glitches by default, or
  include all routes. Minor tricks can appear in either mode.
- **Start at** — Jump into a random moment, start at the beginning, or use a
  bookmark such as a boss fight or the final lap. Chapters without a bookmark
  start at the beginning in bookmark mode.

## Playback

The [game index](https://replay.computerbullshit.com/v1/catalog.json) supplies
the list in settings. When VGViz picks a game, it loads that game's chapter
list and requests just the bytes it needs from the animated WebP. The recordings
are framed for the display ahead of time and play at 20 frames per second.
The server needs internet access.
You don't need an account, API key, emulator or game files.
