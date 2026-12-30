import SwiftUI
import WidgetKit

@main
struct PCPowerWidgetBundle: WidgetBundle {
    var body: some Widget {
        PCPowerWidget()
        PowerLiveActivity()
        if #available(iOS 18.0, *) {
            WakeControlWidget()
            SleepControlWidget()
            LockControlWidget()
        }
    }
}