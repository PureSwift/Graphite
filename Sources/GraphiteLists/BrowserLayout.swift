// Where the parts of a data browser are: its header, its rows and its scroll
// bars, and in each cell the triangle, the icon and the text.

import GraphiteCore

/// A data browser's list, laid out in its bounds.
public struct BrowserLayout: Hashable, Sendable {

    public static var barThickness: Int16 { 15 }

    /// The columns' titles; empty if they have no height.
    public let header: Rect
    /// Where the rows are seen.
    public let list: Rect
    public let verticalBar: Rect?
    public let horizontalBar: Rect?

    /// Lays a list out. `inset` moves the ends of the scroll bars: the
    /// horizontal one's by its left and right, the vertical one's by its top
    /// and bottom.
    public init(bounds: Rect, hasFrame: Bool, headerHeight: Int16, hasVerticalBar: Bool, hasHorizontalBar: Bool,
                inset: Rect = Rect(left: 0, top: 0, right: 0, bottom: 0)) {
        let edge: Int16 = hasFrame ? 1 : 0
        let left = bounds.left &+ edge, top = bounds.top &+ edge
        let right = max(left, bounds.right &- edge), bottom = max(top, bounds.bottom &- edge)
        let across = hasVerticalBar ? max(left, right &- Self.barThickness) : right
        let down = hasHorizontalBar ? max(top, bottom &- Self.barThickness) : bottom
        let titles = min(down, top &+ max(0, headerHeight))
        header = Rect(left: left, top: top, right: across, bottom: titles)
        list = Rect(left: left, top: titles, right: across, bottom: down)
        func bar(_ rect: Rect) -> Rect? { rect.right > rect.left && rect.bottom > rect.top ? rect : nil }
        verticalBar = hasVerticalBar
            ? bar(Rect(left: across, top: top &+ inset.top, right: right, bottom: down &- inset.bottom)) : nil
        horizontalBar = hasHorizontalBar
            ? bar(Rect(left: left &+ inset.left, top: down, right: across &- inset.right, bottom: bottom)) : nil
    }
}

/// The spaces in a data browser's cells, numbered as DataBrowserMetric.
public struct BrowserMetrics: Hashable, Sendable {

    public enum Name: UInt32, CaseIterable, Sendable {
        /// From a cell's sides to what is in it.
        case contentInset = 1
        case iconAndTextGap
        /// From the side of a disclosure column to its triangles.
        case disclosureEdgeInset
        case triangleAndContentGap
        /// How much farther in each level of containers is.
        case depthGap
    }

    private var own: [Name: Double] = [:]

    public init() {}

    /// What a space is until the program sets it.
    public static func standard(_ name: Name) -> Double {
        switch name {
        case .contentInset: return 6
        case .iconAndTextGap: return 4
        case .disclosureEdgeInset: return 4
        case .triangleAndContentGap: return 4
        case .depthGap: return 16
        }
    }

    public func isStandard(_ name: Name) -> Bool { own[name] == nil }

    /// Setting nil brings the standard space back.
    public subscript(_ name: Name) -> Double? {
        get { own[name] ?? Self.standard(name) }
        set { own[name] = newValue }
    }

    fileprivate func space(_ name: Name) -> Int16 { Int16(clamping: Int((own[name] ?? Self.standard(name)).rounded())) }
}

/// A cell of a data browser, with its parts.
public struct BrowserCell: Hashable, Sendable {

    public static var iconSize: Int16 { 16 }
    public static var triangleSize: Int16 { 12 }

    /// All of the cell.
    public let enclosing: Rect
    /// Without the spaces at its sides, and the triangle.
    public let content: Rect
    /// Nil if the column has no triangles.
    public let triangle: Rect?
    /// Nil if the cell shows no icon.
    public let icon: Rect?
    /// What the icon leaves.
    public let text: Rect

    /// Lays a cell out. `depth` is nil outside the disclosure column;
    /// `rowHeight` is what a triangle is centered in, at the cell's top, when
    /// rows grow taller to open.
    public init(enclosing: Rect, metrics: BrowserMetrics, depth: Int? = nil, hasIcon: Bool = false, rowHeight: Int16? = nil) {
        func centered(_ size: Int16, in height: Int16) -> Int16 {
            enclosing.top &+ (height &- size) / 2
        }
        let height = enclosing.bottom &- enclosing.top, inset = metrics.space(.contentInset)
        var left = enclosing.left &+ inset
        if let depth {
            let edge = Int(enclosing.left) + Int(metrics.space(.disclosureEdgeInset)) + depth * Int(metrics.space(.depthGap))
            let start = Int16(clamping: edge), top = centered(Self.triangleSize, in: rowHeight ?? height)
            triangle = Rect(left: start, top: top, right: start &+ Self.triangleSize, bottom: top &+ Self.triangleSize)
            left = start &+ Self.triangleSize &+ metrics.space(.triangleAndContentGap)
        } else {
            triangle = nil
        }
        let right = max(left, enclosing.right &- inset)
        self.enclosing = enclosing
        content = Rect(left: left, top: enclosing.top, right: right, bottom: enclosing.bottom)
        guard hasIcon else {
            icon = nil
            text = content
            return
        }
        let top = centered(Self.iconSize, in: height)
        let place = Rect(left: left, top: top, right: left &+ Self.iconSize, bottom: top &+ Self.iconSize)
        icon = place
        text = Rect(left: min(right, place.right &+ metrics.space(.iconAndTextGap)), top: enclosing.top,
                    right: right, bottom: enclosing.bottom)
    }
}
