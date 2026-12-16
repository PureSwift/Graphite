// QuickTime's still-image importer: a file's picture, drawn into a port.
// PICT files only, the pictures Graphite's own Picture reads.

import GraphiteCore
import Graphite2D
import protocol Foundation.ContiguousBytes

/// GraphicsImportComponent.
public final class GraphicsImporter {

    private let picture: Picture

    /// The port GraphicsImportSetGWorld chose.
    public var port: Port?

    /// Where GraphicsImportSetBoundsRect has the image drawn; its natural
    /// bounds at first.
    public var boundsRect: Rect

    /// Decodes pictures' compressed images.
    public var decoder: (any PictureImageDecoder)?

    /// GetGraphicsImporterForFile, over a PICT file's bytes: its 512-byte
    /// header and picture.
    public init(file bytes: some ContiguousBytes) throws(MacError) {
        picture = try Picture(file: bytes)
        boundsRect = picture.frame
    }

    /// GraphicsImportGetNaturalBounds.
    public var naturalBounds: Rect { picture.frame }

    /// GraphicsImportDraw.
    public func draw() throws(MacError) {
        guard let port else { throw .parameter }
        picture.draw(in: port, destination: boundsRect, decoder: decoder)
    }
}
