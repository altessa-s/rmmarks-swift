// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

internal import CRMMarks

/// What stands under the bands of a marker: arithmetic over two lists of
/// boxes, and nothing else.
///
/// The bands come off the page the reader drew on; the text comes from
/// whoever read the page. Neither is this type's business — it is given
/// fractions of a page from both sides and answers which words the bands
/// cover, so the rules below can be tested on bare numbers rather than on
/// a render and an engine.
///
/// The grain is the caller's: hand it each line as one piece and a band
/// answers with whole lines; hand it a line's words and a band answers
/// with the words it covers. The vertical is always judged by the line —
/// a word's own box is cut to the letters, and a mark drawn a little high
/// or low is still that line's mark.
public enum MarkedText {
    /// How far past the middle of a line a band may sit and still be that
    /// line's mark, as a share of the line's height.
    ///
    /// The test is the line's middle, not the share of its height: a
    /// marker is drawn by hand and rides above or below the letters as
    /// often as over them, so what tells its own line from the one it
    /// grazed is whether it covers the middle. The middle decides every
    /// case one way where the share needs two thresholds to decide them:
    /// a thin band over a tall hand-written line covers 41 % of its height
    /// and means it, and the second stroke over a two-line heading covers
    /// 41 % of the line above and means nothing by it — but the first
    /// contains its line's middle and the second does not.
    ///
    /// The tolerance is for the band that stops a hair short, and it has
    /// to stay small: the second stroke of a two-line heading, reaching up
    /// at the first line, comes within nine hundredths of that line's
    /// height of a middle it does *not* mark.
    static let pastTheMiddle = RMM_PAST_THE_MIDDLE

    /// From how much of a line's width a band takes the line entire.
    ///
    /// A drag along a line overshoots its last word about as often as it
    /// stops a letter short, and word boxes leave gaps between them. Below
    /// this the band is read as pointing at particular words.
    static let wholeLine = RMM_WHOLE_LINE

    /// How much of a piece's width a band must cover to take it.
    ///
    /// Half: a band that stops in the middle of a word was aimed at that
    /// word, and one that clips its first letters on the way past was not.
    static let leastWidth = RMM_LEAST_WIDTH

    /// How much of the narrower of the two — the band or the piece — they
    /// must share for the band to be over the piece at all.
    ///
    /// Not "they overlap": on a two-column page, a band over the first word
    /// of the right-hand column can reach a few thousandths of the page into
    /// the last word of the left-hand line, and would bring that word back in
    /// front of the sentence it marks. Against the narrower of the two,
    /// because the question is different at each end: a short band over a
    /// long line spends all of itself on it, and a long band over a short
    /// word covers the word entire.
    static let leastTouch = RMM_LEAST_TOUCH

    /// How far below one passage the next may begin and still stand in the
    /// same block, as a share of the first passage's own height.
    ///
    /// Three quarters of a line. Read against the passage's own height
    /// rather than as a distance down the page, because the gap that joins
    /// two lines of a heading is the gap that separates two paragraphs of
    /// small print, and a fixed number cannot be both.
    static let withinALine = RMM_WITHIN_A_LINE

    /// The passages the bands cover, in reading order.
    ///
    /// `lines` is the page's lines in reading order, each as the pieces it
    /// is made of. One band is one passage: a drag is a single gesture, and
    /// what it covers is one thing the reader meant to keep, whether the
    /// engine read it as one line or as three. In justified print one
    /// marked line of three words can come back from the engine as three
    /// observations, one per word, because the gaps
    /// between the words are wide — and three passages out of that would be
    /// three quotations of a sentence nobody wrote in pieces.
    ///
    /// `alone` is the same page read a second time, band by band, with each
    /// band cut out and read on its own — the lines of that reading brought
    /// back to the page's own fractions, under the band they were read for.
    /// A band read twice is quoted from the page, which has the context an
    /// engine reads a script and a word by, and carries the other reading
    /// as its second (`MarkedPassage.second`); a band the page says nothing
    /// about is quoted from its cut, which is the only reading there is.
    ///
    /// A band that covers nothing answers with nothing: the reader marked a
    /// drawing, or neither reading found words there.
    public static func passages(
        bands: [PageBox],
        lines: [[PlacedText]],
        alone: [Int: [[PlacedText]]] = [:]
    ) -> [MarkedPassage] {
        guard !bands.isEmpty else { return [] }

        let keys = alone.keys.sorted()
        let groups = CLineGroups([lines] + keys.map { alone[$0] ?? [] })
        defer { groups.deallocate() }
        let readings = keys.indices.map { index in
            rmm_band_reading(
                band: keys[index], lines: groups.lines(of: index + 1), line_count: groups.count(of: index + 1)
            )
        }
        let boxes = bands.map(\.c)
        var result: UnsafeMutablePointer<rmm_passages>?
        let status = boxes.withUnsafeBufferPointer { boxes in
            readings.withUnsafeBufferPointer { readings in
                rmm_text_passages(
                    boxes.baseAddress, boxes.count, groups.lines(of: 0), groups.count(of: 0),
                    readings.baseAddress, readings.count, &result, nil
                )
            }
        }

        guard status == RMM_OK, let result else { return [] }

        defer { rmm_passages_free(result) }
        let passages = result.pointee
        return (0..<passages.count).map { MarkedPassage(passages.items[$0]) }
    }

    /// The passages gathered into blocks: what was marked line after line
    /// is one thing marked.
    ///
    /// A reader running a marker down a paragraph draws a stroke per line,
    /// and four strokes down four lines are one passage to look at, not
    /// four. Two passages belong to one block when they stand within a
    /// line of each other and overlap sideways. The blocks come back in
    /// reading order, each the box its passages take together — what a
    /// picture of the marked text has to hold.
    ///
    /// A passage joins every block it reaches, not the first one it finds,
    /// and it keeps joining until nothing more will: a block swallowed
    /// sideways widens the box that is growing, and the wider box reaches
    /// blocks the passage alone did not. Taking only the first match hands
    /// back two blocks lying over one corner of the page — one picture of
    /// the marked text drawn twice — and which two depends on the order the
    /// passages happened to arrive in.
    public static func blocks(of passages: [MarkedPassage]) -> [PageBox] {
        let places = passages.map { passage in
            rmm_marked_passage(
                text: rmm_str(), band: passage.band, place: passage.place.c,
                second: rmm_str(), again: nil, again_count: 0
            )
        }
        var result: UnsafeMutablePointer<rmm_blocks>?
        let status = places.withUnsafeBufferPointer { rmm_text_blocks($0.baseAddress, $0.count, &result, nil) }

        guard status == RMM_OK, let result else { return [] }

        defer { rmm_blocks_free(result) }
        let blocks = result.pointee
        return (0..<blocks.count).map { PageBox(blocks.items[$0]) }
    }

    /// The same, for a caller holding a reading rather than an engine's
    /// finer answer: every line is one piece, so a band over any part of a
    /// line hands back the line.
    public static func passages(
        bands: [PageBox],
        reading lines: [RecognizedLine]
    ) -> [MarkedPassage] {
        passages(bands: bands, lines: lines.map { [PlacedText($0)] })
    }

    /// The words read in a stacked picture, brought back onto the page
    /// they were cut from, under the band each strip was cut for.
    ///
    /// A line belongs to the strip its own middle stands in. A strip is a
    /// band with air around it, so the line above or below can reach over
    /// the rule into the picture — with an edge, never with its middle.
    /// `numbered` names the band each strip was cut for, in the order the
    /// strips came back; a strip the host could not cut is not there, and
    /// the numbers keep the rest straight. The two are paired before
    /// anything is looked for, so a strip with no number of its own is not
    /// a strip at all — should the host ever hand back more strips than
    /// numbers, the lines standing in the unnamed ones are dropped rather
    /// than filed under a band that did not ask for them.
    ///
    /// The middle is the whole line's, not its first piece's. A caller who
    /// hands a line over as the words it is made of has given boxes cut to
    /// the letters, and the first word of a line is the one least likely to
    /// carry a descender: judged by that box alone a line sitting on a rule
    /// would be handed to the strip above the one it belongs to.
    public static func brought(
        _ lines: [[PlacedText]], through strips: [MarkStrip], under numbered: [Int]
    ) -> [Int: [[PlacedText]]] {
        guard !lines.isEmpty else { return [:] }

        let groups = CLineGroups([lines])
        defer { groups.deallocate() }
        let cut = strips.map { rmm_mark_strip(on_page: $0.onPage.c, in_sheet: $0.inSheet.c) }
        var result: UnsafeMutablePointer<rmm_readings>?
        let status = cut.withUnsafeBufferPointer { cut in
            numbered.withUnsafeBufferPointer { numbered in
                rmm_text_brought(
                    groups.lines(of: 0), groups.count(of: 0), cut.baseAddress, cut.count,
                    numbered.baseAddress, numbered.count, &result, nil
                )
            }
        }

        guard status == RMM_OK, let result else { return [:] }

        defer { rmm_readings_free(result) }
        let readings = result.pointee
        var found: [Int: [[PlacedText]]] = [:]

        for index in 0..<readings.count {
            let reading = readings.items[index]
            found[reading.band, default: []] += placedLines(reading.lines, count: reading.line_count)
        }

        return found
    }
}
