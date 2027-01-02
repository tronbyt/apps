# Battleship

Pull up a chair. The fleets are already at sea.

Battleship turns your Tidbyt or compatible Tronbyt display into a tiny naval showdown. Two fleets appear on two glowing grids, the computer admirals trade shots turn by turn, and every sunk ship goes up in a burst of color.

Each ship is built on its board one at a time, so you can watch both fleets take shape before the first shot is fired. Cyan, gold, green, purple, and orange hulls make it easy to see which ship is which, and a sunk ship settles into a darker shade of its own color.

Whether you're glancing over during a coffee break or watching the whole battle unfold, every game is different.

Less scrolling. More cannon fire.

## Display Previews

### Standard Display — 64 × 32

The classic layout: two 10 × 10 boards side by side, with a yellow bar showing which board is under fire.

![Battleship on a standard 64 × 32 display](battleship.webp)

### Square Display — 64 × 64

The square version stacks the two boards vertically so each one keeps its full size.

![Battleship on a square 64 × 64 display](battleship@64x64.webp)

### Wide 2× Display — 128 × 64

A bigger battlefield. The 2× version doubles every dimension, with larger cells and a larger explosion.

![Battleship on a wide 128 × 64 display](battleship@2x.webp)

## Features

- Standard Battleship rules — Five ships per side (lengths 5, 4, 3, 3, and 2), placed without overlap and without diagonals.
- Build-up placement — Both fleets appear one ship at a time, alternating between boards.
- Turn-by-turn play — Players alternate, one shot per turn, with no extra turns for hits.
- Hit and miss markers — Hits are red and misses are white.
- Sinking explosions — A multi-ring burst plays over each ship as it goes down.
- Color-coded ships — Each ship type has its own color, and sunk ships turn a darker shade.
- Smart opponents — Each computer player hunts on a checkerboard pattern, probes around hits, and extends lines of hits.
- Fresh game every time — Fleet positions and shots are random.
- Victory flash — The winning board blinks with green bars at the end.
- Resolution aware — Scales to 2× and stacks the boards on square canvases.
- Game Speed — Choose Slow, Medium, or Fast playback.

## Reading the Display

### Fleet Colors

| Ship | Length | Afloat | Sunk |
| --- | --- | --- | --- |
| Carrier | 5 | Cyan | Dark teal |
| Battleship | 4 | Gold | Dark gold |
| Cruiser | 3 | Green | Dark green |
| Submarine | 3 | Purple | Dark purple |
| Destroyer | 2 | Orange | Dark orange |

### Shots and Markers

- A red cell is a hit on a ship that is still afloat.
- A white cell is a miss.
- A yellow bar above a board shows which board is being fired on.
- Green bars above and below a board mean that board's owner won.

A ship is sunk when every one of its cells has been hit. When that happens, its cells change to the darker version of its color and the explosion plays.

### The Game Is Watch-Only

Tidbyt and Tronbyt apps do not accept input, so Battleship is a computer-versus-computer game. You can see both fleets the whole time, so there are no hidden boards. Both players use the same strategy, so the result is down to the random layouts and a bit of luck.

## Playback

A full game is roughly 250 frames and plays at about 10 frames per second, so most games take around 25 seconds. The app asks the display to show the full animation instead of cutting it off.

The random seed changes about every 15 seconds. Apps rendered in quick succession may produce the same game.


