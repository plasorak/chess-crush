# /// script
# requires-python = ">=3.11"
# dependencies = ["chess", "requests"]
# ///
"""
Builds london_repertoire.pgn by querying the Lichess master-game database
for both sides.

  White: picks the most popular move(s) from the London-system whitelist.
  Black: picks the top N most popular master-game responses.

This means move order is driven by real data — if Black plays something that
makes an immediate Bf4 bad, White will naturally play e3 or c3 first because
that is what masters do.

Usage:
    uv run build_london.py                        # depth 3, 3 black responses
    uv run build_london.py --depth 4 --black 4
    uv run build_london.py --white 2              # allow 2 alternative London moves

API calls ≈  sum of (B^i) for i in 0..depth-2  (B = --black)
            plus the same again for white queries
For defaults (depth=3, B=3, W=1): ≈ 1+3 black + 1+3 white = ~8 calls.
"""

import argparse
import time

import chess
import chess.pgn
import requests

# ---------------------------------------------------------------------------
# London System move whitelist (UCI).  White must stay within this set.
# Add moves here to teach a deeper repertoire.
# ---------------------------------------------------------------------------
LONDON_WHITE = {
    "d2d4",   # d4    — always the first move
    "g1f3",   # Nf3
    "c1f4",   # Bf4
    "e2e3",   # e3
    "f1d3",   # Bd3
    "c2c3",   # c3
    "b1d2",   # Nd2
    "h2h3",   # h3  (stops ...Bg4)
    "e1g1",   # O-O
    "f1e2",   # Be2  (rare but London-compatible)
    "d1e2",   # Qe2
    "f3e5",   # Ne5
    "f3h4",   # Nh4  (to exchange dark-squared bishop)
    "a2a3",   # a3
    "g2g3",   # g3
    "d3c2",   # Bc2
    "d3e4",   # Be4
}

_session = requests.Session()
_session.headers["User-Agent"] = "chess-crush-repertoire-builder/1.0"


# ---------------------------------------------------------------------------
# Lichess helpers
# ---------------------------------------------------------------------------

def _get(board: chess.Board, n: int, delay: float) -> list[dict]:
    """Raw Lichess master-DB fetch with rate-limit retry."""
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
    print("    gave up after 3 retries, skipping.")
    return []


def fetch_black(board: chess.Board, n: int, delay: float) -> list[dict]:
    return _get(board, n, delay)


def fetch_white(board: chess.Board, n: int, delay: float) -> list[dict]:
    """Top N Lichess master moves that are in the London whitelist."""
    all_moves = _get(board, 15, delay)   # fetch more so we can filter
    london = [m for m in all_moves if m["uci"] in LONDON_WHITE]
    return london[:n]


# ---------------------------------------------------------------------------
# Tree builder
# ---------------------------------------------------------------------------

def build_subtree(
    parent: chess.pgn.GameNode,
    board: chess.Board,
    ply: int,
    white_played: int,
    max_white: int,
    max_black: int,
    max_white_opts: int,
    delay: float,
) -> None:
    """
    Recursively build the repertoire.

    Even ply → White to move: query Lichess, keep only London moves.
    Odd  ply → Black to move: query Lichess for top responses.
    Stops after max_white White moves have been played.
    """
    if white_played >= max_white:
        return

    if ply % 2 == 0:
        # --- White's turn ------------------------------------------------
        if ply == 0:
            # 1. d4 is always the London's first move — no API call needed
            moves = [{"uci": "d2d4", "san": "d4"}]
        else:
            label = f"white (move {white_played + 1}/{max_white})"
            print(f"  [{label}] fetching London moves …", flush=True)
            moves = fetch_white(board, max_white_opts, delay)
            if not moves:
                return

        for i, lm in enumerate(moves):
            move = chess.Move.from_uci(lm["uci"])
            node = (parent.add_main_variation(move) if i == 0
                    else parent.add_variation(move))
            board.push(move)
            build_subtree(node, board, ply + 1, white_played + 1,
                          max_white, max_black, max_white_opts, delay)
            board.pop()

    else:
        # --- Black's turn ------------------------------------------------
        label = f"black (after white move {white_played}/{max_white})"
        print(f"  [{label}] fetching black responses …", flush=True)
        moves = fetch_black(board, max_black, delay)
        if not moves:
            return

        for i, lm in enumerate(moves):
            move = chess.Move.from_uci(lm["uci"])
            node = (parent.add_main_variation(move) if i == 0
                    else parent.add_variation(move))
            board.push(move)
            build_subtree(node, board, ply + 1, white_played,
                          max_white, max_black, max_white_opts, delay)
            board.pop()


# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------

def count_nodes(node: chess.pgn.GameNode) -> int:
    return sum(1 + count_nodes(v) for v in node.variations)


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

def main() -> None:
    ap = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    ap.add_argument("--depth",  type=int, default=3,
                    help="Number of White moves (default 3 → d4/Nf3/Bf4)")
    ap.add_argument("--black",  type=int, default=3,
                    help="Black responses per position (default 3)")
    ap.add_argument("--white",  type=int, default=1,
                    help="White London-move alternatives per position (default 1)")
    ap.add_argument("--output", default="ChessCrush/ChessCrush/london_repertoire.pgn",
                    help="Output PGN path")
    ap.add_argument("--delay",  type=float, default=0.4,
                    help="Seconds between Lichess requests (default 0.4)")
    args = ap.parse_args()

    print(f"Building London System  depth={args.depth}  "
          f"black={args.black}  white={args.white}")
    print()

    game = chess.pgn.Game()
    game.headers["Event"]  = "London System"
    game.headers["White"]  = "London Player"
    game.headers["Black"]  = "?"
    game.headers["Result"] = "*"

    build_subtree(
        game, chess.Board(),
        ply=0, white_played=0,
        max_white=args.depth,
        max_black=args.black,
        max_white_opts=args.white,
        delay=args.delay,
    )

    exporter = chess.pgn.StringExporter(headers=True, variations=True, comments=False)
    pgn_text = game.accept(exporter)

    with open(args.output, "w") as f:
        f.write(pgn_text + "\n")

    print()
    print(f"Nodes : {count_nodes(game)}")
    print(f"Output: {args.output}")
    print()
    print(pgn_text[:600], "…" if len(pgn_text) > 600 else "")


if __name__ == "__main__":
    main()
