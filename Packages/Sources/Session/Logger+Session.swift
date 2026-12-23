import OSLog

extension Logger {
    /// The open workout's saves and switches, and its workout session's writes.
    static let session = Logger(subsystem: "com.plusplusinc.plusplus", category: "session")
    /// The Watch's workout and its link to the phone.
    static let watch = Logger(subsystem: "com.plusplusinc.plusplus", category: "watch")
    /// The phone's end of the link (`PhoneLink`).
    static let link = Logger(subsystem: "com.plusplusinc.plusplus", category: "link")
}
