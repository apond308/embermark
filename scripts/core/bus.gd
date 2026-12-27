extends Node
## Global signals. Emit here; never reach into another system for notifications.
signal unit_spawned(unit)
signal unit_damaged(unit, amount, attacker, weapon_id, hit_pos)
signal unit_killed(unit, killer, weapon_id)
signal unit_healed(unit, amount, healer)
signal shot_fired(shooter, weapon_id, muzzle_pos, dir)
signal impact(pos, normal, weapon_id, hit_node)
signal explosion(pos, radius, color, attacker)
signal ability_used(unit, ability_id)
signal reload_started(unit, weapon_id)
signal footstep(unit)
signal jumped(unit)
signal landed(unit, speed)
signal vehicle_entered(vehicle, unit)
signal vehicle_exited(vehicle, unit)
signal vehicle_damaged(vehicle, amount, attacker)
signal vehicle_destroyed(vehicle, killer)
signal post_progress(post)
signal post_captured(post, team)
signal post_neutralized(post, prev_team)
signal tickets_changed(team, tickets)
signal hero_ready(team, hero_id)
signal match_started(match_node)
signal match_ended(result) # {winner, tickets, stats, map, factions}
signal announce(text, team) # team -1 = everyone
signal ui_sound(id) # "hover","click","back","deny","deploy"
