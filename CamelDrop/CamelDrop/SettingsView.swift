import SwiftUI
import GameCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var settings = Settings.shared

    var body: some View {
        NavigationStack {
            Form {
                Section("소리") {
                    Toggle("배경음악", isOn: $settings.music)
                    Toggle("효과음", isOn: $settings.soundEffects)
                }
                Section {
                    Toggle("진동", isOn: $settings.haptics)
                    Toggle("착지 위치 미리보기", isOn: $settings.ghostPiece)
                    Toggle("반짝이 효과", isOn: $settings.sparklyEffects)
                } header: {
                    Text("느낌")
                } footer: {
                    Text("반짝이 효과는 별·하트 파티클, 말랑한 착지, 화면 흔들림이에요. 기기의 '동작 줄이기'를 켜도 꺼져요.")
                }
                Section {
                    LabeledSlider(title: "연속 이동 대기", value: $settings.moveDelay, range: 0.05...0.30)
                    LabeledSlider(title: "연속 이동 간격", value: $settings.moveRepeat, range: 0...0.10)
                } header: {
                    Text("조작")
                } footer: {
                    Text("방향을 누르고 있을 때 반복 이동이 시작되기까지의 시간과 반복 속도예요. 간격을 0 ms로 하면 벽까지 바로 미끄러져요.")
                }
                Section(GameMode.marathon.title) {
                    Stepper("시작 레벨 \(settings.startLevel)", value: $settings.startLevel, in: 1...15)
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
        .tint(Theme.pink)
        .onChange(of: settings.music) { _, _ in SoundEngine.shared.updateMusic() }
    }
}

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value * 1000).rounded())) ms")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: 0.001)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int((value * 1000).rounded()))밀리초")
        }
    }
}
