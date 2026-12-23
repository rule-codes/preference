public import Plist
import Synchronization

extension Preferences {
    public final class Memory: Sendable {
        // SAFETY: a setting is read and written synchronously, so no actor can own the values.
        private let state = Mutex(State())

        public init() {}
    }
}

extension Preferences.Memory {
    private struct State {
        var values: [String: Plist] = [:]
        var observers: [Int: (name: String, continuation: AsyncStream<Result<Plist?, Preferences.Error>>.Continuation)] = [:]
        var next = 0
    }

    package var observers: Int { state.withLock { $0.observers.count } }
}

extension Preferences.Memory: Preferences.Store {
    public func load(_ name: String) -> Plist? {
        state.withLock { $0.values[name] }
    }

    public func save(_ plist: Plist?, _ name: String) {
        state.withLock { state in
            guard state.values[name] != plist else { return }
            state.values[name] = plist
            for observer in state.observers.values where observer.name == name {
                observer.continuation.yield(.success(plist))
            }
        }
    }

    public func observe(_ name: String) -> AsyncStream<Result<Plist?, Preferences.Error>> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Result<Plist?, Preferences.Error>.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let number = state.withLock { state in
            state.next += 1
            state.observers[state.next] = (name, continuation)
            return state.next
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.observers.removeValue(forKey: number) }
        }
        return stream
    }
}
