extends Node
## Runtime navigation. Bakes one mesh for soldiers and (when the map has vehicle pads) a wider one for hulls,
## on a worker thread, from the static colliders under kit.body. Paths are served from a budgeted queue.
const FOOT := 0
const HULL := 1
const BUDGET_USEC := 900      # time allowed for queued path queries per physics tick
const MAX_PER_TICK := 6
const GRID := 0.5             # cell size of the walkable height grid

var match_node: Node
var bake_ms := 0
var stats := {"polys": 0, "hull_polys": 0, "islands_dropped": 0, "links": 0, "unreachable_posts": []}

var _maps: Array[RID] = [RID(), RID()]
var _regions: Array[RID] = [RID(), RID()]
var _links: Array[RID] = []
var _grids: Array = [{}, {}]            # kind -> {x,z,w,h,base:heights (INF = no floor),more:{index: [heights of other storeys]}}
var _meshes: Array = [null, null]      # keep references alive while the server uses them
var _ready_flags := [false, false]
var _want_hull := false
var _started := false
var _task := -1
var _t0 := 0
var _queue: Array = []                 # [kind, from, to, Callable, owner_id]
var _pending := {}                     # owner_id -> true

func setup(m: Node) -> void:
	match_node = m
	process_physics_priority = -20
	_try_start()

func _ready() -> void:
	_try_start()

func is_ready() -> bool:
	return _ready_flags[FOOT]

func hull_ready() -> bool:
	return _ready_flags[HULL]

## Immediate query. Prefer request() from gameplay code. Falls back to a straight line.
func path(from: Vector3, to: Vector3, kind := FOOT) -> PackedVector3Array:
	if kind == HULL and not _ready_flags[HULL]: kind = FOOT
	if not _ready_flags[kind]: return PackedVector3Array([from, to])
	var p := NavigationServer3D.map_get_path(_maps[kind], from, to, true)
	if p.size() < 2: return PackedVector3Array([from, to])
	return p

## Queue a path query; cb receives a PackedVector3Array a few ticks later. One pending query per owner_id: a newer one replaces it.
func request(owner_id: int, from: Vector3, to: Vector3, cb: Callable, kind := FOOT) -> void:
	if _pending.has(owner_id):
		for q in _queue:
			if q[4] == owner_id:
				q[0] = kind; q[1] = from; q[2] = to; q[3] = cb
				return
	_pending[owner_id] = true
	_queue.append([kind, from, to, cb, owner_id])

func cancel(owner_id: int) -> void:
	if not _pending.has(owner_id): return
	_pending.erase(owner_id)
	for i in _queue.size():
		if _queue[i][4] == owner_id:
			_queue.remove_at(i)
			return

func queue_size() -> int:
	return _queue.size()

## Nearest walkable point (returns pos unchanged while the mesh is still baking).
## Answered from the height grid when something walkable is within a couple of metres; only far misses ask the server.
func closest(pos: Vector3, kind := FOOT) -> Vector3:
	if kind == HULL and not _ready_flags[HULL]: kind = FOOT
	if not _ready_flags[kind]: return pos
	var h := floor_at(pos, 3.0, kind)
	if h != INF: return Vector3(pos.x, h, pos.z)
	for r: float in [0.5, 1.0, 1.6, 2.4]:
		for i in 8:
			var a := i * TAU / 8.0 + r
			var p := Vector3(pos.x + cos(a) * r, pos.y, pos.z + sin(a) * r)
			h = floor_at(p, 3.0, kind)
			if h != INF: return Vector3(p.x, h, p.z)
	return NavigationServer3D.map_get_closest_point(_maps[kind], pos)

## Height of the walkable floor at x,z nearest to pos.y, or INF when there is none within max_dy. Costs about a microsecond.
func floor_at(pos: Vector3, max_dy := 2.2, kind := FOOT) -> float:
	var g: Dictionary = _grids[kind]
	if g.is_empty(): return INF
	var ix := int(floorf((pos.x - g.x) / GRID)); var iz := int(floorf((pos.z - g.z) / GRID))
	if ix < 0 or iz < 0 or ix >= g.w or iz >= g.h: return INF
	var i: int = iz * int(g.w) + ix
	var y: float = g.base[i]
	if y == INF: return INF
	var best := y if absf(y - pos.y) <= max_dy else INF
	if g.more.has(i):
		for y2: float in g.more[i]:
			if absf(y2 - pos.y) <= max_dy and absf(y2 - pos.y) < absf(best - pos.y): best = y2
	return best

func on_mesh(pos: Vector3, tolerance := 0.9, kind := FOOT) -> bool:
	if not _ready_flags[kind]: return true
	if floor_at(pos, 2.2, kind) != INF: return true
	if tolerance < 0.5: return false
	for i in 6:
		var a := i * TAU / 6.0
		if floor_at(pos + Vector3(cos(a), 0, sin(a)) * tolerance, 2.2, kind) != INF: return true
	return false

## Random walkable point in a ring around pos.
func random_near(pos: Vector3, radius: float, min_radius := 0.0, kind := FOOT) -> Vector3:
	for i in 4:
		var a := randf() * TAU
		var r := lerpf(min_radius, radius, sqrt(randf()))
		var p := pos + Vector3(cos(a) * r, 0.5, sin(a) * r)
		var c := closest(p, kind)
		if absf(c.y - pos.y) < maxf(3.0, r * 0.7) and Vector2(c.x - p.x, c.z - p.z).length() < 2.0: return c
	return closest(pos, kind)

# ---------------------------------------------------------------- baking
func _try_start() -> void:
	if _started or match_node == null or not is_inside_tree(): return
	var kit = match_node.get("kit")
	if kit == null or not is_instance_valid(kit.body) or not kit.body.is_inside_tree(): return
	if kit.body.get_child_count() == 0: return
	_started = true
	_t0 = Time.get_ticks_msec()
	_want_hull = not kit.vehicle_pads.is_empty()
	var size: float = maxf(kit.bounds.size.x, kit.bounds.size.z)
	var foot := _settings(kit, 0.25 if size <= 170.0 else (0.3 if size <= 240.0 else 0.4), 0.25, 0.5, 1.8, 48.0)
	var hull := _settings(kit, 0.5, 0.25, 2.0, 3.0, 36.0)
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(foot, src, kit.body)
	var anchors := PackedVector3Array()
	for p in kit.posts: anchors.append(p.pos)
	var pads := PackedVector3Array()
	for p in kit.vehicle_pads:
		if p.get("class", "") != "flyer": pads.append(p.pos)
	_task = WorkerThreadPool.add_task(_bake.bind(foot, hull, src, anchors, pads, float(kit.kill_y)), false, "nav bake")

func _settings(kit, cell: float, cell_h: float, radius: float, height: float, slope: float) -> NavigationMesh:
	var n := NavigationMesh.new()
	n.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	n.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	n.geometry_collision_mask = 1
	n.cell_size = cell; n.cell_height = cell_h
	n.agent_radius = ceilf(radius / cell - 0.001) * cell
	n.agent_height = ceilf(height / cell_h) * cell_h
	n.agent_max_climb = 0.5
	n.agent_max_slope = slope
	n.region_min_size = 6.0
	n.region_merge_size = 20.0
	n.edge_max_error = 1.2
	n.edge_max_length = 0.0
	n.detail_sample_distance = 6.0
	n.detail_sample_max_error = 1.0
	# Stay a little inside the play area: units outside the bounds are killed.
	var b: AABB = kit.bounds
	var inset := minf(3.0, b.size.x * 0.05)
	n.filter_baking_aabb = AABB(b.position + Vector3(inset, 0, inset), b.size - Vector3(inset * 2.0, 0, inset * 2.0))
	return n

## Runs on a worker thread: touches only its arguments.
func _bake(foot: NavigationMesh, hull: NavigationMesh, src: NavigationMeshSourceGeometryData3D, anchors: PackedVector3Array, pads: PackedVector3Array, kill_y: float) -> void:
	NavigationServer3D.bake_from_source_geometry_data(foot, src)
	var res := _prune(foot, anchors, kill_y, true)
	_install.call_deferred(FOOT, res)
	if not pads.is_empty():
		NavigationServer3D.bake_from_source_geometry_data(hull, src)
		var all := pads.duplicate()
		all.append_array(anchors)
		_install.call_deferred(HULL, _prune(hull, all, kill_y, false))
	else:
		_finish_task.call_deferred()

## Voxel baking also produces floors inside solid props and on unreachable roofs. Keep only islands that hold a post or pad,
## and bridge islands that hold posts but do not touch (ledges you can drop or hop across).
func _prune(nm: NavigationMesh, anchors: PackedVector3Array, kill_y: float, bridge: bool) -> Dictionary:
	var verts := nm.get_vertices()
	var pc := nm.get_polygon_count()
	var out := {"mesh": nm, "links": [], "dropped": 0, "lost": []}
	if pc == 0: return out
	var parent := PackedInt32Array(); parent.resize(pc)
	for i in pc: parent[i] = i
	var ids := {}                       # welded vertex -> id
	var vid := PackedInt32Array(); vid.resize(verts.size())
	for i in verts.size():
		var k := Vector3i((verts[i] * 20.0).round())
		if not ids.has(k): ids[k] = ids.size()
		vid[i] = ids[k]
	var edges := {}
	var polys := []
	for i in pc:
		var p := nm.get_polygon(i)
		polys.append(p)
		for j in p.size():
			var a := vid[p[j]]; var b := vid[p[(j + 1) % p.size()]]
			var ek := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(ek):
				_union(parent, i, edges[ek])
			else: edges[ek] = i
	var area := {}
	var low := {}
	for i in pc:
		var r := _root(parent, i)
		var p: PackedInt32Array = polys[i]
		var ar := 0.0
		for j in range(1, p.size() - 1):
			ar += (verts[p[j]] - verts[p[0]]).cross(verts[p[j + 1]] - verts[p[0]]).length() * 0.5
		area[r] = area.get(r, 0.0) + ar
		low[r] = minf(low.get(r, INF), verts[p[0]].y)
	var keep := {}
	for a in anchors:
		var best := -1; var bd := 5.0
		for i in pc:
			var d := _poly_dist(verts, polys[i], a)
			if d < bd: bd = d; best = _root(parent, i)
		if best < 0: out.lost.append(a)
		else: keep[best] = true
	if keep.is_empty():
		var big := -1
		for r in area:
			if big < 0 or area[r] > area[big]: big = r
		keep[big] = true
	# Large open areas next to kept ground are worth linking (lower pits, upper terraces).
	if bridge:
		var groups := keep.keys()
		for r in area:
			if not keep.has(r) and area[r] > 60.0 and low[r] > kill_y + 1.0: groups.append(r)
		if groups.size() > 1:
			var linked := _bridge(verts, polys, parent, vid, edges, groups, keep)
			out.links = linked
	var seen := {}
	for i in pc: seen[_root(parent, i)] = true
	out.dropped = seen.size() - keep.size()
	nm.clear_polygons()
	var kept := []
	for i in pc:
		if keep.has(_root(parent, i)):
			nm.add_polygon(polys[i]); kept.append(polys[i])
	out["grid"] = _rasterise(verts, kept)
	return out

## Scan-converts the walkable polygons into a grid of floor heights.
func _rasterise(verts: PackedVector3Array, polys: Array) -> Dictionary:
	if polys.is_empty(): return {}
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for p: PackedInt32Array in polys:
		for i in p:
			lo.x = minf(lo.x, verts[i].x); lo.y = minf(lo.y, verts[i].z)
			hi.x = maxf(hi.x, verts[i].x); hi.y = maxf(hi.y, verts[i].z)
	var w := int((hi.x - lo.x) / GRID) + 2; var h := int((hi.y - lo.y) / GRID) + 2
	var base := PackedFloat32Array(); base.resize(w * h); base.fill(INF)
	var more := {}
	for p: PackedInt32Array in polys:
		var n := Vector3.ZERO
		var z0 := INF; var z1 := -INF
		var a: Vector3 = verts[p[0]]
		for j in p.size():
			z0 = minf(z0, verts[p[j]].z); z1 = maxf(z1, verts[p[j]].z)
			if j > 0 and j < p.size() - 1: n += (verts[p[j]] - a).cross(verts[p[j + 1]] - a)
		if absf(n.y) < 0.0001: continue
		for iz in range(maxi(0, int(ceilf((z0 - lo.y) / GRID - 0.5))), mini(h - 1, int(floorf((z1 - lo.y) / GRID - 0.5))) + 1):
			var z := lo.y + (iz + 0.5) * GRID
			var x0 := INF; var x1 := -INF
			for j in p.size():
				var u: Vector3 = verts[p[j]]; var v: Vector3 = verts[p[(j + 1) % p.size()]]
				if (u.z <= z) == (v.z <= z): continue
				var x := u.x + (v.x - u.x) * (z - u.z) / (v.z - u.z)
				x0 = minf(x0, x); x1 = maxf(x1, x)
			if x0 == INF: continue
			for ix in range(maxi(0, int(ceilf((x0 - lo.x) / GRID - 0.5))), mini(w - 1, int(floorf((x1 - lo.x) / GRID - 0.5))) + 1):
				var x := lo.x + (ix + 0.5) * GRID
				var y := a.y - (n.x * (x - a.x) + n.z * (z - a.z)) / n.y
				var i := iz * w + ix
				if base[i] == INF: base[i] = y
				elif absf(base[i] - y) > 1.0:
					if not more.has(i): more[i] = [y]
					else: more[i].append(y)
	return {"x": lo.x, "z": lo.y, "w": w, "h": h, "base": base, "more": more}

func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i: i = parent[i]
	return i

func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := a
	while parent[ra] != ra:
		parent[ra] = parent[parent[ra]]
		ra = parent[ra]
	var rb := b
	while parent[rb] != rb:
		parent[rb] = parent[parent[rb]]
		rb = parent[rb]
	if ra != rb: parent[rb] = ra

func _poly_dist(verts: PackedVector3Array, p: PackedInt32Array, q: Vector3) -> float:
	var flat := PackedVector2Array(); var y := 0.0; var near := INF
	for i in p:
		flat.append(Vector2(verts[i].x, verts[i].z)); y += verts[i].y
	y /= p.size()
	var f := Vector2(q.x, q.z)
	if Geometry2D.is_point_in_polygon(f, flat): near = 0.0
	else:
		for i in flat.size():
			near = minf(near, f.distance_to(Geometry2D.get_closest_point_to_segment(f, flat[i], flat[(i + 1) % flat.size()])))
	return near + maxf(0.0, absf(y - q.y) - 1.0)

## Greedy: grow a connected set of islands by the cheapest hop until nothing else can be joined.
func _bridge(verts: PackedVector3Array, polys: Array, parent: PackedInt32Array, _vid: PackedInt32Array, _edges: Dictionary, groups: Array, keep: Dictionary) -> Array:
	var pts := {}                        # group -> Array[Vector3] edge samples
	for g in groups: pts[g] = []
	for i in polys.size():
		var r := _root(parent, i)
		if not pts.has(r): continue
		var p: PackedInt32Array = polys[i]
		for j in p.size():
			var a := verts[p[j]]; var b := verts[p[(j + 1) % p.size()]]
			var n := clampi(int(a.distance_to(b) / 2.5), 1, 12)
			for k in n: pts[r].append(a.lerp(b, float(k) / n))
	const CELL := 5.0
	var hash_ := {}
	for g in groups:
		for v: Vector3 in pts[g]:
			var k := Vector2i(int(floorf(v.x / CELL)), int(floorf(v.z / CELL)))
			if not hash_.has(k): hash_[k] = []
			hash_[k].append([v, g])
	var best := {}                       # pair -> [cost, from, to]
	for g in groups:
		for v: Vector3 in pts[g]:
			var k := Vector2i(int(floorf(v.x / CELL)), int(floorf(v.z / CELL)))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for e in hash_.get(k + Vector2i(dx, dz), []):
						if e[1] <= g: continue
						var w: Vector3 = e[0]
						var flat := Vector2(v.x - w.x, v.z - w.z).length()
						var dy := absf(v.y - w.y)
						if flat > 5.0 or dy > 9.0: continue
						var cost := flat + dy * 0.6
						var pk := Vector2i(g, e[1])
						if not best.has(pk) or cost < best[pk][0]: best[pk] = [cost, v, w]
	var links := []
	var joined := {}
	var start: int = keep.keys()[0]
	joined[start] = true
	while true:
		var pick = null; var pc := INF
		for pk: Vector2i in best:
			if joined.has(pk.x) == joined.has(pk.y): continue
			if best[pk][0] < pc: pc = best[pk][0]; pick = pk
		if pick == null: break
		var l: Array = best[pick]
		var hop := absf(l[1].y - l[2].y) < 1.3
		var hi: Vector3 = l[1] if l[1].y >= l[2].y else l[2]
		var lo: Vector3 = l[2] if l[1].y >= l[2].y else l[1]
		var other: int = pick.y if joined.has(pick.x) else pick.x
		joined[other] = true
		# One-way drops into an area with no way back out are only allowed when a post lives there.
		if hop or keep.has(other):
			keep[other] = true
			links.append([hi, lo, hop])
	return links

func _install(kind: int, res: Dictionary) -> void:
	if kind == HULL or not _want_hull: _finish_task()
	if not is_inside_tree(): return
	var nm: NavigationMesh = res.mesh
	if nm.get_polygon_count() == 0:
		push_warning("nav: empty navigation mesh (kind %d)" % kind)
		return
	# Stacked props give a few duplicate edges; the server skips them safely, so keep the log quiet.
	ProjectSettings.set_setting("navigation/3d/warnings/navmesh_edge_merge_errors", false)
	var m := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(m, nm.cell_size)
	NavigationServer3D.map_set_cell_height(m, nm.cell_height)
	NavigationServer3D.map_set_edge_connection_margin(m, nm.cell_size)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(m, 0.1)
	NavigationServer3D.map_set_link_connection_radius(m, 1.2)
	NavigationServer3D.map_set_active(m, true)
	var r := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(r, m)
	NavigationServer3D.region_set_navigation_mesh(r, nm)
	for l in res.links:
		var k := NavigationServer3D.link_create()
		NavigationServer3D.link_set_map(k, m)
		NavigationServer3D.link_set_start_position(k, l[0])
		NavigationServer3D.link_set_end_position(k, l[1])
		NavigationServer3D.link_set_bidirectional(k, l[2])
		NavigationServer3D.link_set_enter_cost(k, 6.0)
		_links.append(k)
	_maps[kind] = m; _regions[kind] = r; _meshes[kind] = nm; _grids[kind] = res.get("grid", {})
	if kind == FOOT:
		stats.polys = nm.get_polygon_count(); stats.islands_dropped = res.dropped
		stats.links = res.links.size(); stats.unreachable_posts = res.lost
		for a in res.lost: push_warning("nav: no walkable ground near post at %s" % a)
	else: stats.hull_polys = nm.get_polygon_count()

func _finish_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	bake_ms = Time.get_ticks_msec() - _t0

func _physics_process(_dt: float) -> void:
	if not _started: _try_start()
	for k in 2:
		if not _ready_flags[k] and _maps[k].is_valid() and NavigationServer3D.map_get_iteration_id(_maps[k]) > 1:
			_ready_flags[k] = true
	if _queue.is_empty(): return
	var t := Time.get_ticks_usec()
	var n := 0
	while not _queue.is_empty() and n < MAX_PER_TICK:
		var q: Array = _queue.pop_front()
		_pending.erase(q[4])
		var cb: Callable = q[3]
		if cb.is_valid():
			cb.call(path(q[1], q[2], q[0]))
			n += 1
		if Time.get_ticks_usec() - t > BUDGET_USEC: break

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for l in _links: NavigationServer3D.free_rid(l)
	for r in _regions: if r.is_valid(): NavigationServer3D.free_rid(r)
	for m in _maps: if m.is_valid(): NavigationServer3D.free_rid(m)
	_links.clear(); _queue.clear(); _pending.clear()
	_regions = [RID(), RID()]; _maps = [RID(), RID()]
	_ready_flags = [false, false]
