import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginNeedsApproval = LoginItem.needsApproval
    @State private var loginError: String?

    var body: some View {
        @Bindable var settings = model.settings

        Form {
            Section("Lister") {
                listRows
            }

            Section("Kø") {
                Toggle("Ta med påminnelser uten forfallsdato", isOn: $settings.includeUndated)
            }

            Section {
                LabeledContent("Svart skjerm etter") {
                    HStack(spacing: 6) {
                        TextField("Sekunder", value: $settings.blankTimeout, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 56)
                        Stepper("Sekunder", value: $settings.blankTimeout, in: 0...3600, step: 5)
                            .labelsHidden()
                        Text("sekunder")
                    }
                }
            } header: {
                Text("Skjerm")
            } footer: {
                Text("0 slår av svart skjerm.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Oppstart") {
                Toggle("Start ved innlogging", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLoginItem(enabled)
                    }
                if loginNeedsApproval {
                    HStack {
                        Text("Må godkjennes i Systeminnstillinger.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Åpne") { LoginItem.openSystemSettings() }
                    }
                }
                if let loginError {
                    Text(loginError)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .frame(minHeight: 440)
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
            loginNeedsApproval = LoginItem.needsApproval
        }
    }

    @ViewBuilder
    private var listRows: some View {
        let service = model.service
        if service.access != .granted {
            Text("Next har ikke tilgang til Påminnelser.")
                .foregroundStyle(.secondary)
        } else if service.lists.isEmpty {
            Text("Fant ingen lister.")
                .foregroundStyle(.secondary)
        } else {
            let allIDs = service.lists.map(\.id)
            let showAccount = Set(service.lists.map(\.account)).count > 1
            ForEach(service.lists) { list in
                Toggle(isOn: Binding(
                    get: { model.settings.isSelected(list.id) },
                    set: { model.settings.setSelected(list.id, $0, allListIDs: allIDs) }
                )) {
                    Text(list.title)
                    if showAccount {
                        Text(list.account)
                    }
                }
            }
        }
    }

    private func updateLoginItem(_ enabled: Bool) {
        guard enabled != LoginItem.isEnabled else { return }
        do {
            try LoginItem.setEnabled(enabled)
            loginError = nil
        } catch {
            loginError = "Kunne ikke endre oppstart: \(error.localizedDescription)"
            launchAtLogin = LoginItem.isEnabled
        }
        loginNeedsApproval = LoginItem.needsApproval
    }
}
