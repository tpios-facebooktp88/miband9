import SwiftUI

@main
struct MiBand9StudioApp: App {
    var body: some Scene { WindowGroup { StudioView() } }
}

@MainActor
final class FaceSettings: ObservableObject {
    @Published var showSeconds = true
    @Published var showDate = true
    @Published var timeScale = 1.0
    @Published var accent = Color(red: 0.35, green: 0.88, blue: 0.78)
}

struct StudioView: View {
    @StateObject private var settings = FaceSettings()
    @State private var showExportNotice = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("WATCH FACE STUDIO").font(.caption.bold()).tracking(1.5).foregroundStyle(.secondary)
                        Text("Thiết kế mặt đồng hồ").font(.title2.bold())
                        Text("Bản thử nghiệm đầu tiên · Xiaomi Smart Band 9").font(.subheadline).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 12) {
                        Text("XEM TRƯỚC · 192 × 490").font(.caption.bold()).foregroundStyle(.secondary)
                        WatchFacePreview(settings: settings)
                            .aspectRatio(192.0 / 490.0, contentMode: .fit)
                            .frame(maxWidth: 190)
                            .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                        Text("Mô phỏng theo tỷ lệ màn hình thật; thời gian cập nhật mỗi giây.")
                            .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    VStack(alignment: .leading, spacing: 16) {
                        Text("THÀNH PHẦN").font(.caption.bold()).tracking(1.2).foregroundStyle(.secondary)
                        Toggle("Hiển thị giây", isOn: $settings.showSeconds)
                        Toggle("Hiển thị ngày dương", isOn: $settings.showDate)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Kích thước giờ")
                                Spacer()
                                Text("\(Int(settings.timeScale * 100))%").monospacedDigit().foregroundStyle(.secondary)
                            }
                            Slider(value: $settings.timeScale, in: 0.7...1.35, step: 0.05).tint(settings.accent)
                        }
                        ColorPicker("Màu nhấn", selection: $settings.accent, supportsOpacity: false)
                    }
                    .padding(18).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Xuất mặt đồng hồ", systemImage: "square.and.arrow.up").font(.headline)
                        Text("Xuất gói .bin/.face và truyền Bluetooth chưa được bật vì cần kiểm chứng bộ đóng gói bằng file mẫu thật và cơ chế xác thực thiết bị.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button { showExportNotice = true } label: {
                            Label("Kiểm tra xuất Watch Face", systemImage: "lock.shield").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).tint(settings.accent)
                    }
                    .padding(18).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))

                    Text("MiBand 9 Studio · v0.1.0 (1)").font(.caption2).foregroundStyle(.tertiary)
                }.padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("MiBand 9 Studio").font(.headline) } }
            .alert("Chưa thể xuất gói cài đặt", isPresented: $showExportNotice) {
                Button("Đã hiểu", role: .cancel) { }
            } message: {
                Text("Định dạng đã có tài liệu reverse-engineered, nhưng cần đối chiếu file mẫu hợp lệ và kiểm thử bộ đóng gói trước khi tạo file cài được lên vòng tay.")
            }
        }.tint(settings.accent)
    }
}

struct WatchFacePreview: View {
    @ObservedObject var settings: FaceSettings

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let date = timeline.date
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US"))).uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(2.2).foregroundStyle(settings.accent.opacity(0.9)).padding(.bottom, 16)
                VStack(spacing: -2) {
                    Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted))))
                    HStack(spacing: 5) {
                        Text(date.formatted(.dateTime.minute(.twoDigits)))
                        if settings.showSeconds {
                            Text(date.formatted(.dateTime.second(.twoDigits)))
                                .font(.system(size: 18, weight: .medium, design: .rounded))
                                .foregroundStyle(settings.accent).padding(.top, 12)
                        }
                    }
                }
                .font(.system(size: 47 * settings.timeScale, weight: .light, design: .rounded))
                .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(.white)
                if settings.showDate {
                    Text(date.formatted(.dateTime.day().month(.abbreviated).year()))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.82)).padding(.top, 18)
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Circle().fill(settings.accent).frame(width: 5, height: 5)
                    Text("MI BAND 9").font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(2).foregroundStyle(.white.opacity(0.55))
                }.padding(.bottom, 24)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black).clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(.white.opacity(0.16), lineWidth: 1))
        }
    }
}
