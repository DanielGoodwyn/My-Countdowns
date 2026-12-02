import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct AddResetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allItems: [ResetItem]
    
    var itemToEdit: ResetItem?
    
    @State private var name: String
    @State private var url: String
    @State private var selectedTags: [String]
    @State private var newTagText: String = ""
    @State private var tagBeingEdited: IdentifiableTag? = nil
    @State private var selectedColor: Color
    @State private var selectedProfileId: String
    
    @AppStorage("preferRelativeTime") private var isRelativeTime: Bool = false
    @State private var selectedDate: Date
    @State private var relativeDays: Int = 1
    @State private var relativeHours: Int = 0
    @State private var relativeMinutes: Int = 0
    
    @State private var photosSelection: PhotosPickerItem? = nil
    @State private var isShowingFileImporter: Bool = false
    @State private var imageData: Data?
    
    private var availableExistingTags: [String] {
        var tagSet = Set<String>()
        for item in allItems {
            for tag in item.tagList {
                let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    tagSet.insert(trimmed)
                }
            }
        }
        return tagSet
            .filter { tag in !selectedTags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    
    init(itemToEdit: ResetItem? = nil) {
        self.itemToEdit = itemToEdit
        _name = State(initialValue: itemToEdit?.name ?? "")
        _url = State(initialValue: itemToEdit?.url ?? "")
        _selectedTags = State(initialValue: itemToEdit?.tagList ?? [])
        _selectedColor = State(initialValue: itemToEdit?.color ?? .blue)
        let defaultTime = itemToEdit?.resetTime ?? Date().addingTimeInterval(86400)
        _selectedDate = State(initialValue: defaultTime)
        _imageData = State(initialValue: itemToEdit?.imageData)
        _selectedProfileId = State(initialValue: itemToEdit?.profileId ?? MultiProfileManager.shared.profiles.first?.appName ?? "[DEFAULT]")
        
        if let item = itemToEdit {
            let diff = item.resetTime.timeIntervalSinceNow + 59
            if diff > 0 {
                _relativeDays = State(initialValue: Int(diff) / 86400)
                _relativeHours = State(initialValue: (Int(diff) % 86400) / 3600)
                _relativeMinutes = State(initialValue: (Int(diff) % 3600) / 60)
            } else {
                _relativeDays = State(initialValue: 0)
                _relativeHours = State(initialValue: 0)
                _relativeMinutes = State(initialValue: 0)
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Details")) {
                    TextField("Countdown Label", text: $name)
                    TextField("Link URL (optional)", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    
                    if MultiProfileManager.shared.profiles.count > 1 {
                        Picker("Save to Account", selection: $selectedProfileId) {
                            ForEach(MultiProfileManager.shared.profiles) { profile in
                                Text(profile.email).tag(profile.appName)
                            }
                        }
                    }
                    
                    HStack {
                        Text("Color")
                        Spacer()
                        ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                            .labelsHidden()
                        
                        NavigationLink(destination: SwatchPickerView(selectedColor: $selectedColor, currentProfileId: selectedProfileId)) {
                            Text("Swatches")
                                .font(.caption)
                                .foregroundColor(.blue)
                        }
                    }
                }
                
                Section(header: Text("Tags")) {
                    if !selectedTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(selectedTags, id: \.self) { tag in
                                    HStack(spacing: 4) {
                                        Text(tag)
                                            .font(.caption)
                                            .fontWeight(.medium)
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption2)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                                    .contentShape(Capsule())
                                    .onTapGesture {
                                        selectedTags.removeAll { $0 == tag }
                                    }
                                    .onLongPressGesture(minimumDuration: 0.9) {
                                        tagBeingEdited = IdentifiableTag(name: tag)
                                    }
                                    .contextMenu {
                                        Button {
                                            tagBeingEdited = IdentifiableTag(name: tag)
                                        } label: {
                                            Label("Edit Tag", systemImage: "pencil")
                                        }
                                        Button(role: .destructive) {
                                            selectedTags.removeAll { $0 == tag }
                                        } label: {
                                            Label("Remove from Countdown", systemImage: "xmark")
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    
                    HStack {
                        TextField("Create new tag…", text: $newTagText)
                            .textInputAutocapitalization(.never)
                            .onSubmit {
                                addNewTag()
                            }
                        Button("Add") {
                            addNewTag()
                        }
                        .buttonStyle(.borderless)
                        .disabled(newTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    
                    if !availableExistingTags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Existing Tags")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availableExistingTags, id: \.self) { tag in
                                        HStack(spacing: 4) {
                                            Image(systemName: "plus")
                                                .font(.caption2)
                                            Text(tag)
                                                .font(.caption)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color(UIColor.tertiarySystemFill))
                                        .foregroundColor(.primary)
                                        .clipShape(Capsule())
                                        .contentShape(Capsule())
                                        .onTapGesture {
                                            if !selectedTags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                                                selectedTags.append(tag)
                                            }
                                        }
                                        .onLongPressGesture(minimumDuration: 0.9) {
                                            tagBeingEdited = IdentifiableTag(name: tag)
                                        }
                                        .contextMenu {
                                            Button {
                                                tagBeingEdited = IdentifiableTag(name: tag)
                                            } label: {
                                                Label("Edit Tag", systemImage: "pencil")
                                            }
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                
                Section(header: Text("Target Time")) {
                    Picker("Time Mode", selection: $isRelativeTime) {
                        Text("Exact Date/Time").tag(false)
                        Text("Duration Left").tag(true)
                    }
                    .pickerStyle(.segmented)
                    
                    if isRelativeTime {
                        HStack {
                            VStack {
                                Text("Days").font(.caption).foregroundColor(.secondary)
                                Picker("Days", selection: $relativeDays) {
                                    ForEach(0..<30) { Text("\($0)").tag($0) }
                                }.pickerStyle(.wheel).frame(height: 100)
                            }
                            VStack {
                                Text("Hours").font(.caption).foregroundColor(.secondary)
                                Picker("Hours", selection: $relativeHours) {
                                    ForEach(0..<24) { Text("\($0)").tag($0) }
                                }.pickerStyle(.wheel).frame(height: 100)
                            }
                            VStack {
                                Text("Minutes").font(.caption).foregroundColor(.secondary)
                                Picker("Minutes", selection: $relativeMinutes) {
                                    ForEach(0..<60) { Text("\($0)").tag($0) }
                                }.pickerStyle(.wheel).frame(height: 100)
                            }
                        }
                    } else {
                        DatePicker("Target Time", selection: $selectedDate, displayedComponents: [.date, .hourAndMinute])
                            .datePickerStyle(.graphical)
                    }
                }
                
                Section(header: Text("Logo / Image")) {
                    HStack {
                        Text("Logo Preview")
                        Spacer()
                        if let imageData = imageData, let uiImage = UIImage(data: imageData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 40, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            Image(systemName: "photo")
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Button {
                        isShowingFileImporter = true
                    } label: {
                        HStack {
                            Label("Choose Image File…", systemImage: "folder")
                            Spacer()
                        }
                    }
                    
                    PhotosPicker(selection: $photosSelection, matching: .images, photoLibrary: .shared()) {
                        HStack {
                            Label("Choose from Photos…", systemImage: "photo.on.rectangle")
                            Spacer()
                        }
                    }
                    .onChange(of: photosSelection) { oldItem, newItem in
                        Task {
                            if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                await MainActor.run {
                                    processSelectedImageData(data)
                                }
                            }
                        }
                    }
                    
                    if imageData != nil {
                        Button(role: .destructive) {
                            imageData = nil
                            photosSelection = nil
                        } label: {
                            HStack {
                                Label("Remove Logo", systemImage: "trash")
                                Spacer()
                            }
                        }
                    }
                }
                .onDrop(of: [.image, .fileURL], isTargeted: nil) { providers in
                    if let provider = providers.first {
                        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                                if let data = data {
                                    DispatchQueue.main.async {
                                        processSelectedImageData(data)
                                    }
                                }
                            }
                            return true
                        } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                            _ = provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                                var targetUrl: URL? = nil
                                if let url = item as? URL {
                                    targetUrl = url
                                } else if let urlData = item as? Data {
                                    targetUrl = URL(dataRepresentation: urlData, relativeTo: nil)
                                }
                                if let url = targetUrl {
                                    let didStart = url.startAccessingSecurityScopedResource()
                                    defer {
                                        if didStart {
                                            url.stopAccessingSecurityScopedResource()
                                        }
                                    }
                                    if let data = try? Data(contentsOf: url) {
                                        DispatchQueue.main.async {
                                            processSelectedImageData(data)
                                        }
                                    }
                                }
                            }
                            return true
                        }
                    }
                    return false
                }
                
                if let item = itemToEdit {
                    Section {
                        Button(role: .destructive) {
                            NotificationManager.shared.cancelNotification(for: item)
                            FirestoreManager.shared.deleteItem(item)
                            modelContext.delete(item)
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Delete Countdown", systemImage: "trash")
                                    .foregroundColor(.red)
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(itemToEdit == nil ? "New Countdown" : "Edit Countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: [.image]
            ) { result in
                switch result {
                case .success(let url):
                    let didStart = url.startAccessingSecurityScopedResource()
                    defer {
                        if didStart {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    if let data = try? Data(contentsOf: url) {
                        processSelectedImageData(data)
                    }
                case .failure(let error):
                    print("Error selecting image file: \(error.localizedDescription)")
                }
            }
            .sheet(item: $tagBeingEdited) { tagObj in
                RenameTagSheet(oldTag: tagObj.name) { newTag in
                    let trimmed = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && trimmed != tagObj.name {
                        FirestoreManager.shared.renameTag(oldTag: tagObj.name, newTag: trimmed, items: allItems, modelContext: modelContext)
                        if selectedTags.contains(tagObj.name) {
                            var updated: [String] = []
                            for t in selectedTags {
                                let mapped = (t == tagObj.name) ? trimmed : t
                                if !updated.contains(where: { $0.caseInsensitiveCompare(mapped) == .orderedSame }) {
                                    updated.append(mapped)
                                }
                            }
                            selectedTags = updated
                        }
                    }
                    tagBeingEdited = nil
                } onCancel: {
                    tagBeingEdited = nil
                }
            }
        }
    }
    
    private func processSelectedImageData(_ data: Data) {
        guard let uiImage = UIImage(data: data) else { return }
        let maxDimension: CGFloat = 512
        if uiImage.size.width > maxDimension || uiImage.size.height > maxDimension {
            let ratio = min(maxDimension / uiImage.size.width, maxDimension / uiImage.size.height)
            let newSize = CGSize(width: max(1, uiImage.size.width * ratio),
                                 height: max(1, uiImage.size.height * ratio))
            let renderer = UIGraphicsImageRenderer(size: newSize)
            let resized = renderer.image { _ in
                uiImage.draw(in: CGRect(origin: .zero, size: newSize))
            }
            if let compressedData = resized.jpegData(compressionQuality: 0.8) ?? resized.pngData() {
                self.imageData = compressedData
            } else {
                self.imageData = data
            }
        } else {
            self.imageData = data
        }
        self.photosSelection = nil
    }
    
    private func addNewTag() {
        let trimmed = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !selectedTags.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            selectedTags.append(trimmed)
        }
        newTagText = ""
    }
    
    private func save() {
        let hexColor = selectedColor.toHex() ?? "0000FF"
        
        let finalDate: Date
        if isRelativeTime {
            let totalSeconds = (relativeDays * 86400) + (relativeHours * 3600) + (relativeMinutes * 60)
            finalDate = Date().addingTimeInterval(TimeInterval(totalSeconds))
        } else {
            finalDate = selectedDate
        }
        
        let trimmedUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalUrl = trimmedUrl.isEmpty ? nil : trimmedUrl
        
        if let item = itemToEdit {
            let oldProfileId = item.profileId
            
            if let oldId = oldProfileId, oldId != selectedProfileId {
                // Delete from old profile's Firestore before modifying the profileId
                FirestoreManager.shared.deleteItem(item)
            }
            
            item.name = name
            item.url = finalUrl
            item.hexColor = hexColor
            item.resetTime = finalDate
            item.imageData = imageData
            item.profileId = selectedProfileId
            item.tags = selectedTags
            
            NotificationManager.shared.scheduleNotification(for: item)
            FirestoreManager.shared.saveItem(item)
        } else {
            let newItem = ResetItem(name: name, resetTime: finalDate, hexColor: hexColor, imageData: imageData, profileId: selectedProfileId, url: finalUrl, tags: selectedTags)
            modelContext.insert(newItem)
            NotificationManager.shared.scheduleNotification(for: newItem)
            FirestoreManager.shared.saveItem(newItem)
        }
        
        dismiss()
    }
}
