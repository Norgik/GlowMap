import SwiftUI

/// Список гирлянд в сети + мастер добавления новой. Всё, что раньше делалось через веб-интерфейс
/// WLED (имя сети, пароль, длина ленты, имя платы), теперь — в приложении.
struct BoardsView: View {
    @Environment(WLEDClient.self) private var wled
    @Environment(\.dismiss) private var dismiss
    @State private var showAdd = false
    @State private var showDetails = false
    @State private var names: [String: String] = [:]   // host → имя из /json/info

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if wled.discovered.isEmpty {
                        HStack { ProgressView(); Text("Ищу гирлянды в сети…").foregroundStyle(.secondary) }
                    }
                    ForEach(wled.discovered.sorted(by: { $0.key < $1.key }), id: \.key) { mdns, host in
                        Button {
                            wled.connect(host: host)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "lightbulb.led.fill").foregroundStyle(host == wled.host && wled.isReady ? .green : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(names[host] ?? WLEDClient.friendlyNames[host] ?? mdns).font(.body)
                                    Text(mdns).font(.caption2).foregroundStyle(.tertiary)
                                }
                                Spacer()
                                if host == wled.host && wled.isReady { Text("подключена").font(.caption).foregroundStyle(.green) }
                            }
                        }
                        .tint(.primary)
                    }
                } header: { Text("Гирлянды в сети") } footer: {
                    Text("Нажмите, чтобы переключиться. Если гирлянда включена, но её нет в списке — подождите 10 секунд или добавьте её заново.")
                }

                Section {
                    Button { showAdd = true } label: { Label("Добавить новую гирлянду", systemImage: "plus.circle.fill") }
                    Button("Искать ещё раз") { wled.startBrowsing(keepPhase: wled.isReady) }
                }

                Section {
                    Button { showDetails = true } label: { Label("Подробности и настройки платы", systemImage: "wrench.and.screwdriver") }
                } footer: { Text("Адрес, длина ленты, загрузка карты, режим адресации — для тех, кому нужно.") }
            }
            .navigationTitle("Гирлянды")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .sheet(isPresented: $showAdd) { AddBoardView() }
            .sheet(isPresented: $showDetails) { WLEDView() }
            .task {
                wled.startBrowsing(keepPhase: wled.isReady)
                // Подтягиваем человеческие имена из самих плат
                for _ in 0..<6 {
                    for (_, host) in wled.discovered where names[host] == nil {
                        if let n = await Self.boardName(host: host) { names[host] = n }
                    }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    static func boardName(host: String) async -> String? {
        guard let url = URL(string: "http://\(host)/json/info"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let n = j["name"] as? String, n != "WLED" else { return nil }
        return n
    }
}

/// Мастер: плата в розетку → телефон в WLED-AP → выбрать сеть из списка → пароль → имя и длина → готово.
struct AddBoardView: View {
    @Environment(WLEDClient.self) private var wled
    @Environment(\.dismiss) private var dismiss

    enum Step { case waitAP, configure, provisioning, waitHome, done, failed(String) }
    @State private var step: Step = .waitAP
    @State private var ap: WLEDClient.APInfo?
    @State private var networks: [WLEDClient.ScannedNetwork] = []
    @State private var ssid = ""
    @State private var password = ""
    @State private var name = ""
    @State private var ledCount = 200
    @State private var customCount = 150
    @State private var pollTask: Task<Void, Never>?
    @State private var showAllNetworks = false
    @State private var pickedByApp = false          // сеть выбрало приложение, а не человек
    @State private var boardPreconfigured = false   // имя и длина уже записаны в плату
    @FocusState private var passwordFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .waitAP: waitAPView
                case .configure: configureView
                case .provisioning: centered("Записываю настройки в плату…", spinner: true)
                case .waitHome: waitHomeView
                case .done: doneView
                case .failed(let m): failedView(m)
                }
            }
            .navigationTitle("Новая гирлянда")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { pollTask?.cancel(); dismiss() } } }
        }
        .onAppear { startWaitingForAP() }
        .onDisappear { pollTask?.cancel() }
    }

    // MARK: шаги

    private var waitAPView: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepRow(1, "Включите плату гирлянды в розетку", done: false)
            stepRow(2, "Откройте Настройки → Wi‑Fi и подключитесь к сети **WLED-AP** (пароль `wled1234`)", done: false)
            stepRow(3, "Вернитесь сюда — дальше всё сделаю сам", done: false)
            HStack { ProgressView(); Text("Жду подключения к плате…").foregroundStyle(.secondary) }
                .padding(.top, 8)
            Text("Сеть WLED-AP появляется через полминуты после включения. Если её нет — плата уже подключена к Wi‑Fi: закройте мастер и найдите её в списке гирлянд.")
                .font(.caption).foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(20)
    }

    private var configureView: some View {
        Form {
            Section {
                if networks.isEmpty {
                    HStack { ProgressView(); Text("Плата ищет сети…").foregroundStyle(.secondary) }
                } else {
                    HStack {
                        Image(systemName: "wifi").foregroundStyle(.tint)
                        Text(ssid.isEmpty ? tr("Сеть не выбрана") : ssid).font(.body.weight(.semibold))
                        Spacer()
                        Button(showAllNetworks ? "Скрыть" : "Другая") { showAllNetworks.toggle() }
                            .buttonStyle(.borderless)
                    }
                    if showAllNetworks {
                        ForEach(networks) { n in
                            Button {
                                ssid = n.ssid; pickedByApp = false; showAllNetworks = false; passwordFocused = true
                            } label: {
                                HStack {
                                    Image(systemName: ssid == n.ssid ? "checkmark.circle.fill" : "circle")
                                    Text(n.ssid)
                                    Spacer()
                                    Image(systemName: n.rssi > -60 ? "wifi" : (n.rssi > -75 ? "wifi.exclamationmark" : "wifi.slash")).foregroundStyle(.secondary)
                                }
                            }
                            .tint(.primary)
                        }
                    }
                }
                SecureField("Пароль от этой сети", text: $password)
                    .focused($passwordFocused)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .onSubmit { if canProvision { Task { await provision() } } }
            } header: { Text("Домашняя сеть Wi‑Fi") } footer: {
                Text((pickedByApp ? tr("Отмечена самая сильная сеть рядом с гирляндой. Если это не ваша — нажмите «Другая». ") : "")
                     + tr("Пароль можно не набирать: Настройки → Wi‑Fi → ⓘ у своей сети → нажать на пароль → «Скопировать», а здесь вставить."))
            }
            if !boardPreconfigured {
                Section("Гирлянда") {
                    TextField("Название, например Ёлка", text: $name)
                    Picker("Светодиодов", selection: $ledCount) {
                        Text("100").tag(100); Text("200").tag(200); Text("Другое").tag(-1)
                    }
                    .pickerStyle(.segmented)
                    if ledCount == -1 { Stepper("Своё число: \(customCount)", value: $customCount, in: 10...1000, step: 10) }
                }
            }
            Section {
                Button {
                    Task { await provision() }
                } label: { Label("Подключить", systemImage: "checkmark.circle").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .disabled(!canProvision)
            } footer: {
                Text((boardPreconfigured ? tr("«\(name)», \(ledCount == -1 ? customCount : ledCount) светодиодов — уже записано в плате. ") : "")
                     + tr("Пароль уходит только в плату по её собственной сети и в приложении не хранится."))
            }
        }
    }

    private var canProvision: Bool { !ssid.isEmpty && !password.isEmpty }

    private var waitHomeView: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepRow(1, "Плата перезагружается и входит в сеть «\(ssid)»", done: false)
            stepRow(2, "Верните телефон в домашний Wi‑Fi (Настройки → Wi‑Fi → ваша сеть)", done: false)
            HStack { ProgressView(); Text("Ищу «\(name.isEmpty ? (ap?.mdns ?? tr("плату")) : name)» в сети… до 2 минут").foregroundStyle(.secondary) }
            Spacer()
        }
        .padding(20)
    }

    private var doneView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundStyle(.green)
            Text("«\(name.isEmpty ? (ap?.mdns ?? tr("Гирлянда")) : name)» подключена").font(.title3.bold())
            Text("\(ledCount == -1 ? customCount : ledCount) светодиодов · GPIO 18 · RGB").foregroundStyle(.secondary)
            Button("Готово") { dismiss() }.buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 48)).foregroundStyle(.orange)
            Text(message).multilineTextAlignment(.center)
            Button("Попробовать снова") { step = .waitAP; startWaitingForAP() }.buttonStyle(.bordered)
        }
        .padding()
    }

    private func centered(_ text: LocalizedStringKey, spinner: Bool) -> some View {
        VStack(spacing: 12) { if spinner { ProgressView() }; Text(text) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stepRow(_ n: Int, _ text: LocalizedStringKey, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle").font(.title3).foregroundStyle(done ? .green : .secondary)
            Text(text)
        }
    }

    // MARK: логика

    private func startWaitingForAP() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                if let info = await WLEDClient.apInfo() {
                    ap = info
                    // Что уже записано в плате — не спрашиваем заново
                    if name.isEmpty, let n = info.name { name = n }
                    if let c = info.ledCount {
                        if c == 100 || c == 200 { ledCount = c } else { ledCount = -1; customCount = c }
                    }
                    boardPreconfigured = info.name != nil && info.ledCount != nil
                    step = .configure
                    networks = await WLEDClient.apScanNetworks()
                    if ssid.isEmpty {
                        let remembered = WLEDClient.lastHomeSSID
                        if let pick = WLEDClient.preferredNetwork(in: networks, remembered: remembered) {
                            ssid = pick
                            pickedByApp = pick != remembered
                        } else {
                            showAllNetworks = true
                        }
                    }
                    passwordFocused = true
                    return
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func provision() async {
        step = .provisioning
        let count = ledCount == -1 ? customCount : ledCount
        let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? tr("Гирлянда") : name.trimmingCharacters(in: .whitespaces)
        guard await WLEDClient.apProvision(ssid: ssid, password: password, name: finalName, ledCount: count) else {
            step = .failed(tr("Плата не приняла настройки. Проверьте, что телефон всё ещё подключён к WLED-AP, и попробуйте снова."))
            return
        }
        password = ""
        step = .waitHome
        let mdns = ap?.mdns ?? ""
        let host = mdns + ".local"
        var m = WLEDClient.friendlyNames; m[host] = finalName; WLEDClient.friendlyNames = m
        pollTask?.cancel()
        pollTask = Task {
            let deadline = Date.now.addingTimeInterval(120)
            while !Task.isCancelled && Date.now < deadline {
                var alive = await BoardsView.boardName(host: host) != nil
                if !alive { alive = await Self.reachable(host) }
                if alive {
                    WLEDClient.lastHomeSSID = ssid
                    wled.connect(host: host)
                    step = .done
                    return
                }
                try? await Task.sleep(for: .seconds(4))
            }
            step = .failed(tr("Плата не появилась в домашней сети за 2 минуты. Чаще всего — неверный пароль. Включите плату заново: если снова видна WLED-AP, повторите мастер."))
        }
    }

    private static func reachable(_ host: String) async -> Bool {
        guard let url = URL(string: "http://\(host)/json/info") else { return false }
        return (try? await URLSession.shared.data(from: url)) != nil
    }
}
