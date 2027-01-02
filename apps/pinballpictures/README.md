# Pinball Pictures

A Tronbyt app that shows a random pinball backglass from the [Open Pinball Database](https://opdb.org)
(OPDB), boiled down to a hyper-pixelated version. Each time it comes up, it picks a machine, holds on the
top of the backglass, pans down to the bottom, holds, and pans back up, all within the app's time on screen.

![preview](pinball_pictures@2x.webp)

Works on the classic 64×32 Tidbyt, 2x (128-wide) panels, and 64×64 panels.

## Settings

Every filter starts at **All**. Filters combine: a machine has to pass all of them.

| Setting | Choices | Notes |
|---|---|---|
| Machine name | Off / Top / Bottom | Default Off. The name banner pans with the picture. |
| -> Machine Name Contents | Name / Name + year / Name + manufacturer / Name + year + manufacturer / Year | Used only when Machine name is Top or Bottom. |
| Type | All / Electromechanical / Solid State | OPDB's machine type. |
| Display Type | All / Lights / Score reels / Alphanumeric / Video / Dot Matrix / LCD / Multi-Select | OPDB's display field. |
| -> Multi-Select: *display* (six switches) | On / Off | Used only when Display Type is Multi-Select. |
| Years | All / a decade / Custom range | OPDB covers the 1930s to the 2020s. |
| -> Start year / End year | | Used only when Years is Custom range. Reversed years are swapped. |
| Manufacturer | All / 28 main manufacturers / All other manufacturers / Pick a manufacturer not listed | The main list follows Pinside's maker list, shown with OPDB's names. |
| -> Other manufacturer | Every manufacturer outside the main 28 | Used only when Manufacturer is Pick a manufacturer not listed. |
| Designer | All / one person | Sorted by last name. |
| Artist | All / one person | Sorted by last name. |

Settings marked -> are always shown, but only take effect when the setting above them is chosen.

If nothing matches, the display says **No machines match your filters**. To show two unrelated sets (say
1970s and 1990s), install the app twice.

## How it picks a picture

- **Every machine has an equal chance, however many editions it has.**
- A machine with special editions (OPDB aliases, e.g. Premium / LE) can have several backglasses. One is
  picked at random, and the banner uses that edition's name.
- **OPDB is the golden record.** Names, manufacturers, types, displays, designers and artists are shown as
  OPDB has them, with no local overrides.

## Data

Machine data and images come from OPDB, collected and pixelated by the author's scripts and served from
pinballspinner.com. The list is rebuilt weekly; the app caches it for a day and each image for a week.

If pinballspinner.com can't be reached, the display shows **Backglass list unavailable** (or **Image
unavailable** for a single picture) until it's back.

## Credits

- Machine data and images: [Open Pinball Database](https://opdb.org).
- Backglass art rights belong to its manufacturers and artists.
