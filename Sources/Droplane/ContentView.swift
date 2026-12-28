import AppKit
import SwiftUI
import UniformTypeIdentifiers
import TransferCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var browser = BrowserState()
    @State private var renameText = ""
    @State private var newFolderName = ""
    @AppStorage("copyDestination") private var copyDestination = MacPlaces.downloads.path

    var body: some View {
        dialogsView
    }

    private var windowContent: some View {
        NavigationSplitView {
            Sidebar(browser: browser)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 300)
        } detail: {
            detailContent
        }
        .navigationTitle(browser.title(model))
        .toolbar { toolbarContent }
    }

    private var observedWindow: some View {
        windowContent
            .focusedSceneValue(\.browser, browser)
            .task { startWatching() }
            .onChange(of: model.deviceGeneration) { browser.deviceChanged(model) }
            .onChange(of: model.refreshToken) { browser.reload(model) }
            .onChange(of: model.copiedVersion) { browser.copiedMarksChanged() }
            .onChange(of: model.showHidden) { browser.reload(model) }
            .onChange(of: model.transferWindowRequest) { openWindow(id: "transfers") }
            .onChange(of: model.activeCount) { _, count in updateDockBadge(count) }
            .onChange(of: browser.renaming) { syncRenameText() }
    }

    private var dialogsView: some View {
        observedWindow
            .alert("Rename", isPresented: renamingPresented) { renameActions }
            .alert("New Folder", isPresented: newFolderPresented) { newFolderActions }
            .confirmationDialog(deleteTitle, isPresented: deletePresented, titleVisibility: .visible) { deleteActions }
            .alert("Something went wrong", isPresented: errorPresented) {
                Button("OK") { model.error = nil }
            } message: {
                Text(model.error ?? "")
            }
    }

    private func startWatching() {
        model.startWatching()
        browser.deviceChanged(model)
    }

    private func updateDockBadge(_ count: Int) {
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }

    private func syncRenameText() {
        renameText = browser.renaming?.name ?? ""
    }

    private var detailContent: some View {
        VStack(spacing: 0) {
            if browser.location != nil {
                FileOutline(browser: browser, model: model, version: browser.version)
                    .overlay { listOverlay }
                if browser.showsOrientationStrip {
                    Divider()
                    OrientationCheckBar(browser: browser, model: model)
                }
                Divider()
                PathBar(browser: browser)
            } else if model.device != nil {
                LockedView()
            } else {
                EmptyDeviceView()
            }
            if model.activeCount > 0 {
                Divider()
                CopyProgressBar { openWindow(id: "transfers") }
            }
        }
    }

    @ViewBuilder
    private var listOverlay: some View {
        if browser.isLoading && browser.nodes.isEmpty {
            ProgressView().controlSize(.small)
        } else if browser.showsFilterEmptyState {
            FilterEmptyView(browser: browser, model: model)
        } else if browser.isCheckingOrientation && browser.nodes.isEmpty {
            OrientationCheckingView(browser: browser)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            ControlGroup {
                Button { browser.goBack(model) } label: { Label("Back", systemImage: "chevron.left") }
                    .disabled(!browser.canGoBack)
                Button { browser.goForward(model) } label: { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!browser.canGoForward)
            }
            .controlGroupStyle(.navigation)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if browser.isPhone { phoneToolbarItems }
            transfersButton
        }
    }

    private var phoneToolbarItems: some View {
        HStack(spacing: 4) {
            Text("Show")
                .font(.callout)
                .foregroundStyle(.secondary)
            Picker("Show", selection: filterSelection) {
                ForEach(MediaFilter.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .help("Show all files, videos, photos, or only horizontal or vertical videos")
            if browser.mediaFilter.requiresOrientationCheck { copyShownButton }
            copyButton
            Button { browser.newFolderPrompt = true } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                .help("New folder on the phone")
            Button { browser.pendingDelete = browser.selection.compactMap(\.phoneRef) } label: { Label("Delete", systemImage: "trash") }
                .disabled(browser.selection.isEmpty)
                .help("Delete from the phone")
        }
    }

    private var transfersButton: some View {
        Button { openWindow(id: "transfers") } label: {
            if model.activeCount > 0 {
                Label { Text("Transfers") } icon: { ProgressView(value: model.activeProgress).progressViewStyle(.circular).controlSize(.small) }
            } else {
                Label("Transfers", systemImage: "arrow.up.arrow.down.circle")
            }
        }
        .help(model.activeCount > 0 ? "Copying \(model.activeCount) \(model.activeCount == 1 ? "item" : "items")" : "Show transfers")
    }

    @ViewBuilder
    private var renameActions: some View {
        TextField("Name", text: $renameText)
        Button("Rename") {
            if let ref = browser.renaming?.phoneRef, !renameText.isEmpty, renameText != ref.entry.name { model.renamePhone(ref, to: renameText) }
            browser.renaming = nil
        }
        Button("Cancel", role: .cancel) { browser.renaming = nil }
    }

    @ViewBuilder
    private var newFolderActions: some View {
        TextField("Name", text: $newFolderName)
        Button("Create") {
            if let f = browser.currentPhoneFolder, !newFolderName.isEmpty { model.newPhoneFolder(storage: f.storage, parent: f.folder, name: newFolderName) }
            newFolderName = ""
        }
        Button("Cancel", role: .cancel) { newFolderName = "" }
    }

    @ViewBuilder
    private var deleteActions: some View {
        Button("Delete", role: .destructive) {
            model.deletePhone(browser.pendingDelete)
            browser.pendingDelete = []
        }
    }

    private var renamingPresented: Binding<Bool> {
        Binding(get: { browser.renaming != nil }, set: { if !$0 { browser.renaming = nil } })
    }

    private var newFolderPresented: Binding<Bool> {
        Binding(get: { browser.newFolderPrompt }, set: { browser.newFolderPrompt = $0 })
    }

    private var deletePresented: Binding<Bool> {
        Binding(get: { !browser.pendingDelete.isEmpty }, set: { if !$0 { browser.pendingDelete = [] } })
    }

    private var errorPresented: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }

    private var filterSelection: Binding<MediaFilter> {
        Binding(get: { browser.mediaFilter }, set: { browser.setFilter($0, model: model) })
    }

    /// The main job, always visible: copy the selected phone items to a Mac folder.
    private var copyButton: some View {
        let refs = browser.selection.compactMap(\.phoneRef)
        let name = copyDestinationName
        return Menu {
            ForEach(MacPlaces.all) { place in
                Button(place.name) { copy(refs, to: place.url) }
            }
            Divider()
            Button("Other Folder…") { chooseFolder(for: refs) }
        } label: {
            Label("Copy to \(name)", systemImage: "square.and.arrow.down")
        } primaryAction: {
            copy(refs, to: copyDestinationURL)
        }
        .labelStyle(.titleAndIcon)
        .disabled(refs.isEmpty)
        .help(refs.isEmpty ? "Select files on the phone to copy them to your Mac" : "Copy the selected items to \(name)")
    }

    private var shownRefs: [PhoneRef] {
        browser.shownPhoneRefs
    }

    /// Copies exactly the videos the orientation filter is showing, never a hidden row.
    private var copyShownButton: some View {
        let refs = shownRefs
        let count = refs.count
        let noun = count == 1 ? "video" : "videos"
        let destination = copyDestinationURL
        let name = copyDestinationName
        return Button {
            copy(refs, to: destination)
        } label: {
            Label(count == 0 ? "Copy All Shown" : "Copy \(count) Shown", systemImage: "square.and.arrow.down.on.square")
        }
        .disabled(refs.isEmpty)
        .help(count == 0 ? "No shown videos to copy" : "Copy the \(count) shown \(noun) to \(name)")
        .accessibilityLabel(count == 0 ? "Copy all shown videos" : "Copy \(count) shown \(noun)")
    }

    private var copyDestinationURL: URL {
        let saved = URL(fileURLWithPath: copyDestination)
        return FileManager.default.fileExists(atPath: saved.path) ? saved : MacPlaces.downloads
    }

    private var copyDestinationName: String {
        FileManager.default.displayName(atPath: copyDestinationURL.path)
    }

    private func copy(_ refs: [PhoneRef], to url: URL) {
        copyDestination = url.path
        model.enqueueDownloads(refs, into: url)
    }

    private func chooseFolder(for refs: [PhoneRef]) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Copy Here"
        if panel.runModal() == .OK, let url = panel.url { copy(refs, to: url) }
    }

    private var deleteTitle: String {
        let n = browser.pendingDelete.count
        return "Delete \(n) \(n == 1 ? "item" : "items") from your phone? This cannot be undone"
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    let browser: BrowserState

    var body: some View {
        List(selection: Binding(get: { browser.sidebarSelection(model) }, set: { if let l = $0 { browser.go(l, model) } })) {
            Section {
                if model.device == nil {
                    Label(model.ejectedName.map { "\($0) disconnected" } ?? "No phone connected", systemImage: "iphone.slash")
                        .foregroundStyle(.secondary)
                } else if model.storages.isEmpty {
                    Label("Locked", systemImage: "lock").foregroundStyle(.secondary)
                }
                ForEach(model.storages) { s in
                    HStack {
                        Label(s.name, systemImage: s.name.localizedCaseInsensitiveContains("sd") ? "sdcard" : "internaldrive")
                        Spacer(minLength: 4)
                        // Like Finder's eject next to a mounted disk; one button for the whole phone.
                        if s.id == model.storages.first?.id { EjectButton() }
                    }
                        .tag(Location.phone(storage: s.id, path: []))
                        .onDrop(of: [.fileURL], isTargeted: nil) { upload($0, storage: s.id, folder: 0, name: s.name) }
                }
                ForEach(model.phonePlaces) { place in
                    Group {
                        if place.isPrimeCam { PrimeCamLabel() } else { Label(place.name, systemImage: place.symbol) }
                    }
                        .tag(place.location)
                        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                            guard case .phone(let s, let path) = place.location, let folder = path.last else { return false }
                            return upload(providers, storage: s, folder: folder.id, name: folder.name)
                        }
                }
            } header: {
                Text(model.device?.displayName ?? "Phone")
            }
            Section("Mac") {
                ForEach(MacPlaces.all) { place in
                    Label(place.name, systemImage: place.symbol)
                        .tag(Location.mac(place.url))
                        .onDrop(of: [.droplanePhone], isTargeted: nil) { providers in
                            Task {
                                var refs: [PhoneRef] = []
                                for p in providers { if let r = await p.phoneRef() { refs.append(r) } }
                                model.enqueueDownloads(refs, into: place.url)
                            }
                            return true
                        }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func upload(_ providers: [NSItemProvider], storage: UInt32, folder: UInt32, name: String) -> Bool {
        Task {
            var urls: [URL] = []
            for p in providers { if let u = await p.fileURL() { urls.append(u) } }
            model.enqueueUploads(urls, storage: storage, folder: folder, folderName: name)
        }
        return true
    }
}

extension NSItemProvider {
    func fileURL() async -> URL? {
        await withCheckedContinuation { c in _ = loadObject(ofClass: URL.self) { url, _ in c.resume(returning: url) } }
    }
    func phoneRef() async -> PhoneRef? {
        await withCheckedContinuation { c in
            loadDataRepresentation(forTypeIdentifier: UTType.droplanePhone.identifier) { data, _ in
                c.resume(returning: data.flatMap { try? JSONDecoder().decode(PhoneRef.self, from: $0) })
            }
        }
    }
}

/// Disconnects the phone, drawn like Finder's sidebar eject button.
struct EjectButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.eject() } label: {
            Image(systemName: "eject")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help("Disconnect the phone")
        .accessibilityLabel("Disconnect \(model.device?.displayName ?? "phone")")
    }
}

/// PrimeCam's mark: a white viewfinder gate with its red record dot.
struct PrimeCamLabel: View {
    static let red = Color(red: 0xE5 / 255, green: 0x23 / 255, blue: 0x3D / 255)

    var body: some View {
        Label {
            Text("PrimeCam").fontWeight(.semibold)
        } icon: {
            ZStack {
                Image(systemName: "viewfinder").foregroundStyle(Color.primary)
                Circle().fill(Self.red).frame(width: 5, height: 5)
            }
        }
    }
}

/// Shown under the file list while anything is copying, so progress is visible without opening Transfers.
struct CopyProgressBar: View {
    @Environment(AppModel.self) private var model
    let showTransfers: () -> Void

    var body: some View {
        let progress = model.progress
        HStack(spacing: 10) {
            Image(systemName: model.currentTransfer?.toPhone == true ? "arrow.up.circle" : "arrow.down.circle")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(progress.currentName.map { "Copying \($0)" } ?? "Copying…")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if progress.showsPosition {
                        Text("\(progress.position) of \(progress.itemCount)")
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if progress.isPreparing {
                    ProgressView().progressViewStyle(.linear)
                } else {
                    ProgressView(value: progress.fraction).progressViewStyle(.linear)
                }
                if progress.showsPerFileLine {
                    Text("\(bytes(progress.currentDone)) of \(bytes(progress.currentTotal)) this file")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(totalLine(progress))
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            .contentShape(Rectangle())
            .onTapGesture(perform: showTransfers)
            .help("Show Transfers")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(progress.currentName.map { "Copying \($0)" } ?? "Copying")
            .accessibilityValue(accessibilityValue(progress))
            .accessibilityHint("Show Transfers")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showTransfers() }
            Button { model.cancelAll() } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Stop all copies")
                .accessibilityLabel("Stop all copies")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
        .accessibilityElement(children: .contain)
    }

    private func bytes(_ n: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    private func totalLine(_ p: TransferProgress) -> String {
        guard !p.isPreparing else { return "Preparing…" }
        let amount = "\(bytes(p.overallDone)) of \(bytes(p.overallTotal))"
        return p.showsPosition ? "\(amount) total" : amount
    }

    private func accessibilityValue(_ p: TransferProgress) -> String {
        var parts: [String] = []
        if p.showsPosition { parts.append("File \(p.position) of \(p.itemCount)") }
        if p.isPreparing {
            parts.append("Preparing")
        } else {
            parts.append("\(p.percent) percent")
            if p.showsPerFileLine {
                parts.append("\(bytes(p.currentDone)) of \(bytes(p.currentTotal)) for this file")
            }
            let amount = "\(bytes(p.overallDone)) of \(bytes(p.overallTotal))"
            parts.append(p.showsPosition ? "\(amount) overall" : amount)
        }
        return parts.joined(separator: ", ")
    }
}

/// Shown in the list area when the active filter matches nothing in this folder.
struct FilterEmptyView: View {
    let browser: BrowserState
    let model: AppModel

    var body: some View {
        ContentUnavailableView {
            Label(browser.mediaFilter.emptyTitle, systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            Text("Nothing in this folder matches the current filter.")
        } actions: {
            Button("Show All") { browser.setFilter(.all, model: model) }
        }
    }
}

/// Fills the list while the first orientation checks run and no match is visible yet.
struct OrientationCheckingView: View {
    let browser: BrowserState

    var body: some View {
        ContentUnavailableView {
            Label("Checking videos", systemImage: "rectangle.stack")
        } description: {
            VStack(spacing: 8) {
                Text("Showing only \(browser.mediaFilter == .verticalVideos ? "vertical" : "horizontal") videos as their orientation is read from the phone.")
                ProgressView().controlSize(.small)
            }
        }
    }
}

/// The slim strip above the path bar that explains orientation checking and failures.
struct OrientationCheckBar: View {
    let browser: BrowserState
    let model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            if browser.isCheckingOrientation {
                ProgressView().controlSize(.small)
                Text("Checking orientation \(browser.orientationDone) of \(browser.orientationTotal)")
                if browser.orientationFailed > 0 {
                    Text("· \(browser.orientationFailed) could not be checked")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("\(browser.orientationFailed) \(browser.orientationFailed == 1 ? "video" : "videos") could not be checked")
                Spacer(minLength: 12)
                Button("Show All") { browser.setFilter(.all, model: model) }
                    .controlSize(.small)
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.bar)
    }
}

/// Finder's path bar and status bar in one strip.
struct PathBar: View {
    @Environment(AppModel.self) private var model
    let browser: BrowserState

    var body: some View {
        HStack(spacing: 4) {
            let items = browser.pathItems(model)
            ForEach(items.indices, id: \.self) { i in
                if i > 0 { Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(.tertiary) }
                Button { browser.go(items[i].location, model) } label: {
                    Label(items[i].name, systemImage: items[i].symbol).lineLimit(1)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 12)
            Text(browser.statusText(model)).foregroundStyle(.secondary).lineLimit(1)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }
}

struct EmptyDeviceView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let name = model.ejectedName {
            ContentUnavailableView {
                Label("\(name) is disconnected", systemImage: "eject.circle")
            } description: {
                Text("You can unplug the cable now.")
            } actions: {
                Button("Connect Again") { model.reconnect() }
            }
        } else {
            ContentUnavailableView {
                Label("Connect your Android phone", systemImage: "cable.connector")
            } description: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("1. Plug the phone into this Mac with a USB cable.")
                    Text("2. Unlock the phone.")
                    Text("3. Tap the USB notification and choose **File transfer**.")
                    Text("On Pixel phones it's called File transfer / Android Auto.")
                        .font(.callout).foregroundStyle(.tertiary)
                    if let hint = model.hint {
                        Label(hint, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .padding(.top, 6)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: 420)
            } actions: {
                VStack(spacing: 8) {
                    Text("Droplane opens your phone as soon as it's ready.").font(.callout).foregroundStyle(.secondary)
                    if model.importerInTheWay != nil {
                        Button("Connect Anyway") { model.connectAnyway() }
                    }
                    Button("Try the Demo Phone") { model.connectDemo() }
                }
            }
        }
    }
}

struct LockedView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        ContentUnavailableView {
            Label(model.device?.displayName ?? "Phone", systemImage: "lock.iphone")
        } description: {
            Text(model.hint ?? DeviceError.locked.errorDescription!)
        } actions: {
            Button("Refresh") { model.refreshStorages() }
        }
    }
}
