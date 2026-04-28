import Foundation

extension ChessGame {

    // Creates a fresh game and replays the given UCI move sequence from the start.
    static func from(uciMoves: [String]) -> ChessGame {
        let game = ChessGame()
        for move in uciMoves { game.applyUCIMove(move) }
        return game
    }

    // Applies one UCI move (e.g. "d2d4", "e7e8q"). Returns false if illegal.
    @discardableResult
    func applyUCIMove(_ uci: String) -> Bool {
        guard let (from, to, promo) = parseUCI(uci) else { return false }
        guard legalMoves(from: from).contains(to) else { return false }
        executeMove(from: from, to: to)
        if promotionPending != nil { promote(to: promo ?? .queen) }
        return true
    }

    // MARK: - UCI parsing

    // "d2d4"   → (row:6,col:3) → (row:4,col:3), no promotion
    // "e7e8q"  → promotion to queen
    private func parseUCI(_ uci: String) -> (Position, Position, PieceType?)? {
        let chars = Array(uci)
        guard chars.count >= 4 else { return nil }
        let aVal = Int(("a" as Unicode.Scalar).value)

        guard let f0 = chars[0].asciiValue, let f1 = chars[1].wholeNumberValue,
              let t0 = chars[2].asciiValue, let t1 = chars[3].wholeNumberValue else { return nil }

        let from = Position(row: 8 - f1, col: Int(f0) - aVal)
        let to   = Position(row: 8 - t1, col: Int(t0) - aVal)
        guard from.isValid(), to.isValid() else { return nil }

        var promo: PieceType?
        if chars.count >= 5 {
            switch chars[4] {
            case "q": promo = .queen
            case "r": promo = .rook
            case "b": promo = .bishop
            case "n": promo = .knight
            default: break
            }
        }
        return (from, to, promo)
    }
}
