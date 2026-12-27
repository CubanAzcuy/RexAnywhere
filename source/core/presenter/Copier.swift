import SafeDI

/// Puts text on the device's clipboard, as `Toaster` shows a message: a presenter is given one and calls it, and the host at the app's root
/// does the work. Main thread only.
@Instantiable
public final class Copier: Instantiable {
    private var host: (id: Int, copy: (String, String?) -> Void)?
    private var hosts = 0

    public init() {}

    /// `message` says what happened; without one the platform's usual confirmation is given.
    public func copy(_ text: String, saying message: String? = nil) { host?.copy(text, message) }

    /// Whoever copies, one at a time: the last to attach. Call what it returns to stop.
    public func attach(_ copy: @escaping (String, String?) -> Void) -> () -> Void {
        hosts += 1
        let id = hosts
        host = (id, copy)
        return { [weak self] in if self?.host?.id == id { self?.host = nil } }
    }
}
