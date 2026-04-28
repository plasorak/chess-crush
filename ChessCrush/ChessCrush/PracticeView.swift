import SwiftUI
import Combine

// MARK: - Session model

class PracticeSession: ObservableObject {
    let playerColor: PieceColor
    let game = ChessGame()
    @Published var currentNodes: [RepertoireNode]
    @Published var selectedPos: Position?
    @Published var availableMoves: [Position] = []
    @Published var feedback = ""
    @Published var isComplete = false
    @Published var isAutoPlaying = false

    private let roots: [RepertoireNode]
    private var gameSink: AnyCancellable?
    private var autoPlayTask: Task<Void, Never>?

    init(roots: [RepertoireNode], playerColor: PieceColor) {
        self.playerColor = playerColor
        self.roots = roots
        self.currentNodes = roots
        gameSink = game.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        // If the user plays Black, the computer (White) opens first.
        if playerColor == .black && currentNodes.first?.isWhiteMove == true {
            autoPlayComputer()
        } else {
            feedback = "Your move (\(playerColor == .white ? "White" : "Black"))"
        }
    }

    // MARK: Turn logic

    var isUserTurn: Bool {
        guard let first = currentNodes.first else { return false }
        let nodeIsWhite = first.isWhiteMove
        let userIsWhite = playerColor == .white
        return nodeIsWhite == userIsWhite && !isAutoPlaying && !isComplete
    }

    // MARK: Tap handling

    func tap(at pos: Position) {
        guard isUserTurn else { return }
        let userColor = playerColor

        if let sel = selectedPos {
            if availableMoves.contains(pos) {
                attemptMove(from: sel, to: pos)
            } else if game.board[pos.row][pos.col]?.color == userColor {
                selectedPos = pos
                availableMoves = game.legalMoves(from: pos)
            } else {
                selectedPos = nil
                availableMoves = []
            }
        } else {
            guard game.board[pos.row][pos.col]?.color == userColor else { return }
            selectedPos = pos
            availableMoves = game.legalMoves(from: pos)
        }
    }

    // MARK: Move logic

    private func attemptMove(from: Position, to: Position) {
        let prefix = posAlg(from) + posAlg(to)
        guard let match = currentNodes.first(where: { $0.uci.hasPrefix(prefix) }) else {
            feedback = "Not in the London! Try another move."
            selectedPos = nil
            availableMoves = []
            return
        }

        game.applyUCIMove(match.uci)
        selectedPos = nil
        availableMoves = []
        currentNodes = match.children

        if currentNodes.isEmpty {
            isComplete = true
            feedback = "Line complete! Well done!"
            return
        }

        let nextIsWhite = currentNodes.first?.isWhiteMove ?? false
        let userIsWhite = playerColor == .white
        if nextIsWhite != userIsWhite {
            autoPlayComputer()
        } else {
            feedback = "Your move (\(playerColor == .white ? "White" : "Black"))"
        }
    }

    private func autoPlayComputer() {
        isAutoPlaying = true
        guard let move = currentNodes.randomElement() else { isAutoPlaying = false; return }
        let computerName = playerColor == .white ? "Black" : "White"
        feedback = "\(computerName) is thinking…"

        autoPlayTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }

            self.game.applyUCIMove(move.uci)
            self.currentNodes = move.children
            self.isAutoPlaying = false

            if self.currentNodes.isEmpty {
                self.isComplete = true
                self.feedback = "Line complete! Well done!"
            } else {
                self.feedback = "\(computerName) played \(move.san). Your move."
            }
        }
    }

    // MARK: Reset

    func reset() {
        autoPlayTask?.cancel()
        autoPlayTask = nil
        game.resetBoard()
        currentNodes = roots
        selectedPos = nil
        availableMoves = []
        isComplete = false
        isAutoPlaying = false

        if playerColor == .black && currentNodes.first?.isWhiteMove == true {
            autoPlayComputer()
        } else {
            feedback = "Your move (\(playerColor == .white ? "White" : "Black"))"
        }
    }

    private func posAlg(_ p: Position) -> String {
        let files = "abcdefgh"
        let c = files[files.index(files.startIndex, offsetBy: p.col)]
        return "\(c)\(8 - p.row)"
    }
}

// MARK: - View

struct PracticeView: View {
    @StateObject private var session: PracticeSession

    init(roots: [RepertoireNode], playerColor: PieceColor) {
        _session = StateObject(wrappedValue: PracticeSession(roots: roots, playerColor: playerColor))
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(session.feedback)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .frame(minHeight: 44)

            BoardGridView(
                board: session.game.board,
                isSelected: { session.selectedPos == $0 },
                isAvailable: { session.availableMoves.contains($0) },
                onTap: { session.tap(at: $0) }
            )
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal)

            if session.isComplete {
                Button("Play Again") { session.reset() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Restart") { session.reset() }
                    .buttonStyle(.bordered)
                    .tint(.brown)
            }
        }
        .padding(.vertical)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}
