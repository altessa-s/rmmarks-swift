// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

import RMMarks
import Testing

private let unit = PageBox(x0: 0, y0: 0, x1: 1, y1: 1)
private let huge = Double(sign: .plus, exponent: 1023, significand: 1)

@Test func invertedBandCannotMatchThroughVerticalTolerance() {
    let band = PageBox(x0: 0, y0: 0.51, x1: 1, y1: 0.49)
    let line = [PlacedText(text: "word", box: unit)]
    #expect(MarkedText.passages(bands: [band], lines: [line], alone: [0: [line]]).isEmpty)
}

@Test func malformedWordsCannotChangeTheirNeighbours() {
    let line = [
        PlacedText(text: "valid", box: unit),
        PlacedText(text: "reversed", box: PageBox(x0: 0.9, y0: 0, x1: 0.1, y1: 1)),
        PlacedText(text: "unknown", box: PageBox(x0: .nan, y0: 0, x1: 1, y1: 1)),
    ]
    let valid = MarkedPassage(text: "valid", band: 0, place: unit)
    #expect(MarkedText.passages(bands: [unit], lines: [line]) == [valid])
    #expect(MarkedText.passages(bands: [unit], lines: [], alone: [0: [line]]) == [valid])
}

@Test func broughtIgnoresMalformedWordsAndStripFrames() {
    let inverted = PageBox(x0: 0.9, y0: 0, x1: 0.1, y1: 1)
    let line = [PlacedText(text: "word", box: unit)]
    let strips = [
        MarkStrip(onPage: unit, inSheet: inverted),
        MarkStrip(onPage: inverted, inSheet: unit),
        MarkStrip(onPage: unit, inSheet: unit),
    ]
    let mixed = line + [PlacedText(text: "invalid", box: inverted)]
    #expect(MarkedText.brought([mixed], through: strips, under: [4, 5, 6]) == [6: [line]])
}

@Test func malformedPassagesDoNotFormBlocks() {
    let invalid = PageBox(x0: 0.8, y0: -1, x1: 0.2, y1: 1)
    let boxes = [invalid, unit, PageBox(x0: 0, y0: 0, x1: 1, y1: .infinity)]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages) == [unit])
}

@Test func largeFiniteFrameCoordinatesRoundTrip() {
    let frame = PageBox(x0: -huge, y0: -huge, x1: 0, y1: huge)
    let outer = PageBox(x0: huge, y0: -huge, x1: huge, y1: huge)
    let inner = PageBox(x0: 2, y0: 0, x1: 2, y1: 1)
    #expect(outer.inside(frame) == inner)
    #expect(inner.within(frame) == outer)
    #expect(PageBox(x0: 0, y0: 0.5, x1: 1, y1: 0.75).within(frame).y1 == huge / 2)
}

@Test func largeFiniteMiddleStillBelongsToItsBandAndStrip() {
    let box = PageBox(x0: 0, y0: huge, x1: 1, y1: huge)
    let line = [PlacedText(text: "word", box: box)]
    let strips = [MarkStrip(onPage: unit, inSheet: PageBox(x0: 0, y0: 0, x1: 1, y1: huge))]
    #expect(MarkedText.passages(bands: [box], lines: [line]).map(\.text) == ["word"])
    #expect(MarkedText.brought([line], through: strips, under: [0])[0]?.first?.first?.box.y0 == 1)
}

@Test func overflowingLineHeightStillHasFiniteTolerance() {
    let line = [PlacedText(text: "tall", box: PageBox(x0: 0, y0: -huge, x1: 1, y1: huge))]
    let far = PageBox(x0: 0, y0: huge / 4, x1: 1, y1: huge / 4)
    #expect(MarkedText.passages(bands: [far], lines: [line]).isEmpty)
}

@Test func wideLineUsesTheSameWholeLineThreshold() {
    let line = [
        PlacedText(text: "first", box: PageBox(x0: -huge, y0: 0, x1: 0, y1: 1)),
        PlacedText(text: "last", box: PageBox(x0: huge * 0.875, y0: 0, x1: huge, y1: 1)),
    ]
    let band = PageBox(x0: -huge, y0: 0, x1: huge * 0.75, y1: 1)
    #expect(MarkedText.passages(bands: [band], lines: [line]).map(\.text) == ["first last"])
}

@Test func overflowingPassageHeightDoesNotJoinDistantBlocks() {
    let boxes = [
        PageBox(x0: 0, y0: -Double.greatestFiniteMagnitude, x1: 1, y1: -Double.greatestFiniteMagnitude),
        PageBox(x0: 0, y0: -huge / 8, x1: 1, y1: Double.greatestFiniteMagnitude),
    ]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages) == boxes)
}

@Test func tallPassageCanStillBridgeTwoEarlierBlocks() {
    let boxes = [
        PageBox(x0: 0, y0: 0, x1: 1, y1: 1),
        PageBox(x0: 0, y0: 3, x1: 1, y1: 4),
        PageBox(x0: 0, y0: 5, x1: 1, y1: 13),
    ]
    let passages = boxes.map { MarkedPassage(text: "word", band: 0, place: $0) }
    #expect(MarkedText.blocks(of: passages) == [PageBox(x0: 0, y0: 0, x1: 1, y1: 13)])
}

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

@Test func frameEdgesMapToTheirExactCoordinates() {
    let frame = PageBox(x0: -huge, y0: -10, x1: 1, y1: 0.1)
    #expect(unit.within(frame) == frame)
}

@Test func nonfiniteFrameEdgesPropagateAtZeroAndOne() {
    let corner = PageBox(x0: 0, y0: 1, x1: 0, y1: 1)
    for edge in [Double.nan, .infinity, -.infinity] {
        let frame = PageBox(x0: 0, y0: edge, x1: edge, y1: 1)
        let projected = corner.within(frame)
        #expect(projected.x0.isNaN && projected.x1.isNaN)
        #expect(projected.y0.isNaN && projected.y1.isNaN)
    }
}

@Test func infiniteFarEdgesKeepTheirSignAcrossTheFrame() {
    let frame = PageBox(x0: 0, y0: 0, x1: .infinity, y1: -.infinity)
    let interior = PageBox(x0: 0.25, y0: 0.25, x1: 0.75, y1: 0.75)
    #expect(interior.within(frame) == PageBox(x0: .infinity, y0: -.infinity, x1: .infinity, y1: -.infinity))
}
