"""
sec.py: live company numbers and filings from SEC EDGAR (free, no API key).

For each Company of the Day with a ticker:
  - key numbers from its latest annual report (10-K): revenue, operating income,
    debt and cash, with the fiscal year -> shown as "As of FY____ (SEC filing)"
  - its 3 most recent filings (type, date, link)

SEC's fair-access rules (https://www.sec.gov/os/accessing-edgar-data):
  - at most 10 requests per second (we use at most 5, see config.yaml)
  - a User-Agent with your name and email: it comes from the CONTACT_USER_AGENT
    GitHub Secret, never from the repo. Without it, SEC is skipped.

Never guess: a number SEC doesn't report for that year stays null.
Total debt = long-term debt + current debt, ONLY when both are reported for
the same date (you chose this; it's a sum of two reported numbers).
"""

import logging
from datetime import date

import net

log = logging.getLogger(__name__)

TICKERS_URL = "https://www.sec.gov/files/company_tickers.json"
SUBMISSIONS_URL = "https://data.sec.gov/submissions/CIK{cik:010d}.json"
FACTS_URL = "https://data.sec.gov/api/xbrl/companyfacts/CIK{cik:010d}.json"
ARCHIVE_URL = "https://www.sec.gov/Archives/edgar/data/{cik}/{folder}/{document}"
INDEX_URL = "https://www.sec.gov/Archives/edgar/data/{cik}/{accession}-index.html"

ANNUAL_FORMS = {"10-K", "10-K/A", "20-F", "20-F/A", "40-F", "40-F/A"}


def to_date(text):
    try:
        return date.fromisoformat(text)
    except (TypeError, ValueError):
        return None


# ---------------------------------------------------------------------------
# Key numbers (companyfacts)
# ---------------------------------------------------------------------------

def annual_values(us_gaap, tag, needs_full_year):
    """Every value for one XBRL tag that comes from an annual report.

    needs_full_year: income-statement numbers (revenue, operating income)
    cover a period, which must be about a year long. Balance-sheet numbers
    (debt, cash) are a single date, so they have no start date."""
    facts = (((us_gaap.get(tag) or {}).get("units") or {}).get("USD")) or []
    out = []
    for fact in facts:
        if fact.get("form") not in ANNUAL_FORMS or not isinstance(fact.get("val"), (int, float)):
            continue
        end = to_date(fact.get("end"))
        if end is None:
            continue
        if needs_full_year:
            start = to_date(fact.get("start"))
            if start is None or not 350 <= (end - start).days <= 380:
                continue  # a quarter or some other period, not a fiscal year
        out.append(dict(fact, end_date=end))
    return out


def value_at(us_gaap, tags, end, needs_full_year):
    """The first tag (in config order) with a value for this period end.
    If several filings report it, use the ORIGINAL filing (earliest filed),
    which is what that year's annual report says. Returns (fact, tag) or (None, None)."""
    for tag in tags:
        same_end = [f for f in annual_values(us_gaap, tag, needs_full_year) if f["end_date"] == end]
        if same_end:
            return min(same_end, key=lambda f: f.get("filed") or ""), tag
    return None, None


def latest_period_end(us_gaap, tags):
    """The most recent fiscal-year end that any of these tags reports."""
    ends = [f["end_date"] for tag in tags for f in annual_values(us_gaap, tag, True)]
    return max(ends) if ends else None


def key_numbers(facts, cik, sec_config):
    """Revenue, operating income, debt and cash for the latest fiscal year.
    Returns a dict for feed.json, or None if SEC has no annual numbers."""
    us_gaap = ((facts or {}).get("facts") or {}).get("us-gaap") or {}
    tags = sec_config.get("tags", {})
    period_end = latest_period_end(us_gaap, tags.get("revenue", []) + tags.get("operating_income", []))
    if period_end is None:
        return None

    revenue, _ = value_at(us_gaap, tags.get("revenue", []), period_end, True)
    operating, _ = value_at(us_gaap, tags.get("operating_income", []), period_end, True)
    long_term, _ = value_at(us_gaap, tags.get("long_term_debt", []), period_end, False)
    current, _ = value_at(us_gaap, tags.get("current_debt", []), period_end, False)
    cash, _ = value_at(us_gaap, tags.get("cash", []), period_end, False)

    # The fiscal year and filing come from the revenue (or operating income) fact.
    anchor = revenue or operating
    accession = anchor.get("accn")
    total = long_term["val"] + current["val"] if long_term and current else None

    return {
        "fiscal_year": int(anchor["fy"]) if isinstance(anchor.get("fy"), int) else period_end.year,
        "period_end": period_end.isoformat(),
        "form": anchor.get("form"),
        "revenue": revenue["val"] if revenue else None,
        "operating_income": operating["val"] if operating else None,
        "long_term_debt": long_term["val"] if long_term else None,
        "current_debt": current["val"] if current else None,
        "total_debt": total,
        "cash": cash["val"] if cash else None,
        "source": "SEC EDGAR",
        "source_url": INDEX_URL.format(cik=cik, accession=accession) if accession
        else "https://www.sec.gov/edgar/browse/?CIK={}".format(cik),
    }


# ---------------------------------------------------------------------------
# Recent filings (submissions)
# ---------------------------------------------------------------------------

def recent_filings(submissions, cik, sec_config, limit=3):
    """The newest `limit` filings whose type is in sec.filing_forms (config.yaml).
    Insider-trading forms (3, 4, 5) are left out by default: they're frequent and dull."""
    recent = (((submissions or {}).get("filings") or {}).get("recent")) or {}
    forms = recent.get("form") or []
    wanted = set(sec_config.get("filing_forms", []))
    out = []
    for i, form in enumerate(forms):
        if wanted and form not in wanted:
            continue
        try:
            filed = recent["filingDate"][i]
            accession = recent["accessionNumber"][i]
        except (KeyError, IndexError):
            continue
        document = (recent.get("primaryDocument") or [None] * len(forms))[i]
        description = (recent.get("primaryDocDescription") or [None] * len(forms))[i]
        if document:
            url = ARCHIVE_URL.format(cik=cik, folder=accession.replace("-", ""), document=document)
        else:
            url = INDEX_URL.format(cik=cik, accession=accession)
        out.append({"form": form, "filed": filed, "description": description or None, "url": url})
        if len(out) == limit:
            break
    return out


# ---------------------------------------------------------------------------
# Main entry point (called by live.py)
# ---------------------------------------------------------------------------

def fetch_companies(tickers, settings, sec_config):
    """Fetch numbers and filings for each ticker.
    Returns (results, problem): results maps ticker -> {"sec": ..., "recent_filings": [...]}
    for every ticker that worked; problem is None or a short text."""
    if not net.contact():
        return {}, "skipped: the CONTACT_USER_AGENT secret isn't set (SEC requires a name and email)"

    limiter = net.RateLimiter(sec_config.get("max_requests_per_second", 5))
    limiter.wait()
    table, problem = net.get_json(TICKERS_URL, "sec", settings)
    if problem:
        return {}, "ticker list: {}".format(problem)
    cik_by_ticker = {}
    for row in (table or {}).values():
        try:
            cik_by_ticker[str(row["ticker"]).upper()] = int(row["cik_str"])
        except (KeyError, TypeError, ValueError):
            continue

    results, problems = {}, []
    for ticker in tickers:
        cik = cik_by_ticker.get(ticker.upper())
        if cik is None:
            problems.append("{}: not in SEC's ticker list".format(ticker))
            continue
        limiter.wait()
        submissions, problem_filings = net.get_json(SUBMISSIONS_URL.format(cik=cik), "sec", settings)
        limiter.wait()
        facts, problem_facts = net.get_json(FACTS_URL.format(cik=cik), "sec", settings)
        if problem_filings and problem_facts:
            problems.append("{}: {}".format(ticker, problem_facts))
            continue
        if problem_filings:
            problems.append("{} filings: {}".format(ticker, problem_filings))
        if problem_facts:
            problems.append("{} numbers: {}".format(ticker, problem_facts))
        numbers = key_numbers(facts, cik, sec_config) if facts else None
        results[ticker] = {
            "sec": numbers,
            "recent_filings": recent_filings(submissions, cik, sec_config) if submissions else [],
        }
        log.info("SEC %s: %s, %d filing(s)", ticker,
                 "FY{}".format(numbers["fiscal_year"]) if numbers else "no annual numbers",
                 len(results[ticker]["recent_filings"]))
    return results, "; ".join(problems) or None
