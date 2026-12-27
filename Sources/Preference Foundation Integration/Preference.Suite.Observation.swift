package import Foundation
package import Plist
package import Preference
import Synchronization

#if canImport(Darwin)
    import Dispatch
    import notify
#endif

extension Preference.Suite {
    package final class Observation: NSObject, Sendable {
        private let name: String
        private let suite: Preference.Suite
        private let continuation: AsyncStream<Result<Plist?, Preference.Error>>.Continuation
        // SAFETY: Foundation reports a change by a synchronous call, so no actor can own the last value.
        private let last: Mutex<Result<Plist?, Preference.Error>>

        package init(
            of name: String,
            in suite: Preference.Suite,
            continuation: AsyncStream<Result<Plist?, Preference.Error>>.Continuation
        ) {
            self.name = name
            self.suite = suite
            self.continuation = continuation
            self.last = Mutex(suite.current(name))
        }

        #if canImport(Darwin)
            package override func observeValue(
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

extension Preference.Suite {
    fileprivate func current(_ name: String) -> Result<Plist?, Preference.Error> {
        Result { () throws(Preference.Error) -> Plist? in try load(name) }
    }
}

extension Preference.Suite.Observation {
    private func check() {
        last.withLock { last in
            let current = suite.current(name)
            guard current != last else { return }
            last = current
            continuation.yield(current)
        }
    }

    package func start() -> @Sendable () -> Void {
        let token = Mutex<any NSObjectProtocol>(
            NotificationCenter.default.addObserver(
                forName: UserDefaults.didChangeNotification,
                object: nil,
                queue: nil
            ) { _ in self.check() }
        )
        let stop = listen()
        check()
        return {
            token.withLock { NotificationCenter.default.removeObserver($0) }
            stop()
        }
    }

    private func listen() -> @Sendable () -> Void {
        #if canImport(Darwin)
            if Preference.Suite.observable(name) {
                let defaults = Mutex(suite.defaults)
                defaults.withLock { unsafe $0.addObserver(self, forKeyPath: name, options: [], context: nil) }
                return { [self] in defaults.withLock { $0.removeObserver(self, forKeyPath: name) } }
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
