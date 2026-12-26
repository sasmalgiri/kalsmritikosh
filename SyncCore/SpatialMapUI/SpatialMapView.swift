//
//  SpatialMapView.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §3/§4.1/§5 — the SwiftUI shell around the 3D surface. The host supplies its words
//  (localised by the host), an authorised snapshot, the view state it keeps for this window (in memory), optionally the
//  permitted trace of a record, what to do with an intent (select, trace, inspect a source, clear), and its existing map
//  or list as the fallback: if the device, shader library or pipeline cannot be made, the fallback is shown with a brief
//  explanation and a Retry action, never a blank.
//
//  Stage 3 (interaction): one gesture state machine for every pointer and touch (SpatialGesture.swift); taps resolved by
//  the depth-tested pick patch, label taps first, an accessible candidate list when ambiguous; selection leaves the
//  camera where it is; Focus / Back / Fit with 675 ms smoothstep travel; Isolate trace (prior view saved, only the
//  permitted trace shown, the active scope stated, restored in one action); depth slider 0–165 % and labels toggle;
//  optional auto-orbit stopping on input, navigation, loss of focus and backgrounding; Reduce Motion lands every move at
//  once and turns off the sweep and auto-orbit; the opening sweep plays once, as a first-use preview. Keyboard (only
//  while the map has focus): arrows orbit, + / − zoom, ] / [ next and previous record or connection, L the selected
//  record's connections in turn, F Focus, H Fit, B Back, T trace, O or Return open the source, Escape cancels. The
//  equivalent list (SpatialMapList) shows the same selection, direction, evidence, status, scope and actions, and is
//  what VoiceOver reads for the surface.
//
//  Owner 2026-12-17 (3D editing): a record or connection's MENU opens on a secondary click (right or Control-click), a
//  press held in place and let go, or M (keyboard) — Focus, Trace and Open source from the shell, then the host's own
//  entries (`menuItems`). With `arranging` on, a held record can be CARRIED: a marker follows the pointer, saying "Move
//  here" or "Link to …" for the record under it; letting go sends `.move` (its own depth lane) or `.link`. The host
//  decides and writes through its audited paths; the shell never changes the case.
//
//  The scene is laid out off the main actor; a result whose request no longer matches (another scope, filter, width
//  class or depth) is dropped. On a case switch or loss of authorisation (another case or permission epoch, or no
//  snapshot) the frame, labels, pick table, candidates and the isolated trace are cleared at once.
//

import SwiftUI
import simd

/// How the shell dresses the scene: `.standard` (Mac: a command strip below the scene, a View options popover with depth,
/// labels, high detail, rotation and the how-to, and the selection card or — in a full window at least 940 points wide —
/// a side inspector) or `.touch` (iPhone and iPad: Back, Fit and a compact View menu grouped with 44-point targets; the
/// host shows the selection in its own bottom panel or inspector). Case map UI 2026-12-20: the trace scope and the subset
/// line sit in bars above the scene, never over it.
public enum SpatialMapChrome: Sendable, Equatable {
    case standard, touch
    /// The depth choices of the touch View menu (0–165 %).
    public static let depthStops: [Double] = [0, 0.5, 1, 1.65]
}

/// What a host's own panel asks the scene to do (the scene owns the camera, the trace and the scene centres).
public enum SpatialMapCommand: Hashable, Sendable {
    case focus(SpatialID), trace(SpatialID), restore, fit, back
}

public struct SpatialMapView<Fallback: View>: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot?
    @Binding var state: SpatialViewState
    let trace: ((SpatialID) -> Set<SpatialID>)?
    let onIntent: (SpatialIntent) -> Void
    let fallback: Fallback
    var chrome: SpatialMapChrome = .standard
    @Binding var command: SpatialMapCommand?
    /// The host's menu entries for a record or connection (nil: the shell's own Focus, Trace and Open source only).
    let menuItems: ((SpatialID) -> [SpatialMenuItem])?
    /// Whether a held record may be carried (moved or dropped on another to link). Off: holding only opens the menu.
    let arranging: Bool
    /// The map owns a whole window (the Mac full-screen window): at `inspectorMinWidth` points or more the selected item
    /// is shown in a side inspector instead of a card over the scene. Inside the case window the host owns its own
    /// details column, so this stays false there.
    let fullWindow: Bool
    /// The host shows the selected item in its own details column (the Mac case window): the shell draws no second
    /// selection card over the scene (case map UI 2026-12-20: no duplicate cards); Focus and Trace stay in the strip,
    /// the record menu and the keys.
    let hostShowsSelection: Bool

    @State private var failure: SpatialRenderFailure?
    @State private var attempt = 0
    @State private var scene: SpatialScene?
    @State private var generation = 0
    @State private var machine = SpatialGestureMachine()
    @State private var candidates: [SpatialID] = []
    @State private var candidatePoint = CGPoint.zero
    @State private var size = CGSize.zero
    @State private var showList = false
    @State private var link = SpatialSurfaceLink()
    @State private var labelCache = SpatialLabelCache()
    @State private var lastTick = 0.0
    /// Stage 7 (performance): at most `limit` records are drawn, around `subsetFocus` (SpatialMapBudget); the List keeps
    /// every record. Show more raises the limit; a record chosen outside the drawn subset becomes its new centre.
    @State private var limit = SpatialMapBudget.initialLimit
    @State private var subsetFocus: SpatialID?
    @State private var budgetCache = SpatialBudgetCache()
    /// Counts the scope clears (another case, a changed read scope, no snapshot). Part of the scene request, so a clear
    /// always asks for the layout again: the update that brings a new scope starts its build BEFORE the scope-change
    /// handler runs, and that handler's generation bump would otherwise drop the finished build with nothing to follow it
    /// (found on screen 2026-12-16: documents added while 3D Orbit was open left the stage empty until the depth changed).
    @State private var clearEpoch = 0
    /// The record or connection whose menu is open, and where.
    @State private var menuTarget: SpatialID?
    @State private var menuPoint = CGPoint.zero
    /// The record being held or carried.
    @State private var carry: SpatialCarry?
    @FocusState private var focused: Bool
    @AppStorage(SpatialMapFeature.previewShownKey) private var previewShown = false
    /// The high-detail path (owner 2026-12-17; off by default until the device rows are measured).
    @AppStorage(SpatialMapFeature.enhancedKey) private var enhanced = SpatialMapFeature.defaultEnhanced
    /// Counts taps, so a slow pick answer for an earlier tap is dropped.
    @State private var tapGeneration = 0
    /// The View options popover (case map UI 2026-12-20): depth, labels, high detail, rotation, zoom and the how-to with
    /// the keys (it merges the earlier "?" popover).
    @State private var showSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Owner 2026-12-18: the 3D map follows the app's Light/Dark appearance.
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.controlActiveState) private var controlActive
    #endif

    public init(strings: SpatialMapStrings, snapshot: SpatialSnapshot?, state: Binding<SpatialViewState>,
                trace: ((SpatialID) -> Set<SpatialID>)? = nil, chrome: SpatialMapChrome = .standard,
                command: Binding<SpatialMapCommand?> = .constant(nil), menuItems: ((SpatialID) -> [SpatialMenuItem])? = nil,
                arranging: Bool = false, fullWindow: Bool = false, hostShowsSelection: Bool = false, onIntent: @escaping (SpatialIntent) -> Void,
                @ViewBuilder fallback: () -> Fallback) {
        self.strings = strings; self.snapshot = snapshot; self._state = state; self.trace = trace
        self.chrome = chrome; self._command = command; self.menuItems = menuItems; self.arranging = arranging
        self.fullWindow = fullWindow; self.hostShowsSelection = hostShowsSelection
        self.onIntent = onIntent; self.fallback = fallback()
    }

    /// What may be shown: the host's snapshot, or only the isolated trace's permitted records within it (the List).
    var visible: SpatialSnapshot? {
        guard let snapshot else { return nil }
        guard let iso = state.isolation else { return snapshot }
        return snapshot.restricted(to: iso.ids)
    }

    /// What is drawn: `visible`, as a focused subset when it is over the budget (SpatialMapBudget).
    var budgeted: SpatialMapBudget.Shown? {
        guard let v = visible else { return nil }
        let key = SpatialBudgetCache.Key(scope: v.scope, nodes: v.nodes.count, links: v.links.count, selected: v.selected,
                                         focus: subsetFocus, limit: limit, isolated: state.isolation?.root)
        return budgetCache.value(key) { SpatialMapBudget.shown(v, focus: subsetFocus, limit: limit) }
    }

    var shown: SpatialSnapshot? { budgeted?.snapshot }

    struct SceneRequest: Equatable {
        let snapshot: SpatialSnapshot?
        let compact: Bool
        let spread: Double
        let clearEpoch: Int
        let enhanced: Bool
        let appearance: SpatialAppearance
    }

    private var appearance: SpatialAppearance { colorScheme == .dark ? .dark : .light }

    public var body: some View {
        switch SpatialMapPresentation.of(failure: failure, showList: showList) {
        case .fallbackWithRetry:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(strings.unavailable).font(.callout).foregroundStyle(.secondary)
                    Button(strings.retry) { failure = nil; attempt += 1 }
                }
                .padding(.horizontal, 10).padding(.top, 6)
                fallback
            }
        case .list:
            VStack(spacing: 0) {
                listBar
                SpatialMapList(strings: strings, snapshot: visible, scopeLine: scopeLine, onIntent: intent, onFocus: nil, menuItems: menuItems)
            }
        case .stage:
            framedStage
        }
    }

    /// The width from which a full-window map shows the selection in a side inspector.
    static var inspectorMinWidth: Double { 940 }

    /// Whether the selected item is shown beside the scene (Mac full window, at least 940 points wide).
    static func showsInspectorBeside(fullWindow: Bool, width: Double, chrome: SpatialMapChrome) -> Bool {
        fullWindow && chrome == .standard && width >= inspectorMinWidth
    }

    /// The scene with its bars: the trace scope and the subset line above it, the Mac command strip below it, and the side
    /// inspector beside it. The 3D surface keeps one structural place as these appear and go (no rebuilt Metal view).
    private var framedStage: some View {
        GeometryReader { outer in
            let beside = Self.showsInspectorBeside(fullWindow: fullWindow, width: Double(outer.size.width), chrome: chrome)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    if let line = scopeLine { scopeBar(line) }
                    if let b = budgeted, b.isPartial { subsetBanner(b) }
                    stage(beside: beside)
                    if chrome == .standard {
                        controls
                            .padding(.vertical, 6).padding(.horizontal, 8)
                            .frame(maxWidth: .infinity)
                            .background(.bar)
                    }
                }
                if beside, let s = shown, let sel = s.selected {
                    Divider()
                    ScrollView { selectionPanel(s, sel).padding(16) }
                        .frame(width: 320)
                        .background(.regularMaterial)
                        .accessibilityIdentifier("map3d.inspector")
                }
            }
        }
    }

    /// The active trace scope with Show all, in a bar above the scene.
    private func scopeBar(_ line: String) -> some View {
        HStack(spacing: 10) {
            Label(line, systemImage: "scope").font(.callout.weight(.semibold))
                .lineLimit(2).help(line)
            Spacer(minLength: 0)
            Button(strings.showAll) { restore() }.buttonStyle(.borderedProminent)
                .frame(minHeight: chrome == .touch ? 44 : 28)
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private func selectionPanel(_ s: SpatialSnapshot, _ id: SpatialID) -> some View {
        SpatialSelectionCard(strings: strings, snapshot: s, id: id, isolated: state.isolation != nil,
                             focus: { focus(id) }, trace: { isolate(id) }, openSource: { openSource() })
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stage(beside: Bool) -> some View {
        GeometryReader { geo in
            let compact = geo.size.width < 620
            let request = SceneRequest(snapshot: shown, compact: compact, spread: state.camera.spread, clearEpoch: clearEpoch,
                                       enhanced: enhanced, appearance: appearance)
            ZStack(alignment: .topLeading) {
                // The drawing alone is the accessibility element whose children are the record rows (synthetic children
                // replace an element's real ones): the controls below stay real, reachable elements with the frames they
                // are drawn at. Stage 7 on-screen walk, 2026-12-16: with the rows on the whole stage, the Depth slider,
                // Labels, Auto orbit, Fit, zoom and List were absent from the accessibility tree and the stage's frame
                // was reported as the slider's.
                ZStack(alignment: .topLeading) {
                    OrbitSurface(content: OrbitSurfaceContent(scene: scene, camera: state.camera, focus: shown?.selected,
                                                              moving: state.isMoving || machine.isDragging,
                                                              appearance: appearance), link: link,
                                 onFailure: { f in failure = f }, onEvent: { e in handle(e) })
                        .id(attempt)
                    SpatialOverlay(scene: scene, camera: state.camera, selected: shown?.selected, showLabels: state.showLabels,
                                   cache: labelCache, compassDrop: chrome == .touch ? Self.touchCompassDrop : 0)
                        .allowsHitTesting(false)
                    if let c = carry, c.moved { carryMarker(c) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(strings.surfaceLabel)
                .accessibilityValue(scopeLine ?? "")
                .accessibilityChildren { SpatialMapList.accessibilityRows(strings: strings, snapshot: visible, onIntent: intent, onFocus: focus,
                                                                          menuItems: menuItems) }
                // Owner 2026-12-18: the stage follows the app's appearance, so its controls, cards and menus do too (the
                // earlier fix forced them dark over an always-dark stage).
                overlays(beside: beside)
                if let id = menuTarget, let s = shown, s.node(id) != nil || s.link(id) != nil { recordMenu(id, in: s) }
            }
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in arrow(press.key) }
            .onKeyPress(characters: .init(charactersIn: "+=-[]lfhbtom"), phases: .down) { press in key(press.characters) }
            .onKeyPress(.return) { openSource(); return .handled }
            .onKeyPress(.escape) { escape() }
            .onAppear { size = geo.size; state.reduceMotion = reduceMotion; if subsetFocus == nil { subsetFocus = visible?.selected } }
            .onChange(of: geo.size) { _, s in size = s }
            .task(id: request) { await build(request) }
            .task(id: state.isMoving) { await runClock() }
            .onChange(of: reduceMotion) { _, r in state.reduceMotion = r }
            .onChange(of: snapshot?.scope) { old, new in scopeChanged(old, new) }
            .onChange(of: visible?.selected) { _, sel in recentre(sel) }
            .onChange(of: command) { _, c in perform(c) }
            .onChange(of: scenePhase) { _, p in if p != .active { state.setAutoOrbit(false) } }
            #if os(macOS)
            .onChange(of: controlActive) { _, a in if a == .inactive { state.setAutoOrbit(false) } }
            #endif
            .onDisappear { state.setAutoOrbit(false); state.takeControl() }
        }
    }

    // MARK: Overlays: scope, controls, selected item, candidates

    /// One material per control group (case map UI 2026-12-20): Liquid Glass where the system has it, the regular
    /// material before it, and an opaque background with an edge under Reduce Transparency. Controls keep their own hit
    /// areas and accessibility labels.
    @ViewBuilder private func controlGroup<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if reduceTransparency {
            content()
                .background(.background, in: Capsule())
                .overlay(Capsule().stroke(.secondary.opacity(0.4), lineWidth: 1).allowsHitTesting(false))
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, iOS 26.0, *) {
                content().glassEffect(.regular, in: Capsule())
            } else {
                content().background(.regularMaterial, in: Capsule())
            }
            #else
            content().background(.regularMaterial, in: Capsule())
            #endif
        }
    }

    /// iPhone and iPad: Back, Fit and the View menu in one group at the top right (44-point targets; the compass sits
    /// below it). Mac: the selected item's card at the bottom left, unless the side inspector shows it. The selected item
    /// on touch is shown by the host (bottom panel or inspector), so nothing covers the scene's lower part there.
    @ViewBuilder private func overlays(beside: Bool) -> some View {
        if chrome == .touch {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                controlGroup {
                    HStack(spacing: 0) {
                        touchButton("arrow.uturn.backward", strings.back) { state.goBack(now: Self.now()) }.disabled(!state.canGoBack)
                        touchButton("viewfinder", strings.fit) { state.fit(now: Self.now()) }
                        viewMenu
                    }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 4)
                }
            }
            .padding(8)
        } else if !beside, !hostShowsSelection, let s = shown, let sel = s.selected {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                // Its own height when it fits (the scene stays reachable around it); scrolls when it does not.
                ViewThatFits(in: .vertical) {
                    selectionPanel(s, sel)
                    ScrollView { selectionPanel(s, sel) }
                }
                .frame(maxWidth: 360, maxHeight: max(88, min(260, size.height * 0.5)), alignment: .bottomLeading)
            }
            .padding(10)
        }
        if !candidates.isEmpty, let s = shown {
            SpatialCandidateList(strings: strings, snapshot: s, ids: candidates,
                                 choose: { id in candidates = []; select(id) }, cancel: { candidates = [] })
                .frame(width: min(300, max(200, size.width - 16)))
                .offset(x: min(max(8, candidatePoint.x - 150), max(8, size.width - 308)), y: min(max(8, candidatePoint.y + 12), max(8, size.height - 220)))
        }
    }

    private var viewMenu: some View {
        Menu {
            Button(strings.zoomIn) { state.zoom(closer: true) }
            Button(strings.zoomOut) { state.zoom(closer: false) }
            Toggle(strings.labels, isOn: $state.showLabels)
            Toggle(isOn: $enhanced) { Label(strings.highDetail, systemImage: "sparkles") }
                .accessibilityIdentifier("map3d.highDetail")
            Picker(strings.depth, selection: Binding(get: { Self.depthStop(state.camera.spread) }, set: { state.setSpread($0) })) {
                ForEach(Self.depthStops, id: \.self) { v in Text("\(Int((v * 100).rounded())) %").tag(v) }
            }
            if !reduceMotion {
                Button(state.autoOrbit ? strings.pauseOrbit : strings.autoOrbit) { state.setAutoOrbit(!state.autoOrbit) }
            }
            Button(strings.list) { showList = true }
        } label: {
            Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(strings.viewMenu ?? strings.view3D)
    }

    /// The depth choices of the touch View menu (0–165 %).
    /// The compass below the touch chrome's 44-point button row (8-point padding each side) with an 8-point gap.
    static var touchCompassDrop: Double { 68 }

    static var depthStops: [Double] { SpatialMapChrome.depthStops }
    static func depthStop(_ v: Double) -> Double { depthStops.min { abs($0 - v) < abs($1 - v) } ?? 1 }

    private func touchButton(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel(title)
    }

    /// A host panel's request, performed once.
    private func perform(_ c: SpatialMapCommand?) {
        guard let c else { return }
        command = nil
        switch c {
        case .focus(let id): focus(id)
        case .trace(let id): isolate(id)
        case .restore: restore()
        case .fit: state.fit(now: Self.now())
        case .back: state.goBack(now: Self.now())
        }
    }

    /// Mac: the command strip below the scene (case map UI 2026-12-20) — Back, Fit, Focus | Zoom out, Zoom in | List,
    /// View options. Zoom drops out first when the strip is narrow (it stays in View options and on + / −).
    private var controls: some View {
        controlGroup {
            ViewThatFits(in: .horizontal) {
                commandStrip(zoom: true).fixedSize(horizontal: true, vertical: false)
                commandStrip(zoom: false)
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func commandStrip(zoom: Bool) -> some View {
        HStack(spacing: 3) {
            iconButton("arrow.uturn.backward", strings.back) { state.goBack(now: Self.now()) }.disabled(!state.canGoBack)
            iconButton("viewfinder", strings.fit) { state.fit(now: Self.now()) }
            iconButton("scope", strings.focus) { if let id = shown?.selected { focus(id) } }.disabled(shown?.selected == nil)
            // Trace the selected item (Show all when a trace is shown): with the card gone in the case window, the strip
            // keeps the action one click away (T on the keyboard, Trace in the record menu).
            iconButton("point.3.connected.trianglepath.dotted", state.isolation == nil ? strings.trace : strings.showAll) {
                if state.isolation != nil { restore() } else if let id = shown?.selected { isolate(id) }
            }
            .disabled(state.isolation == nil && shown?.selected == nil)
            if zoom {
                Divider().frame(height: 16).padding(.horizontal, 4)
                iconButton("minus.magnifyingglass", strings.zoomOut) { state.zoom(closer: false) }
                iconButton("plus.magnifyingglass", strings.zoomIn) { state.zoom(closer: true) }
            }
            Divider().frame(height: 16).padding(.horizontal, 4)
            iconButton("list.bullet", strings.list) { showList = true }
            iconButton("slider.horizontal.3", strings.viewMenu ?? strings.view3D) { showSettings.toggle() }
                .accessibilityIdentifier("map3d.settings")
                .popover(isPresented: $showSettings, arrowEdge: .top) { displaySettings }
        }
        .buttonStyle(.borderless)
    }

    /// View options: depth, labels, high detail, rotation and zoom, then how to move around, the record menu and the keys
    /// (the earlier "?" popover). Nothing here changes the case.
    private var displaySettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(strings.depth).font(.headline)
                    Spacer()
                    Text("\(Int((state.camera.spread * 100).rounded())) %").monospacedDigit()
                }
                Slider(value: Binding(get: { state.camera.spread }, set: { state.setSpread($0) }), in: SpatialViewState.spreadRange)
                    .accessibilityLabel(strings.depth)
                    .accessibilityValue(Text("\(Int((state.camera.spread * 100).rounded())) %"))
                Text(strings.depthNote).foregroundStyle(.secondary)
                Toggle(strings.labels, isOn: $state.showLabels)
                Toggle(isOn: $enhanced) { Label(strings.highDetail, systemImage: "sparkles") }
                    .help(strings.highDetailHelp)
                    .accessibilityIdentifier("map3d.highDetail")
                HStack(spacing: 8) {
                    if !reduceMotion {
                        Button(state.autoOrbit ? strings.pauseOrbit : strings.autoOrbit) { state.setAutoOrbit(!state.autoOrbit) }
                    }
                    Spacer(minLength: 0)
                    iconButton("minus.magnifyingglass", strings.zoomOut) { state.zoom(closer: false) }.buttonStyle(.borderless)
                    iconButton("plus.magnifyingglass", strings.zoomIn) { state.zoom(closer: true) }.buttonStyle(.borderless)
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([strings.hint, menuItems == nil ? nil : strings.arrange.hint, strings.keyboardHelp].compactMap { $0 },
                            id: \.self) { line in
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("map3d.howTo")
            }
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
        .frame(width: 320, height: 380)
    }

    private var listBar: some View {
        HStack {
            Button(strings.view3D) { showList = false }
            Spacer()
        }
        .padding(8)
    }

    private func iconButton(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 32, height: 30).contentShape(Rectangle()) }
            .help(title)
            .accessibilityLabel(title)
    }

    /// A focused subset is drawn: the counts, Show more (the next step) and the List (every record).
    private func subsetBanner(_ b: SpatialMapBudget.Shown) -> some View {
        // In a bar above the scene (case map UI 2026-12-20); the line wraps rather than pushing its actions off.
        HStack(spacing: 8) {
            Label(strings.subsetScope(b.snapshot.nodes.count, b.totalNodes, b.snapshot.links.count, b.totalLinks),
                  systemImage: "circle.grid.3x3").font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(strings.showMore) { limit += SpatialMapBudget.step }.frame(minHeight: chrome == .touch ? 44 : nil)
            Button(strings.list) { showList = true }.frame(minHeight: chrome == .touch ? 44 : nil)
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    /// A record selected outside the drawn subset (from the List, a host panel or VoiceOver) becomes the subset's centre.
    private func recentre(_ sel: SpatialID?) {
        guard let sel, let b = budgeted, b.isPartial else { return }
        if b.snapshot.node(sel) == nil && b.snapshot.link(sel) == nil { subsetFocus = sel }
    }

    /// The active scope while a trace is isolated (nil: the full map).
    var scopeLine: String? {
        guard let iso = state.isolation, let s = visible else { return nil }
        let title = snapshot?.node(iso.root)?.title ?? snapshot?.link(iso.root)?.relation ?? ""
        return strings.traceScope(title, s.nodes.count, s.links.count)
    }

    // MARK: Input

    static func now() -> Double { ProcessInfo.processInfo.systemUptime }

    private func viewport() -> SpatialViewport { SpatialViewport(width: Double(size.width), height: Double(size.height)) }

    private func handle(_ e: SpatialGestureEvent) {
        for a in machine.handle(e) {
            switch a {
            case .began: focused = true; candidates = []; menuTarget = nil; state.apply(a, viewport: viewport())
            case .tap(let x, let y): tap(x, y)
            case .hold(let x, let y): pickUp(x, y)
            case .carry(let x, let y): carryTo(x, y)
            case .release(let x, let y, let moved): release(x, y, moved: moved)
            case .context(let x, let y): context(x, y)
            case .carryCancelled: carry = nil
            default: state.apply(a, viewport: viewport())
            }
        }
    }

    private func tap(_ x: Double, _ y: Double) {
        tapGeneration += 1
        let mine = tapGeneration
        Task { @MainActor in
            let outcome = await pickAsync(x, y)
            // Stale guard: a later tap (or a cleared scene) supersedes this answer.
            guard mine == tapGeneration else { return }
            switch outcome {
            case .nothing: break
            case .hit(let id): select(id)
            case .choose(let ids): candidates = ids; candidatePoint = CGPoint(x: x, y: y)
            }
        }
    }

    /// A tap's pick without blocking the main thread (owner 2026-12-17, §5 picking): the label first, then the patch; the
    /// surface drops a patch whose scene or camera changed before the GPU answered, and the scene is checked again here.
    private func pickAsync(_ x: Double, _ y: Double) async -> SpatialPickOutcome {
        guard let scene else { return .nothing }
        let hits = labelCache.hits(identity: scene.identity, camera: state.camera)
        if let id = SpatialPicking.label(at: x, y, in: hits) { return .hit(id) }
        guard let patch = await link.pickPatchAsync(at: CGPoint(x: x, y: y)), let now = self.scene else { return .nothing }
        return SpatialPicking.resolve(patch, sceneGeneration: now.generation, sceneIdentity: now.identity, idForPick: now.id(forPick:))
    }

    /// What is drawn at a point: a label first, then the depth-tested pick patch of the frame on screen.
    private func pick(_ x: Double, _ y: Double) -> SpatialPickOutcome {
        guard let scene else { return .nothing }
        let hits = labelCache.hits(identity: scene.identity, camera: state.camera)
        if let id = SpatialPicking.label(at: x, y, in: hits) { return .hit(id) }
        guard let patch = link.pickPatch(at: CGPoint(x: x, y: y)) else { return .nothing }
        return SpatialPicking.resolve(patch, sceneGeneration: scene.generation, sceneIdentity: scene.identity, idForPick: scene.id(forPick:))
    }

    /// One item at a point for a hold or a menu: the hit, or the first of several (the menu names it).
    private func item(at x: Double, _ y: Double) -> SpatialID? {
        switch pick(x, y) {
        case .nothing: return nil
        case .hit(let id): return id
        case .choose(let ids): return ids.first
        }
    }

    // MARK: Menu and carrying (owner 2026-12-17)

    /// A press held in place picks up the record (or connection) under it and selects it; a connection is never carried.
    private func pickUp(_ x: Double, _ y: Double) {
        guard let id = item(at: x, y), let s = shown else { return }
        select(id)
        let start = scene?.centres[id].flatMap { state.camera.project($0, in: viewport()) }.map { CGPoint(x: $0.x, y: $0.y) }
        carry = SpatialCarry(id: id, title: s.node(id)?.title ?? s.link(id)?.relation ?? "", isRecord: s.node(id) != nil,
                             start: start ?? CGPoint(x: x, y: y), point: CGPoint(x: x, y: y))
    }

    private func carryTo(_ x: Double, _ y: Double) {
        guard var c = carry, arranging, c.isRecord, let scene else { return }
        c.moved = true
        c.point = CGPoint(x: x, y: y)
        let radii = Dictionary(uniqueKeysWithValues: (shown?.nodes ?? []).map { ($0.id, $0.radius) })
        c.target = SpatialArrange.dropTarget(x: x, y: y, carried: c.id, centres: scene.centres, radii: radii,
                                             camera: state.camera, in: viewport())
        c.targetTitle = c.target.flatMap { shown?.node($0)?.title }
        carry = c
    }

    /// Let go: in place, the menu; carried onto a record, the link editor; carried elsewhere, a move on its own depth lane.
    private func release(_ x: Double, _ y: Double, moved: Bool) {
        guard let c = carry else { return }
        carry = nil
        guard moved else { openMenu(c.id, at: CGPoint(x: x, y: y)); return }
        guard arranging, c.isRecord, let n = shown?.node(c.id) else { return }
        if let t = c.target {
            onIntent(.link(from: c.id, to: t))
        } else if let p = SpatialArrange.placement(dropAt: x, y, depth: n.placement.depth, spread: state.camera.spread,
                                                   camera: state.camera, in: viewport()) {
            onIntent(.move(c.id, to: p))
        }
    }

    /// A secondary click: select what is there and open its menu.
    private func context(_ x: Double, _ y: Double) {
        guard let id = item(at: x, y) else { return }
        select(id)
        openMenu(id, at: CGPoint(x: x, y: y))
    }

    private func openMenu(_ id: SpatialID, at p: CGPoint) {
        candidates = []
        menuTarget = id
        menuPoint = p
    }

    /// The menu: the shell's Focus, Trace and Open source, then the host's entries.
    private func recordMenu(_ id: SpatialID, in s: SpatialSnapshot) -> some View {
        let source = s.node(id)?.origins.first ?? s.link(id)?.basis.first
        let host = menuItems?(id) ?? []
        let rowHeight: CGFloat = chrome == .touch ? 44 : 26
        let width: CGFloat = 260
        let height = CGFloat(3 + host.count) * rowHeight + 60
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(s.node(id)?.title ?? s.link(id)?.relation ?? strings.arrange.menu).font(.headline).lineLimit(2)
                    .accessibilityIdentifier("map3d.menu.title")
                Spacer(minLength: 4)
                Button { menuTarget = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(minWidth: chrome == .touch ? 44 : 22, minHeight: chrome == .touch ? 44 : 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(strings.arrange.close).accessibilityIdentifier("map3d.menu.close")
            }
            .padding(.bottom, 4)
            menuRow(SpatialMenuItem(id: "shell.focus", title: strings.focus, systemImage: "scope")) { focus(id) }
            menuRow(SpatialMenuItem(id: "shell.trace", title: strings.trace, systemImage: "point.3.connected.trianglepath.dotted")) { isolate(id) }
            menuRow(SpatialMenuItem(id: "shell.openSource", title: strings.openSource, systemImage: "doc.text.magnifyingglass",
                                    enabled: source != nil)) { if let source { onIntent(.inspectSource(source)) } }
            if !host.isEmpty { Divider().padding(.vertical, 2) }
            ForEach(host) { item in menuRow(item) { onIntent(.menu(id, item: item.id)) } }
        }
        .padding(10)
        .frame(width: width, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(radius: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(strings.arrange.menu)
        .accessibilityIdentifier("map3d.menu")
        .offset(menuOrigin(id, width: width, height: height))
    }

    /// Where the menu opens: beside the point, kept on screen and off the record's own label (iPhone walk 2026-12-17: the
    /// open menu covered the label it was about).
    private func menuOrigin(_ id: SpatialID, width: CGFloat, height: CGFloat) -> CGSize {
        let avoid: CGRect? = scene.flatMap { sc in
            labelCache.hits(identity: sc.identity, camera: state.camera).first { $0.id == id }
                .map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height) }
        }
        let o = Self.menuOrigin(point: menuPoint, menu: CGSize(width: width, height: height), in: size, avoiding: avoid)
        return CGSize(width: o.x, height: o.y)
    }

    /// Pure placement: beside `point`, clamped 8 points inside `area`; if that covers `avoiding`, below it, else above it,
    /// else beside it (right, then left) — the first that fits without covering it; the clamped spot when none does.
    static func menuOrigin(point: CGPoint, menu: CGSize, in area: CGSize, avoiding label: CGRect?) -> CGPoint {
        func clamp(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(8, p.x), max(8, area.width - menu.width - 8)), y: min(max(8, p.y), max(8, area.height - menu.height - 8)))
        }
        let first = clamp(CGPoint(x: point.x + 8, y: point.y + 8))
        guard let label, CGRect(origin: first, size: menu).intersects(label) else { return first }
        let candidates = [CGPoint(x: first.x, y: label.maxY + 8), CGPoint(x: first.x, y: label.minY - menu.height - 8),
                          CGPoint(x: label.maxX + 8, y: first.y), CGPoint(x: label.minX - menu.width - 8, y: first.y)]
        for c in candidates {
            let r = CGRect(origin: c, size: menu)
            if r.minX >= 8, r.minY >= 8, r.maxX <= area.width - 8, r.maxY <= area.height - 8, !r.intersects(label) { return c }
        }
        return first
    }

    private func menuRow(_ item: SpatialMenuItem, _ action: @escaping () -> Void) -> some View {
        Button {
            menuTarget = nil
            action()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Label(item.title, systemImage: item.systemImage)
                if let note = item.note { Text(note).font(.caption2).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, minHeight: chrome == .touch ? 44 : 24, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.enabled)
        .accessibilityIdentifier("map3d.menu." + item.id)
    }

    /// The carried record's marker: a dashed line from where it was, a ring at the pointer and what letting go will do.
    private func carryMarker(_ c: SpatialCarry) -> some View {
        let words = c.targetTitle.map(strings.arrange.linkTo) ?? strings.arrange.moveHere
        return ZStack(alignment: .topLeading) {
            Path { p in p.move(to: c.start); p.addLine(to: c.point) }
                .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            Circle()
                .strokeBorder(c.target == nil ? Color.white : Color.orange, lineWidth: 3)
                .frame(width: 34, height: 34)
                .position(c.point)
            Text(c.title + " — " + words)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 5))
                .position(x: c.point.x, y: max(12, c.point.y - 30))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func intent(_ i: SpatialIntent) {
        switch i {
        case .trace(let id): isolate(id)
        case .restorePreviousView: restore()
        default: onIntent(i)
        }
    }

    /// Selection leaves the camera where it is.
    private func select(_ id: SpatialID) { onIntent(.select(id)) }

    private func focus(_ id: SpatialID) {
        guard let scene, let c = SpatialNavigation.centre(of: id, in: (scene.centres, scene.curves)) else { return }
        state.focus(on: c, now: Self.now())
    }

    private func isolate(_ id: SpatialID) {
        guard let snapshot else { return }
        let permitted = Set(snapshot.nodes.map(\.id))
        var ids = (trace?(id) ?? SpatialNavigation.neighbourhood(of: id, in: snapshot)).intersection(permitted)
        if let l = snapshot.link(id) { ids.formUnion([l.from, l.to]) }
        guard !ids.isEmpty else { return }
        state.isolate(root: id, ids: ids, now: Self.now())
        onIntent(.trace(id))
    }

    private func restore() {
        state.restore(now: Self.now())
        onIntent(.restorePreviousView)
    }

    private func openSource() {
        guard let s = shown, let id = s.selected else { return }
        let key = s.node(id)?.origins.first ?? s.link(id)?.basis.first
        if let key { onIntent(.inspectSource(key)) }
    }

    private func arrow(_ k: KeyEquivalent) -> KeyPress.Result {
        let now = Self.now()
        switch k {
        case .leftArrow: state.step(yawSteps: -1, tiltSteps: 0, now: now)
        case .rightArrow: state.step(yawSteps: 1, tiltSteps: 0, now: now)
        case .upArrow: state.step(yawSteps: 0, tiltSteps: 1, now: now)
        case .downArrow: state.step(yawSteps: 0, tiltSteps: -1, now: now)
        default: return .ignored
        }
        return .handled
    }

    private func key(_ c: String) -> KeyPress.Result {
        guard let s = shown else { return .ignored }
        switch c {
        case "+", "=": state.zoom(closer: true)
        case "-": state.zoom(closer: false)
        case "]": SpatialNavigation.step(from: s.selected, by: 1, in: s).map(select)
        case "[": SpatialNavigation.step(from: s.selected, by: -1, in: s).map(select)
        case "l": cycleLinks(s)
        case "f": if let id = s.selected { focus(id) }
        case "h": state.fit(now: Self.now())
        case "b": state.goBack(now: Self.now())
        case "t": if state.isolation != nil { restore() } else if let id = s.selected { isolate(id) }
        case "o": openSource()
        case "m": if let id = s.selected { openMenu(id, at: CGPoint(x: size.width / 2 - 130, y: size.height / 3)) }
        default: return .ignored
        }
        return .handled
    }

    /// L: from a record, its connections in turn; from a connection, its next sibling connection of the same record.
    private func cycleLinks(_ s: SpatialSnapshot) {
        guard let sel = s.selected else { return }
        if s.node(sel) != nil {
            if let first = SpatialNavigation.related(to: sel, in: s).first { select(first) }
            return
        }
        guard let l = s.link(sel) else { return }
        let siblings = SpatialNavigation.related(to: l.from, in: s)
        guard let i = siblings.firstIndex(of: sel) else { return }
        select(siblings[(i + 1) % siblings.count])
    }

    private func escape() -> KeyPress.Result {
        if carry != nil { carry = nil; machine = SpatialGestureMachine(); return .handled }
        if menuTarget != nil { menuTarget = nil; return .handled }
        if !candidates.isEmpty { candidates = []; return .handled }
        if state.isolation != nil { restore(); return .handled }
        if shown?.selected != nil { onIntent(.clearSelection); return .handled }
        return .ignored
    }

    // MARK: Scene and clock

    /// Laid out off the main actor; dropped if the request changed meanwhile (scope, filters, width class, depth).
    private func build(_ request: SceneRequest) async {
        guard let snap = request.snapshot else { scene = nil; labelCache.clear(); return }
        generation = SpatialSceneCounter.nextGeneration()
        let g = generation
        let built = await Task.detached(priority: .userInitiated) {
            SpatialScene.build(snap, compact: request.compact, spread: request.spread, generation: g,
                               studio: request.enhanced ? SpatialStudioLibrary.bundled() : nil, appearance: request.appearance)
        }.value
        guard SpatialScenePublication.accepts(cancelled: Task.isCancelled, built: g, current: generation,
                                              requested: request.snapshot, shown: shown) else { return }
        scene = built
        if !previewShown && !reduceMotion {
            previewShown = true
            state.openingSweep(now: Self.now())
        }
    }

    private func runClock() async {
        lastTick = Self.now()
        while state.isMoving && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            // §7 performance: automatic movement stops under Low Power Mode or serious thermal pressure.
            let info = ProcessInfo.processInfo
            if state.autoOrbit && !SpatialMotionPolicy.allowsAutoOrbit(lowPower: info.isLowPowerModeEnabled, thermal: info.thermalState) {
                state.setAutoOrbit(false)
            }
            let now = Self.now()
            state.tick(now: now, dt: now - lastTick)
            lastTick = now
        }
    }

    /// Another case, revision of authorisation, or no snapshot: cover and clear at once (never a stale frame).
    private func scopeChanged(_ old: ScopeToken?, _ new: ScopeToken?) {
        let change = SpatialScopeChange.of(old, new)
        guard change == .clear || change == .reset else { return }
        generation = SpatialSceneCounter.nextGeneration()
        clearEpoch += 1
        scene = nil
        labelCache.clear()
        SpatialTextWidths.shared.clear()
        candidates = []
        menuTarget = nil
        carry = nil
        // Nothing of the earlier case's view carries over (its trace, its Back stack, its framing, its subset).
        limit = SpatialMapBudget.initialLimit
        subsetFocus = nil
        budgetCache.clear()
        if change == .reset { state.reset() } else { state.clearIsolation() }
    }

}

/// Whether a scene laid out off the main actor may still be shown: not when its task was cancelled, a newer layout or a
/// scope change (another case, a lost permission) came after it (`built` ≠ `current`), or what is shown now is no
/// longer what it was laid out from. A result arriving after access was revoked is therefore dropped, never drawn.
nonisolated enum SpatialScenePublication {
    static func accepts(cancelled: Bool, built: Int, current: Int, requested: SpatialSnapshot?, shown: SpatialSnapshot?) -> Bool {
        !cancelled && built == current && requested == shown
    }
}

/// Automatic movement (auto-orbit) only when the device is not saving power or under serious thermal pressure; the person's
/// own gestures are never limited.
nonisolated enum SpatialMotionPolicy {
    static func allowsAutoOrbit(lowPower: Bool, thermal: ProcessInfo.ThermalState) -> Bool {
        !lowPower && thermal != .serious && thermal != .critical
    }
}

/// Which face of the map is shown: the 3D stage, the List the person chose, or — when the graphics device, shader library
/// or pipeline could not be made — the host's 2D map or list with the reason and Retry (never a blank).
nonisolated enum SpatialMapPresentation: Equatable {
    case stage, list, fallbackWithRetry
    static func of(failure: SpatialRenderFailure?, showList: Bool) -> SpatialMapPresentation {
        if failure != nil { return .fallbackWithRetry }
        return showList ? .list : .stage
    }
}

/// The last focused subset, so the body (evaluated on every camera step) does not recompute it.
final nonisolated class SpatialBudgetCache: @unchecked Sendable {
    struct Key: Equatable {
        let scope: ScopeToken; let nodes: Int; let links: Int; let selected: SpatialID?
        let focus: SpatialID?; let limit: Int; let isolated: SpatialID?
    }
    private let lock = NSLock()
    private var stored: (Key, SpatialMapBudget.Shown)?
    func value(_ key: Key, make: () -> SpatialMapBudget.Shown) -> SpatialMapBudget.Shown {
        lock.lock()
        if let (k, v) = stored, k == key { lock.unlock(); return v }
        lock.unlock()
        let v = make()
        lock.lock(); stored = (key, v); lock.unlock()
        return v
    }
    func clear() { lock.lock(); stored = nil; lock.unlock() }
}

/// A record (or connection) held by a press: where it was drawn, where the pointer is, and the record under the pointer.
struct SpatialCarry: Equatable {
    let id: SpatialID
    let title: String
    /// Only records are carried; a held connection only opens its menu.
    let isRecord: Bool
    let start: CGPoint
    var point: CGPoint
    var moved = false
    var target: SpatialID?
    var targetTitle: String?
}
