"""
briefing.py: picks the daily briefing and the company of the day.

Once a day, on the first run at or after 7:00 AM New York time (set in
config.yaml), it picks:
  - one unused lesson each from finance_alpha, investing_concept, fun_fact
  - one unused company from companies
  - the market history entry for today's date (or the closest within 3 days)
The picks are saved in past_topics.json, so every later run that day shows
the same briefing. Before 7 AM, yesterday's briefing keeps showing.

past_topics.json looks like:
{
  "today": {"date": "2026-12-27", "picks": {"fun_fact": "ff-001", ...}, "warnings": []},
  "history": {"fun_fact": [{"id": "ff-001", "date": "2026-12-27"}, ...], ...}
}
"""

import json
import logging
import os
from datetime import date
from pathlib import Path
from zoneinfo import ZoneInfo  # handles daylight saving automatically

from validate_lessons import check_file

ROOT = Path(__file__).resolve().parent
PAST_TOPICS_PATH = ROOT / "past_topics.json"

# Libraries that rotate: each lesson is used once before any repeats.
ROTATING = ["finance_alpha", "investing_concept", "fun_fact", "companies"]

log = logging.getLogger(__name__)


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def load_past_topics():
    try:
        with open(PAST_TOPICS_PATH, encoding="utf-8") as f:
            data = json.load(f)
    except (FileNotFoundError, json.JSONDecodeError):
        data = {}
    data.setdefault("today", None)
    data.setdefault("history", {})
    return data


def save_past_topics(data):
    temp_path = PAST_TOPICS_PATH.with_suffix(".tmp")
    with open(temp_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(temp_path, PAST_TOPICS_PATH)


def last_used_order(history):
    """{lesson id: position of its most recent use}. Higher = used more recently."""
    order = {}
    for position, record in enumerate(history):
        order[record["id"]] = position
    return order


# ---------------------------------------------------------------------------
# Picking rules
# ---------------------------------------------------------------------------

def pick_rotating(library, entries, history):
    """Pick the first never-used entry (in file order). If every entry has
    been used, pick the one used longest ago and return a warning too.

    Returns (entry or None, warning or None)."""
    if not entries:
        return None, "{}: no valid lessons, so nothing was picked".format(library)
    order = last_used_order(history)
    # Never-used entries get -1, so they come first; min() keeps file order on ties.
    choice = min(entries, key=lambda e: order.get(e["id"], -1))
    if choice["id"] in order:
        return choice, "{}: all {} lessons have been used, repeating the oldest. Add more lessons.".format(
            library, len(entries))
    return choice, None


def day_offset(month_day, today):
    """How many days from today to this MM-DD date, going the short way around
    the calendar: -1 = yesterday's date, 2 = two days from now.
    Uses the year 2000 (a leap year) so 02-29 entries work."""
    entry_day = date(2000, int(month_day[:2]), int(month_day[3:]))
    # Feb 29 doesn't exist in most years, so map today onto 2000 as well.
    today_2000 = date(2000, today.month, today.day)
    offset = (entry_day - today_2000).days
    # Wrap around New Year: Dec 30 -> Jan 2 is +3 days, not -363.
    if offset > 183:
        offset -= 366
    elif offset < -183:
        offset += 366
    return offset


def pick_market_history(entries, history, today, window_days):
    """Today's entry if there is one, else the closest within window_days.

    Returns (entry_with_label or None)."""
    order = last_used_order(history)
    candidates = []
    for entry in entries:
        offset = day_offset(entry["month_day"], today)
        if abs(offset) <= window_days:
            # Sort by: closest first, then earlier date on a tie (offset > 0
            # means "later"), then the one shown least recently.
            candidates.append(((abs(offset), offset > 0, order.get(entry["id"], -1)), offset, entry))
    if not candidates:
        return None
    _key, offset, entry = min(candidates, key=lambda c: c[0])
    label = "This day in market history" if offset == 0 else "This week in market history"
    return dict(entry, label=label)


# ---------------------------------------------------------------------------
# Main entry point (called by main.py)
# ---------------------------------------------------------------------------

def update_briefing(now_utc, config):
    """Returns (daily_briefing, company_of_the_day) for feed.json."""
    settings = config.get("briefing", {})
    zone = ZoneInfo(settings.get("timezone", "America/New_York"))
    local_now = now_utc.astimezone(zone)
    today_text = local_now.date().isoformat()

    # Load every library, keeping only lessons that pass validate_lessons.py.
    libraries, load_warnings = {}, []
    for library in ROTATING + ["market_history"]:
        valid, problems = check_file(library)
        libraries[library] = valid
        for problem in problems:
            log.warning("Lesson skipped: %s", problem)
        if problems:
            load_warnings.append("{}: {} problem(s), run validate_lessons.py".format(library, len(problems)))

    past = load_past_topics()
    current = past["today"]
    is_new_day = current is None or current.get("date") != today_text

    if is_new_day and local_now.hour >= settings.get("start_hour", 7):
        log.info("Picking a new briefing for %s", today_text)
        picks, warnings = {}, []

        for library in ROTATING:
            history = past["history"].setdefault(library, [])
            entry, warning = pick_rotating(library, libraries[library], history)
            picks[library] = entry["id"] if entry else None
            if entry:
                history.append({"id": entry["id"], "date": today_text})
            if warning:
                warnings.append(warning)

        history = past["history"].setdefault("market_history", [])
        history_pick = pick_market_history(
            libraries["market_history"], history, local_now.date(),
            settings.get("history_window_days", 3),
        )
        picks["market_history"] = history_pick["id"] if history_pick else None
        picks["market_history_label"] = history_pick["label"] if history_pick else None
        if history_pick:
            history.append({"id": history_pick["id"], "date": today_text})

        current = {"date": today_text, "picks": picks, "warnings": warnings}
        past["today"] = current
        save_past_topics(past)
    elif is_new_day:
        log.info("Before %s:00 in %s, keeping the previous briefing", settings.get("start_hour", 7), zone)

    return build_output(current, libraries, load_warnings)


def build_output(current, libraries, load_warnings):
    """Turn the saved picks (just ids) into the full lessons for feed.json.
    Looking lessons up fresh each run means a typo you fix shows up right away."""
    empty = {
        "date": None, "finance_alpha": None, "investing_concept": None,
        "fun_fact": None, "market_history": None, "warnings": list(load_warnings),
    }
    if not current:
        return empty, None  # very first run, before 7 AM: nothing picked yet

    picks = current.get("picks", {})
    by_id = {lib: {e["id"]: e for e in entries} for lib, entries in libraries.items()}

    def lookup(library):
        lesson_id = picks.get(library)
        return by_id[library].get(lesson_id) if lesson_id else None

    market_history = lookup("market_history")
    if market_history:
        market_history = dict(market_history, label=picks.get("market_history_label"))

    daily_briefing = {
        "date": current["date"],
        "finance_alpha": lookup("finance_alpha"),
        "investing_concept": lookup("investing_concept"),
        "fun_fact": lookup("fun_fact"),
        "market_history": market_history,
        "warnings": current.get("warnings", []) + list(load_warnings),
    }
    return daily_briefing, lookup("companies")
