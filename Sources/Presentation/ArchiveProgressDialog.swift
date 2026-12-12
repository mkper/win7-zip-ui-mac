import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct ArchiveProgressDialog: View {
    let model: BrowserModel
    let request: ArchiveProgressRequest
    @State private var applyToAll = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let status = request.progress.snapshot
            DialogFrame(title: request.title, subtitle: request.archiveName, icon: "archivebox", width: 540) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(status.paused ? L10n.text("dialog.paused") : status.phase.title)
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text(status.percent.map { L10n.text("common.percent", $0) } ?? L10n.text("common.unavailable"))
                            .font(.system(size: 25, weight: .semibold))
                            .monospacedDigit()
                    }
                    if let percent = status.percent {
                        ProgressView(value: Double(percent), total: 100)
                            .accessibilityLabel(L10n.text("browserView.operationProgress"))
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .accessibilityLabel(L10n.text("dialog.preparing"))
                    }
                    Divider().padding(.vertical, 2)
                    HStack(spacing: 24) {
                        metric(L10n.text("dialog.speed"), speedLabel(status.bytesPerSecond))
                        metric(L10n.text("dialog.timeRemaining"), timeLabel(status.secondsRemaining))
                        metric(L10n.text("dialog.timeElapsed"), timeLabel(status.elapsed.rounded(.down)))
                    }
                    HStack(spacing: 24) {
                        metric(L10n.text("dialog.processed"), sizeLabel(status.processed))
                        metric(L10n.text("dialog.totalSize"), sizeLabel(status.total))
                        metric(L10n.text("menu.files"), status.files.map(String.init) ?? L10n.text("common.unavailable"))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.text("dialog.currentFile"))
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.secondary)
                        Text(status.file ?? L10n.text("common.unavailable"))
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(status.file ?? "")
                    }
                    if let conflict = request.conflicts.pending {
                        Divider()
                        Text(L10n.text("dialog.fileAlreadyExists")).fontWeight(.semibold)
                        Text(conflict.path).lineLimit(2).textSelection(.enabled)
                        Toggle(L10n.text("dialog.applyToAllConflicts"), isOn: $applyToAll)
                        HStack {
                            Menu(L10n.text("dialog.chooseAnAction")) {
                                ForEach(ConflictPolicy.allCases.filter { $0 != .ask }) { policy in
                                    Button(policy.title) { request.conflicts.choose(policy, applyToAll: applyToAll) }
                                }
                            }
                        }
                    }
                }
            } buttons: {
                Button(L10n.text("dialog.runInBackground"), action: model.backgroundProgress)
                    .disabled(request.conflicts.pending != nil)
                Button(status.paused ? L10n.text("dialog.continue") : L10n.text("dialog.pause"), action: model.togglePause)
                    .disabled(status.phase != .compressing && status.phase != .extracting)
                Button(L10n.text("browserView.cancel"), action: model.cancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(status.phase == .cancelling || status.phase == .complete)
            }
        }
        .onAppear { request.hasAppeared = true }
        .interactiveDismissDisabled()
    }

    /// Отображает одну подписанную метрику в окне прогресса.
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.secondary)
            Text(value).font(.system(size: 15, weight: .medium)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Форматирует известную скорость в человекочитаемых единицах за секунду.
    private func speedLabel(_ speed: Double?) -> String {
        guard let speed, speed >= 0, speed < Double(Int64.max) else { return L10n.text("common.unavailable") }
        return L10n.text("units.perSecond", FileRow.formattedSize(Int64(speed)))
    }

    /// Форматирует объём данных в той же шкале, что и размеры файлов.
    private func sizeLabel(_ size: Double?) -> String {
        guard let size, size >= 0, size < Double(Int64.max) else { return L10n.text("common.unavailable") }
        return FileRow.formattedSize(Int64(size))
    }

    /// Преобразует длительность в часы, минуты и секунды.
    private func timeLabel(_ remaining: Double?) -> String {
        guard let remaining, remaining >= 0, ceil(remaining) < Double(Int64.max) else { return L10n.text("common.unavailable") }
        let seconds = Int64(ceil(remaining))
        return String(format: "%02lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

#if DEBUG
#Preview {
    ArchiveProgressDialog(model: PreviewFixtures.browser(), request: PreviewFixtures.progress())
}
#endif
