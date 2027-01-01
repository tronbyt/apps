# Tronbyt Server Updates

Shows when a new version of [Tronbyt Server](https://github.com/tronbyt/server) is available, with the version your server is running and the new one. By default it only appears on your display when there's an update, and skips its turn the rest of the time. Turn off **Only show when there's an update** to also see a screen saying your server is up to date, so you know it's working.

There's nothing to set up.

## How it works

- **Your server's version** comes straight from your Tronbyt server, so the message goes as soon as you update it.
- **The latest version** comes from [Tronbyt Server's releases on GitHub](https://github.com/tronbyt/server/releases), checked every 6 hours. If GitHub can't be reached, the last version found is used.
- If the app can't connect to GitHub, it shows "Can't connect to GitHub" every other time its turn comes round, until it can.
- A development build (its version looks like `dev-984fb97`) can't be compared with a release, so the app stays hidden on one, or says "Development build" if **Only show when there's an update** is off.

Tronbyt Server checks for new versions itself and shows "Update available!" at the bottom of its web pages. This app puts the same news on your display.

## Requirements

The app reads your server's version from your Tronbyt server, which needs Tronbyt Server v2.7.1 or later. Older servers can't run it: to hear about updates there, look for "Update available!" at the bottom of your server's web pages.

## Run Tronbyt on your Umbrel

My [saltedlolly App Store](https://github.com/saltedlolly/umbrel-app-store) is a community app store for [Umbrel](https://umbrel.com) with apps I've packaged for it, including **Tronbyt**: a Tronbyt server that runs on your Umbrel. To add the store:

1. Open the **App Store** on your Umbrel.
2. Click **•••** in the top right, then **Community App Stores**.
3. Paste `https://github.com/saltedlolly/umbrel-app-store` and click **Add**.
4. Click **Open** next to "saltedlolly App Store".

Community app stores aren't official Umbrel services. Back up your data, and test an app before relying on it.

## Author

[saltedlolly](https://github.com/saltedlolly)
