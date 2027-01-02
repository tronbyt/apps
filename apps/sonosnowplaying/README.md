# Sonos Now Playing

Shows what is playing on a Sonos system: cover art, title, artist, album, room, play state and a one-pixel progress line.

The Tronbyt server talks to the speakers directly on port 1400, so it has to be on the same network. There is no cloud account and no API key.

## Setup

1. Find the IP address of one speaker. Look for **About My System** (or **About Your System**) in the Sonos app's settings, or check your router's device list. It looks like `192.168.1.23`.
2. Enter it under **Speaker IP address**. Your rooms appear below it. If they don't, press **Refresh options**.
3. Pick what to **show**. With music in more than one room, choose **Follow the music**.

One address is enough. The app asks that speaker for the rest of the household, so it does not matter which one you pick, or whether it is grouped or half of a stereo pair.

Pixlet apps cannot search the network, so that first address has to be typed. After that the app remembers the other speakers. If the one you entered is unplugged it asks another, and if its address changes it finds it again. The memory lives in the server's cache, so it does not survive a restart unless the server uses Redis. To avoid the problem, reserve that speaker's address in your router (often called a DHCP reservation).

If the card says **Speaker unreachable**, check that the server and the speakers are on the same network, not a guest or separate smart-home network, and that nothing blocks port 1400.

## Settings

- **Speaker IP address.** Any one speaker. Once it answers, the settings below are filled in with your rooms.
- **Show.** The speaker above and its group, one chosen room, or **Follow the music**, which shows whichever room is playing. Two or three rooms share each turn on screen; with more, they take it in turns.
- **Skip (room).** Leaves a room out when following the music.
- **Room label.** Optional. Replaces the room name from Sonos. Not used when following the music.
- **Hide when nothing is playing.** On by default. Skips the app while the music is stopped or paused. Turn it off to see paused songs and a "Not playing" card.
- **Allow art from the internet.** Off by default. Only art served by the speaker is fetched.

Grouped rooms show as one card, for example `Kitchen +1`. A small crossed-out speaker means the music is playing but muted.

The song and the progress line are read when the card is drawn, so keep the app's update interval at 0 (every time it comes up). The line does not move while the card is on screen.
