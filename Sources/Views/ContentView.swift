import SwiftUI
import SwiftData
import FirebaseAuth
import PhotosUI
import UniformTypeIdentifiers

enum SortOption: String, CaseIterable, Identifiable {
    case soonestAsc = "Soonest First"
    case soonestDesc = "Latest First"
    case alphabetical = "Alphabetical"
    case custom = "Custom Order"
    var id: String { self.rawValue }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [ResetItem] // Unsorted query, we sort in memory
    @StateObject private var profileManager = MultiProfileManager.shared
    
    @State private var isShowingAdd = false
    @State private var itemToEdit: ResetItem?
    @State private var sortOption: SortOption = .soonestAsc
    @State private var isEditingList = false // To enable EditButton
    @State private var isAddingProfile = false
    @State private var newAuthInstance: FirebaseAuth.Auth?
    @State private var isShowingPhotoPicker = false
    @State private var isShowingFileImporter = false
    @State private var profileToChangePhoto: String?
    @State private var photosSelection: PhotosUI.PhotosPickerItem? = nil
    @State private var isShowingColorPicker = false
    @State private var profileToChangeColor: String? = nil
    @State private var tempColor: Color = .black
    
    @State private var isShowingSearch = false
    @State private var searchText = ""
    @FocusState private var isSearchFieldFocused: Bool
    @State private var selectedTagFilters: Set<String> = []
    @State private var tagBeingEdited: IdentifiableTag? = nil

    var visibleProfileItems: [ResetItem] {
        items.filter { item in
            let pid = item.profileId ?? "[DEFAULT]"
            if let profile = profileManager.profiles.first(where: { $0.appName == pid }) {
                return !profileManager.isProfileHidden(uid: profile.uid)
            }
            return true
        }
    }
    
    var availableTags: [String] {
        var tagSet = selectedTagFilters
        for item in visibleProfileItems {
            for tag in item.tagList {
                let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    tagSet.insert(trimmed)
                }
            }
        }
        return tagSet.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var sortedItems: [ResetItem] {
        var filtered = visibleProfileItems
        
        if !selectedTagFilters.isEmpty {
            filtered = filtered.filter { item in
                item.tagList.contains { selectedTagFilters.contains($0) }
            }
        }
        
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            filtered = filtered.filter { item in
                item.name.localizedCaseInsensitiveContains(trimmedQuery) ||
                (item.url?.localizedCaseInsensitiveContains(trimmedQuery) ?? false) ||
                item.tagList.contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
            }
        }
        
        switch sortOption {
        case .soonestAsc:
            return filtered.sorted { $0.resetTime < $1.resetTime }
        case .soonestDesc:
            return filtered.sorted { $0.resetTime > $1.resetTime }
        case .alphabetical:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .custom:
            return filtered.sorted { ($0.orderIndex ?? 0) < ($1.orderIndex ?? 0) }
        }
    }

    @ViewBuilder
    private func profileRingOverlay(for profile: UserProfile) -> some View {
        if let hex = profile.ringColor, let color = Color(hex: hex) {
            Circle().stroke(color, lineWidth: 2)
        } else {
            Color.clear
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    if isShowingSearch {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                            TextField("Search countdowns by name, tag, or link…", text: $searchText)
                                .textFieldStyle(.plain)
                                .focused($isSearchFieldFocused)
                                .autocorrectionDisabled()
                            Button(action: {
                                if !searchText.isEmpty {
                                    searchText = ""
                                } else {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        isShowingSearch = false
                                        isSearchFieldFocused = false
                                    }
                                }
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(10)
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }
                    
                    Picker("Sort By", selection: $sortOption) {
                        Text("Soonest").tag(SortOption.soonestAsc)
                        Text("Latest").tag(SortOption.soonestDesc)
                        Text("A-Z").tag(SortOption.alphabetical)
                        Text("Custom").tag(SortOption.custom)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    // Tag filter bar near sort options
                    if !profileManager.profiles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Image(systemName: "tag")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                
                                Button(action: {
                                    selectedTagFilters.removeAll()
                                }) {
                                    Text("All")
                                        .font(.caption)
                                        .fontWeight(.medium)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(selectedTagFilters.isEmpty ? Color.blue : Color(UIColor.tertiarySystemGroupedBackground))
                                        .foregroundColor(selectedTagFilters.isEmpty ? .white : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                
                                if availableTags.isEmpty {
                                    Text("No tags yet")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .italic()
                                } else {
                                    ForEach(availableTags, id: \.self) { tag in
                                        let isSelected = selectedTagFilters.contains(tag)
                                        Text(tag)
                                            .font(.caption)
                                            .fontWeight(.medium)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(isSelected ? Color.blue : Color(UIColor.tertiarySystemGroupedBackground))
                                            .foregroundColor(isSelected ? .white : .primary)
                                            .clipShape(Capsule())
                                            .overlay(
                                                TagInteractionOverlay(
                                                    onTap: {
                                                        if isSelected {
                                                            selectedTagFilters.remove(tag)
                                                        } else {
                                                            selectedTagFilters.insert(tag)
                                                        }
                                                    },
                                                    onEdit: {
                                                        tagBeingEdited = IdentifiableTag(name: tag)
                                                    }
                                                )
                                            )
                                            .help("Click to filter • Right-click or hold 1s to rename")
                                    }
                                }
                            }
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }
                    }
                    
                    if !profileManager.profiles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(profileManager.profiles) { profile in
                                    let isHidden = profileManager.isProfileHidden(uid: profile.uid)
                                    HStack(spacing: 6) {
                                        Button(action: {
                                            profileManager.toggleProfileVisibility(uid: profile.uid)
                                        }) {
                                            Group {
                                                if let customPhoto = profile.customPhotoBase64, let data = Data(base64Encoded: customPhoto), let uiImage = UIImage(data: data) {
                                                    Image(uiImage: uiImage)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 22, height: 22)
                                                        .clipShape(Circle())
                                                        .overlay(profileRingOverlay(for: profile))
                                                } else if let photoURL = profile.photoURL {
                                                    AsyncImage(url: photoURL) { image in
                                                        image.resizable()
                                                    } placeholder: {
                                                        Circle().fill(Color.gray.opacity(0.3))
                                                    }
                                                    .frame(width: 22, height: 22)
                                                    .clipShape(Circle())
                                                    .overlay(profileRingOverlay(for: profile))
                                                } else {
                                                    Circle()
                                                        .fill(Color.blue)
                                                        .frame(width: 22, height: 22)
                                                        .overlay(Text(String(profile.email.prefix(1)).uppercased()).font(.caption2).foregroundColor(.white))
                                                        .overlay(profileRingOverlay(for: profile))
                                                }
                                            }
                                            .opacity(isHidden ? 0.5 : 1.0)
                                        }
                                        .buttonStyle(.plain)
                                        .help(isHidden ? "Show countdowns for \(profile.email)" : "Hide countdowns for \(profile.email)")
                                        
                                        Menu {
                                            Button(action: {
                                                profileManager.toggleProfileVisibility(uid: profile.uid)
                                            }) {
                                                Label(
                                                    isHidden ? "Show Countdowns" : "Hide Countdowns",
                                                    systemImage: isHidden ? "eye" : "eye.slash"
                                                )
                                            }
                                            Divider()
                                            Button(action: {
                                                if let appName = profile.appName as String? {
                                                    profileToChangePhoto = appName
                                                    isShowingFileImporter = true
                                                }
                                            }) {
                                                Label("Change Photo from File…", systemImage: "folder")
                                            }
                                            Button(action: {
                                                if let appName = profile.appName as String? {
                                                    profileToChangePhoto = appName
                                                    isShowingPhotoPicker = true
                                                }
                                            }) {
                                                Label("Change Photo from Photos…", systemImage: "photo.on.rectangle")
                                            }
                                            Button(action: {
                                                if let appName = profile.appName as String? {
                                                    profileToChangeColor = appName
                                                    if let hex = profile.ringColor, let c = Color(hex: hex) {
                                                        tempColor = c
                                                    } else {
                                                        tempColor = .black
                                                    }
                                                    isShowingColorPicker = true
                                                }
                                            }) {
                                                Label("Change Color", systemImage: "paintbrush")
                                            }
                                            Divider()
                                            Button(role: .destructive, action: {
                                                if let appName = profile.appName as String? {
                                                    MultiProfileManager.shared.logout(appName: appName)
                                                }
                                            }) {
                                                Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(profile.email)
                                                    .font(.caption)
                                                    .foregroundColor(isHidden ? .secondary : .primary)
                                                Image(systemName: "chevron.down")
                                                    .font(.system(size: 9))
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color(UIColor.tertiarySystemGroupedBackground))
                                    .cornerRadius(12)
                                }
                                
                                Button(action: { isAddingProfile = true }) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "plus")
                                            .font(.caption)
                                        Text("Add Account")
                                            .font(.caption)
                                    }
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color(UIColor.tertiarySystemGroupedBackground))
                                    .cornerRadius(12)
                                }
                            }
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }
                    }
                    if profileManager.profiles.isEmpty {
                        VStack(spacing: 20) {
                            Spacer()
                            Image(systemName: "person.crop.circle.badge.exclamationmark")
                                .font(.system(size: 60))
                                .foregroundColor(.secondary)
                            Text("Not Logged In")
                                .font(.title2)
                                .fontWeight(.semibold)
                            Text("Please log in or create an account to save and manage your my countdownss.")
                                .multilineTextAlignment(.center)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 40)
                            Button(action: { isAddingProfile = true }) {
                                Text("Sign In / Sign Up")
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                                    .background(Color.blue)
                                    .cornerRadius(10)
                            }
                            .padding(.horizontal, 40)
                            .padding(.top, 10)
                            Spacer()
                        }
                    } else if sortedItems.isEmpty && (!searchText.isEmpty || !selectedTagFilters.isEmpty || !items.isEmpty) {
                        VStack(spacing: 12) {
                            Spacer()
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 40))
                                .foregroundColor(.secondary)
                            Text("No countdowns match your current filters.")
                                .foregroundColor(.secondary)
                            if !searchText.isEmpty || !selectedTagFilters.isEmpty {
                                Button("Clear Search & Tag Filters") {
                                    searchText = ""
                                    selectedTagFilters.removeAll()
                                }
                            }
                            Spacer()
                        }
                    } else {
                        List {
                            ForEach(sortedItems) { item in
                                ResetItemRow(item: item, onEdit: {
                                    itemToEdit = item
                                }, onDelete: {
                                    deleteItem(item)
                                }, onEditTag: { tag in
                                    tagBeingEdited = IdentifiableTag(name: tag)
                                })
                                    .contextMenu {
                                        Button {
                                            itemToEdit = item
                                        } label: {
                                            Label("Edit", systemImage: "pencil")
                                        }
                                        Button(role: .destructive) {
                                            deleteItem(item)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            deleteItem(item)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }
                            .onMove(perform: sortOption == .custom ? moveItems : nil)
                        }
                        .listStyle(.plain)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 15))
                        .padding()
                    }
                }
            }
            .navigationTitle("My Countdowns")
            .toolbar {
                if sortOption == .custom {
                    ToolbarItem(placement: .navigationBarLeading) {
                        EditButton()
                    }
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if !profileManager.profiles.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isShowingSearch.toggle()
                                if isShowingSearch {
                                    isSearchFieldFocused = true
                                } else {
                                    searchText = ""
                                    isSearchFieldFocused = false
                                }
                            }
                        }) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(isShowingSearch || !searchText.isEmpty ? .blue : nil)
                        }
                        .help("Search Countdowns")
                        
                        Button(action: { isShowingAdd = true }) {
                            Label("Add Item", systemImage: "plus")
                        }
                        .help("Add Countdown")
                    }
                }
            }
            .photosPicker(isPresented: $isShowingPhotoPicker, selection: $photosSelection, matching: .images)
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: [.image]
            ) { result in
                if let appName = profileToChangePhoto {
                    switch result {
                    case .success(let url):
                        let didStart = url.startAccessingSecurityScopedResource()
                        defer {
                            if didStart {
                                url.stopAccessingSecurityScopedResource()
                            }
                        }
                        if let data = try? Data(contentsOf: url), UIImage(data: data) != nil {
                            FirestoreManager.shared.updateProfilePhoto(data: data, profileId: appName)
                        }
                    case .failure(let error):
                        print("Error selecting profile photo file: \(error.localizedDescription)")
                    }
                    profileToChangePhoto = nil
                }
            }
            .onChange(of: photosSelection) { _, newItem in
                if let appName = profileToChangePhoto {
                    Task {
                        if let data = try? await newItem?.loadTransferable(type: Data.self) {
                            FirestoreManager.shared.updateProfilePhoto(data: data, profileId: appName)
                        }
                        profileToChangePhoto = nil
                    }
                }
            }
            .onChange(of: sortOption) { _, newValue in
                FirestoreManager.shared.updateSortOption(newValue.id)
            }
            .sheet(isPresented: $isShowingColorPicker) {
                NavigationStack {
                    Form {
                        ColorPicker("Profile Ring Color", selection: $tempColor, supportsOpacity: false)
                    }
                    .navigationTitle("Change Color")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                if let appName = profileToChangeColor, let hex = tempColor.toHex() {
                                    FirestoreManager.shared.updateProfileRingColor(hex: hex, profileId: appName)
                                }
                                isShowingColorPicker = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { isShowingColorPicker = false }
                        }
                    }
                }
                .presentationDetents([.height(250)])
            }
            .sheet(isPresented: $isAddingProfile) {
                if let auth = newAuthInstance {
                    LoginView(authInstance: auth) {
                        isAddingProfile = false
                    }
                    .onDisappear {
                        newAuthInstance = nil
                    }
                } else {
                    ProgressView().onAppear {
                        newAuthInstance = MultiProfileManager.shared.addProfile()
                    }
                }
            }
            .sheet(isPresented: $isShowingAdd) {
                AddResetView()
            }
            .sheet(item: $itemToEdit) { item in
                AddResetView(itemToEdit: item)
            }
            .sheet(item: $tagBeingEdited) { tagObj in
                RenameTagSheet(oldTag: tagObj.name) { newTag in
                    let trimmed = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && trimmed != tagObj.name {
                        FirestoreManager.shared.renameTag(oldTag: tagObj.name, newTag: trimmed, items: items, modelContext: modelContext)
                        if selectedTagFilters.contains(tagObj.name) {
                            selectedTagFilters.remove(tagObj.name)
                            selectedTagFilters.insert(trimmed)
                        }
                    }
                    tagBeingEdited = nil
                } onCancel: {
                    tagBeingEdited = nil
                }
            }
            .onAppear {
                startAllListeners()
            }
            .onChange(of: profileManager.profiles.count) { _, _ in
                startAllListeners()
            }
        }
    }
    
    private func startAllListeners() {
        FirestoreManager.shared.startListening(modelContext: modelContext)
        FirestoreManager.shared.startListeningToSwatches(modelContext: modelContext)
        FirestoreManager.shared.startListeningToSettings { newSortString in
            if let newOption = SortOption.allCases.first(where: { $0.id == newSortString }), newOption != sortOption {
                sortOption = newOption
            }
        }
    }
    
    private func deleteItem(_ item: ResetItem) {
        NotificationManager.shared.cancelNotification(for: item)
        FirestoreManager.shared.deleteItem(item)
        modelContext.delete(item)
    }
    
    private func moveItems(from source: IndexSet, to destination: Int) {
        var itemsArray = sortedItems
        itemsArray.move(fromOffsets: source, toOffset: destination)
        
        for (index, item) in itemsArray.enumerated() {
            item.orderIndex = index
            FirestoreManager.shared.saveItem(item)
        }
    }
}

struct IdentifiableTag: Identifiable {
    var id: String { name }
    let name: String
}

/// Captures primary tap, right-click (secondary mouse button), and ~0.9s long-press directly without a context menu.
struct TagInteractionOverlay: UIViewRepresentable {
    var onTap: () -> Void
    var onEdit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap, onEdit: onEdit)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.buttonMaskRequired = .primary
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        let rightClick = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightClick))
        rightClick.buttonMaskRequired = .secondary
        rightClick.cancelsTouchesInView = false
        view.addGestureRecognizer(rightClick)

        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.85
        longPress.cancelsTouchesInView = false
        view.addGestureRecognizer(longPress)

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.onEdit = onEdit
    }

    class Coordinator: NSObject {
        var onTap: () -> Void
        var onEdit: () -> Void

        init(onTap: @escaping () -> Void, onEdit: @escaping () -> Void) {
            self.onTap = onTap
            self.onEdit = onEdit
        }

        @objc func handleTap() {
            onTap()
        }

        @objc func handleRightClick() {
            onEdit()
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began {
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                onEdit()
            }
        }
    }
}

struct RenameTagSheet: View {
    let oldTag: String
    let onSave: (String) -> Void
    let onCancel: () -> Void
    
    @State private var editedTag: String
    @FocusState private var isFocused: Bool
    
    init(oldTag: String, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.oldTag = oldTag
        self.onSave = onSave
        self.onCancel = onCancel
        _editedTag = State(initialValue: oldTag)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit Tag")
                .font(.headline)
            
            TextField("Tag name", text: $editedTag)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .textInputAutocapitalization(.never)
                .onSubmit {
                    let trimmed = editedTag.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        onSave(trimmed)
                    }
                }
            
            Text("Updates all countdowns tagged \"\(oldTag)\".")
                .font(.caption)
                .foregroundColor(.secondary)
            
            HStack(spacing: 12) {
                Spacer()
                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(Color(UIColor.tertiarySystemFill))
                        .foregroundColor(.primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Cancel")
                
                Button {
                    onSave(editedTag)
                } label: {
                    Text("💾")
                        .font(.system(size: 18))
                        .frame(width: 40, height: 40)
                        .background(editedTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.blue.opacity(0.4) : Color.blue)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(editedTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .help("Save Tag")
            }
        }
        .padding(20)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
        .presentationDetents([.height(195)])
    }
}

struct ResetItemRow: View {
    let item: ResetItem
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onEditTag: ((String) -> Void)? = nil
    @State private var timeRemaining: String = ""
    @State private var isPast: Bool = false
    
    // Check every second so minute transitions and zero-crossings update promptly
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(item.color)
                .frame(height: 4)
                
            HStack(spacing: 16) {
                // Circle image part: clickable to open webpage
                Group {
                    if let data = item.imageData, let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 50, height: 50)
                            .background(Color.white)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(item.color, lineWidth: 2))
                    } else {
                        Circle()
                            .fill(item.color)
                            .frame(width: 50, height: 50)
                            .background(Color.white)
                            .clipShape(Circle())
                            .overlay(Text(String(item.name.prefix(1))).font(.title).foregroundColor(.white))
                            .overlay(Circle().stroke(item.color, lineWidth: 2))
                    }
                }
                .contentShape(Circle())
                .onTapGesture {
                    if let urlString = item.url, !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        var target = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !target.lowercased().hasPrefix("http://") && !target.lowercased().hasPrefix("https://") {
                            target = "https://" + target
                        }
                        if let url = URL(string: target) {
                            UIApplication.shared.open(url)
                            return
                        }
                    }
                    onEdit?()
                }
                
                // Main content: clickable to edit
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(.headline)
                        
                        Text(item.resetTime, style: .date)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            + Text(" at ")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            + Text(item.resetTime, style: .time)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        
                        Text(timeRemaining)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(isPast ? .red : .primary)
                        
                        if !item.tagList.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    ForEach(item.tagList, id: \.self) { tag in
                                        HStack(spacing: 2) {
                                            Image(systemName: "tag.fill")
                                                .font(.system(size: 8))
                                            Text(tag)
                                                .font(.caption2)
                                                .fontWeight(.medium)
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.1))
                                        .clipShape(Capsule())
                                        .overlay(
                                            TagInteractionOverlay(
                                                onTap: {
                                                    onEdit?()
                                                },
                                                onEdit: {
                                                    onEditTag?(tag)
                                                }
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    onEdit?()
                }
                
                // Trash can button on the right side of every record
                if let onDelete = onDelete {
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .foregroundColor(.secondary)
                            .font(.system(size: 18))
                            .padding(8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Delete Countdown")
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            
            Rectangle()
                .fill(item.color)
                .frame(height: 4)
        }
        .background(item.color.opacity(0.2))
        .onAppear {
            updateTimeRemaining()
        }
        .onChange(of: item.resetTime) { _, _ in
            updateTimeRemaining()
        }
        .onReceive(timer) { _ in
            updateTimeRemaining()
        }
    }
    
    private func updateTimeRemaining() {
        let now = Date()
        let past = now >= item.resetTime
        let newText: String
        
        if past {
            let elapsed = max(0, Int(now.timeIntervalSince(item.resetTime)))
            let d = elapsed / 86400
            let h = (elapsed % 86400) / 3600
            let m = (elapsed % 3600) / 60
            var parts: [String] = []
            if d > 0 { parts.append("\(d)d") }
            if h > 0 { parts.append("\(h)h") }
            parts.append("\(m)m")
            newText = "-" + parts.joined(separator: " ")
        } else {
            let adjustedResetTime = item.resetTime.addingTimeInterval(59)
            let components = Calendar.current.dateComponents([.day, .hour, .minute], from: now, to: adjustedResetTime)
            var parts: [String] = []
            if let d = components.day, d > 0 { parts.append("\(d)d") }
            if let h = components.hour, h > 0 { parts.append("\(h)h") }
            if let m = components.minute, m >= 0 { parts.append("\(m)m") }
            newText = parts.joined(separator: " ") + " left"
        }
        
        if timeRemaining != newText {
            timeRemaining = newText
        }
        if isPast != past {
            isPast = past
        }
    }
}
