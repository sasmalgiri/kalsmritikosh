//
//  SpatialShaders.metal
//  SyncCore (compiled into the default Metal library of BOTH apps: the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 — the 3D Orbit map's shaders.
//    • spatial_vertex / spatial_fragment: instanced meshes and tubes in one pipeline. Lit parts use the reference's
//      Phong model (three.js r160, physically based light units, linear colour): hemisphere sky/ground fill, three
//      directional lights, Blinn-Phong highlight with shininess 42 and specular #657896, emissive = colour × 0.06.
//      Unlit "trim" parts (rings, tubes, arrows, dashes) are their colour. Double-sided: back faces flip the normal.
//      Output is linear; the sRGB colour attachment encodes it.
//    • Studio parts (flags bit 1, owner 2026-12-17): metallic/roughness materials of the high-detail models.
//    • spatial_pick_fragment: the same geometry and depth, writing the frame-local pick number into an r32Uint attachment.
//    • spatial_background_*: the reference's midnight navy (#080F1E) with its soft radial glow (#193458).
//    • spatial_grid_*: the restrained floor grid (world level −305), depth-tested, never written to depth.
//  Layouts must match SpatialRenderer.swift (SpatialVertex, SpatialInstance, SpatialUniforms, SpatialGridVertex).
//

#include <metal_stdlib>
using namespace metal;

struct SpatialVertex {
    packed_float3 position;
    packed_float3 normal;
    uint part;
};

struct SpatialInstance {
    float4x4 model;
    float4 normal0;
    float4 normal1;
    float4 normal2;
    float4 color;      // linear RGB, a = 1
    uint flags;        // bit 0: unlit; bit 1: studio material (pad0/pad1 = metallic/roughness as float bits)
    uint pick;         // frame-local pick number (0 = nothing)
    uint pad0;
    uint pad1;
};

struct SpatialUniforms {
    float4x4 viewProjection;
    float4 eye;
    float4 lightDirection0;
    float4 lightDirection1;
    float4 lightDirection2;
    float4 lightColor0;
    float4 lightColor1;
    float4 lightColor2;
    float4 sky;
    float4 ground;
    float4 specular;   // rgb linear, w = shininess
    float4 viewport;   // drawable width, height (pixels), emissive factor, unused
    float4 glow;       // centre x, y (pixels), radius (pixels), strength
    float4 stageBase;  // the stage's base colour (sRGB, mixed in sRGB like the reference's canvas) — per appearance
    float4 stageGlow;  // the stage's glow colour (sRGB)
    float4 gridColor;  // the floor grid's colour (linear) and alpha multiplier in w
};

struct SpatialOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float4 color;
    uint flags [[flat]];
    uint pick [[flat]];
    float2 material [[flat]];   // metallic, roughness (studio parts only)
};

vertex SpatialOut spatial_vertex(uint vid [[vertex_id]],
                                 uint iid [[instance_id]],
                                 const device SpatialVertex *vertices [[buffer(0)]],
                                 const device SpatialInstance *instances [[buffer(1)]],
                                 constant SpatialUniforms &u [[buffer(2)]]) {
    SpatialVertex v = vertices[vid];
    SpatialInstance inst = instances[iid + v.part];
    float4 world = inst.model * float4(float3(v.position), 1.0);
    float3x3 nm = float3x3(inst.normal0.xyz, inst.normal1.xyz, inst.normal2.xyz);
    SpatialOut out;
    out.position = u.viewProjection * world;
    out.world = world.xyz;
    out.normal = nm * float3(v.normal);
    out.color = inst.color;
    out.flags = inst.flags;
    out.pick = inst.pick;
    out.material = float2(as_type<float>(inst.pad0), as_type<float>(inst.pad1));
    return out;
}

static float3 blinnPhong(float3 lightDir, float3 lightColor, float3 n, float3 viewDir, float3 diffuse, float4 specular) {
    const float invPi = 0.31830988618;
    float dotNL = saturate(dot(n, lightDir));
    float3 irradiance = dotNL * lightColor;
    float3 h = normalize(lightDir + viewDir);
    float dotNH = saturate(dot(n, h));
    float dotVH = saturate(dot(viewDir, h));
    float3 fresnel = specular.rgb + (1.0 - specular.rgb) * pow(1.0 - dotVH, 5.0);
    float d = invPi * (specular.w * 0.5 + 1.0) * pow(dotNH, specular.w);
    return irradiance * (diffuse * invPi) + irradiance * fresnel * (0.25 * d);
}

fragment float4 spatial_fragment(SpatialOut in [[stage_in]], bool front [[front_facing]],
                                 constant SpatialUniforms &u [[buffer(2)]]) {
    if ((in.flags & 1u) != 0u) {
        return float4(in.color.rgb, 1.0);
    }
    const float invPi = 0.31830988618;
    float3 n = normalize(in.normal);
    if (!front) { n = -n; }
    float3 viewDir = normalize(u.eye.xyz - in.world);
    if ((in.flags & 2u) != 0u) {
        // Studio material (owner 2026-12-17): metallic/roughness in linear light, the same lights as the glyphs. Metals
        // take their colour into the highlight and lose diffuse; roughness widens the highlight; a soft sky/ground
        // reflection keeps polished metal readable from behind. Output linear (the sRGB attachment encodes it once).
        float metallic = saturate(in.material.x);
        float rough = clamp(in.material.y, 0.04, 1.0);
        float3 base = in.color.rgb;
        float3 diffuse = base * (1.0 - metallic);
        float4 spec = float4(mix(float3(0.04), base, metallic), clamp(2.0 / (rough * rough * rough * rough) - 2.0, 2.0, 512.0));
        float hemi = 0.5 * n.y + 0.5;
        float3 color = mix(u.ground.rgb, u.sky.rgb, hemi) * (diffuse * invPi);
        color += blinnPhong(u.lightDirection0.xyz, u.lightColor0.rgb, n, viewDir, diffuse, spec);
        color += blinnPhong(u.lightDirection1.xyz, u.lightColor1.rgb, n, viewDir, diffuse, spec);
        color += blinnPhong(u.lightDirection2.xyz, u.lightColor2.rgb, n, viewDir, diffuse, spec);
        float3 r = reflect(-viewDir, n);
        float3 env = mix(u.ground.rgb, u.sky.rgb, 0.5 * r.y + 0.5) * invPi;
        color += env * spec.rgb * (1.0 - rough) * metallic;
        color += base * u.viewport.z;
        return float4(color, 1.0);
    }
    float3 diffuse = in.color.rgb;
    float hemiWeight = 0.5 * n.y + 0.5;
    float3 color = mix(u.ground.rgb, u.sky.rgb, hemiWeight) * (diffuse * invPi);
    color += blinnPhong(u.lightDirection0.xyz, u.lightColor0.rgb, n, viewDir, diffuse, u.specular);
    color += blinnPhong(u.lightDirection1.xyz, u.lightColor1.rgb, n, viewDir, diffuse, u.specular);
    color += blinnPhong(u.lightDirection2.xyz, u.lightColor2.rgb, n, viewDir, diffuse, u.specular);
    color += diffuse * u.viewport.z;
    return float4(color, 1.0);
}

fragment uint spatial_pick_fragment(SpatialOut in [[stage_in]]) {
    return in.pick;
}

// MARK: Background

struct BackgroundOut {
    float4 position [[position]];
};

vertex BackgroundOut spatial_background_vertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    BackgroundOut out;
    out.position = float4(p * 2.0 - 1.0, 1.0, 1.0);
    return out;
}

static float3 srgbToLinear(float3 c) {
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}

fragment float4 spatial_background_fragment(BackgroundOut in [[stage_in]], constant SpatialUniforms &u [[buffer(2)]]) {
    // Mixed in sRGB like the reference's 2D canvas gradient, then written linear.
    float d = distance(in.position.xy, u.glow.xy) / max(u.glow.z, 1.0);
    float a = u.glow.w * saturate(1.0 - d);
    return float4(srgbToLinear(mix(u.stageBase.rgb, u.stageGlow.rgb, a)), 1.0);
}

// MARK: Floor grid

struct SpatialGridVertex {
    packed_float3 position;
    float alpha;
};

struct GridOut {
    float4 position [[position]];
    float alpha;
};

vertex GridOut spatial_grid_vertex(uint vid [[vertex_id]],
                                   const device SpatialGridVertex *vertices [[buffer(0)]],
                                   constant SpatialUniforms &u [[buffer(2)]]) {
    GridOut out;
    out.position = u.viewProjection * float4(float3(vertices[vid].position), 1.0);
    out.alpha = vertices[vid].alpha;
    return out;
}

fragment float4 spatial_grid_fragment(GridOut in [[stage_in]], constant SpatialUniforms &u [[buffer(2)]]) {
    // Dark: rgba(82, 154, 212, alpha) of the reference; Light: the app's violet, a little fainter (owner 2026-12-18).
    return float4(u.gridColor.rgb, in.alpha * u.gridColor.w);
}
