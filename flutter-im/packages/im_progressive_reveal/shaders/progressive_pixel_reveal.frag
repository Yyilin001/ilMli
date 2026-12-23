#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uImageSize;
uniform float uProgress;
uniform sampler2D uTexture;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

// BoxFit.cover UV mapping so the shader matches Image(fit: BoxFit.cover) pixel-for-pixel.
vec2 coverUv(vec2 uv, vec2 boxSize, vec2 imgSize) {
  float boxAspect = boxSize.x / max(boxSize.y, 1.0);
  float imgAspect = imgSize.x / max(imgSize.y, 1.0);
  vec2 scale = vec2(1.0);
  if (imgAspect > boxAspect) {
    scale.x = boxAspect / imgAspect;
  } else {
    scale.y = imgAspect / boxAspect;
  }
  return (uv - 0.5) * scale + 0.5;
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 boxUv = clamp(fragCoord / max(uSize, vec2(1.0)), 0.0, 1.0);
  vec2 uv = clamp(coverUv(boxUv, uSize, max(uImageSize, vec2(1.0))), 0.0, 1.0);
  float progress = clamp(uProgress, 0.0, 1.0);

  if (progress >= 0.999) {
    fragColor = texture(uTexture, uv);
  } else {
    // Temporally stable coarse pixel grid (no per-frame hash jitter / strobe).
    float aspect = uSize.y / max(uSize.x, 1.0);
    vec2 coarseGrid = vec2(18.0, max(1.0, floor(18.0 * aspect + 0.5)));
    vec2 coarseCell = floor(boxUv * coarseGrid);
    vec2 coarseBoxUv = (coarseCell + 0.5) / coarseGrid;
    vec2 coarseUv = clamp(coverUv(coarseBoxUv, uSize, max(uImageSize, vec2(1.0))), 0.0, 1.0);

    vec2 fineGrid = vec2(56.0, max(1.0, floor(56.0 * aspect + 0.5)));
    vec2 fineCell = floor(boxUv * fineGrid);
    vec2 fineBoxUv = (fineCell + 0.5) / fineGrid;
    vec2 fineUv = clamp(coverUv(fineBoxUv, uSize, max(uImageSize, vec2(1.0))), 0.0, 1.0);

    vec4 coarseColor = texture(uTexture, coarseUv);
    vec4 fineColor = texture(uTexture, fineUv);
    vec4 crispColor = texture(uTexture, uv);

    // Per-cell deterministic threshold on the fixed coarseGrid: strictly monotonic in progress!
    float threshold = hash21(coarseCell) * 0.60;
    float fineMask = smoothstep(threshold, threshold + 0.25, progress);
    float crispMask = smoothstep(threshold + 0.18, threshold + 0.40, progress);

    vec4 stage1 = mix(coarseColor, fineColor, fineMask);
    fragColor = mix(stage1, crispColor, crispMask);
  }
}
