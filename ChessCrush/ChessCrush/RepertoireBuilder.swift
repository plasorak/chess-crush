import Foundation

// Builds an opening repertoire tree by combining a fixed sequence of White moves
// with the most popular Black responses from the Lichess master-game database.
//
// Tree structure (London, 3 white moves, 3 black responses per position):
//
//   d4  (White, predetermined)
//   ├── d5  (Black, Lichess #1)
//   │   └── Nf3  (White, predetermined)
//   │       ├── Nf6  (Black, Lichess #1)
//   │       │   └── Bf4  (White, predetermined)
//   │       │       ├── e6  (Black, Lichess #1)  ← leaf
//   │       │       └── ...
//   │       └── ...
//   ├── Nf6  (Black, Lichess #2)
//   │   └── Nf3  ...
//   └── ...
//
// Total API calls: 1 + N + N^2  (root + after d4 + after d4+Nf3)
// For N=3: 13 calls, well within Lichess's 3,000/day limit.

struct RepertoireBuilder {
    let explorer = LichessExplorer()

    // London System: White always plays these moves on moves 1, 2, 3.
    static let londonMoves: [(uci: String, san: String)] = [
        ("d2d4", "d4"),
        ("g1f3", "Nf3"),
        ("c1f4", "Bf4"),
    ]

    // Builds and saves the London repertoire.
    // - maxBlackResponses: how many of Black's most popular replies to include per position
    // Returns the finished Repertoire (also saved to disk as "London.json").
    func buildLondon(maxBlackResponses: Int = 3) async throws -> Repertoire {
        let roots = try await buildLevel(
            played: [],
            plyFromRoot: 0,
            whiteMoves: Self.londonMoves,
            maxBlackResponses: maxBlackResponses
        )
        let repertoire = Repertoire(name: "London", createdAt: Date(), roots: roots)
        try repertoire.save()
        return repertoire
    }

    // MARK: - Recursive tree construction

    // plyFromRoot is the number of half-moves already played.
    // Even ply → White to move  (use the next predetermined White move)
    // Odd ply  → Black to move  (fetch top N responses from Lichess)
    private func buildLevel(
        played: [String],           // UCI moves from the root so far
        plyFromRoot: Int,
        whiteMoves: [(uci: String, san: String)],
        maxBlackResponses: Int
    ) async throws -> [RepertoireNode] {

        let whiteIndex = plyFromRoot / 2

        if plyFromRoot % 2 == 0 {
            // White's turn — play the predetermined London move if one remains
            guard whiteIndex < whiteMoves.count else { return [] }
            let (uci, san) = whiteMoves[whiteIndex]

            let newPlayed = played + [uci]
            let game = ChessGame.from(uciMoves: newPlayed)

            let children = try await buildLevel(
                played: newPlayed,
                plyFromRoot: plyFromRoot + 1,
                whiteMoves: whiteMoves,
                maxBlackResponses: maxBlackResponses
            )

            return [RepertoireNode(
                uci: uci, san: san, fen: game.fen,
                isWhiteMove: true,
                masterWhiteWins: 0, masterDraws: 0, masterBlackWins: 0,
                children: children
            )]

        } else {
            // Black's turn — query Lichess for most popular responses
            let game = ChessGame.from(uciMoves: played)
            let lichessMoves = try await explorer.moves(fen: game.fen)
            let topMoves = Array(lichessMoves.prefix(maxBlackResponses))

            var nodes: [RepertoireNode] = []
            for lm in topMoves {
                let newPlayed = played + [lm.uci]
                let childGame = ChessGame.from(uciMoves: newPlayed)

                let children = try await buildLevel(
                    played: newPlayed,
                    plyFromRoot: plyFromRoot + 1,
                    whiteMoves: whiteMoves,
                    maxBlackResponses: maxBlackResponses
                )

                nodes.append(RepertoireNode(
                    uci: lm.uci, san: lm.san, fen: childGame.fen,
                    isWhiteMove: false,
                    masterWhiteWins: lm.white, masterDraws: lm.draws, masterBlackWins: lm.black,
                    children: children
                ))

                // Polite rate-limiting: Lichess asks for no more than ~1 req/300ms sustained.
                try await Task.sleep(nanoseconds: 300_000_000)
            }
            return nodes
        }
    }
}
