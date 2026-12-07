# DDL BDM Field Day

Where the four BDMs are each day, read from their GoHighLevel calendars. Rebuilt from
Sam's Claude dashboard as a real site, refreshed every morning.

Same shape as the other DDL dashboards: one `index.html` on GitHub Pages, reading
Supabase **Other-Dashboard** (`tfpgywqmwnjesesfcmcg`) from the browser behind a sign-in.
No booking data is in this repo.

## The flow

1. n8n workflow **DDL BDM Field Day — GHL calendars → Supabase (daily 8am)**
   (`RdYBDJcN1QZw0YUU`, samddl1973.app.n8n.cloud) runs at 8:00 Australia/Melbourne.
2. It reads each BDM's calendar events and blocked slots from GHL
   (`/calendars/events`, `/calendars/blocked-slots`, credential "GHL private token
   (Plaud match)") for Monday of last week to four weeks on.
3. It posts them to `rpc/bdm_ingest` (credential "Supabase Other-Dashboard - BDM
   ingest", which carries the `x-bdm-ingest` secret). The function replaces that
   window: bookings GHL no longer returns are removed.
4. The page reads `bdm_booking` and `bdm_sync`. Row-level security lets only emails in
   `bdm_viewer` read them.

The workflow's **Refresh now** webhook runs the same pull on demand.

## Who can see it

Anyone with the password. The page signs in as one shared Supabase account,
`bdm-field-day@digitaldoorlocks.com.au`, so people type only the password. That account is the only
entry in `bdm_viewer`. To set or change the password, run `python3 set_password.py` on Mark's Mac;
it prompts for it and saves it nowhere else.

## Adding a BDM

Add them to `BDMS` in the n8n node **Window and BDMs** (name and GHL user id) and to
`BDMS` at the top of `index.html` (name, territory, colour).

## Type of booking

GHL has no type field. `categorise()` in `index.html` reads it from the title.
