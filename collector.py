"""
collector.py: downloads RSS/Atom feeds and turns each post into a plain dict.

Design rule: one broken feed must NEVER stop the run. Every source is wrapped
in try/except, failures are logged, and we move on to the next source.
"""

import calendar
import hashlib
import html
import logging
import re
from datetime import datetime, timezone

import feedparser  # parses RSS and Atom XML into Python objects

import net  # every download goes through net.py (timeout, retries, User-Agent)

log = logging.getLogger(__name__)

# All times in feed.json use this format, always in UTC: 2026-12-26T14:03:00Z
TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def format_time(dt):
    """datetime -> '2026-12-26T14:03:00Z' (UTC)."""
    return dt.astimezone(timezone.utc).strftime(TIME_FORMAT)


def parse_time(text):
    """'2026-12-26T14:03:00Z' -> datetime (UTC). Raises ValueError if malformed."""
    return datetime.strptime(text, TIME_FORMAT).replace(tzinfo=timezone.utc)


def make_id(url, title):
    """A short, stable ID for an item: the first 12 characters of a SHA-1 hash
    of its URL. The same post always gets the same ID, which is how
    seen_items.json recognises posts we've already processed."""
    key = (url or title or "").strip()
    return hashlib.sha1(key.encode("utf-8")).hexdigest()[:12]


def clean_html(text):
    """Strip HTML tags and entities ('&amp;' -> '&') and squash whitespace."""
    text = re.sub(r"<[^>]+>", " ", text or "")
    text = html.unescape(text)
    return re.sub(r"\s+", " ", text).strip()


def entry_time(entry, fallback):
    """When was this post published? feedparser gives us a UTC time tuple.
    If the feed doesn't say, we use the time we collected it (fallback)."""
    for key in ("published_parsed", "updated_parsed"):
        parsed = entry.get(key)
        if parsed:
            # calendar.timegm treats the tuple as UTC (time.mktime would use local time)
            return datetime.fromtimestamp(calendar.timegm(parsed), tz=timezone.utc)
    return fallback


# ---------------------------------------------------------------------------
# Downloading
# ---------------------------------------------------------------------------

def download(url, settings):
    """Download one feed URL through net.py (timeout, 2 retries with backoff, User-Agent).
    Returns (content_bytes, None) on success, or (None, reason_text). Never raises."""
    return net.get_bytes(url, "feed", settings)


def fetch_source(source, settings, now):
    """Fetch one source. Returns (items, None) on success or ([], reason) if it failed.
    Tries source['url'] first, then source['fallback_url'] if there is one."""
    urls = [source["url"]]
    if source.get("fallback_url"):
        urls.append(source["fallback_url"])

    problem = "no URL configured"
    for url in urls:
        content, problem = download(url, settings)
        if problem:
            log.warning("%s: %s -> %s", source["name"], url, problem)
            continue  # try the fallback URL, if any

        feed = feedparser.parse(content)
        if not feed.entries:
            # "bozo" is feedparser's word for "this XML was broken"
            reason = feed.get("bozo_exception", "no entries")
            problem = "returned no items ({})".format(reason)
            log.warning("%s: %s %s", source["name"], url, problem)
            continue

        items = []
        for entry in feed.entries:
            title = clean_html(entry.get("title", ""))
            link = entry.get("link", "")
            if not title:
                continue  # a post with no title is useless to us
            items.append({
                "id": make_id(link, title),
                "title": title,
                "url": link,
                # The summary is only used to find requirements; trimmed to keep it small.
                "summary": clean_html(entry.get("summary", ""))[:1500],
                "published_at": format_time(entry_time(entry, now)),
                "source": source["name"],
                "type": source["type"],
                "trusted": bool(source.get("trusted", False)),
                "require_offer_keywords": bool(source.get("require_offer_keywords", False)),
            })
        log.info("%s: %d items", source["name"], len(items))
        return items, None

    log.error("%s: every URL failed, skipping this source for this run", source["name"])
    return [], problem


def collect_all(config, now, health):
    """Fetch every source in config.yaml and record each result in `health`
    (see health.py). Returns all_items."""
    settings = config["settings"]
    all_items = []

    for source in config["sources"]:
        name = source.get("name", "?")
        try:
            items, problem = fetch_source(source, settings, now)
        except Exception as error:
            # Anything unexpected (bad config entry, parser crash...) lands here.
            # log.exception also prints the full error so you can debug it.
            log.exception("%s: unexpected error, skipping", name)
            items, problem = [], "unexpected error: {}".format(error)
        all_items.extend(items)
        if problem:
            health.failed(name, problem)
        else:
            health.ok(name, len(items))

    return all_items
