import SwiftUI

/// «Ещё»: карта и сканирование, конструктор, таймер — и раздел разработчика со старыми экранами.
struct MoreView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showWLED = false
    @State private var showScan = false
    @State private var showTreeScan = false
    @State private var showMap = false
    @State private var showLegacy = false
    @State private var showLab = false
    @State private var showDiag = false
    @State private var showSchedule = false
    @State private var showText = false
    @State private var showConstructor = false
    @State private var showBoards = false

    @AppStorage("ui.advanced") private var advanced = false
    @AppStorage(Lang.key) private var language = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showBoards = true } label: { Label("Подключить или выбрать гирлянду", systemImage: "lightbulb.led") }
                    Button { showScan = true } label: { Label("Сканировать: окно или стена", systemImage: "camera.viewfinder") }
                    Button { showTreeScan = true } label: { Label("Сканировать ёлку (с 4 сторон)", systemImage: "tree.fill") }
                    Button { showSchedule = true } label: { Label("Расписание", systemImage: "clock") }
                } header: { Text("Гирлянда") } footer: {
                    Text("Сканирование строит карту расположения светодиодов и сразу записывает её в гирлянду — после этого объёмные эффекты идут по её форме. Повторять только когда гирлянду перевесили.")
                }

                Section {
                    Picker(selection: $language) {
                        Text("Как в телефоне").tag("")
                        Text(verbatim: "Русский").tag("ru")
                        Text(verbatim: "Norsk").tag("nb")
                    } label: { Label("Язык", systemImage: "globe") }
                }

                Section {
                    Toggle("Расширенные функции", isOn: $advanced)
                } footer: { Text("Конструктор эффектов, бегущий текст, проверка карты, настройки платы и инструменты разработчика.") }

                if advanced {
                    Section("Расширенные") {
                        Button { showConstructor = true } label: { Label("Конструктор эффектов (с телефона)", systemImage: "slider.horizontal.3") }
                        Button { showText = true } label: { Label("Бегущий текст", systemImage: "textformat") }
                        Button { showMap = true } label: { Label("Проверка карты и рисование", systemImage: "hand.tap") }
                        Button { showWLED = true } label: { Label("Подробности и настройки платы", systemImage: "wrench.and.screwdriver") }
                    }
                    Section {
                        Button { showLegacy = true } label: { Label("Старый Bluetooth-контроллер", systemImage: "antenna.radiowaves.left.and.right") }
                        Button { showLab = true } label: { Label("Лаборатория пикселей (BLE)", systemImage: "flask") }
                        Button { showDiag = true } label: { Label("Диагностика BLE", systemImage: "waveform.path.ecg") }
                    } header: { Text("Разработчик") } footer: {
                        Text("Экраны первого этапа: родная плата LEDDMX-00 по Bluetooth. Для гирлянды на ESP32 не нужны.")
                    }
                }
            }
            .navigationTitle("Ещё")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .sheet(isPresented: $showWLED) { WLEDView() }
            .sheet(isPresented: $showBoards) { BoardsView() }
            .sheet(isPresented: $showSchedule) { ScheduleView() }
            .sheet(isPresented: $showText) { TextEffectView() }
            .sheet(isPresented: $showConstructor) { ConstructorView() }
            .fullScreenCover(isPresented: $showScan) { ScanView() }
            .fullScreenCover(isPresented: $showTreeScan) { ScanView(treeMode: true) }
            .fullScreenCover(isPresented: $showMap) { MapView() }
            .fullScreenCover(isPresented: $showLegacy) { LegacyWrapper { ContentView() } }
            .sheet(isPresented: $showLab) { PixelLabView() }
            .sheet(isPresented: $showDiag) { DiagnosticsView() }
        }
    }
}

/// Обёртка с кнопкой «Закрыть» для старых полноэкранных экранов.
struct LegacyWrapper<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack(alignment: .topTrailing) {
            content()
            Button("Закрыть") { dismiss() }
                .buttonStyle(.bordered)
                .padding(.top, 54).padding(.trailing, 12)
        }
    }
}
