# GymBabe

GymBabe is an admin bookkeeping app for recording gym income and expenses and reviewing profit summaries.

- Flutter mobile & Web PWA app: `flutter_gym_babe/`
- Laravel API: `backend/`
- Bookkeeping schema reference: `docs/schema.sql`
- Supabase Cloud setup & schema: `docs/supabase-setup.md`, `docs/supabase-schema.sql`

## GitHub Actions Workflows

- **Deploy Web PWA** (`.github/workflows/deploy-web.yml`): builds and deploys `flutter_gym_babe/` to GitHub Pages on pushes to `main` or manual dispatch.
- **Keep Supabase Alive** (`.github/workflows/keep-supabase-alive.yml`): sends a lightweight read-only `GET` ping (`/rest/v1/gymbabe_categories?select=id&limit=1`) every 3 days (`0 2 */3 * *`) to prevent Supabase Free Tier ~7-day auto-pause without rebuilding the PWA.
  - **Note (public repo 60-day limit):** Because this repository is currently public, GitHub automatically disables scheduled (`cron`) workflows if there are no commits for **60 days**. Re-enable the workflow from the **Actions** tab (or push a commit) if it becomes inactive.

See [backend setup and API routes](backend/README.md) and [Supabase setup guide](docs/supabase-setup.md) for setup details.
