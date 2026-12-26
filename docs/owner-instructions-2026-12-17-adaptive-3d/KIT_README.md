# Kalsmritikosh | Studio 3D objects

Open Kalsmritikosh_3D_Studio.html locally. It starts on the four-record trace from the screenshot. Choose Show all for all nine records. Double-click a record to inspect the geometry, or select it and use Focus. Use Fit to return. This is a fictional example without network dependencies. Keep it outside the production app bundle.

## Files

- Kalsmritikosh_Objects_HD.png shows the rebuilt meshes enlarged, with adjusted camera framing for comparison. The regular camera can still orbit behind each one.
- Kalsmritikosh_Trace_4K.png is a 3840 × 2160 render of the four-record scene. Overview.png shows the complete example. The images cover the graph, excluding surrounding HTML controls.
- Models contains seven binary glTF 2.0 assets. Each is stored in its own neutral orientation at 0.01 export units per design unit. The asset contains geometry, vertex normals, triangle indices and PBR material approximations. The HTML additionally uses a custom lighting lookup and procedural highlights. Expect different lighting in external viewers.
- The HTML source contains mesh creation, a WebGL shader and a local software rasteriser. Search for field(kind), material(color,kind), coins(g), turn(g), paper(g,inv) and software(). It retains the Three.js r160 licence.

## Integration for the native app

Use the GLBs as design masters. This package does not install a new renderer in the Apple app. For the existing SwiftUI + Metal renderer, convert the mesh primitives at build time into its indexed mesh representation. Reuse one GPU mesh per type across cases. Preserve the original transform, scale and object ID for picking, layout, accessible names and source navigation. Avoid importing each GLB again for each node. The archive has no case records or native project files.

| Asset | Purpose | Preview rotations in radians, applied with the specified Three.js Euler order |
|---|---|---|
| Debit_INR | Three reeded coins with a raised rupee | x −1.08, y 0.14, z −0.10, YXZ |
| Statement_Page | Layered bank statement with folded corner | x −0.24, y 0.29, z −0.09, YXZ |
| Invoice_Reference | Violet reference document | Same as statement, slightly larger |
| Reversal | Single continuous return arrow on an enamel face | x −0.71, y −0.31, z 0.10, YXZ |
| Account | Blue globe with orbit rings | z −0.32 |
| Statement_Set | Stacked statement container | x −0.85, y −0.12, z 0.12, XYZ |
| Review_Required | Coral diamond with exclamation mark | x −0.43, y 0.35, z −0.7854, XYZ |

The rupee applies only to INR. Select a currency-appropriate face or a neutral debit model for other records. Keep the reversal model conditional on the validated underlying relation. Missing or disputed evidence must stay visibly unresolved. Preserve textual labels, amount, status and exact source access.

## Finish and performance

1. In SpatialMeshes.swift, use high detail on the selected node and large nearby objects. Prepare simplified variants for many distant records. Preserve silhouette, coin rim, document folds and arrow direction when reducing geometry.
2. In SpatialShaders.metal, transform normals with the inverse transpose, then normalise per fragment. The sample lookup uses view-space normals and soft highlights to distinguish polished metal, satin, enamel, paper and wires. Use one consistent sRGB conversion. Adapt the sample’s display-space colours to the native colour pipeline.
3. In SpatialRenderer.swift and OrbitSurface.swift verify actual drawable size after resize or display change. Allocate depth and any multisample targets at that size. For devices supporting it, test 4× MSAA for the colour pass and resolve before display. Keep an independent single-sample depth-tested object-ID pass. Do not average IDs.
4. Keep live text in the native overlay. Never upscale a 1000 × 650 snapshot for a large display. The reference PNG uses a 1280 × 720 logical scene rendered at three output pixels per point, with a 2 × 2 mesh sampling grid per output pixel and separately drawn text. Use a separate offscreen target for high-resolution exports and a bounded memory budget for interactive use.
5. Check 1×, 2× and 3× screens, 0/90/180/270 degree views, normal and enlarged views, light and dark application chrome, and a 150-record subset. Check thin lines for shimmer while moving and measure frame time, memory and power on the oldest supported iPhone. Keep the existing 2D and accessible list paths.

## Verification

All seven GLBs were imported into Blender 4.3.2 and checked for mesh geometry, materials and nonzero dimensions. The PNGs were generated directly from the same scene geometry through the software renderer. Selection, trace, evidence-state changes, source view, display modes and focus were exercised in a Node canvas harness. Browser WebGL performance, actual Safari rendering, Xcode integration and Apple hardware testing remain unverified.
