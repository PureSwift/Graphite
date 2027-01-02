// What a window goes through as the Window Manager shows, hides and
// activates it, for a host that tells the program of it.

/// A change of a window's. `showing` and `hiding` come before the window is
/// shown or hidden, and the rest after.
public enum WindowChange: Hashable, Sendable {
    case showing
    case shown
    case hiding
    case hidden
    /// The window stopped being the active one of its scope. This comes before
    /// another's `activated`.
    case deactivated
    case activated
}
