extends GdUnitTestSuite

## Regression test for the campaign gate (_all_minigames_done / _check_level_complete).
##
## Under the 3-sandbox architecture _setup_objectives() pre-registers the five
## SAND1 mini-game objectives on level 1, plus 2 of the 3 level-2 objectives
## (l2_triage_roundup, l2_quarantine_breach); the remaining l2_armory_salvage
## and all SAND3 objectives arrive from the embedded controllers when the
## sandbox loads (ArmoryLockdownController / EndgameExtractionController). The
## count==0 "survivable" safety net in _all_minigames_done() therefore only
## guards levels with no minigame ids configured — every real sandbox is
## controller-backed, so a real run is always gated on its embedded minigames.
##
## Uses the REAL classes via preload: Game.gd is instantiated WITHOUT entering the
## tree (no _ready side effects) and wired to a real ObjectiveManager. The current
## level is simulated through the Save autoload exactly the way Game.gd reads it
## (Save.get_current_level()), mutated in memory only — save_game() is never called,
## so the on-disk savefile is untouched and restored in after_test().

const L1_MINIGAME_IDS: Array[String] = ["l1_spoil_and_survive", "l1_generator_fed", "l1_last_stand", "l1_triage_roundup", "l1_quarantine_breach"]

var _original_level: int = 1
var _game: Node = null
var _objectives: Node = null

func before_test() -> void:
	# Game.gd reads the level with Save.get_current_level(); the autoload always
	# exists in the test runner. Simulate a non-level-1 run for the survivable case.
	_original_level = Save.get_current_level()
	_game = load("res://scripts/core/Game.gd").new()
	_objectives = load("res://scripts/gameplay/ObjectiveManager.gd").new()
	_game.objective_manager = _objectives

func after_test() -> void:
	Save.save_data["current_level"] = _original_level
	if is_instance_valid(_objectives):
		_objectives.free()
	if is_instance_valid(_game):
		_game.free()

## Level 2: _setup_objectives() pre-registers 2 of the 3 minigames
## (l2_triage_roundup, l2_quarantine_breach); the third (l2_armory_salvage)
## arrives from the ArmoryLockdownController when the sandbox loads. With one
## still missing the gate must stay closed — it must not open early.
func test_level2_partial_minigame_registration_blocks_completion() -> void:
	Save.save_data["current_level"] = 2
	_game._setup_objectives()
	for id in L1_MINIGAME_IDS:
		assert_that(_objectives.objectives.has(id)).is_false()
	# Core objectives are still registered on every level.
	assert_that(_objectives.objectives.has("eat_food")).is_true()
	assert_that(_objectives.objectives.has("survive")).is_true()
	# The two l2 side challenges Game registers up front are present...
	assert_that(_objectives.objectives.has("l2_triage_roundup")).is_true()
	assert_that(_objectives.objectives.has("l2_quarantine_breach")).is_true()
	# ...and the controller-owned armory objective is not, so the gate stays shut.
	assert_that(_objectives.objectives.has("l2_armory_salvage")).is_false()
	assert_that(_game._all_minigames_done()).is_false()

## The survivability hatch is for levels with no minigame ids configured at all.
func test_level_without_minigame_ids_is_survivable() -> void:
	Save.save_data["current_level"] = 99
	_game._setup_objectives()
	assert_that(_objectives.objectives.has("l2_triage_roundup")).is_false()
	assert_that(_game._all_minigames_done()).is_true()

## Level 1 registers exactly the l1_* trio; while they are not completed the gate
## must NOT call the level complete (deadlock guard still active on level 1).
func test_level1_registered_but_uncompleted_minigames_block_completion() -> void:
	Save.save_data["current_level"] = 1
	_game._setup_objectives()
	for id in L1_MINIGAME_IDS:
		assert_that(_objectives.objectives.has(id)).is_true()
	assert_that(_game._all_minigames_done()).is_false()

## Level 1 with the full l1_* trio completed returns true (completion gate opens).
func test_level1_completed_minigames_open_the_gate() -> void:
	Save.save_data["current_level"] = 1
	_game._setup_objectives()
	for id in L1_MINIGAME_IDS:
		_game.objective_manager.update_progress(id, 1)
		assert_that(_game.objective_manager.is_objective_completed(id)).is_true()
	assert_that(_game._all_minigames_done()).is_true()

## SAND2 scoping: once l2_armory_salvage is registered (as the embedded
## ArmoryLockdownController does on sandbox load), the gate must block
## completion until it clears — a SAND2 run is NOT survivable without the
## minigame, unlike the old stripped-level fallback.
func test_sandbox2_registered_armory_minigame_blocks_and_opens_the_gate() -> void:
	Save.save_data["current_level"] = 2
	_game._setup_objectives()
	# Game pre-registers the two l2 side challenges; the armory objective is the
	# controller-owned third and must arrive before the gate can open.
	assert_that(_objectives.objectives.has("l2_triage_roundup")).is_true()
	assert_that(_objectives.objectives.has("l2_quarantine_breach")).is_true()
	assert_that(_objectives.objectives.has("l2_armory_salvage")).is_false()
	_game.objective_manager.add_objective("l2_armory_salvage", "Recover armory supplies & breach lockdown", 1)
	assert_that(_game._all_minigames_done()).is_false()
	_game.objective_manager.update_progress("l2_triage_roundup", 1)
	_game.objective_manager.update_progress("l2_quarantine_breach", 1)
	_game.objective_manager.update_progress("l2_armory_salvage", 1)
	assert_that(_objectives.is_objective_completed("l2_armory_salvage")).is_true()
	assert_that(_game._all_minigames_done()).is_true()
