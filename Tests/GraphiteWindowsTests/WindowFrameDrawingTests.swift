import Foundation
import GraphiteCore
import Graphite2D
import GraphiteControls
import GraphiteWindows
import Testing

/// The frame, scroll bars and grow box drawn pixel for pixel as Mac OS 9.2.2
/// drew them (ReferenceTests/Retro68/WindowFrame-macos-9.2.2-ppc.txt).
@Suite struct WindowFrameDrawingTests {

    private struct Picture {
        var name: String
        var structure: Rect
        var content: Rect
        /// From two pixels outside the structure.
        var rows: [[UInt32]]
    }

    private static let pictures: [Picture] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/WindowFrame-macos-9.2.2-ppc.txt"))
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\r", omittingEmptySubsequences: false)
        var pictures: [Picture] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard let colon = line.range(of: ": structure (") else { continue }
            let numbers = line[colon.upperBound...].split(whereSeparator: { !$0.isNumber }).map { Int16($0)! }
            let height = Int(numbers[9])
            let rows = lines[index ..< index + height].map { row in
                row.split(separator: " ").flatMap { run -> [UInt32] in
                    let parts = run.split(separator: "*")
                    return [UInt32](repeating: UInt32(parts[1], radix: 16)!, count: Int(parts[0])!)
                }
            }
            index += height
            pictures.append(Picture(name: String(line[..<colon.lowerBound]),
                                    structure: Rect(top: numbers[0], left: numbers[1], bottom: numbers[2], right: numbers[3]),
                                    content: Rect(top: numbers[4], left: numbers[5], bottom: numbers[6], right: numbers[7]),
                                    rows: rows))
        }
        return pictures
    }()

    /// What the probe set up for each of a window's five pictures.
    private static let states: [(isActive: Bool, appearance: PlatinumScrollBar.Appearance,
                                 maximum: Int32, down: Int32, across: Int32)] = [
        (true, .disabled, 0, 0, 0),
        (true, .active, 0, 0, 0),
        (true, .active, 100, 0, 0),
        (true, .active, 100, 50, 100),
        (false, .inactive, 100, 50, 100),
    ]

    @Test func theCaptureHasTenPictures() {
        #expect(Self.pictures.count == 10)
    }

    @Test(arguments: 0 ..< 10) func theWindowIsDrawnAsCaptured(_ index: Int) throws {
        let picture = Self.pictures[index]
        let state = Self.states[index % 5]
        let structure = picture.structure, content = picture.content
        let pixels = PixelBuffer(bounds: structure, format: .argb32)
        pixels.fill(structure, with: pixels.value(for: .white))
        let port = Port(pixels: pixels)

        // "untitled" had a break of 56; an empty title none.
        let frame = PlatinumDocumentFrame(isActive: state.isActive, titleGap: index < 5 ? 56 : 0)
        frame.draw(structure: structure, in: port)
        let down = PlatinumScrollBar(appearance: state.appearance, value: state.down, maximum: state.maximum)
        down.draw(bounds: Rect(top: content.top - 1, left: content.right - 15,
                               bottom: content.bottom - 14, right: content.right + 1), in: port)
        let across = PlatinumScrollBar(appearance: state.appearance, value: state.across, maximum: state.maximum)
        across.draw(bounds: Rect(top: content.bottom - 15, left: content.left - 1,
                                 bottom: content.bottom + 1, right: content.right - 14), in: port)
        PlatinumDocumentFrame.drawGrowBox(contentBounds: content, isActive: state.isActive, in: port)

        // The title's text is in Charcoal, which isn't here to draw.
        let title = frame.titleArea(of: structure)
        var differences: [String] = []
        for v in structure.top ..< structure.bottom {
            for h in structure.left ..< structure.right {
                let point = Point(v: v, h: h)
                let row = Int(v - structure.top), column = Int(h - structure.left)
                // Behind the window show the shadow's two ends.
                if column == structure.width - 1 && row < 2 || row == structure.height - 1 && column < 2 { continue }
                if title.contains(point) { continue }
                let expected = picture.rows[row + 2][column + 2]
                let drawn = pixels.value(at: point)! & 0xFFFFFF
                if drawn != expected {
                    differences.append("(\(row), \(column)) \(String(drawn, radix: 16)) not \(String(expected, radix: 16))")
                }
            }
        }
        #expect(differences.isEmpty, "\(picture.name): \(differences.count) pixels, \(differences.prefix(8))")
    }
}

@Suite struct WindowGrowBoxTests {

    private let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))

    /// A window of a definition with its content all black, and the corner
    /// of it that isn't once its grow box is drawn.
    private func drawn(_ definition: any WindowDefinition, _ attributes: WindowAttributes, clip: Rect? = nil) throws -> Rect {
        let window = try manager.newWindow(windowClass: .document, attributes: attributes,
                                           bounds: Rect(top: 100, left: 100, bottom: 160, right: 180), definition: definition)
        window.show()
        let content = window.port.portRect
        window.pixels.fill(content, with: window.pixels.value(for: .black))
        if let clip { window.port.clipRegion = Region(rect: clip) }
        window.drawGrowBox(isActive: true)
        var changed = Region()
        for v in content.top ..< content.bottom {
            for h in content.left ..< content.right where window.pixels.value(at: Point(v: v, h: h)) != window.pixels.value(for: .black) {
                changed = changed.union(Region(rect: Rect(top: v, left: h, bottom: v + 1, right: h + 1)))
            }
        }
        return changed.bounds
    }

    @Test func aClassicDocumentWindowHasItInItsCorner() throws {
        let classic = try #require(ClassicWindowDefinition(procID: 0))
        #expect(try drawn(classic, [.resizable]) == Rect(top: 46, left: 66, bottom: 60, right: 80))
    }

    @Test func itIsDrawnWhereThePortIsClippedTo() throws {
        let classic = try #require(ClassicWindowDefinition(procID: 0))
        #expect(try drawn(classic, [.resizable], clip: Rect(top: 50, left: 0, bottom: 60, right: 80))
            == Rect(top: 50, left: 66, bottom: 60, right: 80))
    }

    @Test func aWindowThatDoesNotGrowHasNone() throws {
        let classic = try #require(ClassicWindowDefinition(procID: 4))
        #expect(try drawn(classic, []).isEmpty)
    }

    /// The theme's frame has the grow box itself.
    @Test func theThemesWindowDrawsNothingInItsContent() throws {
        #expect(try drawn(ThemeWindowDefinition(), [.resizable]).isEmpty)
    }
}
