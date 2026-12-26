// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

// The crossing into rmmarks-lib: its boxes and strings as Swift values, and
// Swift lines laid out the way it reads them. rmmarks-lib borrows its inputs
// for the length of one call and hands back results it owns, so everything
// here is copied across once in each direction and nothing outlives a call.
internal import CRMMarks

extension PageBox {
    /// The box as rmmarks-lib's `rmm_page_box`.
    var c: rmm_page_box {
        rmm_page_box(x0: x0, y0: y0, x1: x1, y1: y1)
    }

    /// Creates a box from rmmarks-lib's `rmm_page_box`.
    init(_ box: rmm_page_box) {
        self.init(x0: box.x0, y0: box.y0, x1: box.x1, y1: box.y1)
    }
}

extension String {
    /// Creates a string from a counted rmmarks-lib string, or returns `nil`
    /// when its bytes are absent, which is how rmmarks-lib says "no string".
    init?(_ text: rmm_str) {
        guard let bytes = text.bytes,
            let value = String(validating: UnsafeRawBufferPointer(start: bytes, count: text.length), as: UTF8.self)
        else { return nil }

        self = value
    }
}

extension PlacedText {
    /// Creates placed text from rmmarks-lib's `rmm_placed_text`.
    init(_ piece: rmm_placed_text) {
        self.init(text: String(piece.text) ?? "", box: PageBox(piece.box))
    }
}

extension MarkedPassage {
    /// Creates a passage from rmmarks-lib's `rmm_marked_passage`.
    init(_ passage: rmm_marked_passage) {
        self.init(
            text: String(passage.text) ?? "",
            band: passage.band,
            place: PageBox(passage.place),
            second: String(passage.second),
            again: (0..<passage.again_count).map { passage.again[$0] }
        )
    }
}

/// The lines of a C result as Swift lines of placed text.
func placedLines(_ lines: UnsafePointer<rmm_line>?, count: Int) -> [[PlacedText]] {
    guard let lines else { return [] }

    return (0..<count).map { index in
        let line = lines[index]
        return (0..<line.count).map { PlacedText(line.pieces[$0]) }
    }
}

/// Groups of Swift lines copied into the flat, counted arrays rmmarks-lib
/// reads: one block of text bytes, one of pieces pointing into it, and one
/// of lines pointing into the pieces.
///
/// Built for one call and deallocated when it returns: rmmarks-lib keeps no
/// pointer to its inputs past the call.
struct CLineGroups {
    /// Every piece's UTF-8 text followed by a NUL, end to end.
    private let bytes: UnsafeMutablePointer<CChar>
    /// Every piece of every line of every group, in order.
    private let pieces: UnsafeMutablePointer<rmm_placed_text>
    /// Every line of every group, in order; each points into `pieces`.
    private let lines: UnsafeMutablePointer<rmm_line>
    /// Where each group's lines start in `lines`, and how many there are.
    private let groups: [(start: Int, count: Int)]

    /// Copies `groups` into C arrays; call `deallocate()` when done.
    init(_ groups: [[[PlacedText]]]) {
        var byteCount = 0
        var pieceCount = 0
        var lineCount = 0

        for group in groups {
            lineCount += group.count

            for line in group {
                pieceCount += line.count

                for piece in line { byteCount += piece.text.utf8.count + 1 }
            }
        }

        // Never empty, so a zero count still gets a valid pointer.
        bytes = .allocate(capacity: max(byteCount, 1))
        pieces = .allocate(capacity: max(pieceCount, 1))
        lines = .allocate(capacity: max(lineCount, 1))

        var nextByte = 0
        var nextPiece = 0
        var nextLine = 0
        var ranges: [(start: Int, count: Int)] = []

        for group in groups {
            ranges.append((nextLine, group.count))

            for line in group {
                let firstPiece = nextPiece

                for piece in line {
                    let start = nextByte

                    for unit in piece.text.utf8 {
                        bytes[nextByte] = CChar(bitPattern: unit)
                        nextByte += 1
                    }

                    bytes[nextByte] = 0
                    nextByte += 1
                    let text = rmm_str(bytes: bytes + start, length: nextByte - start - 1)
                    (pieces + nextPiece).initialize(to: rmm_placed_text(text: text, box: piece.box.c))
                    nextPiece += 1
                }

                (lines + nextLine).initialize(to: rmm_line(pieces: pieces + firstPiece, count: line.count))
                nextLine += 1
            }
        }

        self.groups = ranges
    }

    /// The first line of group `index`, for passing to rmmarks-lib.
    func lines(of index: Int) -> UnsafePointer<rmm_line> {
        UnsafePointer(lines + groups[index].start)
    }

    /// The number of lines in group `index`.
    func count(of index: Int) -> Int {
        groups[index].count
    }

    /// Releases the C arrays; the pointers handed out are invalid afterwards.
    func deallocate() {
        bytes.deallocate()
        pieces.deallocate()
        lines.deallocate()
    }
}
