"""Watchlist screening (v1): checks the customer name against a small local list.

SYNTHETIC DATA ONLY - these names are invented for the training lab.
"""

WATCHLIST = {"john doe sanctioned", "test blocked person"}


def screen_watchlist(name: str | None) -> dict:
    """Returns {"hit": bool, "source": str}. Fast, local, no network call."""
    hit = bool(name) and name.strip().lower() in WATCHLIST
    return {"hit": hit, "source": "local-watchlist-v1"}
