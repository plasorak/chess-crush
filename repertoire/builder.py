"""Generic opening-repertoire tree builder."""
from __future__ import annotations
from dataclasses import dataclass, field

import chess
import chess.pgn

from .lichess import fetch


@dataclass
class Opening:
    """
    Describes one side's repertoire for a specific opening system.

    name
        Display name used in the PGN Event header.
    our_color
        "white" or "black" — the side we are building a repertoire for.
    our_filter
        Set of UCI strings we are willing to play.  Any Lichess suggestion
        not in this set is skipped when it is our turn.
    seed_moves
        Forced UCI sequence played before tree-building starts (no API
        calls).  Our moves inside the seed count toward --depth.
    output_stem
        Base name for the default output file.
        "london"  →  "london_repertoire.pgn"
    """
    name: str
    our_color: str                       # "white" | "black"
    our_filter: frozenset[str]
    seed_moves: list[str] = field(default_factory=list)
    output_stem: str = ""

    def is_our_turn(self, board: chess.Board) -> bool:
        return (board.turn == chess.WHITE) == (self.our_color == "white")

    def our_moves_in_seed(self) -> int:
        """Count seed moves that belong to our_color; they consume depth budget."""
        board = chess.Board()
        n = 0
        for uci in self.seed_moves:
            if self.is_our_turn(board):
                n += 1
            board.push(chess.Move.from_uci(uci))
        return n


# ---------------------------------------------------------------------------
# Public build function
# ---------------------------------------------------------------------------

def build(
    opening: Opening,
    depth: int = 3,
    our_responses: int = 1,
    opponent_responses: int = 3,
    delay: float = 0.4,
) -> chess.pgn.Game:
    """
    Build and return a PGN Game for the given opening.

    depth               Total number of *our* moves (including seed moves).
    our_responses       How many of our moves to explore per position.
    opponent_responses  How many opponent replies to explore per position.
    delay               Seconds to wait between Lichess requests.
    """
    game = chess.pgn.Game()
    game.headers["Event"]  = opening.name
    game.headers["White"]  = "White"
    game.headers["Black"]  = "Black"
    game.headers["Result"] = "*"

    board  = chess.Board()
    parent = game

    for uci in opening.seed_moves:
        move   = chess.Move.from_uci(uci)
        parent = parent.add_main_variation(move)
        board.push(move)

    remaining = depth - opening.our_moves_in_seed()
    _subtree(parent, board, opening, remaining,
             our_responses, opponent_responses, delay)
    return game


# ---------------------------------------------------------------------------
# Recursive helper
# ---------------------------------------------------------------------------

def _subtree(
    parent: chess.pgn.GameNode,
    board: chess.Board,
    opening: Opening,
    our_remaining: int,
    our_responses: int,
    opponent_responses: int,
    delay: float,
) -> None:
    if our_remaining <= 0:
        return

    if opening.is_our_turn(board):
        # Fetch extra so filtering still leaves enough candidates.
        raw   = fetch(board, max(our_responses * 8, 15), delay)
        moves = [m for m in raw if m["uci"] in opening.our_filter][:our_responses]
        next_remaining = our_remaining - 1
        label = f"us   depth={our_remaining}"
    else:
        moves = fetch(board, opponent_responses, delay)
        next_remaining = our_remaining
        label = f"them depth={our_remaining}"

    print(f"  [{label}] {len(moves)} move(s) — {board.fen()[:45]}…",
          flush=True)

    for i, lm in enumerate(moves):
        move = chess.Move.from_uci(lm["uci"])
        node = (parent.add_main_variation(move) if i == 0
                else parent.add_variation(move))
        board.push(move)
        _subtree(node, board, opening, next_remaining,
                 our_responses, opponent_responses, delay)
        board.pop()


# ---------------------------------------------------------------------------
# Utility
# ---------------------------------------------------------------------------

def count_nodes(node: chess.pgn.GameNode) -> int:
    return sum(1 + count_nodes(v) for v in node.variations)
