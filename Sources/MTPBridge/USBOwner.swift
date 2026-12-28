import Foundation
import IOKit
import CLibMTP
import TransferCore

/// Finds and frees the process holding a phone's MTP interface.
enum USBOwner {
    /// The process holding the MTP interface of `raw`, or nil when it is free.
    static func current(of raw: LIBMTP_raw_device_t) -> PhoneOwner? {
        var services: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostInterface"), &services) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(services) }
        while case let service = IOIteratorNext(services), service != 0 {
            defer { IOObjectRelease(service) }
            func value(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            func int(_ key: String) -> Int? { (value(key) as? NSNumber)?.intValue }
            // libusb's bus number is the top byte of the location ID.
            guard int("idVendor") == Int(raw.device_entry.vendor_id),
                  int("idProduct") == Int(raw.device_entry.product_id),
                  let location = int("locationID"), (location >> 24) & 0xff == Int(raw.bus_location) else { continue }
            // Class 6 is still image (PTP/MTP). Some phones use a vendor class named "MTP" instead.
            // Skip the rest: adb, for one, holds its own interface on the same phone.
            let name = value("kUSBString") as? String ?? ""
            guard int("bInterfaceClass") == 6 || name.localizedCaseInsensitiveContains("MTP") else { continue }
            if let text = value("UsbExclusiveOwner") as? String, let owner = PhoneOwner(registryValue: text) { return owner }
        }
        return nil
    }

    static func path(of pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    /// Force-quits the camera service and waits for the phone to come free. launchd starts it again on demand.
    static func stopCameraService(pid: Int32, holding raw: LIBMTP_raw_device_t) {
        // Checked again right before the signal, in case the pid now belongs to something else.
        guard path(of: pid) == PhoneClaim.cameraServicePath, kill(pid, SIGKILL) == 0 else { return }
        for _ in 0..<100 where current(of: raw)?.pid == pid { usleep(10_000) }
    }
}
