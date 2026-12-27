"""
briefing.py: picks the daily briefing and the company of the day.

Once a day, on the first run at or after 7:00 AM New York time (set in
config.yaml), it picks:
  - per_day unused lessons each from finance_alpha, investing_concept, fun_fact
  - per_day unused companies from companies
    (per_day is set in config.yaml, default 3)
  - the market history entry for today's date (or the closest within 3 days)
The picks are saved in past_topics.json, so every later run that day shows
the same briefing. Before 7 AM, yesterday's briefing keeps showing.

past_topics.json looks like:
{
  "today": {"date": "2026-12-27", "picks": {"fun_fact": ["ff-001", "ff-002", "ff-003"], ...}, "warnings": []},
  "history": {"fun_fact": [{"id": "ff-001", "date": "2026-12-27"}, ...], ...}
}
"""

import json
import logging
import os
from datetime import date
from pathlib import Path
from zoneinfo import ZoneInfo  # handles daylight saving automatically

import live
import notifier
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

def track_order(entries):
    """Put each track's lessons together, so the daily pick finishes one track
    before starting the next. A track sits where its first lesson is in the
    file; lessons with no "track" keep their place. Inside a track, file
    order is kept (write them easiest first).

    Example: [a(track X), b, c(track Y), d(track X)] -> [a, d, b, c]"""
    groups, by_track = [], {}
    for entry in entries:
        track = entry.get("track")
        if not track:
            groups.append([entry])            # no track: a group of one, in place
        elif track in by_track:
            by_track[track].append(entry)     # join its track's group
        else:
            by_track[track] = [entry]
            groups.append(by_track[track])    # a new track starts here
    return [entry for group in groups for entry in group]


def pick_rotating(library, entries, history, count):
    """Pick `count` entries: never-used ones first (in file order), then the
    ones used longest ago. The same entry is never picked twice in one day,
    so a library with fewer than `count` entries gives fewer picks.

    Returns (list of entries, warning or None)."""
    if not entries:
        return [], "{}: no valid lessons, so nothing was picked".format(library)
    order = last_used_order(history)
    # Never-used entries get -1, so they come first. sorted() keeps file
    # order for entries with the same value.
    choices = sorted(entries, key=lambda e: order.get(e["id"], -1))[:count]

    if len(entries) < count:
        return choices, "{}: only {} lesson(s), so only {} shown today. Add more lessons.".format(
            library, len(entries), len(entries))
    if any(choice["id"] in order for choice in choices):
        return choices, "{}: fewer than {} unused lessons left, repeating the oldest. Add more lessons.".format(
            library, count)
    return choices, None


def library_runway(libraries, past_history, per_day):
    """How long each rotating library lasts before lessons start repeating.
    "unused" = lessons never picked; days_left = how many more daily picks
    that covers (today's picks already count as used).
    Returns {"finance_alpha": {"total": 2, "unused": 0, "days_left": 0}, ...}."""
    runway = {}
    for library in ROTATING:
        used = {pick["id"] for pick in past_history.get(library, [])}
        entries = libraries.get(library, [])
        unused = sum(1 for entry in entries if entry["id"] not in used)
        runway[library] = {"total": len(entries), "unused": unused, "days_left": unused // per_day}
    return runway


def runway_warnings(runway, warn_days):
    """Readable warnings for libraries with fewer than warn_days days left."""
    out = []
    for library, info in runway.items():
        if info["days_left"] < warn_days:
            if info["days_left"] == 0:
                when = "repeats start tomorrow"
            else:
                when = "{} day(s) of new lessons left".format(info["days_left"])
            out.append("{}: {} ({} unused of {}). Add more lessons.".format(
                library, when, info["unused"], info["total"]))
    return out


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


def pick_time_check(now_utc, current, settings):
    """Is it time to pick a new briefing?

    Returns (today_text, local_now, pick_now):
      today_text  the date in the briefing time zone (New York), "2026-12-27"
      local_now   now, converted to that time zone
      pick_now    True on the first run at or after start_hour (7 AM) on a day
                  that doesn't have picks yet. ZoneInfo handles daylight saving,
                  so 7 AM means 7 AM New York time in both winter and summer."""
    zone = ZoneInfo(settings.get("timezone", "America/New_York"))
    local_now = now_utc.astimezone(zone)
    today_text = local_now.date().isoformat()
    is_new_day = current is None or current.get("date") != today_text
    pick_now = is_new_day and local_now.hour >= settings.get("start_hour", 7)
    return today_text, local_now, pick_now


# ---------------------------------------------------------------------------
# Main entry point (called by main.py)
# ---------------------------------------------------------------------------

def update_briefing(now_utc, config, health=None):
    """Returns (daily_briefing, company_of_the_day) for feed.json.
    company_of_the_day is a list of up to per_day companies."""
    settings = config.get("briefing", {})

    # Load every library, keeping only lessons that pass validate_lessons.py.
    libraries, load_warnings = {}, []
    for library in ROTATING + ["market_history"]:
        valid, problems = check_file(library)
        # Tracks only change the order of the daily rotation (not market history,
        # which goes by date).
        libraries[library] = track_order(valid) if library in ROTATING else valid
        for problem in problems:
            log.warning("Lesson skipped: %s", problem)
        if problems:
            load_warnings.append("{}: {} problem(s), run validate_lessons.py".format(library, len(problems)))

    past = load_past_topics()
    current = past["today"]
    today_text, local_now, pick_now = pick_time_check(now_utc, current, settings)

    if pick_now:
        log.info("Picking a new briefing for %s", today_text)
        picks, warnings = {}, []
        per_day = max(1, int(settings.get("per_day", 3)))

        for library in ROTATING:
            history = past["history"].setdefault(library, [])
            chosen, warning = pick_rotating(library, libraries[library], history, per_day)
            picks[library] = [entry["id"] for entry in chosen]
            for entry in chosen:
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
    elif current is None or current.get("date") != today_text:
        log.info("Before %s:00 in %s, keeping the previous briefing",
                 settings.get("start_hour", 7), settings.get("timezone", "America/New_York"))

    per_day = max(1, int(settings.get("per_day", 3)))
    daily_briefing, companies = build_output(current, libraries, load_warnings, per_day)

    # The whole lesson library, so the app's "Next lesson" button can keep
    # going after today's pick (it's small: a few KB per file).
    daily_briefing["library"] = lesson_library(libraries)

    # Library runway: how many days until each file starts repeating.
    runway = library_runway(libraries, past["history"], per_day)
    daily_briefing["library_runway"] = runway
    low = runway_warnings(runway, int(settings.get("runway_warning_days", 7)))
    for warning in low:
        if health is not None:
            health.warn(warning)
    # Tell Discord once a day (at the daily pick), not every 30 minutes.
    if pick_now and low and health is not None:
        notifier.send_text("📚 Lesson library running low:\n- " + "\n- ".join(low), config)

    # Fresh daily information (Wikipedia, SEC). Skipped in tests (health=None)
    # and before the very first pick.
    if health is not None and current:
        if live.add_live_content(daily_briefing, companies, current, past, config, health):
            save_past_topics(past)
    return daily_briefing, companies


def lesson_library(libraries):
    """Every valid lesson, in pick order, for feed.json daily_briefing.library.
    Market history entries get the same extra fields as the daily card.
    Companies are included (library text only, no live SEC numbers) so the
    app can open any lesson or company a "related" id points to."""
    out = {library: list(libraries.get(library, []))
           for library in ["finance_alpha", "investing_concept", "fun_fact"]}
    out["market_history"] = [dict(entry, label="Market history", source="Library", url=None)
                             for entry in libraries.get("market_history", [])]
    out["companies"] = list(libraries.get("companies", []))
    return out


def build_output(current, libraries, load_warnings, per_day=None):
    """Turn the saved picks (just ids) into the full lessons for feed.json.
    Looking lessons up fresh each run means a typo you fix shows up right away.

    finance_alpha, investing_concept, fun_fact and the company are LISTS
    (up to per_day each). market_history is a single entry or None.
    per_day also trims picks saved earlier, so lowering it in config.yaml
    shows up on the next run instead of the next day."""
    empty = {
        "date": None, "finance_alpha": [], "investing_concept": [],
        "fun_fact": [], "market_history": None, "more_from_this_day": [],
        "interesting_read": None, "warnings": list(load_warnings),
        "library_runway": {}, "library": {},
    }
    if not current:
        return empty, []  # very first run, before 7 AM: nothing picked yet

    picks = current.get("picks", {})
    by_id = {lib: {e["id"]: e for e in entries} for lib, entries in libraries.items()}

    def lookup(library):
        lesson_id = picks.get(library)
        return by_id[library].get(lesson_id) if lesson_id else None

    def lookup_list(library):
        ids = picks.get(library) or []
        if isinstance(ids, str):
            ids = [ids]  # past_topics.json saved before 3-a-day had one id, not a list
        found = [by_id[library].get(lesson_id) for lesson_id in ids]
        found = [entry for entry in found if entry]  # skip ids deleted from the library
        return found[:per_day] if per_day else found

    market_history = lookup("market_history")
    if market_history:
        # Library entries are marked as such; live.py may swap in a Wikipedia one.
        market_history = dict(market_history, label=picks.get("market_history_label"),
                              source="Library", url=None)

    daily_briefing = {
        "date": current["date"],
        "finance_alpha": lookup_list("finance_alpha"),
        "investing_concept": lookup_list("investing_concept"),
        "fun_fact": lookup_list("fun_fact"),
        "market_history": market_history,
        "more_from_this_day": [],      # filled by live.py
        "interesting_read": None,      # filled by live.py
        "warnings": current.get("warnings", []) + list(load_warnings),
    }
    # Copies, so live.py can add SEC data without changing the loaded library.
    companies = [dict(company, sec=None, recent_filings=[]) for company in lookup_list("companies")]
    return daily_briefing, companies
