import AppKit

// Migrate saved settings from com.smoothmac.dock before controllers initialize
let defaults = UserDefaults.standard
if !defaults.bool(forKey: "BetterMac.migratedFromSmoothMac"),
   let legacy = UserDefaults(suiteName: "com.smoothmac.dock") {
    for (key, value) in legacy.dictionaryRepresentation() where key.hasPrefix("SmoothMac.") {
        if defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
    }
    defaults.set(true, forKey: "BetterMac.migratedFromSmoothMac")
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
