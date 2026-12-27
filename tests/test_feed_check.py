"""Tests for feed_check.py: the schema check that runs before every publish."""

import copy

import pytest

from feed_check import problems_with
from health import Health


def good_feed():
    """A small feed that should pass."""
    return {
        "generated_at": "2026-12-27T12:00:00Z",
        "items": [{
            "id": "a1", "title": "Chase $300 Checking Bonus", "url": "https://example.com/a1",
            "tags": ["Update"], "states": [],
            "source": "Doctor of Credit", "type": "card_offer", "sub_tags": ["bank"],
            "value_text": "$300", "value_number": 300, "value_unit": "usd",
            "requirements_text": None, "published_at": "2026-12-26T10:00:00Z",
            "expires_at": None, "urgency_score": 3,
        }],
        "daily_briefing": {
            "date": "2026-12-27",
            "finance_alpha": [{"id": "fa-001", "title": "T"}],
            "investing_concept": [], "fun_fact": [],
            "market_history": {
                "id": "wiki-1", "year": 1929, "headline": "Crash", "story": None,
                "why_it_mattered": None, "lesson_for_today": None,
                "label": "This day in market history", "source": "Wikipedia",
                "url": "https://en.wikipedia.org/wiki/Wall_Street_Crash_of_1929",
            },
            "more_from_this_day": [],
            "interesting_read": None,
            "warnings": [],
        },
        "company_of_the_day": [{
            "id": "co-001", "name": "Costco", "ticker": "COST", "numbers_as_of": "FY2025",
            "annual_report_url": "https://example.com/ar.pdf",
            "sec": None, "recent_filings": [],
        }],
        "health": Health().to_json({}, "2026-12-27T12:00:00Z"),
    }


def test_good_feed_passes():
    assert problems_with(good_feed()) == []


def test_null_briefing_is_allowed_when_there_are_offers():
    feed = good_feed()
    feed["daily_briefing"] = None
    assert problems_with(feed) == []


@pytest.mark.parametrize("change, where", [
    (lambda f: f.pop("health"), "health"),
    (lambda f: f["items"][0].update(url="not a link"), "url"),
    (lambda f: f["items"][0].update(urgency_score=11), "urgency_score"),
    (lambda f: f["items"][0].update(value_unit="euros"), "value_unit"),
    (lambda f: f.update(company_of_the_day={"name": "Costco"}), "company_of_the_day"),
    (lambda f: f.update(generated_at="yesterday"), "generated_at"),
    (lambda f: f["daily_briefing"]["market_history"].update(source="Somewhere"), "source"),
])
def test_broken_feeds_fail_with_a_readable_reason(change, where):
    feed = copy.deepcopy(good_feed())
    change(feed)
    problems = problems_with(feed)
    assert problems and any(where in p for p in problems), problems


def test_empty_feed_is_refused():
    feed = good_feed()
    feed["items"] = []
    feed["daily_briefing"] = None
    feed["company_of_the_day"] = []
    assert problems_with(feed) == ["the feed is empty (no offers, no lessons, no companies)"]


def test_health_keeps_the_last_success_time_when_a_source_fails():
    previous = {"sources": {"SEC EDGAR": {"last_success": "2026-12-25T12:00:00Z"}}}
    health = Health()
    health.failed("SEC EDGAR", "HTTP 503")
    health.ok("Doctor of Credit", 15)
    out = health.to_json(previous, "2026-12-27T12:00:00Z")
    assert out["sources"]["SEC EDGAR"]["last_success"] == "2026-12-25T12:00:00Z"
    assert out["sources"]["Doctor of Credit"]["last_success"] == "2026-12-27T12:00:00Z"
