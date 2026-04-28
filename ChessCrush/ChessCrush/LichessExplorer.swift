import Foundation

struct LichessMove: Codable {
    let uci: String   // e.g. "d7d5"
    let san: String   // e.g. "d5"
    let white: Int    // master game wins for White from this position
    let draws: Int
    let black: Int    // master game wins for Black from this position

    var total: Int { white + draws + black }
}

private struct LichessResponse: Codable {
    let moves: [LichessMove]
}

struct LichessExplorer {
    // Fetches master-game move statistics for a position given as a FEN string.
    // Returns moves sorted by frequency (most popular first), as Lichess does.
    func moves(fen: String) async throws -> [LichessMove] {
        var comps = URLComponents(string: "https://explorer.lichess.ovh/master")!
        comps.queryItems = [
            URLQueryItem(name: "fen",      value: fen),
            URLQueryItem(name: "moves",    value: "15"),
            URLQueryItem(name: "topGames", value: "0"),
        ]
        guard let url = comps.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        request.setValue("ChessCrush-iOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse {
            if http.statusCode == 429 {
                // Lichess asks us to wait 60 seconds when rate-limited.
                try await Task.sleep(nanoseconds: 60_000_000_000)
                return try await moves(fen: fen)
            }
            guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        }

        return try JSONDecoder().decode(LichessResponse.self, from: data).moves
    }
}
