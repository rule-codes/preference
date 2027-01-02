public import Plist
public import Preference

extension Preference {

    public enum Laws {}
}

extension Preference.Laws {

    @inlinable
    public static func retention<S: Preference.Store>(
        _ store: S,
        _ plist: Plist,
        _ name: String
    ) throws(Preference.Error) -> Bool {
        try store.save(plist, name)
        guard try store.load(name) == plist else { return false }
        try store.save(nil, name)
        return try store.load(name) == nil
    }

    @inlinable
    public static func isolation<S: Preference.Store>(
        _ store: S,
        _ plist: Plist,
        _ name: String,
        beside other: String
    ) throws(Preference.Error) -> Bool {
        let before = try store.load(other)
        try store.save(plist, name)
        return try store.load(other) == before
    }
}
