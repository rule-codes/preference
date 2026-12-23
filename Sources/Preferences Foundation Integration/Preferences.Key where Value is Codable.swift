import Foundation
import Plist
import Plist_Foundation_Integration
public import Preferences

extension Preferences.Key where Value: Codable {
    public static func json(_ name: String, default: Value) -> Self {
        Self(
            name: name,
            default: `default`,
            serialize: { (value: Value) throws(Preferences.Error) -> Plist in
                do {
                    return Data.serialize(try JSONEncoder().encode(value))
                } catch {
                    throw .unwritable(name: name, reason: String(describing: error))
                }
            },
            deserialize: { (plist: Plist) throws(Preferences.Error) -> Value in
                do {
                    return try JSONDecoder().decode(Value.self, from: Data.deserialize(plist))
                } catch {
                    throw .unreadable(name: name, reason: String(describing: error))
                }
            }
        )
    }
}
