"""
health.py: builds the "health" section of feed.json.

For every source (Doctor of Credit, SEC EDGAR, Wikipedia...) it records:
  ok            did it work on THIS run?
  last_success  when it last worked (carried over from the previous feed,
                so you can see "SEC hasn't worked since Tuesday")
  item_count    how many items it returned this run
  error         why it failed this run (null when ok)
"""


class Health:
    def __init__(self):
        self.sources = {}    # name -> {"ok", "item_count", "error"}
        self.warnings = []

    def ok(self, name, item_count):
        self.sources[name] = {"ok": True, "item_count": int(item_count), "error": None}

    def failed(self, name, error):
        self.sources[name] = {"ok": False, "item_count": 0, "error": str(error)}

    def warn(self, text):
        if text not in self.warnings:
            self.warnings.append(text)

    def to_json(self, previous_health, now_text):
        """The finished section. `previous_health` is the health section of the
        last published feed (or {}), used to carry over last_success."""
        previous = (previous_health or {}).get("sources", {})
        sources = {}
        for name, result in self.sources.items():
            if result["ok"]:
                last_success = now_text
            else:
                last_success = (previous.get(name) or {}).get("last_success")
            sources[name] = dict(result, last_success=last_success)
        return {"checked_at": now_text, "sources": sources, "warnings": list(self.warnings)}
