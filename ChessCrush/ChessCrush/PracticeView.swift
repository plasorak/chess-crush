import SwiftUI
import Combine

// MARK: - Session model

class PracticeSession: ObservableObject {
    let game = ChessGame()
    @Published var currentNodes: [RepertoireNode]
    @Published var selectedPos: Position?
    @Published var availableMoves: [Position] = []
    @Published var feedback = "Your move (White)"
    @Published var isComplete = false
    @Published var isAutoPlaying = false

    private let roots: [RepertoireNode]
    private var gameSink: AnyCancellable?
    private var autoPlayTask: Task<Void, Never>?

    init(roots: [RepertoireNode]) {
        self.roots = roots
        self.currentNodes = roots
        gameSink = game.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    var isUserTurn: Bool { currentNodes.first?.isWhiteMove == true && !isAutoPlaying && !isComplete }

    // MARK: Tap handling

    func tap(at pos: Position) {
        guard isUserTurn else { return }

        if let sel = selectedPos {
            if availableMoves.contains(pos) {
                attemptMove(from: sel, to: pos)
            } else if game.board[pos.row][pos.col]?.color == .white {
                selectedPos = pos
                availableMoves = game.legalMoves(from: pos)
            } else {
                selectedPos = nil
                availableMoves = []
            }
        } else {
            guard game.board[pos.row][pos.col]?.color == .white else { return }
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

        if currentNodes.first?.isWhiteMove == false {
            autoPlayBlack()
        } else {
            feedback = "Your move (White)"
        }
    }

    private func autoPlayBlack() {
        isAutoPlaying = true
        guard let black = currentNodes.randomElement() else { isAutoPlaying = false; return }
        feedback = "Black is thinking…"

        autoPlayTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }

            self.game.applyUCIMove(black.uci)
            self.currentNodes = black.children
            self.isAutoPlaying = false

            if self.currentNodes.isEmpty {
                self.isComplete = true
                self.feedback = "Line complete! Well done!"
            } else {
                self.feedback = "Black played \(black.san). Your move."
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
        feedback = "Your move (White)"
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

    init(roots: [RepertoireNode]) {
        _session = StateObject(wrappedValue: PracticeSession(roots: roots))
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(session.feedback)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .frame(minHeight: 44)

            boardGrid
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

    private var boardGrid: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let sq   = size / 8

            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { col in
                            let pos = Position(row: row, col: col)
                            SquareView(
                                piece: session.game.board[row][col],
                                isLight: (row + col) % 2 == 0,
                                isSelected: session.selectedPos == pos,
                                isAvailable: session.availableMoves.contains(pos)
                            ) { session.tap(at: pos) }
                            .frame(width: sq, height: sq)
                        }
                    }
                }
            }
            .frame(width: size, height: size)
            .border(Color.brown.opacity(0.8), width: 2)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

#Preview {
    PracticeView(roots: [])
        .navigationTitle("London System")
}
