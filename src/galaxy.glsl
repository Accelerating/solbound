// Baked once in galactic longitude and sine latitude. The heavy work is
// confined to the strip within 0.68 of the plane. The two ends wrap.
void main(){
  float lon=screen.x*PI,y=screen.y*.68;
  vec3 d=vec3(sin(lon),0.,cos(lon))*sqrt(1.-y*y);
  d.y=y;
  float core=exp(5.3*(d.z-1.));
  float bulge=exp(13.*(d.z-1.)-21.*y*y);
  vec3 drift=vec3(fbm(d*4.),fbm(d*5.+37.),fbm(d*6.+71.))-.5;
  vec3 p=d+.122*drift;
  float billow=fbm(p*17.+45.);
  float knots=fbm(p*62.+3.2*billow);
  float wisps=fbm(p*148.+knots*2.7);
  float grain=noise(d*516.);
  float h=y+.049*drift.x+.048*(billow-.5);
  float cloud=.64*billow+.24*knots+.12*wisps;
  float band=exp(-abs(h)*(8.8-2.3*core));
  float thin=exp(-abs(h)*24.);
  // A ragged foreground rift splits near the centre. Absorption is
  // stronger in blue. The alpha channel also dims distant point sources.
  float ridge=y+.19*drift.y+.136*(billow-.5)+.047*(knots-.5);
  float fork=ridge-.064-.079*drift.z-.055*(wisps-.5);
  float width=.012+.044*smoothstep(.22,.69,cloud);
  float lanes=exp(-abs(ridge)/width)+.64*exp(-abs(fork)*44.);
  float opacity=lanes*(.36+3.9*smoothstep(.27,.67,knots*.56+wisps*.24+billow*.2));
  opacity+=band*1.3*smoothstep(.4,.59,1.-cloud);
  vec3 pass=exp(-opacity*vec3(.78,1.,1.21));
  float glow=pow(max(.04,cloud*1.88),2.35)*(.55+.84*wisps);
  vec3 arms=mix(vec3(.12,.17,.254),vec3(.287,.265,.258),core);
  vec3 light=arms*(.6*band+.34*thin)*glow;
  light+=bulge*vec3(.239,.167,.114)*(.42+glow*.89);
  light*=.68+.64*grain;
  vec3 halo=mix(vec3(.036,.05,.083),vec3(.114,.096,.087),core);
  // Small, tangled emission regions are embedded in the bright arms.
  float gas=fbm(d*33.+drift*2.2+19.);
  float nebula=smoothstep(.545,.71,gas+.195*(knots-.5));
  float shell=1.-smoothstep(.003,.048,abs(gas-.634));
  vec3 ionized=mix(vec3(.096,.029,.043),vec3(.13,.052,.055),core);
  light+=ionized*nebula*(.8+1.7*shell)*band*wisps*2.2;
  vec3 col=light*pass+halo*exp(-abs(y)*5.)*(.25+.85*billow)*sqrt(pass);
  col*=1.-smoothstep(.38,.66,abs(y));
  pixel=vec4(1.-exp(-col*1.17),pass.g);
}
