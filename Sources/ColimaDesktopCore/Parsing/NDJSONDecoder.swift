import Foundation

public enum NDJSONDecoder {
    /// Decodes either empty output, a JSON array (`[...]`), or newline-delimited JSON objects.
    public static func decodeLines<T: Decodable>(_ type: T.Type, from text: String) throws -> [T] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return []
        }

        let decoder = JSONDecoder()

        if trimmed.hasPrefix("[") {
            guard let data = trimmed.data(using: .utf8) else { return [] }
            return try decoder.decode([T].self, from: data)
        }

        var results: [T] = []
        let lines = trimmed.components(separatedBy: .newlines)
        for line in lines {
            let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, clean.hasPrefix("{") else { continue }
            guard let data = clean.data(using: .utf8) else { continue }
            results.append(try decoder.decode(T.self, from: data))
        }
        return results
    }
}
