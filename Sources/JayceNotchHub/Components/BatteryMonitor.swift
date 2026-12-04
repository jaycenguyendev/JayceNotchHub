import Foundation
import IOKit.ps
import Observation

@MainActor
@Observable
final class BatteryMonitor {
    var level: Int?
    var isCharging = false
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            level = desc[kIOPSCurrentCapacityKey] as? Int
            isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
        }
    }
}
