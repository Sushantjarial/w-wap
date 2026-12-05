import Testing
@testable import WWapCore

@Suite struct LRCParserTests {
    @Test func stripsTimestampsAndMetadata() {
        let lines = LRCParser.lines("""
        [ar:Someone]
        [00:01.50] First line
        [00:04.00]Second line
        """)
        #expect(lines == ["First line", "Second line"])
    }

    @Test func expandsRepeatedTimestampsInTimeOrder() {
        let lines = LRCParser.lines("""
        [00:30.00][00:10.00] Chorus
        [00:20.00] Verse
        """)
        #expect(lines == ["Chorus", "Verse", "Chorus"])
    }
}

@Suite struct SongResultTests {
    let song = SongResult(id: 1, title: "T", artist: "A", lines: ["one", "two", "", "three", "four", "", "five"])

    @Test func excerptSkipsVerseBreaks() {
        #expect(song.excerpt(from: 1, count: 3) == ["two", "three", "four"])
        #expect(song.excerpt(from: 0, count: 99) == ["one", "two", "three", "four", "five"])
        #expect(song.excerpt(from: 10, count: 2) == [])
    }

    @Test func excerptEndPointsAtLastIncludedLine() {
        #expect(song.excerptEnd(from: 1, count: 3) == 4)
        #expect(song.excerptEnd(from: 0, count: 1) == 0)
        #expect(song.excerptEnd(from: 0, count: 99) == 6)
    }

    @Test func countsRemainingLines() {
        #expect(song.linesRemaining(from: 3) == 3)
        #expect(song.linesRemaining(from: 0) == 5)
    }

    @Test func splitPrefersPlainAndCollapsesBlanks() {
        #expect(SongResult.splitLyrics(plain: "a\n\n\nb\n\n", synced: "[00:01.00] x") == ["a", "", "b"])
        #expect(SongResult.splitLyrics(plain: nil, synced: "[00:01.00] x\n[00:02.00] y") == ["x", "y"])
    }

    @Test func resultsDropSongsWithoutLyricsAndDuplicates() {
        let records = [
            LRCLibClient.Record(id: 1, trackName: "Song", artistName: "A", albumName: "LP", duration: 200, instrumental: false, plainLyrics: "la\nla", syncedLyrics: nil),
            LRCLibClient.Record(id: 2, trackName: "song", artistName: "a", albumName: "Single", duration: 200, instrumental: false, plainLyrics: "la\nla", syncedLyrics: nil),
            LRCLibClient.Record(id: 3, trackName: "Interlude", artistName: "A", albumName: nil, duration: 60, instrumental: true, plainLyrics: nil, syncedLyrics: nil),
        ]
        #expect(LRCLibClient.results(from: records).map(\.id) == [1])
    }

    @Test func duplicatesKeepTheCleanestTitle() {
        let records = [
            LRCLibClient.Record(id: 1, trackName: "Yellow (Official Video)", artistName: "Coldplay", albumName: nil, duration: 266, instrumental: false, plainLyrics: "Look at the stars", syncedLyrics: nil),
            LRCLibClient.Record(id: 2, trackName: "Yellow", artistName: "Coldplay", albumName: "Parachutes", duration: 266, instrumental: false, plainLyrics: "Look at the stars", syncedLyrics: nil),
        ]
        #expect(LRCLibClient.results(from: records).map(\.id) == [2])
        #expect(LRCLibClient.cleanTitle("Coldplay - Yellow", artist: "Coldplay") == "Yellow")
        #expect(LRCLibClient.cleanTitle("Yellow", artist: "Coldplay") == "Yellow")
    }
}
