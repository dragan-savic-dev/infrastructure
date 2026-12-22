# ryudoku

The game Ryudoku: app repo `dragan-savic-dev/ryudoku-app` (React Native), its site and its
self-hosted OTA updates. One environment, `production`.

| What | Where |
| --- | --- |
| Zone `ryudoku.com` (registered at Aruba) | `zone.tf` |
| Hostnames: `ryudoku.com`, `www.`, `updates.` | `workers.tf` |
| R2 bucket `ryudoku-updates`, CI token, GitHub variables and secrets of the app repo | `app.tf` |

Outside OpenTofu: the code of the Workers `ryudoku-site` and `ryudoku-updates` (app repo,
workflow `website`), Firebase, Play Console, EAS, the name servers at Aruba.

All of it fits the free plans (Workers Free, R2 up to 10 GB, Analytics).

## First time

1. Spacelift: space, contexts and stack (`docs/spacelift.md`).
2. Confirm the first apply: zone, bucket, token, GitHub variables and secrets.
3. Aruba: replace the name servers with the output `name_servers`.
4. App repo: run the workflow `website`. It deploys the two Workers.
5. Set `workers_deployed = true` in `main.tf`, push, confirm the apply: the hostnames go live.
6. After the first AAB is uploaded by hand to the Play Console: `PLAY_AUTO_SUBMIT = "true"`.
