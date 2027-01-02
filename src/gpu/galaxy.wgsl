// Baked once in galactic longitude and sine latitude. The heavy work is
// confined to the strip within 0.68 of the plane. The two ends wrap.
fn main() {
  let lon: f32 = screen.x*PI;
  var y: f32 = screen.y*.68;
  var d: vec3f = vec3f(sin(lon),0.,cos(lon))*sqrt(1. - y*y);
  d.y = y;
  let core: f32 = exp(5.3*(d.z - 1.));
  let bulge: f32 = exp(13.*(d.z - 1.) - 21.*y*y);
  let drift: vec3f = vec3f(fbm(d*4.),fbm(d*5. + vec3f(37.)),fbm(d*6. + vec3f(71.))) - vec3f(.5);
  let p: vec3f = d + .122*drift;
  let billow: f32 = fbm(p*17. + vec3f(45.));
  let knots: f32 = fbm(p*62. + vec3f(3.2*billow));
  let wisps: f32 = fbm(p*148. + vec3f(knots*2.7));
  let grain: f32 = noise(d*516.);
  let h: f32 = y + .049*drift.x + .048*(billow - .5);
  let cloud: f32 = .64*billow + .24*knots + .12*wisps;
  let band: f32 = exp(-abs(h)*(8.8 - 2.3*core));
  let thin: f32 = exp(-abs(h)*24.);
  // A ragged foreground rift splits near the centre. Absorption is
  // stronger in blue. The alpha channel also dims distant point sources.
  let ridge: f32 = y + .19*drift.y + .136*(billow - .5) + .047*(knots - .5);
  let fork: f32 = ridge - .064 - .079*drift.z - .055*(wisps - .5);
  let width: f32 = .012 + .044*smoothstep(.22,.69,cloud);
  let lanes: f32 = exp(-abs(ridge)/width) + .64*exp(-abs(fork)*44.);
  var opacity: f32 = lanes*(.36 + 3.9*smoothstep(.27,.67,knots*.56 + wisps*.24 + billow*.2));
  opacity += band*1.3*smoothstep(.4,.59,1. - cloud);
  // Fold fine dark filaments through the dusty arm. Use the same
  // transmission for background stars as for the diffuse sky.
  let strands = noise(p*vec3f(124.,286.,124.)+vec3f(3.2*wisps,knots,3.*billow));
  let splitLane = ridge+.032*(strands-.5)+.024*(knots-.5);
  let filament = exp(-abs(splitLane)*128.)*smoothstep(.27,.71,wisps);
  opacity += .98*filament+.43*lanes*(strands-.35);
  let passValue = exp(-max(0.,opacity)*vec3f(.78,1.,1.21));
  let glow: f32 = pow(max(.04,cloud*1.88),2.35)*(.55 + .84*wisps);
  let arms: vec3f = mix(vec3f(.12,.17,.254),vec3f(.287,.265,.258),core);
  var light: vec3f = arms*(.6*band + .34*thin)*glow;
  light += bulge*vec3f(.239,.167,.114)*(.42 + glow*.89);
  light *= .68 + .64*grain;
  let halo: vec3f = mix(vec3f(.036,.05,.083),vec3f(.114,.096,.087),core);
  // Small, tangled emission regions are embedded in the bright arms.
  let gas: f32 = fbm(d*33. + drift*2.2 + vec3f(19.));
  let nebula: f32 = smoothstep(.545,.71,gas + .195*(knots - .5));
  let shell: f32 = 1. - smoothstep(.003,.048,abs(gas - .634));
  let ionized: vec3f = mix(vec3f(.096,.029,.043),vec3f(.13,.052,.055),core);
  light += ionized*nebula*(.8+1.9*shell)*band*wisps*2.8;
  let clusters = smoothstep(.47,.83,knots+.32*(grain-.5))*band*thin;
  light += mix(vec3f(.074,.132,.245),vec3f(.214,.169,.136),core)*clusters;
  light += vec3f(.044,.083,.151)*shell*lanes*wisps*band;
  var col: vec3f = light*passValue + halo*exp(-abs(y)*5.)*(.25 + .85*billow)*sqrt(passValue);
  col *= 1. - smoothstep(.38,.66,abs(y));
  pixel = vec4f(vec3f(1.) - exp(-col*1.17),passValue.g);
}
