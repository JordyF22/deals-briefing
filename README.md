# Offers & Briefing: Backend

A small Python pipeline that runs on GitHub Actions every 30 minutes and
publishes `docs/feed.json` for the iPhone app. It contains:

- **Card & bank offers** from Doctor of Credit, filtered and scored with rules (no AI)
- **A daily briefing**: 3 finance tips, 3 investing concepts, 3 fun facts, and
  "This day in market history", picked from a lesson library you write
- **Company of the Day**: 3 company profiles per day from the same library
- **Discord alerts** for new offers with an urgency score of 8 or more

Live feed: https://jordyf22.github.io/deals-briefing/feed.json

## Files

| File | What it does |
|---|---|
| `config.yaml` | Every rule: sources, keywords, urgency weights, alert threshold, briefing time, picks per day |
| `collector.py` | Downloads each feed; a broken feed is logged and skipped |
| `scorer.py` | Drops junk, tags offers, pulls out $/points and end dates, scores urgency 1–10 |
| `notifier.py` | Sends Discord alerts for new high-urgency offers |
| `briefing.py` | Picks the daily lessons and company at 7 AM New York time |
| `validate_lessons.py` | Checks the lesson files for mistakes |
| `main.py` | Runs everything and writes the output files |
| `lessons/*.json` | Your lesson library (5 files) |
| `seen_items.json` | Offer IDs already processed (so nothing is scored or alerted twice) |
| `past_topics.json` | Which lessons were picked on which day |
| `docs/feed.json` | The output the app reads |
| `.github/workflows/pipeline.yml` | Runs `main.py` every 30 min and commits the results |

## Run it locally

Needs Python 3.9 or newer (`python3 --version`).

```bash
python3 -m venv .venv            # 1. a private folder for this project's packages
source .venv/bin/activate        # 2. turn it on (every new terminal window)
pip install -r requirements.txt  # 3. install the packages
git pull                         # 4. get the bot's latest feed first
python main.py                   # 5. run the pipeline
```

The summary at the end shows each source, how many offers were new, and
whether any alerts went out. Open `docs/feed.json` to see the result.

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

## How the daily picks work

- The first run **at or after 7:00 AM New York time** (daylight saving handled)
  picks the day's lessons. Later runs that day reuse them. Before 7 AM,
  yesterday's briefing stays up.
- **Finance, investing, fun fact, company:** `per_day` of each (3, set in
  `config.yaml`): the first lessons (in file order) that have never been used.
  When fewer than 3 are unused, the ones used longest ago fill the gap and a
  warning appears in `daily_briefing.warnings`. The same lesson never appears
  twice in one day, so a file with only 2 lessons gives 2 picks.
  At 3 a day, each file needs about 90 lessons for a month without repeats.
- **Market history:** the entry whose `month_day` is today. If none, the
  closest one within 3 days, labeled "This week in market history". If
  nothing is within 3 days, `market_history` is `null` and the app hides the card.

Time, window and alert threshold are all in `config.yaml`.

## Discord alerts

1. In Discord: Server Settings → Integrations → Webhooks → New Webhook → Copy Webhook URL.
2. In GitHub: repo Settings → Secrets and variables → Actions → New repository
   secret. Name: `DISCORD_WEBHOOK_URL`, value: the URL. **Never put it in a file.**

Without the secret, alerts are skipped and everything else still runs.

## feed.json format

```json
{
  "generated_at": "2026-12-27T01:26:17Z",
  "items": [
    {
      "id": "a1b2c3d4e5f6",
      "title": "Chase Sapphire Preferred 100,000 Points Bonus",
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
      "...": "every field from market_history.json"
    },
    "warnings": []
  },
  "company_of_the_day": [ { "...": "every field from companies.json" } ]
}
```

- `type` is always `card_offer` for now.
- `sub_tags`: any of `travel`, `bank`, `card`.
- `value_unit`: `usd`, `points` or `null`. The `value_*` fields are `null` when the title has no amount.
- `requirements_text`, `expires_at`: `null` unless stated in the post. Offers are removed once `expires_at` passes.
- `finance_alpha`, `investing_concept`, `fun_fact` and `company_of_the_day` are
  **lists** of up to `per_day` (3) entries; empty `[]` before the first pick.
  `market_history` is a single entry or `null`.
- Any lesson field in `daily_briefing`, `market_history`, or `company_of_the_day` can be `null`.
- All times are UTC except `daily_briefing.date`, which is the New York date.

## Notes

- If a post has no publish date, the time it was collected is used.
- To re-score every offer after changing rules: `echo '{}' > seen_items.json && rm docs/feed.json && python main.py`.
  This can re-send Discord alerts for current offers.
