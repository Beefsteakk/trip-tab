# Trip tab

Split trip spends with friends and see who owes whom. Static web app (GitHub Pages) with a Supabase database.

- Open the site, start a trip, then share the trip link (`?t=...`). Anyone with the link can view and add spends. No sign-up.
- Add it to your home screen from Safari (Share > Add to Home Screen) for an app icon with no browser bar.
- Database schema: `supabase/schema.sql`. Tables are locked; the browser only calls the trip functions with the trip code.
