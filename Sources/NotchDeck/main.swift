import AppKit

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
// The shipped app is an accessory (no Dock icon). UI tests set NOTCHDECK_REGULAR=1 so the
// platform accessibility tree lists the app and its panel.
let regular = ProcessInfo.processInfo.environment["NOTCHDECK_REGULAR"] == "1"
application.setActivationPolicy(regular ? .regular : .accessory)
application.run()
