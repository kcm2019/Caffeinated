import Foundation
import IOKit.ps

/// Current power state from IOKit's power-source API.
struct PowerState {
    var isOnACPower: Bool
    /// 0-100, nil on desktop Macs / when unknown.
    var batteryPercent: Int?
    var isCharging: Bool

    var summary: String {
        if isOnACPower {
            if let pct = batteryPercent {
                return "AC power, battery \(pct)%\(isCharging ? " (charging)" : "")"
            }
            return "AC power"
        }
        if let pct = batteryPercent {
            return "Battery \(pct)%"
        }
        return "Battery"
    }
}

enum PowerSource {
    static func current() -> PowerState {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue()
                as? [CFTypeRef]
        else {
            // No battery info: assume AC (desktop Mac).
            return PowerState(isOnACPower: true, batteryPercent: nil,
                              isCharging: false)
        }

        var onAC = true
        var percent: Int? = nil
        var charging = false

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?
                .takeUnretainedValue() as? [String: Any]
            else { continue }

            if let state = desc[kIOPSPowerSourceStateKey] as? String {
                onAC = (state == kIOPSACPowerValue)
            }
            if let current = desc[kIOPSCurrentCapacityKey] as? Int,
               let maxCap = desc[kIOPSMaxCapacityKey] as? Int, maxCap > 0 {
                percent = Int((Double(current) / Double(maxCap) * 100).rounded())
            }
            if let isCharging = desc[kIOPSIsChargingKey] as? Bool {
                charging = isCharging
            }
        }
        return PowerState(isOnACPower: onAC, batteryPercent: percent,
                          isCharging: charging)
    }
}
