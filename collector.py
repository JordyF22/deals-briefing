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
import time
from datetime import datetime, timezone

import feedparser  # parses RSS and Atom XML into Python objects
import requests  # downloads web pages (lets us set a timeout and read status codes)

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
    """Download one URL. Returns (content_bytes, None) on success,
    or (None, reason_text) on failure. Never raises."""
    # Reddit rate-limits quickly, so pause before every Reddit request.
    if "reddit.com" in url:
        time.sleep(settings.get("reddit_delay", 3))

    try:
        response = requests.get(
            url,
            headers={"User-Agent": settings["user_agent"]},
            timeout=settings.get("request_timeout", 20),
        )
    except requests.RequestException as error:
        return None, "network error: {}".format(error)

    if response.status_code == 403:
        return None, "403 Forbidden (the site is blocking this server)"
    if response.status_code == 429:
        return None, "429 Too Many Requests (rate-limited, will try next run)"
    if response.status_code != 200:
        return None, "HTTP {}".format(response.status_code)
    # Sometimes a site "succeeds" (200) but sends a login page instead of a feed.
    if "/login" in response.url:
        return None, "redirected to a login page (the site is blocking anonymous access)"
    if "text/html" in response.headers.get("Content-Type", ""):
        return None, "got a web page instead of a feed"
    return response.content, None


def fetch_source(source, settings, now):
    """Fetch one source and return a list of item dicts ([] if it failed).
    Tries source['url'] first, then source['fallback_url'] if there is one."""
    urls = [source["url"]]
    if source.get("fallback_url"):
        urls.append(source["fallback_url"])

    for url in urls:
        content, problem = download(url, settings)
        if problem:
            log.warning("%s: %s -> %s", source["name"], url, problem)
            continue  # try the fallback URL, if any

        feed = feedparser.parse(content)
        if not feed.entries:
            # "bozo" is feedparser's word for "this XML was broken"
            reason = feed.get("bozo_exception", "no entries")
            log.warning("%s: %s returned no items (%s)", source["name"], url, reason)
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
        return items

    log.error("%s: every URL failed, skipping this source for this run", source["name"])
    return []


def collect_all(config, now):
    """Fetch every source in config.yaml.
    Returns (all_items, status) where status maps source name -> item count
    (or 'failed'), so main.py can print a summary."""
    settings = config["settings"]
    all_items = []
    status = {}

    for source in config["sources"]:
        try:
            items = fetch_source(source, settings, now)
        except Exception:
            # Anything unexpected (bad config entry, parser crash...) lands here.
            # log.exception also prints the full error so you can debug it.
            log.exception("%s: unexpected error, skipping", source.get("name", "?"))
            items = []
        all_items.extend(items)
        status[source.get("name", "?")] = len(items) if items else "failed"

    return all_items, status
