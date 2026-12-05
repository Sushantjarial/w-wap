import Foundation

/// Converts Gurmukhi (Punjabi) and Devanagari (Hindi) text to casual Latin spelling,
/// the way people type lyrics: "ਦੱਸ ਪੁੱਤ ਤੇਰਾ" → "dass putt tera", "तेरी कहानी" → "teri kahaani".
/// Anything that isn't in those scripts (English words, punctuation) passes through as is.
public enum Hinglish {
    public static func containsIndic(_ text: String) -> Bool {
        text.unicodeScalars.contains { isIndic($0.value) }
    }

    public static func romanize(_ text: String) -> String {
        var output = ""
        var word: [UInt32] = []
        func flush() {
            if !word.isEmpty { output += romanizeWord(word); word.removeAll() }
        }
        for scalar in text.unicodeScalars {
            if isIndic(scalar.value) {
                word.append(scalar.value)
            } else {
                flush()
                output.unicodeScalars.append(scalar)
            }
        }
        flush()
        return output
    }

    // MARK: Tables (Devanagari code points; Gurmukhi is mapped onto them first)

    static func isIndic(_ v: UInt32) -> Bool {
        (0x0900...0x097F).contains(v) || (0x0A00...0x0A7F).contains(v)
    }

    // Gurmukhi-only marks, kept distinct after normalizing.
    private static let addak: UInt32 = 0x0A71   // ੱ doubles the next consonant
    private static let tippi: UInt32 = 0x0A70   // ੰ nasal
    private static let iri: UInt32 = 0x0A72     // ੲ vowel carrier
    private static let ura: UInt32 = 0x0A73     // ੳ vowel carrier

    private static let virama: UInt32 = 0x094D
    private static let nukta: UInt32 = 0x093C

    private static let consonants: [UInt32: String] = [
        0x0915: "k", 0x0916: "kh", 0x0917: "g", 0x0918: "gh", 0x0919: "n",
        0x091A: "ch", 0x091B: "chh", 0x091C: "j", 0x091D: "jh", 0x091E: "n",
        0x091F: "t", 0x0920: "th", 0x0921: "d", 0x0922: "dh", 0x0923: "n",
        0x0924: "t", 0x0925: "th", 0x0926: "d", 0x0927: "dh", 0x0928: "n", 0x0929: "n",
        0x092A: "p", 0x092B: "ph", 0x092C: "b", 0x092D: "bh", 0x092E: "m",
        0x092F: "y", 0x0930: "r", 0x0931: "r", 0x0932: "l", 0x0933: "l", 0x0934: "l",
        0x0935: "v", 0x0936: "sh", 0x0937: "sh", 0x0938: "s", 0x0939: "h",
        0x0958: "q", 0x0959: "kh", 0x095A: "g", 0x095B: "z", 0x095C: "r", 0x095D: "rh", 0x095E: "f", 0x095F: "y",
    ]

    /// Consonant + nukta → the precomposed letter.
    private static let nuktaForms: [UInt32: UInt32] = [
        0x0915: 0x0958, 0x0916: 0x0959, 0x0917: 0x095A, 0x091C: 0x095B,
        0x0921: 0x095C, 0x0922: 0x095D, 0x092B: 0x095E, 0x092F: 0x095F,
        0x0938: 0x0936, 0x0932: 0x0933,
    ]

    private static let independentVowels: [UInt32: String] = [
        0x0905: "a", 0x0906: "aa", 0x0907: "i", 0x0908: "ee", 0x0909: "u", 0x090A: "oo",
        0x090B: "ri", 0x090D: "e", 0x090F: "e", 0x0910: "ai", 0x0911: "o", 0x0913: "o", 0x0914: "au",
    ]

    private static let vowelSigns: [UInt32: String] = [
        0x093E: "aa", 0x093F: "i", 0x0940: "ee", 0x0941: "u", 0x0942: "oo", 0x0943: "ri",
        0x0945: "e", 0x0947: "e", 0x0948: "ai", 0x0949: "o", 0x094B: "o", 0x094C: "au",
    ]

    private static let nasals: Set<UInt32> = [0x0901, 0x0902]
    private static let labials: Set<Character> = ["p", "b", "m"]

    /// Maps Gurmukhi onto the parallel Devanagari code points (the blocks share a layout),
    /// keeping the Gurmukhi-only marks as they are.
    private static func normalize(_ v: UInt32) -> UInt32 {
        guard (0x0A00...0x0A7F).contains(v) else { return v }
        switch v {
        case addak, iri, ura: return v
        case tippi: return 0x0902
        case 0x0A66...0x0A6F: return v - 0x0A66 + 0x0966
        default: return v - 0x100
        }
    }

    // MARK: Word conversion

    private struct Unit {
        var consonant = ""      // e.g. "k", or a cluster like "pr"
        var vowel: String?      // nil = the inherent "a", which may be silent
        var nasal = false
        var keepInherent = false
        var joinNext = false    // virama: the next consonant joins this cluster
        var isCarrier = false
    }

    static func romanizeWord(_ raw: [UInt32]) -> String {
        // Normalize scripts and fold consonant + nukta into one letter.
        var codes: [UInt32] = []
        for v in raw.map(normalize) {
            if v == nukta, let last = codes.last, let composed = nuktaForms[last] {
                codes[codes.count - 1] = composed
            } else {
                codes.append(v)
            }
        }

        var units: [Unit] = []
        var doubleNext = false
        var passthrough = ""

        for code in codes {
            if let roman = consonants[code] {
                var letter = roman
                if doubleNext {
                    // ੱ doubles single letters ("putt", "dass"). Doubled digraphs read
                    // oddly in casual spelling ("vich", not "vichch"), so skip those.
                    if roman.count == 1 { letter = roman + roman }
                    doubleNext = false
                }
                if var last = units.last, last.joinNext {
                    last.consonant += letter
                    last.joinNext = false
                    units[units.count - 1] = last
                } else {
                    units.append(Unit(consonant: letter))
                }
            } else if let sign = vowelSigns[code] {
                if var last = units.last, last.vowel == nil || last.isCarrier {
                    last.vowel = sign
                    last.isCarrier = false
                    units[units.count - 1] = last
                } else {
                    units.append(Unit(vowel: sign))
                }
            } else if let vowel = independentVowels[code] {
                units.append(Unit(vowel: vowel))
            } else if code == iri || code == ura {
                units.append(Unit(vowel: code == iri ? "i" : "u", isCarrier: true))
            } else if code == virama {
                if !units.isEmpty { units[units.count - 1].joinNext = true }
            } else if nasals.contains(code) {
                if !units.isEmpty {
                    units[units.count - 1].nasal = true
                    units[units.count - 1].keepInherent = true
                }
            } else if code == addak {
                if !units.isEmpty { units[units.count - 1].keepInherent = true }
                doubleNext = true
            } else if (0x0966...0x096F).contains(code) {
                passthrough += String(code - 0x0966)
            }
            // Dandas and other marks are dropped.
        }

        if units.isEmpty { return passthrough }

        // Decide which inherent vowels are silent ("dil", not "dila"), right to left:
        // drop it at the end of a word, and between a vowel and a consonant+vowel ("karda").
        var spoken = units.map { $0.vowel != nil }
        for i in stride(from: units.count - 1, through: 0, by: -1) where units[i].vowel == nil {
            if units[i].keepInherent || i == 0 {
                spoken[i] = true
            } else if i == units.count - 1 {
                spoken[i] = false
            } else {
                let next = units[i + 1]
                let deletable = !next.consonant.isEmpty && spoken[i + 1]
                spoken[i] = !deletable
            }
        }
        if units.count == 1 { spoken[0] = true }

        var out = ""
        for (i, unit) in units.enumerated() {
            out += unit.consonant
            let isLast = i == units.count - 1
            let next = isLast ? nil : units[i + 1]
            let nextIsVowelOnly = next.map { $0.consonant.isEmpty } ?? false

            var vowel = unit.vowel ?? (spoken[i] ? "a" : "")
            if nextIsVowelOnly, vowel == "i" || vowel == "ee" {
                vowel = "iy"                         // ਮੁੰਡਿਆਂ → "mundiyaan"
            } else if isLast {
                switch vowel {
                case "aa" where !unit.nasal: vowel = "a"   // ਤੇਰਾ → "tera"
                case "ee": vowel = "i"                     // ਤੇਰੀ → "teri"
                case "oo": vowel = "u"                     // ਤੂੰ → "tu"
                default: break
                }
            }
            out += vowel

            if unit.nasal {
                let silent = isLast && (vowel == "u" || vowel == "oo")
                if !silent {
                    let nextLetter = next?.consonant.first
                    out += nextLetter.map { labials.contains($0) } == true ? "m" : "n"
                }
            }
        }
        return out + passthrough
    }
}
