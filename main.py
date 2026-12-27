"""
main.py: runs the whole pipeline and writes docs/feed.json.

    python main.py

Steps:
  1. Load config.yaml, seen_items.json and the previous docs/feed.json
  2. Collect fresh offers from every source (collector.py)
  3. Skip offers we've already seen; score the new ones (scorer.py)
  4. Send Discord alerts for new high-urgency offers (notifier.py)
  5. Merge new offers with the previous feed, keep only the last 7 days
  6. Pick the daily briefing and company of the day (briefing.py)
  7. Check the new feed against feed.schema.json (feed_check.py). Only if it
     passes, write docs/feed.json and seen_items.json. If it fails, yesterday's
     feed stays online, the reasons are logged, and the run exits with an error
     (so GitHub Actions marks it failed and sends the Discord failure message).
     (briefing.py writes past_topics.json)
"""

import json
import logging
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import yaml  # reads config.yaml (the package is called PyYAML)

from briefing import update_briefing
from collector import collect_all, format_time, parse_time
from feed_check import problems_with
from health import Health
from notifier import send_alerts
from scorer import build_rules, score_item, tidy_offer

# Paths are relative to this file, so the script works from any folder.
ROOT = Path(__file__).resolve().parent
CONFIG_PATH = ROOT / "config.yaml"
SEEN_PATH = ROOT / "seen_items.json"
FEED_PATH = ROOT / "docs" / "feed.json"

log = logging.getLogger("main")


def load_json(path, default):
    """Read a JSON file, or return `default` if it's missing or broken."""
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return default
    except json.JSONDecodeError:
        log.warning("%s is not valid JSON, starting fresh", path.name)
        return default


def save_json(path, data):
    """Write JSON safely: write to a temp file first, then swap it in.
    If the script crashes mid-write, the old file is still intact."""
    path.parent.mkdir(parents=True, exist_ok=True)
    temp_path = path.with_suffix(".tmp")
    with open(temp_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False, sort_keys=False)
        f.write("\n")
        f.flush()
        os.fsync(f.fileno())  # make sure it's really on disk before the swap
    os.replace(temp_path, path)  # the swap is atomic: readers see old or new, never half


def is_after(time_text, cutoff):
    """True if a '2026-12-26T14:03:00Z' time is later than cutoff."""
    try:
        return parse_time(time_text) >= cutoff
    except (TypeError, ValueError):
        return False  # missing/unreadable date: drop it rather than keep it forever


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)-7s %(message)s")

    with open(CONFIG_PATH, encoding="utf-8") as f:
        config = yaml.safe_load(f)
    settings = config["settings"]

    now = datetime.now(timezone.utc)
    now_text = format_time(now)

    # seen_items.json maps item id -> when we first saw it
    seen = load_json(SEEN_PATH, {})
    previous_feed = load_json(FEED_PATH, {})
    previous_items = previous_feed.get("items", [])

    # --- 1. Collect -------------------------------------------------------
    health = Health()  # records how each source did (feed.json "health" section)
    collected = collect_all(config, now, health)

    # --- 2. Score only items we haven't processed before ------------------
    rules = build_rules(config)
    new_items = []
    already_seen = dropped = 0
    for item in collected:
        if item["id"] in seen:
            already_seen += 1
            continue
        seen[item["id"]] = now_text  # remember it, even if it gets dropped below
        scored = score_item(item, rules)
        if scored is None:
            dropped += 1
        else:
            new_items.append(scored)

    # --- 3. Discord alerts for new high-urgency offers ---------------------
    send_alerts(new_items, config)

    # --- 4. Merge with the previous feed and keep the last N days ---------
    # Items from earlier runs aren't in `new_items` (they're "seen"),
    # so we carry them over from the old feed.json. Only types that a current
    # source still produces are kept, so removing a source cleans up its items.
    current_types = {source["type"] for source in config["sources"]}
    by_id = {item["id"]: item for item in previous_items if item.get("type") in current_types}
    for item in new_items:
        by_id[item["id"]] = item

    # Re-apply the title, offer-type and home-state rules to every offer, old
    # ones too, so a change in config.yaml shows up on the next run.
    by_id = {key: tidy for key, tidy in ((k, tidy_offer(v, rules)) for k, v in by_id.items()) if tidy}

    cutoff = now - timedelta(days=settings.get("keep_days", 7))
    items = [item for item in by_id.values() if is_after(item.get("published_at"), cutoff)]

    # Remove items whose stated end date has passed (expires_at null = keep).
    items = [item for item in items if not item.get("expires_at") or is_after(item["expires_at"], now)]

    # Most urgent first; ties broken by newest first.
    items.sort(key=lambda i: (i["urgency_score"], i["published_at"]), reverse=True)

    # --- 5. Forget very old seen IDs so the file doesn't grow forever -----
    seen_cutoff = now - timedelta(days=settings.get("seen_days", 30))
    seen = {
        item_id: first_seen
        for item_id, first_seen in seen.items()
        if is_after(first_seen, seen_cutoff)
    }

    # --- 6. Daily briefing and company of the day -------------------------
    try:
        daily_briefing, company = update_briefing(now, config, health)
    except Exception as error:
        # A briefing bug must never stop the offers from updating:
        # log it and keep whatever the previous feed had.
        log.exception("Briefing failed, keeping the previous one")
        health.warn("Briefing failed, showing the previous one: {}".format(error))
        daily_briefing = previous_feed.get("daily_briefing")
        company = previous_feed.get("company_of_the_day") or []

    # --- 7. Check, then write the files -----------------------------------
    feed = {
        "generated_at": now_text,
        "items": items,
        "daily_briefing": daily_briefing,
        "company_of_the_day": company,
        "health": health.to_json(previous_feed.get("health"), now_text),
    }

    # --- Summary (printed before the check so failures are easy to read) --
    log.info("-" * 50)
    for name, result in feed["health"]["sources"].items():
        log.info("  %-22s %s", name, "ok, {} item(s)".format(result["item_count"])
                 if result["ok"] else "FAILED: {}".format(result["error"]))
    for warning in feed["health"]["warnings"]:
        log.info("  warning: %s", warning)
    log.info("Collected %d | already seen %d | dropped by rules %d | new %d",
             len(collected), already_seen, dropped, len(new_items))

    problems = problems_with(feed)
    if problems:
        for problem in problems[:20]:
            log.error("Feed check failed: %s", problem)
        log.error("NOT publishing: keeping the previous docs/feed.json and seen_items.json")
        sys.exit(1)

    save_json(FEED_PATH, feed)
    save_json(SEEN_PATH, dict(sorted(seen.items())))
    log.info("feed.json now has %d items (last %d days)", len(items), settings.get("keep_days", 7))


if __name__ == "__main__":
    main()
