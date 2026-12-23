public import Plist

extension Preferences {
    public struct Key<Value: Sendable>: Sendable {
        public let name: String
        public let `default`: Value
        package let serialize: @Sendable (Value) throws(Preferences.Error) -> Plist
        package let deserialize: @Sendable (Plist) throws(Preferences.Error) -> Value

        package init(
            name: String,
            default: Value,
            serialize: @escaping @Sendable (Value) throws(Preferences.Error) -> Plist,
            deserialize: @escaping @Sendable (Plist) throws(Preferences.Error) -> Value
        ) {
            self.name = name
            self.default = `default`
            self.serialize = serialize
            self.deserialize = deserialize
        }
    }
}

extension Preferences.Key where Value: Plist.Serializable {
    public init(_ name: String, default: Value) {
        self.init(
            name: name,
            default: `default`,
            serialize: { (value: Value) throws(Preferences.Error) -> Plist in
                let plist = Value.serialize(value)
                guard !plist.isNull || Value.serialize(`default`).isNull else {
                    throw .unwritable(name: name, reason: "nil is stored as no value, which reads as the default")
                }
                return plist
            },
            deserialize: { (plist: Plist) throws(Preferences.Error) -> Value in
                do throws(Plist.Error) {
                    return try Value.deserialize(plist)
                } catch {
                    throw .unreadable(name: name, reason: error.description)
                }
            }
        )
    }

    public init<Wrapped: Plist.Serializable>(_ name: String) where Value == Wrapped? {
        self.init(name, default: nil)
    }
}
