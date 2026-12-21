// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

/// The box as fractions of the page's width and height, origin at the
/// top left.
///
/// `x0` and `y0` are the near corner and `x1` and `y1` the far one, so a
/// box that means anything has `x0 <= x1` and `y0 <= y1`, and one that
/// stands on the page has all four between 0 and 1. Neither is enforced,
/// and the choice is the package's whole disposition rather than an
/// oversight: this is a vocabulary that cannot fail, the boxes come from a
/// renderer measuring its own output and an engine reading its own page,
/// and a failable initialiser would put a `try` at every one of those call
/// sites to guard against a caller that does not exist.
///
/// What a malformed box does, for whoever is holding one anyway: an
/// inverted box overlaps nothing, so `MarkedText` answers with no passage
/// rather than a wrong one, and a box reaching past the page overlaps
/// everything it is asked about. Both are silent. A reading that comes
/// back empty when the page plainly has words on it is worth suspecting
/// here first.
public struct PageBox: Sendable, Hashable, Codable {
    /// The left edge, as a fraction of the page width.
    public let x0: Double
    /// The top edge, as a fraction of the page height.
    public let y0: Double
    /// The right edge, as a fraction of the page width.
    public let x1: Double
    /// The bottom edge, as a fraction of the page height.
    public let y1: Double

    /// Creates a box from its near and far corners; the values are not checked.
    public init(x0: Double, y0: Double, x1: Double, y1: Double) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    /// Whether the box is finite and has its corners in order. Off-page and
    /// zero-size boxes pass, since both have meaningful positions.
    var isOrderedAndFinite: Bool {
        x0.isFinite && x1.isFinite && y0.isFinite && y1.isFinite && x0 <= x1 && y0 <= y1
    }

    /// The vertical centre, computed so that an overflowing sum cannot make it infinite.
    var middleY: Double {
        let sum = y0 + y1
        return sum.isFinite ? sum / 2 : y0 / 2 + y1 / 2
    }

    /// The box height scaled by `factor`, without overflowing for very tall boxes.
    func height(times factor: Double) -> Double {
        let height = y1 - y0
        return height.isFinite ? height * factor : (y1 / 2 - y0 / 2) * (2 * factor)
    }

    /// The smallest box holding both this box and `other`.
    func union(_ other: PageBox) -> PageBox {
        PageBox(
            x0: min(x0, other.x0), y0: min(y0, other.y0),
            x1: max(x1, other.x1), y1: max(y1, other.y1)
        )
    }

    /// Whether this box and `other` stand within `gap` of each other
    /// vertically and overlap sideways — the rule for belonging to one
    /// block, asked in a way that does not care which of the two is the
    /// lower.
    ///
    /// A zero-height passage has no gap of its own, so a block it touches
    /// at that height is an overlap, not a miss. Without that tie the same
    /// two passages group differently when their order is reversed.
    /// Positive heights keep the strict gap test.
    func isNear(_ other: PageBox, gap: Double) -> Bool {
        let apart = max(y0 - other.y1, other.y0 - y1)
        let meets = apart < gap || (gap == 0 && apart == 0)
        return meets && x0 < other.x1 && other.x0 < x1
    }

    /// Whether this box, read as a band, covers the vertical middle of
    /// `line`, allowing it to stop short by `slack` times the line's height.
    func covers(middleOf line: PageBox, slack: Double) -> Bool {
        let tolerance = line.height(times: slack)
        let middle = line.middleY
        return y0 - tolerance <= middle && middle <= y1 + tolerance
    }

    /// Fraction of this box's width covered by the other box.
    func horizontalCoverage(by other: PageBox) -> Double {
        let start = max(x0, other.x0)
        let end = min(x1, other.x1)

        guard end > start else { return 0 }

        let width = x1 - x0

        if width.isFinite { return (end - start) / width }

        // Scaling both lengths preserves their ratio when the width overflows.
        return (end / 2 - start / 2) / (x1 / 2 - x0 / 2)
    }

    /// The same box the other way about: this box of a page, as
    /// fractions of a picture cut from that page at `frame`.
    ///
    /// The companion of `within`, and the half a reader of a stitched
    /// sheet needs: a word comes back in fractions of the sheet, is
    /// brought into the strip it stands in, and only then onto the
    /// page.
    ///
    /// A frame with no width or no height is handed back the box unchanged.
    /// This is the half that divides, and there is no fraction of nothing;
    /// `within` has no such guard because multiplying by nothing is an
    /// answer — a box within a frame of no size stands at its corner.
    public func inside(_ frame: PageBox) -> PageBox {
        guard frame.x1 > frame.x0, frame.y1 > frame.y0 else { return self }

        return PageBox(
            x0: fraction(x0, from: frame.x0, to: frame.x1), y0: fraction(y0, from: frame.y0, to: frame.y1),
            x1: fraction(x1, from: frame.x0, to: frame.x1), y1: fraction(y1, from: frame.y0, to: frame.y1)
        )
    }

    /// Where `point` lies between `start` and `end`, as a fraction, tolerating non-finite spans.
    private func fraction(_ point: Double, from start: Double, to end: Double) -> Double {
        let distance = point - start
        let width = end - start

        if distance.isFinite && width.isFinite { return distance / width }

        // The fraction can still fit even if one of the differences does not.
        return (point / 2 - start / 2) / (end / 2 - start / 2)
    }

    /// This box, read inside a picture that is itself a piece of a
    /// page, as fractions of that page.
    ///
    /// A cut-out is a page to whoever reads it, and everything read
    /// there comes back counted from its own corner. Bringing the two
    /// to one page is a multiplication, and it belongs beside the type
    /// that states what a box is counted from.
    public func within(_ frame: PageBox) -> PageBox {
        PageBox(
            x0: coordinate(x0, from: frame.x0, to: frame.x1), y0: coordinate(y0, from: frame.y0, to: frame.y1),
            x1: coordinate(x1, from: frame.x0, to: frame.x1), y1: coordinate(y1, from: frame.y0, to: frame.y1)
        )
    }

    /// The coordinate at `fraction` of the way from `start` to `end`, tolerating non-finite ends.
    private func coordinate(_ fraction: Double, from start: Double, to end: Double) -> Double {
        // Both endpoints must participate in IEEE arithmetic when either is non-finite.
        guard start.isFinite, end.isFinite else {
            return start + fraction * (end - start)
        }

        // Adding the extent back to a much larger origin can round away the far edge.
        if fraction == 0 { return start }

        if fraction == 1 { return end }

        let width = end - start

        if width.isFinite {
            let offset = fraction * width
            return offset.isFinite ? start + offset : start.addingProduct(fraction, width)
        }

        // Anchor at the nearer end to keep both the endpoint and the scaled offset representable.
        let halfWidth = end / 2 - start / 2

        if fraction <= 0.5 { return (start / 2).addingProduct(fraction, halfWidth) * 2 }

        return (end / 2).addingProduct(fraction - 1, halfWidth) * 2
    }
}
