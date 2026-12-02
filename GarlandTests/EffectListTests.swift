import Testing
import Foundation
@testable import Garland

struct EffectListTests {
    @Test func effectIDsAreUnique() {
        let ids = CuratedEffect.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        let flat = CuratedEffect.all.compactMap { $0.flat?.id }
        #expect(Set(flat).count == flat.count)
        #expect(Set(flat).isDisjoint(with: ids))
    }

    @Test func runningLightIsOneDotOnBlackInAnyColour() {
        let warm = WLEDClient.effectLook(for: CuratedEffect.runningLightID, palette: 0, tint: nil)
        #expect(warm.palette == 0)
        #expect(warm.colors[1] == [0, 0, 0])            // фон
        #expect(warm.colors[2] == [1, 1, 1])            // иначе WLED рисует вторую точку
        let red = WLEDClient.effectLook(for: CuratedEffect.runningLightID, palette: 0, tint: .red)
        #expect(red.colors[0] == [255, 0, 0])
        #expect(red.colors[1] == [0, 0, 0])
    }

    @Test func tintReplacesTheBakedPalette() {
        let native = WLEDClient.effectLook(for: 38, palette: 50, tint: nil)
        #expect(native.palette == 50)
        let blue = WLEDClient.effectLook(for: 38, palette: 50, tint: .blue)
        #expect(blue.palette == 4)                      // «градиент цветов» WLED
        #expect(blue.colors[0] == [0, 0, 255])
        #expect(blue.colors[1] == [0, 0, 63])
    }

    @Test func stripWithoutMapGetsFlatVariants() {
        let aurora = CuratedEffect.all.first { $0.title == "Северное сияние" }!
        #expect(aurora.look(mapped: true).fx == 174)
        #expect(aurora.look(mapped: false).fx == 38)
        #expect(CuratedEffect.find(fx: 38) == aurora)
        #expect(CuratedEffect.visible(mapped: false).contains { $0.id == CuratedEffect.runningLightID })
        #expect(!CuratedEffect.visible(mapped: true).contains { $0.id == CuratedEffect.runningLightID })
    }
}
