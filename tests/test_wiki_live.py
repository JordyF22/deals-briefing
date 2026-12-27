"""Tests for Wikipedia event matching (wiki.py) and the 60-day freshness rule (live.py).
Everything here uses small made-up events, so no network is needed."""

from datetime import date

import live
import wiki
from health import Health

FINANCE = ["stock market", "Dow Jones", "stock exchange", "bankruptcy", "currency"]
SUPPORTING = ["crash", "bank", "market", "panic"]


def event(year, text, page_title="Some page"):
    return {
        "year": year,
        "text": text,
        "pages": [{
            "titles": {"normalized": page_title},
            "extract": "Summary of " + page_title,
            "content_urls": {"desktop": {"page": "https://en.wikipedia.org/wiki/X"}},
        }],
    }


# --- Matching -----------------------------------------------------------------

def test_supporting_words_alone_dont_qualify():
    # "crash" and "bank" alone are usually not about finance.
    events = [event(2013, "A train crash near a river bank kills 79."),
              event(1811, "A theater fire kills the president of the First Bank.")]
    assert wiki.finance_events(events, FINANCE, "10-19", SUPPORTING) == []


def test_finance_event_beats_newer_supporting_only_event():
    events = [event(2013, "A train crash kills 79."),
              event(1987, "Black Monday: the Dow Jones falls 22% in a stock market crash.")]
    matches = wiki.finance_events(events, FINANCE, "10-19", SUPPORTING)
    assert [m["year"] for m in matches] == [1987]
    # 2 finance keywords x 2 + 2 supporting words ("market" is inside "stock market",
    # "crash") = 6
    assert matches[0]["hits"] == 6


def test_higher_score_first_then_newer_year():
    events = [event(1900, "A new currency is issued."),                      # 2
              event(1929, "Panic on the stock exchange as the stock market crashes."),  # 2x2 + panic + market
              event(2008, "Lehman Brothers files for bankruptcy.")]          # 2
    years = [m["year"] for m in wiki.finance_events(events, FINANCE, "10-24", SUPPORTING)]
    assert years == [1929, 2008, 1900]


def test_match_fields_and_stable_id():
    match = wiki.finance_events([event(1792, "The New York Stock Exchange is formed.", "NYSE")],
                                FINANCE, "05-17", SUPPORTING)[0]
    assert match["id"].startswith("wiki-otd-05-17-1792-")
    assert match["id"] == wiki.finance_events(
        [event(1792, "The New York Stock Exchange is formed.", "NYSE")], FINANCE, "05-17")[0]["id"]
    assert match["url"] == "https://en.wikipedia.org/wiki/X"
    assert match["page_title"] == "NYSE"
    assert match["source"] == "Wikipedia"


def test_market_history_card_never_guesses():
    match = wiki.finance_events([event(1987, "Dow Jones falls 22%.")], FINANCE, "10-19")[0]
    card = wiki.as_market_history(match)
    assert card["why_it_mattered"] is None and card["lesson_for_today"] is None
    assert card["source"] == "Wikipedia" and card["url"]


def test_broken_events_are_skipped():
    events = [{}, {"text": None}, {"text": "Dow Jones record", "year": "not a year"}]
    matches = wiki.finance_events(events, FINANCE, "01-01", SUPPORTING)
    assert len(matches) == 1 and matches[0]["year"] is None


# --- 60-day rule --------------------------------------------------------------

TODAY = date(2026, 12, 26)


def test_recently_shown_window():
    history = {"a": "2026-12-25", "b": "2026-10-28", "c": "2026-10-27", "d": "2026-12-26"}
    assert live.recently_shown("a", history, TODAY, 60)          # yesterday
    assert live.recently_shown("b", history, TODAY, 60)          # 59 days ago
    assert not live.recently_shown("c", history, TODAY, 60)      # 60 days ago: allowed again
    assert not live.recently_shown("d", history, TODAY, 60)      # today is fine (same card all day)
    assert not live.recently_shown("new", history, TODAY, 60)


def test_remember_and_forget_old():
    history = {"old": "2026-01-01", "bad": "not a date", "keep": "2026-12-01"}
    live.remember("x", history, TODAY, 60)
    live.remember("keep", history, TODAY, 60)   # shown recently: keep the first date
    live.forget_old(history, TODAY, 60)
    assert history == {"x": "2026-12-26", "keep": "2026-12-01"}


def config():
    return {"settings": {}, "sec": {},
            "wikipedia": {"repeat_after_days": 60, "more_from_this_day": 3}}


def cached_matches():
    events = [event(1929 - i, "Stock market event number {}".format(i)) for i in range(5)]
    return wiki.finance_events(events, FINANCE, "12-26", SUPPORTING)


def test_add_live_content_uses_wikipedia_when_library_has_no_exact_day():
    matches = cached_matches()
    briefing = {"market_history": {"label": "This week in market history", "source": "Library"}}
    current = {"date": "2026-12-26", "live": {
        "on_this_day": matches,
        "featured": {"id": "wiki-tfa-Thing", "title": "Thing", "summary": "s",
                     "url": "https://en.wikipedia.org/wiki/Thing", "source": "Wikipedia"},
        "sec": {}}}
    past = {}
    health = Health()
    changed = live.add_live_content(briefing, [], current, past, config(), health)
    assert changed
    assert briefing["market_history"]["id"] == matches[0]["id"]
    assert [m["id"] for m in briefing["more_from_this_day"]] == [m["id"] for m in matches[1:4]]
    assert briefing["interesting_read"]["title"] == "Thing"
    # Everything shown is remembered for the 60-day rule.
    assert set(past["live_history"]) == {m["id"] for m in matches[:4]} | {"wiki-tfa-Thing"}
    # Cached sources still count as working in the health section.
    sources = health.to_json(None, "2026-12-26T12:00:00Z")["sources"]
    assert sources[live.WIKI_OTD]["ok"] and sources[live.WIKI_FEATURED]["ok"]


def test_library_exact_day_entry_is_kept():
    matches = cached_matches()
    library = {"label": "This day in market history", "source": "Library", "id": "lib-1"}
    briefing = {"market_history": dict(library)}
    current = {"date": "2026-12-26", "live": {"on_this_day": matches, "featured": None, "sec": {}}}
    live.add_live_content(briefing, [], current, {}, config(), Health())
    assert briefing["market_history"]["id"] == "lib-1"
    assert len(briefing["more_from_this_day"]) == 3
    assert briefing["interesting_read"] is None


def test_recently_shown_events_are_dropped_when_downloading(monkeypatch):
    matches = cached_matches()
    monkeypatch.setattr(wiki, "fetch_on_this_day", lambda *args: (matches, None))
    history = {matches[0]["id"]: "2026-12-01"}   # shown 25 days ago
    cache = {}
    live.update_on_this_day(cache, TODAY, history, {}, config()["wikipedia"], Health())
    assert matches[0]["id"] not in [m["id"] for m in cache["on_this_day"]]
    assert len(cache["on_this_day"]) == 4   # 1 for the card + 3 more


def test_a_failing_source_doesnt_stop_the_others(monkeypatch):
    def broken(*args):
        raise RuntimeError("boom")
    monkeypatch.setattr(wiki, "fetch_on_this_day", broken)
    monkeypatch.setattr(wiki, "fetch_featured", lambda *args: (None, "HTTP 503"))
    briefing = {"market_history": None}
    current = {"date": "2026-12-26"}
    health = Health()
    live.add_live_content(briefing, [], current, {}, config(), health)
    sources = health.to_json(None, "2026-12-26T12:00:00Z")["sources"]
    assert not sources[live.WIKI_OTD]["ok"] and "boom" in sources[live.WIKI_OTD]["error"]
    assert not sources[live.WIKI_FEATURED]["ok"]
    assert briefing["more_from_this_day"] == [] and briefing["interesting_read"] is None
