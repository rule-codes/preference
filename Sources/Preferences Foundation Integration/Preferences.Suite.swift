import Foundation
public import Plist
public import Preferences

#if canImport(Darwin)
    import notify
#endif

extension Preferences {
    public struct Suite: Sendable {
        let name: String?

        private init(name: String?) {
            self.name = name
        }

        public init?(_ name: String) {
            guard UserDefaults(suiteName: name) != nil else { return nil }
            self.init(name: name)
        }
    }
}

extension Preferences.Suite {
    public static var standard: Self { Self(name: nil) }

    var defaults: UserDefaults { name.flatMap(UserDefaults.init(suiteName:)) ?? .standard }
}

extension Preferences.Suite: Preferences.Store {
    public func load(_ name: String) throws(Preferences.Error) -> Plist? {
        guard let object = defaults.object(forKey: name) else { return nil }
        do {
            return try Plist.parse([UInt8](PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)))
        } catch {
            throw .unreadable(name: name, reason: String(describing: error))
        }
    }

    public func save(_ plist: Plist?, _ name: String) throws(Preferences.Error) {
        if let plist {
            defaults.set(try Self.object(plist, name), forKey: name)
        } else {
            defaults.removeObject(forKey: name)
        }
        announce(name)
    }

    public func observe(_ name: String) -> AsyncStream<Result<Plist?, Preferences.Error>> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Result<Plist?, Preferences.Error>.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let stop = Observation(of: name, in: self, continuation: continuation).start()
        continuation.onTermination = { _ in stop() }
        return stream
    }
}

extension Preferences.Suite {
    private static func object(_ plist: Plist, _ name: String) throws(Preferences.Error) -> Any {
        do {
            let bytes = Data(try plist.serialize(format: .binary))
            let object = unsafe try PropertyListSerialization.propertyList(from: bytes, options: [], format: nil)
            if PropertyListSerialization.propertyList(object, isValidFor: .binary) { return object }
        } catch {
            throw .unwritable(name: name, reason: String(describing: error))
        }
        throw .unwritable(name: name, reason: "a null inside a value cannot be stored")
    }

    static func observable(_ name: String) -> Bool {
        !name.contains(".") && !name.hasPrefix("@")
    }

    var announcement: String? { name.map { "codes.rule.preferences." + $0 } }

    private func announce(_ name: String) {
        #if canImport(Darwin)
            if !Self.observable(name), let announcement { unsafe notify_post(announcement) }
        #endif
    }
}
