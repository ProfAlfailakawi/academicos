import Foundation

// MARK: - How the assistant reads what the person typed (shared kit: copy this file as it is)
//
// Pure Foundation, so apple/NativeTests runs this very file. Arabic and English are folded to one spelling before
// anything is compared: no diacritics or tatweel, one alef, «ه» for «ة», «ي» for «ى», «و» for «ؤ», Latin digits,
// lower case, punctuation as spaces. Nothing here leaves the device.

enum AssistantText {
    /// The text folded for comparison, words separated by single spaces. «:» stays (times such as 6:30).
    static func normalize(_ raw: String) -> String {
        var out = String.UnicodeScalarView()
        for s in raw.unicodeScalars {
            let v = s.value
            switch v {
            case 0x0610...0x061A, 0x064B...0x065F, 0x0670, 0x06D6...0x06ED, 0x0640:
                continue                                                    // tashkeel, superscript alef, Quranic marks, tatweel
            case 0x0622, 0x0623, 0x0625, 0x0671, 0x0672, 0x0673: out.append("ا")   // آ أ إ ٱ
            case 0x0629: out.append("ه")                                    // ة
            case 0x0649, 0x0626, 0x06CC: out.append("ي")                    // ى ئ ی
            case 0x0624: out.append("و")                                    // ؤ
            case 0x06A9: out.append("ك")                                    // ک
            case 0x0660...0x0669: out.append(Unicode.Scalar(v - 0x0660 + 0x30) ?? " ")   // ٠-٩
            case 0x06F0...0x06F9: out.append(Unicode.Scalar(v - 0x06F0 + 0x30) ?? " ")   // ۰-۹
            case 0x003A: out.append(":")
            case 0x061F, 0x060C, 0x061B, 0x066A...0x066D, 0x06D4: out.append(" ")    // ؟ ، ؛ ٪ ٫ ٬ ٭ ۔
            default:
                if CharacterSet.punctuationCharacters.contains(s) || CharacterSet.symbols.contains(s)
                    || CharacterSet.whitespacesAndNewlines.contains(s) || CharacterSet.controlCharacters.contains(s) {
                    out.append(" ")
                } else {
                    out.append(s)
                }
            }
        }
        let folded = String(out).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                         locale: Locale(identifier: "en_US_POSIX"))
        return folded.split(separator: " ").joined(separator: " ")
    }

    static func isArabicLetter(_ s: Unicode.Scalar) -> Bool {
        let v = s.value
        return (0x0600...0x06FF).contains(v) || (0x0750...0x077F).contains(v) || (0xFB50...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v)
    }

    /// The language the person wrote in: «ar» as soon as there is an Arabic letter, «en» for Latin letters, nil for neither.
    static func language(of text: String) -> String? {
        if text.unicodeScalars.contains(where: isArabicLetter) { return "ar" }
        if text.unicodeScalars.contains(where: { ("a"..."z").contains($0) || ("A"..."Z").contains($0) }) { return "en" }
        return nil
    }

    // MARK: Words

    /// Words that only carry politeness or «I want»: never a reason to choose an action, never part of a screen's name.
    static let fillers: Set<String> = Set([
        "ابي", "ابغي", "ابغى", "ابا", "ودي", "بغيت", "لو", "سمحت", "فضلك", "من", "في", "على", "الى", "عن", "يا", "لي", "لنا",
        "انا", "اني", "هل", "ممكن", "تقدر", "ابيك", "ابغاك", "شي", "شيء", "حق", "مال", "حقي", "مالي", "عندي", "الحين", "هالحين",
        "please", "pls", "can", "could", "you", "me", "i", "want", "to", "the", "a", "an", "my", "for", "of", "in",
        "is", "are", "what", "whats", "do", "does", "would", "like", "now", "just", "app", "show",
    ].map(normalize))

    /// A light stem, applied the same way to what was typed and to the catalogue's own words: the article «ال» (with «و»,
    /// «ب», «ف», «ك» or «ل» before it) in front, and the endings that change most («ي ني ك نا ها هم كم ات ين ون ه») behind.
    /// A lone «و» or «ب» in front is left alone: in «واجب» or «بحث» it is part of the word. Short words stay whole.
    static func stem(_ word: String) -> String {
        var t = word
        guard t.unicodeScalars.contains(where: isArabicLetter) else {
            // English: a plural «s» (deadlines → deadline), never «ss» (address).
            if t.count > 3, t.hasSuffix("s"), !t.hasSuffix("ss") { t.removeLast() }
            return t
        }
        for p in ["وبال", "وال", "بال", "فال", "كال", "لل", "ال"] where t.hasPrefix(p) && t.count - p.count >= 2 {
            t = String(t.dropFirst(p.count)); break
        }
        var changed = true
        while changed && t.count > 3 {
            changed = false
            for s in ["ني", "نا", "ها", "هم", "كم", "ات", "ين", "ون", "ي", "ك", "ه"] where t.hasSuffix(s) && t.count - s.count >= 3 {
                t = String(t.dropLast(s.count)); changed = true; break
            }
        }
        return t
    }

    /// The stems of a text, in order, without fillers.
    static func stems(_ text: String) -> [String] {
        normalize(text).split(separator: " ").map(String.init).filter { !fillers.contains($0) }.map(stem)
    }

    /// Two stems name the same word: equal, or one is the other with up to two more letters (at least three letters each).
    static func similar(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard min(a.count, b.count) >= 3, abs(a.count - b.count) <= 2 else { return false }
        return a.hasPrefix(b) || b.hasPrefix(a)
    }

    // MARK: Time of day («6:30», «الساعة ٧ ونص», «سبعة الصبح», «7 pm», «half past six»)

    private static let numberWords: [String: Int] = {
        let pairs: [(String, Int)] = [
            ("واحده", 1), ("وحده", 1), ("اثنين", 2), ("ثنتين", 2), ("ثلاث", 3), ("ثلاثه", 3), ("اربع", 4), ("اربعه", 4),
            ("خمس", 5), ("خمسه", 5), ("ست", 6), ("سته", 6), ("سبع", 7), ("سبعه", 7), ("ثمان", 8), ("ثمانيه", 8), ("ثمانية", 8),
            ("تسع", 9), ("تسعه", 9), ("عشر", 10), ("عشره", 10), ("احدعش", 11), ("حدعش", 11), ("اثنعش", 12), ("ثنعش", 12),
            ("one", 1), ("two", 2), ("three", 3), ("four", 4), ("five", 5), ("six", 6), ("seven", 7), ("eight", 8),
            ("nine", 9), ("ten", 10), ("eleven", 11), ("twelve", 12),
        ]
        var out: [String: Int] = [:]
        for (w, n) in pairs { out[normalize(w)] = n }
        return out
    }()

    private static let minuteWords: [String: Int] = ["fifteen": 15, "thirty": 30, "oclock": 0, "ثلاثين": 30, "وثلاثين": 30]

    private static let afternoonWords: Set<String> = Set(["مساء", "مسا", "المساء", "المسا", "بالليل", "الليل", "ليلا", "العصر", "عصرا", "الظهر", "ظهرا", "م", "pm", "evening", "afternoon", "night"].map(normalize))
    private static let morningWords: Set<String> = Set(["صباحا", "الصبح", "صبح", "الصباح", "صباح", "الفجر", "ص", "am", "morning"].map(normalize))

    /// The hour and minute named in the text, or nil when none is named or it is not a real time of day.
    static func time(in text: String) -> (hour: Int, minute: Int)? {
        let words = normalize(text).split(separator: " ").map(String.init)
        var hour: Int?, minute = 0, index = 0
        // «6:30», «18:05», «6:30pm»
        for (i, w) in words.enumerated() where hour == nil {
            let parts = w.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let h = Int(parts[0]), parts[0].count <= 2 else { continue }
            let mm = parts[1].prefix(2), suffix = parts[1].dropFirst(2)
            guard mm.count == 2, let m = Int(mm), suffix.isEmpty || suffix == "am" || suffix == "pm" else { continue }
            hour = suffix == "pm" && h < 12 ? h + 12 : suffix == "am" && h == 12 ? 0 : h
            minute = m; index = i
        }
        // «الساعة 7», «7am» or «سبعة»
        if hour == nil {
            for (i, w) in words.enumerated() {
                let digits = w.prefix { $0.isASCII && $0.isNumber }
                if !digits.isEmpty, let h = Int(digits), digits.count <= 2 {
                    hour = h; index = i
                    let rest = w.dropFirst(digits.count)
                    if rest == "pm" { hour = h == 12 ? 12 : h + 12 } else if rest == "am" { hour = h == 12 ? 0 : h }
                    break
                }
                if let h = numberWords[w] { hour = h; index = i; break }
            }
        }
        guard var h = hour else { return nil }
        let after = Array(words.dropFirst(index + 1))
        let tail = after.joined(separator: " ")
        // «six thirty», «seven fifteen», «7 45»
        if let next = after.first, minute == 0 {
            if let m = minuteWords[next] { minute = m }
            else if next.count == 2, let m = Int(next), (0...59).contains(m), next.allSatisfy(\.isASCII) { minute = m }
            else if next == "forty", after.dropFirst().first == "five" { minute = 45 }
        }
        // Fractions of the hour, as people say them.
        if tail.hasPrefix("ونص") || tail.hasPrefix("و نص") || tail.hasPrefix("والنصف") || tail.hasPrefix("ونصف") || words.contains("half") {
            minute = 30
        } else if tail.hasPrefix("وربع") || tail.hasPrefix("و ربع") || tail.hasPrefix("والربع") || (words.contains("quarter") && words.contains("past")) {
            minute = 15
        } else if tail.hasPrefix("وثلث") || tail.hasPrefix("والثلث") {
            minute = 20
        } else if tail.hasPrefix("الا ربع") || tail.hasPrefix("لا ربع") || (words.contains("quarter") && words.contains("to")) {
            h -= 1; minute = 45
        } else if tail.hasPrefix("الا ثلث") {
            h -= 1; minute = 40
        }
        let saysAfternoon = words.contains(where: afternoonWords.contains)
        let saysMorning = words.contains(where: morningWords.contains)
        // «المسا» wins over «الصباح», which is also in the brief's own name («ملخص الصباح»).
        if saysAfternoon {
            if h < 12 { h += 12 }
        } else if saysMorning && h == 12 {
            h = 0
        }
        if h < 0 { h += 24 }
        guard (0...23).contains(h), (0...59).contains(minute) else { return nil }
        return (h, minute)
    }

    /// «6:30» in Latin digits, as the app writes times. Arabic adds «ص» / «م», English «AM» / «PM».
    static func clock(hour: Int, minute: Int, english: Bool) -> String {
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        let mm = minute < 10 ? "0\(minute)" : "\(minute)"
        if english { return "\(h12):\(mm) \(hour < 12 ? "AM" : "PM")" }
        return "\(h12):\(mm) \(hour < 12 ? "ص" : "م")"
    }
}
