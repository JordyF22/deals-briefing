# Deals Feed: Backend (Phase 1)

A small Python pipeline that collects card/bank offers, freebies and deals from
RSS feeds, filters and scores them with **rules only** (no AI), and writes
`docs/feed.json` for the iPhone app to read.

## Files

| File | What it does |
|---|---|
| `config.yaml` | Every rule: sources, keywords, sub-tags, urgency weights, wishlist |
| `collector.py` | Downloads each feed; a broken feed is logged and skipped |
| `scorer.py` | Drops junk, tags items, pulls out $/points, free + end date, scores urgency 1–10 |
| `main.py` | Runs everything and writes the output files |
| `seen_items.json` | IDs already processed (so items aren't scored twice) |
| `docs/feed.json` | The output: the last 7 days of items |
| `.github/workflows/pipeline.yml` | Runs `main.py` every 30 min on GitHub |

## Run it locally

Needs Python 3.9 or newer (`python3 --version`).

```bash
# 1. Create a virtual environment (a private folder for this project's packages)
python3 -m venv .venv

# 2. Turn it on (do this in every new terminal window)
source .venv/bin/activate

# 3. Install the packages
pip install -r requirements.txt

# 4. Run the pipeline
python main.py
```

The last lines of output summarise each source (`failed` means it was blocked
or down; that's fine, it'll be tried again next run) and how many items were
kept. Open `docs/feed.json` to see the result.

**Run it a second time** and you'll see `new 0`: everything is in
`seen_items.json` now, and earlier items are carried over from the previous
`feed.json`.

## Changing the rules

Edit `config.yaml` and run again. Items already in the feed keep their old
scores. To re-score everything from scratch:

```bash
echo '{}' > seen_items.json && rm docs/feed.json && python main.py
```

## feed.json format

```json
{
  "generated_at": "2026-12-26T14:03:00Z",
  "items": [
    {
      "id": "a1b2c3d4e5f6",
      "title": "Chase Sapphire Preferred 75,000 Points Bonus",
      "url": "https://...",
      "source": "Doctor of Credit",
      "type": "card_offer",
      "sub_tags": ["travel"],
      "value_text": "75,000 Points",
      "value_number": 75000,
      "value_unit": "points",
      "is_free": false,
      "requirements_text": "after spending $5,000 in 3 months",
      "published_at": "2026-12-26T13:40:00Z",
      "expires_at": "2027-01-06T07:59:00Z",
      "urgency_score": 4
    }
  ],
  "daily_briefing": {
    "finance_alpha": null,
    "investing_concept": null,
    "fun_fact": null
  }
}
```

- `type`: `card_offer`, `freebie` or `deal`
- `value_unit`: `usd`, `points` or `null`; `value_*` fields are `null` when the title has no amount
- `is_free`: `true` only when the title says free / 100% off / $0 (not "free shipping", BOGO, or "free with $50 purchase")
- `requirements_text`: `null` when no requirement phrase was found
- `expires_at`: only set when the title states an end date ("Ends 12/26 at 11:59pm PT", "Valid thru 12/27"); otherwise `null`. Items are removed from the feed once this time passes.
- All times are UTC.

## Putting it on GitHub (later step)

1. Create a GitHub repo. It must be **public** for GitHub Pages on a free account.
2. Push this folder to it.
3. **Settings → Pages**: Source = *Deploy from a branch*, Branch = `main`, folder = `/docs`.
4. **Actions** tab: open *Update deals feed* → *Run workflow* to test it.
5. Your feed will be at `https://<your-username>.github.io/<repo-name>/feed.json`.

No secrets or API keys are needed. The workflow uses GitHub's built-in token.

## Notes

- **Reddit often blocks cloud servers** (403/429). The collector tries
  `old.reddit.com` as a backup and otherwise skips Reddit for that run.
- **Every run commits**, because `generated_at` changes (~48 small commits a day).
  This also keeps the repo "active", so GitHub doesn't pause the schedule.
- If a post has no publish date, the time it was collected is used instead.
