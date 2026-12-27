"""
live.py: adds fresh daily information to the briefing (no AI, no paid services).

  - Wikipedia "On this day" -> Market History (when your library has no entry
    for today's exact date) and up to 3 "More from this day" items
  - Wikipedia featured article -> "Interesting read"
  - SEC EDGAR -> key numbers and the 3 latest filings for each company

Once a day: the first run after the daily pick downloads everything and saves
the results in past_topics.json under today -> "live". The other runs that day
reuse them (so we don't hit SEC/Wikipedia 48 times a day, and the cards don't
change during the day). A source that failed is tried again on the next run.

Freshness: past_topics.json -> "live_history" remembers when each live item
was first shown. Anything shown on another day within the last 60 days
(config: wikipedia.repeat_after_days) is skipped.
"""

import logging
from datetime import date, timedelta

import sec
import wiki

log = logging.getLogger(__name__)

WIKI_OTD = "Wikipedia: On this day"
WIKI_FEATURED = "Wikipedia: Featured article"
SEC_SOURCE = "SEC EDGAR"


# ---------------------------------------------------------------------------
# Freshness (the 60-day rule)
# ---------------------------------------------------------------------------

def recently_shown(item_id, history, today, days):
    """True if this item was shown on ANOTHER day within the last `days` days.
    (Shown earlier today is fine: the same card stays up all day.)"""
    shown = history.get(item_id)
    if not shown or shown == today.isoformat():
        return False
    try:
        return today - date.fromisoformat(shown) < timedelta(days=days)
    except ValueError:
        return False


def remember(item_id, history, today, days):
    """Record that an item is shown today (unless it was already shown recently today)."""
    if not recently_shown(item_id, history, today, days) and history.get(item_id) != today.isoformat():
        history[item_id] = today.isoformat()


def forget_old(history, today, days):
    """Drop ids older than the window so past_topics.json doesn't grow forever."""
    for item_id, shown in list(history.items()):
        try:
            if today - date.fromisoformat(shown) >= timedelta(days=days):
                del history[item_id]
        except ValueError:
            del history[item_id]


# ---------------------------------------------------------------------------
# Each source (each one fails on its own without touching the others)
# ---------------------------------------------------------------------------

def update_on_this_day(cache, day, history, settings, wiki_config, health):
    """Fill cache["on_this_day"] once a day. Returns True if the cache changed."""
    if "on_this_day" in cache:
        health.ok(WIKI_OTD, len(cache["on_this_day"]))
        return False
    matches, problem = wiki.fetch_on_this_day(day, settings, wiki_config)
    if problem:
        health.failed(WIKI_OTD, problem)
        return False
    days = wiki_config.get("repeat_after_days", 60)
    fresh = [m for m in matches if not recently_shown(m["id"], history, day, days)]
    # Keep only what we might show: 1 for the history card + the "more" list.
    cache["on_this_day"] = fresh[:1 + wiki_config.get("more_from_this_day", 3)]
    health.ok(WIKI_OTD, len(matches))
    log.info("%s: %d finance/business event(s), %d fresh", WIKI_OTD, len(matches), len(fresh))
    return True


def update_featured(cache, day, history, settings, wiki_config, health):
    """Fill cache["featured"] once a day (None = nothing to show today)."""
    if "featured" in cache:
        health.ok(WIKI_FEATURED, 1 if cache["featured"] else 0)
        return False
    read, problem = wiki.fetch_featured(day, settings, wiki_config)
    if problem:
        health.failed(WIKI_FEATURED, problem)
        return False
    days = wiki_config.get("repeat_after_days", 60)
    if read and recently_shown(read["id"], history, day, days):
        log.info("%s: '%s' was shown recently, skipping", WIKI_FEATURED, read["title"])
        read = None
    cache["featured"] = read
    health.ok(WIKI_FEATURED, 1 if read else 0)
    return True


def update_sec(cache, companies, settings, sec_config, health):
    """Fill cache["sec"][ticker] once a day for each company with a ticker."""
    tickers = [c.get("ticker") for c in companies if c.get("ticker")]
    stored = cache.setdefault("sec", {})
    missing = [t for t in tickers if t not in stored]
    if not tickers:
        return False
    if not missing:
        health.ok(SEC_SOURCE, len(tickers))
        return False
    results, problem = sec.fetch_companies(missing, settings, sec_config)
    stored.update(results)  # whatever worked is kept, even if others failed
    if problem:
        health.failed(SEC_SOURCE, problem)
    else:
        health.ok(SEC_SOURCE, len(tickers))
    return bool(results)


# ---------------------------------------------------------------------------
# Main entry point (called by briefing.update_briefing)
# ---------------------------------------------------------------------------

def add_live_content(daily_briefing, companies, current, past, config, health):
    """Add the live cards to daily_briefing and companies (changes them in place).
    Returns True if past_topics.json needs saving."""
    settings = config.get("settings", {})
    wiki_config = config.get("wikipedia", {})
    sec_config = config.get("sec", {})
    day = date.fromisoformat(current["date"])
    days = wiki_config.get("repeat_after_days", 60)
    cache = current.setdefault("live", {})
    history = past.setdefault("live_history", {})
    changed = False

    # Each source is wrapped separately: a bug in one never hides the others.
    for name, update in [
        (WIKI_OTD, lambda: update_on_this_day(cache, day, history, settings, wiki_config, health)),
        (WIKI_FEATURED, lambda: update_featured(cache, day, history, settings, wiki_config, health)),
        (SEC_SOURCE, lambda: update_sec(cache, companies, settings, sec_config, health)),
    ]:
        try:
            changed = update() or changed
        except Exception as error:
            log.exception("%s: unexpected error, skipping", name)
            health.failed(name, "unexpected error: {}".format(error))

    # --- Market History + "More from this day" ---------------------------
    events = cache.get("on_this_day") or []
    library = daily_briefing.get("market_history")
    library_has_today = bool(library) and library.get("label") == "This day in market history"
    if events and not library_has_today:
        # Your library has nothing for today's exact date: use Wikipedia's best match.
        daily_briefing["market_history"] = wiki.as_market_history(events[0])
        extra = events[1:]
    else:
        extra = events
    more = [wiki.as_more_item(event) for event in extra[:wiki_config.get("more_from_this_day", 3)]]
    daily_briefing["more_from_this_day"] = more

    # --- Interesting read --------------------------------------------------
    daily_briefing["interesting_read"] = cache.get("featured")

    # --- SEC numbers and filings for each company -------------------------
    for company in companies:
        result = (cache.get("sec") or {}).get(company.get("ticker") or "")
        company["sec"] = result.get("sec") if result else None
        company["recent_filings"] = result.get("recent_filings", []) if result else []

    # --- Remember what we showed (60-day rule) -----------------------------
    shown = [item["id"] for item in more]
    history_card = daily_briefing.get("market_history") or {}
    if history_card.get("source") == wiki.SOURCE:
        shown.append(history_card["id"])
    if daily_briefing["interesting_read"]:
        shown.append(daily_briefing["interesting_read"]["id"])
    before = dict(history)
    for item_id in shown:
        remember(item_id, history, day, days)
    forget_old(history, day, days)
    return changed or history != before
