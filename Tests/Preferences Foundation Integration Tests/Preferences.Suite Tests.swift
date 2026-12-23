import Foundation
import Plist
import Plist_Foundation_Integration
import Preferences
import Preferences_Foundation_Integration
import Testing

@Suite struct `Preferences.Suite Tests` {
    enum Theme: Int, Plist.Serializable {
        case dark
        case light
    }

    struct Profile: Codable, Equatable, Sendable {
        var name: String
        var visits: Int
    }

    func with(_ name: String, _ body: (Preferences.Suite, UserDefaults) async throws -> Void) async throws {
        let domain = "codes.rule.preferences.tests." + name
        let defaults = try #require(UserDefaults(suiteName: domain))
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }
        try await body(try #require(Preferences.Suite(domain)), defaults)
    }

    func holds<Value: Equatable>(
        _ value: Value,
        _ key: Preferences.Key<Value>,
        in store: some Preferences.Store
    ) throws(Preferences.Error) -> Bool {
        guard try store.stored(key) == nil, try store.read(key) == key.default else { return false }
        try store.write(value, to: key)
        guard try store.read(key) == value else { return false }
        try store.remove(key)
        return try store.stored(key) == nil
    }

    func holdsEach(in store: some Preferences.Store) throws {
        let url = try #require(URL(string: "https://example.com/a?b=c"))
        #expect(try holds(true, Preferences.Key("bool", default: false), in: store))
        #expect(try holds(-7, Preferences.Key("int", default: 0), in: store))
        #expect(try holds(1, Preferences.Key("one", default: 0), in: store))
        #expect(try holds(Int64.max, Preferences.Key("int64", default: 0), in: store))
        #expect(try holds(UInt8.max, Preferences.Key("uint8", default: 0), in: store))
        #expect(try holds(0.25, Preferences.Key("double", default: 1), in: store))
        #expect(try holds(3.0, Preferences.Key("whole", default: 1), in: store))
        #expect(try holds("Ada", Preferences.Key("string", default: ""), in: store))
        #expect(try holds(Data([0, 255]), Preferences.Key("data", default: Data()), in: store))
        #expect(
            try holds(
                Date(timeIntervalSinceReferenceDate: 12.5),
                Preferences.Key("date", default: Date(timeIntervalSinceReferenceDate: 0)),
                in: store
            )
        )
        #expect(try holds(url, Preferences.Key<URL?>("url"), in: store))
        #expect(try holds(Theme.light, Preferences.Key("theme", default: .dark), in: store))
        #expect(try holds(["a", "b"], Preferences.Key("strings", default: []), in: store))
        #expect(try holds([String]?.some([]), Preferences.Key("optional", default: nil), in: store))
        #expect(
            try holds(
                Profile(name: "Ada", visits: 2),
                .json("profile", default: Profile(name: "", visits: 0)),
                in: store
            )
        )
    }

    @Test func `each type comes back from memory`() throws {
        try holdsEach(in: Preferences.Memory())
    }

    @Test func `each type comes back from a suite`() async throws {
        try await with("types") { suite, _ in try holdsEach(in: suite) }
    }

    @Test func `the standard store is the app's own`() throws {
        let key = Preferences.Key("codes.rule.preferences.tests.standard", default: 0)
        defer { UserDefaults.standard.removeObject(forKey: key.name) }
        try Preferences.Suite.standard.write(4, to: key)
        #expect(UserDefaults.standard.integer(forKey: key.name) == 4)
    }

    @Test func `a value is stored as the platform stores it`() async throws {
        try await with("platform") { suite, defaults in
            try suite.write(3, to: Preferences.Key("int", default: 0))
            try suite.write(true, to: Preferences.Key("bool", default: false))
            try suite.write(["a"], to: Preferences.Key("strings", default: []))
            #expect(defaults.integer(forKey: "int") == 3)
            #expect(defaults.bool(forKey: "bool"))
            #expect(defaults.stringArray(forKey: "strings") == ["a"])
            defaults.set(9, forKey: "int")
            defaults.set(false, forKey: "bool")
            #expect(try suite.read(Preferences.Key("int", default: 0)) == 9)
            #expect(try suite.read(Preferences.Key("bool", default: true)) == false)
        }
    }

    @Test func `an absent value differs from a stored default`() async throws {
        try await with("absent") { suite, _ in
            let key = Preferences.Key("volume", default: 5)
            #expect(try suite.stored(key) == nil)
            try suite.write(5, to: key)
            #expect(try suite.stored(key) == 5)
            try suite.remove(key)
            #expect(try suite.stored(key) == nil)
        }
    }

    @Test func `data that does not decode is an error and not the default`() async throws {
        try await with("decode") { suite, defaults in
            let key = Preferences.Key.json("profile", default: Profile(name: "", visits: 0))
            defaults.set(Data([1, 2, 3]), forKey: "profile")
            #expect(throws: Preferences.Error.self) { try suite.read(key) }
            defaults.set("text", forKey: "profile")
            #expect(throws: Preferences.Error.self) { try suite.read(key) }
        }
    }

    @Test func `a value the platform cannot hold is refused`() async throws {
        try await with("refused") { suite, _ in
            #expect(throws: Preferences.Error.self) { try suite.write(.nan, to: .json("number", default: 0.0)) }
            #expect(throws: Preferences.Error.self) { try suite.write([nil], to: Preferences.Key<[Int?]>("list", default: [])) }
            let stored = try suite.load("list")
            #expect(stored == Plist?.none)
        }
    }

    @Test(arguments: ["volume", "sound.volume", "@volume"])
    func `two observers each see a change by another part of the app once`(name: String) async throws {
        try await with("observe" + name) { suite, defaults in
            let key = Preferences.Key(name, default: 5)
            var first = suite.changes(of: key).makeAsyncIterator()
            var second = suite.changes(of: key).makeAsyncIterator()
            defaults.set(1, forKey: "other")
            defaults.set(6, forKey: name)
            #expect(await first.next() == .success(6))
            #expect(await second.next() == .success(6))
            defaults.set(6, forKey: name)
            try suite.remove(key)
            #expect(await first.next() == .success(5))
            #expect(await second.next() == .success(5))
        }
    }

    @Test func `cancellation ends the observation`() async throws {
        try await with("cancel") { suite, _ in
            let changes = suite.changes(of: Preferences.Key("volume", default: 5))
            let task = Task {
                var count = 0
                for await _ in changes { count += 1 }
                return count
            }
            task.cancel()
            #expect(await task.value == 0)
        }
    }

    #if os(macOS)
        func run(_ path: String, _ arguments: [String]) throws {
            let process = try Process.run(URL(filePath: path), arguments: arguments)
            process.waitUntilExit()
            try #require(process.terminationStatus == 0)
        }

        @Test func `a change by another process is seen`() async throws {
            try await with("process") { suite, _ in
                var changes = suite.changes(of: Preferences.Key("volume", default: 5)).makeAsyncIterator()
                try run("/usr/bin/defaults", ["write", "codes.rule.preferences.tests.process", "volume", "-int", "6"])
                #expect(await changes.next() == .success(6))
            }
        }

        @Test func `a change to a dotted key announced by another process is seen`() async throws {
            try await with("announced") { suite, _ in
                let domain = "codes.rule.preferences.tests.announced"
                var changes = suite.changes(of: Preferences.Key("sound.volume", default: 5)).makeAsyncIterator()
                try run("/usr/bin/defaults", ["write", domain, "sound.volume", "-int", "6"])
                try run("/usr/bin/notifyutil", ["-p", "codes.rule.preferences." + domain])
                #expect(await changes.next() == .success(6))
            }
        }
    #endif
}
