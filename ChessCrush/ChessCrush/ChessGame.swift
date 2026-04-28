import Foundation

enum PieceType: String, CaseIterable {
    case king, queen, rook, bishop, knight, pawn
}

enum PieceColor {
    case white, black
    var opponent: PieceColor { self == .white ? .black : .white }
}

struct ChessPiece {
    let type: PieceType
    let color: PieceColor

    // Asset catalog name matching the downloaded CBurnett SVGs (e.g. "wK", "bP")
    var assetName: String {
        let c = color == .white ? "w" : "b"
        let p: String
        switch type {
        case .king:   p = "K"
        case .queen:  p = "Q"
        case .rook:   p = "R"
        case .bishop: p = "B"
        case .knight: p = "N"
        case .pawn:   p = "P"
        }
        return "\(c)\(p)"
    }

    // Kept for FEN generation and promotion picker labels
    var symbol: String {
        switch (color, type) {
        case (.white, .king):   return "♔"
        case (.white, .queen):  return "♕"
        case (.white, .rook):   return "♖"
        case (.white, .bishop): return "♗"
        case (.white, .knight): return "♘"
        case (.white, .pawn):   return "♙"
        case (.black, .king):   return "♚"
        case (.black, .queen):  return "♛"
        case (.black, .rook):   return "♜"
        case (.black, .bishop): return "♝"
        case (.black, .knight): return "♞"
        case (.black, .pawn):   return "♟"
        }
    }
}

struct Position: Equatable, Hashable {
    let row: Int
    let col: Int
    func isValid() -> Bool { row >= 0 && row < 8 && col >= 0 && col < 8 }
}

// Tracks which king/rook pairs may still castle.
// Rights are revoked when the relevant king or rook moves, or when a rook is captured.
struct CastlingRights {
    var whiteKingside  = true
    var whiteQueenside = true
    var blackKingside  = true
    var blackQueenside = true

    mutating func revokeAll(for color: PieceColor) {
        if color == .white { whiteKingside = false;  whiteQueenside = false }
        else               { blackKingside = false;  blackQueenside = false }
    }
    mutating func revokeKingside(for color: PieceColor)  { color == .white ? (whiteKingside  = false) : (blackKingside  = false) }
    mutating func revokeQueenside(for color: PieceColor) { color == .white ? (whiteQueenside = false) : (blackQueenside = false) }

    func kingside(for color: PieceColor)  -> Bool { color == .white ? whiteKingside  : blackKingside  }
    func queenside(for color: PieceColor) -> Bool { color == .white ? whiteQueenside : blackQueenside }
}

class ChessGame: ObservableObject {
    @Published var board: [[ChessPiece?]] = Array(repeating: Array(repeating: nil, count: 8), count: 8)
    @Published var selected: Position?          = nil
    @Published var availableMoves: Set<Position> = []
    @Published var currentPlayer: Int           = 1
    @Published var capturedByPlayer1: [ChessPiece] = []
    @Published var capturedByPlayer2: [ChessPiece] = []
    // Set to the square a pawn may capture en passant this turn.
    @Published var enPassantTarget: Position?   = nil
    // Set to the square awaiting a promotion choice; input is blocked until resolved.
    @Published var promotionPending: Position?  = nil

    // Internal (not private) so the FEN extension in its own file can read them.
    var castlingRights = CastlingRights()
    // Counts half-moves since the last pawn move or capture (50-move rule clock).
    private(set) var halfmoveClock  = 0
    // Starts at 1, increments after every Black move.
    private(set) var fullmoveNumber = 1

    init() { resetBoard() }

    func resetBoard() {
        board = Array(repeating: Array(repeating: nil, count: 8), count: 8)
        capturedByPlayer1 = []; capturedByPlayer2 = []
        currentPlayer = 1
        selected = nil; availableMoves = []
        enPassantTarget = nil; promotionPending = nil
        castlingRights  = CastlingRights()
        halfmoveClock   = 0
        fullmoveNumber  = 1

        let backRow: [PieceType] = [.rook, .knight, .bishop, .queen, .king, .bishop, .knight, .rook]
        for col in 0..<8 {
            board[0][col] = ChessPiece(type: backRow[col], color: .black)
            board[1][col] = ChessPiece(type: .pawn,        color: .black)
            board[6][col] = ChessPiece(type: .pawn,        color: .white)
            board[7][col] = ChessPiece(type: backRow[col], color: .white)
        }
    }

    // MARK: - Public interface

    func tap(at pos: Position) {
        guard promotionPending == nil else { return }

        if let from = selected {
            if from == pos { deselect(); return }

            if availableMoves.contains(pos) {
                executeMove(from: from, to: pos)
            } else if ownsPiece(at: pos) {
                selected = pos
                availableMoves = Set(legalMoves(from: pos))
            } else {
                deselect()
            }
        } else {
            if ownsPiece(at: pos) {
                selected = pos
                availableMoves = Set(legalMoves(from: pos))
            }
        }
    }

    // Called by the UI once the player picks a promotion piece.
    func promote(to type: PieceType) {
        guard let pos = promotionPending,
              let pawn = board[pos.row][pos.col] else { return }
        board[pos.row][pos.col] = ChessPiece(type: type, color: pawn.color)
        promotionPending = nil
        advanceTurn()
    }

    func isSelected(_ pos: Position)  -> Bool { selected == pos }
    func isAvailable(_ pos: Position) -> Bool { availableMoves.contains(pos) }

    private func ownsPiece(at pos: Position) -> Bool {
        guard let piece = board[pos.row][pos.col] else { return false }
        return piece.color == (currentPlayer == 1 ? .white : .black)
    }

    // MARK: - Move execution

    func executeMove(from: Position, to: Position) {
        let piece = board[from.row][from.col]!
        var didCapture = false

        // --- En passant capture: remove the pawn that sits on the same rank as
        //     the capturing pawn, not on the destination square.
        if piece.type == .pawn, let ep = enPassantTarget, to == ep {
            capture(at: Position(row: from.row, col: to.col))
            didCapture = true
        }

        // --- Regular capture (may also revoke opponent castling rights)
        if board[to.row][to.col] != nil {
            revokeRightsIfRookCaptured(at: to)
            capture(at: to)
            didCapture = true
        }

        // Place piece
        board[to.row][to.col]   = board[from.row][from.col]
        board[from.row][from.col] = nil

        // --- Castling: slide the rook across the king
        if piece.type == .king && abs(to.col - from.col) == 2 {
            let row = from.row
            if to.col == 6 { board[row][5] = board[row][7]; board[row][7] = nil }
            else            { board[row][3] = board[row][0]; board[row][0] = nil }
        }

        // --- Update castling rights
        if piece.type == .king {
            castlingRights.revokeAll(for: piece.color)
        } else if piece.type == .rook {
            switch from {
            case Position(row: 0, col: 0): castlingRights.revokeQueenside(for: .black)
            case Position(row: 0, col: 7): castlingRights.revokeKingside(for: .black)
            case Position(row: 7, col: 0): castlingRights.revokeQueenside(for: .white)
            case Position(row: 7, col: 7): castlingRights.revokeKingside(for: .white)
            default: break
            }
        }

        // --- En passant target for next turn
        if piece.type == .pawn && abs(to.row - from.row) == 2 {
            enPassantTarget = Position(row: (from.row + to.row) / 2, col: from.col)
        } else {
            enPassantTarget = nil
        }

        // --- Halfmove clock: reset on pawn move or capture, otherwise increment
        if piece.type == .pawn || didCapture { halfmoveClock = 0 } else { halfmoveClock += 1 }

        deselect()

        // --- Promotion: pause turn switch until the player chooses a piece
        if piece.type == .pawn && (to.row == 0 || to.row == 7) {
            promotionPending = to
        } else {
            advanceTurn()
        }
    }

    // Switches the active player and increments the fullmove counter after Black moves.
    private func advanceTurn() {
        currentPlayer = currentPlayer == 1 ? 2 : 1
        if currentPlayer == 1 { fullmoveNumber += 1 }  // Black just finished moving
    }

    private func capture(at pos: Position) {
        guard let piece = board[pos.row][pos.col] else { return }
        if currentPlayer == 1 { capturedByPlayer1.append(piece) }
        else                  { capturedByPlayer2.append(piece) }
        board[pos.row][pos.col] = nil
    }

    private func revokeRightsIfRookCaptured(at pos: Position) {
        guard let p = board[pos.row][pos.col], p.type == .rook else { return }
        switch pos {
        case Position(row: 0, col: 0): castlingRights.revokeQueenside(for: .black)
        case Position(row: 0, col: 7): castlingRights.revokeKingside(for: .black)
        case Position(row: 7, col: 0): castlingRights.revokeQueenside(for: .white)
        case Position(row: 7, col: 7): castlingRights.revokeKingside(for: .white)
        default: break
        }
    }

    private func deselect() { selected = nil; availableMoves = [] }

    // MARK: - Move generation

    // Internal (not private) so ChessGame+UCIMove.swift can call them.
    func legalMoves(from pos: Position) -> [Position] {
        guard let piece = board[pos.row][pos.col] else { return [] }
        let candidates: [Position]
        switch piece.type {
        case .pawn:   candidates = pawnMoves(from: pos, piece: piece)
        case .rook:   candidates = slidingMoves(from: pos, piece: piece, dirs: [(0,1),(0,-1),(1,0),(-1,0)])
        case .bishop: candidates = slidingMoves(from: pos, piece: piece, dirs: [(1,1),(1,-1),(-1,1),(-1,-1)])
        case .queen:  candidates = slidingMoves(from: pos, piece: piece, dirs: [(0,1),(0,-1),(1,0),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)])
        case .knight: candidates = knightMoves(from: pos, piece: piece)
        case .king:   candidates = kingMoves(from: pos, piece: piece)
        }
        return candidates.filter { !wouldLeaveKingInCheck(from: pos, to: $0, color: piece.color) }
    }

    // Simulate the move (including en-passant removal and castling rook slide)
    // then check whether our own king is attacked on the resulting board.
    private func wouldLeaveKingInCheck(from: Position, to: Position, color: PieceColor) -> Bool {
        var s = board
        let piece = s[from.row][from.col]
        s[to.row][to.col]   = piece
        s[from.row][from.col] = nil

        if let p = piece {
            // En passant: also remove the captured pawn
            if p.type == .pawn, let ep = enPassantTarget, to == ep {
                s[from.row][to.col] = nil
            }
            // Castling: also slide the rook
            if p.type == .king && abs(to.col - from.col) == 2 {
                let row = from.row
                if to.col == 6 { s[row][5] = s[row][7]; s[row][7] = nil }
                else            { s[row][3] = s[row][0]; s[row][0] = nil }
            }
        }

        for r in 0..<8 {
            for c in 0..<8 {
                if let p = s[r][c], p.color == color, p.type == .king {
                    return isSquareAttacked(Position(row: r, col: c), by: color.opponent, on: s)
                }
            }
        }
        return false
    }

    // MARK: - Piece-specific candidate generators

    private func pawnMoves(from pos: Position, piece: ChessPiece) -> [Position] {
        var moves: [Position] = []
        let dir      = piece.color == .white ? -1 : 1
        let startRow = piece.color == .white ?  6 : 1

        // Forward one
        let one = Position(row: pos.row + dir, col: pos.col)
        if one.isValid() && board[one.row][one.col] == nil {
            moves.append(one)
            // Forward two from starting rank
            if pos.row == startRow {
                let two = Position(row: pos.row + 2 * dir, col: pos.col)
                if board[two.row][two.col] == nil { moves.append(two) }
            }
        }

        // Diagonal captures (including en passant)
        for dc in [-1, 1] {
            let diag = Position(row: pos.row + dir, col: pos.col + dc)
            guard diag.isValid() else { continue }
            if let target = board[diag.row][diag.col], target.color == piece.color.opponent {
                moves.append(diag)
            } else if diag == enPassantTarget {
                moves.append(diag)
            }
        }
        return moves
    }

    private func slidingMoves(from pos: Position, piece: ChessPiece, dirs: [(Int, Int)]) -> [Position] {
        var moves: [Position] = []
        for (dr, dc) in dirs {
            var r = pos.row + dr, c = pos.col + dc
            while r >= 0 && r < 8 && c >= 0 && c < 8 {
                let dest = Position(row: r, col: c)
                if let occupant = board[r][c] {
                    if occupant.color == piece.color.opponent { moves.append(dest) }
                    break
                }
                moves.append(dest)
                r += dr; c += dc
            }
        }
        return moves
    }

    private func knightMoves(from pos: Position, piece: ChessPiece) -> [Position] {
        [(-2,-1),(-2,1),(-1,-2),(-1,2),(1,-2),(1,2),(2,-1),(2,1)].compactMap { (dr, dc) in
            let dest = Position(row: pos.row + dr, col: pos.col + dc)
            guard dest.isValid() else { return nil }
            if let occ = board[dest.row][dest.col], occ.color == piece.color { return nil }
            return dest
        }
    }

    private func kingMoves(from pos: Position, piece: ChessPiece) -> [Position] {
        var moves: [Position] = []
        for (dr, dc) in [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)] {
            let dest = Position(row: pos.row + dr, col: pos.col + dc)
            guard dest.isValid() else { continue }
            if let occ = board[dest.row][dest.col], occ.color == piece.color { continue }
            // King may not step onto an attacked square.
            // ignoringPieceAt:pos keeps the king's own square transparent for sliding rays —
            // otherwise a rook behind the king would appear blocked and allow illegal flight.
            if isSquareAttacked(dest, by: piece.color.opponent, on: board, ignoringPieceAt: pos) { continue }
            moves.append(dest)
        }

        // --- Castling
        let row = piece.color == .white ? 7 : 0
        // The king must not currently be in check to castle.
        let notInCheck = !isSquareAttacked(pos, by: piece.color.opponent, on: board)

        if notInCheck && castlingRights.kingside(for: piece.color) {
            // f- and g-files must be empty; king must not pass through f-file under attack
            if board[row][5] == nil && board[row][6] == nil &&
               !isSquareAttacked(Position(row: row, col: 5), by: piece.color.opponent, on: board) {
                moves.append(Position(row: row, col: 6))
            }
        }

        if notInCheck && castlingRights.queenside(for: piece.color) {
            // b-, c-, d-files must be empty; king must not pass through d-file under attack
            if board[row][1] == nil && board[row][2] == nil && board[row][3] == nil &&
               !isSquareAttacked(Position(row: row, col: 3), by: piece.color.opponent, on: board) {
                moves.append(Position(row: row, col: 2))
            }
        }

        return moves
    }

    // MARK: - Attack detection

    // Returns true if any piece of `color` attacks `pos` on board `b`.
    // Squares equal to `ignore` are treated as empty so sliding rays pass through
    // the king's origin when checking its destination.
    private func isSquareAttacked(_ pos: Position, by color: PieceColor, on b: [[ChessPiece?]], ignoringPieceAt ignore: Position? = nil) -> Bool {
        // Pawns attack diagonally in their forward direction
        let pawnRow = color == .white ? pos.row + 1 : pos.row - 1
        for dc in [-1, 1] {
            let p = Position(row: pawnRow, col: pos.col + dc)
            if p.isValid(), p != ignore, let pc = b[p.row][p.col], pc.color == color, pc.type == .pawn { return true }
        }

        // Knights
        for (dr, dc) in [(-2,-1),(-2,1),(-1,-2),(-1,2),(1,-2),(1,2),(2,-1),(2,1)] {
            let p = Position(row: pos.row + dr, col: pos.col + dc)
            if p.isValid(), p != ignore, let pc = b[p.row][p.col], pc.color == color, pc.type == .knight { return true }
        }

        // Rook / Queen (straight rays)
        for (dr, dc) in [(0,1),(0,-1),(1,0),(-1,0)] {
            var r = pos.row + dr, c = pos.col + dc
            while r >= 0 && r < 8 && c >= 0 && c < 8 {
                let p = Position(row: r, col: c)
                if p != ignore {
                    if let pc = b[r][c] {
                        if pc.color == color && (pc.type == .rook || pc.type == .queen) { return true }
                        break
                    }
                }
                r += dr; c += dc
            }
        }

        // Bishop / Queen (diagonal rays)
        for (dr, dc) in [(1,1),(1,-1),(-1,1),(-1,-1)] {
            var r = pos.row + dr, c = pos.col + dc
            while r >= 0 && r < 8 && c >= 0 && c < 8 {
                let p = Position(row: r, col: c)
                if p != ignore {
                    if let pc = b[r][c] {
                        if pc.color == color && (pc.type == .bishop || pc.type == .queen) { return true }
                        break
                    }
                }
                r += dr; c += dc
            }
        }

        // King (prevents adjacent kings)
        for (dr, dc) in [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)] {
            let p = Position(row: pos.row + dr, col: pos.col + dc)
            if p.isValid(), p != ignore, let pc = b[p.row][p.col], pc.color == color, pc.type == .king { return true }
        }

        return false
    }
}
