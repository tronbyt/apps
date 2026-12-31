# Tronbyt Firmware Updates

Shows when new firmware is available for your Tronbyt device, with the version it's running and the new one. By default it only appears on your display when there's an update, and skips its turn the rest of the time. Turn off **Only show when there's an update** to also see a screen saying your firmware is up to date, so you know it's working.

There's nothing to set up. Add the app to each device you want to hear about: it shows updates for the device it's on.

## How it works

- **Your device's firmware version** comes from your Tronbyt server, which knows the version each device reported when it last connected. As soon as you update the device, the message goes.
- **The latest version** is the newest firmware your Tronbyt server has for your device: the version its **Firmware** page would install. The server checks GitHub for new firmware itself, every 12 hours ([firmware-esp32](https://github.com/tronbyt/firmware-esp32/releases) for Tidbyts and other ESP32 displays, [Tronberry](https://github.com/tronbyt/tronberry/releases) for Raspberry Pi displays), so the app never contacts GitHub.
- If the device hasn't reported its version yet, the app stays hidden.

To update your device, open **Firmware** on its card on your Tronbyt server's home page. The server shows the right way to update it: over Wi-Fi, or over USB for firmware older than v1.4.6.

## Requirements

The app reads your device's details from your Tronbyt server, which needs Tronbyt Server v2.7.1 or later. Older servers can't run it.

## Run Tronbyt on your Umbrel

My [saltedlolly App Store](https://github.com/saltedlolly/umbrel-app-store) is a community app store for [Umbrel](https://umbrel.com) with apps I've packaged for it, including **Tronbyt**: a Tronbyt server that runs on your Umbrel. To add the store:

1. Open the **App Store** on your Umbrel.
2. Click **•••** in the top right, then **Community App Stores**.
3. Paste `https://github.com/saltedlolly/umbrel-app-store` and click **Add**.
4. Click **Open** next to "saltedlolly App Store".

Community app stores aren't official Umbrel services. Back up your data, and test an app before relying on it.

## Author

[saltedlolly](https://github.com/saltedlolly)
