"""Tests for scorer.py: the rule-based filtering, value, end-date and urgency rules.
They use the real config.yaml, so changing a rule there can make a test fail on purpose."""

import pytest
import yaml

from scorer import build_rules, score_item


@pytest.fixture(scope="module")
def rules():
    with open("config.yaml", encoding="utf-8") as f:
        return build_rules(yaml.safe_load(f))


def make_item(title, published_at="2026-12-26T00:00:00Z", summary="", trusted=True):
    """A collected item as collector.py produces it."""
    return {
        "id": "abc123", "title": title, "url": "https://example.com/post",
        "summary": summary, "published_at": published_at,
        "source": "Doctor of Credit", "type": "card_offer",
        "trusted": trusted, "require_offer_keywords": True,
    }


def test_negative_keyword_drops_the_item(rules):
    assert score_item(make_item("Sweepstakes: win a $500 bonus"), rules) is None


def test_news_without_offer_keywords_is_dropped(rules):
    assert score_item(make_item("Weekly news roundup from the bank world"), rules) is None


def test_points_value(rules):
    item = score_item(make_item("Chase Sapphire Preferred 100,000 Points Bonus"), rules)
    assert (item["value_number"], item["value_unit"]) == (100000, "points")


def test_dollar_value(rules):
    item = score_item(make_item("Chase $300 Checking Bonus"), rules)
    assert (item["value_text"], item["value_number"], item["value_unit"]) == ("$300", 300, "usd")


def test_points_win_over_the_spend_requirement(rules):
    item = score_item(make_item("Amex 75,000 points bonus after $4,000 spend in 6 months"), rules)
    assert (item["value_number"], item["value_unit"]) == (75000, "points")
    assert "spend" in item["requirements_text"]


def test_small_point_numbers_are_not_a_value(rules):
    item = score_item(make_item("Earn 5 points per dollar on dining, a bonus category"), rules)
    assert item["value_number"] is None and item["value_unit"] is None


def test_stated_end_date_with_time_and_zone(rules):
    item = score_item(make_item("[Ends 12/26 at 11:59pm PT] Chase $150 checking bonus"), rules)
    assert item["expires_at"] == "2026-12-27T07:59:00Z"  # 11:59pm Pacific = 07:59 UTC next day


def test_end_date_without_year_rolls_into_next_year(rules):
    item = score_item(make_item("Citi $200 bonus, expires 1/5", "2026-12-20T00:00:00Z"), rules)
    assert item["expires_at"] == "2027-01-06T07:59:00Z"  # Jan 5 11:59pm Pacific (default zone)


def test_no_end_date_stays_null(rules):
    assert score_item(make_item("Chase $300 Checking Bonus"), rules)["expires_at"] is None


def test_urgency_adds_bonuses_and_is_capped_at_10(rules):
    title = "[Ends 12/31] Highest ever 150,000 points bonus, ends today"
    assert score_item(make_item(title), rules)["urgency_score"] == 10


def test_urgency_minimum_is_base_plus_trusted(rules):
    item = score_item(make_item("Chase $300 Checking Bonus"), rules)
    assert item["urgency_score"] == 2  # base 1 + trusted 1


def test_sub_tags(rules):
    item = score_item(make_item("Hilton Honors credit card 100,000 points bonus"), rules)
    assert set(item["sub_tags"]) == {"travel", "card"}
