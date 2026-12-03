"""Watchlist screening (v2) - INSTRUCTOR ONLY, contains an injected fault.

The "new" release calls a remote sanctions-screening API instead of the local list.
The simulated API is slow (0.8 - 2.5 s) and times out on about 40% of calls, and the
timeout is not handled, so /verify returns HTTP 500.

Unit tests still pass, because they replace screen_watchlist() with a stub
(see tests/test_app.py). That is the lesson: green tests are not a release gate on their own.
"""
import random
import time

WATCHLIST = {"john doe sanctioned", "test blocked person"}


def screen_watchlist(name: str | None) -> dict:
    time.sleep(random.uniform(0.8, 2.5))          # slow remote call
    if random.random() < 0.4:                     # ~40% of calls time out
        raise TimeoutError("sanctions-screening API did not answer within 2.5 s")
    hit = bool(name) and name.strip().lower() in WATCHLIST
    return {"hit": hit, "source": "remote-sanctions-api-v2"}
