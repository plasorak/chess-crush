"""
Opening definitions.  Add a new Opening here and register it in OPENINGS
to make it available via  build-repertoire --opening <key>.

Each Opening specifies:
  our_color   — which side the student is learning
  our_filter  — UCI whitelist: moves we are willing to play
  seed_moves  — forced opening sequence before the tree starts
                (our seed moves count toward --depth)
"""
from .builder import Opening

# ---------------------------------------------------------------------------
# London System  (White)
# ---------------------------------------------------------------------------
LONDON = Opening(
    name="London System",
    our_color="white",
    our_filter=frozenset({
        "d2d4",   # d4
        "g1f3",   # Nf3
        "c1f4",   # Bf4
        "e2e3",   # e3
        "f1d3",   # Bd3
        "c2c3",   # c3
        "b1d2",   # Nd2
        "h2h3",   # h3  (prevents ...Bg4)
        "e1g1",   # O-O
        "f1e2",   # Be2
        "d1e2",   # Qe2
        "f3e5",   # Ne5
        "f3h4",   # Nh4 (swap off ...Bf5)
        "a2a3",   # a3
        "g2g3",   # g3
        "d3c2",   # Bc2
        "d3e4",   # Be4
    }),
    seed_moves=["d2d4"],   # always opens 1. d4 (counts as 1 of our moves)
    output_stem="london",
)

# ---------------------------------------------------------------------------
# Caro-Kann Defence  (Black, vs 1. e4)
# ---------------------------------------------------------------------------
CARO_KANN = Opening(
    name="Caro-Kann Defence",
    our_color="black",
    our_filter=frozenset({
        "c7c6",   # 1...c6  — the defining move
        "d7d5",   # 2...d5
        "d5e4",   # ...dxe4
        "g8f6",   # ...Nf6
        "b8d7",   # ...Nd7  (Classical)
        "b8c6",   # ...Nc6
        "g7g6",   # ...g6   (Modern/Gurgenidze)
        "c8f5",   # ...Bf5  (Classical)
        "c8g4",   # ...Bg4
        "c8d7",   # ...Bd7
        "h7h6",   # ...h6
        "e7e6",   # ...e6   (Advance var.)
        "f8e7",   # ...Be7
        "f8d6",   # ...Bd6
        "f8b4",   # ...Bb4+
        "e8g8",   # ...O-O
        "c6c5",   # ...c5
        "a7a6",   # ...a6
        "b7b5",   # ...b5
        "d8c7",   # ...Qc7
        "d8b6",   # ...Qb6
        "g8e7",   # ...Ne7
        "e7e5",   # ...e5
    }),
    seed_moves=["e2e4"],   # answer to 1. e4 (not our move — doesn't consume depth)
    output_stem="caro_kann",
)

# ---------------------------------------------------------------------------
# Registry — register new openings here
# ---------------------------------------------------------------------------
OPENINGS: dict[str, Opening] = {
    "london":    LONDON,
    "caro-kann": CARO_KANN,
}
