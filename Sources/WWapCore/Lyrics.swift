import Foundation

public enum LRCParser {
    private static let tag = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)

    /// Strips timestamps from LRC text like "[01:02.50] some line", keeping the lines in time order.
    public static func lines(_ lrc: String) -> [String] {
        var timed: [(TimeInterval, String)] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            var times: [TimeInterval] = []
            var end = 0
            // Timestamps must be at the start of the line, back to back.
            while let match = tag.firstMatch(in: rawLine, range: NSRange(location: end, length: ns.length - end)),
                  match.range.location == end {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                times.append(minutes * 60 + seconds)
                end = match.range.location + match.range.length
            }
            guard !times.isEmpty else { continue }
            let text = ns.substring(from: end).trimmingCharacters(in: .whitespaces)
            timed += times.map { ($0, text) }
        }
        return timed.sorted { $0.0 < $1.0 }.map(\.1)
    }
}

/// A song from a lyrics search.
public struct SongResult: Identifiable, Equatable {
    public let id: Int
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let instrumental: Bool
    /// Lyric lines in order. Empty strings mark breaks between verses.
    public let lines: [String]

    public init(id: Int, title: String, artist: String, album: String = "", duration: TimeInterval = 0,
                instrumental: Bool = false, lines: [String]) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.instrumental = instrumental
        self.lines = lines
    }

    public var hasLyrics: Bool { lines.contains { !$0.isEmpty } }

    /// True when the lyrics or title are written in Gurmukhi or Devanagari.
    public var isIndicScript: Bool {
        Hinglish.containsIndic(title) || lines.contains(where: Hinglish.containsIndic)
    }

    /// The same song with Gurmukhi/Devanagari spelled out in Latin letters. Line positions
    /// stay the same, so a selection works on either version.
    public func romanized() -> SongResult {
        func convert(_ s: String) -> String {
            let r = Hinglish.romanize(s).trimmingCharacters(in: .whitespaces)
            return r.isEmpty ? s : r
        }
        return SongResult(id: id, title: convert(title), artist: convert(artist), album: convert(album),
                          duration: duration, instrumental: instrumental,
                          lines: lines.map { $0.isEmpty ? $0 : convert($0) })
    }

    public var durationLabel: String {
        guard duration > 0 else { return "" }
        let s = Int(duration.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// `count` lyric lines starting at line `start`, skipping verse breaks.
    public func excerpt(from start: Int, count: Int) -> [String] {
        guard start >= 0, start < lines.count, count > 0 else { return [] }
        return Array(lines[start...].lazy.filter { !$0.isEmpty }.prefix(count))
    }

    /// Index of the last line included in an excerpt, for highlighting.
    public func excerptEnd(from start: Int, count: Int) -> Int {
        var remaining = count
        var i = start
        while i < lines.count {
            if !lines[i].isEmpty {
                remaining -= 1
                if remaining == 0 { return i }
            }
            i += 1
        }
        return lines.count - 1
    }

    /// Number of lyric lines from `start` to the end of the song.
    public func linesRemaining(from start: Int) -> Int {
        guard start >= 0, start < lines.count else { return 0 }
        return lines[start...].filter { !$0.isEmpty }.count
    }

    static func splitLyrics(plain: String?, synced: String?) -> [String] {
        var lines: [String]
        if let plain, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines = plain.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        } else {
            lines = LRCParser.lines(synced ?? "")
        }
        // Collapse runs of blank lines and trim blanks at the ends.
        var result: [String] = []
        for line in lines where !(line.isEmpty && (result.last?.isEmpty ?? true)) {
            result.append(line)
        }
        while result.last?.isEmpty == true { result.removeLast() }
        return result
    }
}

/// Client for https://lrclib.net, a free lyrics database.
public actor LRCLibClient {
    struct Record: Decodable {
        let id: Int
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Searches by song title and/or artist, e.g. "yellow coldplay". Songs without lyrics are left out.
    public func search(_ query: String) async throws -> [SongResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [URLQueryItem(name: "q", value: q)]
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue("w-wap/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw URLError(.badServerResponse)
        }
        let records = try JSONDecoder().decode([Record].self, from: data)
        return Self.results(from: records)
    }

    static func results(from records: [Record]) -> [SongResult] {
        // LRCLIB often has the same song several times (album, single, "Official Video"…).
        // Group copies with the same artist and lyrics, keep the first one's position in the
        // list, and show the cleanest (shortest) title.
        var order: [String] = []
        var groups: [String: [SongResult]] = [:]
        for r in records {
            let artist = r.artistName ?? "Unknown"
            let song = SongResult(
                id: r.id,
                title: cleanTitle(r.trackName ?? "Unknown", artist: artist),
                artist: artist,
                album: r.albumName ?? "",
                duration: r.duration ?? 0,
                instrumental: r.instrumental ?? false,
                lines: SongResult.splitLyrics(plain: r.plainLyrics, synced: r.syncedLyrics)
            )
            guard song.hasLyrics else { continue }
            let key = artist.lowercased() + "|" + song.lines.filter { !$0.isEmpty }.joined(separator: "\n").lowercased()
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(song)
        }
        return order.compactMap { groups[$0]?.min { $0.title.count < $1.title.count } }
    }

    /// "Coldplay - Yellow" by Coldplay → "Yellow".
    static func cleanTitle(_ title: String, artist: String) -> String {
        let prefix = artist + " - "
        guard title.lowercased().hasPrefix(prefix.lowercased()), title.count > prefix.count else { return title }
        return String(title.dropFirst(prefix.count))
    }
}
