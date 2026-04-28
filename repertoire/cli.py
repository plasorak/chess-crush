"""
Command-line interface for the repertoire builder.

Examples
--------
    uv run -m repertoire.cli --opening london
    uv run -m repertoire.cli --opening caro-kann --depth 4 --opponent 4
    build-repertoire --opening london --depth 3 --output my.pgn

depth counts *our* moves total, including any seed moves.
  London  seed=[d4]    depth=3  →  d4 + Nf3 + Bf4
  Caro-K  seed=[e4]    depth=3  →  c6 + d5 + one more Black move
"""
from __future__ import annotations
import argparse
import chess.pgn

from .builder import build, count_nodes
from .openings import OPENINGS


def main(argv: list[str] | None = None) -> None:
    ap = argparse.ArgumentParser(
        prog="build-repertoire",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    ap.add_argument(
        "--opening", required=True, choices=sorted(OPENINGS),
        help="Opening to build",
    )
    ap.add_argument(
        "--depth", type=int, default=3,
        help="Total number of our moves to include (default: 3)",
    )
    ap.add_argument(
        "--opponent", type=int, default=3,
        help="Opponent responses per position (default: 3)",
    )
    ap.add_argument(
        "--ours", type=int, default=1,
        help="Our move alternatives per position (default: 1)",
    )
    ap.add_argument(
        "--output", default=None,
        help="Output PGN path (default: ChessCrush/ChessCrush/<stem>_repertoire.pgn)",
    )
    ap.add_argument(
        "--delay", type=float, default=0.4,
        help="Seconds between Lichess requests (default: 0.4)",
    )
    args = ap.parse_args(argv)

    opening = OPENINGS[args.opening]
    output  = args.output or (
        f"ChessCrush/ChessCrush/{opening.output_stem}_repertoire.pgn"
    )

    print(f"Building {opening.name}")
    print(f"  depth={args.depth}  opponent={args.opponent}  ours={args.ours}")
    print(f"  output={output}")
    print()

    game = build(
        opening,
        depth=args.depth,
        our_responses=args.ours,
        opponent_responses=args.opponent,
        delay=args.delay,
    )

    exporter = chess.pgn.StringExporter(headers=True, variations=True, comments=False)
    pgn_text = game.accept(exporter)

    with open(output, "w") as f:
        f.write(pgn_text + "\n")

    print()
    print(f"Nodes:  {count_nodes(game)}")
    print(f"Output: {output}")
    print()
    print(pgn_text[:600], "…" if len(pgn_text) > 600 else "")


if __name__ == "__main__":
    main()
