extension Preferences {
    public enum Error: Swift.Error, Hashable {
        case unreadable(name: String, reason: String)
        case unwritable(name: String, reason: String)
    }
}
