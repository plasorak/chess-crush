import SwiftUI

private let lightSquare  = Color(red: 0.93, green: 0.85, blue: 0.70)
private let darkSquare   = Color(red: 0.58, green: 0.40, blue: 0.24)
private let selectedTint = Color.yellow.opacity(0.55)

struct PieceView: View {
    let piece: ChessPiece

    var body: some View {
        Image(piece.assetName)
            .resizable()
            .scaledToFit()
            .padding(4)
            .shadow(color: .black.opacity(0.35), radius: 2, x: 1, y: 1)
    }
}

struct SquareView: View {
    let piece: ChessPiece?
    let isLight: Bool
    let isSelected: Bool
    let isAvailable: Bool
    let onTap: () -> Void

    var body: some View {
        ZStack {
            (isLight ? lightSquare : darkSquare)

            if isSelected { selectedTint }

            if let piece = piece {
                PieceView(piece: piece)
                if isAvailable {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.black.opacity(0.55), lineWidth: 3)
                }
            } else if isAvailable {
                Circle()
                    .fill(Color.black.opacity(0.22))
                    .padding(14)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
    }
}

struct PromotionPickerView: View {
    let color: PieceColor
    let onPick: (PieceType) -> Void

    private let choices: [PieceType] = [.queen, .rook, .bishop, .knight]

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Choose promotion")
                    .font(.headline)
                    .foregroundColor(.white)

                HStack(spacing: 12) {
                    ForEach(choices, id: \.self) { type in
                        Button {
                            onPick(type)
                        } label: {
                            let piece = ChessPiece(type: type, color: color)
                            Image(piece.assetName)
                                .resizable()
                                .scaledToFit()
                                .padding(8)
                                .frame(width: 72, height: 72)
                                .background(Color.white.opacity(0.9))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding(24)
            .background(Color(white: 0.15).opacity(0.95))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct CapturedPiecesView: View {
    let pieces: [ChessPiece]
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(pieces.indices, id: \.self) { i in
                        Text(pieces[i].symbol).font(.system(size: 20))
                    }
                    if pieces.isEmpty {
                        Text("—").foregroundColor(.secondary).font(.caption)
                    }
                }
            }
            .frame(height: 28)
        }
    }
}

struct ChessBoardView: View {
    @StateObject private var game = ChessGame()

    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                playerHeader(player: 2, isActive: game.currentPlayer == 2)
                    //.rotationEffect(.degrees(180))

                CapturedPiecesView(pieces: game.capturedByPlayer2, label: "Captured")
                    //.rotationEffect(.degrees(180))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                boardGrid
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal)

                CapturedPiecesView(pieces: game.capturedByPlayer1, label: "Captured")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                playerHeader(player: 1, isActive: game.currentPlayer == 1)

                Button("Reset") { game.resetBoard() }
                    .buttonStyle(.bordered)
                    .tint(.brown)
                    .padding(.bottom)
            }
            .background(Color(uiColor: .systemGroupedBackground))

            // Promotion picker appears as a full-screen overlay
            if let pending = game.promotionPending,
               let pawn = game.board[pending.row][pending.col] {
                PromotionPickerView(color: pawn.color) { game.promote(to: $0) }
            }
        }
    }

    private var boardGrid: some View {
        BoardGridView(
            board: game.board,
            isSelected: { game.isSelected($0) },
            isAvailable: { game.isAvailable($0) },
            onTap:       { game.tap(at: $0) }
        )
    }

    @ViewBuilder
    private func playerHeader(player: Int, isActive: Bool) -> some View {
        HStack {
            Circle()
                .fill(isActive ? Color.green : Color.gray.opacity(0.3))
                .frame(width: 12, height: 12)
            Text("Player \(player)")
                .font(.headline)
                .foregroundColor(isActive ? .primary : .secondary)
            if isActive {
                Text("← your turn").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal)
        .animation(.easeInOut(duration: 0.2), value: isActive)
    }
}

// Shared board grid used by ChessBoardView, PracticeView, and DrillView.
struct BoardGridView: View {
    let board: [[ChessPiece?]]
    let isSelected: (Position) -> Bool
    let isAvailable: (Position) -> Bool
    let onTap: (Position) -> Void

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let sq   = size / 8

            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { col in
                            let pos = Position(row: row, col: col)
                            SquareView(
                                piece: board[row][col],
                                isLight: (row + col) % 2 == 0,
                                isSelected: isSelected(pos),
                                isAvailable: isAvailable(pos)
                            ) { onTap(pos) }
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

#Preview { ChessBoardView() }
