extends RefCounted
## MB0 lab (not part of the game – the production web export excludes `lab/*`): reads the phone's
## gyroscope in the browser. Plan: project doc `claude/plan-mobile-bunker-battle.md`.
##
## The browser's `devicemotion` event gives the phone's TURNING SPEED (rotationRate, degrees per
## second) around the device's own axes: alpha = around z (out of the screen), beta = around x
## (the short edge in portrait), gamma = around y (the long edge). We use the speed, not the angle:
## no drift and no "recentre" button. iPhone asks permission, and only inside a real tap – so a
## DOM listener asks on the first tap anywhere (Godot handles its own input a frame later, too
## late for Safari). The same tap asks for full screen + landscape lock (Android).

const JS_SETUP := """
(function(){
  if (window.summaLab) { return; }
  var L = window.summaLab = {r:[0,0,0], n:0, perm:'not asked yet (tap the screen)', listening:false};
  function onMotion(e){ var r = e.rotationRate || {}; L.r = [r.alpha||0, r.beta||0, r.gamma||0]; L.n++; }
  function listen(){ if (!L.listening){ L.listening = true; window.addEventListener('devicemotion', onMotion); } }
  function onTap(){
    if (typeof DeviceMotionEvent !== 'undefined' && typeof DeviceMotionEvent.requestPermission === 'function') {
      if (L.perm !== 'granted') {
        DeviceMotionEvent.requestPermission().then(function(s){ L.perm = s; if (s === 'granted') { listen(); } })
          .catch(function(err){ L.perm = 'error: ' + err; });
      }
    } else if (typeof DeviceMotionEvent !== 'undefined') {
      L.perm = 'no permission needed'; listen();
    } else {
      L.perm = 'no motion sensor API';
    }
    var d = document.documentElement;
    if (!document.fullscreenElement && d.requestFullscreen) {
      d.requestFullscreen().then(function(){
        if (screen.orientation && screen.orientation.lock) { screen.orientation.lock('landscape').catch(function(){}); }
      }).catch(function(){});
    }
  }
  document.addEventListener('touchend', onTap);
  document.addEventListener('click', onTap);
})();
"""

const JS_READ := "(function(){var L=window.summaLab; if(!L){return '';} var a=(screen.orientation?screen.orientation.angle:(window.orientation||0)); return [L.r[0],L.r[1],L.r[2],a,L.n,L.perm].join('|');})()"

const JS_DEVICE := """
(function(){
  var out = [];
  out.push('Browser: ' + navigator.userAgent);
  out.push('Screen: ' + screen.width + 'x' + screen.height + ' CSS px, pixel ratio ' + window.devicePixelRatio + ', touch points ' + (navigator.maxTouchPoints||0));
  try {
    var gl = document.createElement('canvas').getContext('webgl2');
    if (!gl) { out.push('WebGL2: NOT available'); }
    else {
      var dbg = gl.getExtension('WEBGL_debug_renderer_info');
      out.push('GPU: ' + (dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER)));
      var f = [];
      if (gl.getExtension('WEBGL_compressed_texture_s3tc')) { f.push('S3TC'); }
      if (gl.getExtension('EXT_texture_compression_bptc')) { f.push('BPTC'); }
      if (gl.getExtension('WEBGL_compressed_texture_etc')) { f.push('ETC2'); }
      if (gl.getExtension('WEBGL_compressed_texture_astc')) { f.push('ASTC'); }
      out.push('Texture formats: ' + (f.length ? f.join(', ') : 'none'));
      out.push('Max texture size: ' + gl.getParameter(gl.MAX_TEXTURE_SIZE));
    }
  } catch (e) { out.push('WebGL check failed: ' + e); }
  out.push('Device memory: ' + (navigator.deviceMemory ? navigator.deviceMemory + ' GB' : 'n/a'));
  return out.join('\\n');
})()
"""

const JS_HEAP := "(function(){var m=performance.memory; return m ? Math.round(m.usedJSHeapSize/1048576)+' MB used / '+Math.round(m.jsHeapSizeLimit/1048576)+' MB limit' : 'n/a';})()"


static func setup() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(JS_SETUP, true)


## {rate = Vector3(alpha, beta, gamma) deg/s, angle = screen angle, events = count, perm = text}
static func read() -> Dictionary:
	var out := {"rate": Vector3.ZERO, "angle": 0, "events": 0, "perm": "not in a browser"}
	if not OS.has_feature("web"):
		return out
	var parts: PackedStringArray = str(JavaScriptBridge.eval(JS_READ, true)).split("|")
	if parts.size() < 6:
		return out
	out.rate = Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())
	out.angle = parts[3].to_int()
	out.events = parts[4].to_int()
	out.perm = parts[5]
	return out


## The phone's turning speed as look speed (radians per second): x = pitch (up +), y = yaw (left +).
## Phone held sideways: world up is along the device's x axis, the screen's right along ∓y.
## (A first guess from the spec – the lab's invert switches find the right signs on a real phone.)
static func look_rate(rate: Vector3, angle: int, invert_yaw: bool, invert_pitch: bool) -> Vector2:
	var side: float = -1.0 if (angle == 270 or angle == -90) else 1.0
	var yaw: float = deg_to_rad(rate.y) * side
	var pitch: float = -deg_to_rad(rate.z) * side
	if angle == 0 or angle == 180: # upright: up along y (gamma), right along x (beta)
		var s: float = 1.0 if angle == 0 else -1.0
		yaw = deg_to_rad(rate.z) * s
		pitch = deg_to_rad(rate.y) * s
	return Vector2(-pitch if invert_pitch else pitch, -yaw if invert_yaw else yaw)


static func device_text() -> String:
	if not OS.has_feature("web"):
		return "Not in a browser (%s)" % OS.get_name()
	return str(JavaScriptBridge.eval(JS_DEVICE, true))


static func heap_text() -> String:
	if not OS.has_feature("web"):
		return "n/a"
	return str(JavaScriptBridge.eval(JS_HEAP, true))
