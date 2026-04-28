import SwiftUI

struct MenuView: View {
    @State private var roots: [RepertoireNode] = []
    @State private var loadError = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 40) {
                VStack(spacing: 8) {
                    Text("ChessCrush")
                        .font(.largeTitle.bold())
                    Text("Learn your openings")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 16) {
                    NavigationLink {
                        ChessBoardView()
                            .navigationTitle("Free Play")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("Free Play", systemImage: "person.2.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brown)

                    NavigationLink {
                        PracticeView(roots: roots)
                            .navigationTitle("London System")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("Practice London", systemImage: "graduationcap.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(roots.isEmpty)

                    if loadError {
                        Text("Could not load repertoire.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .task { loadRepertoire() }
        }
    }

    private func loadRepertoire() {
        guard let url = Bundle.main.url(forResource: "london_repertoire", withExtension: "pgn"),
              let pgn = try? String(contentsOf: url, encoding: .utf8) else {
            loadError = true
            return
        }
        roots = PGNParser.parse(pgn: pgn)
    }
}

#Preview { MenuView() }
