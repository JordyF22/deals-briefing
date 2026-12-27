"""
validate_lessons.py: checks every lesson file in lessons/ before you push.

    python validate_lessons.py

It prints every problem it finds and exits with an error code if there are
any. briefing.py uses the same checks, so a broken lesson is skipped (with a
warning in the feed) instead of crashing the pipeline.

Each lesson file is a JSON list of objects: [ {...}, {...} ]
"""

import json
import re
import sys
from datetime import date
from pathlib import Path

LESSONS_DIR = Path(__file__).resolve().parent / "lessons"

# Field kinds:
#   "text"         -> a non-empty string
#   "text_or_null" -> a non-empty string, or null (None in Python)
#   "list"         -> a non-empty list of non-empty strings
#   "year"         -> a whole number like 1987
SCHEMAS = {
    "finance_alpha": {
        "id": "text",
        "title": "text",
        "hook": "text",
        "how_it_works": "text",
        "real_numbers_example": "list",
        "action_steps": "list",
        "risks_and_catches": "list",
    },
    "investing_concept": {
        "id": "text",
        "title": "text",
        "category_tag": "text",
        "plain_english_summary": "text",
        "real_world_example": "text",
        "key_takeaway": "text",
    },
    "fun_fact": {
        "id": "text",
        "headline": "text",
        "the_fact": "text",
        "why_its_interesting": "text",
        "category": "text",
    },
    "market_history": {
        "id": "text",
        "month_day": "text",
        "year": "year",
        "headline": "text",
        "story": "text",
        "why_it_mattered": "text",
        "lesson_for_today": "text",
        "category": "text",
    },
    "companies": {
        "id": "text",
        "name": "text",
        "ticker": "text_or_null",
        "industry": "text",
        "what_it_does": "text",
        "how_it_makes_money": "text",
        "biggest_costs": "text",
        "debt_and_capital_structure": "text",
        "interesting_fact": "text",
        "numbers_as_of": "text",
        "annual_report_url": "text",
    },
}

# Optional fields any lesson (or company) may have. Lessons without them still work.
#   check_question / check_answer: a self-check for review cards (both or neither)
#   related:   ids of other lessons to read next, e.g. ["ic-002"] (any lesson file)
#   go_deeper: links for more reading, e.g. [{"title": "Rule of 72", "url": "https://..."}]
#   difficulty: beginner, intermediate or advanced (a label in the app)
#   track:     a series name, e.g. "Credit cards 101". The daily pick finishes a
#              track's lessons (in file order) before moving on.
OPTIONAL_FIELDS = {
    "check_question": "text",
    "check_answer": "text",
    "related": "list",
    "go_deeper": "links",
    "difficulty": "difficulty",
    "track": "text",
}

DIFFICULTIES = ["beginner", "intermediate", "advanced"]

MARKET_HISTORY_CATEGORIES = {"crash", "deal", "bankruptcy", "bubble", "regulation", "other"}


def is_text(value):
    return isinstance(value, str) and value.strip() != ""


def check_field(name, kind, value):
    """Return a problem message for one field, or None if it's fine."""
    if kind == "text" and not is_text(value):
        return "'{}' must be non-empty text".format(name)
    if kind == "text_or_null" and value is not None and not is_text(value):
        return "'{}' must be non-empty text or null".format(name)
    if kind == "list":
        if not isinstance(value, list) or not value:
            return "'{}' must be a non-empty list".format(name)
        if not all(is_text(item) for item in value):
            return "'{}' must contain only non-empty text".format(name)
    if kind == "difficulty" and value not in DIFFICULTIES:
        return "'{}' must be one of: {}".format(name, ", ".join(DIFFICULTIES))
    if kind == "links":
        # A list of {"title": ..., "url": "https://..."} objects, nothing else in them.
        if not isinstance(value, list) or not value:
            return "'{}' must be a non-empty list of {{\"title\", \"url\"}} links".format(name)
        for link in value:
            if not isinstance(link, dict) or set(link) != {"title", "url"}:
                return "each '{}' link needs exactly a 'title' and a 'url'".format(name)
            if not is_text(link["title"]):
                return "each '{}' link needs a non-empty 'title'".format(name)
            if not is_text(link["url"]) or not link["url"].startswith("https://"):
                return "each '{}' url must start with https://".format(name)
    if kind == "year":
        # bool is a kind of int in Python, so rule it out explicitly
        if not isinstance(value, int) or isinstance(value, bool) or not 1600 <= value <= date.today().year:
            return "'{}' must be a whole-number year like 1987".format(name)
    return None


def extra_checks(library, entry):
    """Rules that only apply to one library. Returns a list of problems."""
    problems = []
    if library == "market_history":
        month_day = entry.get("month_day")
        if is_text(month_day):
            if not re.fullmatch(r"\d{2}-\d{2}", month_day):
                problems.append("'month_day' must look like MM-DD, e.g. 10-19")
            else:
                try:
                    # 2000 was a leap year, so 02-29 counts as a real date
                    date(2000, int(month_day[:2]), int(month_day[3:]))
                except ValueError:
                    problems.append("'month_day' {} is not a real date".format(month_day))
        category = entry.get("category")
        if is_text(category) and category not in MARKET_HISTORY_CATEGORIES:
            problems.append("'category' must be one of: {}".format(", ".join(sorted(MARKET_HISTORY_CATEGORIES))))
    if library == "companies":
        url = entry.get("annual_report_url")
        if is_text(url) and not url.startswith("https://"):
            problems.append("'annual_report_url' must start with https://")
    return problems


def check_file(library):
    """Check lessons/<library>.json.

    Returns (valid_entries, problems): the entries that passed every check,
    and a list of readable problem messages."""
    path = LESSONS_DIR / (library + ".json")
    schema = SCHEMAS[library]
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return [], ["{}: file is missing".format(path.name)]
    except json.JSONDecodeError as error:
        return [], ["{}: not valid JSON ({})".format(path.name, error)]
    if not isinstance(data, list):
        return [], ["{}: must be a list of lessons: [ {{...}}, {{...}} ]".format(path.name)]

    valid, problems, seen_ids = [], [], set()
    for position, entry in enumerate(data, start=1):
        label = "{} #{}".format(path.name, position)
        if not isinstance(entry, dict):
            problems.append("{}: must be an object {{ ... }}".format(label))
            continue
        if is_text(entry.get("id")):
            label += " ({})".format(entry["id"])

        entry_problems = []
        for field, kind in schema.items():
            if field not in entry:
                entry_problems.append("missing '{}'".format(field))
            else:
                problem = check_field(field, kind, entry[field])
                if problem:
                    entry_problems.append(problem)
        for field, kind in OPTIONAL_FIELDS.items():
            if field in entry:
                problem = check_field(field, kind, entry[field])
                if problem:
                    entry_problems.append(problem)
        if ("check_question" in entry) != ("check_answer" in entry):
            entry_problems.append("'check_question' and 'check_answer' go together: add both or neither")
        entry_problems += extra_checks(library, entry)

        unknown = sorted(set(entry) - set(schema) - set(OPTIONAL_FIELDS))
        if unknown:
            entry_problems.append("unknown field(s): {} (typo?)".format(", ".join(unknown)))
        if entry.get("id") in seen_ids:
            entry_problems.append("duplicate id")
        seen_ids.add(entry.get("id"))

        if entry_problems:
            problems += ["{}: {}".format(label, p) for p in entry_problems]
        else:
            valid.append(entry)
    return valid, problems


def related_problems(valid_by_library):
    """'related' ids can point into any lesson file, so they're checked once
    every file is loaded. A lesson can't list itself."""
    all_ids = {entry["id"] for entries in valid_by_library.values() for entry in entries}
    problems = []
    for library, entries in valid_by_library.items():
        for entry in entries:
            for other in entry.get("related", []):
                if other == entry["id"]:
                    problems.append("{}.json ({}): 'related' lists itself".format(library, entry["id"]))
                elif other not in all_ids:
                    problems.append("{}.json ({}): 'related' id '{}' doesn't exist".format(library, entry["id"], other))
    return problems


def main():
    total_problems = 0
    valid_by_library = {}
    for library in SCHEMAS:
        valid, problems = check_file(library)
        valid_by_library[library] = valid
        status = "OK" if not problems else "{} problem(s)".format(len(problems))
        print("{:<24} {} valid lesson(s)  {}".format(library + ".json", len(valid), status))
        for problem in problems:
            print("    - " + problem)
        total_problems += len(problems)

    cross = related_problems(valid_by_library)
    if cross:
        print("\nRelated lessons:")
        for problem in cross:
            print("    - " + problem)
        total_problems += len(cross)

    print_runway()

    if total_problems:
        print("\nFix the problems above before pushing.")
        sys.exit(1)
    print("\nAll lessons look good.")


def print_runway():
    """How many days of never-used lessons each file has left, using the
    picks saved in past_topics.json (run `git pull` first for the latest)."""
    # Imported here so validate_lessons.py has no dependency loop with briefing.py.
    import warnings
    warnings.filterwarnings("ignore", message="urllib3 v2 only supports OpenSSL")  # harmless on macOS's Python
    import yaml
    from briefing import ROTATING, library_runway, load_past_topics

    with open(Path(__file__).resolve().parent / "config.yaml") as f:
        per_day = max(1, int((yaml.safe_load(f).get("briefing") or {}).get("per_day", 1)))
    libraries = {library: check_file(library)[0] for library in ROTATING}
    runway = library_runway(libraries, load_past_topics()["history"], per_day)
    print("\nRunway (days of new lessons left at {} a day):".format(per_day))
    for library, info in runway.items():
        flag = "  <- add more" if info["days_left"] < 7 else ""
        print("  {:<22} {:>3} day(s)  ({} unused of {}){}".format(
            library, info["days_left"], info["unused"], info["total"], flag))


if __name__ == "__main__":
    main()
