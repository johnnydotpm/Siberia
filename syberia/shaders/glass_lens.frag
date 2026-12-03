#version 460 core

precision highp float;

#include <flutter/runtime_effect.glsl>

// The lens at the edge of a piece of drawn glass.
//
// Apple's Liquid Glass is thick at its rim: the last points before the edge
// do not show what lies under them, but what lies further in, squeezed and
// mirrored. The rim is shaped as the edge of a round cap: flat where the
// bending starts, steeper towards the edge, upright at the edge itself. How
// far a point reaches in follows that shape, so the bending sets in with no
// line where it starts and is strongest at the edge.
//
// This runs as a backdrop filter, before the glass's own blur and tint, so
// it only moves pixels around, and only inside the glass. Everything is
// measured in pixels of the picture the engine hands in.

// The size of that picture. The engine fills this in.
uniform vec2 u_size;
// The middle of the glass and half its width and height.
uniform vec2 u_center;
uniform vec2 u_half;
// The radius of its corners, as an Lp circle of norm u_power.
uniform float u_radius;
// How far from the edge the bending starts.
uniform float u_band;
// How far in the very edge reaches, in shares of u_radius: 1 reaches the
// spine of the glass, the line farthest from every edge, which mirrors
// what the rim shows. Below 0 the rim reaches out instead, past the edge,
// and what lies under the glass shows smaller, as through the knob of a
// switch held on iOS 26.
uniform float u_fold;
// How much the rim parts the colours, as thick glass does: red bent a
// little more than green, blue a little less. 0 keeps them together.
uniform float u_disperse;
// The norm of the corners: 2 for circles, 3 for Flutter's superellipse.
uniform float u_power;
// How much the rim bends along the straight sides, against the corners.
uniform float u_straight;

uniform sampler2D u_backdrop;

out vec4 frag_color;

void main() {
  vec2 here = FlutterFragCoord().xy;
  vec2 from_center = here - u_center;
  // The nearest point of the spine, and the way from there to this pixel.
  vec2 reach = max(u_half - u_radius, 0.0);
  vec2 spine = clamp(from_center, -reach, reach);
  vec2 out_from_spine = from_center - spine;
  vec2 away = abs(out_from_spine);
  float distance;
  vec2 outwards;
  if (u_power <= 2.0) {
    distance = length(away);
    outwards = away / max(distance, 0.0001);
  } else {
    vec2 powered = pow(max(away, vec2(0.0001)), vec2(u_power));
    distance = pow(powered.x + powered.y, 1.0 / u_power);
    // Square to the edge: the way the distance grows fastest.
    outwards = normalize(pow(max(away, vec2(0.0001)), vec2(u_power - 1.0)));
  }
  outwards *= sign(out_from_spine + vec2(0.00001));
  float depth = u_radius - distance;
  // Flutter up to 3.44 handed such a picture over upside down on OpenGL ES,
  // and its documentation still says to turn it there. Later versions, which
  // this app is built with, keep it upright on every backend.
  if (depth < 0.0 || depth >= u_band) {
    // Outside the glass nothing is bent: the blur after the lens reaches
    // out there, and must find the page.
    frag_color = texture(u_backdrop, here / u_size);
    return;
  }
  float rise = 1.0 - depth / max(u_band, 0.001);
  float cap = 1.0 - sqrt(max(1.0 - rise * rise, 0.0));
  // 0 along a straight side, 1 halfway round a corner.
  float corner = clamp((1.0 - max(abs(outwards.x), abs(outwards.y))) /
                     (1.0 - 0.70710678),
                 0.0, 1.0);
  float share = mix(u_straight, 1.0, smoothstep(0.0, 1.0, corner));
  float shift = u_fold * u_radius * cap * share;
  vec4 colour = texture(u_backdrop, (here - outwards * shift) / u_size);
  // Only the bent rim parts the colours: elsewhere one reading does.
  if (u_disperse > 0.0 && abs(shift) > 0.01) {
    colour.r = texture(
        u_backdrop, (here - outwards * shift * (1.0 + u_disperse)) / u_size).r;
    colour.b = texture(
        u_backdrop, (here - outwards * shift * (1.0 - u_disperse)) / u_size).b;
  }
  frag_color = colour;
}
