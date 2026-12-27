"""
wiki.py: free daily content from Wikipedia (no API key, no AI).

  - "On this day" events, filtered with the finance/business keywords in
    config.yaml -> a Market History card (when your library has nothing for
    today) and up to 3 "More from this day" items.
  - Today's featured article -> the "Interesting read" card.

Endpoints (in config.yaml, so you can change them without touching code):
  https://en.wikipedia.org/api/rest_v1/feed/onthisday/events/MM/DD
  https://en.wikipedia.org/api/rest_v1/feed/featured/YYYY/MM/DD
Wikimedia has marked this "Wikifeeds" service for gradual deprecation (from
July 2026, replacement not announced yet). If it disappears, these functions
return an error, the cards are hidden, and everything else keeps working.

Every item gets "source": "Wikipedia" and a stable "id", which freshness.py uses
to avoid showing the same item twice within 60 days.
"""

import hashlib
import logging

import net
from scorer import keyword_pattern

log = logging.getLogger(__name__)

SOURCE = "Wikipedia"


def event_id(month_day, event):
    """A stable id for one event, e.g. 'wiki-otd-10-19-1987-3f2a9c1b'."""
    digest = hashlib.sha1((event.get("text") or "").encode("utf-8")).hexdigest()[:8]
    return "wiki-otd-{}-{}-{}".format(month_day, event.get("year"), digest)


def keyword_hits(text, pattern):
    """How many DIFFERENT keywords appear in text ("bank" twice counts once)."""
    if not pattern or not text:
        return 0
    return len({match.lower() for match in pattern.findall(text)})


def best_page(event, pattern):
    """The linked Wikipedia page to use for an event: the first one that
    mentions a keyword in its title or summary, else simply the first one."""
    pages = event.get("pages") or []
    for page in pages:
        if keyword_hits("{} {}".format(page.get("title", ""), page.get("extract", "")), pattern):
            return page
    return pages[0] if pages else None


def page_url(page):
    """The desktop link to a page, or None."""
    try:
        url = page["content_urls"]["desktop"]["page"]
    except (KeyError, TypeError):
        return None
    return url if isinstance(url, str) and url.startswith("https://") else None


def page_title(page):
    titles = page.get("titles") or {}
    return titles.get("normalized") or page.get("normalizedtitle") or page.get("title")


def finance_events(events, keywords, month_day, supporting=None):
    """Keep only events whose text has at least one finance keyword.
    Score = 2 x different finance keywords + different supporting keywords
    (supporting words like "crash" can't qualify an event on their own).
    Best first: highest score, then the most recent year.
    Returns a list of small dicts ready for feed.json."""
    pattern = keyword_pattern(keywords)
    supporting_pattern = keyword_pattern(supporting)
    matches = []
    for event in events or []:
        text = (event.get("text") or "").strip()
        strong = keyword_hits(text, pattern)
        if not text or not strong:
            continue
        hits = 2 * strong + keyword_hits(text, supporting_pattern)
        page = best_page(event, pattern) or {}
        year = event.get("year") if isinstance(event.get("year"), int) else None
        matches.append({
            "hits": hits,
            "id": event_id(month_day, event),
            "year": year,
            "text": text,
            "url": page_url(page),
            "page_title": page_title(page),
            "page_extract": (page.get("extract") or "").strip() or None,
            "source": SOURCE,
        })
    matches.sort(key=lambda m: (m["hits"], m["year"] or 0), reverse=True)
    return matches


def fetch_on_this_day(day, settings, wiki_config):
    """Finance/business events for a date. Returns (matches, None) or (None, reason)."""
    url = wiki_config["on_this_day_url"].format(mm="{:02d}".format(day.month), dd="{:02d}".format(day.day))
    data, problem = net.get_json(url, "wikimedia", settings)
    if problem:
        return None, problem
    if not isinstance(data, dict) or not isinstance(data.get("events"), list):
        return None, "unexpected answer (no 'events' list)"
    month_day = "{:02d}-{:02d}".format(day.month, day.day)
    return finance_events(data["events"], wiki_config.get("finance_keywords"), month_day,
                          wiki_config.get("supporting_keywords")), None


def fetch_featured(day, settings, wiki_config):
    """Today's featured article as an "Interesting read".
    Returns (read_or_None, None) or (None, reason). Some days have no featured
    article; that's (None, None), not an error."""
    url = wiki_config["featured_url"].format(
        yyyy=day.year, mm="{:02d}".format(day.month), dd="{:02d}".format(day.day))
    data, problem = net.get_json(url, "wikimedia", settings)
    if problem:
        return None, problem
    tfa = data.get("tfa") if isinstance(data, dict) else None
    if not tfa:
        return None, None
    link = page_url(tfa)
    title = page_title(tfa)
    if not link or not title:
        return None, "featured article had no title or link"
    thumbnail = (tfa.get("thumbnail") or {}).get("source")
    return {
        # The id is the article title, so the 60-day rule catches a repeat.
        "id": "wiki-tfa-{}".format(title.replace(" ", "_")),
        "title": title,
        "summary": (tfa.get("extract") or "").strip() or None,
        "url": link,
        "thumbnail_url": thumbnail if isinstance(thumbnail, str) and thumbnail.startswith("https://") else None,
        "source": SOURCE,
    }, None


def as_market_history(match):
    """Turn a Wikipedia event into the Market History card's fields.
    Wikipedia doesn't say why it mattered or what the lesson is, so those stay
    null (never guess)."""
    return {
        "id": match["id"],
        "year": match["year"],
        "headline": match["text"],
        "story": match["page_extract"],
        "why_it_mattered": None,
        "lesson_for_today": None,
        "category": None,
        "label": "This day in market history",
        "source": SOURCE,
        "url": match["url"],
    }


def as_more_item(match):
    """One "More from this day" entry."""
    return {key: match[key] for key in ("id", "year", "text", "url", "source")}
