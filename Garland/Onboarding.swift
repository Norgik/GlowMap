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
            Section("Домашняя сеть Wi‑Fi") {
                if networks.isEmpty {
                    HStack { ProgressView(); Text("Плата ищет сети…").foregroundStyle(.secondary) }
                }
                ForEach(networks) { n in
                    Button {
                        ssid = n.ssid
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
                SecureField("Пароль от этой сети", text: $password)
            }
            Section("Гирлянда") {
                TextField("Название, например Ёлка", text: $name)
                Picker("Светодиодов", selection: $ledCount) {
                    Text("100").tag(100); Text("200").tag(200); Text("Другое").tag(-1)
                }
                .pickerStyle(.segmented)
                if ledCount == -1 { Stepper("Своё число: \(customCount)", value: $customCount, in: 10...1000, step: 10) }
            }
            Section {
                Button {
                    Task { await provision() }
                } label: { Label("Подключить", systemImage: "checkmark.circle").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .disabled(ssid.isEmpty || password.isEmpty)
            } footer: {
                Text("Пароль уходит только в плату по её собственной сети и в приложении не хранится. ESP32 работает лишь в сетях 2,4 ГГц — в списке только они.")
            }
        }
    }

    private var waitHomeView: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepRow(1, "Плата перезагружается и входит в сеть «\(ssid)»", done: false)
            stepRow(2, "Верните телефон в домашний Wi‑Fi (Настройки → Wi‑Fi → ваша сеть)", done: false)
            HStack { ProgressView(); Text("Ищу «\(name.isEmpty ? (ap?.mdns ?? "плату") : name)» в сети… до 2 минут").foregroundStyle(.secondary) }
            Spacer()
        }
        .padding(20)
    }

    private var doneView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundStyle(.green)
            Text("«\(name.isEmpty ? (ap?.mdns ?? "Гирлянда") : name)» подключена").font(.title3.bold())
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

    private func centered(_ text: String, spinner: Bool) -> some View {
        VStack(spacing: 12) { if spinner { ProgressView() }; Text(text) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stepRow(_ n: Int, _ text: String, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle").font(.title3).foregroundStyle(done ? .green : .secondary)
            Text(LocalizedStringKey(text))
        }
    }

    // MARK: логика

    private func startWaitingForAP() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                if let info = await WLEDClient.apInfo() {
                    ap = info
                    step = .configure
                    networks = await WLEDClient.apScanNetworks()
                    return
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func provision() async {
        step = .provisioning
        let count = ledCount == -1 ? customCount : ledCount
        let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Гирлянда" : name.trimmingCharacters(in: .whitespaces)
        guard await WLEDClient.apProvision(ssid: ssid, password: password, name: finalName, ledCount: count) else {
            step = .failed("Плата не приняла настройки. Проверьте, что телефон всё ещё подключён к WLED-AP, и попробуйте снова.")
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
                    wled.connect(host: host)
                    step = .done
                    return
                }
                try? await Task.sleep(for: .seconds(4))
            }
            step = .failed("Плата не появилась в домашней сети за 2 минуты. Чаще всего — неверный пароль. Включите плату заново: если снова видна WLED-AP, повторите мастер.")
        }
    }

    private static func reachable(_ host: String) async -> Bool {
        guard let url = URL(string: "http://\(host)/json/info") else { return false }
        return (try? await URLSession.shared.data(from: url)) != nil
    }
}
