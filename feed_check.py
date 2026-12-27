"""
feed_check.py: decides whether a new feed.json is safe to publish.

main.py calls problems_with(feed). If it returns any problems, the new feed is
NOT written and yesterday's docs/feed.json stays online. The rules live in
feed.schema.json (the "schema": what fields exist and what type each one is).
"""

import json
from pathlib import Path

from jsonschema import Draft202012Validator  # checks JSON against a schema

ROOT = Path(__file__).resolve().parent
SCHEMA_PATH = ROOT / "feed.schema.json"

_validator = None


def validator():
    """Load feed.schema.json once and reuse it."""
    global _validator
    if _validator is None:
        with open(SCHEMA_PATH, encoding="utf-8") as f:
            schema = json.load(f)
        Draft202012Validator.check_schema(schema)  # catches mistakes in the schema itself
        _validator = Draft202012Validator(schema)
    return _validator


def is_empty(feed):
    """A feed with no offers, no briefing lessons and no companies is useless,
    so we never publish one (it usually means everything failed at once)."""
    briefing = feed.get("daily_briefing") or {}
    has_lessons = any(briefing.get(key) for key in ("finance_alpha", "investing_concept", "fun_fact"))
    return not feed.get("items") and not has_lessons and not feed.get("company_of_the_day")


def problems_with(feed):
    """Return a list of readable problems; an empty list means the feed is OK."""
    problems = []
    for error in sorted(validator().iter_errors(feed), key=lambda e: list(e.path)):
        # e.path is where the problem is, e.g. items -> 3 -> url
        where = " -> ".join(str(part) for part in error.path) or "(top level)"
        problems.append("{}: {}".format(where, error.message))
    if not problems and is_empty(feed):
        problems.append("the feed is empty (no offers, no lessons, no companies)")
    return problems
