// A routine's procedure information: the 32-bit ProcInfoType that tells
// the Mixed Mode Manager how a routine takes its parameters and gives its
// result. The layout is Inside Macintosh: PowerPC System Software's,
// "Procedure Information": a calling convention in bits 0-3, then a result
// size in bits 4-5, then fields that depend on the convention.

/// How many bytes a parameter, result or selector takes.
public enum ValueSize: UInt8, CaseIterable, Hashable, Sendable {

    case none = 0, one = 1, two = 2, four = 3

    public var byteCount: Int {
        switch self {
        case .none: 0
        case .one: 1
        case .two: 2
        case .four: 4
        }
    }
}

/// The calling conventions a procedure information names.
public enum CallingConvention: UInt8, CaseIterable, Hashable, Sendable {
    case pascalStackBased = 0
    case cStackBased = 1
    case registerBased = 2
    case thinkCStackBased = 5
    case d0DispatchedPascalStackBased = 8
    case d0DispatchedCStackBased = 9
    case d1DispatchedPascalStackBased = 12
    case stackDispatchedPascalStackBased = 14
    case specialCase = 15
}

/// A 680x0 register, or a condition code bit, as procedure information
/// encodes it.
public enum M68kRegister: UInt8, CaseIterable, Hashable, Sendable {
    case d0 = 0, d1 = 1, d2 = 2, d3 = 3
    case a0 = 4, a1 = 5, a2 = 6, a3 = 7
    case d4 = 8, d5 = 9, d6 = 10, d7 = 11
    case a4 = 12, a5 = 13, a6 = 14
    case conditionC = 16, conditionV = 17, conditionZ = 18, conditionN = 19, conditionX = 20
}

/// The routines whose conventions no procedure information can spell out,
/// which the Mixed Mode Manager knows by number.
public enum SpecialCase: UInt8, CaseIterable, Hashable, Sendable {
    /// Also the caret hook.
    case highHook = 0
    case eolHook = 1
    /// Also the TextWidth hook.
    case widthHook = 2
    case nWidthHook = 3
    case drawHook = 4
    case hitTestHook = 5
    case teFindWord = 6
    case protocolHandler = 7
    case socketListener = 8
    case teRecalc = 9
    case teDoText = 10
    case gneFilterProc = 11
    case mBarHook = 12
}

/// Where a dispatched routine's selector comes from.
public enum SelectorLocation: Hashable, Sendable {
    case d0, d1, stack
}

/// A register-based routine's parameter.
public struct RegisterParameter: Hashable, Sendable {

    public var size: ValueSize

    public var register: M68kRegister

    public init(size: ValueSize, register: M68kRegister) {
        self.size = size
        self.register = register
    }
}

/// Procedure information that Graphite won't take as it stands.
public enum ProcedureInformationError: Error, Hashable, Sendable {

    /// Bits 0-3 name no calling convention.
    case unknownCallingConvention(UInt8)

    /// Special case bits that name no special case.
    case unknownSpecialCase(UInt8)

    /// Bits set past the last parameter: after a parameter of no size, or
    /// above a special case's number. The Mixed Mode Manager reads up to
    /// the first parameter of no size, so it would ignore them.
    case bitsAfterParameters(UInt32)

    /// A register-based result of no size in a register that isn't D0, or
    /// a result in a condition code bit given a size.
    case resultLocation(M68kRegister)

    /// A result register code that names no register.
    case unknownRegister(UInt8)
}

/// A routine's procedure information, as Mixed Mode encodes it.
public struct ProcedureInformation: RawRepresentable, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// What the bits say, laid out.
    public enum Layout: Hashable, Sendable {

        /// Parameters on the stack, in the order they're declared: Pascal,
        /// C or THINK C.
        case stack(CallingConvention, result: ValueSize, parameters: [ValueSize])

        /// Parameters in registers D0-D3 and A0-A3, and the result in any
        /// register or condition code bit.
        case registers(result: ValueSize, resultRegister: M68kRegister, parameters: [RegisterParameter])

        /// A selector, then parameters on the stack.
        case dispatched(CallingConvention, selector: SelectorLocation, selectorSize: ValueSize,
                        result: ValueSize, parameters: [ValueSize])

        case specialCase(SpecialCase)
    }

    public static let maximumStackParameters = 13
    public static let maximumDispatchedParameters = 12
    public static let maximumRegisterParameters = 4

    /// The layout, if the bits make one.
    public func layout() throws(ProcedureInformationError) -> Layout {
        let code = UInt8(rawValue & 0xF)
        guard let convention = CallingConvention(rawValue: code) else {
            throw .unknownCallingConvention(code)
        }
        let result = ValueSize(rawValue: UInt8(rawValue >> 4 & 3))!
        switch convention {
        case .pascalStackBased, .cStackBased, .thinkCStackBased:
            return .stack(convention, result: result, parameters: try Self.sizes(rawValue, from: 6))
        case .d0DispatchedPascalStackBased, .d0DispatchedCStackBased,
             .d1DispatchedPascalStackBased, .stackDispatchedPascalStackBased:
            let location: SelectorLocation = switch convention {
            case .d1DispatchedPascalStackBased: .d1
            case .stackDispatchedPascalStackBased: .stack
            default: .d0
            }
            return .dispatched(convention, selector: location,
                               selectorSize: ValueSize(rawValue: UInt8(rawValue >> 6 & 3))!,
                               result: result, parameters: try Self.sizes(rawValue, from: 8))
        case .registerBased:
            let code = UInt8(rawValue >> 6 & 0x1F)
            guard let register = M68kRegister(rawValue: code) else { throw .unknownRegister(code) }
            let isCondition = register.rawValue >= M68kRegister.conditionC.rawValue
            // Apple: a result in a condition code bit has size 0; otherwise
            // a routine with no result leaves the location 0.
            if isCondition ? result != .none : (result == .none && register != .d0) {
                throw .resultLocation(register)
            }
            var parameters: [RegisterParameter] = []
            var shift: UInt32 = 11
            while shift + 5 <= 32 {
                let field = rawValue >> shift & 0x1F
                guard let size = ValueSize(rawValue: UInt8(field & 3)), size != .none else { break }
                parameters.append(RegisterParameter(size: size, register: M68kRegister(rawValue: UInt8(field >> 2))!))
                shift += 5
            }
            let rest = shift >= 32 ? 0 : rawValue >> shift
            guard rest == 0 else { throw .bitsAfterParameters(rest << shift) }
            return .registers(result: result, resultRegister: register, parameters: parameters)
        case .specialCase:
            let number = UInt8(rawValue >> 4 & 0x3F)
            guard let special = SpecialCase(rawValue: number) else { throw .unknownSpecialCase(number) }
            let rest = rawValue >> 10
            guard rest == 0 else { throw .bitsAfterParameters(rest << 10) }
            return .specialCase(special)
        }
    }

    /// Two-bit sizes from a bit up, to the first of no size.
    private static func sizes(_ value: UInt32, from start: UInt32) throws(ProcedureInformationError) -> [ValueSize] {
        var sizes: [ValueSize] = []
        var shift = start
        while shift < 32 {
            let size = ValueSize(rawValue: UInt8(value >> shift & 3))!
            if size == .none { break }
            sizes.append(size)
            shift += 2
        }
        let rest = shift >= 32 ? 0 : value >> shift
        guard rest == 0 else { throw .bitsAfterParameters(rest << shift) }
        return sizes
    }

    /// Procedure information for a stack-based routine.
    public static func stack(_ convention: CallingConvention = .cStackBased, result: ValueSize = .none,
                             parameters: [ValueSize] = []) -> ProcedureInformation {
        precondition([.pascalStackBased, .cStackBased, .thinkCStackBased].contains(convention))
        precondition(parameters.count <= maximumStackParameters && !parameters.contains(.none))
        var value = UInt32(convention.rawValue) | UInt32(result.rawValue) << 4
        for (index, size) in parameters.enumerated() {
            value |= UInt32(size.rawValue) << (6 + 2 * UInt32(index))
        }
        return ProcedureInformation(rawValue: value)
    }
}
