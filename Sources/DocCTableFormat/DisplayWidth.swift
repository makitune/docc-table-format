extension StringProtocol {
    /// The number of columns this text takes in a monospaced font, summed over its grapheme clusters.
    var displayWidth: Int {
        // Each printable ASCII character takes one column, and counting bytes is much faster than finding the clusters.
        if utf8.allSatisfy({ 0x20..<0x7F ~= $0 }) { return utf8.count }
        return reduce(0) { $0 + $1.displayWidth }
    }
}

extension Character {
    /// The number of columns this grapheme cluster takes in a monospaced font: 0, 1 or 2.
    ///
    /// The width follows UAX #11 (East Asian Width), with these choices:
    ///
    /// - Wide (W) and Fullwidth (F) take 2 columns.
    ///   Most emoji are Wide, so they take 2 as well.
    /// - Ambiguous (A) takes 1 column, as in a non-East-Asian context.
    /// - A cluster with U+FE0F (emoji presentation) or a regional indicator (a flag) takes 2 columns.
    /// - A cluster that starts with a nonspacing or enclosing mark, a format character or a control takes 0 columns.
    /// - Combining marks and joined emoji do not add to the width of the cluster they belong to.
    var displayWidth: Int {
        let scalars = unicodeScalars
        guard let base = scalars.first else { return 0 }
        if base.isASCII, scalars.count == 1 {
            return base.value < 0x20 || base.value == 0x7F ? 0 : 1
        }
        if base.isEastAsianWide {
            return 2
        }
        if scalars.contains(where: { $0.value == 0xFE0F || $0.isRegionalIndicator }) {
            return 2
        }
        switch base.properties.generalCategory {
        case .nonspacingMark, .enclosingMark, .format, .control:
            return 0
        default:
            return 1
        }
    }
}

extension Unicode.Scalar {
    /// Whether East_Asian_Width is Wide (W) or Fullwidth (F).
    var isEastAsianWide: Bool {
        var low = 0
        var high = eastAsianWideRanges.count
        while low < high {
            let middle = (low + high) / 2
            let range = eastAsianWideRanges[middle]
            if value < range.lowerBound {
                high = middle
            } else if value > range.upperBound {
                low = middle + 1
            } else {
                return true
            }
        }
        return false
    }

    fileprivate var isRegionalIndicator: Bool {
        (0x1F1E6...0x1F1FF).contains(value)
    }
}
