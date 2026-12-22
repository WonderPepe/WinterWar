class_name GyroInput
extends Node
## MB1: the phone's gyroscope aims (the mobile battle only – Player child "Gyro", made in code when
## `TouchControls.active`). Plan: project doc `claude/plan-mobile-bunker-battle.md` sections 10–12.
##
## The browser's `devicemotion` event gives the phone's TURNING SPEED (rotationRate, degrees per
## second). We use the speed, not the angle: no drift and no "recentre" button. Turning the phone
## 10° turns the look 10° (owner: the feel is OK), slower in the sights by the weapon's own factor
## (`PlayerInput.look_sensitivity_scale`, the same as the mouse).
## iPhone asks permission – only inside a real browser tap, so a DOM listener asks on the first tap
## anywhere (Godot handles its input a frame later, too late for Safari); the same tap asks for full
## screen + landscape lock (Android).

## true: rotationRate (alpha, beta, gamma) = turning around the device's (x, y, z) – the owner's
## phone in both Firefox and Chrome (MB0). false: the web standard (alpha = z, beta = x, gamma = y).
static var xyz_order: bool = true
static var gain: float = 1.0 ## 1 = turning the phone 10° turns the look 10°.

const JS_SETUP := """
(function(){
  if (window.summaMotion) { return; }
  var M = window.summaMotion = {r:[0,0,0], n:0, perm:'not asked yet', listening:false};
  // MB4c/MB4f: which axis order does this browser use? Android Chrome/Firefox: alpha/beta/gamma = the phone's
  // x/y/z; the web standard: z/x/y. Physics decides: seen from the phone, gravity turns as dg = -w x g when the
  // phone turns. The order whose turning speed explains how gravity really moved wins (vote +100 = x/y/z,
  // -100 = standard). Turning only round the up/down line moves gravity not at all: no vote until the phone
  // also tips a little (simulated: 6 400 runs, none wrong, decided in ~2-6 s of aiming).
  M.vote = 0; M.sx = 0; M.ss = 0; M.nx = 0; M.ns = 0; M.g0 = null;
  function onMotion(e){
    var r = e.rotationRate || {}; var a = r.alpha||0, b = r.beta||0, c = r.gamma||0; M.r = [a, b, c]; M.n++;
    var gi = e.accelerationIncludingGravity || {}; var G = [gi.x||0, gi.y||0, gi.z||0];
    var dt = e.interval || 16; if (dt > 1) { dt = dt / 1000; } // ms (the standard) or s (older Safari)
    if (M.g0 && M.vote === 0 && dt > 0 && dt < 0.2) {
      var g = M.g0, d = [G[0]-g[0], G[1]-g[1], G[2]-g[2]], k = Math.PI / 180 * dt;
      var score = function (w) {
        var p = [-(w[1]*g[2]-w[2]*g[1]), -(w[2]*g[0]-w[0]*g[2]), -(w[0]*g[1]-w[1]*g[0])];
        return [p[0]*d[0]+p[1]*d[1]+p[2]*d[2], Math.hypot(p[0],p[1],p[2]) * Math.hypot(d[0],d[1],d[2])];
      };
      var X = score([a*k, b*k, c*k]), S = score([b*k, c*k, a*k]);
      M.sx += X[0]; M.nx += X[1]; M.ss += S[0]; M.ns += S[1];
      if (Math.max(M.nx, M.ns) > 6.0) {
        var cx = Math.abs(M.sx) / M.nx, cs = Math.abs(M.ss) / M.ns;
        if (cx > 0.1 && cx > 4*cs) { M.vote = 100; } else if (cs > 0.1 && cs > 4*cx) { M.vote = -100; }
      }
    }
    M.g0 = G;
  }
  function listen(){ if (!M.listening){ M.listening = true; window.addEventListener('devicemotion', onMotion); } }
  function onTap(){
    if (typeof DeviceMotionEvent !== 'undefined' && typeof DeviceMotionEvent.requestPermission === 'function') {
      if (M.perm !== 'granted') {
        DeviceMotionEvent.requestPermission().then(function(s){ M.perm = s; if (s === 'granted') { listen(); } })
          .catch(function(err){ M.perm = 'error: ' + err; });
      }
    } else if (typeof DeviceMotionEvent !== 'undefined') {
      M.perm = 'no permission needed'; listen();
    } else {
      M.perm = 'no motion sensor API';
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

const JS_READ := "(function(){var M=window.summaMotion; if(!M){return '';} var a=(screen.orientation?screen.orientation.angle:(window.orientation||0)); var up=(window.matchMedia&&window.matchMedia('(orientation: portrait)').matches)?1:0; return [M.r[0],M.r[1],M.r[2],a,M.n,M.perm,M.vote,up].join('|');})()"

var input: PlayerInput
var player: Player


func _ready() -> void:
	player = get_parent() as Player
	input = player.get_node("PlayerInput") as PlayerInput
	setup()


## Installs the browser side once (safe to call again).
static func setup() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(JS_SETUP, true)


func _process(delta: float) -> void:
	if player.is_dead or player.is_bayoneted or (player.bayonet_death and player.bayonet_death.is_active()):
		return
	var g: Dictionary = read()
	var look: Vector2 = look_rate(g.rate, g.angle, order_from(g.vote)) * gain * input.look_sensitivity_scale
	if look.length() > 0.0001:
		input.add_look(look.x * delta, look.y * delta)


## {rate = Vector3(alpha, beta, gamma) deg/s, angle = screen angle, events = count, perm = text,
##  vote = axis-order votes (see order_from), upright = the browser says the phone is upright (portrait)}
static func read() -> Dictionary:
	var out := {"rate": Vector3.ZERO, "angle": 90, "events": 0, "perm": "not in a browser", "vote": 0, "upright": false}
	if not OS.has_feature("web"):
		return out
	var parts: PackedStringArray = str(JavaScriptBridge.eval(JS_READ, true)).split("|")
	if parts.size() < 6:
		return out
	out.rate = Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())
	out.angle = parts[3].to_int()
	out.events = parts[4].to_int()
	out.perm = parts[5]
	if parts.size() >= 8:
		out.vote = parts[6].to_int()
		out.upright = parts[7] == "1"
	return out


## MB4c/MB4f: the axis order this browser really uses, learned from how gravity moves while you aim (see the
## JS above); until it is clear, `xyz_order` (the owner's Android phone).
static func order_from(vote: int) -> bool:
	if vote >= 8:
		return true
	if vote <= -8:
		return false
	return xyz_order


## The phone's turning speed as look speed (radians per second): x = pitch (up +), y = yaw (left +).
## Phone held sideways (90°): world up is along the device's x axis, the screen's right along -y;
## 270°: the other way round. (Measured on the owner's phone in MB0.)
static func look_rate(rate: Vector3, angle: int, xyz: bool = true) -> Vector2:
	var dev: Vector3 = rate if xyz else Vector3(rate.y, rate.z, rate.x) # turning around device x, y, z (deg/s)
	var yaw: float = 0.0
	var pitch: float = 0.0
	match angle:
		90:
			yaw = deg_to_rad(dev.x)
			pitch = -deg_to_rad(dev.y)
		270, -90:
			yaw = -deg_to_rad(dev.x)
			pitch = deg_to_rad(dev.y)
		180:
			yaw = -deg_to_rad(dev.y)
			pitch = -deg_to_rad(dev.x)
		_: # upright: up along y, right along x
			yaw = deg_to_rad(dev.y)
			pitch = deg_to_rad(dev.x)
	return Vector2(pitch, yaw)
