# Google Health

Shows your Fitbit or Pixel Watch data from the [Google Health API](https://developers.google.com/health), the replacement for the retired Fitbit Web API:

- **Today**: steps against your goal, distance, active zone minutes and calories.
- **Sleep**: last night's sleep time and stages.
- **Heart**: resting heart rate with a 30-day trend, and the latest heart rate variability.
- **Weight**: your latest weigh-in and its trend.
- **Last workout**: distance, time and pace, with the GPS route drawn out. You can limit it to some workout types, such as running or cycling.

## Before you start

- **Tronbyt Server 2.7.0 or later**. To render the app with Pixlet on its own, use 0.55.1 or later.
- **Tronbyt opened over `https://` on a public domain name**, such as `tronbyt.example.com`. Google rejects plain `http://`, IP addresses and made-up endings such as `.local` or `.lan`. The server doesn't have to be reachable from the internet: only your browser opens the redirect address.
- **A personal Google account that is set up in the Google Health app** on your phone. Google Workspace accounts don't work, and an old Fitbit account has to be [moved to a Google account](https://support.google.com/fitbit/answer/14237024) first.

## Setting up the Google sign-in

Google does not offer a shared sign-in for the Google Health API. You create your own Google Cloud project once (it's free), and Tronbyt uses it to sign you in. It takes about 10 minutes.

### 1. Start the client in Tronbyt

1. Install **Google Health** on a device and open its settings. Under **Google**, click **Set up an OAuth client**.
2. The form is already filled in. Check that it says:
   - **Name**: `Google`
   - **Authorization endpoint**: `https://accounts.google.com/o/oauth2/v2/auth`
   - **Token endpoint**: `https://oauth2.googleapis.com/token`
3. Copy the **Redirect URI** shown on the form. It looks like `https://tronbyt.example.com/oauth/callback/<id>`. Keep this tab open and don't reload it, because a reload changes the URI. You'll paste the client ID and secret here in step 5.

You can also open the form from **Settings > OAuth Clients** and type these in yourself. The endpoints must be exactly these: the app is only offered clients whose endpoints match its own.

### 2. Create the Google Cloud project

1. Go to the [Google Cloud console](https://console.cloud.google.com/) and sign in. Any Google account can own the project; it doesn't have to be the one your watch syncs to.
2. Create a new project, for example `tronbyt-health`.
3. Open **APIs & Services > Library**, search for **Google Health API** and click **Enable**.

### 3. Configure the consent screen

1. Open **Google Auth Platform** (APIs & Services > OAuth consent screen) and click **Get started**.
2. **App information**: any app name (for example `Tronbyt`) and your email as the support email.
3. **Audience**: **External**.
4. **Contact information**: your email. Accept the policy and click **Create**.
5. Open **Data Access > Add or remove scopes** and add these four (paste them under "Manually add scopes" if they aren't listed):
   ```
   https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly
   https://www.googleapis.com/auth/googlehealth.sleep.readonly
   https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly
   https://www.googleapis.com/auth/googlehealth.location.readonly
   ```
   The location scope is only used to draw workout routes.
   Click **Update**, then **Save**. Google lists them as *restricted* scopes; that's expected.
6. Open **Audience** and click **Publish app** to move it from *Testing* to *In production*. Don't submit it for verification.

   This step matters. In *Testing* mode only accounts on the **Test users** list can sign in, and Google signs them out after 7 days. *In production* there is no list and no 7-day limit. Without verification the project can have up to 100 users, and you see an "unverified app" warning when you sign in. If you signed in while the project was still in *Testing*, sign in again after publishing.

### 4. Create the OAuth client

1. Open **Clients > Create client**.
2. **Application type**: **Web application**. **Name**: `Tronbyt`.
3. Under **Authorized redirect URIs**, click **Add URI** and paste the redirect URI from step 1.
4. Click **Create** and copy the **Client ID** and **Client secret**. (Download the JSON too; Google only shows the secret once.)

If Google rejects the redirect URI, see "Before you start". A saved URI can take from 5 minutes to a few hours to start working.

### 5. Finish the client in Tronbyt

1. Back on the Tronbyt form, paste the **Client ID** and **Client secret** and click **Save**. You return to the app's settings.
2. Save any other settings you changed, then click **Sign in** under Google. Use the account your watch syncs to.
3. Google shows "Google hasn't verified this app". Click **Advanced > Go to Tronbyt (unsafe)**. It's your own project, so this is safe.
4. Make sure all the permission boxes are ticked and click **Continue**. A view without its permission shows a "No access" message instead.

Each copy of the app signs in separately. For a second copy with another view, pick the same OAuth client and click **Sign in** again.

## Notes

- Data appears after your watch syncs with the Google Health app on your phone, so today's numbers can lag a little.
- The Google Health API has no Daily Readiness or sleep score, so the app doesn't show them.
- The Today view starts over at midnight in your device's time zone.

## Troubleshooting

| What you see | What to do |
|---|---|
| No **Sign in** button | Create the OAuth client (step 1). If you have one, compare its endpoints with step 1. |
| `redirect_uri_mismatch` from Google | The redirect URI in the Google client must match the one in **Settings > OAuth Clients** exactly. If you just added it, wait: Google can take up to a few hours. |
| `access_denied` from Google | You cancelled, or the project is in *Testing* and your account isn't a test user. Publish the app (step 3.6). |
| "Sign in to Google in the app settings" after it worked before | Google ended the sign-in. Usually the project is still in *Testing* (step 3.6), or you removed access in your Google account. Sign in again. |
| "No access to ... data" | Sign in again with every box ticked. If that doesn't help, check that the Google Health API is enabled (step 2.3) and that an old Fitbit account was moved to Google. |
| The Last workout view shows an icon instead of the route | The workout has no GPS data, or the location permission wasn't granted. |
| The app is missing from the rotation | Google returned an error. If it doesn't come back by itself, check that this Google account is set up in the Google Health app, or sign in with the account your watch uses. |
