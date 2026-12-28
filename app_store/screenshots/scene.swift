//
//  scene.swift
//  The picture the camera shows in the App Store screenshots: painted wooden blocks on a
//  table, about 12 inches away, path traced so that no real photo is needed.
//
//  swift app_store/screenshots/scene.swift <out.jpg> [width] [samples]
//

import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

let shader = """
#include <metal_stdlib>
using namespace metal;

struct Settings { uint width, height, pass, samples; };

static uint next(thread uint &s) {
  s = s * 747796405u + 2891336453u;
  uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
  return (w >> 22u) ^ w;
}
static float rnd(thread uint &s) { return float(next(s) >> 8) / 16777216.0; }

static float hash(float3 p) {
  p = fract(p * 0.3183099 + 0.1); p *= 17.0;
  return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
static float noise(float3 x) {
  float3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash(i), hash(i + float3(1,0,0)), f.x),
                 mix(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y),
             mix(mix(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x),
                 mix(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y), f.z);
}
static float fbm(float3 p) {
  return 0.5 * noise(p) + 0.25 * noise(p * 2.03) + 0.125 * noise(p * 4.1) + 0.0625 * noise(p * 8.2);
}

static float box(float3 p, float3 half_, float r) {
  float3 q = abs(p) - half_ + r;
  return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}
static float drum(float3 p, float halfHeight, float radius, float r) {
  float2 d = float2(length(p.xz) - radius + r, abs(p.y) - halfHeight + r);
  return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - r;
}
static float3 turned(float3 p, float a) {
  float c = cos(a), s = sin(a);
  return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}
static float roof(float3 p, float halfWidth, float height, float halfDepth, float r) {
  float2 n = normalize(float2(height, halfWidth));
  float side = dot(float2(abs(p.x), p.y - height), n);
  float2 d = float2(max(side, -p.y) + r, abs(p.z) - halfDepth + r);
  return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - r;
}

// The nearest block, and which it is.
static float2 blocks(float3 p) {
  float2 best = float2(1e9, 0);
  float d = box(turned(p - float3(-2.0, 1.25, 0), 0.06), float3(1.25), 0.09);
  if (d < best.x) best = float2(d, 1);
  d = drum(p - float3(2.0, 1.25, 0.05), 1.25, 1.15, 0.08);
  if (d < best.x) best = float2(d, 2);
  d = box(turned(p - float3(0, 2.96, 0), -0.02), float3(3.6, 0.45, 1.2), 0.08);
  if (d < best.x) best = float2(d, 3);
  float3 q = turned(p - float3(-0.15, 4.26, 0), 0.05);
  d = max(box(q, float3(1.7, 0.85, 0.95), 0.08), 0.95 - length(float2(q.x, q.y + 0.85)));
  if (d < best.x) best = float2(d, 4);
  d = roof(turned(p - float3(-0.1, 5.12, 0), 0.02), 1.75, 1.25, 0.95, 0.06);
  if (d < best.x) best = float2(d, 5);
  d = length(p - float3(2.75, 0.95, 3.0)) - 0.95;
  if (d < best.x) best = float2(d, 6);
  d = box(turned(p - float3(-2.7, 0.75, 3.1), 0.55), float3(0.75), 0.08);
  if (d < best.x) best = float2(d, 7);
  q = turned(p - float3(0.15, 0.42, 3.9), -0.35);
  d = drum(q, 0.42, 0.95, 0.07);
  if (d < best.x) best = float2(d, 8);
  return best;
}
static float3 slope(float3 p) {
  float2 e = float2(0.0008, -0.0008);
  return normalize(e.xyy * blocks(p + e.xyy).x + e.yyx * blocks(p + e.yyx).x
                 + e.yxy * blocks(p + e.yxy).x + e.xxx * blocks(p + e.xxx).x);
}

struct Hit { float t; float3 n; int what; };

static Hit trace(float3 o, float3 d) {
  Hit hit = { 1e9, float3(0), -1 };
  if (d.y < 0) { hit.t = -o.y / d.y; hit.n = float3(0, 1, 0); hit.what = 0; }
  float wall = (-15.0 - o.z) / d.z;
  if (d.z < 0 && wall > 0 && wall < hit.t) { hit.t = wall; hit.n = float3(0, 0, 1); hit.what = 9; }
  float3 a = (float3(-4.2, -0.1, -1.7) - o) / d, b = (float3(4.2, 6.6, 5.2) - o) / d;
  float3 lo = min(a, b), hi = max(a, b);
  float t = max(max(lo.x, max(lo.y, lo.z)), 0.0), end = min(min(hi.x, min(hi.y, hi.z)), hit.t);
  for (int i = 0; i < 160 && t < end; i++) {
    float2 near = blocks(o + d * t);
    if (near.x < 0.0005) {
      hit.t = t; hit.n = slope(o + d * t); hit.what = int(near.y);
      break;
    }
    t += near.x;
  }
  return hit;
}

static float3 wood(float3 p, float3 light, float3 dark, float scale) {
  float3 q = float3(p.x * 0.12, p.y, p.z) * scale;
  float rings = fbm(q * 1.3 + 7.0) * 9.0;
  float grain = 0.5 + 0.5 * sin(rings * 6.28318);
  float fibre = noise(float3(p.x * 1.5, p.y * 38.0, p.z * 38.0));
  return mix(light, dark, clamp(0.45 * grain * grain + 0.35 * fibre, 0.0, 1.0));
}

static float3 colour(int what, float3 p, thread float &rough) {
  rough = 0.16;
  float wear = 0.92 + 0.16 * fbm(p * 2.2);
  switch (what) {
    case 0: {
      float plank = floor(p.z / 4.4 + 0.35), edge = abs(fract(p.z / 4.4 + 0.35) - 0.5);
      float3 c = wood(p + float3(plank * 17.0, plank * 5.0, 0), float3(0.50, 0.33, 0.19), float3(0.27, 0.155, 0.08), 1.5);
      rough = 0.3;
      return c * (0.86 + 0.24 * hash(float3(plank, 2, 5))) * (edge > 0.494 ? 0.3 : 1.0);
    }
    case 1: return float3(0.66, 0.075, 0.05) * wear;
    case 2: return float3(0.86, 0.50, 0.045) * wear;
    case 3: rough = 0.4; return wood(p + 3.0, float3(0.78, 0.58, 0.36), float3(0.56, 0.36, 0.19), 2.2);
    case 4: return float3(0.035, 0.20, 0.48) * wear;
    case 5: return float3(0.05, 0.34, 0.20) * wear;
    case 6: return float3(0.05, 0.42, 0.42) * wear;
    case 7: rough = 0.4; return wood(p.zyx + 11.0, float3(0.78, 0.58, 0.36), float3(0.56, 0.36, 0.19), 2.2);
    case 8: return float3(0.80, 0.24, 0.04) * wear;
    default: rough = 1.0; return float3(0.62, 0.63, 0.60) * (0.96 + 0.08 * fbm(p * 0.8));
  }
}

constant float3 windowAt = float3(-0.62, 0.62, 0.48);
constant float2 windowHalf = float2(0.30, 0.36);
constant float3 windowLight = float3(13.5, 12.6, 11.2);

static void windowAxes(thread float3 &c, thread float3 &u, thread float3 &v) {
  c = normalize(windowAt); u = normalize(cross(float3(0, 1, 0), c)); v = cross(c, u);
}
static float3 room(float3 d, bool withWindow) {
  float3 c, u, v; windowAxes(c, u, v);
  float along = dot(d, c);
  if (withWindow && along > 0) {
    float2 q = float2(dot(d, u), dot(d, v)) / along / windowHalf;
    if (all(abs(q) < 1.0) && min(abs(q.x), abs(q.y)) > 0.06) return windowLight;
  }
  return mix(float3(0.26, 0.23, 0.20), float3(0.52, 0.55, 0.60), 0.5 + 0.5 * d.y);
}

static float3 aroundNormal(float3 n, thread uint &s) {
  float z = 1.0 - 2.0 * rnd(s), a = 6.2831853 * rnd(s), r = sqrt(max(0.0, 1.0 - z * z));
  return normalize(n + 0.999 * float3(r * cos(a), r * sin(a), z));
}

static float3 radiance(float3 o, float3 d, thread uint &s) {
  float3 sum = 0, through = 1;
  bool seesWindow = true;
  float3 c, u, v; windowAxes(c, u, v);
  for (int bounce = 0; bounce < 5; bounce++) {
    Hit hit = trace(o, d);
    if (hit.what < 0) { sum += through * room(d, seesWindow); break; }
    float3 p = o + d * hit.t;
    float rough;
    float3 albedo = colour(hit.what, p, rough);
    float fresnel = 0.04 + 0.96 * pow(1.0 - max(0.0, -dot(d, hit.n)), 5.0);
    if (rough < 1.0 && rnd(s) < fresnel) {
      float3 to = reflect(d, hit.n);
      d = normalize(to + rough * rough * 1.6 * (aroundNormal(to, s) - to));
      if (dot(d, hit.n) <= 0) break;
      seesWindow = true;
    } else {
      through *= albedo;
      float2 q = (float2(rnd(s), rnd(s)) * 2.0 - 1.0) * windowHalf;
      float3 l = normalize(c + q.x * u + q.y * v);
      float facing = dot(l, hit.n);
      if (facing > 0) {
        Hit shade = trace(p + hit.n * 0.002, l);
        if (shade.what < 0 || shade.what == 9) {
          float along = dot(l, c), angle = 4.0 * windowHalf.x * windowHalf.y * along * along * along;
          sum += through * windowLight * facing * angle / M_PI_F;
        }
      }
      d = aroundNormal(hit.n, s);
      seesWindow = false;
    }
    o = p + hit.n * 0.002;
  }
  return min(sum, float3(12));
}

kernel void render(device float4 *sums [[buffer(0)]], constant Settings &set [[buffer(1)]],
                   uint2 at [[thread_position_in_grid]]) {
  uint s = (at.x * 1973u + at.y * 9277u + set.pass * 26699u) | 1u;
  for (int i = 0; i < 4; i++) next(s);
  float3 target = float3(0, 2.55, 1.1);
  float3 eye = target + 12.0 * normalize(float3(0.30, 0.56, 1.0));
  float3 f = normalize(target - eye), r = normalize(cross(f, float3(0, 1, 0))), up = cross(r, f);
  float3 total = 0;
  for (uint i = 0; i < set.samples; i++) {
    float2 px = (float2(at) + float2(rnd(s), rnd(s))) / float2(set.width, set.height) * 2.0 - 1.0;
    // The long side sees 67 degrees, as an iPhone's 1x camera does.
    float2 q = px * float2(0.75, -1.0) * tan(67.0 / 2.0 * M_PI_F / 180.0);
    float3 dir = normalize(f + q.x * r + q.y * up);
    float3 focus = eye + dir * (11.4 / dot(dir, f));
    float a = 6.2831853 * rnd(s), lens = 0.075 * sqrt(rnd(s));
    float3 from = eye + lens * (cos(a) * r + sin(a) * up);
    total += radiance(from, normalize(focus - from), s);
  }
  sums[at.y * set.width + at.x] += float4(total, float(set.samples));
}
"""

struct Settings { var width, height, pass, samples: UInt32 }

let arguments = CommandLine.arguments
guard arguments.count > 1 else { fatalError("usage: scene.swift <out.jpg> [width] [samples]") }
let width = arguments.count > 2 ? Int(arguments[2])! : 2016
let samples = arguments.count > 3 ? Int(arguments[3])! : 512
let height = width * 4 / 3

let device = MTLCreateSystemDefaultDevice()!
let library = try device.makeLibrary(source: shader, options: nil)
let pipeline = try device.makeComputePipelineState(function: library.makeFunction(name: "render")!)
let queue = device.makeCommandQueue()!
let sums = device.makeBuffer(length: width * height * 16, options: .storageModeShared)!

// Short passes, one at a time, so the screen stays usable while it renders.
let perPass = 4
for pass in 0..<max(1, samples / perPass) {
  var settings = Settings(width: UInt32(width), height: UInt32(height), pass: UInt32(pass),
                          samples: UInt32(perPass))
  let commands = queue.makeCommandBuffer()!
  let encoder = commands.makeComputeCommandEncoder()!
  encoder.setComputePipelineState(pipeline)
  encoder.setBuffer(sums, offset: 0, index: 0)
  encoder.setBytes(&settings, length: MemoryLayout<Settings>.stride, index: 1)
  encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                          threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
  encoder.endEncoding()
  commands.commit()
  commands.waitUntilCompleted()
  if let error = commands.error { fatalError("\(error)") }
}

/// Exposure, a filmic curve and sRGB.
func shown(_ linear: Float) -> UInt8 {
  let x = linear * 0.7
  let film = min(max((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0), 1)
  let coded = film <= 0.0031308 ? 12.92 * film : 1.055 * pow(film, 1 / 2.4) - 0.055
  return UInt8(coded * 255 + 0.5)
}
let light = sums.contents().bindMemory(to: SIMD4<Float>.self, capacity: width * height)
var pixels = [UInt8](repeating: 255, count: width * height * 4)
for i in 0..<width * height {
  let c = light[i] / light[i].w
  pixels[i * 4] = shown(c.x); pixels[i * 4 + 1] = shown(c.y); pixels[i * 4 + 2] = shown(c.z)
}
let image = CGImage(
  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
  space: CGColorSpace(name: CGColorSpace.sRGB)!,
  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
  provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false,
  intent: .defaultIntent)!
let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL,
                                          UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
guard CGImageDestinationFinalize(out) else { fatalError("could not write \(arguments[1])") }
