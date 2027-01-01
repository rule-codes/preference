import Foundation
import Plist
import Plist_Foundation_Integration
import Preference
import Preference_Foundation_Integration
import Standard_Library_Extensions_Test_Support
import Testing

@Suite(.hang) struct `Preference.Suite Tests` {
    enum Theme: Int, Plist.Serializable {
        case dark
        case light
    }

    struct Profile: Codable, Equatable, Sendable {
        var name: String
        var visits: Int
    }

    func with(_ name: String, _ body: (Preference.Suite, UserDefaults) async throws -> Void) async throws {
        let domain = "codes.rule.preference.tests." + name
        let defaults = try #require(UserDefaults(suiteName: domain))
        defaults.removePersistentDomain(forName: domain)
        defer { defaults.removePersistentDomain(forName: domain) }
        try await body(try #require(Preference.Suite(domain)), defaults)
    }

    func holds<Value: Equatable>(
        _ value: Value,
        _ key: Preference.Key<Value>,
        in store: some Preference.Store
    ) throws(Preference.Error) -> Bool {
        guard try store.stored(key) == nil, try store.read(key) == key.default else { return false }
        try store.write(value, to: key)
        guard try store.read(key) == value else { return false }
        try store.remove(key)
        return try store.stored(key) == nil
    }

    func holdsEach(in store: some Preference.Store, seconds: Double = 12.5) throws {
        let url = try #require(URL(string: "https://example.com/a?b=c"))
        #expect(try holds(true, Preference.Key("bool", default: false), in: store))
        #expect(try holds(-7, Preference.Key("int", default: 0), in: store))
        #expect(try holds(1, Preference.Key("one", default: 0), in: store))
        #expect(try holds(Int64.max, Preference.Key("int64", default: 0), in: store))
        #expect(try holds(UInt8.max, Preference.Key("uint8", default: 0), in: store))
        #expect(try holds(0.25, Preference.Key("double", default: 1), in: store))
        #expect(try holds(3.0, Preference.Key("whole", default: 1), in: store))
        #expect(try holds("Ada", Preference.Key("string", default: ""), in: store))
        #expect(try holds(Data([0, 255]), Preference.Key("data", default: Data()), in: store))
        #expect(
            try holds(
                Date(timeIntervalSinceReferenceDate: seconds),
                Preference.Key("date", default: Date(timeIntervalSinceReferenceDate: 0)),
                in: store
            )
        )
        #expect(try holds(url, Preference.Key<URL?>("url"), in: store))
        #expect(try holds(Theme.light, Preference.Key("theme", default: .dark), in: store))
        #expect(try holds(["a", "b"], Preference.Key("strings", default: []), in: store))
        #expect(try holds([String]?.some([]), Preference.Key("optional", default: nil), in: store))
        #expect(
            try holds(
                Profile(name: "Ada", visits: 2),
                .json("profile", default: Profile(name: "", visits: 0)),
                in: store
            )
        )
    }

    @Test func `each type comes back from memory`() throws {
        try holdsEach(in: Preference.Memory())
    }

    @Test func `each type comes back from a suite`() async throws {
        #if canImport(Darwin)
            try await with("types") { suite, _ in try holdsEach(in: suite) }
        #else
            try await with("types") { suite, _ in try holdsEach(in: suite, seconds: 12) }
        #endif
    }

    @Test func `the standard store is the app's own`() throws {
        let key = Preference.Key("codes.rule.preference.tests.standard", default: 0)
        defer { UserDefaults.standard.removeObject(forKey: key.name) }
        try Preference.Suite.standard.write(4, to: key)
        #expect(UserDefaults.standard.integer(forKey: key.name) == 4)
    }

    @Test func `a value is stored as the platform stores it`() async throws {
        try await with("platform") { suite, defaults in
            try suite.write(3, to: Preference.Key("int", default: 0))
            try suite.write(true, to: Preference.Key("bool", default: false))
            try suite.write(["a"], to: Preference.Key("strings", default: []))
            #expect(defaults.integer(forKey: "int") == 3)
            #expect(defaults.bool(forKey: "bool"))
            #expect(defaults.stringArray(forKey: "strings") == ["a"])
            defaults.set(9, forKey: "int")
            defaults.set(false, forKey: "bool")
            #expect(try suite.read(Preference.Key("int", default: 0)) == 9)
            #expect(try suite.read(Preference.Key("bool", default: true)) == false)
        }
    }

    @Test func `an absent value differs from a stored default`() async throws {
        try await with("absent") { suite, _ in
            let key = Preference.Key("volume", default: 5)
            #expect(try suite.stored(key) == nil)
            try suite.write(5, to: key)
            #expect(try suite.stored(key) == 5)
            try suite.remove(key)
            #expect(try suite.stored(key) == nil)
        }
    }

    @Test func `data that does not decode is an error and not the default`() async throws {
        try await with("decode") { suite, defaults in
            let key = Preference.Key.json("profile", default: Profile(name: "", visits: 0))
            defaults.set(Data([1, 2, 3]), forKey: "profile")
            #expect(throws: Preference.Error.self) { try suite.read(key) }
            defaults.set("text", forKey: "profile")
            #expect(throws: Preference.Error.self) { try suite.read(key) }
        }
    }

    #if os(Linux)
        @Test func `a registered value that is no property list is an error and not the default`() async throws {
            try await with("registered") { suite, defaults in
                let key = Preference.Key("codes.rule.preference.tests.registered", default: 0)
                defaults.register(defaults: [key.name: URL(filePath: "/a")])
                #expect(throws: Preference.Error.self) { try suite.read(key) }
            }
        }
    #endif

    @Test func `a value the platform cannot hold is refused`() async throws {
        try await with("refused") { suite, _ in
            #expect(throws: Preference.Error.self) { try suite.write(.nan, to: .json("number", default: 0.0)) }
            #expect(throws: Preference.Error.self) { try suite.write([nil], to: Preference.Key<[Int?]>("list", default: [])) }
            let stored = try suite.load("list")
            #expect(stored == Plist?.none)
        }
    }

    func eachChangeIsSeenOnce(
        _ name: String,
        in suite: Preference.Suite,
        by write: (Int, String) throws -> Void
    ) async throws {
        let key = Preference.Key(name, default: 5)
        var first = suite.changes(of: key).makeAsyncIterator()
        var second = suite.changes(of: key).makeAsyncIterator()
        try write(1, "other")
        try write(6, name)
        #expect(await first.next() == .success(6))
        #expect(await second.next() == .success(6))
        try write(6, name)
        try suite.remove(key)
        #expect(await first.next() == .success(5))
        #expect(await second.next() == .success(5))
    }

    @Test(arguments: ["volume", "sound.volume", "@volume", ""])
    func `two observers each see a change through another suite of the same name once`(name: String) async throws {
        try await with("observe" + name) { suite, _ in
            let other = try #require(Preference.Suite("codes.rule.preference.tests.observe" + name))
            try await eachChangeIsSeenOnce(name, in: suite) { try other.write($0, to: Preference.Key($1, default: 0)) }
        }
    }

    #if canImport(Darwin)
        @Test(arguments: ["volume", "sound.volume", "@volume", ""])
        func `two observers each see a change by another part of the app once`(name: String) async throws {
            try await with("defaults" + name) { suite, defaults in
                try await eachChangeIsSeenOnce(name, in: suite) { defaults.set($0, forKey: $1) }
            }
        }
    #endif

    @Test func `a change made while an observation begins is seen`() async throws {
        try await with("begin") { suite, _ in
            let (changes, continuation) = AsyncStream.makeStream(of: Result<Plist?, Preference.Error>.self)
            let observation = Preference.Suite.Observation(of: "volume", in: suite, continuation: continuation)
            try suite.save(6, "volume")
            let stop = observation.start()
            defer { stop() }
            var iterator = changes.makeAsyncIterator()
            #expect(await iterator.next() == .success(6))
        }
    }

    @Test func `an observation that ended is released`() async {
        await #expect(processExitsWith: .success) {
            try await `Preference.Suite Tests`().with("released") { suite, _ in
                let (_, continuation) = AsyncStream.makeStream(of: Result<Plist?, Preference.Error>.self)
                func observe() -> () -> Preference.Suite.Observation? {
                    let observation = Preference.Suite.Observation(of: "volume", in: suite, continuation: continuation)
                    observation.start()()
                    return { [weak observation] in observation }
                }
                #expect(observe()() == nil)
            }
        }
    }

    @Test func `cancellation ends the observation`() async throws {
        try await with("cancel") { suite, _ in
            let changes = suite.changes(of: Preference.Key("volume", default: 5))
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
        @Test func `the global domain is no suite`() {
            #expect(Preference.Suite(UserDefaults.globalDomain) == nil)
        }

        func run(_ path: String, _ arguments: [String]) throws {
            let process = try Process.run(URL(filePath: path), arguments: arguments)
            process.waitUntilExit()
            try #require(process.terminationStatus == 0)
        }

        @Test func `a change by another process is seen`() async throws {
            try await with("process") { suite, _ in
                var changes = suite.changes(of: Preference.Key("volume", default: 5)).makeAsyncIterator()
                try run("/usr/bin/defaults", ["write", "codes.rule.preference.tests.process", "volume", "-int", "6"])
                #expect(await changes.next() == .success(6))
            }
        }

        @Test func `a change to a dotted key announced by another process is seen`() async throws {
            try await with("announced") { suite, _ in
                let domain = "codes.rule.preference.tests.announced"
                var changes = suite.changes(of: Preference.Key("sound.volume", default: 5)).makeAsyncIterator()
                try run("/usr/bin/defaults", ["write", domain, "sound.volume", "-int", "6"])
                try run("/usr/bin/notifyutil", ["-p", "codes.rule.preference." + domain])
                #expect(await changes.next() == .success(6))
            }
        }
    #endif
}
