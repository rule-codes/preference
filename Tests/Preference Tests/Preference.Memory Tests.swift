import Plist
import Preference
import Preference_Test_Support
import Standard_Library_Extensions_Test_Support
import Testing

@Suite(.hang) struct `Preference.Memory Tests` {
    enum Theme: String, Plist.Serializable {
        case dark
        case light
    }

    let store = Preference.Memory()

    func holds<Value: Plist.Serializable & Equatable>(_ value: Value, default: Value) throws(Preference.Error) -> Bool {
        let key = Preference.Key("setting", default: `default`)
        try store.remove(key)
        guard try store.read(key) == `default` else { return false }
        try store.write(value, to: key)
        guard try store.stored(key) == value else { return false }
        return try store.read(key) == value
    }

    @Test func `a saved property list is loaded until it is removed`() throws {
        #expect(try Preference.Laws.retention(store, .string("Ada"), "name"))
    }

    @Test func `saving one name leaves another as it was`() throws {
        store.save(.integer(1), "kept")
        #expect(try Preference.Laws.isolation(store, .integer(2), "written", beside: "kept"))
    }

    @Test func `a key states its name and its default`() {
        let key = Preference.Key("volume", default: 0.5)
        #expect(key.name == "volume")
        #expect(key.default == 0.5)
        #expect(Preference.Key<Int?>("limit").default == nil)
    }

    @Test func `each type comes back as it was written`() throws {
        #expect(try holds(true, default: false))
        #expect(try holds(-7, default: 0))
        #expect(try holds(Int64.min, default: 0))
        #expect(try holds(UInt32.max, default: 0))
        #expect(try holds(0.25, default: 1))
        #expect(try holds("Ada", default: ""))
        #expect(try holds(Theme.dark, default: .light))
        #expect(try holds(["a", "b"], default: []))
        #expect(try holds(Theme?.some(.dark), default: nil))
        #expect(try holds([String]?.some(["a"]), default: nil))
    }

    @Test func `an absent value differs from a stored default`() throws {
        let key = Preference.Key("volume", default: 5)
        #expect(try store.read(key) == 5)
        #expect(try store.stored(key) == nil)
        try store.write(5, to: key)
        #expect(try store.stored(key) == 5)
        try store.remove(key)
        #expect(try store.stored(key) == nil)
    }

    @Test func `writing nil removes the value`() throws {
        let key = Preference.Key<Int?>("limit")
        try store.write(3, to: key)
        try store.write(nil, to: key)
        #expect(store.load("limit") == Plist?.none)
        #expect(try store.read(key) == nil)
    }

    @Test func `nil is refused where the default would be read in its place`() throws {
        let key = Preference.Key<Int?>("limit", default: 5)
        try store.write(3, to: key)
        #expect(throws: Preference.Error.self) { try store.write(nil, to: key) }
        #expect(try store.read(key) == 3)
    }

    @Test func `a value of another type is an error and not the default`() {
        store.save("loud", "volume")
        #expect(throws: Preference.Error.unreadable(name: "volume", reason: "Type mismatch: expected integer, got string")) {
            try store.read(Preference.Key("volume", default: 5))
        }
    }

    @Test func `two observers each see a change once`() async throws {
        let key = Preference.Key("volume", default: 5)
        var first = store.changes(of: key).makeAsyncIterator()
        var second = store.changes(of: key).makeAsyncIterator()
        try store.write(1, to: Preference.Key("other", default: 0))
        try store.write(6, to: key)
        #expect(await first.next() == .success(6))
        #expect(await second.next() == .success(6))
        try store.write(6, to: key)
        try store.remove(key)
        #expect(await first.next() == .success(5))
        #expect(await second.next() == .success(5))
    }

    @Test func `a change to a value of another type is seen as an error`() async {
        var changes = store.changes(of: Preference.Key("volume", default: 5)).makeAsyncIterator()
        store.save("loud", "volume")
        #expect(
            await changes.next()
                == .failure(.unreadable(name: "volume", reason: "Type mismatch: expected integer, got string"))
        )
    }

    @Test func `cancellation ends the observation`() async {
        let changes = store.changes(of: Preference.Key("volume", default: 5))
        #expect(store.observers == 1)
        let task = Task {
            var count = 0
            for await _ in changes { count += 1 }
            return count
        }
        task.cancel()
        #expect(await task.value == 0)
        #expect(store.observers == 0)
    }
}
