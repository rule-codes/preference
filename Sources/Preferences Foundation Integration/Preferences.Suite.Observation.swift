import Foundation
import Plist
import Preferences
import Synchronization

#if canImport(Darwin)
    import Dispatch
    import notify
#endif

extension Preferences.Suite {
    final class Observation: NSObject, Sendable {
        private let name: String
        private let suite: Preferences.Suite
        private let continuation: AsyncStream<Result<Plist?, Preferences.Error>>.Continuation
        // SAFETY: Foundation reports a change by a synchronous call, so no actor can own the last value.
        private let last: Mutex<Result<Plist?, Preferences.Error>>

        init(
            of name: String,
            in suite: Preferences.Suite,
            continuation: AsyncStream<Result<Plist?, Preferences.Error>>.Continuation
        ) {
            self.name = name
            self.suite = suite
            self.continuation = continuation
            self.last = Mutex(suite.current(name))
        }

        #if canImport(Darwin)
            override func observeValue(
                forKeyPath keyPath: String?,
                of object: Any?,
                change: [NSKeyValueChangeKey: Any]?,
                context: UnsafeMutableRawPointer?
            ) {
                check()
            }
        #endif
    }
}

extension Preferences.Suite {
    fileprivate func current(_ name: String) -> Result<Plist?, Preferences.Error> {
        Result { () throws(Preferences.Error) -> Plist? in try load(name) }
    }
}

extension Preferences.Suite.Observation {
    private func check() {
        last.withLock { last in
            let current = suite.current(name)
            guard current != last else { return }
            last = current
            continuation.yield(current)
        }
    }

    func start() -> @Sendable () -> Void {
        // SAFETY: the token is only handed back to the notification center, once.
        nonisolated(unsafe) let token = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: nil
        ) { _ in self.check() }
        let stop = listen()
        check()
        return {
            unsafe NotificationCenter.default.removeObserver(token)
            stop()
        }
    }

    private func listen() -> @Sendable () -> Void {
        #if canImport(Darwin)
            if Preferences.Suite.observable(name) {
                // SAFETY: UserDefaults is documented as thread-safe; the observer is removed from the same instance, once.
                nonisolated(unsafe) let defaults = suite.defaults
                unsafe defaults.addObserver(self, forKeyPath: name, options: [], context: nil)
                return { [self] in unsafe defaults.removeObserver(self, forKeyPath: name) }
            }
            guard let announcement = suite.announcement else { return {} }
            var token = NOTIFY_TOKEN_INVALID
            let status = unsafe notify_register_dispatch(announcement, &token, .global()) { _ in self.check() }
            guard status == NOTIFY_STATUS_OK else { return {} }
            return { [token] in _ = notify_cancel(token) }
        #else
            return {}
        #endif
    }
}
