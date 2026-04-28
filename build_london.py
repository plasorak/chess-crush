#!/usr/bin/env python3
"""
Convenience wrapper — builds the London System repertoire PGN.

    uv run build_london.py [--depth N] [--opponent N] [--ours N]

Equivalent to:
    uv run -m repertoire.cli --opening london [...]
"""
import sys
from repertoire.cli import main

if __name__ == "__main__":
    main(["--opening", "london", *sys.argv[1:]])
