public import Plist

extension Preferences {
    public protocol Store: Sendable {
        func load(_ name: String) throws(Preferences.Error) -> Plist?
        func save(_ plist: Plist?, _ name: String) throws(Preferences.Error)
        func observe(_ name: String) -> AsyncStream<Result<Plist?, Preferences.Error>>
    }
}

extension Preferences.Store {
    public func read<Value>(_ key: Preferences.Key<Value>) throws(Preferences.Error) -> Value {
        try stored(key) ?? key.default
    }

    public func stored<Value>(_ key: Preferences.Key<Value>) throws(Preferences.Error) -> Value? {
        guard let plist = try load(key.name) else { return nil }
        return try key.deserialize(plist)
    }

    public func write<Value>(_ value: Value, to key: Preferences.Key<Value>) throws(Preferences.Error) {
        let plist = try key.serialize(value)
        if plist.isNull { try remove(key) } else { try save(plist, key.name) }
    }

    public func remove<Value>(_ key: Preferences.Key<Value>) throws(Preferences.Error) {
        try save(nil, key.name)
    }

    public func changes<Value>(
        of key: Preferences.Key<Value>
    ) -> AsyncMapSequence<AsyncStream<Result<Plist?, Preferences.Error>>, Result<Value, Preferences.Error>> {
        observe(key.name).map { change in
            change.flatMap { plist in
                guard let plist else { return .success(key.default) }
                return Result { () throws(Preferences.Error) -> Value in try key.deserialize(plist) }
            }
        }
    }
}
