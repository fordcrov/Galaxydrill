# Galaxy Drill online leaderboard setup

The game is playable offline without a database. Version 1.0.52 includes the UI but global rankings stay disabled until a dedicated Supabase project is configured.

1. Create a dedicated Supabase project (do not reuse a database containing private data).
2. In Authentication, enable anonymous sign-ins. Configure rate limits and monitor abuse. The initial client does not yet support CAPTCHA tokens; add an interactive CAPTCHA flow before opening anonymous signup to large public traffic.
3. Run `supabase/leaderboard.sql` in the SQL Editor. It creates private tables with RLS and narrowly scoped RPC functions. No direct anonymous table access.
4. Copy the project URL and **publishable** (or legacy anon) key into `leaderboardConfig` in index.html. Never use a secret or service-role key. Commit and deploy through GitHub Pages.
5. Test joining with two independent browser profiles, names, periodic sync, weekly deltas, public entry removal, reconnect, offline mining and RLS permissions before inviting players.

## Limitations
- Client-reported scores from local saves are unverified. Bounds, authenticated ownership, SQL validation, rate limiting, and server-week baselines are only basic safeguards, not reliable anti-cheat. A fully competitive leaderboard would require server-authoritative gameplay/progression or independently validated event logs. No prizes are attached.
- Weekly scoring starts at the player's first successful submission that UTC week; pre-baseline progress is not counted. All-time scores are high-water records.
- Wealth means highest credit balance, not lifetime earnings (not historically tracked). Anonymous account sessions are local to the browser and not exported in save backups. Clearing site data can lose access to a public entry; remove the entry first or request admin removal. No email or full save is submitted.
- Score sync occurs on joining, every five minutes while visible/online, and reconnect. Pausing sync retains the public record; removal deletes the entry and weekly records. Offline mining works independently.
- Live integration and SQL execution require a real project and are not yet tested.
