public import Plist

extension Preference {
    public protocol Store: Sendable {
        func load(_ name: String) throws(Preference.Error) -> Plist?
        func save(_ plist: Plist?, _ name: String) throws(Preference.Error)
        func observe(_ name: String) -> AsyncStream<Result<Plist?, Preference.Error>>
    }
}

extension Preference.Store {
    public func read<Value>(_ key: Preference.Key<Value>) throws(Preference.Error) -> Value {
        try stored(key) ?? key.default
    }

    public func stored<Value>(_ key: Preference.Key<Value>) throws(Preference.Error) -> Value? {
        guard let plist = try load(key.name) else { return nil }
        return try key.deserialize(plist)
    }

    public func write<Value>(_ value: Value, to key: Preference.Key<Value>) throws(Preference.Error) {
        let plist = try key.serialize(value)
        if plist.isNull { try remove(key) } else { try save(plist, key.name) }
    }

    public func remove<Value>(_ key: Preference.Key<Value>) throws(Preference.Error) {
        try save(nil, key.name)
    }

    public func changes<Value>(
        of key: Preference.Key<Value>
    ) -> AsyncMapSequence<AsyncStream<Result<Plist?, Preference.Error>>, Result<Value, Preference.Error>> {
        observe(key.name).map { change in
            change.flatMap { plist in
                guard let plist else { return .success(key.default) }
                return Result { () throws(Preference.Error) -> Value in try key.deserialize(plist) }
            }
        }
    }
}
