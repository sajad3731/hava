import SwiftUI

public struct CityPickerView: View {
    @Environment(\.dismiss) private var dismiss
    public let language: AppLanguage
    public let selectedCityId: String?
    public let onSelect: (City) -> Void

    @State private var searchText = ""

    public init(
        language: AppLanguage,
        selectedCityId: String? = nil,
        onSelect: @escaping (City) -> Void
    ) {
        self.language = language
        self.selectedCityId = selectedCityId
        self.onSelect = onSelect
    }

    private var filteredCities: [City] {
        CityCatalog.search(searchText)
    }

    private var iranCities: [City] {
        filteredCities.filter(\.isIran)
    }

    private var worldCities: [City] {
        filteredCities.filter { !$0.isIran }
    }

    public var body: some View {
        NavigationStack {
            List {
                if !iranCities.isEmpty {
                    Section(HavaStrings.string("picker.iran_section", language: language)) {
                        ForEach(iranCities) { city in
                            cityRow(city)
                        }
                    }
                }
                if !worldCities.isEmpty {
                    Section(HavaStrings.string("picker.world_section", language: language)) {
                        ForEach(worldCities) { city in
                            cityRow(city)
                        }
                    }
                }
            }
            .searchable(
                text: $searchText,
                placement: .automatic,
                prompt: HavaStrings.string("picker.search", language: language)
            )
            .navigationTitle(HavaStrings.string("picker.title", language: language))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(HavaStrings.string("picker.cancel", language: language)) {
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 380, minHeight: 440)
        .havaFont(.body)
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func cityRow(_ city: City) -> some View {
        Button {
            onSelect(city)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.isPersian ? city.nameFa : city.nameEn)
                        .havaFont(.body, weight: .medium)
                    HStack(spacing: 6) {
                        Text(language.isPersian ? city.nameEn : city.nameFa)
                            .havaFont(.caption)
                            .foregroundStyle(.secondary)
                        if let prov = language.isPersian ? city.provinceFa : city.provinceEn {
                            Text("· \(prov)")
                                .havaFont(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                Spacer()
                if city.id == selectedCityId {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
