"""
Builds london_repertoire.pgn — the London System repertoire as a standard PGN file
with variations, ready to bundle in the iOS app.

Tree depth: 3 white moves (d4, Nf3, Bf4) × top black responses per position.
"""

import chess
import chess.pgn
from collections import defaultdict

# London white moves in order
LONDON = ["d2d4", "g1f3", "c1f4"]

# (black_move_1, black_move_2)
LINES = [
    ("d7d5", "g8f6"),
    ("d7d5", "e7e6"),
    ("d7d5", "c8f5"),
    ("d7d5", "c7c5"),
    ("d7d5", "b8c6"),
    ("g8f6", "d7d5"),
    ("g8f6", "g7g6"),
    ("g8f6", "e7e6"),
    ("g8f6", "c7c5"),
    ("e7e6", "d7d5"),
    ("e7e6", "g8f6"),
    ("f7f5", "g8f6"),
    ("f7f5", "d7d6"),
    ("c7c5", "g8f6"),
    ("c7c5", "d7d5"),
    ("g7g6", "g8f6"),
    ("g7g6", "d7d5"),
]


def build_game() -> chess.pgn.Game:
    game = chess.pgn.Game()
    game.headers["Event"]  = "London System"
    game.headers["White"]  = "London Player"
    game.headers["Black"]  = "?"
    game.headers["Result"] = "*"

    # Group b2 responses by b1
    by_b1: dict[str, list[str]] = defaultdict(list)
    for b1, b2 in LINES:
        if b2 not in by_b1[b1]:   # deduplicate
            by_b1[b1].append(b2)

    # Ordered unique b1 moves (preserve first-seen order)
    b1_seen: list[str] = []
    for b1, _ in LINES:
        if b1 not in b1_seen:
            b1_seen.append(b1)

    # ── Ply 1: 1. d4 ──────────────────────────────────────────────────────────
    root_board = chess.Board()
    d4_move    = chess.Move.from_uci(LONDON[0])
    node_d4    = game.add_main_variation(d4_move)

    def add_b1_subtree(parent: chess.pgn.GameNode,
                       board_after_d4: chess.Board,
                       b1: str,
                       is_main: bool) -> chess.pgn.GameNode:
        """Add the b1 → Nf3 → [b2 → Bf4] subtree and return the b1 node."""
        board = board_after_d4.copy()
        b1_move = chess.Move.from_uci(b1)
        node_b1 = (parent.add_main_variation(b1_move)
                   if is_main else parent.add_variation(b1_move))
        board.push(b1_move)

        # ── Ply 3: 2. Nf3 ─────────────────────────────────────────────────────
        nf3_move = chess.Move.from_uci(LONDON[1])
        node_nf3 = node_b1.add_main_variation(nf3_move)
        board.push(nf3_move)

        # ── Ply 4: black's second response ────────────────────────────────────
        b2_list = by_b1[b1]
        for j, b2 in enumerate(b2_list):
            b2_board = board.copy()
            b2_move  = chess.Move.from_uci(b2)
            node_b2  = (node_nf3.add_main_variation(b2_move)
                        if j == 0 else node_nf3.add_variation(b2_move))
            b2_board.push(b2_move)

            # ── Ply 5: 3. Bf4 ─────────────────────────────────────────────────
            bf4_move = chess.Move.from_uci(LONDON[2])
            node_b2.add_main_variation(bf4_move)

        return node_b1

    board_after_d4 = chess.Board()
    board_after_d4.push(d4_move)

    for i, b1 in enumerate(b1_seen):
        add_b1_subtree(node_d4, board_after_d4, b1, is_main=(i == 0))

    return game


def count_nodes(node: chess.pgn.GameNode) -> int:
    return sum(1 + count_nodes(v) for v in node.variations)


def main():
    print("Building London System PGN…")
    game = build_game()

    exporter = chess.pgn.StringExporter(headers=True, variations=True, comments=False)
    pgn_text = game.accept(exporter)

    path = "ChessCrush/ChessCrush/london_repertoire.pgn"
    with open(path, "w") as f:
        f.write(pgn_text + "\n")

    print(f"Nodes : {count_nodes(game)}")
    print(f"Output: {path}")
    print()
    print(pgn_text[:600], "…")


if __name__ == "__main__":
    main()
