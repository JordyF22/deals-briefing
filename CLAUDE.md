# Deals & Briefing app

Personal iPhone app + Python backend. Built in phases.

- Backend: Python on GitHub Actions every 30 min → docs/feed.json on GitHub Pages
- App: SwiftUI, in the ios/ folder, reads feed.json
- No AI or LLM API anywhere. All filtering and scoring is rule-based via config.yaml.
- Daily briefing comes from a pre-written lesson library in lessons/
- Never put secrets or keys in the repo (it's public). Secrets go in GitHub Secrets.
- Every feed source must fail quietly; one broken source never stops a run.
- Never guess values: if a number isn't in the source, leave it null.
- I'm learning: write simple, commented code and explain what you changed.
- Show me a plan before writing code, and ask about anything unclear.

## Status

- Phase 1 (backend) done and live. Repo: https://github.com/JordyF22/deals-briefing (public).
- Live feed: https://jordyf22.github.io/deals-briefing/feed.json (GitHub Pages serves /docs on main).
- The workflow commits a new feed every 30 min, so always `git pull` before making local changes.
- feed.json items have three fields beyond the original schema: `value_unit` ("usd", "points" or null), `is_free` (bool), and `expires_at` (UTC ISO time or null; only from a date stated in the title). See README for the full schema.
- Local Python is the macOS system 3.9: keep backend code 3.9-compatible (no `X | None` types). GitHub Actions uses 3.12.
- Reddit feeds are usually blocked (404/429/login redirect); they're kept and skipped quietly, so freebies are often empty.
