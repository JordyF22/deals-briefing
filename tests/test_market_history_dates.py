"""Tests for MM-DD matching in briefing.py: exact days, the 3-day fallback,
New Year wrap-around and Feb 29."""

from datetime import date

from briefing import day_offset, pick_market_history


def entry(entry_id, month_day):
    return {"id": entry_id, "month_day": month_day, "headline": entry_id}


def test_same_day_is_zero():
    assert day_offset("12-26", date(2026, 12, 26)) == 0


def test_wraps_around_new_year():
    assert day_offset("01-02", date(2026, 12, 30)) == 3    # Dec 30 -> Jan 2
    assert day_offset("12-30", date(2027, 1, 2)) == -3     # Jan 2 -> back to Dec 30


def test_feb_29_on_a_leap_day():
    assert day_offset("02-29", date(2028, 2, 29)) == 0


def test_feb_29_in_a_normal_year_is_one_day_away():
    assert day_offset("02-29", date(2027, 2, 28)) == 1
    assert day_offset("02-29", date(2027, 3, 1)) == -1


def test_exact_day_gets_this_day_label():
    picked = pick_market_history([entry("a", "10-19")], [], date(2026, 10, 19), 3)
    assert picked["id"] == "a" and picked["label"] == "This day in market history"


def test_within_3_days_gets_this_week_label():
    picked = pick_market_history([entry("a", "10-22")], [], date(2026, 10, 19), 3)
    assert picked["label"] == "This week in market history"


def test_more_than_3_days_away_gives_nothing():
    assert pick_market_history([entry("a", "10-23")], [], date(2026, 10, 19), 3) is None


def test_closest_entry_wins():
    entries = [entry("far", "10-21"), entry("near", "10-20")]
    assert pick_market_history(entries, [], date(2026, 10, 19), 3)["id"] == "near"


def test_tie_prefers_the_earlier_date():
    entries = [entry("after", "10-20"), entry("before", "10-18")]
    assert pick_market_history(entries, [], date(2026, 10, 19), 3)["id"] == "before"


def test_feb_29_entry_shows_in_a_normal_year_as_this_week():
    picked = pick_market_history([entry("leap", "02-29")], [], date(2027, 2, 28), 3)
    assert picked["id"] == "leap" and picked["label"] == "This week in market history"
