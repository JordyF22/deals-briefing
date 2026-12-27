"""Tests for cleaning offer titles, the offer-type filter and home_state (scorer.py)."""

import yaml

from scorer import build_rules, offer_allowed, split_title_tags, tidy_offer

CONFIG = yaml.safe_load(open("config.yaml"))


def rules(home_state=""):
    return build_rules(dict(CONFIG, home_state=home_state))


def test_state_tag_becomes_chip_and_states():
    title, tags, states = split_title_tags(
        "[GA, Select Counties] Robins Financial Credit Union $400 Checking Bonus", rules())
    assert title == "Robins Financial Credit Union $400 Checking Bonus"
    assert tags == ["GA only"] and states == ["GA"]


def test_update_and_targeted_prefixes():
    assert split_title_tags("(Update) Rakuten Adds Bank Of America Cards To Portal", rules()) == \
        ("Rakuten Adds Bank Of America Cards To Portal", ["Update"], [])
    assert split_title_tags("[Targeted] PayPal: 20% Back On Rideshare", rules()) == \
        ("PayPal: 20% Back On Rideshare", ["Targeted"], [])


def test_end_date_tag_is_removed_without_a_chip():
    title, tags, _ = split_title_tags("[Ends 12/26 at 11:59pm PT] Chase $300 Checking Bonus", rules())
    assert title == "Chase $300 Checking Bonus" and tags == []


def test_several_tags_and_state_names():
    title, tags, states = split_title_tags("[Update] [Texas & OK] Frost Bank $200 Bonus", rules())
    assert title == "Frost Bank $200 Bonus"
    assert states == ["TX", "OK"] and tags == ["TX, OK only", "Update"]


def test_plain_titles_and_lowercase_words_are_untouched():
    assert split_title_tags("Apple Card $300 Signup Bonus", rules()) == ("Apple Card $300 Signup Bonus", [], [])
    # "in" and "or" are not states; unknown tags become chips as written.
    assert split_title_tags("[in branch or online] Chase $300", rules()) == ("Chase $300", ["in branch or online"], [])
    # A title that is only a tag is left alone.
    assert split_title_tags("[Update]", rules()) == ("[Update]", [], [])


def test_offer_types_keep_cards_banks_portals_and_chosen_extras():
    r = rules()
    kept = [
        "Apple Card $300 Signup Bonus",
        "Robins Financial Credit Union $400 Checking Bonus",
        "Rakuten Adds Bank Of America Cards To Portal, up to $325",
        "Amazon: Get 50% Off When Using Membership Rewards Points",
        "Rove Miles: Up To 65% Transfer Bonus To Japan Airlines",
        "PayPal: 20% Back On Rideshare & Transit Purchases",
        "Samsung Wallet: Get $10 After Two Tap-To-Pay Purchases",
    ]
    dropped = [
        "Starlink: $150 Cash Signup Bonus ($75 Cost) & Starlink Mini for $24 Deal",
        "7-Eleven 7NOW App Promo Codes: $10 off $20+, MERRY",
        "Chase Freedom promo code bonus",     # blocked words win
    ]
    assert [t for t in kept if offer_allowed(t, r)] == kept
    assert [t for t in dropped if offer_allowed(t, r)] == []


def test_home_state_hides_other_states_only():
    item = {"id": "x", "title": "[GA] Robins FCU $400 Checking Bonus"}
    nationwide = {"id": "y", "title": "Apple Card $300 Signup Bonus"}
    assert tidy_offer(item, rules("MA")) is None
    assert tidy_offer(item, rules("GA"))["states"] == ["GA"]
    assert tidy_offer(item, rules(""))["tags"] == ["GA only"]       # empty = show all
    assert tidy_offer(nationwide, rules("MA"))["title"] == "Apple Card $300 Signup Bonus"


def test_tidy_is_safe_to_run_twice():
    once = tidy_offer({"id": "x", "title": "(Update) Chase Sapphire 100k Points"}, rules())
    twice = tidy_offer(once, rules())
    assert once == twice
    assert twice["title"] == "Chase Sapphire 100k Points" and twice["tags"] == ["Update"]
    assert twice["original_title"] == "(Update) Chase Sapphire 100k Points"


def test_chip_is_not_repeated_as_a_requirement():
    item = {"id": "p", "title": "[Targeted] PayPal: 20% Back On Rideshare",
            "requirements_text": "targeted; after 2 purchases"}
    assert tidy_offer(item, rules())["requirements_text"] == "after 2 purchases"
    item["requirements_text"] = "Targeted"
    assert tidy_offer(item, rules())["requirements_text"] is None
