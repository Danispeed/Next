import SwiftUI

/// Dim greys on pure black, to go easy on the OLED panel.
enum Palette {
    static let title = Color(white: 0.62)
    static let secondary = Color(white: 0.4)
    static let button = Color(white: 0.42)
    static let buttonHover = Color(white: 0.7)
}

struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let isBlank = model.blanker.isBlank
        GeometryReader { geometry in
            content(size: geometry.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .opacity(isBlank ? 0 : 1)
        .allowsHitTesting(!isBlank)
        .animation(.easeInOut(duration: isBlank ? 1.5 : 0.25), value: isBlank)
        .background(Color.black)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        switch model.service.access {
        case .unknown:
            Color.clear
        case .denied:
            AccessDeniedView()
        case .granted:
            if let item = model.service.current {
                TaskView(item: item, size: size)
            } else if model.settings.selectedListIDs?.isEmpty == true {
                MessageView(title: "Ingen lister valgt", detail: "Velg lister i Innstillinger.", size: size)
            } else {
                MessageView(title: "Alt er gjort", detail: nil, size: size)
            }
        }
    }
}

/// Title size follows the window width, so it reads the same on the laptop and the big screen.
private func titleSize(for size: CGSize) -> CGFloat {
    min(max(size.width * 0.06, 28), 110)
}

private struct TaskView: View {
    @Environment(AppModel.self) private var model
    let item: ReminderItem
    let size: CGSize

    var body: some View {
        let fontSize = titleSize(for: size)
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            Text(item.title.isEmpty ? "Uten tittel" : item.title)
                .font(.system(size: fontSize))
                .foregroundStyle(Palette.title)
                .multilineTextAlignment(.center)
                .lineLimit(6)
                .minimumScaleFactor(0.4)

            TimelineView(.everyMinute) { context in
                if let due = DueText.string(for: item, now: context.date, calendar: .autoupdatingCurrent) {
                    Text(due)
                        .font(.system(size: max(fontSize * 0.3, 13)))
                        .foregroundStyle(Palette.secondary)
                        .padding(.top, fontSize * 0.35)
                }
            }

            Spacer(minLength: 40)

            HStack(spacing: 48) {
                ActionButton(title: "Fullfør", action: model.completeCurrent)
                ActionButton(title: "Hopp over", action: model.skipCurrent)
            }

            if let error = model.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, size.width * 0.08)
        .padding(.bottom, 36)
    }
}

private struct ActionButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isHovering ? Palette.buttonHover : Palette.button)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { isHovering = $0 }
    }
}

private struct MessageView: View {
    let title: String
    let detail: String?
    let size: CGSize

    var body: some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.system(size: titleSize(for: size) * 0.7, weight: .light))
                .foregroundStyle(Palette.title)
            if let detail {
                Text(detail)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(40)
    }
}

private struct AccessDeniedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("Next har ikke tilgang til Påminnelser")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Palette.title)
            Text("Slå på Next under Systeminnstillinger → Personvern og sikkerhet → Påminnelser, og start Next på nytt.")
                .font(.system(size: 14))
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: 440)
            Button("Åpne Systeminnstillinger") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                    NSWorkspace.shared.open(url)
                }
            }
            .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(40)
    }
}
