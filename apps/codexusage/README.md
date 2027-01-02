# Codex Usage

![Classic panel](codexusage.webp) ![Double resolution panel](codexusage@2x.webp) ![Square panel](codexusage@64x64.webp)

Displays your 5-hour and weekly ChatGPT Codex quotas, progress bars, and reset countdowns. Bars turn amber at 75% used and red at 90% used (`--` means that window wasn't reported).

## Setup

1. Add **Codex Usage** to your device in Tronbyt Server. Leave the token blank to preview **DEMO** mode.
2. Sign in with `codex login` (ChatGPT account). If Codex stores credentials on disk, copy `tokens.access_token` from `~/.codex/auth.json` into **Codex access token** without the `Bearer` prefix.
   - OpenAI Platform API keys, ID tokens, and refresh tokens will not work.
3. *(Optional)* Set **ChatGPT account ID** (`tokens.account_id`) only if you need to select a specific workspace.
4. *(Optional)* Turn off **Show remaining quota** to display **USED** instead of **LEFT**.

> **Security:** Use this app only on a trusted, private Tronbyt Server over HTTPS. The token field is marked secret in the UI, but the server reads it to query ChatGPT directly—treat it like a password and keep the rest of `~/.codex/auth.json` private. See the [Codex auth docs](https://developers.openai.com/codex/auth/).

## Troubleshooting

| Status | Meaning |
| --- | --- |
| **Check token** | Token was rejected or expired. The app cannot refresh tokens—paste a new one. |
| **No access** | ChatGPT denied access. Check your account and workspace ID. |
| **No limits** | The response did not include a 5-hour or weekly quota window. |
| **Unavailable** | Another HTTP error occurred. If rendering fails completely, check connectivity to `chatgpt.com`. |

## Notes

- No Codex installation or helper service is required on Tronbyt Server.
- Uses the internal [Codex client usage endpoint](https://github.com/openai/codex/blob/main/codex-rs/backend-client/src/client/rate_limit_resets.rs), which may change without notice.
