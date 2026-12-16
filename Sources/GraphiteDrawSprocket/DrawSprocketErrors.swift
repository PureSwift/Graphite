// DrawSprocket's result codes.

import GraphiteCore

public extension MacError {

    /// kDSpNotInitializedErr: DSpStartup hasn't been called.
    static var drawSprocketNotInitialized: MacError { MacError(-30440) }
    /// kDSpSystemSWTooOldErr.
    static var drawSprocketSystemTooOld: MacError { MacError(-30441) }
    /// kDSpInvalidContextErr: a context that is no more.
    static var drawSprocketInvalidContext: MacError { MacError(-30442) }
    /// kDSpInvalidAttributesErr: attributes that can't be.
    static var drawSprocketInvalidAttributes: MacError { MacError(-30443) }
    /// kDSpContextAlreadyReservedErr.
    static var drawSprocketContextAlreadyReserved: MacError { MacError(-30444) }
    /// kDSpContextNotReservedErr.
    static var drawSprocketContextNotReserved: MacError { MacError(-30445) }
    /// kDSpContextNotFoundErr: no display mode matches.
    static var drawSprocketContextNotFound: MacError { MacError(-30446) }
}
