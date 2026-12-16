import Testing
import GraphiteCore
import Graphite2D
import GraphiteDrawSprocket

@Suite struct DrawSprocketTests {
    let screen = GraphicsDevice.screen(width: 640, height: 480)

    private func attributes(depth: UInt32) -> DisplayAttributes {
        DisplayAttributes(displayWidth: 640, displayHeight: 480, displayBestDepth: depth)
    }

    @Test func callsNeedStartup() {
        let sprocket = DrawSprocket(screen: screen)
        #expect(throws: MacError.drawSprocketNotInitialized) { try sprocket.findBestContext(attributes(depth: 32)) }
        #expect(throws: MacError.drawSprocketNotInitialized) { try sprocket.fadeGammaOut() }
    }

    @Test func findsModesByDepthAndSize() throws {
        let sprocket = DrawSprocket(screen: screen)
        sprocket.startUp()
        #expect(try sprocket.findBestContext(attributes(depth: 16)).depth == 16)
        var any = attributes(depth: 8)
        any.displayDepthMask = .all
        #expect(try sprocket.findBestContext(any).depth == 32)
        #expect(throws: MacError.drawSprocketContextNotFound) { try sprocket.findBestContext(attributes(depth: 8)) }
        let large = DisplayAttributes(displayWidth: 800, displayHeight: 600)
        #expect(throws: MacError.drawSprocketContextNotFound) { try sprocket.userSelectContext(large) }
        #expect(try !sprocket.canUserSelectContext(any))
    }

    @Test func reservingAndStates() throws {
        let sprocket = DrawSprocket(screen: screen, displayID: 7)
        sprocket.startUp()
        let context = try sprocket.findBestContext(attributes(depth: 32))
        #expect(throws: MacError.drawSprocketContextNotReserved) { try context.frontBuffer() }
        #expect(throws: MacError.drawSprocketContextNotReserved) { try context.setState(.active) }
        var desired = attributes(depth: 32)
        desired.pageCount = 2
        try context.reserve(desired)
        #expect(throws: MacError.drawSprocketContextAlreadyReserved) { try context.reserve(desired) }
        #expect(try context.attributes().pageCount == 2)
        #expect(try context.displayID() == 7)
        #expect(context.state == .inactive)
        screen.pixels.fill(screen.bounds, with: 0xFFFF_FFFF)
        try context.setState(.active)
        #expect(screen.pixels.color(at: Point(v: 1, h: 1)) == .black)
        #expect(try context.frontBuffer().pixels === screen.pixels)
        try context.release()
        #expect(!context.isReserved)
        #expect(throws: MacError.drawSprocketContextNotReserved) { try context.release() }
    }

    @Test func otherDepthsArePresented() throws {
        let sprocket = DrawSprocket(screen: screen)
        sprocket.startUp()
        let context = try sprocket.findBestContext(attributes(depth: 16))
        try context.reserve(attributes(depth: 16))
        try context.setState(.active)
        let pixels = try #require(try context.frontBuffer().pixels)
        #expect(pixels.format == .rgb555)
        let point = Point(v: 3, h: 4)
        pixels.setColor(.white, at: point)
        #expect(screen.pixels.color(at: point) != .white)
        sprocket.present()
        #expect(screen.pixels.color(at: point) == .white)
    }

    @Test func gammaFades() throws {
        let sprocket = DrawSprocket(screen: screen)
        sprocket.startUp()
        var seen: [Int32] = []
        sprocket.fadeStepCount = 4
        sprocket.gammaDidChange = { seen.append($0.percent) }
        try sprocket.fadeGammaOut()
        #expect(seen == [75, 50, 25, 0])
        #expect(sprocket.gamma.apply(to: .white) == .black)
        try sprocket.fadeGammaIn()
        #expect(sprocket.gamma.isIdentity)
        try sprocket.fadeGamma(percent: 0, zeroColor: .white)
        #expect(sprocket.gamma.apply(to: .black) == .white)
        sprocket.shutDown()
        #expect(sprocket.gamma.isIdentity)
    }
}
