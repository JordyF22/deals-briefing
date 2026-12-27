"""Tests for sec.py using a tiny made-up companyfacts/submissions file
(the same shape SEC's JSON has). No network."""

import sec

CONFIG = {
    "tags": {
        "revenue": ["Revenues", "RevenueFromContractWithCustomerExcludingAssessedTax"],
        "operating_income": ["OperatingIncomeLoss"],
        "long_term_debt": ["LongTermDebtNoncurrent"],
        "current_debt": ["LongTermDebtCurrent", "DebtCurrent"],
        "cash": ["CashAndCashEquivalentsAtCarryingValue"],
    },
    "filing_forms": ["10-K", "10-Q", "8-K"],
}


def fact(val, end, start=None, form="10-K", fy=2025, filed="2025-10-08", accn="0000909832-25-000010"):
    out = {"val": val, "end": end, "form": form, "fy": fy, "filed": filed, "accn": accn}
    if start:
        out["start"] = start
    return out


def usd(*facts):
    return {"units": {"USD": list(facts)}}


def companyfacts(**tags):
    return {"facts": {"us-gaap": tags}}


def test_latest_fiscal_year_numbers_and_total_debt():
    facts = companyfacts(
        # The newer revenue tag has FY2025; the old tag only has an older year.
        Revenues=usd(fact(100, "2023-09-03", "2022-08-29", fy=2023, filed="2023-10-11")),
        RevenueFromContractWithCustomerExcludingAssessedTax=usd(
            fact(275, "2025-08-31", "2024-09-02"),
            fact(60, "2025-05-11", "2025-02-17", form="10-Q"),        # a quarter: ignored
        ),
        OperatingIncomeLoss=usd(fact(10, "2025-08-31", "2024-09-02")),
        LongTermDebtNoncurrent=usd(fact(5, "2025-08-31")),
        LongTermDebtCurrent=usd(fact(1, "2025-08-31")),
        CashAndCashEquivalentsAtCarryingValue=usd(fact(15, "2025-08-31")),
    )
    numbers = sec.key_numbers(facts, 909832, CONFIG)
    assert numbers["fiscal_year"] == 2025
    assert numbers["period_end"] == "2025-08-31"
    assert numbers["revenue"] == 275
    assert numbers["operating_income"] == 10
    assert (numbers["long_term_debt"], numbers["current_debt"], numbers["total_debt"]) == (5, 1, 6)
    assert numbers["cash"] == 15
    assert numbers["source"] == "SEC EDGAR"
    assert numbers["source_url"] == \
        "https://www.sec.gov/Archives/edgar/data/909832/0000909832-25-000010-index.html"


def test_total_debt_stays_null_without_both_parts():
    facts = companyfacts(
        Revenues=usd(fact(275, "2025-08-31", "2024-09-02")),
        LongTermDebtNoncurrent=usd(fact(5, "2025-08-31")),
        LongTermDebtCurrent=usd(fact(1, "2024-09-01")),   # a different date: doesn't count
    )
    numbers = sec.key_numbers(facts, 1, CONFIG)
    assert numbers["long_term_debt"] == 5
    assert numbers["current_debt"] is None
    assert numbers["total_debt"] is None
    assert numbers["operating_income"] is None and numbers["cash"] is None


def test_original_filing_wins_over_later_restatement():
    facts = companyfacts(Revenues=usd(
        fact(275, "2025-08-31", "2024-09-02", filed="2025-10-08", accn="A"),
        fact(270, "2025-08-31", "2024-09-02", filed="2026-10-07", fy=2026, accn="B"),
    ))
    numbers = sec.key_numbers(facts, 1, CONFIG)
    assert numbers["revenue"] == 275 and numbers["fiscal_year"] == 2025


def test_no_annual_numbers_gives_none():
    facts = companyfacts(Revenues=usd(fact(60, "2025-05-11", "2025-02-17", form="10-Q")))
    assert sec.key_numbers(facts, 1, CONFIG) is None
    assert sec.key_numbers({}, 1, CONFIG) is None


def test_recent_filings_keeps_wanted_forms_and_builds_links():
    submissions = {"filings": {"recent": {
        "form": ["4", "8-K", "4", "10-Q", "SC 13G", "10-K"],
        "filingDate": ["2026-12-20", "2026-12-18", "2026-12-15", "2026-12-12", "2026-12-01", "2026-10-08"],
        "accessionNumber": ["a-1", "0000909832-26-000050", "a-3", "0000909832-26-000040", "a-5",
                            "0000909832-26-000030"],
        "primaryDocument": ["x.xml", "cost-8k.htm", "y.xml", "", "z.htm", "cost-10k.htm"],
        "primaryDocDescription": ["", "8-K", "", "10-Q", "", "10-K"],
    }}}
    filings = sec.recent_filings(submissions, 909832, CONFIG)
    assert [f["form"] for f in filings] == ["8-K", "10-Q", "10-K"]
    assert filings[0]["url"] == \
        "https://www.sec.gov/Archives/edgar/data/909832/000090983226000050/cost-8k.htm"
    # No primary document: link to the filing's index page instead.
    assert filings[1]["url"].endswith("/0000909832-26-000040-index.html")
    assert filings[0]["filed"] == "2026-12-18"


def test_recent_filings_survives_missing_data():
    assert sec.recent_filings({}, 1, CONFIG) == []
    broken = {"filings": {"recent": {"form": ["8-K"], "filingDate": []}}}
    assert sec.recent_filings(broken, 1, CONFIG) == []


def test_skipped_without_contact(monkeypatch):
    monkeypatch.delenv("CONTACT_USER_AGENT", raising=False)
    results, problem = sec.fetch_companies(["COST"], {}, CONFIG)
    assert results == {} and "CONTACT_USER_AGENT" in problem
