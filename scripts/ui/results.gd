extends "res://scripts/ui/screen.gd"
## After a battle: outcome, both rosters, and (in a campaign) what changed on the table.
const State := preload("res://scripts/ui/campaign_state.gd")
var _campaign := false
var _news := ""

func build() -> void:
	var r := payload; var cfg: Dictionary = r.get("cfg", Kit.last_match.get("cfg", {})); var me: int = int(r.get("player_team", cfg.get("player_team", 0))); var w := int(r.get("winner", -1))
	var f: Array = r.get("factions", cfg.get("factions", ["concord", "syndicate"])); var won := w == me; var s := State.read()
	if not s.is_empty() and s.live and s.target == r.get("map", ""): _campaign = true; back_to = "campaign"; s = State.resolve(s, won); _news = (str(s.log[1]) + " " if s.log.size() > 1 else "") + str(s.log[0])
	add_child(TableBg.new(Vector4(-0.1, 0.2, 1.1, 1.1), 0.5, 11.0 if won else 14.0)); var m := MarginContainer.new(); Kit.full(m); add_child(m)
	for k in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + k, 40 if k in ["left", "right"] else 24)
	var v := Kit.vbox(12); m.add_child(v); var name_w: String = Data.FACTIONS[f[w]].name if w >= 0 else ""
	var head := "Nobody holds the field" if w < 0 else ("%s victory" % name_w if me < 0 else ("Victory" if won else "Defeat"))
	var hd := Kit.hbox(20); v.add_child(hd); hd.add_child(Kit.label(head, 48, Kit.CHALK if won or me < 0 else Kit.MUTED, "title")); var md := Data.map_def(r.get("map", "")); var tk: Array = r.get("tickets", [0, 0])
	var sub := Kit.vbox(0); sub.alignment = BoxContainer.ALIGNMENT_CENTER; hd.add_child(sub); sub.add_child(Kit.label(md.get("name", Kit.pretty(str(r.get("map", "")))), 20, Kit.CHALK, "bold")); sub.add_child(Kit.label("Tickets left: %d to %d" % [int(tk[0]), int(tk[1])], 16, Kit.MUTED))
	if _news != "": var n := Kit.para(_news, 17, Kit.CHALK); v.add_child(n)
	var both := Kit.hbox(18); both.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(both)
	for t in 2: var rs := Roster.new(); rs.team = t; rs.faction = f[t]; rs.stats = r.get("stats", {}); rs.winner = w == t; rs.size_flags_horizontal = SIZE_EXPAND_FILL; rs.size_flags_vertical = SIZE_EXPAND_FILL; both.add_child(rs)
	var row := Kit.hbox(10); row.alignment = BoxContainer.ALIGNMENT_END; v.add_child(row); var lp := Kit.last_match
	if lp.has("score") and me >= 0: var mine := Kit.label("You: %d kills, %d deaths, %d captures" % [lp.kills, lp.deaths, lp.captures], 17, Kit.CHALK, "bold"); mine.size_flags_horizontal = SIZE_EXPAND_FILL; row.add_child(mine)
	if _campaign: var b := Kit.button("Back to the table", func(): go("campaign"), true); row.add_child(b); b.grab_focus.call_deferred()
	elif Net.online:
		back_to = "room"; row.add_child(Kit.button("Leave the game", func(): Net.close(); go("online"))); var b := Kit.button("Back to the room", func(): go("room"), true); row.add_child(b); b.grab_focus.call_deferred()
	else:
		row.add_child(Kit.button("Title", func(): go("title"))); row.add_child(Kit.button("Change battle", func(): go("instant")))
		if not cfg.is_empty(): var b := Kit.button("Fight again", func(): go("match", cfg), true); row.add_child(b); b.grab_focus.call_deferred()

## Also used by the HUD's Tab scoreboard. stats: id -> {name, team, kills, deaths, captures, score}
class Roster extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var team := 0; var faction := ""; var stats := {}; var winner := false; var player_key: Variant = null; var tickets := -1
	func _draw() -> void:
		var F: Dictionary = K.data(self).FACTIONS[faction]; K.plate(self, Rect2(Vector2.ZERO, size), Color(K.TABLE, 0.92), F.accent.darkened(0.45), 10); K.emblem(self, faction, Vector2(28, 28), 14, F.accent)
		K.text(self, Vector2(52, 35), F.name, 21, K.CHALK, "title")
		if winner: K.role_icon(self, "hero", Vector2(size.x - 26, 27), 11, K.EMBER)
		elif tickets >= 0: K.text(self, Vector2(size.x - 34, 36), str(tickets), 24, F.accent, "num", 1)
		var cx := [size.x - 196, size.x - 142, size.x - 88, size.x - 32]; var hn := ["Kills", "Deaths", "Posts", "Score"]
		for i in 4: K.text(self, Vector2(cx[i], 62), hn[i], 13, K.MUTED, "body", 1)
		var rows := []
		for k in stats:
			if int(stats[k].get("team", -1)) == team: rows.append([k, stats[k]])
		rows.sort_custom(func(a, b): return a[1].get("score", 0) > b[1].get("score", 0)); var y := 84.0; var i := 0; var step := clampf((size.y - 84.0) / maxf(rows.size(), 1), 19, 26)
		for r in rows:
			if y > size.y - 6: break
			var s: Dictionary = r[1]; var mine: bool = s.get("player", s.get("is_player", false)) or (player_key != null and r[0] == player_key) or str(s.get("name", "")) in ["You", "Player"]
			if mine: draw_rect(Rect2(6, y - 16, size.x - 12, step), Color(K.EMBER, 0.24))
			elif i % 2 == 0: draw_rect(Rect2(6, y - 16, size.x - 12, step), Color(0.85, 0.93, 1, 0.035))
			var col := Color.WHITE if mine else K.CHALK; K.text(self, Vector2(18, y), str(s.get("name", "Soldier")).left(26), 15, K.HOT if int(s.get("person", 0)) != 0 and not mine and Net.online else col, "bold" if mine else "body"); var vals := [s.get("kills", 0), s.get("deaths", 0), s.get("captures", 0), s.get("score", 0)]
			for k in 4: K.text(self, Vector2(cx[k], y), str(int(vals[k])), 17, col, "num", 1)
			y += step; i += 1
