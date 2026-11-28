import Testing
import Foundation
@testable import Garland

struct OnboardingTests {
    private typealias Net = WLEDClient.ScannedNetwork

    @Test func picksRememberedNetworkWhenBoardSeesIt() {
        let nets = [Net(ssid: "Neighbour", rssi: -40), Net(ssid: "Home2.4G", rssi: -70)]
        #expect(WLEDClient.preferredNetwork(in: nets, remembered: "Home2.4G") == "Home2.4G")
    }

    @Test func fallsBackToStrongestWhenRememberedIsOutOfRange() {
        let nets = [Net(ssid: "Weak", rssi: -80), Net(ssid: "Strong", rssi: -45), Net(ssid: "Mid", rssi: -60)]
        #expect(WLEDClient.preferredNetwork(in: nets, remembered: "Dad2.4G") == "Strong")
        #expect(WLEDClient.preferredNetwork(in: nets, remembered: nil) == "Strong")
    }

    @Test func noNetworksMeansNoPick() {
        #expect(WLEDClient.preferredNetwork(in: [], remembered: "Home2.4G") == nil)
    }

    @Test func ledCountComesFromConfigUnlessFactoryDefault() {
        func cfg(_ len: Int) -> [String: Any] { ["hw": ["led": ["ins": [["len": len, "pin": [18]]]]]] }
        #expect(WLEDClient.configuredLEDCount(cfg: cfg(100)) == 100)
        #expect(WLEDClient.configuredLEDCount(cfg: cfg(200)) == 200)
        #expect(WLEDClient.configuredLEDCount(cfg: cfg(30)) == nil)     // заводское значение WLED
        #expect(WLEDClient.configuredLEDCount(cfg: [:]) == nil)
    }
}
