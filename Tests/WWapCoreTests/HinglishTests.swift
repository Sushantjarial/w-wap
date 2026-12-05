import Testing
@testable import WWapCore

@Suite struct HinglishTests {
    @Test(arguments: [
        ("ਕੋਲ਼ ਐ ਤੂੰ, yeah, ਸਾਂਭ ਲੈ ਦਿਲ ਮੇਰੇ ਨੂੰ, yeah", "kol ai tu, yeah, saambh lai dil mere nu, yeah"),
        ("ਮੇਰੇ ਦਿਲ ਨਾਲ਼ ਲਾਰੇ ਨੀ ਤੂੰ ਲਾਉਣ ਵਾਲ਼ੀਏ", "mere dil naal laare ni tu laaun vaaliye"),
        ("ਦੱਸ ਪੁੱਤ, ਤੇਰਾ head down ਕਾਸਤੋਂ?", "dass putt, tera head down kaaston?"),
        ("ਗੀਤ ਦੇਸੀ ਮੁੰਡਿਆਂ ਦੇ ਸੁਣੇ Bollywood", "geet desi mundiyaan de sune Bollywood"),
        ("Lambo truck ਵਿੱਚ ਗੇੜੀ", "Lambo truck vich geri"),
        ("ਮੈਂ ਤੇਰਾ ਯਾਰ ਹਾਂ", "main tera yaar haan"),
        ("ਉਹ ਕਰਦਾ ਪਿਆਰ", "uh karda piyaar"),
        ("ਪੱਕਾ", "pakka"),
    ])
    func punjabi(_ input: String, _ expected: String) {
        #expect(Hinglish.romanize(input) == expected)
    }

    @Test(arguments: [
        ("तेरी मेरी कहानी", "teri meri kahaani"),
        ("मैं कहाँ हूँ", "main kahaan hu"),
        ("प्यार", "pyaar"),
        ("तुम्हारा दिल", "tumhaara dil"),
        ("रहना", "rahna"),
        ("ज़िंदगी", "zindgi"),
    ])
    func hindi(_ input: String, _ expected: String) {
        #expect(Hinglish.romanize(input) == expected)
    }

    @Test func detectsScripts() {
        #expect(Hinglish.containsIndic("ਦਿਲ"))
        #expect(Hinglish.containsIndic("दिल"))
        #expect(!Hinglish.containsIndic("Gal sun lallaria ve"))
    }

    @Test func romanizedSongKeepsLinePositions() {
        let song = SongResult(id: 1, title: "ਦਿਲ", artist: "AP Dhillon", lines: ["ਦੱਸ ਪੁੱਤ", "", "ਤੇਰਾ ਯਾਰ", "॥"])
        #expect(song.isIndicScript)
        let r = song.romanized()
        #expect(r.title == "dil")
        #expect(r.artist == "AP Dhillon")
        #expect(r.lines == ["dass putt", "", "tera yaar", "॥"])
        #expect(r.excerpt(from: 0, count: 2) == ["dass putt", "tera yaar"])
    }

    @Test func leavesLatinAlone() {
        #expect(Hinglish.romanize("Look at the stars!") == "Look at the stars!")
    }
}
