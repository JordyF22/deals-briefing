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
- Discord alerts: new offers with urgency_score >= 8 (alerts.min_urgency in config.yaml), via the DISCORD_WEBHOOK_URL GitHub Secret. No secret = alerts skipped. A failed run also posts to Discord.
- Live sources (free, no keys): Wikipedia "On this day" (finance keywords in config.yaml -> Market History when the library has no exact-date entry, plus up to 3 `more_from_this_day`), Wikipedia featured article (`interesting_read`), SEC EDGAR (company `sec` numbers + 3 `recent_filings`). Fetched once a day, cached in past_topics.json. Live items never repeat within 60 days (`live_history`); lessons rotate as before.
- SEC needs a name + email User-Agent from the CONTACT_USER_AGENT GitHub Secret (never in the repo). No secret = SEC skipped, the app falls back to `numbers_as_of`.
- Wikipedia's feed service is scheduled for gradual deprecation from July 2026 (replacement TBD). If it breaks, `health` shows it and nothing else is affected.
- Reliability: all downloads go through net.py (20s timeout, 2 retries, User-Agent). main.py checks the feed against feed.schema.json and refuses to publish a broken or empty feed (the old one stays). `health` in feed.json reports every source.
- Tests: `python -m pytest` (backend, runs in the workflow before publishing). App tests: Product > Test in Xcode (BriefingTests target, sample feeds in ios/BriefingTests/Samples).
- Local Python is the macOS system 3.9: keep backend code 3.9-compatible (no `X | None` types). GitHub Actions uses 3.12.
- feed.json format: README.md (explained) and feed.schema.json (exact). Update both, the app models and the sample feeds when the format changes. Run `python validate_lessons.py` after editing anything in lessons/.

## App plan (Phase 3+ builds it this way)

Tabs: **Offers · Company · Briefing · Saved & Settings**. No deal or freebie models, views, filters or badges anywhere.

- **Offers**: card_offer items ranked by value, value badge, requirements, countdown from `expires_at` when it's set, Open button → in-app Safari view (SFSafariViewController).
- **Company** (done): today's company only (`company_of_the_day[0]`; per_day is 1) as a large card showing every field, an "As of FY____" label, and a button that opens `annual_report_url` in the in-app Safari view. No switcher. Below it: "Past companies", a searchable list stored in SwiftData (ArchiveEntry, kind "company"), filterable by industry.
- **Briefing**: four switchable sections, each card opening a full scrolling reader view with every field:
  Finance (`finance_alpha`), Investing (`investing_concept`), Fun Fact (`fun_fact`): the app shows only today's lesson (the first entry); Market History (`market_history`) is a single card. The history card's title is its `label` ("This day in market history" or "This week in market history") and shows year, headline, story, why it mattered and lesson for today. All four sections always show; an empty one (e.g. `market_history` null) shows a friendly "nothing today" card. Readers have a blurred top bar and Save to Vault / Mark read at the bottom.
- **Live data in the app (done)**: Company card shows SEC key numbers "As of FY____ (SEC filing)" (total debt with its long-term + current parts) and the 3 recent filings, falling back to the library's "As of" label when `sec` is null. Briefing shows the Interesting read card above the switcher, the Market History source + Wikipedia link, and "More from this day" under the history card. Settings lists source health. Decoding never crashes: a broken download keeps the saved feed and shows a "Couldn't update" banner.
- **Saved & Settings** (Phase 4): watchlist of saved offers, feed URL, Sync now, notification toggle.
- **Vault / Mark read / Archive** (done): SwiftData `ArchiveEntry` stores every lesson and company the app has shown (Archive.record on each new feed). Archive button at the top right of Briefing; filters: All, Finance, Investing, Fun facts, History, Saved.
- **Offers rules** (done): offer_types / blocked_offer_keywords, title_tags (-> `tags`, `states`, `original_title`) and home_state (empty = show all) in config.yaml; scorer.tidy_offer re-applies them to every offer each run.
- **Daily learning** (done): library runway (health + Discord when < 7 days), the full library in the feed + "Next lesson", review cards (`check_question`/`check_answer`, 1/3/7/21 days), "My takeaway" box (SwiftData, shown in the Archive), Related + Go deeper (`related`, `go_deeper`), "Do the math" on the company card (operating margin, debt vs. cash, only from SEC numbers), streak (a day counts with 1 read) + Sunday recap, `difficulty` + `track` (tracks finish before the next starts). All optional lesson fields are listed in README "Adding lessons".
- **Next: running a business** area (business_lessons, operator lens, weekly case study, business RSS). Waiting on the rest of the spec's Part 6; show a plan first.
- **Phase 5 widget**: top = today's fun fact or market history headline; bottom = the top card or bank offer. (Free Apple ID may block App Groups; the widget can fetch feed.json itself.) Share Extension saves links to the watchlist. No wishlist/price tracking.
