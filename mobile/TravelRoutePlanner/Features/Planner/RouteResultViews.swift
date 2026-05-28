import SwiftUI

struct RouteResultGroupedView: View {
    @EnvironmentObject private var app: AppController
    let response: RouteBuildResponse
    var canSaveRoute: Bool = true
    @State private var saveMessage: String?
    @State private var saving = false

    var body: some View {
        List {
            actionsSection
            warningsSection
            ForEach(response.days) { day in
                daySection(day: day)
            }
        }
        .navigationTitle("Маршрут")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var actionsSection: some View {
        if canSaveRoute {
            Section {
                Button(action: { Task { await saveToAccount() } }) {
                    if saving { ProgressView() } else { Text("Сохранить маршрут") }
                }
                .disabled(saving)
                if let saveMessage {
                    Text(saveMessage).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var warningsSection: some View {
        if !response.warnings.isEmpty {
            Section("Внимание") {
                ForEach(response.warnings) { warning in
                    Label {
                        Text(warning.message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func daySection(day: DayPlan) -> some View {
        let cityBlock = response.cities.first(where: { $0.cityId == day.cityId })
        let arrivingSegment = response.segments.first(where: { $0.toCityId == day.cityId && $0.fromCityId != day.cityId })
        return Section {
            if let arrivingSegment, day.dayIndex > 1 {
                segmentRow(arrivingSegment)
            }
            if day.pois.isEmpty {
                Text("Нет точек интереса в этом дне")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(day.pois, id: \.id) { poi in
                    NavigationLink { POIDetailView(poi: poi) } label: { POICardView(poi: poi) }
                }
            }
        } header: {
            HStack {
                Text("День \(day.dayIndex)")
                if let cityBlock {
                    Text("·").foregroundStyle(.secondary)
                    Text(cityBlock.name)
                }
                Spacer()
                if let cityBlock {
                    Text("\(cityBlock.stayHours) ч")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func segmentRow(_ seg: RouteSegment) -> some View {
        let mode = TransportModeOption(rawValue: seg.transportMode)
        return HStack(spacing: 8) {
            Image(systemName: mode?.systemImage ?? "arrow.right")
                .foregroundStyle(.tint)
            VStack(alignment: .leading) {
                Text("Переезд: \(mode?.title ?? seg.transportMode)")
                    .font(.subheadline)
                Text("\(Int(seg.distanceKm)) км · \(formatTravelTime(seg.travelTimeMin))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func formatTravelTime(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) мин" }
        let h = minutes / 60
        let m = minutes % 60
        if m == 0 { return "\(h) ч" }
        return "\(h) ч \(m) мин"
    }

    private func saveToAccount() async {
        saving = true
        defer { saving = false }
        do {
            try await app.client.saveRoute(id: response.routeId)
            saveMessage = "Маршрут сохранён в аккаунт."
        } catch {
            saveMessage = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}

// MARK: - POI views

private struct POICardView: View {
    let poi: POI

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: imageURL)) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(.gray.opacity(0.2))
                        Image(systemName: "photo")
                    }
                }
            }
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 6) {
                Text(poi.name).font(.headline)
                if let d = poi.description, !d.isEmpty {
                    Text(d).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(poi.categories.map(CategoryLocalizer.title).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Label("\(poi.visitDurationMin) мин", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var imageURL: String {
        normalizedImageURL(poi.imageURL) ?? fallbackImageURL(for: poi)
    }
}

private struct POIDetailView: View {
    let poi: POI

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AsyncImage(url: URL(string: imageURL)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        RoundedRectangle(cornerRadius: 16).fill(.gray.opacity(0.2))
                            .overlay(Image(systemName: "photo"))
                    }
                }
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                Text(poi.name).font(.title3.bold())
                if let description = poi.description, !description.isEmpty {
                    Text(description)
                } else {
                    Text("Описание отсутствует").foregroundStyle(.secondary)
                }
                LabeledContent("Категории", value: poi.categories.map(CategoryLocalizer.title).joined(separator: ", "))
                LabeledContent("Рекомендуемое время", value: "\(poi.visitDurationMin) мин")
                if let address = poi.address, !address.isEmpty {
                    LabeledContent("Адрес", value: address)
                }
            }
            .padding()
        }
        .navigationTitle("Достопримечательность")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var imageURL: String {
        normalizedImageURL(poi.imageURL) ?? fallbackImageURL(for: poi)
    }
}

// MARK: - Image URL helpers

private func normalizedImageURL(_ raw: String?) -> String? {
    guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
    guard let url = URL(string: trimmed),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https"
    else {
        return nil
    }
    return trimmed
}

private func fallbackImageURL(for poi: POI) -> String {
    switch poi.categories.first ?? "" {
    case "nature":
        return "https://images.unsplash.com/photo-1441974231531-c6227db76b6e?auto=format&fit=crop&w=1200&q=80"
    case "art":
        return "https://images.unsplash.com/photo-1460661419201-fd4cecdf8a8b?auto=format&fit=crop&w=1200&q=80"
    case "food":
        return "https://images.unsplash.com/photo-1414235077428-338989a2e8c0?auto=format&fit=crop&w=1200&q=80"
    default:
        return "https://images.unsplash.com/photo-1467269204594-9661b134dd2b?auto=format&fit=crop&w=1200&q=80"
    }
}
