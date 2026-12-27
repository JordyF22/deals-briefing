"""
scorer.py: rule-based filtering, tagging, value extraction and urgency scoring
for card and bank offers.

No AI anywhere: every decision comes from keyword lists and regular
expressions in config.yaml. If a rule doesn't match, we leave the field
empty (null) rather than guess.
"""

import re
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo  # built into Python 3.9+; handles daylight saving

from collector import format_time, parse_time

# A number as it appears in titles: "1,500", "75000", "1.5" (commas optional).
# The comma version comes first so "1,500" is read whole, not as "1".
NUMBER = r"\d{1,3}(?:,\d{3})+|\d+(?:\.\d+)?"

# "$200", "$1,500", "$ 50", "$2k"
DOLLAR_RE = re.compile(r"\$\s?(" + NUMBER + r")(?:\s?(k)\b)?", re.IGNORECASE)

# "100,000 points", "75K Miles", "60,000-point", "50k Avios", "10000 pts"
POINTS_RE = re.compile(
    r"(" + NUMBER + r")\s?(k)?[\s-]?(points?|pts|miles?|avios)\b",
    re.IGNORECASE,
)


# US time zone abbreviations that appear in titles like "11:59pm PT".
TIMEZONES = {
    "PT": "America/Los_Angeles", "PST": "America/Los_Angeles", "PDT": "America/Los_Angeles",
    "MT": "America/Denver", "MST": "America/Denver", "MDT": "America/Denver",
    "CT": "America/Chicago", "CST": "America/Chicago", "CDT": "America/Chicago",
    "ET": "America/New_York", "EST": "America/New_York", "EDT": "America/New_York",
}


# ---------------------------------------------------------------------------
# Building the rules from config.yaml (done once per run)
# ---------------------------------------------------------------------------

def keyword_pattern(keywords):
    """Turn ["bonus", "cash back", "$"] into one case-insensitive regex.

    Boundaries make matches whole-word: "card" won't match inside "cardinal",
    and "$5" won't match inside "$5.99". Returns None for an empty list."""
    parts = []
    for keyword in keywords or []:
        keyword = str(keyword).strip()
        if not keyword:
            continue
        part = re.escape(keyword)
        # Only add a boundary on a side that ends in a letter/digit, so a
        # keyword like "$" can still match the "$" in "$200".
        if keyword[0].isalnum():
            part = r"(?<!\w)" + part  # not preceded by a letter/digit
        if keyword[-1].isalnum():
            part = part + r"(?!\w|[.,]\d)"  # not followed by a letter/digit, ".99" or ",000"
        parts.append(part)
    if not parts:
        return None
    return re.compile("|".join(parts), re.IGNORECASE)


def expiry_pattern(words):
    """Build the regex that finds dates like "Ends 12/26 at 11:59pm PT".

    Groups: 1=month 2=day 3=year (optional) 4=hour 5=minute 6=a/p 7=time zone"""
    if not words:
        return None
    # Longest words first so "valid through" wins over "through".
    alternatives = "|".join(re.escape(w) for w in sorted(words, key=len, reverse=True))
    return re.compile(
        r"\b(?:" + alternatives + r")\b\.?:?\s*"                     # "Ends", "Exp.", "Expires:"
        r"(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?(?!\d)"              # "12/26", "12/26/26", "12/26/2026"
        r"(?:\s*(?:at|@)?\s*(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\b\.?)?"  # optional " at 11:59pm"
        r"(?:\s*\b([PMCE][SD]?T)\b)?",                                 # optional " PT" / " EST"
        re.IGNORECASE,
    )


def matches(pattern, text):
    """True if the compiled pattern is found in text (None pattern = no match)."""
    return bool(pattern and pattern.search(text))


def build_rules(config):
    """Compile everything in config.yaml into regexes we can reuse for every item."""
    urgency = config.get("urgency", {})
    return {
        "negative": keyword_pattern(config.get("negative_keywords")),
        "card_offer": keyword_pattern(config.get("card_offer_keywords")),
        "sub_tags": {
            tag: keyword_pattern(words)
            for tag, words in (config.get("sub_tags") or {}).items()
        },
        "urgency_rules": [
            (rule.get("name", ""), int(rule.get("weight", 0)), keyword_pattern(rule.get("keywords")))
            for rule in urgency.get("rules", [])
        ],
        "base_score": int(urgency.get("base_score", 1)),
        "trusted_bonus": int(urgency.get("trusted_source_bonus", 1)),
        "end_date_bonus": int(urgency.get("has_end_date_bonus", 2)),
        "big_value_bonus": int(urgency.get("big_value_bonus", 2)),
        "big_value_usd": float(urgency.get("big_value_usd", 500)),
        "big_value_points": float(urgency.get("big_value_points", 100000)),
        "expiry": expiry_pattern(config.get("expiry_words")),
        "expiry_zone": ZoneInfo(config.get("expiry_default_timezone", "America/Los_Angeles")),
        "min_points": float(config.get("min_points", 500)),
        "requirements": [
            re.compile(p, re.IGNORECASE) for p in config.get("requirement_patterns", [])
        ],
        # Offer types (what belongs in Offers): one regex for all the groups together.
        "offer_types": keyword_pattern(
            [word for words in (config.get("offer_types") or {}).values() for word in words or []]
        ),
        "blocked_offers": keyword_pattern(config.get("blocked_offer_keywords")),
        "tag_rename": {str(k).lower(): str(v) for k, v in
                       ((config.get("title_tags") or {}).get("rename") or {}).items()},
        "tag_hide": [str(w).lower() for w in (config.get("title_tags") or {}).get("hide") or []],
        "home_state": str(config.get("home_state") or "").strip().upper() or None,
    }


# ---------------------------------------------------------------------------
# Individual rules
# ---------------------------------------------------------------------------

# US states (and DC), to spot state-limited offers like "[GA, Select Counties]".
US_STATES = {
    "AL": "Alabama", "AK": "Alaska", "AZ": "Arizona", "AR": "Arkansas", "CA": "California",
    "CO": "Colorado", "CT": "Connecticut", "DE": "Delaware", "DC": "District of Columbia",
    "FL": "Florida", "GA": "Georgia", "HI": "Hawaii", "ID": "Idaho", "IL": "Illinois",
    "IN": "Indiana", "IA": "Iowa", "KS": "Kansas", "KY": "Kentucky", "LA": "Louisiana",
    "ME": "Maine", "MD": "Maryland", "MA": "Massachusetts", "MI": "Michigan", "MN": "Minnesota",
    "MS": "Mississippi", "MO": "Missouri", "MT": "Montana", "NE": "Nebraska", "NV": "Nevada",
    "NH": "New Hampshire", "NJ": "New Jersey", "NM": "New Mexico", "NY": "New York",
    "NC": "North Carolina", "ND": "North Dakota", "OH": "Ohio", "OK": "Oklahoma", "OR": "Oregon",
    "PA": "Pennsylvania", "RI": "Rhode Island", "SC": "South Carolina", "SD": "South Dakota",
    "TN": "Tennessee", "TX": "Texas", "UT": "Utah", "VT": "Vermont", "VA": "Virginia",
    "WA": "Washington", "WV": "West Virginia", "WI": "Wisconsin", "WY": "Wyoming",
}
STATE_BY_NAME = {name.lower(): code for code, name in US_STATES.items()}

# One leading "[...]" or "(...)" group, e.g. "[GA, Select Counties] " or "(Update) ".
LEADING_TAG_RE = re.compile(r"^\s*[\[(]([^\[\]()]{1,60})[\])]\s*[:\-–]?\s*")


def state_code(word):
    """'GA' or 'Georgia' -> 'GA'; anything else -> None."""
    word = word.strip().rstrip(".")
    # Codes must be capitals, so ordinary words like "in", "or", "me" don't count.
    if word.isupper() and word in US_STATES:
        return word
    return STATE_BY_NAME.get(word.lower())


def split_title_tags(title, rules):
    """Move leading tags out of a title.

    "[GA, Select Counties] Robins Financial $400 Checking Bonus"
      -> ("Robins Financial $400 Checking Bonus", ["GA only"], ["GA"])
    "(Update) Rakuten Adds Bank Of America Cards" -> ("Rakuten Adds ...", ["Update"], [])
    Returns (clean_title, tags, states)."""
    clean, tags, states = title, [], []
    while True:
        match = LEADING_TAG_RE.match(clean)
        if not match:
            break
        rest = clean[match.end():]
        if not rest.strip():
            break                       # the whole title is a tag: leave it alone
        clean = rest
        group = match.group(1).strip().lower()
        if any(group == w or group.startswith(w + " ") for w in rules["tag_hide"]):
            continue                    # e.g. "[Ends 12/26 at 11:59pm PT]": no chip
        for part in re.split(r"\s*(?:,|/|&|\band\b)\s*", match.group(1)):
            part = part.strip()
            lower = part.lower()
            if not part:
                continue
            code = state_code(part)
            if code:
                if code not in states:
                    states.append(code)
            elif any(lower == w or lower.startswith(w + " ") for w in rules["tag_hide"]):
                continue
            else:
                chip = rules["tag_rename"].get(lower, part)
                if chip not in tags:
                    tags.append(chip)
    if states:
        tags.insert(0, "{} only".format(", ".join(states)))
    return clean.strip(), tags, states


def offer_allowed(title, rules):
    """True if the title is a credit card, bank account, portal (or another
    kept type) offer, per offer_types / blocked_offer_keywords in config.yaml.
    No offer_types in the config = everything is allowed."""
    if matches(rules["blocked_offers"], title):
        return False
    return rules["offer_types"] is None or matches(rules["offer_types"], title)


def tidy_offer(item, rules):
    """Clean the title into title + tags + states, and apply the offer-type and
    home-state rules. Works from original_title, so it's safe to run again on
    offers from earlier runs (a config change applies to them too).
    Returns the updated item, or None if it should be hidden."""
    original = item.get("original_title") or item["title"]
    if not offer_allowed(original, rules):
        return None
    clean, tags, states = split_title_tags(original, rules)
    home = rules.get("home_state")
    if home and states and home not in states:
        return None                     # limited to other states
    # Don't repeat a chip as a requirement ("Targeted" chip + "Targeted" requirement).
    requirements = item.get("requirements_text")
    if requirements:
        chips = {tag.lower() for tag in tags}
        kept = [part for part in requirements.split("; ") if part.lower() not in chips]
        requirements = "; ".join(kept) or None
    return dict(item, title=clean, original_title=original, tags=tags, states=states,
                requirements_text=requirements)

def to_number(digits, k_suffix):
    """'1,500' -> 1500, '1.5' + 'k' -> 1500, '9.99' -> 9.99"""
    value = float(digits.replace(",", ""))
    if k_suffix:
        value *= 1000
    return int(value) if value == int(value) else round(value, 2)


def find_dollars(title):
    """First dollar amount in the title, as (text, number) or None."""
    match = DOLLAR_RE.search(title)
    if not match:
        return None
    return match.group(0).strip(), to_number(match.group(1), match.group(2))


def find_points(title, min_points):
    """First point/mile total of at least min_points, as (text, number) or None."""
    for match in POINTS_RE.finditer(title):
        number = to_number(match.group(1), match.group(2))
        if number >= min_points:
            return match.group(0).strip(), number
    return None


def extract_value(title, min_points):
    """Returns (value_text, value_number, value_unit). All None if nothing found.

    When a title has both, points win: "75,000 points after $4,000 spend" is
    about the points; the $4,000 is the requirement.
    """
    points = find_points(title, min_points)
    if points:
        return points[0], points[1], "points"
    dollars = find_dollars(title)
    if dollars:
        return dollars[0], dollars[1], "usd"
    return None, None, None  # never guess


def extract_requirements(text, patterns, limit=3):
    """Collect requirement phrases ('after $4,000 spend', 'direct deposit').
    Returns them joined with '; ', or None if nothing matched."""
    found = []
    for pattern in patterns:
        for match in pattern.finditer(text):
            phrase = re.sub(r"\s+", " ", match.group(0)).strip()
            # skip duplicates, ignoring case
            if phrase and phrase.lower() not in [f.lower() for f in found]:
                found.append(phrase)
    return "; ".join(found[:limit]) if found else None


def extract_expiry(title, published_at, rules):
    """Find a stated end date in the title and return it as UTC text
    ('2026-12-27T07:59:00Z'), or None if the title doesn't state one."""
    match = rules["expiry"].search(title) if rules["expiry"] else None
    if not match:
        return None
    month, day, year_text, hour_text, minute_text, am_pm, zone_text = match.groups()

    # Time of day: as stated, or 11:59pm if the title only gives a date.
    hour, minute = 23, 59
    if hour_text:
        hour = int(hour_text) % 12  # "12am" -> 0, "12pm" -> 12 (after +12 below)
        if am_pm.lower() == "p":
            hour += 12
        minute = int(minute_text or 0)

    # Time zone: as stated ("PT"), or the default from config.yaml.
    zone = ZoneInfo(TIMEZONES[zone_text.upper()]) if zone_text else rules["expiry_zone"]
    published = parse_time(published_at).astimezone(zone)

    try:
        if year_text:
            year = int(year_text)
            if year < 100:
                year += 2000  # "26" -> 2026
            expires = datetime(year, int(month), int(day), hour, minute, tzinfo=zone)
        else:
            # No year: assume the year it was posted...
            expires = datetime(published.year, int(month), int(day), hour, minute, tzinfo=zone)
            # ...unless that's way before the post date ("ends 1/5" posted in December).
            if expires < published - timedelta(days=30):
                expires = expires.replace(year=published.year + 1)
    except ValueError:
        return None  # impossible date like 13/45: don't guess
    return format_time(expires)


def is_big_value(value_number, value_unit, rules):
    """True if the offer is worth at least big_value_usd dollars or
    big_value_points points (both set in config.yaml)."""
    if value_number is None:
        return False
    if value_unit == "usd":
        return value_number >= rules["big_value_usd"]
    if value_unit == "points":
        return value_number >= rules["big_value_points"]
    return False


def urgency_score(title, trusted, has_end_date, big_value, rules):
    """Start at base_score, add each matching rule's weight once, add the
    trusted / end-date / big-value bonuses, then clamp to 1..10."""
    score = rules["base_score"]
    for _name, weight, pattern in rules["urgency_rules"]:
        if matches(pattern, title):
            score += weight
    if trusted:
        score += rules["trusted_bonus"]
    if has_end_date:
        score += rules["end_date_bonus"]
    if big_value:
        score += rules["big_value_bonus"]
    return max(1, min(10, score))


# ---------------------------------------------------------------------------
# The main entry point: score one item
# ---------------------------------------------------------------------------

def score_item(item, rules):
    """Apply every rule to one collected item.

    Returns the finished feed item (a dict in the feed.json schema),
    or None if the item should be dropped."""
    title = item["title"]

    # 1. Drop anything with a negative keyword (sweepstakes, referral...).
    if matches(rules["negative"], title):
        return None

    # 2. For Doctor of Credit, keep only real offers (drops news posts).
    if item.get("require_offer_keywords") and not matches(rules["card_offer"], title):
        return None

    # 2b. Only credit card, bank account, portal (etc.) offers belong in Offers.
    if not offer_allowed(title, rules):
        return None

    # 3. Sub-tags: every tag whose keyword list matches the title.
    sub_tags = [tag for tag, pattern in rules["sub_tags"].items() if matches(pattern, title)]

    # 4. Value: dollars or points from the title only.
    value_text, value_number, value_unit = extract_value(title, rules["min_points"])

    # 5. Requirements: searched in the title and the feed's summary text.
    requirements = extract_requirements(title + " " + item.get("summary", ""), rules["requirements"])

    # 6. Does the title state an end date?
    expires_at = extract_expiry(title, item["published_at"], rules)

    # 7. Build the item exactly as feed.json expects it, then move the title
    #    tags ("(Update)", "[GA]") into chips and apply the home-state rule.
    return tidy_offer({
        "id": item["id"],
        "title": title,
        "url": item["url"],
        "source": item["source"],
        "type": item["type"],
        "sub_tags": sub_tags,
        "value_text": value_text,
        "value_number": value_number,
        "value_unit": value_unit,
        "requirements_text": requirements,
        "published_at": item["published_at"],
        "expires_at": expires_at,
        "urgency_score": urgency_score(
            title,
            item.get("trusted", False),
            expires_at is not None,
            is_big_value(value_number, value_unit, rules),
            rules,
        ),
    }, rules)
