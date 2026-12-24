import CoreFoundation
import Foundation

func show(_ label: String, _ other: String?, _ flags: CFOptionFlags, _ timeout: Double) {
    var response: CFOptionFlags = 3
    let start = Date()
    let status = CFUserNotificationDisplayAlert(
        timeout, flags, nil, nil, nil, "Pocket: probe" as CFString, "probe" as CFString,
        "Don't Allow" as CFString, "Allow" as CFString, other.map { $0 as CFString }, &response)
    print("\(label): status=\(status) response=\(response) low=\(response & 3) took=\(String(format: "%.2f", Date().timeIntervalSince(start)))s")
}
show("two buttons, no answer, 4s", nil, 2, 4)
show("three buttons, no answer, 4s", "Allow for Now", 2, 4)
show("plain level, 4s", nil, 3, 4)
let done = DispatchSemaphore(value: 0)
DispatchQueue.global().async { show("background thread, 4s", nil, 2, 4); done.signal() }
done.wait()
show("two buttons, 45s", nil, 2, 45)
