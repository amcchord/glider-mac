import Foundation

// FoundationEssentials on WASI only implements Unicode encodings. Classic
// files store one Macintosh Roman byte per character.
enum MacRoman {
    static let high = Array("ÄÅÇÉÑÖÜáàâäãåçéèêëíìîïñóòôöõúùûü†°¢£§•¶ß®©™´¨≠ÆØ∞±≤≥¥µ∂∑∏π∫ªºΩæø¿¡¬√ƒ≈∆«»… ÀÃÕŒœ–—“”‘’÷◊ÿŸ⁄€‹›ﬁﬂ‡·‚„‰ÂÊÁËÈÍÎÏÌÓÔÒÚÛÙıˆ˜¯˘˙˚¸˝˛ˇ".unicodeScalars)
    static let codes = Dictionary(uniqueKeysWithValues: high.enumerated().map { ($1, UInt8($0 + 128)) })

    static func decode(_ bytes: ArraySlice<UInt8>) -> String {
        var text = ""
        for byte in bytes {
            if byte < 128 { text.unicodeScalars.append(Unicode.Scalar(byte)) }
            else { text.unicodeScalars.append(high[Int(byte) - 128]) }
        }
        return text
    }

    static func encode(_ text: String) -> [UInt8] {
        text.unicodeScalars.map { scalar in
            if scalar.isASCII { return UInt8(scalar.value) }
            return codes[scalar] ?? 63
        }
    }
}
