#ifndef ShaderTypes_h
#define ShaderTypes_h

#include <simd/simd.h>

#define FieldMaximumFingers 16
#define FieldMaximumRipples 16

typedef enum BufferIndex {
    BufferIndexDots = 0,
    BufferIndexUniforms = 1,
    BufferIndexFingers = 2,
    BufferIndexRipples = 3,
} BufferIndex;

typedef struct {
    simd_float2 rest;
    simd_float2 offset;
    simd_float2 velocity;
    simd_float4 heat;
} Dot;

typedef struct {
    simd_float4 color;
    simd_float2 position;
    simd_float2 velocity;
    float size;
    uint32_t isTouching;
} FingerState;

typedef struct {
    simd_float4 color;
    simd_float2 center;
    float radius;
    float amplitude;
} RippleState;

typedef struct {
    simd_float2 viewportSize;
    float pixelsPerPoint;
    float pointsPerMillimeter;
    float deltaTime;
    float riseRate;
    float fallRate;
    uint32_t substeps;
    uint32_t fingerCount;
    uint32_t rippleCount;
} FieldUniforms;

#endif
