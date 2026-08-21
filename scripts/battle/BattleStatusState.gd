extends RefCounted

var off_balance_rounds_by_unit: Dictionary = {}
var root_rounds_by_unit: Dictionary = {}
var frozen_rounds_by_unit: Dictionary = {}
var timed_statuses_by_id: Dictionary = {}
var taunt_source_by_unit: Dictionary = {}
var taunt_rounds_by_unit: Dictionary = {}
var ap_max_penalty_by_unit: Dictionary = {}
var ap_max_penalty_rounds_by_unit: Dictionary = {}
var bleed_rounds_by_unit: Dictionary = {}
var stun_rounds_by_unit: Dictionary = {}
var burning_rounds_by_unit: Dictionary = {}
var shocked_rounds_by_unit: Dictionary = {}
var armor_break_rounds_by_unit: Dictionary = {}
var guard_rounds_by_unit: Dictionary = {}
var counter_rounds_by_unit: Dictionary = {}
var death_ward_rounds_by_unit: Dictionary = {}
var damage_transfer_target_by_guardian: Dictionary = {}
var damage_transfer_rounds_by_guardian: Dictionary = {}
var guard_oath_target_by_guardian: Dictionary = {}
var guard_oath_rounds_by_guardian: Dictionary = {}
var guard_oath_ratio_by_guardian: Dictionary = {}
var line_counter_rounds_by_unit: Dictionary = {}
var line_counter_movement_blocked_by_unit: Dictionary = {}
var anchor_rounds_by_unit: Dictionary = {}
var anchor_charges_by_unit: Dictionary = {}
var anchor_source_by_unit: Dictionary = {}
var intercept_counter_ready_by_guardian: Dictionary = {}
var reactive_guard_bonus_percent_by_unit: Dictionary = {}
var delayed_detonation_markers: Dictionary = {}
var wire_trip_markers: Dictionary = {}
var poison_rounds_by_unit: Dictionary = {}
var rogue_poison_edge_rounds_by_unit: Dictionary = {}
## unit instance id -> stealth payload (preserve/active-attack flags)
var rogue_stealth_units: Dictionary = {}
