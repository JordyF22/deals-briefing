"""
net.py: the one place every network request goes through.

Every request gets:
  - a timeout (settings.request_timeout, 20 seconds)
  - 2 retries with backoff (the 1st retry right away, the 2nd after 2s) for network errors and for
    "busy" answers (429 Too Many Requests, 5xx server errors). If the server
    sends a Retry-After header, we wait that long instead.
  - a clear User-Agent header that says who we are.

Nothing here raises: get_json() and get_bytes() return (data, None) on success
or (None, reason_text) on failure, so a broken source can never stop the run.

(It's called net.py, not http.py, because Python already has a module named http.)
"""

import logging
import os
import time

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

log = logging.getLogger(__name__)

REPO_URL = "https://github.com/JordyF22/deals-briefing"

# Your name and email, e.g. "Jane Doe jane@example.com". It comes from the
# CONTACT_USER_AGENT GitHub Secret (or an environment variable when you run
# locally). It is never stored in the repo, because the repo is public.
CONTACT_ENV = "CONTACT_USER_AGENT"


def contact():
    """Your contact text from the environment, or '' if it isn't set."""
    return os.environ.get(CONTACT_ENV, "").strip()


def user_agent(kind, settings):
    """The User-Agent header for each kind of source.

    - "feed": RSS feeds such as Doctor of Credit (settings.user_agent)
    - "sec": SEC requires a name and email ("Sample Company Name admin@example.com")
    - "wikimedia": Wikimedia wants "<client>/<version> (<contact>) <library>/<version>"
    """
    if kind == "sec":
        return "deals-briefing/1.0 {}".format(contact())
    if kind == "wikimedia":
        who = "{}; {}".format(REPO_URL, contact()) if contact() else REPO_URL
        return "deals-briefing/1.0 ({}) python-requests/{}".format(who, requests.__version__)
    return settings.get("user_agent", "deals-briefing/1.0 (+{})".format(REPO_URL))


def make_session(settings):
    """A requests Session that retries automatically.

    backoff_factor=1 with urllib3 2.x means: retry 1 right away, retry 2 after 2s.
    respect_retry_after_header: if the server says "Retry-After: 5", wait 5s."""
    retry = Retry(
        total=settings.get("retries", 2),
        backoff_factor=1,
        status_forcelist=[429, 500, 502, 503, 504],
        allowed_methods=["GET"],
        respect_retry_after_header=True,
        raise_on_status=False,  # after the last retry, hand us the response instead of raising
    )
    session = requests.Session()
    adapter = HTTPAdapter(max_retries=retry)
    session.mount("https://", adapter)
    session.mount("http://", adapter)
    return session


# One shared session for the whole run (it also reuses connections, which is faster).
_session = None


def _get(url, kind, settings, extra_headers=None):
    """Download a URL. Returns (response, None) or (None, reason). Never raises."""
    global _session
    if _session is None:
        _session = make_session(settings)

    headers = {"User-Agent": user_agent(kind, settings), "Accept-Encoding": "gzip, deflate"}
    headers.update(extra_headers or {})
    try:
        response = _session.get(url, headers=headers, timeout=settings.get("request_timeout", 20))
    except requests.RequestException as error:
        return None, "network error after retries: {}".format(error)

    if response.status_code == 403:
        return None, "403 Forbidden (the site is blocking this request)"
    if response.status_code == 404:
        return None, "404 Not Found (the address may have changed)"
    if response.status_code == 429:
        return None, "429 Too Many Requests (rate-limited, will try next run)"
    if response.status_code != 200:
        return None, "HTTP {}".format(response.status_code)
    return response, None


def get_bytes(url, kind, settings):
    """Download raw bytes (used for RSS feeds). Returns (bytes, None) or (None, reason)."""
    response, problem = _get(url, kind, settings)
    if problem:
        return None, problem
    # Sometimes a site "succeeds" (200) but sends a login page instead of a feed.
    if "/login" in response.url:
        return None, "redirected to a login page (the site is blocking anonymous access)"
    if "text/html" in response.headers.get("Content-Type", ""):
        return None, "got a web page instead of a feed"
    return response.content, None


def get_json(url, kind, settings):
    """Download and parse JSON. Returns (data, None) or (None, reason)."""
    response, problem = _get(url, kind, settings, {"Accept": "application/json"})
    if problem:
        return None, problem
    try:
        return response.json(), None
    except ValueError:
        return None, "the answer wasn't valid JSON"


class RateLimiter:
    """Waits between requests so we stay under a site's limit.
    SEC allows 10 requests per second; we use at most ~5 to be polite."""

    def __init__(self, per_second):
        self.gap = 1.0 / per_second
        self.last = 0.0

    def wait(self):
        pause = self.last + self.gap - time.monotonic()
        if pause > 0:
            time.sleep(pause)
        self.last = time.monotonic()
