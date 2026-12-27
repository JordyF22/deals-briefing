"""Tests for lesson picking (briefing.pick_rotating), rotation when everything
has been used, the old one-id format, and the real lesson files."""

from briefing import build_output, pick_rotating
from validate_lessons import check_file

LIBRARY = [{"id": "x-{}".format(n)} for n in range(1, 6)]   # x-1 ... x-5


def ids(entries):
    return [e["id"] for e in entries]


def test_first_day_takes_the_first_three_in_file_order():
    chosen, warning = pick_rotating("fake", LIBRARY, [], 3)
    assert ids(chosen) == ["x-1", "x-2", "x-3"] and warning is None


def test_unused_lessons_come_before_used_ones():
    history = [{"id": "x-1", "date": "d1"}, {"id": "x-2", "date": "d1"}, {"id": "x-3", "date": "d1"}]
    chosen, _warning = pick_rotating("fake", LIBRARY, history, 3)
    assert ids(chosen)[:2] == ["x-4", "x-5"]


def test_when_everything_is_used_the_oldest_repeat_with_a_warning():
    history = [{"id": i, "date": "d"} for i in ["x-1", "x-2", "x-3", "x-4", "x-5"]]
    chosen, warning = pick_rotating("fake", LIBRARY, history, 3)
    assert ids(chosen) == ["x-1", "x-2", "x-3"]   # used longest ago
    assert "repeating the oldest" in warning


def test_never_the_same_lesson_twice_in_one_day():
    chosen, _warning = pick_rotating("fake", LIBRARY[:2], [], 3)
    assert ids(chosen) == ["x-1", "x-2"]


def test_small_library_gives_a_warning():
    _chosen, warning = pick_rotating("fake", LIBRARY[:2], [], 3)
    assert "only 2 lesson(s)" in warning


def test_empty_library():
    chosen, warning = pick_rotating("fake", [], [], 3)
    assert chosen == [] and "no valid lessons" in warning


def test_old_one_id_picks_still_load():
    libraries = {lib: [] for lib in ["finance_alpha", "investing_concept", "fun_fact", "market_history"]}
    libraries["companies"] = [{"id": "co-001", "name": "Costco"}]
    current = {"date": "2026-12-26", "picks": {"companies": "co-001"}}
    _briefing, companies = build_output(current, libraries, [])
    assert ids(companies) == ["co-001"]


def test_real_lesson_files_are_valid():
    for library in ["finance_alpha", "investing_concept", "fun_fact", "market_history", "companies"]:
        _valid, problems = check_file(library)
        assert problems == [], problems


def test_build_output_trims_to_per_day():
    # Picks saved while per_day was 3 show only per_day after it's lowered.
    libraries = {
        "finance_alpha": [{"id": "fa-1"}, {"id": "fa-2"}], "investing_concept": [],
        "fun_fact": [], "market_history": [], "companies": [{"id": "co-1"}, {"id": "co-2"}],
    }
    current = {"date": "2026-12-27", "picks": {"finance_alpha": ["fa-1", "fa-2"],
                                               "companies": ["co-1", "co-2"]}}
    briefing, companies = build_output(current, libraries, [], per_day=1)
    assert [e["id"] for e in briefing["finance_alpha"]] == ["fa-1"]
    assert [c["id"] for c in companies] == ["co-1"]
