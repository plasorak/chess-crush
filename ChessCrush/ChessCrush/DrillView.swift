import SwiftUI
import Combine

// MARK: - Data

struct DrillItem {
    let playedUCI: [String]      // moves to reach this position
    let correctMoves: [String]   // one or more acceptable UCI answers
}

// MARK: - Session

class DrillSession: ObservableObject {
    let drillColor: PieceColor
    let game = ChessGame()

    @Published var selectedPos: Position?
    @Published var availableMoves: [Position] = []
    @Published var feedback: Feedback = .prompt
    @Published var scoreCorrect = 0
    @Published var scoreTotal   = 0
    @Published var remaining    = 0
    @Published var isFinished   = false

    enum Feedback: Equatable {
        case prompt
        case correct(String)   // "✓ Nf3"
        case wrong             // wrong move played
        case revealed(String)  // answer shown on request
    }

    private var items: [DrillItem]
    private var cursor = 0
    private var current: DrillItem?
    private var gameSink: AnyCancellable?
    private var advanceTask: Task<Void, Never>?

    init(roots: [RepertoireNode], drillColor: PieceColor) {
        self.drillColor = drillColor
        items = DrillSession.collect(roots: roots, drillColor: drillColor).shuffled()
        remaining = items.count
        gameSink = game.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        loadNext()
    }

    // MARK: Tree traversal

    // Visits every position in the tree where `drillColor` must move and
    // returns one DrillItem per such position, listing all accepted answers.
    static func collect(roots: [RepertoireNode], drillColor: PieceColor) -> [DrillItem] {
        var items: [DrillItem] = []

        func visit(_ siblings: [RepertoireNode], played: [String]) {
            guard let first = siblings.first else { return }
            let isWhiteMove = first.isWhiteMove
            let isDrillTurn = (isWhiteMove && drillColor == .white)
                           || (!isWhiteMove && drillColor == .black)

            if isDrillTurn {
                items.append(DrillItem(
                    playedUCI: played,
                    correctMoves: siblings.map { $0.uci }
                ))
            }
            // Recurse: each sibling has its own continuation subtree
            for node in siblings {
                visit(node.children, played: played + [node.uci])
            }
        }

        visit(roots, played: [])
        return items
    }

    // MARK: Navigation

    func loadNext() {
        advanceTask?.cancel()
        advanceTask = nil
        guard cursor < items.count else { isFinished = true; return }

        current = items[cursor]
        cursor += 1
        remaining = items.count - cursor
        selectedPos = nil
        availableMoves = []
        feedback = .prompt

        game.resetBoard()
        for uci in current!.playedUCI { game.applyUCIMove(uci) }
    }

    // MARK: Tap handling

    func tap(at pos: Position) {
        guard feedback == .prompt else { return }

        if let sel = selectedPos {
            if availableMoves.contains(pos) {
                attemptMove(from: sel, to: pos)
            } else if game.board[pos.row][pos.col]?.color == drillColor {
                selectedPos = pos
                availableMoves = game.legalMoves(from: pos)
            } else {
                selectedPos = nil
                availableMoves = []
            }
        } else {
            guard game.board[pos.row][pos.col]?.color == drillColor else { return }
            selectedPos = pos
            availableMoves = game.legalMoves(from: pos)
        }
    }

    private func attemptMove(from: Position, to: Position) {
        let prefix = posAlg(from) + posAlg(to)
        selectedPos = nil
        availableMoves = []

        if let match = current?.correctMoves.first(where: { $0.hasPrefix(prefix) }) {
            scoreCorrect += 1
            scoreTotal   += 1
            game.applyUCIMove(match)
            feedback = .correct(current.flatMap { node in
                node.correctMoves.first(where: { $0.hasPrefix(prefix) })
            }.map { uciToSAN($0) } ?? "")
            scheduleAdvance(after: 0.9)
        } else {
            scoreTotal += 1
            feedback = .wrong
        }
    }

    // MARK: Show answer

    func reveal() {
        guard case .prompt = feedback, let item = current,
              let uci = item.correctMoves.first else { return }
        scoreTotal += 1
        game.applyUCIMove(uci)
        feedback = .revealed(uciToSAN(uci))
        scheduleAdvance(after: 1.5)
    }

    // MARK: Restart

    func restart() {
        advanceTask?.cancel()
        items = items.shuffled()
        cursor = 0
        remaining = items.count
        scoreCorrect = 0
        scoreTotal   = 0
        isFinished   = false
        loadNext()
    }

    // MARK: Helpers

    private func scheduleAdvance(after seconds: Double) {
        advanceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.loadNext()
        }
    }

    private func posAlg(_ p: Position) -> String {
        let files = "abcdefgh"
        let c = files[files.index(files.startIndex, offsetBy: p.col)]
        return "\(c)\(8 - p.row)"
    }

    // Very lightweight UCI → display string (e.g. "e2e4" → "e4").
    // Used only for feedback labels; SAN disambiguation is not needed here.
    private func uciToSAN(_ uci: String) -> String {
        guard uci.count >= 4 else { return uci }
        return String(uci.suffix(2))   // destination square as a rough label
    }
}

// MARK: - View

struct DrillView: View {
    @StateObject private var session: DrillSession

    init(roots: [RepertoireNode], drillColor: PieceColor) {
        _session = StateObject(wrappedValue: DrillSession(roots: roots, drillColor: drillColor))
    }

    var body: some View {
        VStack(spacing: 0) {
            scoreBar
                .padding(.vertical, 10)
                .padding(.horizontal)

            BoardGridView(
                board: session.game.board,
                isSelected: { session.selectedPos == $0 },
                isAvailable: { session.availableMoves.contains($0) },
                onTap: { session.tap(at: $0) }
            )
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal)
            .padding(.top, 8)

            feedbackArea
                .frame(minHeight: 60)
                .padding(.horizontal)
                .padding(.top, 12)

            if !session.isFinished {
                Button("Show Answer") { session.reveal() }
                    .buttonStyle(.bordered)
                    .disabled(session.feedback != .prompt)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }

            if session.isFinished { finishedOverlay }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }

    // MARK: Sub-views

    private var scoreBar: some View {
        HStack {
            Label("\(session.scoreCorrect)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Spacer()
            Text("\(session.remaining) left")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Label("\(session.scoreTotal - session.scoreCorrect)", systemImage: "xmark.circle.fill")
                .foregroundStyle(.red)
        }
        .font(.subheadline.monospacedDigit())
    }

    @ViewBuilder
    private var feedbackArea: some View {
        switch session.feedback {
        case .prompt:
            Text(session.drillColor == .white ? "Find the London move." : "Find your response.")
                .font(.headline)
                .foregroundStyle(.primary)
        case .correct(let sq):
            Label("Correct! (\(sq))", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.green)
        case .wrong:
            Label("Not in the repertoire — try again.", systemImage: "xmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.red)
        case .revealed(let sq):
            Label("The move was \(sq).", systemImage: "eye.fill")
                .font(.headline)
                .foregroundStyle(.orange)
        }
    }

    private var finishedOverlay: some View {
        VStack(spacing: 12) {
            Text("Round complete!")
                .font(.title2.bold())
            Text("\(session.scoreCorrect) / \(session.scoreTotal) correct")
                .foregroundStyle(.secondary)
            Button("Go Again") { session.restart() }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
