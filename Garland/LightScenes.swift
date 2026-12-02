import Foundation
import Observation

/// Готовый эффект WLED с «зашитыми» палитрой и настройками — пользователю не нужно ничего выбирать.
struct CuratedEffect: Identifiable, Hashable {
    let id: Int          // fx id в WLED 16.0.1 (см. docs/ESP32.md)
    let title: String
    let icon: String
    let palette: Int
    let speed: Int
    let intensity: Int
    /// Замена для гирлянды без карты. Объёмные (2D) эффекты WLED на простой ленте не работают
    /// и превращаются в ровную заливку первым цветом — вместо них берём похожий эффект для ленты.
    var flat: Flat? = nil
    /// Идёт строго вдоль провода; на гирлянде с 2D-картой WLED вёл бы его по сетке, поэтому там скрыт.
    var wireOnly = false
    /// Что ползунок «черепаха — кролик» может отправить в WLED. Измерено на ленте (28.11.2026):
    /// у части эффектов на максимуме картинка перескакивает через светодиоды и выглядит медленнее,
    /// а у части первый ползунок WLED — вообще не скорость. nil — ползунок не показываем.
    var speedRange: ClosedRange<Int>? = 10...255

    struct Flat: Hashable {
        let id: Int; let palette: Int; let speed: Int; let intensity: Int
        var speedRange: ClosedRange<Int>? = 10...255
    }
    /// Что реально отправляется в WLED.
    struct Look: Equatable { let fx: Int; let palette: Int; let speed: Int; let intensity: Int; let speedRange: ClosedRange<Int>? }

    func look(mapped: Bool) -> Look {
        if !mapped, let f = flat { return Look(fx: f.id, palette: f.palette, speed: f.speed, intensity: f.intensity, speedRange: f.speedRange) }
        return Look(fx: id, palette: palette, speed: speed, intensity: intensity, speedRange: speedRange)
    }

    /// Сцена хранит fx id на момент сохранения. Объёмный эффект на ленте без карты заменяем вариантом для ленты,
    /// иначе, например, «Камин» превращается в ровную оранжевую заливку.
    static func resolve(fx: Int, palette: Int, speed: Int, intensity: Int, mapped: Bool) -> Look {
        if !mapped, let c = all.first(where: { $0.id == fx }), let f = c.flat {
            return Look(fx: f.id, palette: f.palette, speed: f.speed, intensity: f.intensity, speedRange: f.speedRange)
        }
        let range: ClosedRange<Int>?
        if let c = find(fx: fx) { range = c.id == fx ? c.speedRange : c.flat?.speedRange } else { range = 10...255 }
        return Look(fx: fx, palette: palette, speed: speed, intensity: intensity, speedRange: range)
    }

    /// Эффекты для плиток главного экрана: с картой — объёмные, без карты — те же названия в варианте для ленты.
    static func visible(mapped: Bool) -> [CuratedEffect] { all.filter { !(mapped && $0.wireOnly) } }

    /// Найти плитку по fx id из WLED или из сохранённой сцены (подходит и id замены для ленты).
    static func find(fx: Int) -> CuratedEffect? { all.first { $0.id == fx } ?? all.first { $0.flat?.id == fx } }

    /// fx 28 «Chase» с шириной 0: одна точка шагает от платы к концу провода и начинает заново.
    /// Проверено на ленте в 101 пиксель: скорость 24 — около 10 светодиодов в секунду, вся лента за 9 с.
    /// Выше 48 точка проходит ленту быстрее 5 с и начинает прыгать через светодиоды.
    static let runningLightID = 28

    static let all: [CuratedEffect] = [
        CuratedEffect(id: runningLightID, title: "Бегущий огонёк", icon: "ellipsis", palette: 0, speed: 24, intensity: 0, wireOnly: true, speedRange: 0...48),
        CuratedEffect(id: 196, title: "Водопад", icon: "drop.fill", palette: 9, speed: 128, intensity: 170,
                      flat: Flat(id: 110, palette: 9, speed: 80, intensity: 128)),          // Flow
        CuratedEffect(id: 43,  title: "Дождь", icon: "cloud.rain.fill", palette: 9, speed: 150, intensity: 128, speedRange: 10...190),
        CuratedEffect(id: 80,  title: "Снежинки", icon: "snowflake", palette: 36, speed: 90, intensity: 128),
        CuratedEffect(id: 188, title: "Огонь", icon: "flame.fill", palette: 35, speed: 128, intensity: 128,
                      flat: Flat(id: 75, palette: 35, speed: 70, intensity: 128)),          // Lake в огненной палитре: плавный перелив.
                                                                                            // Fire 2012 на гирлянде просто моргает, и скорость у него не скорость
        CuratedEffect(id: 102, title: "Свечи", icon: "light.max", palette: 35, speed: 100, intensity: 110),
        CuratedEffect(id: 174, title: "Северное сияние", icon: "sparkles", palette: 50, speed: 90, intensity: 128,
                      flat: Flat(id: 38, palette: 50, speed: 24, intensity: 128)),          // Aurora
        CuratedEffect(id: 165, title: "Волны", icon: "water.waves", palette: 9, speed: 110, intensity: 128,
                      flat: Flat(id: 101, palette: 51, speed: 128, intensity: 128)),        // Pacifica
        CuratedEffect(id: 178, title: "Плазма", icon: "circle.hexagongrid.fill", palette: 11, speed: 110, intensity: 128,
                      flat: Flat(id: 97, palette: 11, speed: 110, intensity: 128, speedRange: nil)),  // Plasma: первый ползунок — фаза, не скорость
        CuratedEffect(id: 164, title: "Дрейф", icon: "tornado", palette: 11, speed: 120, intensity: 128,
                      flat: Flat(id: 67, palette: 11, speed: 100, intensity: 128)),         // Colorwaves
        CuratedEffect(id: 42,  title: "Фейерверк", icon: "fireworks", palette: 11, speed: 128, intensity: 160, speedRange: nil),  // скорости у эффекта нет
        CuratedEffect(id: 121, title: "Капли", icon: "circle.dotted", palette: 6, speed: 128, intensity: 128,
                      flat: Flat(id: 79, palette: 6, speed: 128, intensity: 128)),          // Ripple
        CuratedEffect(id: 74,  title: "Мерцание", icon: "sparkle", palette: 48, speed: 128, intensity: 128),
        CuratedEffect(id: 65,  title: "Радуга", icon: "rainbow", palette: 11, speed: 60, intensity: 128),
        CuratedEffect(id: 76,  title: "Метеоры", icon: "moon.stars.fill", palette: 11, speed: 150, intensity: 128),
        CuratedEffect(id: 217, title: "Галактика", icon: "globe", palette: 11, speed: 110, intensity: 128,
                      flat: Flat(id: 106, palette: 11, speed: 110, intensity: 128)),        // Twinkleup
        CuratedEffect(id: 152, title: "ДНК", icon: "waveform.path", palette: 11, speed: 110, intensity: 128,
                      flat: Flat(id: 64, palette: 11, speed: 64, intensity: 128)),          // Juggle
    ]
}

/// Сцена для WLED: цвет или эффект с настройками. Исполняется контроллером, телефон не нужен.
struct LightScene: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var brightness: Int           // 1…255
    var color: RGB?               // сплошной цвет
    var effect: Int?              // fx id
    var palette: Int = 0
    var speed: Int = 128
    var intensity: Int = 128
    /// Эффект конструктора (считает телефон).
    var constructor: ConstructorSpec? = nil
    /// Свой цвет поверх эффекта; nil — родные цвета эффекта.
    var tint: RGB? = nil
}

@Observable
final class LightSceneStore {
    private(set) var scenes: [LightScene] = []
    private let key = "wled.scenes.v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let s = try? JSONDecoder().decode([LightScene].self, from: d) {
            scenes = s
        } else {
            scenes = [
                LightScene(name: "Тёплый вечер", brightness: 120, color: RGB(red: 255, green: 140, blue: 40)),
                LightScene(name: "Снегопад", brightness: 140, effect: 80, palette: 36, speed: 90, intensity: 128),
                LightScene(name: "Камин", brightness: 160, effect: 188, palette: 35, speed: 128, intensity: 128),
            ]
        }
    }

    func add(_ s: LightScene) { scenes.append(s); save() }
    func remove(_ s: LightScene) { scenes.removeAll { $0.id == s.id }; save() }
    func move(from: IndexSet, to: Int) { scenes.move(fromOffsets: from, toOffset: to); save() }

    private func save() {
        if let d = try? JSONEncoder().encode(scenes) { UserDefaults.standard.set(d, forKey: key) }
    }
}
