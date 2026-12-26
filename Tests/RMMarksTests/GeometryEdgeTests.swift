// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

import RMMarks
import Testing

/// The whole page.
private let unit = PageBox(x0: 0, y0: 0, x1: 1, y1: 1)
/// The largest finite power of two a `Double` holds, for overflow cases.
private let huge = Double(sign: .plus, exponent: 1023, significand: 1)

/// Gives a band whose top lies below its bottom (0.51 over 0.49) and a full-page line, in the page and cut readings, and expects no passage.
/// rmmarks-lib 1.1.4 still matches such a band through the vertical tolerance, so this is recorded as a known issue.
@Test func invertedBandCannotMatchThroughVerticalTolerance() {
    let band = PageBox(x0: 0, y0: 0.51, x1: 1, y1: 0.49)
    let line = [PlacedText(text: "word", box: unit)]
    withKnownIssue("rmmarks-lib matches an inverted band through the vertical tolerance") {
        #expect(MarkedText.passages(bands: [band], lines: [line], alone: [0: [line]]).isEmpty)
    }
}

/// Puts a reversed-box word and a NaN-box word beside a valid one, in the page and cut readings, and expects the NaN box to refuse the whole call.
@Test func aNonFiniteWordRefusesTheWholeCall() {
    let line = [
        PlacedText(text: "valid", box: unit),
        PlacedText(text: "reversed", box: PageBox(x0: 0.9, y0: 0, x1: 0.1, y1: 1)),
        PlacedText(text: "unknown", box: PageBox(x0: .nan, y0: 0, x1: 1, y1: 1)),
    ]
    #expect(MarkedText.passages(bands: [unit], lines: [line]).isEmpty)
    #expect(MarkedText.passages(bands: [unit], lines: [], alone: [0: [line]]).isEmpty)
}

/// Passes strips with an inverted sheet or page frame and a line with an inverted word, and expects only the valid strip's band with the valid word.
/// rmmarks-lib 1.1.4 keeps inverted strips and words, so this is recorded as a known issue.
@Test func broughtIgnoresMalformedWordsAndStripFrames() {
    let inverted = PageBox(x0: 0.9, y0: 0, x1: 0.1, y1: 1)
    let line = [PlacedText(text: "word", box: unit)]
    let strips = [
        MarkStrip(onPage: unit, inSheet: inverted),
        MarkStrip(onPage: inverted, inSheet: unit),
        MarkStrip(onPage: unit, inSheet: unit),
    ]
    let mixed = line + [PlacedText(text: "invalid", box: inverted)]
    withKnownIssue("rmmarks-lib keeps inverted strip frames and word boxes") {
        #expect(MarkedText.brought([mixed], through: strips, under: [4, 5, 6]) == [6: [line]])
    }
}

/// Passes the unit box and one with an infinite edge, and expects the infinite box to refuse the whole call.
@Test func aNonFinitePassageRefusesAllBlocks() {
    let boxes = [unit, PageBox(x0: 0, y0: 0, x1: 1, y1: .infinity)]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages).isEmpty)
}

/// Maps boxes through a frame of extent 2^1023 with `inside` and `within`, where the distances from the origin overflow, and expects exact values.
@Test func largeFiniteFrameCoordinatesRoundTrip() {
    let frame = PageBox(x0: -huge, y0: 0, x1: 0, y1: huge)
    let outer = PageBox(x0: huge, y0: 0, x1: huge, y1: huge)
    let inner = PageBox(x0: 2, y0: 0, x1: 2, y1: 1)
    #expect(outer.inside(frame) == inner)
    #expect(inner.within(frame) == outer)
    #expect(PageBox(x0: 0, y0: 0.5, x1: 1, y1: 0.75).within(frame).y1 == huge * 0.75)
}

/// Puts a line at a height of 2^1023, whose middle overflows, under a band and a strip at that height, and expects both calls refused.
@Test func anOverflowingMiddleRefusesTheCall() {
    let box = PageBox(x0: 0, y0: huge, x1: 1, y1: huge)
    let line = [PlacedText(text: "word", box: box)]
    let strips = [MarkStrip(onPage: unit, inSheet: PageBox(x0: 0, y0: 0, x1: 1, y1: huge))]
    #expect(MarkedText.passages(bands: [box], lines: [line]).isEmpty)
    #expect(MarkedText.brought([line], through: strips, under: [0]).isEmpty)
}

/// Gives a line whose height overflows and a band far from its middle, and expects no passage.
@Test func overflowingLineHeightStillHasFiniteTolerance() {
    let line = [PlacedText(text: "tall", box: PageBox(x0: 0, y0: -huge, x1: 1, y1: huge))]
    let far = PageBox(x0: 0, y0: huge / 4, x1: 1, y1: huge / 4)
    #expect(MarkedText.passages(bands: [far], lines: [line]).isEmpty)
}

/// Gives a band whose width overflows over a two-word line, and expects the call refused.
@Test func anOverflowingBandWidthRefusesTheCall() {
    let line = [
        PlacedText(text: "first", box: PageBox(x0: -huge, y0: 0, x1: 0, y1: 1)),
        PlacedText(text: "last", box: PageBox(x0: huge * 0.875, y0: 0, x1: huge, y1: 1)),
    ]
    let band = PageBox(x0: -huge, y0: 0, x1: huge * 0.75, y1: 1)
    #expect(MarkedText.passages(bands: [band], lines: [line]).isEmpty)
}

/// Passes two distant passages, one with an overflowing height, and expects the call refused.
@Test func anOverflowingPassageHeightRefusesAllBlocks() {
    let boxes = [
        PageBox(x0: 0, y0: -Double.greatestFiniteMagnitude, x1: 1, y1: -Double.greatestFiniteMagnitude),
        PageBox(x0: 0, y0: -huge / 8, x1: 1, y1: Double.greatestFiniteMagnitude),
    ]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages).isEmpty)
}

/// Passes two blocks and a tall third passage that reaches both, and expects them merged into one block.
@Test func tallPassageCanStillBridgeTwoEarlierBlocks() {
    let boxes = [
        PageBox(x0: 0, y0: 0, x1: 1, y1: 1),
        PageBox(x0: 0, y0: 3, x1: 1, y1: 4),
        PageBox(x0: 0, y0: 5, x1: 1, y1: 13),
    ]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages) == [PageBox(x0: 0, y0: 0, x1: 1, y1: 13)])
}

/// Places a line on the edge two strips share, in three strip orders, and expects it filed under the first strip's number only.
@Test func firstNumberedStripOwnsSharedEdgesAndOverlaps() {
    let line = [PlacedText(text: "edge", box: PageBox(x0: 0, y0: 0.5, x1: 1, y1: 0.5))]
    let upper = MarkStrip(onPage: unit, inSheet: PageBox(x0: 0, y0: 0, x1: 1, y1: 0.5))
    let lower = MarkStrip(onPage: unit, inSheet: PageBox(x0: 0, y0: 0.5, x1: 1, y1: 1))
    let entire = MarkStrip(onPage: unit, inSheet: unit)

    for strips in [[upper, lower], [lower, upper], [entire, lower]] {
        let found = MarkedText.brought([line], through: strips, under: [7, 3])
        #expect(Array(found.keys) == [7])
    }
    #expect(MarkedText.brought([line], through: [upper], under: []).isEmpty)
}

/// Maps a corner box through frames with NaN or infinite edges and expects NaN in every coordinate.
@Test func nonfiniteFrameEdgesPropagateAtZeroAndOne() {
    let corner = PageBox(x0: 0, y0: 1, x1: 0, y1: 1)

    for edge in [Double.nan, .infinity, -.infinity] {
        let frame = PageBox(x0: 0, y0: edge, x1: edge, y1: 1)
        let projected = corner.within(frame)
        #expect(projected.x0.isNaN && projected.x1.isNaN)
        #expect(projected.y0.isNaN && projected.y1.isNaN)
    }
}

/// Maps an interior box through a frame whose far edges are infinite and expects infinities of the matching signs.
@Test func infiniteFarEdgesKeepTheirSignAcrossTheFrame() {
    let frame = PageBox(x0: 0, y0: 0, x1: .infinity, y1: -.infinity)
    let interior = PageBox(x0: 0.25, y0: 0.25, x1: 0.75, y1: 0.75)
    #expect(interior.within(frame) == PageBox(x0: .infinity, y0: -.infinity, x1: .infinity, y1: -.infinity))
}
