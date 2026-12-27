"""
notifier.py: sends a Discord message for every NEW offer with a high urgency score.

The webhook URL comes from the DISCORD_WEBHOOK_URL environment variable, which
GitHub Actions fills in from the repo's secret of the same name. It's never
stored in the repo. If it's missing, alerts are skipped and the run carries on.

"Never alert twice": main.py only passes in items that are new this run.
seen_items.json makes sure an item is only ever new once.
"""

import logging
import os
import time

import requests

import net

log = logging.getLogger(__name__)


def format_message(item):
    """Build the Discord message text for one offer."""
    lines = ["**{}**".format(item["title"])]
    details = []
    if item.get("value_text"):
        details.append("Value: {}".format(item["value_text"]))
    details.append("Urgency: {}/10".format(item["urgency_score"]))
    lines.append(" · ".join(details))
    if item.get("requirements_text"):
        lines.append("Requirements: {}".format(item["requirements_text"]))
    lines.append(item["url"])
    return "\n".join(lines)[:1900]  # Discord's limit is 2,000 characters


def send_alerts(new_items, config):
    """Send alerts for new items at or above the urgency threshold.
    Returns how many messages were sent. Never raises."""
    settings = config.get("alerts", {})
    min_urgency = settings.get("min_urgency", 8)
    max_per_run = settings.get("max_per_run", 10)

    to_alert = [item for item in new_items if item["urgency_score"] >= min_urgency]
    if not to_alert:
        log.info("Alerts: no new offers with urgency >= %d", min_urgency)
        return 0

    webhook_url = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
    if not webhook_url:
        log.info("Alerts: %d offer(s) qualify, but DISCORD_WEBHOOK_URL isn't set, so skipping",
                 len(to_alert))
        return 0

    if len(to_alert) > max_per_run:
        log.warning("Alerts: %d qualify, only sending the top %d", len(to_alert), max_per_run)
        to_alert = sorted(to_alert, key=lambda i: i["urgency_score"], reverse=True)[:max_per_run]

    sent = 0
    for item in to_alert:
        try:
            # POST is not retried on purpose: a retry after a slow answer could
            # post the same alert twice. Timeout and User-Agent match net.py.
            response = requests.post(
                webhook_url,
                json={"content": format_message(item)},
                headers={"User-Agent": net.user_agent("feed", config.get("settings", {}))},
                timeout=config.get("settings", {}).get("request_timeout", 20),
            )
            if response.status_code in (200, 204):
                sent += 1
            else:
                # Don't log the URL itself: it works like a password.
                log.warning("Alerts: Discord answered HTTP %d for '%s'",
                            response.status_code, item["title"][:60])
        except requests.RequestException as error:
            log.warning("Alerts: couldn't reach Discord (%s)", type(error).__name__)
        time.sleep(1)  # stay well under Discord's rate limit

    log.info("Alerts: sent %d of %d", sent, len(to_alert))
    return sent


def send_text(text, config):
    """Post one plain message to Discord (e.g. "your lesson library is running
    low"). Returns True if it was sent. Never raises; no secret = skipped."""
    webhook_url = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
    if not webhook_url:
        log.info("Discord: DISCORD_WEBHOOK_URL isn't set, so skipping: %s", text[:80])
        return False
    try:
        response = requests.post(
            webhook_url,
            json={"content": text},
            headers={"User-Agent": net.user_agent("feed", config.get("settings", {}))},
            timeout=config.get("settings", {}).get("request_timeout", 20),
        )
        return response.status_code in (200, 204)
    except requests.RequestException as error:
        log.warning("Discord: couldn't reach it (%s)", type(error).__name__)
        return False
