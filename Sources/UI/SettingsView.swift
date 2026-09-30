import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginNeedsApproval = LoginItem.needsApproval
    @State private var loginError: String?

    var body: some View {
        @Bindable var settings = model.settings

        Form {
            Section("Lists") {
                listRows
            }

            Section("Queue") {
                Toggle("Include reminders without a due date", isOn: $settings.includeUndated)
            }

            Section {
                LabeledContent("Blank screen after") {
                    HStack(spacing: 6) {
                        TextField("Seconds", value: $settings.blankTimeout, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 56)
                        Stepper("Seconds", value: $settings.blankTimeout, in: 0...3600, step: 5)
                            .labelsHidden()
                        Text("seconds")
                    }
                }
            } header: {
                Text("Display")
            } footer: {
                Text("0 turns blanking off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLoginItem(enabled)
                    }
                if loginNeedsApproval {
                    HStack {
                        Text("Needs approval in System Settings.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open") { LoginItem.openSystemSettings() }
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
            Text("Next can't access Reminders.")
                .foregroundStyle(.secondary)
        } else if service.lists.isEmpty {
            Text("No lists found.")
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
            loginError = "Couldn't change launch at login: \(error.localizedDescription)"
            launchAtLogin = LoginItem.isEnabled
        }
        loginNeedsApproval = LoginItem.needsApproval
    }
}
