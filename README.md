# Offers & Briefing: Backend

A small Python pipeline that runs on GitHub Actions every 30 minutes and
publishes `docs/feed.json` for the iPhone app. It contains:

- **Card & bank offers** from Doctor of Credit, filtered and scored with rules (no AI)
- **A daily briefing**: a finance tip, an investing concept, a fun fact, and
  "This day in market history", picked from a lesson library you write
- **Company of the Day**: one company profile per day from the same library,
  with live numbers and recent filings from **SEC EDGAR**
- **Fresh daily reading** from **Wikipedia**: finance events from "On this day"
  and the featured article as an "Interesting read"
- **Discord alerts** for new offers with an urgency score of 8 or more, and a
  Discord message if a run fails
- **A health report** in the feed: which sources worked, how many items, warnings

Everything is free: no AI, no paid APIs, no API keys.

Live feed: https://jordyf22.github.io/deals-briefing/feed.json

## Files

| File | What it does |
|---|---|
| `config.yaml` | Every rule: sources, keywords, urgency weights, alert threshold, briefing time, picks per day |
| `net.py` | Every download goes through here: 20 s timeout, 2 retries with backoff, a clear User-Agent |
| `collector.py` | Downloads each feed; a broken feed is logged and skipped |
| `scorer.py` | Drops junk and non-financial offers, moves "(Update)"/"[GA]" out of titles into tags, pulls out $/points and end dates, scores urgency 1–10 |
| `notifier.py` | Sends Discord alerts for new high-urgency offers |
| `briefing.py` | Picks the daily lessons and company at 7 AM New York time |
| `live.py` | Adds the Wikipedia and SEC information once a day (the 60-day freshness rule lives here) |
| `wiki.py` | Wikipedia "On this day" (finance events only) and the featured article |
| `sec.py` | SEC EDGAR: key numbers from the latest annual report and the 3 newest filings |
| `health.py` | Builds the feed's `health` section |
| `feed.schema.json` | The exact shape of `feed.json` (JSON Schema) |
| `feed_check.py` | Checks a feed against the schema before it's published |
| `tests/` | pytest tests (run before every publish) |
| `validate_lessons.py` | Checks the lesson files for mistakes |
| `main.py` | Runs everything and writes the output files |
| `lessons/*.json` | Your lesson library (5 files) |
| `seen_items.json` | Offer IDs already processed (so nothing is scored or alerted twice) |
| `past_topics.json` | Which lessons were picked on which day, and which live items were shown (60-day rule) |
| `docs/feed.json` | The output the app reads |
| `.github/workflows/pipeline.yml` | Runs the tests, then `main.py`, every 30 min and commits the results |

## Run it locally

Needs Python 3.9 or newer (`python3 --version`).

```bash
python3 -m venv .venv            # 1. a private folder for this project's packages
source .venv/bin/activate        # 2. turn it on (every new terminal window)
pip install -r requirements.txt  # 3. install the packages
git pull                         # 4. get the bot's latest feed first
python -m pytest                 # 5. run the tests
python main.py                   # 6. run the pipeline
```

The summary at the end shows each source (ok or failed, and why), how many
offers were new, and whether any alerts went out. Open `docs/feed.json` to see
the result.

SEC is skipped locally unless you set your contact for that one terminal
(SEC requires a name and email in every request; it's never saved in the repo):

```bash
CONTACT_USER_AGENT="Your Name you@example.com" python main.py
```

A local run changes `docs/feed.json`, `seen_items.json` and `past_topics.json`.
To leave publishing to GitHub, undo them afterwards:

```bash
git checkout -- docs/feed.json seen_items.json past_topics.json
```

> GitHub commits a new feed every 30 minutes, so **always `git pull` before
> changing anything**, or your push will be rejected.

## Adding lessons

1. Open a file in `lessons/` and copy an existing entry as a template.
2. Give it a new, unique `id` (e.g. `co-003`) and fill in every field.
3. Check it:
   ```bash
   python validate_lessons.py
   ```
4. Commit and push. A lesson with a mistake is skipped (with a warning in the
   feed) instead of breaking the run, but the validator tells you exactly what's wrong.

| File | Fields |
|---|---|
| `finance_alpha.json` | id, title, hook, how_it_works, real_numbers_example (list), action_steps (list), risks_and_catches (list) |
| `investing_concept.json` | id, title, category_tag, plain_english_summary, real_world_example, key_takeaway |
| `fun_fact.json` | id, headline, the_fact, why_its_interesting, category |
| `market_history.json` | id, month_day ("MM-DD"), year (number), headline, story, why_it_mattered, lesson_for_today, category (crash, deal, bankruptcy, bubble, regulation, other) |
| `companies.json` | id, name, ticker (or null if private), industry, what_it_does, how_it_makes_money, biggest_costs, debt_and_capital_structure, interesting_fact, numbers_as_of (e.g. "FY2025"), annual_report_url (https) |

**Optional learning fields** (any file; lessons without them still work):

| Field | What it does in the app |
|---|---|
| `check_question` + `check_answer` | A review card 1, 3, 7 and 21 days after you mark it read. Add both or neither. |
| `related` | List of other lesson ids (any file), shown as tappable "Related" rows. Must exist. |
| `go_deeper` | List of `{"title": "...", "url": "https://..."}` links, opened in the in-app browser. |
| `difficulty` | `beginner`, `intermediate` or `advanced`, shown as a chip. |
| `track` | A series name, e.g. `"Credit cards 101"`. The daily pick finishes a track (in file order, so write it easiest first) before moving on. |

`python validate_lessons.py` also prints each file's **runway**: how many days
of new lessons are left before repeats start. Under 7 days (`runway_warning_days`
in `config.yaml`) it shows in `health`, Settings, and (once a day) on Discord.

## How the daily picks work

- The first run **at or after 7:00 AM New York time** (daylight saving handled)
  picks the day's lessons. Later runs that day reuse them. Before 7 AM,
  yesterday's briefing stays up.
- **Finance, investing, fun fact, company:** `per_day` of each (1, set in
  `config.yaml`): the first lessons (in file order) that have never been used.
  Lessons with a `track` are grouped first, so one track finishes before the next.
  When none are unused, the one used longest ago comes back and a warning
  appears in `daily_briefing.warnings`. At 1 a day, each file needs about 30
  lessons for a month without repeats. Lowering `per_day` applies on the next
  run. Earlier picks live on in the app's Archive.
- **Market history:** the entry whose `month_day` is today. If none, the
  closest one within 3 days, labeled "This week in market history". If
  nothing is within 3 days, `market_history` is `null` and the app hides the card.

Time, window and alert threshold are all in `config.yaml`.

## Which offers make it into the feed

All rules are in `config.yaml`:

- **Offer types** (`offer_types`): an offer is kept only if its title matches a
  keyword in one of the groups: credit cards, bank accounts, shopping portals,
  and the extras you chose (card perks, points transfer bonuses, payment apps).
  Anything else (Starlink, store promo codes) is dropped.
  `blocked_offer_keywords` ("promo code") always drop.
- **Clean titles** (`title_tags`): tags at the start of a title, like
  "(Update)" or "[GA, Select Counties]", move into the item's `tags` list
  ("Update", "GA only"), which the app shows as small chips. "[Ends ...]" tags
  are removed without a chip (the app's countdown shows the end date).
  The untouched title is kept in `original_title`.
- **Home state** (`home_state`, e.g. `"MA"`): offers limited to other states
  are hidden; nationwide offers stay. Empty (now) = show every offer.

These rules are re-applied to every offer in the feed on each run, so a change
shows up within 30 minutes, even for offers collected earlier.

## Live sources (free, no keys)

Each one fails on its own: if it's down, the others still run, the feed still
publishes, and `health` says what went wrong. Downloads happen once a day
(right after the 7 AM pick); the other runs that day reuse the results, and a
source that failed is tried again on the next run.

- **Wikipedia "On this day"** (`/api/rest_v1/feed/onthisday/events/MM/DD`):
  only events whose text has a word from `wikipedia.finance_keywords`
  (config.yaml) count. Words in `supporting_keywords` ("crash", "bank", ...)
  add to the score but can't qualify an event alone, so a train crash isn't
  market history. Score = 2 × finance words + supporting words; ties go to the
  most recent year.
  If your library has no entry for **today's exact date**, the best match
  becomes the Market History card (`source: "Wikipedia"`, with a link); its
  `why_it_mattered` and `lesson_for_today` are `null` (Wikipedia doesn't say,
  and we never make them up). Up to 3 more go in `more_from_this_day`.
- **Wikipedia featured article** (`/api/rest_v1/feed/featured/YYYY/MM/DD`):
  the "Interesting read" card.
- **SEC EDGAR** (`data.sec.gov`), for each Company of the Day with a ticker:
  revenue, operating income, debt and cash from the latest annual report
  (10-K), and the 3 newest filings. Total debt = long-term + current debt, only
  when both are reported for the same date. If SEC fails, the app shows the
  library's `numbers_as_of` instead. Rate limit: 5 requests/second (SEC allows 10).
- **Freshness:** a live item (Wikipedia event or featured article) is never
  shown again within 60 days (`wikipedia.repeat_after_days`).
  `past_topics.json` → `live_history` remembers when each was shown.
  Lessons keep their own rotation.

> Wikipedia says its feed service is scheduled for gradual deprecation
> starting July 2026, with replacement routes "to be determined". It still works
> today; if it stops, `health` will show "Wikipedia: ... FAILED" and the rest
> of the feed is unaffected.

### SEC contact (GitHub Secret)

SEC blocks requests without a name and email in the User-Agent. In GitHub:
repo Settings → Secrets and variables → Actions → New repository secret.
Name: `CONTACT_USER_AGENT`, value: `Your Name you@example.com`. Without it, SEC
is skipped (`health` says so) and everything else runs. Wikipedia also gets
this contact when it's set (their policy asks for one).

## Reliability

- **Downloads:** 20 s timeout, 2 retries with backoff (on 429 and 5xx errors), a clear User-Agent.
- **Never a broken feed:** before writing, the new feed is checked against
  `feed.schema.json`. If it fails, or is empty, nothing is published:
  yesterday's `docs/feed.json` stays up, the reasons go in the log, and the run
  fails (so you get a Discord message). Files are written atomically (to a
  temp file, then renamed), so a crash can't leave half a file.
- **Tests:** `python -m pytest` runs in the workflow before every publish; a
  failing test stops the run before anything changes.
- **Workflow:** one run at a time (concurrency group), `git pull --rebase`
  before pushing, and a Discord message if any step fails.

## Discord alerts

1. In Discord: Server Settings → Integrations → Webhooks → New Webhook → Copy Webhook URL.
2. In GitHub: repo Settings → Secrets and variables → Actions → New repository
   secret. Name: `DISCORD_WEBHOOK_URL`, value: the URL. **Never put it in a file.**

Without the secret, alerts are skipped and everything else still runs.
The same webhook gets a message when a run fails (with a link to the run).

## feed.json format

```json
{
  "generated_at": "2026-12-27T01:26:17Z",
  "items": [
    {
      "id": "a1b2c3d4e5f6",
      "title": "Chase Sapphire Preferred 100,000 Points Bonus",
      "original_title": "(Update) Chase Sapphire Preferred 100,000 Points Bonus",
      "tags": ["Update"],
      "states": [],
      "url": "https://...",
      "source": "Doctor of Credit",
      "type": "card_offer",
      "sub_tags": ["travel"],
      "value_text": "100,000 Points",
      "value_number": 100000,
      "value_unit": "points",
      "requirements_text": "after spending $5,000 in 3 months",
      "published_at": "2026-12-26T13:40:00Z",
      "expires_at": "2027-01-16T07:59:00Z",
      "urgency_score": 6
    }
  ],
  "daily_briefing": {
    "date": "2026-12-27",
    "finance_alpha": [ { "...": "every field from finance_alpha.json" } ],
    "investing_concept": [ { "...": "every field from investing_concept.json" } ],
    "fun_fact": [ { "...": "every field from fun_fact.json" } ],
    "market_history": {
      "label": "This day in market history",
      "source": "Library",
      "url": null,
      "...": "every field from market_history.json"
    },
    "more_from_this_day": [
      { "id": "wiki-otd-10-19-1987-3f2a9c1b", "year": 1987, "text": "Black Monday: ...",
        "url": "https://en.wikipedia.org/wiki/Black_Monday_(1987)", "source": "Wikipedia" }
    ],
    "interesting_read": {
      "id": "wiki-tfa-Downtown_Line", "title": "Downtown Line", "summary": "...",
      "url": "https://en.wikipedia.org/wiki/Downtown_Line", "thumbnail_url": "https://...",
      "source": "Wikipedia"
    },
    "warnings": []
  },
  "company_of_the_day": [
    {
      "...": "every field from companies.json",
      "sec": {
        "fiscal_year": 2025, "period_end": "2025-08-31", "form": "10-K",
        "revenue": 275235000000, "operating_income": 10383000000,
        "long_term_debt": 5713000000, "current_debt": 103000000, "total_debt": 5816000000,
        "cash": 14161000000, "source": "SEC EDGAR",
        "source_url": "https://www.sec.gov/Archives/edgar/data/909832/...-index.html"
      },
      "recent_filings": [
        { "form": "10-Q", "filed": "2026-12-12", "description": "10-Q", "url": "https://www.sec.gov/Archives/..." }
      ]
    }
  ],
  "health": {
    "checked_at": "2026-12-27T12:01:00Z",
    "sources": {
      "Doctor of Credit": { "ok": true, "item_count": 15, "error": null, "last_success": "2026-12-27T12:01:00Z" },
      "SEC EDGAR": { "ok": false, "item_count": 0, "error": "HTTP 503", "last_success": "2026-12-26T12:01:00Z" }
    },
    "warnings": []
  }
}
```

The exact rules are in `feed.schema.json`; every feed is checked against it
before it's published.

- `type` is always `card_offer` for now.
- `sub_tags`: any of `travel`, `bank`, `card`.
- `tags`: chips moved out of the title ("Update", "Targeted", "GA only"); `[]` if none.
- `states`: 2-letter codes the offer is limited to; `[]` = nationwide.
- `value_unit`: `usd`, `points` or `null`. The `value_*` fields are `null` when the title has no amount.
- `requirements_text`, `expires_at`: `null` unless stated in the post. Offers are removed once `expires_at` passes.
- `finance_alpha`, `investing_concept`, `fun_fact` and `company_of_the_day` are
  **lists** of up to `per_day` (now 1) entries; empty `[]` before the first pick.
  `market_history` is a single entry or `null`.
- Any lesson field in `daily_briefing`, `market_history`, or `company_of_the_day` can be `null`.
- `market_history.source` is `Library` or `Wikipedia`; `url` is set for Wikipedia.
- Lessons and companies carry any optional learning fields from the library
  (`check_question`, `check_answer`, `related`, `go_deeper`, `difficulty`, `track`).
- `daily_briefing.library`: every valid lesson in pick order (`finance_alpha`,
  `investing_concept`, `fun_fact`, `market_history`, `companies`; companies
  without SEC numbers). The app uses it for "Next lesson" and Related links.
- `daily_briefing.library_runway`: `{file: {total, unused, days_left}}` for the rotating files.
- `more_from_this_day`: up to 3; `[]` when there are none. `interesting_read` can be `null`.
- `sec` is `null` for private companies, or when SEC has no annual numbers or
  failed (then use `numbers_as_of`). Any number SEC didn't report is `null`;
  `total_debt` is `null` unless both debt parts are reported. All money is US dollars.
- `recent_filings`: up to 3, newest first; `[]` when there are none.
- `health.sources[name].last_success` carries over from earlier runs when a source fails.
- Every live item has a `source` field (`Wikipedia` or `SEC EDGAR`).
- All times are UTC except `daily_briefing.date` and `filed`/`period_end`
  (plain dates), and `daily_briefing.date` is the New York date.

## Notes

- If a post has no publish date, the time it was collected is used.
- To re-score every offer after changing rules: `echo '{}' > seen_items.json && rm docs/feed.json && python main.py`.
  This can re-send Discord alerts for current offers.
