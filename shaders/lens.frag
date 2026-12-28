#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform vec4 uBox;
uniform vec2 uShape;
uniform sampler2D uScene;
out vec4 fragColor;

vec4 readScene(vec2 p) {
  vec2 uv = clamp(p/uSize,0.5/uSize,1.0-0.5/uSize);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0-uv.y;
#endif
  return texture(uScene,uv);
}

void main(){
  vec2 pixel=FlutterFragCoord().xy;
  // Impeller can provide either a clipped surface or the entire render pass.
  vec2 origin=mix(uBox.xy,vec2(0.),step(abs(uSize-uBox.zw),vec2(2.)));
  vec2 halfBox=.5*uBox.zw;
  float px=uShape.y;
  float radius=min(uShape.x,min(halfBox.x,halfBox.y));
  vec2 local=pixel-origin-halfBox;
  vec2 q=abs(local)-halfBox+radius;
  vec2 corner=max(q,0.);
  float depth=radius-length(corner)-min(max(q.x,q.y),0.);
  float band=min(radius*.78,10.*px);
  if(depth>band || depth< -px || band<1.){fragColor=readScene(pixel);}else{
  vec2 n=sign(local)*corner/max(length(corner),.001);
  float t=clamp(1.-depth/band,0.,1.);
  // Refraction through a rounded rim. The flat middle does not bend light.
  float tilt=1.30*t*t;
  float bend=tan(tilt-asin(sin(tilt)/1.47))*band*1.17;
  vec2 sampleAt=pixel-n*bend;
  vec4 scene=readScene(sampleAt);
  vec2 split=n*t*t*px*.52;
  scene.r=readScene(sampleAt-split).r;
  scene.b=readScene(sampleAt+split).b;
  float rim=pow(abs(dot(n,vec2(-.5547,-.83205))),5.);
  float shine=rim*(.25*pow(t,6.)+.075*exp(-80.*(t-.55)*(t-.55)));
  fragColor=vec4(mix(scene.rgb,vec3(scene.a),shine),scene.a);
  }
}