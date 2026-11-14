# Google Health

Shows your Fitbit or Pixel Watch data from the [Google Health API](https://developers.google.com/health), the replacement for the retired Fitbit Web API:

- **Today**: steps against your goal, distance, active zone minutes and calories.
- **Sleep**: last night's sleep time and stages.
- **Heart**: resting heart rate and heart rate variability, with a 7-day trend.
- **Weight**: your latest weigh-in and its trend.
- **Last workout**: distance, time and pace, with the GPS route drawn out. You can limit it to some workout types, such as running or cycling.

The app needs a Tronbyt server with OAuth clients (Settings > OAuth Clients), served over https.

## Setting up the Google sign-in

Google does not offer a shared sign-in for the Google Health API. You create your own Google Cloud project once (it's free), and Tronbyt uses it to sign you in. It takes about 10 minutes.

### 1. Start the client in Tronbyt

1. In Tronbyt, open **Settings > OAuth Clients** and choose **New OAuth Client**.
2. Fill in:
   - **Name**: `Google`
   - **Authorization endpoint**: `https://accounts.google.com/o/oauth2/v2/auth`
   - **Token endpoint**: `https://oauth2.googleapis.com/token`
3. Copy the **Redirect URI** shown on the form. It looks like `https://tronbyt.example.com/oauth/callback/<id>`. Keep this tab open: you'll paste the client ID and secret here in step 5.

The endpoints must be exactly these: the app is only offered clients whose endpoints match the ones it declares.

### 2. Create the Google Cloud project

1. Go to the [Google Cloud console](https://console.cloud.google.com/) and sign in with the Google account your watch syncs to.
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

   This step matters. In *Testing* mode Google signs you out after 7 days. An unverified app *in production* keeps working for personal use (under 100 users); you only see an "unverified app" warning when you sign in.

### 4. Create the OAuth client

1. Open **Clients > Create client**.
2. **Application type**: **Web application**. **Name**: `Tronbyt`.
3. Under **Authorized redirect URIs**, click **Add URI** and paste the redirect URI from step 1.
4. Click **Create** and copy the **Client ID** and **Client secret**. (Download the JSON too; Google only shows the secret once.)

If Google rejects the redirect URI, check that it starts with `https://` and uses a hostname, not an IP address.

### 5. Finish the client in Tronbyt

1. Back on the Tronbyt form, paste the **Client ID** and **Client secret** and click **Save**.
2. Install **Google Health** on a device, open its settings and click **Sign in** next to Google.
3. Google shows "Google hasn't verified this app". Click **Advanced > Go to Tronbyt (unsafe)**. It's your own project, so this is safe.
4. Leave all the permission boxes ticked and click **Continue**. A view whose permission you untick shows a "no access" message instead.

## Notes

- Data appears after your watch syncs with the Fitbit app on your phone, so today's numbers can lag a little.
- The Google Health API has no Daily Readiness or sleep score, so the app doesn't show them.
- Without the location permission, the Last workout view still works, but shows the workout's icon instead of its route.
- If the app says to sign in again, Google ended the sign-in: usually because the project is still in *Testing* (see step 3.6), or because you removed access in your Google account.
