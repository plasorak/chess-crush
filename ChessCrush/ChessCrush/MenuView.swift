import SwiftUI

struct MenuView: View {
    @State private var roots: [RepertoireNode] = []
    @State private var loadError = false

    var body: some View {
        NavigationStack {
            List {
                Section("Free Play") {
                    NavigationLink {
                        ChessBoardView()
                            .navigationTitle("Free Play")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("2 Players", systemImage: "person.2.fill")
                    }
                }

                Section("London System — Play") {
                    repertoireLink(title: "I play White", icon: "crown.fill") {
                        PracticeView(roots: roots, playerColor: .white)
                            .navigationTitle("London: Play White")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                    repertoireLink(title: "I play Black", icon: "shield.fill") {
                        PracticeView(roots: roots, playerColor: .black)
                            .navigationTitle("London: Play Black")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }

                Section("London System — Drill") {
                    repertoireLink(title: "Quiz as White", icon: "bolt.fill") {
                        DrillView(roots: roots, drillColor: .white)
                            .navigationTitle("Drill: White")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                    repertoireLink(title: "Quiz as Black", icon: "bolt.fill") {
                        DrillView(roots: roots, drillColor: .black)
                            .navigationTitle("Drill: Black")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }

                if loadError {
                    Section {
                        Label("Could not load repertoire file.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("ChessCrush")
            .task { loadRepertoire() }
        }
    }

    // Helper to build a NavigationLink that is disabled until the PGN is loaded.
    @ViewBuilder
    private func repertoireLink<D: View>(
        title: String,
        icon: String,
        @ViewBuilder destination: () -> D
    ) -> some View {
        NavigationLink(destination: destination) {
            Label(title, systemImage: icon)
        }
        .disabled(roots.isEmpty)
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
