import Foundation

// A single node in the opening tree.
// White nodes are the moves we are learning; black nodes are the opponent's responses.
struct RepertoireNode: Codable, Identifiable {
    var id = UUID()
    let uci: String           // Move that led to this node, e.g. "d2d4"
    let san: String           // Human-readable, e.g. "d4"
    let fen: String           // Board position AFTER this move
    let isWhiteMove: Bool
    let masterWhiteWins: Int  // Lichess master-game statistics
    let masterDraws: Int
    let masterBlackWins: Int
    var children: [RepertoireNode]

    var masterTotal: Int { masterWhiteWins + masterDraws + masterBlackWins }

    // White win-rate in master games that passed through this move.
    var whiteWinRate: Double {
        guard masterTotal > 0 else { return 0 }
        return Double(masterWhiteWins) / Double(masterTotal)
    }
}

// Top-level container saved to disk.
struct Repertoire: Codable {
    let name: String
    let createdAt: Date
    var roots: [RepertoireNode]   // White's first moves (usually just one, e.g. d4)

    // MARK: - Persistence

    static func storageURL(name: String) -> URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("\(name).json")
    }

    func save() throws {
        let data = try JSONEncoder().encode(self)
        try data.write(to: Self.storageURL(name: name), options: .atomic)
    }

    static func load(name: String) throws -> Repertoire {
        let data = try Data(contentsOf: storageURL(name: name))
        return try JSONDecoder().decode(Repertoire.self, from: data)
    }
}
