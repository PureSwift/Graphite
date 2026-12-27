import GraphiteCore
@testable import GraphiteControls
import Testing

// What a control's host is told of its changes. The order, and that a value
// out of the range and the same title are told of, are what Mac OS X 10.5.8
// sent a view (ReferenceTests/Carbon, HIView-macos-10.5.8-ppc.txt).

@Suite struct ControlChangeTests {

    private final class Log {
        var names: [ObjectIdentifier: String] = [:]
        var lines: [String] = []

        func take() -> String {
            defer { lines = [] }
            return lines.joined(separator: " ")
        }
    }

    private let log = Log()
    private let list = ControlList()
    private let a: Control, b: Control

    init() throws {
        let log = log
        func make(_ name: String) -> Control {
            let made = Control(bounds: Rect(top: 0, left: 0, bottom: 20, right: 20), definition: StandardControlDefinition())
            made.supportsEmbedding = true
            log.names[ObjectIdentifier(made)] = name
            made.changeHandler = { control, change in
                func name(_ control: Control) -> String { log.names[ObjectIdentifier(control)] ?? "?" }
                let what: String
                switch change {
                case .value: what = "value"
                case .title: what = "title"
                case .hilite(let old): what = "hilite \(old.rawValue)>\(control.hilitedPart.rawValue)"
                case .enabled: what = "enabled"
                case .activity: what = "activity"
                case .visibility: what = "visibility"
                case .added(let other): what = "added \(name(other))"
                case .removing(let other): what = "removing \(name(other))\(other.superControl === control ? "" : " gone")"
                }
                log.lines.append("\(name(control)):\(what)")
            }
            return made
        }
        try list.createRoot()
        (a, b) = (make("a"), make("b"))
        list.add(a)
        list.add(b)
    }

    @Test func embedding() throws {
        try list.embed(b, in: a)
        #expect(log.take() == "a:added b")
        try list.embed(b, in: #require(list.root))
        #expect(log.take() == "a:removing b")
    }

    @Test func states() throws {
        try list.embed(b, in: a)
        _ = log.take()
        a.hide()
        #expect(log.take() == "b:visibility a:visibility")
        a.hide()
        b.hide()
        #expect(log.take() == "")
        a.show()
        #expect(log.take() == "a:visibility")
        b.show()
        #expect(log.take() == "b:visibility")
        a.disable()
        #expect(log.take() == "a:enabled b:enabled")
        b.disable()
        #expect(log.take() == "")
        a.enable()
        #expect(log.take() == "a:enabled")
        a.deactivate()
        #expect(log.take() == "a:activity b:activity")
        a.activate()
        #expect(log.take() == "a:activity b:activity")
    }

    @Test func values() {
        a.value = 5
        #expect(log.take() == "a:value")
        #expect(a.value == 0)
        a.maximum = 100
        #expect(log.take() == "a:value")
        a.value = 50
        a.value = 50
        #expect(log.take() == "a:value")
        a.title = "Hello"
        a.title = "Hello"
        #expect(log.take() == "a:title a:title")
        a.hilite(ControlPart(1))
        a.hilite(ControlPart(1))
        #expect(log.take() == "a:hilite 0>1")
    }
}
