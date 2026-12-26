# Kalsmritikosh | Implement the approved 3D investigation map

**Developer handoff · 15 December 2026 · Mac, iPhone and iPad**

> Add **3D Orbit** inside the existing case map. Start with the synthetic example in this developer kit. Match the camera, physical objects, curved connections, inspection and evidence states. Then connect the same renderer to the app’s authorised case data. Keep the existing 2D map and other investigation views available. Deliver a change for review with device recordings, comparison results and remaining limitations.

## 1. What the user approved

Open `Kalsmritikosh_Spatial_Map_3D.html` locally on a WebGL-capable computer. Watch `Kalsmritikosh_Orbit_Preview.mp4` for the motion reference. The scene is an interactive **relationship graph**. Moving around the account reveals the sides of the documents, the thickness of the coins, and connections passing behind other objects. The evidence inspector remains readable throughout.

Use this perspective design in place of the earlier layered rendering proposal. Keep the existing integrity, scope and release requirements. No earlier design brief is needed for this feature. The HTML, including its embedded Three.js attribution, is a visual reference and test oracle. Keep it, the MP4 and all synthetic data outside both app bundles. Do not load live evidence into a web view, browser, remote renderer or model.

**First acceptance journey**

1. Enter Map → 3D Orbit. In the test case, show both debits, their common invoice reference and the missing statement page. Start with P-42 selected.
2. Drag through a full revolution. Pause behind the invoice. Verify real occlusion and perspective. Select a visible edge. Its exact meaning, direction, source and status must appear.
3. Isolate the P-42 trace and inspect page 2. Reveal the outstanding request for page 3. Return to the full map without losing the prior framing.
4. Receive the matching third page using the test harness. Inspect R-19 → P-42 and open the precise line. Change the test copy and verify that reliance on the affected link is withdrawn.
5. Switch to 2D and List, then back. Keep the same case, source version, filters and selected record where permitted. Camera motion must never change a finding.

**Scope of this handoff.** This is an implementation specification with executable comparison data. No native build or release is certified here. The design choice is a shared SwiftUI interface with MetalKit rendering. The tolerances and performance budgets below are proposed acceptance criteria.

## 2. Where to change the app

Reviewed [investigations-next at ddb3c8d0](https://github.com/sasmalgiri/kalsmritikosh/tree/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a). Use this revision to follow the links. Before coding, compare the working branch with this commit and relocate symbols if they have moved. Record the actual build SHA. Use a new feature branch and a local release flag such as `spatialMapEnabled`, initially off. The [release packet](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/docs/RELEASE_CANDIDATE.md#L1-L10) identifies a separate frozen candidate. Keep that record intact and qualify a fresh candidate after integration.

| Existing code | Change to make | Behaviour to preserve |
|---|---|---|
| [Mac presentation selector](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapWorkspaceView.swift#L546-L550) and [map body](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapWorkspaceView.swift#L710-L731) | Add a 2D / 3D Orbit switch inside the existing map presentation. Branch only the drawing region. | The existing list, table, timeline, search, toolbar, inspector and saved presentation values continue to work. |
| [Displayed projection](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapWorkspaceModel.swift#L82-L95), [filtered result](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapWorkspaceModel.swift#L474-L489) and [selection](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapWorkspaceModel.swift#L621-L642) | Read the displayed `projection` and `result` in one model update. Translate pick IDs back through `select(.node(…))` or `select(.link(…))`. | A history view stays on its historical revision. Never silently draw `liveProjection` over it. |
| `CaseMapViewFilter.swift` · `CaseMapViewResult` and [2D placement lookup](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapCanvas.swift#L213-L235) | Start from shown IDs, links, folds, collapsed groups and display placements before 2D viewport culling. | Folded, excluded or unauthorised records cannot reappear by orbiting. Preserve manual 2D placement. |
| `CaseMapProjection.swift` · node and link origins, [inspector](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapInspector.swift) and [origins](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh/UI/CaseMapOriginsBlock.swift) | Carry through typed identity, review state, validity and original source locators. Use existing inspection actions. | Multiple distinct assertions between the same two nodes remain separately selectable. |
| `CaseMapPathSearch.swift` · adjacency traversal | Constrain candidates to allowed node **and** link IDs before each traversal. Apply the same rule to shortest paths, neighbours and highlights. | An excluded intermediary cannot cause a visible path or leak its presence through a count. |
| [Mobile case summary](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseWorkViews.swift#L87-L91) and [local map](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseWorkViews.swift#L1309-L1372) | Keep the small one-hop and regular two-hop summaries. Add Open 3D map to present a full workspace using the current focus. | Keep the current read-only summary and ordinary deep linking when the feature is disabled. |
| [Mobile board and resolver](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseStoreBoard.swift#L33-L66) and [BoardMapEdge](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseBoard.swift#L71-L91) | Build through the authorised board. Enrich endpoint-only edges at their creation sites in [board construction](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseBoard.swift#L257-L282). Resolve actions through the current role and `CaseDeepLink`. | No raw store enumeration by the renderer. A hidden source stays hidden on tap, search, restore and export. |
| [CaseCitation](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseStoreWork.swift#L31-L43) and [chronology](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseStoreWork.swift#L108-L117) | Pass source IDs, evidence version, part, hash, passage, locator, span and stance when available. Use typed amounts, currencies, references and dates. | Store large text and original files outside the GPU model. Retrieve the authorised passage on demand. |
| `CaseMapExport.swift` · `CaseOutputService.prepareMap` | Keep the existing frozen map and supporting evidence table as the export authority. | A camera image cannot replace the source table or turn a hypothesis into a finding. |

The [Mac target](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh.xcodeproj/project.pbxproj#L444-L448) and [mobile target](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/Kalsmritikosh.xcodeproj/project.pbxproj#L473-L477) share SyncCore. Check both targets’ synchronised groups, exclusions and shader build phases. Verify the default Metal library loads in an archived build for each platform. Keep the project deployment floors unless separately approved. If device, shader or pipeline creation fails, show the existing map or list with a brief explanation and a retry action.

## 3. Build the shared boundary first

Proposed new files are relative to the repository root. Keep the core independent of SwiftUI, Metal, the Mac model and the viewer store.

| New file or group | Responsibility |
|---|---|
| `SyncCore/CaseDomain/SpatialMap/SpatialSnapshot.swift` | Immutable, Sendable records with stable scoped IDs, typed relationships, permissions, source references and revision. |
| `SpatialLayout.swift`, `OrbitCamera.swift`, `SpatialCurve.swift` in that folder | Deterministic placement, camera math, curve trimming and projection. No I/O. Unit test these first. |
| `SyncCore/SpatialMapUI/SpatialMapView.swift` and `OrbitSurface.swift` | SwiftUI shell, overlay, accessibility elements, coordinator and platform gesture bridges. |
| `SpatialRenderer.swift`, `SpatialMeshes.swift`, `SpatialShaders.metal` in the UI folder | Mesh cache, instances, depth-tested curves, hit identification and frame scheduling. |
| `Kalsmritikosh/UI/MacSpatialAdapter.swift` and `KalsmritikoshViewer/ViewerSpatialAdapter.swift` | Map native record handles into the same snapshot contract. Keep reverse lookup and action routing inside each host. |
| Both existing test targets, with a shared fixture helper | Load the JSON as a test resource only. Exercise adapter, layout, rendering, selection and denial paths. |

Use this logical contract. Bind it to existing strong ID types where possible.

```swift
// Contract sketch. The host supplies concrete IDs, role types and store actions.
struct SpatialSnapshot: Sendable {
    let scope: ScopeToken        // case + revision + permission epoch + filter generation
    let nodes: [SpatialNode]     // id, kind, title, subtitle, state, origin keys, placement
    let links: [SpatialLink]     // id, from, to, relation, direction, state, basis keys
    let selected: SpatialID?
}
enum SpatialIntent {
    case select(SpatialID), trace(SpatialID), inspectSource(OriginKey)
    case clearSelection, restorePreviousView
}
```

1. On the host actor, capture the current scope and filtered data together. Authorise fields as well as records. For mobile, extend the board builder where the generating record and its citation are still known. Preserve finding → evidence via citation, conflict → evidence via an account, enquiry → conflict, request → enquiry, request → evidence via a received item, and chronology → evidence via citation. Keep the generating citation, account or item as the basis of that specific edge.
2. Use a stable compound key such as case ID, origin type, origin record ID and subrecord or assertion ID. Keep historical version in the scope and provenance. For derived links include the rule version and basis IDs. Never key edges solely by endpoints, array index, visible title or a process-randomised hash. Reject duplicate IDs and dangling endpoints.
3. Create a minimal immutable snapshot. Lay it out off the main actor. Cancel stale tasks and recheck the complete scope token before publication. On authorisation loss or case switch, immediately cover and clear the previous frame, inspector, accessibility tree, highlights, cached labels and pick buffers. Reject late GPU and source callbacks.
4. Return only a frame-local pick number and generation from Metal. Resolve them to an ID in the matching snapshot. Reauthorise before every source open, edit or export. If the version cannot be opened, offer the existing access or recovery workflow without substituting a newer version.
5. Keep camera state separate from case data. For the first release, remember mode per user locally and camera per open case window in memory. No evidence edits, database migration, sync event or custody entry for orbit, zoom or pan. If persistent link data proves necessary, design a separate versioned migration with old-reader, backup and restore tests.

## 4. Reproduce the approved scene

### 4.1 Native surface and draw order

Wrap one [MTKView](https://developer.apple.com/documentation/metalkit/mtkview) in [NSViewRepresentable](https://developer.apple.com/documentation/swiftui/nsviewrepresentable) on Mac and [UIViewRepresentable](https://developer.apple.com/documentation/swiftui/uiviewrepresentable) on mobile. Keep a strong coordinator implementing [MTKViewDelegate](https://developer.apple.com/documentation/metalkit/mtkviewdelegate) per window. Create the device, pipeline states, queue, mesh cache and reusable buffers once. Handle drawable-size changes explicitly. Tear down observers and stop drawing when dismissed.

1. Clear the viewport to midnight navy near `#080F1E`. Reproduce the reference’s restrained background grid and compass. Keep the app’s surrounding navigation and inspector native.
2. Use an sRGB colour attachment, a depth attachment such as `depth32Float`, clear depth 1 and a less-than comparison with depth writes for opaque geometry. Use a supported antialiasing sample count consistently. Draw opaque meshes and solid geometry with the same projection and depth. Decorative glows must not obscure nearer evidence.
3. Start with the reference’s Phong-style highlights, shininess 42, specular `#657896`, sky/ground fill and three directional lights from (−3,5,3), (2,2,−4), (3,−1,2). Match the HTML’s lines 99–115 in the same colour space. Use luminous unlit trim. Inspect the silhouette at 90° and the reverse face at 180°.
4. Draw screen-facing labels, selection brackets and readable relationship verbs as an overlay. Use exactly the same camera uniforms and final viewport rectangle as the meshes. Hide labels behind nearer geometry except a clearly identified selected-item callout. Prioritise selection, warnings, direct neighbours and then other visible items. Resolve rectangle collisions deterministically and use short leader lines.
5. Use a separate, depth-tested integer pick attachment on demand, such as `r32Uint` cleared to 0, with the same transforms, clipping and visible geometry. Resolve the nearest visible surface. Sample a small neighbourhood for thin links without selecting through opaque nodes. A tap on a displayed label selects that label’s own ID. For ambiguous small targets offer an accessible candidate list.

### 4.2 Mesh recipes

Use the HTML’s `makeNode` function, lines 117–149, as the detailed geometry reference. Use real front, side and back faces. Cache canonical geometry and instance it. A rotating stack of flat icons fails review.

| Fixture object | Geometry in scene units | Meaning in real cases |
|---|---|---|
| `acct` | Blue sphere radius 36, latitude and meridian rings, tilted outer ring radius 48 and small satellite | Bank account. Never imply location or ownership without a recorded basis. |
| `a`, `b` | Three gold cylinders radius 34, height 9, centres at −11, 0, 11 with raised rims and a currency mark | Posted debits. Choose the symbol or ISO code from the transaction currency. |
| `inv` | Three violet 58 × 70 × 3 sheets, offset edges and raised text bars | Invoice reference. A reference alone is distinct from a received invoice. |
| `s1`, `s2`, valid `s3` | Three mint 43 × 57 × 3 sheets per page with visible thickness | Inspectable evidence parts sharing a parent source. |
| `book` | Three teal drums radius 31, height 15 and raised rings | The single statement set B-01. |
| Pending `s3` and `r` | Coral wire box 44 × 51 × 39 and wire octahedron radius 37 with a small centre sphere | Documented gap and unresolved question. Display the reason in text. |
| Supported `r` | Mint open torus major radius 26, tube radius 6, arc 5.03 radians, cone at tip | Credit explicitly linked to its debit. |

For other case types, register glyphs by the app’s existing domain kinds. Use a person bust, organisation building, event marker, location pin, document stack and outlined question where appropriate. Give unknown kinds a neutral solid with the existing translated type label. Preserve all nine persona profiles’ existing terminology and permissions. The finance example must never become a mandatory workflow for every profession.

### 4.3 Coordinates and perspective

Use `INV-2041-reference.json` for the test case. All distances below use logical scene units, and projections use **viewport points**, measured from the top left of the map area after excluding chrome. Apply pixel scale once for GPU attachments and picking. Width below 620 points selects `phone`, even in a narrow Mac window. The small mesh scale is 0.78, otherwise 1.

For each reference tuple (x,y,z), set (X,Y) to (261,329) on compact widths or (505,297) otherwise. The axes are right-handed with Y up. Use radians. The following is the normative camera calculation, also implemented independently in the supplied checker.

```text
a = 0.36
basis = (0, sin(a), cos(a))
vertical = (0, cos(a), -sin(a))
P = ((x-X)*(1-z), 0, 0) + vertical*(Y-y)*(1-z) + basis*(1000*z*spread)

D = d + min(1,d/1000) * (abs(sin(yaw))*(small ? 81 : 125)
                         + abs(sin(tilt-a))*245)
f = 1000 * min(W/(small ? 520 : 1000), (H-(small ? 37 : 0))/(small ? 695 : 602))
back  = (sin(yaw)*cos(tilt), sin(tilt), cos(yaw)*cos(tilt))
right = (cos(yaw), 0, -sin(yaw))
up = cross(back, right)
eye = target + D*back
q = P - target
Z = D - dot(q, back)
screenX = W/2 + f*dot(q,right)/Z
screenY = H/2 - (small ? 17 : 0) - f*dot(q,up)/Z
```

Home is yaw 0, tilt 0.36, distance 1000, target origin and spread 1. Use near 3 and far 6000. For Metal, set clip W to Z, clip X to 2f·dot(q,right)/W and clip Y to 2f·dot(q,up)/H plus the compact shift 34Z/H. Clip Z is far·(Z−near)/(far−near). Clip at the near plane before dividing. Skip projection into an empty or transiently tiny viewport. Recompute on resize, orientation change and sheet detent changes.

**Place live data deterministically.** The fixture’s coordinates belong only in tests. On Mac, normalise the visible graph’s saved 2D placements into a centred usable rectangle, reserving margins for glyphs and labels. On mobile without coordinates, start with the focus, then place each permitted hop in stable ID order around it. Arrange disconnected components in separate groups. Use the same layout for the same inputs.

For the first version, give source groups small independent depth offsets within ±0.24 using stable sorted lanes. Keep a page near its parent. Assign a neutral lane to objects without a basis, and separate overlaps in a bounded deterministic collision pass. For live layouts preserve the chosen home-plane point (u,v) by using `P = (u,0,0) + vertical*v + basis*(1000*z*spread)`, with u and v already scaled to scene units. Maintain existing positions during a local update, place new objects near their parent and offer Fit. Keep anchors, folds and intentional 2D placements intact. Explain in the legend that depth separates objects for viewing. It conveys no time, distance, credibility, guilt or strength of evidence.

### 4.4 Directed curves and selection

For endpoints A and B, use the fixture bend in reference mode. Calculate the quadratic control point below. Use lift 58 for the demo reversal and 18 for the other links.

```text
side = normalize(cross(normalize(B-A), basis))
C = (A+B)/2 + side*bend*1.8 + basis*lift*spread
Q(t) = (1-t)^2*A + 2*(1-t)*t*C + t^2*B
```

Trim from t = 0 and 1 in 0.005 steps until the curve clears each endpoint’s margin, stopping at 0.35 and 0.65. Margin is (radius − 8) for the account and (radius − 2) for the others, multiplied by the mesh scale. Reparameterise the remaining segment. Use a 32-segment tube with 7 sides and radius 1.85, or 2.8 for the featured reversal. Orient a 6.2-radius, 16-high cone to the tangent at 61% of the trimmed curve. Unresolved connections have 18 dashes, each filling 52% of its interval, and no definitive arrowhead.

In production, distribute parallel links in stable signed lanes, route self-links as loops and choose a perpendicular fallback axis for a near-zero cross product. Put arrows only on semantically directed relationships. Keep a distinct pick ID per assertion. Selecting a relationship shows **from, verb, to, basis, source version, status and reason**. A visual crossing never creates a relation.

## 5. Make the map usable during an investigation

| Action | Mac | iPhone and iPad | Required result |
|---|---|---|---|
| Orbit | Primary drag or arrow keys | One-finger drag | Subtract 0.007 × Δx from yaw, add 0.006 × Δy to tilt, clamp tilt to ±1.36. Allow full yaw. Keyboard steps are 0.47 and 0.24 radians. |
| Pan | Shift-drag or secondary drag | Two-finger translation | Move target by (−Δx·right + Δy·up) × d/f. Limit target length to 590 for the reference case. Use scene bounds for real data. |
| Zoom | Wheel, trackpad, + and − | Pinch, plus and minus buttons | Apply distance divided by incremental pinch scale. Wheel multiplier is exp(0.0016 × clamped delta in ±130). Buttons multiply by 0.81 or 1.24. Clamp reference distance to 340–2120. |
| Select / Focus | Click, double-click or Focus | Tap, then Focus in inspector | Single selection leaves the camera stable. Focus moves to the object or link centre. Use 590 distance for the example. Keep a Back action. |
| Isolate trace | Inspector or toolbar | Inspector sheet | Save prior view, show only the selected trace with permitted basis records, display active scope, then restore in one action. |
| Reset view | Home or Fit | Visible Fit button | Restore framing and 100% depth. Preserve the case, filters, reviews and evidence. |
| Depth and labels | Slider and toggle | View options | Spread 0–165%, default 100%. Zero collapses depth while retaining meshes. The separate 2D switch returns to the existing canvas. |
| Orbit playback | Explicit play / pause | View options | Optional slow orbit about 0.28 radians per second. Stop on input, navigation, loss of focus or backgrounding. |

Use a single gesture state machine. A pinch, pan, drag or cancelled gesture cannot end as a tap. Use 675 ms smoothstep `t²(3−2t)` for focus and home, choosing the shortest yaw arc. Cancel immediately when the user takes control. The example’s opening sweep from yaw −0.89, tilt 0.66 and distance 1170 lasts 1.7 seconds. Reserve it for a first-use preview. Respect Reduce Motion by disabling sweeps, animated travel, moving particles and auto-orbit.

**Mac.** Keep the existing inspector and navigation. Show a compact control cluster, type legend and visible active filters. Provide keyboard navigation for records, links, Focus, Fit, Back and Open source. Handle arrow keys only when the map owns keyboard focus.

**iPad.** Use the regular-width inspector beside the scene when the map remains usable. Collapse to a sheet in a narrow split view. Keep selection when the available width crosses 620 points. Test pointer and touch together.

**iPhone.** Open a dedicated full-screen scene with Back, Fit and a compact view menu. Show the selected item in a bottom sheet with title, status, reason, Trace and Open source. Expand for the full passage and actions. Reserve the usable area above the sheet for focus. Avoid gesture conflicts with scrolling and system back navigation. Use at least 44 × 44 point touch controls.

**Access and localisation.** Offer an equivalent navigable list with the same selection, relationship direction, evidence, status, filters and actions. Expose meaningful VoiceOver names, values, actions and stable reading order. Include Dynamic Type, Increase Contrast and non-colour cues. Translate new text through every enabled catalogue locale, covering at least the ten requested languages. Test long labels, right-to-left layouts where supported, and country-specific terms and dates. Preserve original quotations, currency codes, amounts and source time zones. Changing country must never convert money or change what a source says.

## 6. Reproduce the investigation, including the difficult cases

### 6.1 Synthetic acceptance case

The three lines in the JSON are the complete synthetic source material. Their hashes cover the exact UTF-8 line with no newline. Use one source family B-01. Do not count its pages as independent corroboration.

| Event | What may be shown | What must remain open |
|---|---|---|
| 5 March 2026, P-41 and 12 March, P-42 | Account 7718 has two posted ₹10,000 debits referencing INV-2041. Gross visible debits are ₹20,000. | Page 3 is missing. Net position for the complete example and supplier settlement are unresolved. |
| 13 March, page 3 received, source match and explicit R-19 link established | R-19 credits ₹10,000 and explicitly identifies P-42. The net debit across the three shown lines is ₹10,000. Show the supporting line. | A supplier’s receipt, an actual invoice document and the legitimacy of the transaction require separate support. |
| Test copy changes to “Reverses P-41” but the expected digest is unchanged | Page 3 goes on hold. Withdraw reliance on the current copy, invalidate affected calculations and show the failed check. | No automatic reassignment to P-41. Preserve the earlier version, prior assessment and audit history. |

The fixture has nine nodes and eleven links. `e8`, `e9` and `e10` represent set → page 3, page 3 → credit, and credit → debit. Render all three as unresolved in missing and altered states. In the received state the labels become Contains, Records and Reverses. The six-item trace is `acct, b, inv, r, s3, s2`. Draw only the edges whose two endpoints remain in that trace.

The guided example visits `acct → a → b → s3 → e10`. Only a test harness may simulate receiving, changing or removing a page. In a live case, use the existing request, receipt, verification and review actions. Stop the walkthrough when a required source is absent. Show an expected page only if a manifest, request, numbering gap or reviewed assertion supplies a basis. Never invent a missing page or reversal to complete the picture.

### 6.2 Correct the source rule before enabling financial conclusions

The current mobile [CaseSettlementCheck.check](https://github.com/sasmalgiri/kalsmritikosh/blob/ddb3c8d06a54b4169d3e7b70f3888d672714ea3a/KalsmritikoshViewer/CaseBoard.swift#L337-L357) starts with an invoice and counts matching payments, reversals and refunds by reference, currency and amount. It can report a second payment before considering statement completeness. The example supplies an invoice reference only. This routine cannot establish which debit R-19 reverses. Do not add a fictional invoice to make the example pass.

1. Separate ledger observations, evidence checks and investigator conclusions. Create a shared resolver returning a typed state, original transaction ID if supported, basis IDs, reason and rule version. Use it consistently in the board, map, inspector and generated outputs. Regression-test current consumers before changing existing wording.
2. On Mac inspect `CaseMoneyModel.swift` · `CaseMoneyRecord` including `settlesRecordID`, statement, row, payer/payee, source version and block. Confirm the relation’s actual meaning before using it. On mobile extend typed evidence projection if an explicit original-transaction reference is missing. Until available, label the relationship unresolved.
3. Require an authorised, versioned citation identifying the original transaction, matching account and currency, a compatible credit class, appropriate amount and a unique debit in scope. Reconcile source-native IDs within their account and statement context. Use decimal money values or currency-aware minor units. A matching name, date, reference or amount can support a lead only.
4. Distinguish a full reversal, a partial reversal, an ordinary refund, a receipt and an unclassified credit. Deduplicate repeated imports by source lineage and transaction identity. Send ambiguous matches, duplicate identifiers, conflicting sources and excess allocations to review. Never allocate a credit twice.
5. Compute gross debit, linked credits and net movement independently of settlement. Display the covered population, dates and completeness. A complete statement may support a net movement calculation even when the recipient’s settlement remains unknown. Block affected conclusions on missing, stale, conflicting or failed source checks.
6. Invalidate dependent paths, badges, summaries and exports when basis or access changes. Re-evaluate through the existing review and finalisation gates. Reopening a case or switching views cannot upgrade an assertion.

### 6.3 Evidence integrity in the interface

Keep **file integrity**, **relationship basis** and **human review** separate. A matching SHA-256 only establishes equality with the expected bytes under that checking method. In production use existing intake receipts, retained originals, version and part checks. Never substitute a hash of rendered text for the original file digest, or overwrite an expected hash during recheck.

| Principle | Required implementation and test |
|---|---|
| Attributable | Preserve actor or system identity for creation, review and correction. Show who recorded a disputed link. |
| Legible | Keep the original passage accessible at its locator. Provide readable labels and an equivalent list. |
| Contemporaneous | Separate event time, capture time and later review. Retain time zone and flag unknown or approximate dates. |
| Original | Open the exact original version and distinguish OCR, extraction and user annotation. |
| Accurate | Check typed values, units and source references. Preserve uncertainty and route discrepancies to review. |
| Complete | Show known missing parts and active filters without revealing restricted content. Record the scope of any output. |
| Consistent | Apply the same relationship and monetary rules across map, board, history and export. |
| Enduring | Reuse existing custody, retention and backup mechanisms. Restore a prior version and resolve its citations. |
| Available | An authorised offline user can reopen retained material or see a specific unavailable state. |
| Traceable | Follow a finding through each link to the source version, passage, prior revision and recorded reason. |
| Reliable | Run repeatable fixtures, fail safely when checks cannot run and test recovery after interrupted updates. |
| Verifiable | Provide expected and observed checks, method, version, time and a reproducible verification path. Test the altered copy. |

These are product controls for the requested ALCOA++ interpretation. Do not advertise compliance or evidence authenticity based on a badge. Review decisions and corrections go through existing audited write paths. Keep the map read-only where the host grants read-only access.

## 7. Implement and review in this order

| Stage | Deliverable | Gate before proceeding |
|---|---|---|
| 1 · Baseline | Record working commit, target schemes, current map screenshots and existing test results. Add the disabled flag and an empty native surface behind it. | Both apps build with the feature off. No existing route or saved map changes. |
| 2 · Reference renderer | Implement camera, meshes, tubes, lighting and depth from sections 4 and 5 using the fixture only in tests or a debug host. | Pass all 15 mathematical poses. Review front, side, back and close views with labels on and off. |
| 3 · Interaction | Implement picking, inspection, gestures, Fit, trace, motion settings and keyboard/list equivalents. | Every visible fixture node and link is individually reachable. An occluded item cannot steal a tap. |
| 4 · Live Mac map | Connect the displayed projection and filtered result. Reuse selection, inspector, source navigation and history. | Compare permitted IDs, folds, links, source versions and selections against 2D. No new write path. |
| 5 · Live mobile map | Extend typed board links, add the full-screen route and connect permission-checked deep links. | Test phone portrait and landscape, iPad split view, role changes and unsupported record types. |
| 6 · Evidence rules | Integrate shared financial interpretation, source checks, dependency invalidation and existing export gates. | Pass missing, received, altered, ambiguous and denied-access cases in all consumers. No live simulation controls. |
| 7 · Qualification | Complete physical-device, accessibility, localisation, offline, scale and rollback tests. Submit a new review packet. | Enable by default only after the product owner reviews visual parity and the project’s release checks pass. |

### Run the comparison

Unzip the kit. Run the following from its root with Python 3.9 or later. No Python packages or network access are required.

```sh
python3 check_reference.py
```

This checks the three source-line digests, the changed-line negative control, graph endpoints, trace membership, world coordinates, 135 projected node centres and 165 trimmed curve midpoints. It does not run the Apple app.

Next, write a native XCTest helper that loads each pose’s **inputs** from the JSON, sets the map’s logical viewport, applies yaw, tilt, distance, target and spread without animation, and runs the **production** projection and curve code. Record the results before label offsets, rounding, visibility filtering or pixel conversion. Include offscreen coordinates. Do not copy expected output fields into the capture.

| Map area in points | Required pose IDs |
|---|---|
| 1036 × 615 | mac-home, mac-orbit, mac-flatDepth, mac-maxDepth, mac-close |
| 810 × 444 | ipad-home, ipad-orbit, ipad-flatDepth, ipad-maxDepth, ipad-close |
| 380 × 410 | iphone-home, iphone-orbit, iphone-flatDepth, iphone-maxDepth, iphone-close |

Write one JSON object containing a `poses` array. Each entry has an `id`, `projectedXY` dictionary keyed by the nine node IDs, and `edgeMidXY` dictionary keyed by e0 through e10. Each value is a two-number [x,y] array. Combine captures from the three viewports into one file with exactly 15 unique IDs. Export it via an XCTest attachment and run the following.

```sh
python3 check_reference.py native-capture.json
```

The maximum Euclidean error per point is 2 points for a node and 3 points for a curve midpoint. Investigate any mismatch before changing tolerances. Common causes are degrees instead of radians, double Retina scaling, missing compact centre shift, untrimmed curves, wrong cross-product order and measuring the whole screen.

**Visual sign-off is separate.** Record the actual app on each platform. Compare at matched viewport sizes with the HTML hardware renderer. Pause at 0°, 90°, 180°, 270° and 360°. Confirm unchanged identity after one revolution, real thickness, front-to-back occlusion, readable labels, correct arrows, dashed unknowns, and aligned selection at both normal and maximum depth. Inspect the objects from behind. The mathematical checker cannot detect a blank GPU frame, flat icons, unreadable text or a wrong source action.

### Production test matrix

| Test | Pass condition |
|---|---|
| Scope and history | While a source is open, change role, case, revision and filters. No stale frame, source text, selectable hidden ID, count leak or historical-to-live jump. |
| Source failures | Try unavailable, pending, mismatched, superseded, denied and recovered versions. Each state has a correct message and a permitted next action. Rechecking never silently replaces the original. |
| Money | Test refund without explicit target, same amount in another account, different currency, partial return, duplicate import, duplicate debit ID, ordinary receipt, missing invoice, incomplete statement and conflicting credit. None produces an unsupported full reversal. |
| Graph quality | Test empty case, one node, disconnected groups, parallel links, cycles, self-links, coincident endpoints, long names, unknown kinds and collapsed groups. No crash, false relation or unstable identity. |
| Cross-view consistency | For every available persona, compare 2D, 3D, List and accessible output for identical allowed scope and source navigation. Verify each supported locale and selected country profile independently. |
| Offline and privacy | Run in airplane mode with retained evidence. Inspect network activity and logs. No case data leaves the authorised workflow. No synthetic fixture, source excerpts or case IDs in diagnostics. |
| Recovery | Rotate, resize, background, return, revoke access mid-load, simulate missing Metal device or shader, and disable the feature. Restore the ordinary map or list without losing case edits. |
| Export | Check frozen source table, review state and original version. If a visual snapshot is later offered, identify case revision, filters, legend, capture time and scope through the existing output service. |

### Performance and release evidence

Draw on demand when idle. During gestures update camera uniforms and visible labels without rebuilding the graph. Rebuild curves only when geometry changes. Reuse buffers and mesh instances, pause offscreen and stop automatic movement under power or thermal constraints. For large graphs use existing folds, a focused neighbourhood, label limits and explicit counts for permitted items outside the current view. Provide Show more and List. Never silently discard evidence for speed.

Start with the 9/11 example, then synthetic graphs of 100/200, 500/1,000 and 2,000/4,000 nodes/links. Measure actual rendered counts, frame times, memory, time to first usable frame, selection latency and background energy on an older supported iPhone, iPad and Mac. Run 30 seconds of orbit and 20 enter/exit cycles. Proposed initial goals for the 100/200 view are p95 frame time ≤33 ms while moving, first usable frame within 1 second after snapshot availability and selection feedback within 100 ms. Target 60 fps on capable devices. Record regressions against 2D and any level-of-detail reductions. For larger cases show an explicit focused subset if full detail fails the budget.

Return a review package containing the tested commit and schemes, Xcode test results, native capture and checker log, three platform recordings, integrity negative tests, locale and role coverage, measured performance, known limitations and rollback procedure. Verify the disabled path once more using the same build. **Completion requires both a recognisable match to the approved scene and correct, reviewable answers from the case.**
