// Portions from shader-skills, https://github.com/gokayfem/shader-skills
// MIT License
//
// Copyright (c) 2026 gokayfem
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Coastal Water 的有限水深波、介面反射与水体吸收。
float waterDispersion(float k, float depth, float gravity) {
    k = max(k,0.0);
    float e = exp(-2.0*k*max(depth,0.0));
    return sqrt(max(gravity,0.0)*k*(1.0-e)/(1.0+e));
}

vec4 waterWaveD(vec2 xz, float time, vec2 direction, float wavelength, float amplitude, float depth, float footprint) {
    float dl = length(direction);
    vec2 dir = dl>0.000001 ? direction/dl : vec2(1.0,0.0);
    float lengthM = max(wavelength,0.0001);
    float k = TAU/lengthM;
    float keep = smoothstep(2.0,6.0,lengthM/max(footprint,0.000001));
    float phase = k*dot(dir,xz)-waterDispersion(k,depth,9.81)*time;
    float h = amplitude*keep*sin(phase);
    return vec4(h, amplitude*keep*k*cos(phase)*dir, -k*k*h);
}

float fresnelDielectric(float cosIncident, float etaIncident, float etaTransmitted) {
    float ci = clamp(abs(cosIncident),0.0,1.0);
    float ei = max(etaIncident,0.000001), et = max(etaTransmitted,0.000001);
    if (abs(ei-et)<0.0000001) return 0.0;
    float sinT2 = (ei*ei)/(et*et)*max(0.0,1.0-ci*ci);
    if (sinT2>=1.0) return 1.0;
    float ct = sqrt(max(0.0,1.0-sinT2));
    float rs = (ei*ci-et*ct)/max(ei*ci+et*ct,0.000001);
    float rp = (et*ci-ei*ct)/max(et*ci+ei*ct,0.000001);
    return clamp(0.5*(rs*rs+rp*rp),0.0,1.0);
}

vec3 beerTransmittance(vec3 extinction, float pathLength) {
    return exp(-max(extinction,vec3(0.0))*max(pathLength,0.0));
}

float water_detail_fade(vec2 position, vec4 bounds, float feather) {
	vec2 inside = min(position-bounds.xy,bounds.zw-position);
	return smoothstep(0.0,feather,min(inside.x,inside.y));
}

float ink_band(float value, float center, float feather) {
	float width = max(feather, 0.70 * fwidth(value));
	return smoothstep(center - width, center + width, value);
}

float ink_contour(float facing) {
	float width = clamp(1.45 * fwidth(facing), .128, .29);
	return 1.0 - smoothstep(width * .38, width, facing);
}

// Shader-art-coding: NaN-safe vector/angle helpers, integer PCG hashes, and TPDF dithering.
vec3 safe_normalize(vec3 v) {
	float len2 = dot(v, v);
	return len2 > 1e-8 ? v * inversesqrt(len2) : vec3(0.0, 1.0, 0.0);
}

float safe_atan2(float y, float x) {
	return (x * x + y * y) > 1e-10 ? atan(y, x) : 0.0;
}

uint pcg_hash(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float hash12(vec2 p) {
	ivec2 ip = ivec2(floor(p));
	uint h = pcg_hash(uint(ip.x) ^ pcg_hash(uint(ip.y)));
	return float(h) * (1.0 / 4294967295.0);
}

float interleaved_gradient_noise(vec2 frag_xy) {
	return fract(52.9829189 * fract(dot(floor(frag_xy), vec2(0.06711056, 0.00583715))));
}

vec3 dither_tpdf(vec3 color, vec2 frag_xy) {
	float n1 = interleaved_gradient_noise(frag_xy);
	float n2 = interleaved_gradient_noise(frag_xy + vec2(17.0, 31.0));
	float tri = n1 - n2;
	return max(color + vec3(tri * (1.0 / 255.0)), vec3(0.0));
}

// Filtered shallow-water caustics (distance-attenuated by footprint to prevent aliasing).
float water_caustics(vec2 xz, float time, float footprint) {
	float keep = 1.0 - smoothstep(0.04, 0.28, footprint);
	if (keep <= 0.001) return 0.0;
	vec2 p1 = xz * 1.45 + vec2(time * 0.24, -time * 0.31);
	vec2 p2 = xz * 2.15 + vec2(-time * 0.29, time * 0.19);
	float w1 = sin(p1.x + sin(p1.y * 1.3)) * cos(p1.y - cos(p1.x * 1.1));
	float w2 = sin(p2.x - cos(p2.y * 1.2)) * cos(p2.y + sin(p2.x * 1.4));
	float ridge = 1.0 - abs(w1 * 0.55 + w2 * 0.45);
	return pow(clamp(ridge, 0.0, 1.0), 4.0) * keep;
}

// Smooth bilinear PCG value noise (GPU-consistent across desktop & mobile).
float ink_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Procedural Xuan-paper fiber texture (anisotropic mulberry fibers + fine mineral flecks).
float xuan_paper_grain(vec2 p) {
	float long_fiber = ink_value_noise(p * vec2(0.32, 1.85));
	float cross_fiber = ink_value_noise(p * vec2(1.55, 0.42) + vec2(19.3, 7.1));
	float fleck = ink_value_noise(p * 3.1 + vec2(43.7, 11.9));
	return (long_fiber * 0.48 + cross_fiber * 0.34 + fleck * 0.18) - 0.5;
}

// Calligraphic variable-width ink contour: thin/broken on lit side, bold loaded ink on shadow side.
float ink_calligraphic_contour(float facing, float ndotl, vec3 world_pos) {
	float fw = fwidth(facing);
	float brush_press = ink_value_noise(world_pos.xy * 4.5 + world_pos.zy * 3.7);
	float shadow_bias = 1.0 - smoothstep(-0.25, 0.62, ndotl);
	float pressure = mix(0.68, 1.38, shadow_bias) * mix(0.82, 1.18, brush_press);
	float width = clamp(1.45 * fw * pressure, 0.095, 0.34);
	float line = 1.0 - smoothstep(width * 0.34, width, facing);
	// Subtle dry-brush break on strongly sunlit outer edges.
	float dry_break = mix(1.0, smoothstep(0.22, 0.68, brush_press), smoothstep(0.35, 0.85, ndotl) * 0.52);
	return line * dry_break;
}
