import Foundation

/// The process that holds the phone's MTP interface, as the USB registry reports it.
public struct PhoneOwner: Equatable, Sendable {
    public let pid: Int32
    public let name: String
    public init(pid: Int32, name: String) { self.pid = pid; self.name = name }

    /// Parses the registry's `UsbExclusiveOwner` value, e.g. "pid 47259, ptpcamerad".
    public init?(registryValue: String) {
        guard registryValue.hasPrefix("pid "), let comma = registryValue.firstIndex(of: ","),
              let pid = Int32(registryValue[registryValue.index(registryValue.startIndex, offsetBy: 4)..<comma]), pid > 0
        else { return nil }
        let name = registryValue[registryValue.index(after: comma)...].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        self.init(pid: pid, name: name)
    }
}

/// What to do about the phone's MTP interface before opening it.
///
/// Opening a phone another process holds always fails, and libmtp leaks a USB handle on
/// every such failure, so the owner is checked first.
public enum PhoneClaim: Equatable, Sendable {
    /// Nobody holds it.
    case open
    /// macOS's camera import service holds it. It takes any phone in File transfer mode,
    /// keeps it while idle, and ignores SIGTERM, so it has to be force-quit.
    case stopCameraService(pid: Int32)
    /// The service holds it while an app that imports photos is open, so ask first.
    case askAboutImporter(String)
    /// An app the user has to quit holds it.
    case heldBy(String)
    /// An earlier failed open in this process still holds it; only a replug frees it.
    case stale

    /// On the read-only system volume, so nothing else can sit at this path.
    public static let cameraServicePath = "/usr/libexec/ptpcamerad"

    /// The app a person would recognise: the outermost .app, since helpers live inside it.
    /// The registry's own name can be cut short.
    static func appName(path: String?) -> String? {
        path?.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }

    /// - Parameters:
    ///   - ownerPath: the owner's executable; the name alone is not proof of what it is.
    ///   - importer: an open app that could be importing from the phone, or nil once the user agreed to interrupt it.
    public static func decide(owner: PhoneOwner?, ownerPath: String?, ownPID: Int32, importer: String?) -> PhoneClaim {
        guard let owner else { return .open }
        if owner.pid == ownPID { return .stale }
        guard ownerPath == cameraServicePath else { return .heldBy(appName(path: ownerPath) ?? owner.name) }
        if let importer { return .askAboutImporter(importer) }
        return .stopCameraService(pid: owner.pid)
    }
}
