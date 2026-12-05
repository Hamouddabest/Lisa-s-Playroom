extends RefCounted
## Port of GameModels.swift  (Chapter2Act + Chapter2GameModel)

enum Act {
    CLIFF_ESCAPE = 1,
    SHORELINE_AFTERMATH = 2,
    TOY_FACTORY = 3,
    SEWER_TUNNELS = 4,
    TRAIN_DEPOT = 5,
    SUNKEN_CRYPT = 6,
    WHISPERING_TIMBERLAND = 7,
    FLOODED_DAM = 8,
    RADIO_OBSERVATORY = 9,
    FINAL_GATE_BREACH = 10,
    ESCAPED = 11,
    GAME_OVER = 99,
}

const PLAYABLE_ACTS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const CHECKPOINT_PATH := "user://chapter2_saved_checkpoint.cfg"


static func act_title(a: int) -> String:
    match a:
        Act.CLIFF_ESCAPE: return "ACT I: CLIFFSIDE RIDGE"
        Act.SHORELINE_AFTERMATH: return "ACT II: BLOODIED SHORE"
        Act.TOY_FACTORY: return "ACT III: TOY FACTORY"
        Act.SEWER_TUNNELS: return "ACT IV: SEWER TUNNELS"
        Act.TRAIN_DEPOT: return "ACT V: TRAIN DEPOT"
        Act.SUNKEN_CRYPT: return "ACT VI: SUNKEN CRYPT"
        Act.WHISPERING_TIMBERLAND: return "ACT VII: TIMBERLAND"
        Act.FLOODED_DAM: return "ACT VIII: FLOODED DAM"
        Act.RADIO_OBSERVATORY: return "ACT IX: OBSERVATORY"
        Act.FINAL_GATE_BREACH: return "ACT X: FINAL BREACH"
        Act.ESCAPED: return "BEYOND THE SIGNAL"
        Act.GAME_OVER: return "SIGNAL LOST"
    return ""


static func act_subtitle(a: int) -> String:
    match a:
        Act.CLIFF_ESCAPE: return "Outrun Monster Lisa along the coastal cliff"
        Act.SHORELINE_AFTERMATH: return "Inspect the rocks & breach the bunker doors"
        Act.TOY_FACTORY: return "Flip 6 assembly line breakers • Avoid The Toymaker"
        Act.SEWER_TUNNELS: return "Turn 5 floodgate valves • Outsmart The Crawler"
        Act.TRAIN_DEPOT: return "Throw 6 railway switches • Muffle Mr. Static"
        Act.SUNKEN_CRYPT: return "Ignite 6 stone altar braziers • Evade The Hollow Stag"
        Act.WHISPERING_TIMBERLAND: return "Power 6 forest pylons • Survive Stag & Crawler"
        Act.FLOODED_DAM: return "Overclock 7 dam turbines • Toymaker & Mr. Static"
        Act.RADIO_OBSERVATORY: return "Align 7 dish relays • Peak static storm"
        Act.FINAL_GATE_BREACH: return "Unlock 8 perimeter locks • Final gatehouse"
    return ""


# --- Chapter2GameModel -------------------------------------------------------
var is_in_main_menu := true
var has_active_run := false
var act: int = Act.CLIFF_ESCAPE
var saved_checkpoint_act: int = 0          # 0 == nil
var game_over_reason := ""

var radio_text := "OLIVE RADIO: [ONLINE]"
var radio_integrity := 1.0
var is_muffling_radio := false
var is_eye_focusing := false
var has_eyeball_equipped := true
var eye_charge := 1.0
var stamina := 1.0
var is_grounded := true

var objective_current := 0
var objective_target := 0
var objective_label := ""

var danger_level := 0.1
var screen_flash_opacity := 0.0
var screen_flash_color := Color.BLACK
var prompt_text := "SPRINT ALONG THE RIDGE TOWARD THE CLIFF LEDGE"   # "" == nil
var elapsed_seconds := 0.0

var move_vector := Vector2.ZERO
var is_sprinting := false
var jump_requested := false


func _init() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(CHECKPOINT_PATH) == OK:
        var raw: int = int(cfg.get_value("save", "act", 0))
        if raw in PLAYABLE_ACTS:
            saved_checkpoint_act = raw
    act = Act.CLIFF_ESCAPE


func can_resume() -> bool:
    return has_active_run or saved_checkpoint_act != 0


func save_checkpoint(new_act: int) -> void:
    if new_act == Act.ESCAPED or new_act == Act.GAME_OVER:
        return
    saved_checkpoint_act = new_act
    var cfg := ConfigFile.new()
    cfg.set_value("save", "act", new_act)
    cfg.save(CHECKPOINT_PATH)


func prepare_new_game_at_act1() -> void:
    act = Act.CLIFF_ESCAPE
    has_active_run = true
    is_in_main_menu = false
    game_over_reason = ""
    radio_text = "OLIVE RADIO: [ONLINE]"
    radio_integrity = 1.0
    is_muffling_radio = false
    is_eye_focusing = false
    has_eyeball_equipped = true
    eye_charge = 1.0
    stamina = 1.0
    is_grounded = true
    objective_current = 0
    objective_target = 1
    objective_label = "CLIFF LEDGE"
    danger_level = 0.1
    screen_flash_opacity = 0.0
    elapsed_seconds = 0.0
    prompt_text = "SPRINT & JUMP OVER LOGS TOWARD THE CLIFF LEDGE"


func trigger_jump() -> void:
    if is_grounded and stamina >= 0.08:
        jump_requested = true


func trigger_game_over(reason: String) -> void:
    game_over_reason = reason
    act = Act.GAME_OVER
