# Offers & Briefing app

Personal iPhone app + Python backend. Built in phases.

- Backend: Python on GitHub Actions every 30 min → docs/feed.json on GitHub Pages
- App: SwiftUI, in the ios/ folder, reads feed.json
- No AI or LLM API anywhere. All filtering and scoring is rule-based via config.yaml.
- Daily briefing and Company of the Day come from a pre-written lesson library in lessons/
- Never put secrets or keys in the repo (it's public). Secrets go in GitHub Secrets.
- Every feed source must fail quietly; one broken source never stops a run.
- Never guess values: if a number isn't in the source, leave it null.
- I'm learning: write simple, commented code and explain what you changed.
- Show me a plan before writing code, and ask about anything unclear.

## Status

- Backend done and live (Phase 1 + Phase 2). Repo: https://github.com/JordyF22/deals-briefing (public; the name is kept so the feed URL doesn't change).
- Live feed: https://jordyf22.github.io/deals-briefing/feed.json (GitHub Pages serves /docs on main).
- The workflow commits a new feed every 30 min, so always `git pull` before making local changes.
- The deals/freebies feature was REMOVED (no Slickdeals, Reddit, wishlist or price tracking). Only card & bank offers (Doctor of Credit) remain.
- Discord alerts: new offers with urgency_score >= 8 (alerts.min_urgency in config.yaml), via the DISCORD_WEBHOOK_URL GitHub Secret. No secret = alerts skipped.
- Local Python is the macOS system 3.9: keep backend code 3.9-compatible (no `X | None` types). GitHub Actions uses 3.12.
- Full feed.json schema is in README.md. Run `python validate_lessons.py` after editing anything in lessons/.

## App plan (Phase 3+ builds it this way)

Tabs: **Offers · Company · Briefing · Saved & Settings**. No deal or freebie models, views, filters or badges anywhere.

- **Offers**: card_offer items ranked by value, value badge, requirements, countdown from `expires_at` when it's set, Open button → in-app Safari view (SFSafariViewController).
- **Company**: `company_of_the_day` is a list of 3 (per_day in config.yaml); a segmented switcher (ticker, or name if private) picks which one shows as a large card showing every field, an "As of FY____" label (from `numbers_as_of`) on the numbers, and a button that opens `annual_report_url` in the in-app Safari view. Below it: a searchable list of past companies stored in SwiftData, filterable by industry.
- **Briefing**: four switchable sections, each card opening a full scrolling reader view with every field:
  Finance (`finance_alpha`), Investing (`investing_concept`), Fun Fact (`fun_fact`) are lists of 3, shown as 3 stacked numbered cards; Market History (`market_history`) is a single card. The history card's title is its `label` ("This day in market history" or "This week in market history") and shows year, headline, story, why it mattered and lesson for today. Hide the card when `market_history` is null.
- **Saved & Settings** (Phase 4): watchlist of saved offers, feed URL, Sync now, notification toggle.
- **Phase 4 Vault / Mark read / Archive**: cover all four briefing card types plus companies. Archive filters: All, Finance, Investing, Fun facts, History, Saved.
- **Phase 5 widget**: top = today's fun fact or market history headline; bottom = the top card or bank offer. (Free Apple ID may block App Groups; the widget can fetch feed.json itself.) Share Extension saves links to the watchlist. No wishlist/price tracking.
