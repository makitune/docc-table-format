import Testing

@testable import DocCTableFormat

/// Article: Formatting-Rules.md「表示幅」
@Suite struct DisplayWidthTests {
    @Test func ascii() {
        #expect("".displayWidth == 0)
        #expect("a".displayWidth == 1)
        #expect("Hello, world".displayWidth == 12)
        #expect("| a |".displayWidth == 5)
    }

    @Test func fullwidth() {
        #expect("あ".displayWidth == 2)
        #expect("漢字".displayWidth == 4)
        #expect("カタカナ".displayWidth == 8)
        #expect("한국어".displayWidth == 6)
        // FULLWIDTH LATIN CAPITAL LETTER A and IDEOGRAPHIC SPACE are Fullwidth (F).
        #expect("Ａ".displayWidth == 2)
        #expect("\u{3000}".displayWidth == 2)
        // A CJK Extension B ideograph outside the BMP.
        #expect("𠀋".displayWidth == 2)
    }

    @Test func halfwidth() {
        // HALFWIDTH KATAKANA LETTER A is Halfwidth (H).
        #expect("ｱｲｳ".displayWidth == 3)
        // Ambiguous (A) characters count as narrow.
        #expect("α".displayWidth == 1)
        #expect("○".displayWidth == 1)
    }

    @Test func mixed() {
        #expect("Swiftの表".displayWidth == 9)
        #expect("全角 and ASCII".displayWidth == 14)
    }

    @Test func emoji() {
        #expect("😀".displayWidth == 2)
        // With a skin tone modifier.
        #expect("👍🏽".displayWidth == 2)
        // A ZWJ sequence (family).
        #expect("👨‍👩‍👧".displayWidth == 2)
        // A flag made of two regional indicators.
        #expect("🇯🇵".displayWidth == 2)
        // A keycap sequence.
        #expect("1️⃣".displayWidth == 2)
        // HEAVY BLACK HEART is narrow by default and wide with U+FE0F.
        #expect("\u{2764}".displayWidth == 1)
        #expect("\u{2764}\u{FE0F}".displayWidth == 2)
        #expect("OK 👍".displayWidth == 5)
    }

    @Test func combiningCharacters() {
        // e + COMBINING ACUTE ACCENT
        #expect("e\u{301}".displayWidth == 1)
        // a with two combining marks
        #expect("a\u{301}\u{302}".displayWidth == 1)
        // か + COMBINING KATAKANA-HIRAGANA VOICED SOUND MARK
        #expect("か\u{3099}".displayWidth == 2)
        // A Hangul syllable written as conjoining jamo
        #expect("\u{1100}\u{1161}\u{11A8}".displayWidth == 2)
        // The same text precomposed and decomposed has the same width.
        #expect("Café".displayWidth == "Cafe\u{301}".displayWidth)
    }

    @Test func zeroWidth() {
        #expect("\u{200B}".displayWidth == 0)
        #expect("\u{301}".displayWidth == 0)
        #expect("\t".displayWidth == 0)
        // An enclosing mark, and a control character beyond ASCII.
        #expect("\u{20DD}".displayWidth == 0)
        #expect("\u{9F}".displayWidth == 0)
        // Text that is ASCII only, with characters that take no column among the others.
        #expect("a\tb\u{7F}".displayWidth == 2)
    }

    @Test func tableIsSortedAndDisjoint() {
        #expect(!eastAsianWideRanges.isEmpty)
        for (previous, next) in zip(eastAsianWideRanges, eastAsianWideRanges.dropFirst()) {
            #expect(previous.upperBound + 1 < next.lowerBound)
        }
    }
}
