import Foundation

struct PGNParser {
    static func parse(pgn: String) -> [RepertoireNode] {
        let tokens = tokenize(pgn)
        var state = ParseState(tokens: tokens)
        return parseNextMoves(playedUCI: [], state: &state)
    }
}

// MARK: - Tokens

private enum PGNToken {
    case move(String)
    case openParen
    case closeParen
    case result
}

private struct ParseState {
    let tokens: [PGNToken]
    var index: Int = 0

    func peek() -> PGNToken? { index < tokens.count ? tokens[index] : nil }
    mutating func consume() { if index < tokens.count { index += 1 } }
}

// MARK: - Tokenizer

private func tokenize(_ pgn: String) -> [PGNToken] {
    let body = pgn.components(separatedBy: "\n")
        .filter { !$0.hasPrefix("[") }
        .joined(separator: " ")

    var tokens: [PGNToken] = []
    var current = ""

    func flush() {
        guard !current.isEmpty else { return }
        let w = current; current = ""
        switch w {
        case "*", "1-0", "0-1", "1/2-1/2": tokens.append(.result)
        default:
            if w.last == "." { return }   // move number like "1." or "1..."
            tokens.append(.move(w))
        }
    }

    for ch in body {
        if ch == "("      { flush(); tokens.append(.openParen) }
        else if ch == ")" { flush(); tokens.append(.closeParen) }
        else if ch.isWhitespace { flush() }
        else { current.append(ch) }
    }
    flush()
    return tokens
}

// MARK: - Recursive parser

// Returns the possible moves from the position reached by playedUCI.
// result[0] = mainline move (with its continuation in children),
// result[1...] = alternatives collected from ( ) blocks that follow.
private func parseNextMoves(playedUCI: [String], state: inout ParseState) -> [RepertoireNode] {
    guard case .move(let san)? = state.peek() else { return [] }
    state.consume()

    let game = ChessGame.from(uciMoves: playedUCI)
    guard let uci = sanToUCI(san, game: game) else { return [] }

    let newPlayed = playedUCI + [uci]
    let newGame   = ChessGame.from(uciMoves: newPlayed)

    // Collect sibling alternatives: ( ) blocks immediately following this move
    // each represents an alternative to this move from the same parent position
    var alternatives: [RepertoireNode] = []
    while case .openParen? = state.peek() {
        state.consume()
        let altNodes = parseNextMoves(playedUCI: playedUCI, state: &state)
        alternatives.append(contentsOf: altNodes)
        if case .closeParen? = state.peek() { state.consume() }
    }

    // Parse the mainline continuation after this move
    let children = parseNextMoves(playedUCI: newPlayed, state: &state)

    let node = RepertoireNode(
        uci: uci, san: san, fen: newGame.fen,
        isWhiteMove: game.currentPlayer == 1,
        masterWhiteWins: 0, masterDraws: 0, masterBlackWins: 0,
        children: children
    )
    return [node] + alternatives
}

// MARK: - SAN → UCI

private let fileIndex: [Character: Int] = ["a":0,"b":1,"c":2,"d":3,"e":4,"f":5,"g":6,"h":7]

private func algToPos(_ s: String) -> Position? {
    let chars = Array(s)
    guard chars.count == 2,
          let col  = fileIndex[chars[0]],
          let rank = chars[1].wholeNumberValue,
          (1...8).contains(rank) else { return nil }
    return Position(row: 8 - rank, col: col)
}

private func posToAlg(_ p: Position) -> String {
    let files = "abcdefgh"
    let c = files[files.index(files.startIndex, offsetBy: p.col)]
    return "\(c)\(8 - p.row)"
}

private func sanToUCI(_ san: String, game: ChessGame) -> String? {
    let color: PieceColor = game.currentPlayer == 1 ? .white : .black
    var s = san
        .replacingOccurrences(of: "+", with: "")
        .replacingOccurrences(of: "#", with: "")

    // Castling
    if s == "O-O-O" || s == "0-0-0" { return color == .white ? "e1c1" : "e8c8" }
    if s == "O-O"   || s == "0-0"   { return color == .white ? "e1g1" : "e8g8" }

    // Promotion suffix (=Q, =R, …)
    var promotionStr = ""
    if let eqIdx = s.firstIndex(of: "=") {
        promotionStr = String(s[s.index(after: eqIdx)]).lowercased()
        s = String(s[..<eqIdx])
    }

    s = s.replacingOccurrences(of: "x", with: "")

    // Piece type (uppercase prefix) or pawn (no prefix)
    var pieceType: PieceType = .pawn
    if let first = s.first, first.isUppercase {
        switch first {
        case "N": pieceType = .knight
        case "B": pieceType = .bishop
        case "R": pieceType = .rook
        case "Q": pieceType = .queen
        case "K": pieceType = .king
        default: break
        }
        s = String(s.dropFirst())
    }

    guard s.count >= 2 else { return nil }
    let destStr  = String(s.suffix(2))
    let disambig = String(s.dropLast(2))
    guard let toPos = algToPos(destStr) else { return nil }

    // Find all legal moves of the right piece type to the destination
    var candidates: [(from: Position, to: Position)] = []
    for row in 0..<8 {
        for col in 0..<8 {
            let pos = Position(row: row, col: col)
            guard let piece = game.board[row][col],
                  piece.color == color,
                  piece.type == pieceType else { continue }
            if game.legalMoves(from: pos).contains(toPos) {
                candidates.append((from: pos, to: toPos))
            }
        }
    }

    // Apply disambiguation if present
    switch disambig.count {
    case 1:
        let d = disambig.first!
        if let file = fileIndex[d] {
            candidates = candidates.filter { $0.from.col == file }
        } else if let rank = d.wholeNumberValue {
            candidates = candidates.filter { $0.from.row == 8 - rank }
        }
    case 2:
        if let fromPos = algToPos(disambig) {
            candidates = candidates.filter { $0.from == fromPos }
        }
    default: break
    }

    guard candidates.count == 1 else { return nil }
    return posToAlg(candidates[0].from) + posToAlg(candidates[0].to) + promotionStr
}
