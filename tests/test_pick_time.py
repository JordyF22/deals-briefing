"""Tests for the 7 AM New York check (briefing.pick_time_check), including both
daylight-saving switch days. In 2026 the US switches on March 8 and November 1."""

from datetime import datetime, timezone

from briefing import pick_time_check

SETTINGS = {"timezone": "America/New_York", "start_hour": 7}


def utc(*args):
    return datetime(*args, tzinfo=timezone.utc)


def picks(now, current=None):
    return pick_time_check(now, current, SETTINGS)[2]


def test_winter_7am_is_12_utc():
    assert not picks(utc(2026, 1, 15, 11, 59))   # 6:59 AM EST
    assert picks(utc(2026, 1, 15, 12, 0))        # 7:00 AM EST


def test_summer_7am_is_11_utc():
    assert not picks(utc(2026, 7, 15, 10, 59))   # 6:59 AM EDT
    assert picks(utc(2026, 7, 15, 11, 0))        # 7:00 AM EDT


def test_spring_forward_day():
    # March 8 2026: clocks jump 2 AM -> 3 AM, so 7 AM is already EDT (UTC-4).
    assert not picks(utc(2026, 3, 8, 10, 59))
    assert picks(utc(2026, 3, 8, 11, 0))


def test_fall_back_day():
    # November 1 2026: clocks go 2 AM -> 1 AM, so 7 AM is EST again (UTC-5).
    assert not picks(utc(2026, 11, 1, 11, 59))
    assert picks(utc(2026, 11, 1, 12, 0))


def test_late_evening_utc_is_still_the_previous_new_york_day():
    today_text, _local, _pick = pick_time_check(utc(2026, 12, 27, 3, 0), None, SETTINGS)
    assert today_text == "2026-12-26"            # 10 PM Dec 26 in New York


def test_no_second_pick_on_the_same_day():
    current = {"date": "2026-12-26", "picks": {}}
    assert not picks(utc(2026, 12, 26, 15, 0), current)


def test_next_day_picks_again():
    current = {"date": "2026-12-26", "picks": {}}
    assert picks(utc(2026, 12, 27, 12, 5), current)
