import SwiftUI

struct FiltersView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    // Heights 4′10″ to 7′0″ and weights 90–350 lb, stored as cm and kg like the desktop app.
    private static let heights: [Int] = (58...84).map { Int((Double($0) * 2.54).rounded()) }
    private static let weights: [Double] = stride(from: 90, through: 350, by: 10).map { (Double($0) / 2.20462 * 10).rounded() / 10 }
    private static let distances: [Double] = [1, 2, 5, 10, 25, 50]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Has a photo", isOn: $model.filters.photoOnly)
                    Toggle("Online now", isOn: $model.filters.onlineOnly)
                    Picker("Network", selection: $model.filters.source) {
                        Text("Both").tag(Source?.none)
                        ForEach(Source.allCases) { Text($0.label).tag(Source?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Age") {
                    HStack {
                        Text("Youngest \(model.filters.ageMin)")
                        Spacer()
                        Text(model.filters.ageMax == GridFilters.ageHi ? "Oldest \(GridFilters.ageHi)+" : "Oldest \(model.filters.ageMax)")
                    }
                    .font(.subheadline)
                    AgeRangeSlider(low: ageMin, high: ageMax)
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
                }

                Section("Distance") {
                    Picker("Within", selection: $model.filters.maxMiles) {
                        Text("Any distance").tag(Double?.none)
                        ForEach(Self.distances, id: \.self) { miles in
                            Text("\(Int(miles)) mi").tag(Double?.some(miles))
                        }
                    }
                }

                Section("Height") {
                    Picker("From", selection: $model.filters.heightMinCm) {
                        Text("Any").tag(Int?.none)
                        ForEach(Self.heights, id: \.self) { Text(Units.height(cm: Double($0))).tag(Int?.some($0)) }
                    }
                    Picker("To", selection: $model.filters.heightMaxCm) {
                        Text("Any").tag(Int?.none)
                        ForEach(Self.heights, id: \.self) { Text(Units.height(cm: Double($0))).tag(Int?.some($0)) }
                    }
                }

                Section("Weight") {
                    Picker("From", selection: $model.filters.weightMinKg) {
                        Text("Any").tag(Double?.none)
                        ForEach(Self.weights, id: \.self) { Text(Units.weight(kg: $0)).tag(Double?.some($0)) }
                    }
                    Picker("To", selection: $model.filters.weightMaxKg) {
                        Text("Any").tag(Double?.none)
                        ForEach(Self.weights, id: \.self) { Text(Units.weight(kg: $0)).tag(Double?.some($0)) }
                    }
                }

                Section("Body type") {
                    ChipPicker(choices: Choices.bodies, selection: $model.filters.bodies)
                }
                Section("Position") {
                    ChipPicker(choices: Choices.positions, selection: $model.filters.positions)
                }
                Section {
                    ChipPicker(choices: Choices.tribes, selection: $model.filters.tribes)
                } header: {
                    Text("Tribes")
                } footer: {
                    Text("Profiles that don't list a value are hidden by that filter, except Grindr profiles Grindr already matched. Most filters are also sent to Grindr, so it returns more matches.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cbBackground)
            .navigationTitle("Filters")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { model.filters = GridFilters() }
                        .disabled(!model.filters.isActive)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Show \(model.visibleCards.count)") { dismiss() }
                        .bold()
                }
            }
        }
    }

    // Keep youngest ≤ oldest by pushing the other end along.
    private var ageMin: Binding<Int> {
        Binding(get: { model.filters.ageMin }, set: { value in
            model.filters.ageMin = value
            if model.filters.ageMax < value { model.filters.ageMax = value }
        })
    }

    private var ageMax: Binding<Int> {
        Binding(get: { model.filters.ageMax }, set: { value in
            model.filters.ageMax = value
            if model.filters.ageMin > value { model.filters.ageMin = value }
        })
    }
}

/// Two-thumb age slider from 18 to 99.
struct AgeRangeSlider: View {
    @Binding var low: Int
    @Binding var high: Int
    private let lo = GridFilters.ageLo
    private let hi = GridFilters.ageHi

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 13
            let span = max(geo.size.width - inset * 2, 1)
            let lowX = inset + CGFloat(low - lo) / CGFloat(hi - lo) * span
            let highX = inset + CGFloat(high - lo) / CGFloat(hi - lo) * span
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.cbLine)
                    .frame(height: 4)
                    .padding(.horizontal, inset)
                Capsule()
                    .fill(Color.cbBlue)
                    .frame(width: max(highX - lowX, 0), height: 4)
                    .offset(x: lowX)
                thumb(position: lowX, y: geo.size.height / 2)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("ageRange"))
                            .onChanged { value in
                                let x = min(max(value.location.x, inset), geo.size.width - inset)
                                let v = Int((CGFloat(lo) + (x - inset) / span * CGFloat(hi - lo)).rounded())
                                low = min(max(v, lo), high)
                            }
                    )
                    .accessibilityLabel("Youngest age")
                thumb(position: highX, y: geo.size.height / 2)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("ageRange"))
                            .onChanged { value in
                                let x = min(max(value.location.x, inset), geo.size.width - inset)
                                let v = Int((CGFloat(lo) + (x - inset) / span * CGFloat(hi - lo)).rounded())
                                high = max(min(v, hi), low)
                            }
                    )
                    .accessibilityLabel("Oldest age")
            }
            .coordinateSpace(name: "ageRange")
        }
        .frame(height: 32)
    }

    private func thumb(position x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(Color.cbBlue)
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Color.cbBackground, lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 2)
            .position(x: x, y: y)
    }
}

/// Tap-to-toggle chips for a multi-choice filter.
struct ChipPicker: View {
    let choices: [(id: Int, slug: String, label: String)]
    @Binding var selection: Set<String>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(choices, id: \.slug) { choice in
                let on = selection.contains(choice.slug)
                Button {
                    if on { selection.remove(choice.slug) } else { selection.insert(choice.slug) }
                } label: {
                    Text(choice.label)
                        .font(.subheadline.weight(on ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(on ? Color.cbBlue : Color.cbBackground, in: Capsule())
                        .foregroundStyle(on ? Color.cbInk : Color.cbText)
                        .overlay(Capsule().stroke(on ? Color.clear : Color.cbLine))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}
