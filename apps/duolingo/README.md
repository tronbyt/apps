# Duolingo Dashboard for Tidbyt

This applet provides a user dashboard for [Duolingo](https://www.duolingo.com/). The app has three display views. Add multiple instances of the applet to display more than one view.

## Daily View

The Daily view shows progress towards a daily XP goal selected in the applet configuration. The daily XP goal set in the Duolingo app is ignored. The progress bar shows progress towards the selected goal. This view also displays today's XP and the current streak.

![Duolingo Dashboard Daily View](dayview.png)

## Week View

This view displays a chart of daily XP scores over the last week. Bars are grey when the daily goal was not achieved and gold when it was. Optional chart statistics add a header showing the current streak alongside today's XP, total XP, or the XP earned during the chart period.

![Duolingo Dashboard Week View](weekview.png)

## Two Week View

This is the same as Week View but includes the previous week's data as well.

![Duolingo Dashboard Two Week View](twoweekview.png)

## Other Features

- The applet hides itself from rotation when no XP has been earned during the selected chart period: one week, or two weeks in Two Week View.

## Authentication

Configure your Duolingo username and JWT token in the dashboard applet's configuration in Tidbyt or your self-hosted Tronbyt web interface.

To obtain the token, sign in to the Duolingo website, open your browser's developer tools, and find the `jwt_token` cookie for `duolingo.com`. Copy only its value into the applet's JWT Token field.

Keep this token private. Do not commit it to source control or include it in screenshots or shared logs. If authentication fails, obtain a fresh token from your signed-in browser and update the applet configuration.

## Self-Hosted Tronbyt Servers: Timezone Configuration

This section applies to the server running Tronbyt, including Raspberry Pi installations using Docker Compose. It does not refer to settings in the Duolingo mobile app or website.

The applet uses `time.tz()` to obtain its runtime timezone. In testing, sending `timezone=Local` to Duolingo returned an empty XP-summary list even though recent lessons existed. Configuring the Tronbyt server container with an explicit timezone name resolved the issue without hardcoding a timezone in the applet.

### Symptoms

The applet log may show:

```text
Using timezone Local
XP summary data retrieved from duolingo.com
WARNING: Duolingo returned no data suggesting no lessons have been completed for the last 14 days. App will be hidden.
```

An empty response does not necessarily mean that no lessons have been completed. Check the server timezone if you know recent activity exists.

### Raspberry Pi / Docker Compose Example

1. Connect to your Raspberry Pi using SSH:

   ```bash
   ssh YOUR_PI_USERNAME@YOUR_PI_IP_ADDRESS
   ```

2. Open the Docker Compose file used to run your Tronbyt server. The following example assumes the project is installed in `~/tronbyt-server`; adjust the path for your installation:

   ```bash
   nano ~/tronbyt-server/docker-compose.yaml
   ```

3. Under the existing `web` service's `environment:` section, add a `TZ` entry using your own timezone name:

   ```yaml
   services:
     web:
       environment:
         - TZ=America/New_York
   ```

   This is a partial example, not a replacement for the complete Compose file. Keep all existing settings and environment entries. Match their indentation. The variable is `TZ`, not `TX`.

   If your existing environment entries use mapping syntax instead of a list, use this format:

   ```yaml
   services:
     web:
       environment:
         TZ: America/New_York
   ```

   Choose the timezone appropriate for your installation. Do not copy `America/New_York` unless it matches your intended timezone. Examples include:

   | Location | Timezone name |
   | --- | --- |
   | New York / U.S. Eastern | `America/New_York` |
   | Chicago / U.S. Central | `America/Chicago` |
   | Denver / U.S. Mountain | `America/Denver` |
   | Los Angeles / U.S. Pacific | `America/Los_Angeles` |
   | London | `Europe/London` |
   | Sydney | `Australia/Sydney` |

4. Save the file. In nano, press Ctrl+O, press Enter, then press Ctrl+X.

5. Recreate the web container to apply the environment change:

   ```bash
   cd ~/tronbyt-server
   docker compose up -d --no-deps web
   ```

   Adjust the project directory and service name if your installation differs. The web interface will briefly be unavailable. Simply restarting the existing container does not apply changes to its configured environment variables.

6. Open the Duolingo dashboard applet's preview in your Tronbyt server web interface and check the log. It should show the configured timezone rather than `Local`, for example:

   ```text
   Using timezone America/New_York
   ```

   Confirm that XP summaries are retrieved and that the applet displays your activity.

### Notes for Maintainers

- Keep `timezone = time.tz()` in the shared applet code rather than hardcoding one user's timezone.
- Configure the timezone on each self-hosted Tronbyt server. A container-level `TZ` setting is not limited to this applet; consider other server workloads when choosing it.
- A correct host clock or a mounted `/etc/localtime` file alone does not establish that the applet receives an explicit timezone name. Check the applet's `Using timezone` log entry.
- An HTTP 401 response is an authentication failure, not evidence that no lessons have been completed. Check the configured JWT token separately from timezone troubleshooting.

## API and Caching Notes

Duolingo's API is undocumented and may change without notice. The applet uses caching to reduce requests.

In the current code, XP-summary requests have a 15-minute HTTP cache TTL. The username lookup has a seven-day HTTP cache TTL. The applet also caches start-of-day XP and streak values for 24 hours to support its running totals.
