#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

constant float springStiffness = 160.0;
constant float springDamping = 10.5;
constant float maximumDisplacement = 3.5;

constant float fingerReach = 30.0;
constant float pushStrength = 140.0;
constant float pushFalloff = 42.0;
constant float dragFalloff = 100.0;
constant float maximumDragSpeed = 400.0;
constant float fullGlowSpeed = 160.0;
constant float restingGlowRadius = 6.0;
constant float movingGlowRadius = 8.5;
constant float hoverBrightness = 0.5;
constant float hoverFalloff = 60.0;

constant float rippleWidth = 2.4;
constant float rippleStrength = 200.0;
constant float rippleBrightness = 0.4;

constant float restingBrightness = 0.17;
constant float restingRadius = 0.28;
constant float coreExtent = 1.4;
constant float glowExtent = 7.0;

kernel void updateDots(device Dot *dots [[buffer(BufferIndexDots)]],
                       constant FieldUniforms &uniforms [[buffer(BufferIndexUniforms)]],
                       constant FingerState *fingers [[buffer(BufferIndexFingers)]],
                       constant RippleState *ripples [[buffer(BufferIndexRipples)]],
                       uint index [[thread_position_in_grid]])
{
    Dot state = dots[index];
    float2 position = state.rest + state.offset;
    float2 force = 0.0;
    float3 target = 0.0;

    for (uint i = 0; i < uniforms.fingerCount; i++) {
        FingerState finger = fingers[i];
        float2 delta = position - finger.position;
        float distanceSquared = dot(delta, delta);

        if (finger.isTouching == 0) {
            target += finger.color.rgb * (hoverBrightness * exp(-distanceSquared / hoverFalloff));
            continue;
        }
        if (distanceSquared >= fingerReach * fingerReach) {
            continue;
        }

        float pressure = 0.7 + 0.3 * clamp(finger.size, 0.0, 2.0);
        float distance = sqrt(distanceSquared);
        if (distance > 0.01) {
            force += delta / distance * (pushStrength * pressure * exp(-distanceSquared / pushFalloff));
        }

        float speed = length(finger.velocity);
        float2 drag = speed > maximumDragSpeed ? finger.velocity * (maximumDragSpeed / speed) : finger.velocity;
        force += drag * exp(-distanceSquared / dragFalloff);

        float fast = min(speed / fullGlowSpeed, 1.0);
        float glowRadius = mix(restingGlowRadius, movingGlowRadius, fast);
        target += finger.color.rgb * (exp(-distanceSquared / (glowRadius * glowRadius)) * mix(0.9, 1.2, fast));
    }

    for (uint i = 0; i < uniforms.rippleCount; i++) {
        RippleState ripple = ripples[i];
        float2 delta = position - ripple.center;
        float distance = length(delta);
        float band = (distance - ripple.radius) / rippleWidth;
        if (fabs(band) >= 3.0) {
            continue;
        }
        float strength = exp(-band * band) * ripple.amplitude;
        if (distance > 0.01) {
            force += delta / distance * (rippleStrength * strength);
        }
        target += ripple.color.rgb * (rippleBrightness * strength);
    }

    float3 heat = state.heat.rgb;
    float3 rate = select(float3(uniforms.fallRate), float3(uniforms.riseRate), target > heat);
    heat += (target - heat) * rate;

    float substep = uniforms.deltaTime / float(uniforms.substeps);
    float2 offset = state.offset;
    float2 velocity = state.velocity;
    for (uint s = 0; s < uniforms.substeps; s++) {
        velocity += (force - offset * springStiffness - velocity * springDamping) * substep;
        offset += velocity * substep;
    }
    float displacement = length(offset);
    if (displacement > maximumDisplacement) {
        offset *= maximumDisplacement / displacement;
    }

    state.offset = offset;
    state.velocity = velocity;
    state.heat = float4(heat, 0.0);
    dots[index] = state;
}

struct DotVertexOut {
    float4 position [[position]];
    float2 local;
    float4 coreColor [[flat]];
    float4 glowColor [[flat]];
    float4 glowShape [[flat]];
    float edgeWidth [[flat]];
};

vertex DotVertexOut dotVertex(uint vertexID [[vertex_id]],
                              uint instanceID [[instance_id]],
                              const device Dot *dots [[buffer(BufferIndexDots)]],
                              constant FieldUniforms &uniforms [[buffer(BufferIndexUniforms)]])
{
    Dot state = dots[instanceID];
    float3 heat = state.heat.rgb;
    float peak = max(max(heat.r, heat.g), heat.b);
    float lit = min(peak, 1.0);
    float3 hue = peak > 0.001 ? heat / peak : float3(1.0);
    float hot = lit * lit;
    float glow = lit > 0.0 ? pow(lit, 1.3) : 0.0;

    float3 tint = mix(float3(1.0), hue, min(lit * 1.8, 1.0) * (1.0 - 0.6 * hot));
    float opacity = mix(restingBrightness, 1.0, lit);
    float brightness = opacity + 0.6 * hot;
    float radius = (restingRadius + 0.3 * lit) * uniforms.pointsPerMillimeter;
    float extent = glow > 0.004 ? glowExtent : coreExtent;

    float2 corner = float2((vertexID & 1) ? 1.0 : -1.0, (vertexID & 2) ? 1.0 : -1.0);
    float2 local = corner * extent;
    float2 center = (state.rest + state.offset) * uniforms.pointsPerMillimeter;
    float2 point = center + local * radius;

    DotVertexOut out;
    out.position = float4(point / uniforms.viewportSize * 2.0 - 1.0, 0.0, 1.0);
    out.local = local;
    out.coreColor = float4(tint * brightness, opacity);
    out.glowColor = float4(hue, 0.5);
    out.glowShape = float4(0.42 * glow, 0.18, 0.06 * glow, 0.04);
    out.edgeWidth = 1.0 / (radius * uniforms.pixelsPerPoint);
    return out;
}

fragment float4 dotFragment(DotVertexOut in [[stage_in]])
{
    float distance = length(in.local);
    float core = 1.0 - smoothstep(1.0 - in.edgeWidth, 1.0 + in.edgeWidth, distance);
    float distanceSquared = distance * distance;
    float glow = in.glowShape.x * exp(-distanceSquared * in.glowShape.y)
               + in.glowShape.z * exp(-distanceSquared * in.glowShape.w);
    float3 light = in.coreColor.rgb * core + in.glowColor.rgb * glow;
    float coverage = saturate(core * in.coreColor.a + glow * in.glowColor.a);
    return float4(light, coverage);
}
