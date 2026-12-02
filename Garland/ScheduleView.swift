import SwiftUI

/// Расписание и плейлист — живут в самом WLED (NTP-время, таймеры, пресеты), телефон не нужен.
struct ScheduleView: View {
    @Environment(WLEDClient.self) private var wled
    @Environment(LightSceneStore.self) private var scenes
    @Environment(\.dismiss) private var dismiss

    @State private var onTime = Calendar.current.date(from: DateComponents(hour: 17, minute: 0)) ?? .now
    @State private var offTime = Calendar.current.date(from: DateComponents(hour: 23, minute: 30)) ?? .now
    @State private var onEnabled = true
    @State private var offEnabled = true
    /// Что показывать: "" — не выбрано, "all" — все сцены по очереди, иначе id одной сцены. Хранится отдельно для каждой гирлянды.
    @State private var choice = ""
    @State private var playlistSeconds = 120.0
    @State private var status: String?
    @State private var deviceTime: String?
    @State private var busy = false

    /// Пресеты WLED, которые занимает приложение: 1…40 — сцены по порядку; 200 — «что показывать»
    /// (одна сцена или плейлист): его же гирлянда включает после подачи питания и вечером по таймеру;
    /// 201 — «выключить», 202 — «просто включить».
    private let playPresetID = 200
    private let offPresetID = 201
    private let onPresetID = 202

    private var plainScenes: [LightScene] { scenes.scenes.filter { $0.constructor == nil } }
    private var choiceKey: String { "playlist.choice." + (wled.host ?? "") }
    private var secondsKey: String { "playlist.seconds." + (wled.host ?? "") }
    private var choiceTitle: String? {
        if choice == "all" { return tr("все сцены по очереди") }
        return (plainScenes.first { $0.id.uuidString == choice }?.name).map(trKey)
    }
    private var intervalText: String {
        let s = Int(playlistSeconds)
        return s < 60 ? tr("\(s) с") : (s % 60 == 0 ? tr("\(s / 60) мин") : tr("\(s / 60) мин \(s % 60) с"))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack { Text("Время контроллера"); Spacer(); Text(deviceTime ?? "—").foregroundStyle(.secondary).font(.caption) }
                    if let t = deviceTime, t.hasPrefix("1970") {
                        Button("Включить синхронизацию времени (NTP)") { Task { _ = await wled.enableNTP(); await refresh() } }
                    }
                } footer: { Text("Таймеры работают по часам контроллера; он берёт время из интернета (NTP).") }

                Section {
                    ForEach(plainScenes) { s in
                        choiceRow(trKey(s.name), icon: s.color != nil ? "circle.fill" : "sparkles", selected: choice == s.id.uuidString) {
                            Task { await choose(scene: s) }
                        }
                    }
                    if plainScenes.count > 1 {
                        choiceRow(tr("Все по очереди"), icon: "repeat", selected: choice == "all") { Task { await chooseAll() } }
                    }
                    if choice == "all" {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Смена каждые \(intervalText)").font(.subheadline)
                            Slider(value: $playlistSeconds, in: 10...900, step: 10) { editing in
                                if !editing { Task { await chooseAll() } }
                            }
                        }
                    }
                } header: { Text("Что показывать") } footer: {
                    Text("Нажмите — включится сразу, остальное выключится. Этот же выбор гирлянда запустит сама: после включения в розетку и вечером по расписанию. Сцены добавляются на главном экране.")
                }
                .disabled(!wled.isReady || busy)

                Section {
                    Toggle("Включать вечером", isOn: $onEnabled)
                    if onEnabled { DatePicker("Время включения", selection: $onTime, displayedComponents: .hourAndMinute) }
                    Toggle("Выключать ночью", isOn: $offEnabled)
                    if offEnabled { DatePicker("Время выключения", selection: $offTime, displayedComponents: .hourAndMinute) }
                    Button {
                        Task { await saveTimers() }
                    } label: { HStack { Label("Записать расписание в гирлянду", systemImage: "clock.badge.checkmark"); Spacer(); if busy { ProgressView() } } }
                    .disabled(!wled.isReady || busy)
                } header: { Text("По часам") } footer: {
                    Text("Вечером включится: \(choiceTitle ?? tr("то, что горело перед выключением")). Расписание хранится в самой гирлянде, телефон для него не нужен.")
                }

                if let status { Section { Text(status).font(.caption) } }
            }
            .navigationTitle("Расписание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .task {
                choice = UserDefaults.standard.string(forKey: choiceKey) ?? ""
                let saved = UserDefaults.standard.double(forKey: secondsKey)
                if saved >= 10 { playlistSeconds = saved }
                await refresh()
            }
        }
    }

    private func refresh() async {
        deviceTime = await wled.readTime()
        let timers = await wled.readTimers()
        if timers.count >= 2 {
            onEnabled = timers[0].enabled; offEnabled = timers[1].enabled
            onTime = Calendar.current.date(from: DateComponents(hour: timers[0].hour, minute: timers[0].minute)) ?? onTime
            offTime = Calendar.current.date(from: DateComponents(hour: timers[1].hour, minute: timers[1].minute)) ?? offTime
        }
    }

    /// Пресеты сцен в WLED: сцена с индексом k в списке → пресет k+1.
    private func presetID(for scene: LightScene) -> Int? {
        guard let k = scenes.scenes.filter({ $0.constructor == nil }).firstIndex(where: { $0.id == scene.id }) else { return nil }
        return k + 1
    }

    private func choiceRow(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(selected ? Color.accentColor : .secondary)
                Image(systemName: icon).font(.caption).foregroundStyle(.secondary).frame(width: 20)
                Text(title)
                Spacer()
                if selected && busy { ProgressView() }
            }
        }
        .tint(.primary)
    }

    private func remember(_ value: String) {
        choice = value
        UserDefaults.standard.set(value, forKey: choiceKey)
        UserDefaults.standard.set(playlistSeconds, forKey: secondsKey)
    }

    /// Применить сцену к WLED и сохранить как пресет.
    private func storePreset(_ s: LightScene) async -> Int? {
        guard let id = presetID(for: s) else { return nil }
        await wled.apply(s)
        _ = await wled.savePreset(id: id, name: s.name)
        // WLED записывает пресет чуть позже запроса; не даём следующей сцене попасть в него
        try? await Task.sleep(for: .milliseconds(400))
        return id
    }

    /// Одна сцена: включается сразу и становится тем, что гирлянда запускает сама.
    private func choose(scene s: LightScene) async {
        busy = true; defer { busy = false }
        remember(s.id.uuidString)
        await wled.apply(s)                    // смена цвета или эффекта сама останавливает плейлист
        let saved = await wled.savePreset(id: playPresetID, name: s.name)
        let boot = await wled.setBootPreset(playPresetID)
        status = saved && boot ? tr("Горит «\(trKey(s.name))». Гирлянда запомнила выбор.") : (wled.lastError ?? tr("Не удалось записать в гирлянду"))
    }

    /// Все сцены по кругу: запускается сразу и становится тем, что гирлянда запускает сама.
    private func chooseAll() async {
        busy = true; defer { busy = false }
        remember("all")
        var ids: [Int] = []
        for s in plainScenes { if let id = await storePreset(s) { ids.append(id) } }
        guard !ids.isEmpty else { status = tr("Нет сцен"); return }
        let secs = Array(repeating: Int(playlistSeconds), count: ids.count)
        var ok = await wled.savePlaylist(id: playPresetID, name: "Все по очереди", presetIDs: ids, seconds: secs)
        if ok {
            try? await Task.sleep(for: .milliseconds(400))
            ok = await wled.applyPreset(id: playPresetID)
        }
        let boot = await wled.setBootPreset(playPresetID)
        status = ok && boot ? tr("Сцены сменяются по очереди, каждые \(intervalText). Гирлянда запомнила выбор.")
                            : (wled.lastError ?? tr("Не удалось записать в гирлянду"))
    }

    private func saveTimers() async {
        busy = true; defer { busy = false }
        _ = await wled.enableNTP()
        // Команда при сохранении выполняется, поэтому «включить» идёт последней — гирлянда остаётся гореть
        _ = await wled.saveCommandPreset(id: offPresetID, name: "Off", command: ["on": false])
        try? await Task.sleep(for: .milliseconds(400))
        _ = await wled.saveCommandPreset(id: onPresetID, name: "On", command: ["on": true])
        let onPreset = choice.isEmpty ? onPresetID : playPresetID
        let onC = Calendar.current.dateComponents([.hour, .minute], from: onTime)
        let offC = Calendar.current.dateComponents([.hour, .minute], from: offTime)
        let ok = await wled.writeTimers([
            .init(enabled: onEnabled, hour: onC.hour ?? 17, minute: onC.minute ?? 0, presetID: onPreset),
            .init(enabled: offEnabled, hour: offC.hour ?? 23, minute: offC.minute ?? 30, presetID: offPresetID),
        ])
        status = ok ? tr("Расписание записано в гирлянду") : (wled.lastError ?? tr("Не удалось записать"))
        await refresh()
    }
}
