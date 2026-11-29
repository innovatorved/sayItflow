import SwiftUI
import KeyboardShortcuts

enum MainWindowSection: String, CaseIterable, Identifiable, Hashable {
    case status
    case dictation
    case history
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: "Status"
        case .dictation: "Dictation"
        case .history: "History"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .status: "waveform.circle"
        case .dictation: "mic"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var vozEngine = VozEngine.shared
    @ObservedObject private var s1Mini = S1MiniEngine.shared

    @State private var selection: MainWindowSection = .status
    @State private var demoText = ""
    @State private var fixingKind: PermissionKind?
    @State private var showPermissionsExpanded = false

    var initialSection: MainWindowSection?

    init(initialSection: MainWindowSection? = nil) {
        self.initialSection = initialSection
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach(MainWindowSection.allCases) { section in
                        Label(section.title, systemImage: section.symbol)
                            .tag(section)
                    }
                } header: {
                    Text("MENU")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(DesignTokens.textMuted)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerView
                    detailContent
                }
                .padding(24)
            }
            .frame(minWidth: 560, minHeight: 520)
            .monochromeCanvas()
        }
        .frame(minWidth: 860, minHeight: 620)
        .onAppear {
            if let initialSection {
                selection = initialSection
            }
            if selection == .status {
                configureTestInjection()
            }
            vozEngine.refreshStatus()
            s1Mini.refreshStatus()
        }
        .onChange(of: selection) { _, section in
            if section == .status {
                configureTestInjection()
            } else {
                appState.clearOnboardingHandlers()
            }
        }
        .onDisappear { appState.clearOnboardingHandlers() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appState.refreshPermissionStatuses()
            vozEngine.refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .sayItFlowSelectSection)) { notification in
            if let target = notification.object as? MainWindowSection {
                selection = target
            }
        }
    }

    private var headerView: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(selection.title)
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.04)
                    .foregroundStyle(DesignTokens.textPrimary)

                Text(subtitleForSection(selection))
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            Spacer()

            if selection == .status {
                let badge = StatusBadge(
                    kind: appState.statusLabel == "Ready" ? .granted : (appState.statusLabel == "Listening…" ? .info : .warning),
                    text: appState.statusLabel,
                    showDot: true
                )
                if appState.permissionsNeedAttention {
                    Button {
                        showPermissionsExpanded = true
                    } label: {
                        badge
                    }
                    .buttonStyle(.plain)
                    .help("Show missing macOS permissions")
                } else {
                    badge
                }
            }
        }
        .padding(.bottom, 4)
    }

    private func subtitleForSection(_ section: MainWindowSection) -> String {
        switch section {
        case .status: "Permissions, on-device speech models, and quick dictation test."
        case .dictation: "Hotkey trigger, language, AI text cleanup, vocabulary, and system preferences."
        case .history: "Every dictation automatically saved locally with exact timestamps."
        case .about: "SayItFlow version information and open-source models."
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selection {
        case .status:
            statusDetail
        case .dictation:
            dictationDetail
        case .history:
            TranscriptHistoryView()
        case .about:
            aboutDetail
        }
    }

    // MARK: - Status Detail

    private var statusDetail: some View {
        VStack(spacing: 14) {
            permissionsCard

            // On-Device AI Models Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("ON-DEVICE AI MODELS")
                        .font(DesignTokens.fontMono(size: 10, weight: .medium))
                        .tracking(DesignTokens.trackingLoose)
                        .foregroundStyle(DesignTokens.textMuted)
                    Spacer()
                    Text("100% Private · Apple Silicon")
                        .font(DesignTokens.fontMono(size: 10))
                        .foregroundStyle(DesignTokens.textMuted)
                }

                // Row 1: Voz STT
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Desert Ant Voz")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DesignTokens.textPrimary)
                                .lineLimit(1)
                            Text("STT")
                                .font(DesignTokens.fontMono(size: 9, weight: .medium))
                                .foregroundStyle(DesignTokens.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(DesignTokens.borderSubtle.opacity(0.6), in: RoundedRectangle(cornerRadius: 3))
                        }
                        Text("Parakeet 0.6B · 467 MB · Neural Engine · 25 Languages")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    Spacer()
                    if vozEngine.isDownloading {
                        ProgressView(value: max(vozEngine.downloadProgress, 0.05))
                            .frame(width: 80)
                    } else if vozEngine.isDownloaded {
                        StatusBadge(kind: .granted, text: "Ready")
                    } else {
                        Button("Download (467 MB)") {
                            Task { try? await vozEngine.downloadModel() }
                        }
                        .buttonStyle(MonochromePrimaryButtonStyle(isCompact: true))
                    }
                }

                Divider().overlay(DesignTokens.borderSubtle)

                // Row 2: Embedded In-Process Normalizer (Emberon-2 or S1-mini)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(s1Mini.selectedModel.shortName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DesignTokens.textPrimary)
                                .lineLimit(1)
                            Text("Normalizer")
                                .font(DesignTokens.fontMono(size: 9, weight: .medium))
                                .foregroundStyle(DesignTokens.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(DesignTokens.borderSubtle.opacity(0.6), in: RoundedRectangle(cornerRadius: 3))
                        }
                        Text(s1Mini.selectedModel.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    Spacer()
                    if s1Mini.isDownloading {
                        ProgressView(value: max(s1Mini.downloadProgress, 0.05))
                            .frame(width: 80)
                    } else if s1Mini.isDownloaded {
                        StatusBadge(kind: .granted, text: "Ready")
                    } else {
                        Button("Download (\(s1Mini.selectedModel.sizeMB) MB)") {
                            Task { try? await s1Mini.downloadModel() }
                        }
                        .buttonStyle(MonochromePrimaryButtonStyle(isCompact: true))
                    }
                }
            }
            .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)

            // Try Dictation Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Interactive Dictation Test")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(-0.02)
                        .foregroundStyle(DesignTokens.textPrimary)
                    Spacer()
                    HotkeyKeyCap(label: settings.hotkeyMode.label, isEmphasized: true)
                }

                Text("\(settings.hotkeyMode.holdInstruction), speak naturally, and release to transcribe instantly.")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $demoText)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 13))
                        .frame(minHeight: 80)
                        .padding(8)

                    if demoText.isEmpty {
                        Text("Dictated text will appear here…")
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.textMuted)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                }
                .background(DesignTokens.surfaceSubtle, in: RoundedRectangle(cornerRadius: DesignTokens.radiusMd))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.radiusMd)
                        .stroke(DesignTokens.borderSubtle, lineWidth: 1)
                )

                if !demoText.isEmpty {
                    HStack {
                        Spacer()
                        Button("Clear Text") { demoText = "" }
                            .buttonStyle(MonochromeOutlineButtonStyle(isCompact: true))
                    }
                }
            }
            .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)
        }
    }

    private var permissionsCard: some View {
        let needsAttention = appState.permissionsNeedAttention
        let isExpanded = needsAttention || showPermissionsExpanded

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("PERMISSIONS")
                    .font(DesignTokens.fontMono(size: 10, weight: .medium))
                    .tracking(DesignTokens.trackingLoose)
                    .foregroundStyle(DesignTokens.textMuted)

                if needsAttention {
                    StatusBadge(kind: .warning, text: "Action required", showDot: true)
                } else {
                    StatusBadge(kind: .granted, text: "All granted", showDot: true)
                }

                Spacer()

                if !needsAttention {
                    Button(showPermissionsExpanded ? "Hide" : "Details") {
                        showPermissionsExpanded.toggle()
                    }
                    .buttonStyle(MonochromeGhostButtonStyle(isCompact: true))
                }
            }

            if isExpanded {
                VStack(spacing: 8) {
                    ForEach(PermissionKind.allCases) { kind in
                        let status = appState.permissionStatuses[kind] ?? .notDetermined
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Text(kind.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                            Spacer()
                            StatusBadge(kind: status.badgeKind, text: status.label, showDot: true)
                            if status != .granted {
                                Button(fixingKind == kind ? "…" : "Grant") {
                                    Task { await fix(kind) }
                                }
                                .buttonStyle(MonochromePrimaryButtonStyle(isCompact: true))
                                .disabled(fixingKind != nil)
                            }
                        }
                        .padding(.vertical, 2)

                        if kind != PermissionKind.allCases.last {
                            Divider().overlay(DesignTokens.borderSubtle)
                        }
                    }
                }
            }
        }
        .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)
    }

    // MARK: - Dictation Detail (Unified Shortcut, Language, AI Cleanup, Vocabulary & System)

    private var dictationDetail: some View {
        VStack(spacing: 14) {
            // Shortcut & Language Card
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Trigger Shortcut")
                            .font(.system(size: 14, weight: .semibold))
                            .tracking(-0.02)
                            .foregroundStyle(DesignTokens.textPrimary)

                        Picker("Trigger Shortcut", selection: $settings.hotkeyMode) {
                            ForEach(HotkeyMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.radioGroup)

                        if settings.hotkeyMode == .custom {
                            HStack(spacing: 8) {
                                Text("Shortcut:")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.textSecondary)
                                KeyboardShortcuts.Recorder("", name: .pushToTalk)
                            }
                            .padding(.top, 2)
                        }

                        Text("Hold >0.25s to dictate; quick tap types normally.")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider().overlay(DesignTokens.borderSubtle)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Spoken Language")
                            .font(.system(size: 14, weight: .semibold))
                            .tracking(-0.02)
                            .foregroundStyle(DesignTokens.textPrimary)

                        Picker("Spoken Language", selection: $settings.selectedLanguage) {
                            ForEach(VozEngine.supportedLanguageOptions) { lang in
                                Text(lang.name).tag(lang.code)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text("Voz supports 25 languages with no auto-detect; choose your primary language for accurate transcription.")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)

            // AI Text Cleanup Card (Embedded In-Process llama.cpp)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("AI Text Cleanup")
                                .font(.system(size: 14, weight: .semibold))
                                .tracking(-0.02)
                                .foregroundStyle(DesignTokens.textPrimary)
                            Text("Built-in Metal")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(DesignTokens.textMuted)
                        }
                        Text("Removes fillers, stutters, and self-corrections in-process (English only).")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    Spacer()
                    Toggle("Enable AI Text Cleanup", isOn: $s1Mini.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                if s1Mini.isEnabled {
                    Divider().overlay(DesignTokens.borderSubtle)

                    VStack(alignment: .leading, spacing: 9) {
                        pickerRow(label: "Model") {
                            Picker("Model", selection: $s1Mini.selectedModel) {
                                ForEach(NormalizerModel.allCases) { model in
                                    Text("\(model.displayName) · \(model.sizeMB) MB").tag(model)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(maxWidth: .infinity)
                        }

                        if s1Mini.selectedModel == .s1Mini {
                            pickerRow(label: "Styling") {
                                Picker("Styling", selection: $s1Mini.styling) {
                                    ForEach(S1Styling.allCases) { style in
                                        Text(style.displayName).tag(style)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(maxWidth: .infinity)
                            }

                            pickerRow(label: "Structure") {
                                Picker("Structure", selection: $s1Mini.structure) {
                                    ForEach(S1Structure.allCases) { structure in
                                        Text(structure.displayName).tag(structure)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(maxWidth: .infinity)
                            }

                            pickerRow(label: "Context") {
                                Picker("Context", selection: $s1Mini.context) {
                                    ForEach(S1Context.allCases) { ctx in
                                        Text(ctx.displayName).tag(ctx)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }

                    Divider().overlay(DesignTokens.borderSubtle)

                    // Model Download / Status
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("\(s1Mini.selectedModel.shortName) Weights (\(s1Mini.selectedModel.sizeMB) MB)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                if s1Mini.isDownloaded {
                                    StatusBadge(kind: .granted, text: "Ready")
                                } else if s1Mini.isDownloading {
                                    StatusBadge(kind: .info, text: "Downloading \(Int(s1Mini.downloadProgress * 100))%")
                                } else {
                                    StatusBadge(kind: .neutral, text: "Optional")
                                }
                            }
                            Text(s1Mini.isDownloaded ? "Runs natively in-process on Metal GPU." : "When not downloaded, built-in Swift rules clean your text.")
                                .font(.system(size: 11))
                                .foregroundStyle(DesignTokens.textMuted)
                        }
                        Spacer()

                        if s1Mini.isDownloading {
                            ProgressView(value: s1Mini.downloadProgress)
                                .frame(width: 100)
                        } else if !s1Mini.isDownloaded {
                            Button("Download \(s1Mini.selectedModel.shortName)") {
                                Task {
                                    try? await s1Mini.downloadModel()
                                }
                            }
                            .buttonStyle(MonochromeOutlineButtonStyle(isCompact: true))
                        } else {
                            Button("Delete") {
                                try? s1Mini.deleteModel()
                            }
                            .buttonStyle(MonochromeGhostButtonStyle(isCompact: true))
                        }
                    }

                    if let error = s1Mini.lastError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.dangerFg)
                    }
                }
            }
            .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)

            // Custom Vocabulary & System Preferences Card
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Custom Vocabulary")
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.02)
                        .foregroundStyle(DesignTokens.textPrimary)

                    Text("Comma-separated names, acronyms, or technical terms to preserve exact spelling and casing.")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.textSecondary)

                    TextField("e.g. SayItFlow, SwiftUI, Xcode, PostgreSQL", text: $settings.vocabularyText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(DesignTokens.surfaceSubtle, in: RoundedRectangle(cornerRadius: DesignTokens.radiusMd))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.radiusMd)
                                .stroke(DesignTokens.borderSubtle, lineWidth: 1)
                        )
                }

                Divider().overlay(DesignTokens.borderSubtle)

                HStack(spacing: 24) {
                    Toggle("Sound feedback on start & stop", isOn: $settings.soundFeedbackEnabled)
                        .font(.system(size: 13))
                    Toggle("Launch SayItFlow at login", isOn: $settings.launchAtLogin)
                        .font(.system(size: 13))
                }
            }
            .monochromeCard(radius: DesignTokens.radiusLg, padding: 14)
        }
    }

    private func pickerRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.textSecondary)
                .frame(width: 72, alignment: .leading)
            content()
        }
    }

    // MARK: - About Detail

    private var aboutDetail: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                BrandLockup(
                    size: .lg,
                    title: "SayItFlow",
                    tagline: "Ultra-fast On-Device Voice Dictation"
                )

                Text("SayItFlow provides push-to-talk voice dictation that runs completely on-device on Apple Silicon Neural Engine using Desert Ant's Voz model. Zero cloud calls, zero latency penalty, and 100% data privacy.")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.textSecondary)

                Divider().overlay(DesignTokens.borderSubtle)

                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                    GridRow {
                        Text("Version").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.7.3")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("Speech Engine").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Desert Ant Voz (Apple Neural Engine)").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("Text Normalizers").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Emberon-2 (Promethic Labs / LFM2.5-350M) & \"S1-mini\" by \"Superwhisper\"").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("Design System").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Ved Gupta Monochromatic Precision").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("App License").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("MIT © innovatorved").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("Voz License").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Desert Ant Labs Source-Available 1.0").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("S1-mini License").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Apache 2.0 (superwhisper.com)").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                    GridRow {
                        Text("Attribution").font(.system(size: 12)).foregroundStyle(DesignTokens.textSecondary)
                        Text("Desert Ant Labs B.V. & Superwhisper").font(.system(size: 12)).foregroundStyle(DesignTokens.textPrimary)
                    }
                }
            }
            .monochromeCard()
        }
    }

    private func fix(_ kind: PermissionKind) async {
        fixingKind = kind
        defer { fixingKind = nil }
        _ = await Permissions.request(kind)
        appState.refreshPermissionsAndHotkey(allowDuringOnboarding: true)
    }

    private func configureTestInjection() {
        appState.refreshPermissionsAndHotkey(allowDuringOnboarding: true)
        appState.setOnboardingInjectionHandler { text in
            let trimmed = demoText.trimmingCharacters(in: .whitespaces)
            demoText = trimmed.isEmpty ? text : trimmed + " " + text
        }
    }
}
