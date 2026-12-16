// InputSprocket's result codes.

import GraphiteCore

public extension MacError {

    /// kISpSystemInactiveErr: ISpInit hasn't been called.
    static var inputSprocketInactive: MacError { MacError(-30425) }
    /// kISpSystemActiveErr: ISpInit has been called already.
    static var inputSprocketActive: MacError { MacError(-30427) }
}
