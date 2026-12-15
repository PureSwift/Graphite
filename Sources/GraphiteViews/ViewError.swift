// The Control Manager's and HIObject's result codes.

import GraphiteCore

public enum ViewError: Int32, Error, Hashable, Sendable {
    /// paramErr.
    case parameter = -50
    /// eventNotHandledErr: a question for the view's handler, which had none.
    case notHandled = -9874
    /// errControlNotFound.
    case notFound = -30584
    /// errCouldntSetFocus.
    case couldntSetFocus = -30585
    /// errInvalidPartCode.
    case invalidPart = -30588
    /// errCantEmbedIntoSelf.
    case cantEmbedIntoSelf = -30594
    /// controlHandleInvalidErr: no view.
    case noView = -30599

    /// hiObjectClassExistsErr.
    case classExists = -22080
    /// hiObjectClassHasInstancesErr.
    case classHasInstances = -22081
    /// hiObjectClassHasSubclassesErr.
    case classHasSubclasses = -22082
    /// hiObjectDelegateNotFoundErr.
    case delegateNotFound = -22091
}
