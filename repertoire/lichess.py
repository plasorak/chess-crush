"""Rate-limited Lichess master-game opening explorer client."""
import time
import requests

_session = requests.Session()
_session.headers["User-Agent"] = "chess-crush-repertoire-builder/1.0"


def fetch(board, n: int, delay: float) -> list[dict]:
    """Return up to *n* master-game moves for *board* from the Lichess explorer."""
    url = "https://explorer.lichess.ovh/masters"
    for attempt in range(3):
        r = _session.get(url, params={"fen": board.fen(), "moves": n}, timeout=15)
        if r.status_code == 429:
            wait = 60 + attempt * 30
            print(f"    rate-limited — waiting {wait}s …", flush=True)
            time.sleep(wait)
            continue
        r.raise_for_status()
        time.sleep(delay)
        return r.json().get("moves", [])[:n]
    print("    gave up after 3 retries, skipping position.")
    return []
