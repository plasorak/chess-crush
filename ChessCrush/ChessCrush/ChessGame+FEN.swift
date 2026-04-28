import Foundation

extension ChessGame {

    // Returns the current position as a FEN string.
    // Example starting position: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    var fen: String {
        [
            piecePlacement,
            activeColor,
            castlingField,
            enPassantField,
            "\(halfmoveClock)",
            "\(fullmoveNumber)"
        ].joined(separator: " ")
    }

    // MARK: - FEN fields

    // Field 1 — piece placement, rank 8 (row 0) down to rank 1 (row 7)
    private var piecePlacement: String {
        (0..<8).map { row in
            var rank = ""
            var empty = 0
            for col in 0..<8 {
                if let piece = board[row][col] {
                    if empty > 0 { rank += "\(empty)"; empty = 0 }
                    rank += fenChar(piece)
                } else {
                    empty += 1
                }
            }
            if empty > 0 { rank += "\(empty)" }
            return rank
        }
        .joined(separator: "/")
    }

    // Field 2 — side to move
    private var activeColor: String { currentPlayer == 1 ? "w" : "b" }

    // Field 3 — castling availability
    private var castlingField: String {
        var s = ""
        if castlingRights.whiteKingside  { s += "K" }
        if castlingRights.whiteQueenside { s += "Q" }
        if castlingRights.blackKingside  { s += "k" }
        if castlingRights.blackQueenside { s += "q" }
        return s.isEmpty ? "-" : s
    }

    // Field 4 — en passant target square in algebraic notation, or "-"
    // Our board: row 0 = rank 8, col 0 = file a
    private var enPassantField: String {
        guard let ep = enPassantTarget else { return "-" }
        let file = fileChar(col: ep.col)
        let rank = 8 - ep.row
        return "\(file)\(rank)"
    }

    // MARK: - Helpers

    private func fenChar(_ piece: ChessPiece) -> String {
        let c: String
        switch piece.type {
        case .king:   c = "K"
        case .queen:  c = "Q"
        case .rook:   c = "R"
        case .bishop: c = "B"
        case .knight: c = "N"
        case .pawn:   c = "P"
        }
        return piece.color == .white ? c : c.lowercased()
    }

    private func fileChar(col: Int) -> Character {
        Character(UnicodeScalar(Int(("a" as UnicodeScalar).value) + col)!)
    }
}
