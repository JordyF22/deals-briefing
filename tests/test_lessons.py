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


def test_library_runway_and_warnings():
    from briefing import library_runway, runway_warnings
    libraries = {"finance_alpha": [{"id": "a"}, {"id": "b"}, {"id": "c"}], "investing_concept": [],
                 "fun_fact": [{"id": "x"}], "companies": [{"id": "co"}]}
    history = {"finance_alpha": [{"id": "a", "date": "2026-12-26"}],
               "fun_fact": [{"id": "x", "date": "2026-12-26"}]}
    runway = library_runway(libraries, history, per_day=1)
    assert runway["finance_alpha"] == {"total": 3, "unused": 2, "days_left": 2}
    assert runway["fun_fact"]["days_left"] == 0
    assert runway["companies"] == {"total": 1, "unused": 1, "days_left": 1}
    warnings = runway_warnings(runway, warn_days=2)
    assert any(w.startswith("fun_fact: repeats start tomorrow") for w in warnings)
    assert not any(w.startswith("finance_alpha") for w in warnings)   # 2 days is enough


def test_lesson_library_has_every_lesson():
    from briefing import lesson_library
    libraries = {"finance_alpha": [{"id": "a"}, {"id": "b"}], "investing_concept": [],
                 "fun_fact": [{"id": "x"}], "market_history": [{"id": "mh", "month_day": "10-19"}],
                 "companies": [{"id": "co-1"}]}
    library = lesson_library(libraries)
    assert [e["id"] for e in library["finance_alpha"]] == ["a", "b"]
    assert library["market_history"][0]["source"] == "Library"
    assert [e["id"] for e in library["companies"]] == ["co-1"]


def test_check_question_and_answer_go_together(tmp_path, monkeypatch):
    import json
    import validate_lessons
    lesson = {"id": "ic-9", "title": "T", "category_tag": "c", "plain_english_summary": "s",
              "real_world_example": "e", "key_takeaway": "k"}
    (tmp_path / "investing_concept.json").write_text(json.dumps([
        dict(lesson, id="ok-1", check_question="Q?", check_answer="A."),
        dict(lesson, id="ok-2"),                                  # no check: still fine
        dict(lesson, id="bad-1", check_question="Q?"),            # question without answer
        dict(lesson, id="bad-2", check_question="", check_answer="A."),
    ]))
    monkeypatch.setattr(validate_lessons, "LESSONS_DIR", tmp_path)
    valid, problems = validate_lessons.check_file("investing_concept")
    assert [e["id"] for e in valid] == ["ok-1", "ok-2"]
    assert len(problems) == 2


def test_related_and_go_deeper_are_checked(tmp_path, monkeypatch):
    import json
    import validate_lessons
    lesson = {"id": "ic-9", "title": "T", "category_tag": "c", "plain_english_summary": "s",
              "real_world_example": "e", "key_takeaway": "k"}
    good_link = {"title": "Rule of 72", "url": "https://en.wikipedia.org/wiki/Rule_of_72"}
    (tmp_path / "investing_concept.json").write_text(json.dumps([
        dict(lesson, id="ok-1", related=["ok-2"], go_deeper=[good_link]),
        dict(lesson, id="ok-2"),                                              # neither: fine
        dict(lesson, id="bad-link", go_deeper=[{"title": "x", "url": "http://insecure"}]),
        dict(lesson, id="bad-shape", go_deeper=["https://just-a-string"]),
        dict(lesson, id="bad-ref", related=["nope-1"]),
        dict(lesson, id="self-ref", related=["self-ref"]),
    ]))
    monkeypatch.setattr(validate_lessons, "LESSONS_DIR", tmp_path)
    valid, problems = validate_lessons.check_file("investing_concept")
    ids = [entry["id"] for entry in valid]
    assert ids == ["ok-1", "ok-2", "bad-ref", "self-ref"]    # bad links fail per file
    cross = validate_lessons.related_problems({"investing_concept": valid})
    assert len(cross) == 2
    assert any("nope-1" in p for p in cross) and any("lists itself" in p for p in cross)


def test_track_order_finishes_a_track_first():
    from briefing import pick_rotating, track_order
    entries = [{"id": "a", "track": "X"}, {"id": "b"}, {"id": "c", "track": "Y"},
               {"id": "d", "track": "X"}, {"id": "e", "track": "Y"}, {"id": "f"}]
    ordered = track_order(entries)
    assert [e["id"] for e in ordered] == ["a", "d", "b", "c", "e", "f"]
    # No tracks at all: nothing moves.
    plain = [{"id": "1"}, {"id": "2"}]
    assert track_order(plain) == plain
    # Day 2 of the rotation (a was used yesterday) picks d, finishing track X.
    picks, _ = pick_rotating("finance_alpha", ordered, [{"id": "a", "date": "2026-12-26"}], 1)
    assert picks[0]["id"] == "d"


def test_difficulty_must_be_a_known_level(tmp_path, monkeypatch):
    import json
    import validate_lessons
    lesson = {"id": "ic-9", "title": "T", "category_tag": "c", "plain_english_summary": "s",
              "real_world_example": "e", "key_takeaway": "k"}
    (tmp_path / "investing_concept.json").write_text(json.dumps([
        dict(lesson, id="ok", difficulty="advanced", track="Index funds"),
        dict(lesson, id="bad", difficulty="expert"),
        dict(lesson, id="bad-track", track=""),
    ]))
    monkeypatch.setattr(validate_lessons, "LESSONS_DIR", tmp_path)
    valid, problems = validate_lessons.check_file("investing_concept")
    assert [e["id"] for e in valid] == ["ok"]
    assert len(problems) == 2
