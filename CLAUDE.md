# CLAUDE.md — 2D Action RPG (Godot 4)

## Table of Contents

| # | Section | What it covers |
| :-- | :--- | :--- |
| 1 | **Project Overview** | Theme, scope, engine version, viewport, renderer, physics. |
| 2 | **Tech Stack & Commands** | Engine, physics, collision strategy, pathfinding, how to run. |
| 3 | **Input Actions** | Keyboard bindings declared in `project.godot`. |
| 4 | **Architecture & Class Hierarchy** | Scene and script inheritance trees, class-loading pattern. |
| 5 | **Node-Based State Machine** | `StateMachine`/`State` contract and the player/enemy state tables. |
| 6 | **Dynamic Gameplay Systems** | Targeting, loot, inventory, equipment, gems, tooltips, projectiles, spawner, stats, progression. |
| 7 | **Global Autoloads (Singletons)** | `EventBus` signal catalogue and every autoload's responsibilities. |
| 8 | **Project Folder Structure** | Annotated `res://` tree for assets, scenes, scripts, resources. |
| 9 | **Data Files** | JSON item/skill databases and which code reads them. |
| 10 | **Physics Layers & Collision Settings** | Physics and navigation layers plus hitbox/hurtbox masks. |
| 11 | **Node Groups** | Global groups registered in `project.godot` and their consumers. |
| 12 | **Resource Schemas** | `CharacterClass`, `CharacterStats`, `AttackData`, `EnemyParams`, item hierarchy. |
| 13 | **HUD / UI Architecture** | Tabs, potion slots, loot overlay, tooltip popups, `StatsUI` wiring. |
| 14 | **Game Execution Flow** | Boot order, player creation, per-frame work, combat, damage, save/load. |
| 15 | **Coding Conventions** | Script file layout, section headers, virtual override table. |
| 16 | **Development Guidelines for AI Agents** | Hard rules and pitfalls when editing this project. |
| 17 | **Known Issues & Technical Debt** | Findings grouped by severity plus unverified items. |
| 18 | **Build & Development Workflow** | Editor/run commands, addon, validation script, save location. |
| 19 | **Glossary** | Terminology reference for the systems above. |

---

## Project Overview
A 2D Action RPG with a dark fantasy, Moroccan, and Arabic folklore theme. Medium scope (~3-4 hours gameplay) built natively in **Godot 4.6** using **GDScript**. The codebase consists of 60+ modular GDScript files implementing state machines, dynamic equipment/gems/potion systems, inventory, stat allocations, pathfinding AI, and custom UI components.

- **Viewport:** 1280×720, `canvas_items` stretch mode
- **Rendering:** Mobile renderer, DirectX 12 (Windows), pixel art (nearest-filter textures)
- **Engine Version:** Godot 4.6
- **Physics Engine:** Jolt Physics (3D), default 2D physics

---

## Tech Stack & Commands
*   **Engine:** Godot 4.6 (GDScript)
*   **Rendering:** 2D pixel art (`textures/canvas_textures/default_texture_filter=0`)
*   **Physics:** `CharacterBody2D` for entities, `Area2D` for hitboxes/hurtboxes/projectiles/drops
*   **Pathfinding:** `NavigationAgent2D` for intelligent enemy pathfinding and obstacle avoidance, also used by Player for click-to-move/targeting
*   **Running the Project:** Execute `godot --path .` from the command line, or open the project folder directly in the Godot 4 Editor

---

## Input Actions

| Action | Key / Button |
| :--- | :--- |
| `move_left` | A |
| `move_right` | D |
| `move_up` | W |
| `move_down` | S |
| `attack` | Q |
| `interact` | E or F |
| `pause` | Escape |
| `open_inventory` | I or Tab |

---

## Architecture & Class Hierarchy

### Scene Hierarchy
```
Character.tscn              → Base CollisionShape2D + Label (debug) + StateMachine
  ├── Player.tscn           → Adds Camera2D, ComboAttackCD, Hurtbox, StateMachine, PickableDetection, NavigationAgent, DetectionZone
  │     ├── Warrior.tscn    → Adds AnimatedSprite2D, AnimationPlayer, AnimationTree, Hitbox (melee)
  │     ├── Archer.tscn     → Adds AnimatedSprite2D, AnimationPlayer, AnimationTree, SpawningPositions, Container (ranged)
  │     ├── Tank.tscn → Adds AnimatedSprite2D, AnimationPlayer, AnimationTree, Hitbox (melee)
  │     └── Mage.tscn       → Adds AnimatedSprite2D, AnimationPlayer, AnimationTree, SpawningPositions, Container (spell)
  └── Enemy.tscn            → Adds NavigationAgent2D, DetectionZone, Hurtbox, StateMachine, WanderCD, EnemyStats UI, SelectionBox
        └── (Various enemy types: BoneScrappy, AngryHornet, AcornGnome, DireBear, GoblinSpearhead, etc.)
```

### Script Hierarchy
```
Character.gd (CharacterBody2D)  → Base world entity: entity_name, speed, movement, state machine, label debug
  ├── NPC.gd (NPC)               → Non-combat entity: interaction_area, npc_name, dialogue_text, _interact()
  └── Combatant.gd (Combatant)   → Base combat entity: animation_BA_playback, take_damage (defense reduction), hit flashing, combat virtual hooks
        ├── Player.gd (Player)   → Input, combo management, movement, targeting (enemy/ground), PickableDetection callbacks, NavigationAgent
        │     ├── Warrior.gd     → Melee: loads warrior.tres in _ready(), handles Hitbox area_entered → take_damage
        │     ├── Archer.gd      → Ranged: loads archer.tres in _ready(), targets enemies, spawns Arrow projectiles
        │     ├── Tank.gd → Melee: loads tank.tres in _ready(), handles Hitbox area_entered → take_damage
        │     └── Mage.gd        → Ranged: loads mage.tres in _ready(), targets enemies, spawns WaterBullet projectiles
        └── Enemy.gd (Enemy)     → Base AI: NavigationAgent2D pathfinding, wander/chase movement, item dropping, HP bar UI, selection box
              ├── EnemyArcher.gd → Ranged enemy: spawns Arrow projectiles
              ├── EnemyMage.gd   → Ranged enemy: spawns EnemyWaterBullet projectiles
              └── (Various melee enemies with animation blending and Hitbox area_entered → take_damage)
```

> **Class loading pattern:** Each concrete player class (`Warrior`, `Archer`, `Mage`, `Tank`) loads its own `.tres` resource with `load("res://resources/classes/<class>.tres")` inside its `_ready()` and calls `_load_classe(cls)`, which sets `max_health`, `max_mana`, `speed`, `combo_chain`, `attack_range`, and registers with `GameManager`.

---

## Node-Based State Machine

The state machine separates entity states into decoupled, modular nodes under a parent `StateMachine`.

*   **StateMachine (`state_machine.gd`):**
    *   `await owner.ready` before registering — ensures the owner (Character) is fully initialized.
    *   Registers all direct child nodes that inherit `State` into `states` dict (keys are `node.name.to_lower()`).
    *   `transition_to(state_name: String)` is the public API — calls `_on_state_transitioned()` internally.
    *   Delegates `_process`, `_physics_process`, and `_unhandled_input` to the `current_state`.
    *   Prints an error (does NOT crash) if a requested state name is not found.
*   **State (`state.gd`):** Abstract base class with lifecycle hooks `enter()`, `exit()`, `handle_input()`, `update()`, `physics_update()`. References `actor: Character` (`owner as Character`) and `state_machine: StateMachine` (`get_parent() as StateMachine`) via `@onready`.
    *   Emits `transitioned(state_name: String)` signal to request state changes.

### Player States (`states/player/`)
| Class Name | Lowercase Key | Description |
| :--- | :--- | :--- |
| `PlayerIdleState` | `playeridlestate` | Calls `actor._idle()`, transitions to `playerrunstate` or `playerchasestate` based on input and targeting. |
| `PlayerRunState` | `playerrunstate` | Calls `actor._move()`, transitions to `playeridlestate` when no movement. |
| `PlayerChaseState` | `playerchasestate` | Tracks enemy/ground targets via NavigationAgent, calls `actor._chase_target()` or `actor._move_to_ground_target()`. |
| `PlayerAttackState` | `playerattackstate` | Stops movement, calls `actor._on_attack_pressed()`. Listens to `attack_ended` signal before returning to `playeridlestate`. |
| `PlayerDeadState` | `playerdeadstate` | Stops movement, triggers `actor._die()`. |

### Enemy States (`states/enemy/`)
| Class Name | Lowercase Key | Description |
| :--- | :--- | :--- |
| `EnemySpawnedState` | `enemyspawnedstate` | Loads `EnemyParams`, records spawn coordinates, connects to spawner cleanup signals, transitions to idle. |
| `EnemyIdleState` | `enemyidlestate` | Stops movement, travels to idle animation, starts wander cooldown. Transitions to chase or attack reactively. |
| `EnemyWanderState` | `enemywanderstate` | Picks a random cardinal direction (LEFT, RIGHT, UP, DOWN) and navigates to that wander position. Returns to idle on arrival. |
| `EnemyPatrolState` | `enemypatrolstate` | Navigates enemy back to its `spawn_position` if it wandered too far or lost aggro. |
| `EnemyRunState` | `enemyrunstate` | Basic running state delegating to `actor._move()`. |
| `EnemyChaseState` | `enemychasestate` | Updates `NavigationAgent2D` to track player. Leashes to `MAX_DISTANCE_TO_SPAWN_LOCATION` (700 px). Transitions to attack when in range. |
| `EnemyAttackState` | `enemyattackstate` | Disables velocity, triggers cooldowned attack animation. Re-evaluates target position after each attack. |
| `EnemyDeadState` | `enemydeadstate` | Disables movement, triggers death animation, alerts spawning system to queue respawn via `EventBus.enemy_died`. |

---

## Dynamic Gameplay Systems

### Player Targeting System (Enum-Based)
The player uses an enum-based targeting system for both combat and movement:

*   **`TargetType` Enum:**
    *   `NONE` — No active target
    *   `ENEMY` — Following/attacking an enemy
    *   `POSITION` — Moving to a ground position (click-to-move)

*   **Target Management Methods:**
    *   `set_enemy_target(enemy: Enemy)` — Sets an enemy as the current target
    *   `set_ground_target(pos: Vector2)` — Sets a ground position as the current target
    *   `clear_target()` — Clears all targeting state
    *   `has_target()` — Returns true if any target is active
    *   `is_targeting_enemy()` — Returns true if currently targeting an enemy
    *   `is_targeting_position()` — Returns true if currently targeting a ground position
    *   `get_current_target_position()` — Gets the current target position (works for both types)
    *   `target_reached()` — Checks if the current target has been reached
    *   `get_enemy_target()` — Gets the current enemy target (null if not targeting)

*   **Chase System:**
    *   `_chase_target()` — Updates NavigationAgent to track moving enemy, calls `_move_to_position(attack_range)`
    *   `_move_to_ground_target()` — Moves toward ground position, stops within 5 pixels
    *   `PlayerChaseState` manages the chase logic, transitions back to idle when target is reached or lost

*   **Enemy Selection:**
    *   `GameManager` handles mouse-click targeting via `_unhandled_input`
    *   `EventBus.select_enemy(enemy)` and `EventBus.unselect_enemy()` manage selection state
    *   Selected enemies display a visible `SelectionBox` node
    *   `DetectionZone` (Area2D) tracks `enemies_in_range` array for combat decisions

### Lootable Items (Loot & Pickup)
*   **Naming Convention:** All dropped and picked items follow the `Lootable Item` convention in UI and logic.
*   **`DropItem` (`drop.gd`, `Area2D`):** Physical world representation of a dropped item. Fields: `item: DataItem`, `despawn_time: float = 30.0`. Retrieves icon texture via `item.get_item_texture()`. Starts a `DropCD` timer on `_ready()` and `queue_free()`s on timeout. Belongs to the `pickable` group.
*   **Player Detection:** Player's `PickableDetection` (Area2D) detects overlapping `DropItem` nodes. On enter: `EventBus.lootable_item_added.emit(item)`. On exit: `EventBus.lootable_item_removed.emit(item)`.
*   **UI Integration:** `InGameUI` catches signals, populates `LootableItemSlot` panels in a `GridContainer` (up to 20 slots). Players can multi-select slots to pick up, triggering `EventBus.selected_lootable_items_picked_up`.
*   **`LootableItemSlot` state:** Displays texture via `item.get_item_texture()`. Has three visual states (`normal`, `hover`, `pressed`) implemented via `StyleBoxFlat` border-color overrides.

### Inventory System (`inventory_slot.gd`, `in_game_ui.gd`)
35-slot grid-based inventory in the **Inventory Tab** of the HUD panel (the loot overlay shows 20 slots and the skill bar renders 8 slots per row).
*   **`InventorySlot` (Panel):** Holds one `DataItem`. Displays texture via `item.get_item_texture()`. Right-click opens `PopupMenu` with:
    *   **Equip** — enabled if item is `EquipableItem` or `ConsumableItem`. Emits `EventBus.equip_item(inventory_slot)`.
    *   **Use** — stub (prints "use item").
    *   **Drop** — emits `EventBus.item_dropped_from_inventory(item)`, clears slot.
*   **Hover tooltip:** `mouse_entered` emits `EventBus.show_item_table_details(item)`. `mouse_exited` emits `EventBus.hide_item_table_details()`.
*   **Item Drop-back Flow:** `GameManager._on_item_dropped_from_inventory()` → `drop_item(item)` → gets first `enemies_spawner` group node's drop zone → places `drop.tscn` at randomized offset (`drop_range = 50.0`) near player.

### Potions & Consumables System (`consumable_item.gd`, `potion_slot.gd`, `player_data.gd`)
*   **Item Hierarchy:** `DataItem` → `ConsumableItem` (Legacy `Item` → `Consumable` → `Potion` deprecated).
*   **Types & Enums:** `ConsumableItem.ConsumableType` (`POTION`, `POISON`) and `PotionSlot.PotionSlotType` (`HEALTH_POTION`, `MANA_POTION`).
*   **Equip / Routing:** Right-clicking a consumable in the inventory and selecting "Equip" triggers `GameManager._on_equip_item()`, which routes it to `PlayerData.add_potion(potion)` and emits `EventBus.potions_added_to_list.emit(potion)`.
*   **HUD Slot (`PotionSlot`):** Displays current potion texture (`item.get_item_texture()`) and count (`potions: Array[ConsumableItem]`). Right-click opens `PopupMenu` with:
    *   **Unequip** — emits `EventBus.potions_unequipped(potion)` → returns item to inventory.
    *   **Consume** — emits `EventBus.potions_consumed(potion)` → triggers potion effect via `GameManager._on_potion_consumed()` (heals HP/MP by `heal_amount` according to `potion_type`), then emits `EventBus.stats_updated`.

### Equipment System (`equipement_slot.gd`, `in_game_ui.gd`, `player_data.gd`)
Full 10-slot equipment panel in the **Equipements Tab** of the HUD. Each slot is an `EquipementSlot` (Panel) with a `placeholder_image`, an item `TextureRect` (using `EquipableItem.get_item_texture()`), and a right-click **Unequip** context menu.

**Equipment Slots (keyed by `slot_key` string and `PlayerData.__equipable_items` dictionary key):**
| Slot Key | Type | UI Node (in `InGameUI`) |
| :--- | :--- | :--- |
| `HELMET` | `EquipableItem.ArmorType.HEAD` / `HELMET` | `helmet_slot` |
| `CHEST` | `EquipableItem.ArmorType.CHEST` / `ARMOR` | `chest_slot` |
| `BOOTS` | `EquipableItem.ArmorType.FEET` / `BOOTS` | `boots_slot` |
| `SHIELD` | `EquipableItem.ArmorType.SHIELD` | `shield_slot` |
| `RING` | `EquipableItem.ArmorType.RING` | `ring_slot` |
| `AMULET` | `EquipableItem.ArmorType.NECKLACE` / `AMULET` | `amulet_slot` |
| `CLOAK` | `EquipableItem.ArmorType.CLOAK` | `cloak_slot` |
| `WEAPON` | `EquipableItem.WeaponType` (SWORD, AXE, DAGGER, etc.) | `weapon_slot` |
| `PET` | *(reserved)* | `pet_slot` |

> `PlayerData.__equipable_items` supports 10 keys (`HELMET`, `CHEST`, `GLOVES`, `BOOTS`, `SHIELD`, `WEAPON`, `RING`, `AMULET`, `CLOAK`, `PET`), but `in_game_ui.tscn` wires only 9 `EquipementSlot` nodes — there is no `GLOVES` slot in the HUD.

**Equip Flow:**
1. Right-click `InventorySlot` → select "Equip" → `EventBus.equip_item(inventory_slot)`.
2. `GameManager._on_equip_item()`: validates level requirement (`required_level`) and `player_class` ("ALL" or matching player class).
3. Determines equipment category key: `equipment_type.to_upper()`.
4. If slot empty: `PlayerData.add_equipable_item(item)` → `stats_manager.calculate_equipment_bonus(item)` → `EventBus.item_equipped.emit(inventory_slot)`.
5. If slot occupied (swap): removes old item bonus, adds new item, puts old item back into inventory slot.
6. After any equip/unequip: `player_ref.character_class.set_class_stats(StatsData)` and `EventBus.stats_updated.emit()`.
7. `InGameUI._on_item_equipped()` routes to the correct `EquipementSlot.set_item()` and clears the `InventorySlot`.

**Stat Effect & Gem Bonuses:**
`StatsManager.calculate_equipment_bonus(equipement, operation)` evaluates `equipement.base_damage` for weapon power bonus and `equipement.base_defense` for armor defense bonus in `StatsData`. Socketed gems and stat bonuses are managed via `EquipableItem` methods.

### Gem System (`gem.gd`, `gem_panel.gd`, `equipable_item.gd`)
*   **Gems Socketing:** `EquipableItem` supports up to `gems_slots_count` socketed gems (`gems: Array[Gem]`).
*   **Gem Types & Stat Mappings:**
    *   `RUBY` → `DEX`
    *   `SAPPHIRE` → `STR`
    *   `EMERALD` → `LUC`
    *   `TOPAZ` → `INT`
    *   `AMETHYST` → `WIS`
    *   `DIAMOND` → `REC`
*   **Gem Levels:** Levels 1 to 3. Stat bonus array indexed by `gem_level - 1`.

### Item Tooltip / Table Details (`equipable_table_details.gd`, `armor_table_details.gd`, `weapon_table_details.gd`, `item_stats_row.gd`)
Hovering an `InventorySlot` shows a floating popup with full item details:
*   `EventBus.show_item_table_details(item)` → `InGameUI._on_show_item_table_details()`:
    *   Instantiates `armor_table_details_scene` (if `item.is_armor()`) or `weapon_table_details_scene`.
    *   Adds to `$Popups` node. Calls `set_equipable_item(item as EquipableItem)`. Positions near mouse, with viewport-edge clamping.
*   `EventBus.hide_item_table_details()` → frees the instance.
*   **`EquipableTableDetails` (base):** Shows name, class restriction, level (`required_level`), texture (`get_item_texture()`), category (`equipment_type`), price, and details.
*   **`WeaponTableDetails`:** Extends base; displays base attack power label (`base_damage`).
*   **`ArmorTableDetails`:** Extends base; displays base defense label (`base_defense`).

### Projectiles (`arrow.gd`, `water_bullet.gd`, `enemy_water_bullet.gd`)
*   Both extend `Area2D`. Fields: `speed = 1000.0`, `max_distance = 600.0`, `direction`, `velocity`, `distance_traveled`.
*   `Arrow` emits `arrow_hit(area)`. `WaterBullet` emits `bullet_hit(area)`. `EnemyWaterBullet` is used by enemy mages.
*   **Lifecycle:** Instantiated as top-level (`set_as_top_level(true)`), added to `arrows_container` / `bullets_container`. Auto `queue_free()` when `distance_traveled >= max_distance` or on obstacle hit.
*   **Spawning position:** Both `Archer` and `Mage` use a scene-internal `%ArrowSpawningPosition` / `%BulletSpawningPosition` Marker2D. Position offset (e.g., `Vector2(26.0, -51.0)`) is mirrored by `last_facing_dir`.
*   **Targeting:** The projectile always fires toward the `target`'s `Hurtbox` node global position (if it exists), else the target body's position. Falls back to `last_facing_dir` if no target.
*   **Trigger:** AnimationPlayer calls a method in the script (e.g., `_on_animation_editor_arrow_attack()`), which emits a private signal (`_animation_editor_arrow_attack`), which is connected to the actual spawning handler. This double-indirection lets the animator trigger projectiles at an exact frame.
*   **Range:** `attack_range = 300.0` for Archer, `attack_range = 500.0` for Mage. Projectile `max_distance` is computed as `attack_range - POSITION_OFFSET.x - SPRITE_WIDTH/2`.

### Enemies Spawner (`enemies_spawner.gd`)
*   **Type:** `Node2D`, belongs to the `enemies_spawner` group.
*   **Exports:** `spawn_point: Marker2D`, `enemies: Array[PackedScene]`, `spawn_circle_radius: float = 100.0`, `respawn_cd: float = 60.0`, `wander_cd_time: float = 20.0`.
*   **`%DropZone` (Node2D):** Child node used as parent for all `DropItem` instances spawned by enemies under this spawner.
*   **Spawning:** On `_ready()`, spawns one enemy instance per entry in `enemies` array. `_spawn_enemy()` picks a random enemy scene, instantiates it, adds as child, and emits `EventBus.enemy_spawned`.
*   **Respawn:** `remove_enemy(enemy)` starts a `respawn_cd` timer then calls `_spawn_enemy()`.
*   **Drop Cleanup:** Connects to `EventBus.selected_lootable_items_picked_up` → `remove_selected_drops(items: Array[DataItem])` queue-frees matching `DropItem` children from `DropZone`.
*   **`get_drop_zone()` → Node:** Used by `GameManager.spawn_enemy_items()` and `drop_item()` to locate the correct parent for new drops.

### Stat Allocation System
The stat system is split across three layers — data (`StatsData`), logic (`StatsManager`), and presentation (`StatsUI`):

*   **5 points per level-up** (`POINTS_PER_LEVEL = 5` in `StatsManager`, `POINTS_STATS_PER_LEVEL = 5` in `StatsData`).
*   **Stat Lists:** `STAT_NAMES = ["HP", "MP", "STR", "REC", "INT", "WIS", "DEX", "LUC"]`, `STAT_NAMES_NO_FLT = ["STR", "REC", "INT", "WIS", "DEX", "LUC"]`.
*   **Signal flow:** UI buttons → `EventBus.stat_allocated/stat_deallocated` → `GameManager` (connected in `_ready()`) → `StatsManager.add_stat_point/sub_stat_point` → `StatsData` mutation → `EventBus.stats_updated(StatsData)` + `EventBus.stat_points_available_changed(points)` → `StatsUI` update.
*   **Working copy (`__allocated_stats`):** Dict seeded from class base stats via `get_allocated_stats()` on init. Updated by `StatsData.add_stat_point()` / `sub_stat_point()`.
*   **Backup copy (`__temp_allocated_stats`):** Stores the last committed state. Cannot go below temp values.
*   **`save_stats()`:** Copies working → backup. Sets `__allocate_point_saved = true` if `__stat_points_available <= 0`.
*   **`cancel_stats()`:** Reverts working from backup. Sets `__allocate_point_saved = false`.
*   **XP:** Starts at 0, target is calculated by `ProgressionManager.get_required_xp_for_level(level, scaler)`. Each level-up scales target by `level_scaler = 1.2`.

### Progression System (`progression_manager.gd`)
*   **Autoload:** Manages XP scaling and enemy ranking system.
*   **`get_required_xp_for_level(level: int, scaler: float) → int`:** Calculates XP required for next level using exponential scaling.
* **`EnemyRank` Enum:** `NORMAL`, `CAPTAIN`, `BOSS` — used for enemy classification and loot/XP scaling.
* **Rank XP multipliers:** `NORMAL 1.0`, `CAPTAIN 2.5`, `BOSS 5.0`.
* **Rank damage multipliers:** `NORMAL 1.0`, `CAPTAIN 1.75`, `BOSS 3.0`.

---

## Global Autoloads (Singletons)

Autoload order in `project.godot`: `EventBus` → `GameManager` → `SaveManager` → `PlayerData` → `ProgressionManager` → `SkillsData` → `StatsData`.

> **Note:** `StatsManager` is **NOT** an autoload. It is instantiated as `StatsManager.new()` inside `GameManager` and stored at `GameManager.stats_manager`.

### `EventBus` (`event_bus.gd`)
Centralized signal broker. All signals carry `@warning_ignore("UNUSED_SIGNAL")`.

| Group | Signal | Payload |
| :--- | :--- | :--- |
| **UI/HUD** | `update_hero_avatar_texture` | `texture: Texture2D` |
| | `toggle_hud_visiblity` | *(none)* |
| | `toggle_merchant_store_panel_visibility` | `items: Array[DataItem]` |
| | `buy_item` | `value: float, data_item: DataItem` |
| | `udpate_available_gold` | `value: int` |
| **Combat/Progression** | `enemy_died` | `enemy: Enemy` |
| | `enemy_spawned` | `enemy: Enemy, spawn_position: Vector2` |
| | `level_up` | `new_level: int` |
| **Stats Bars** | `hero_hp_changed` | `current_hp: float, max_hp: float` |
| | `hero_mp_changed` | `current_mp: float, max_mp: float` |
| | `hero_xp_changed` | `current_xp: int, total_xp: int` |
| **Stats Allocation** | `stat_allocated` | `stat_name: String` |
| | `stat_deallocated` | `stat_name: String` |
| | `stats_updated` | `stats_data: StatsData` |
| | `stat_points_available_changed` | `points: int` |
| | `save_stats_points` | *(none)* |
| | `cancel_stats_points` | *(none)* |
| **Loot** | `lootable_item_added` | `item: DataItem` |
| | `lootable_item_removed` | `item: DataItem` |
| | `display_lootable_item_hover_info` | `item: DataItem` |
| | `hide_lootable_item_hover_info` | `item: DataItem` |
| | `selected_lootable_items_picked_up` | `slots: Array[DataItem]` |
| **Inventory** | `items_added_to_inventory` | `slots: Array[DataItem]` |
| | `items_removed_from_inventory` | `slots: Array[DataItem]` |
| | `item_dropped_from_inventory` | `slot: DataItem` |
| **Item Details** | `show_item_table_details` | `item: DataItem` |
| | `hide_item_table_details` | *(none)* |
| **Equipment** | `equip_item` | `inventory_slot: InventorySlot` |
| | `item_equipped` | `inventory_slot: InventorySlot` |
| | `item_unequipped` | `item: EquipableItem` |
| | `switch_equipements` | *(none — reserved)* |
| **Potions** | `potions_added_to_list` | `potion: ConsumableItem` |
| | `potions_unequipped` | `potion: ConsumableItem` |
| | `potions_consumed` | `potion: ConsumableItem` |
| **Selection** | `clear_selection_boxes` | *(none)* |
| | `select_enemy` | `enemy: Enemy` |
| | `enemy_selected` | `enemy: Enemy` |
| | `unselect_enemy` | *(none)* |
| | `enemy_unselected` | `enemy: Enemy` |

### `StatsData` (`stats_data.gd`)
**Pure data layer autoload.** Owns the live `CharacterStats` resource and all stat allocation state. No signal emissions — called by `StatsManager`.

*   **`initialize_from_character_stats(cs: CharacterStats)`:** Duplicates the `CharacterStats` resource, seeds `__allocated_stats` and `__temp_allocated_stats`, copies bonus stats, and calls `__stats.update_current_health_and_mana()`.
*   **`get_stats() → CharacterStats`:** Returns the live stats resource.
*   **State tracking:** `__stat_points_available`, `__temp_stat_points_available`, `__allocate_point_saved`, `__allocated_stats`, `__temp_allocated_stats`.
*   **`add_stat_point(stat_name)` / `sub_stat_point(stat_name)` → bool:** Mutate `__allocated_stats`, call `sync_allocated_to_base()`, update available points.
*   **`save_stats()` / `cancel_stats()`:** Commit or revert allocation state.
*   **`sync_allocated_to_base()`:** Calls `__stats.from_dict_to_base_stats(__allocated_stats)` to push allocations into the live `CharacterStats`.
*   **Accessors:** `get_total(key)`, `get_allocated_stat(key)`, `get_temp_allocated_stat(key)`, `get_stat_points_available()`, `get_base_weapon_power()`, `get_base_armor_defense()`, `get_base_armor_resist()`, and their setters.
*   **Constants:** `STAT_NAMES`, `STAT_NAMES_NO_FLT`, `POINTS_STATS_PER_LEVEL`.

### `PlayerData` (`player_data.gd`)
Central store for player **progress and inventory**. Stat allocation has been moved to `StatsData`/`StatsManager`.

*   **Level & XP:** `get/set_player_level()`, `get/set_current_xp()` (emits `hero_xp_changed`), `get/set_total_xp_to_next_level()` (emits `hero_xp_changed`). Starts at level 1, 0 XP, with target calculated by `ProgressionManager`.
*   **Inventory:** `add/remove_lootable_item(item: DataItem)`, `add/remove_inventory_item(item: DataItem)`.
*   **Equipment:** `get_equipements() → Dictionary`, `add/remove_equipable_item(item: EquipableItem)`. Keyed by uppercase equipment category string (`WEAPON`, `HELMET`, `CHEST`, `BOOTS`, `SHIELD`, `RING`, `AMULET`, `CLOAK`, etc.).
*   **Potions:** `add_potion(potion: ConsumableItem)`, `remove_potion_from_list(potion: ConsumableItem)`. Internally stores `__potions = {"HEALTH": [], "MANA": []}`.
*   **Constants** (kept for backward compat): `STAT_NAMES`, `STAT_NAMES_NO_FLT`, `POINTS_STATS_PER_LEVEL`.

### `GameManager` (`game_manager.gd`)
Orchestrates top-level game flow. Key public variables: `player_ref: Character`, `level_scaler: float = 1.2`, `drop_range: float = 50.0`, `stats_manager: StatsManager`, `is_enemy_selected: bool`, `selected_enemy: Enemy`.

*   **`register_player(player)`:** Sets `player_ref`, calls `stats_manager.initialize(player.character_class.get_class_stats())`, emits `EventBus.initialize_hero_stats_ui`.
*   **`add_xp(amount)`:** Increments XP via `PlayerData.set_current_xp()` (which emits `hero_xp_changed`), calls `level_up()` if threshold met.
*   **`level_up()`:** Increments `player_level`, calls `stats_manager.update_available_points_on_level_up()`, `scaling_level_up()`, `StatsData.update_current_health_and_mana()`, emits `EventBus.level_up`.
*   **`scaling_level_up()`:** Calculates next level's required XP using `ProgressionManager.get_required_xp_for_level()`.
*   **`spawn_enemy_items(enemy)`:** Gets drop zone from `enemy.get_parent().get_drop_zone()`, calls `enemy._drop_item()`, adds drops at randomized positions.
*   **`drop_item(item: DataItem)`:** Loads `drop.tscn`, gets the first `enemies_spawner` group node's drop zone, places item near `player_ref.global_position` ± `drop_range`.
*   **`_unhandled_input(event)`:** Handles mouse-click targeting for enemies and ground positions via `targeting_enemy_or_ground()`.
*   **`_ready()` signal connections:** `enemy_died`, `stat_allocated`→`stats_manager.add_stat_point`, `stat_deallocated`→`stats_manager.sub_stat_point`, `save_stats_points`→`stats_manager.save_stats`, `cancel_stats_points`→`stats_manager.cancel_stats`, `buy_item`→`_on_buy_item`, plus all loot/inventory/equipment/potion/selection signals.

### `StatsManager` (`stats_manager.gd`)
**Business logic layer.** Instantiated inside `GameManager` (`var stats_manager: StatsManager = StatsManager.new()`). Wraps `StatsData` mutations and emits the appropriate `EventBus` signals after each change.

*   **`initialize(character_stats)`:** Delegates to `StatsData.initialize_from_character_stats()`, then emits `stats_updated` and `stat_points_available_changed`.
*   **`add_stat_point(stat_name)` / `sub_stat_point(stat_name)`:** Delegates to `StatsData`, emits signals on success.
*   **`save_stats()` / `cancel_stats()`:** Delegates to `StatsData`, always emits signals.
*   **`update_available_points_on_level_up()`:** Adds `POINTS_PER_LEVEL` to available points, resets temp points and `allocate_point_saved`, emits signals.
*   **`calculate_equipment_bonus(equipement: EquipableItem, operation = "equip")`:** Evaluates `equipement.base_damage` for weapon power and `equipement.base_defense` for armor defense in `StatsData.add_stat_bonus()` / `remove_stat_bonus()`.
*   **`get_total(stat_name)` / `get_allocated_stat(stat_name)` / `get_temp_allocated_stat(stat_name)`:** Thin delegation wrappers to `StatsData`.

### `ProgressionManager` (`progression_manager.gd`)
**Level progression and enemy ranking system.** Autoload that manages XP calculations and enemy classification.

*   **`get_required_xp_for_level(level: int, scaler: float = 1.2) → int`:** Calculates XP required for next level using exponential formula.
* **`EnemyRank` Enum:** Defines enemy difficulty tiers (`NORMAL`, `CAPTAIN`, `BOSS`).

### `SkillsData` (`skills_data.gd`)
Autoload storing learned skills and skill points. `SKILLS_POINTS_PER_LEVEL = 3`.

* **`set_player_upgraded_skills(skill)`:** appends to `attack` / `passive` / `buff` by concrete `Skill` subclass.
* **`get_player_upgraded_skills()`:** returns the `{passive, attack, buff}` dictionary.
* **`player_upgraded_skill_exist(skill)` / `remove_player_upgraded_skill_exist(skill)`:** membership and removal.
* **`get/set_player_current_skills_points()`:** skill-point balance.
* Mutation and signal emission live in `SkillsManager`, not here.

### `SaveManager` (`save_manager.gd`)
Implemented JSON persistence for player progress. Default path `user://save_game.json`; emits `game_saved` and `game_loaded`.

* **`save_game()`:** writes `level`, `current_xp`, `total_xp_to_next_level`, `stat_points_available`, `allocated_stats`, and `base_stats` as tab-indented JSON.
* **`load_game()`:** parses the JSON, applies values to `PlayerData` and `StatsData`, then emits `stats_updated` and `stat_points_available_changed`.
* **`has_save_game()`:** returns whether the save file exists.
* No in-game save/load menu or autosave hook was found in the inspected scripts; call sites were not exhaustively verified.


---

## Project Folder Structure

```
res://
├── addons/
│   └── item_db_selector/       → Custom editor plugin for item database management
├── assets/                     → Audio, sprite sheets, tilesets, UI themes
│   ├── sprites/
│   │   ├── player/             → Class assets (warrior, archer, mage)
│   │   ├── enemies/            → Monster sprite sheets (30+ enemy types)
│   │   └── items/              → weapons.png, armors.png (atlas textures)
│   ├── tilesets/
│   ├── ui/                     → UI Elements, cursors, fonts
│   └── audio/{sfx,music}/
├── data/
│ ├── data_items.json → Master item database read by the editor addon
│ ├── items_data.json → Fallback/duplicate item database (not runtime)
│ └── skills_data.json → Runtime skill database (loaded by SkillsDatabaseLoader)
├── scenes/
│   ├── world/
│   │   ├── world.tscn          → Main game world scene
│   │   ├── reikeuseu.tscn      → Specific world/zone scene
│   │   └── landscape_tilemaps.tscn
│   ├── entities/
│   │   ├── player/             → character.tscn, player.tscn, warrior.tscn, archer.tscn, mage.tscn, tank.tscn
│   │   │                         arrow.tscn, water_bullet.tscn, player_instancier.tscn
│   │   ├── enemies/            → enemy.tscn, enemy_water_bullet.tscn
│   │   │                         (30+ enemy variants: bone_scrappy, angry_hornet, dire_bear, etc.)
│   │   ├── items/              → drop.tscn
│   │   └── npcs/               → merchant.tscn
│   ├── ui/
│   │   ├── in_game_ui.tscn
│   │   ├── lootable_item_slot.tscn
│   │   ├── stat_container.tscn
│   │   ├── inventory_slot.tscn
│   │   ├── equipement_slot.tscn
│   │   ├── potion_slot.tscn
│   │   ├── selection_box.tscn
│   │   ├── merchant_store_slot.tscn
│   │   ├── merchant_buy_item_modal.tscn
│   │   └── item/               → armor_table_details.tscn, weapon_table_details.tscn,
│   │                              item_stats_row.tscn, gem_panel.tscn, item_card_details.tscn
│   └── components/             → (reserved)
├── scripts/
│   ├── autoloads/              → event_bus.gd, game_manager.gd, player_data.gd, save_manager.gd,
│   │                             stats_data.gd, stats_manager.gd, progression_manager.gd
│   ├── entities/               → character.gd, combatant.gd, npc.gd, player.gd, enemy.gd,
│   │   │                         warrior.gd, archer.gd, mage.gd, tank.gd, enemy_archer.gd, enemy_mage.gd,
│   │   │                         arrow.gd, water_bullet.gd, enemy_water_bullet.gd,
│   │   │                         enemies_spawner.gd, merchant.gd,
│   │   │                         in_game_ui.gd, lootable_item_slot.gd, inventory_slot.gd,
│   │   │                         equipement_slot.gd, potion_slot.gd, stat_container.gd,
│   │   │                         stats_ui.gd, equipable_table_details.gd, armor_table_details.gd,
│   │   │                         weapon_table_details.gd, gem_panel.gd, item_stats_row.gd,
│   │   │                         item_stats_upgrade_label.gd, merchant_buy_item_modal.gd,
│   │   │                         merchant_store_slot.gd, selection_box.gd, item_card_details.gd,
│   │   │                         ranged_combatant.gd, archer_unit.gd, mage_unit.gd,
│   │   │                         player_instancier.gd
│   │   └── state_machine/      → state.gd, state_machine.gd
│   │       └── states/
│   │           ├── player/     → player_idle_state.gd, player_run_state.gd, player_chase_state.gd,
│   │           │                 player_attack_state.gd, player_dead_state.gd
│   │           └── enemy/      → enemy_spawned_state.gd, enemy_idle_state.gd, enemy_wander_state.gd,
│   │                             enemy_patrol_state.gd, enemy_run_state.gd, enemy_chase_state.gd,
│   │                             enemy_attack_state.gd, enemy_dead_state.gd
│   ├── resources/              → attack_data.gd, drop.gd
│ └── utils/ → skills_database_loader.gd, verify_item_system.gd
└── resources/
    ├── classes/                → warrior.tres, archer.tres, mage.tres, tank.tres, priest.tres + character_classes.gd
    ├── stats/                  → warrior_stats.tres, archer_stats.tres, mage_stats.tres, tank_stats.tres, priest_stats.tres + character_stats.gd
    ├── attacks/                → combo attack configurations (.tres)
    ├── enemies/                → enemy_params.gd + (30+ enemy .tres files with spawn configs and sprite frames)
    │                             collisions/ (shape resources for all enemies)
    └── items/                  → data_item.gd, equipable_item.gd, weapon.gd, armor.gd, gem.gd,
        │                         consumable_item.gd, potion.gd, quest_item.gd
        │                         (Legacy: item.gd, equipable.gd, consumable.gd — deprecated)
        ├── gems/               → amethyst.tres, diamond.tres, emerald.tres, ruby.tres, sapphire.tres, topaz.tres
        ├── warrior/
        │   ├── weapons/        → hand_axe.tres, iron_dagger.tres
        │   └── armors/         → copper_breastplate.tres, iron_greaves.tres, iron_soldier_helm.tres, round_wooden_shield.tres
        └── mage/
            ├── weapons/        → (reserved)
            └── armors/         → (reserved)
```

---

## Data Files

| File | Lines | Role |
| :--- | :--- | :--- |
| `data/data_items.json` | 3,632 | **Editor item database** — read/written by `addons/item_db_selector` (`DB_PATH`). Structure: `equipables.weapons[]`, `equipables.armors[]`, `consumables[]`, `quest_items[]` with `item_id`, `item_name`, `price`, `max_stack`, `grid_coordinate`, `cell_size`, atlas grid coordinates, and base stats. |
| `data/items_data.json` | 3,632 | **Fallback/duplicate** — the addon `ALT_DB_PATH`. Head structure appears identical to `data_items.json`; byte equality was not verified. |
| `data/skills_data.json` | 590 | **Runtime skill database** — parsed by `SkillsDatabaseLoader` into `AttackSkill` / `BuffSkill` / `PassiveSkill` resources. Root `skills` → per class (`tank`, `warrior`, `archer`, `mage`, `priest`) → `passive` / `buff` / `attack` arrays. |

Neither item JSON is loaded by gameplay code at runtime; only the editor addon and `verify_item_system.gd` read them. `skills_data.json` is the only data file loaded during play.

---

## Physics Layers & Collision Settings

| Layer | Name | Purpose |
| :--- | :--- | :--- |
| **1** | `world` | Solid walls, terrain, tilemaps |
| **2** | `player` | Player physical boundaries |
| **3** | `enemy` | Enemy physical boundaries |
| **4** | `player_hitbox` | Player's damage-dealing areas |
| **5** | `enemy_hitbox` | Enemy's damage-dealing areas |
| **6** | `player_hurtbox` | Area where player accepts damage |
| **7** | `enemy_hurtbox` | Area where enemy accepts damage |
| **8** | `items` | Dropped item `DropItem` Area2D nodes |
| **9** | `npc_interaction` | NPC interaction zones |

### Navigation Layers
| Layer | Name | Purpose |
| :--- | :--- | :--- |
| **1** | `ground` | Walkable terrain for navigation |
| **2** | `cliffs` | Non-walkable elevated terrain |

### Hitbox / Hurtbox Settings

| Node | Layer | Mask | Monitoring | Monitorable |
| :--- | :--- | :--- | :--- | :--- |
| **Player Body CollisionShape** | 2 | 1 | — | — |
| **Enemy Body CollisionShape** | 3 | 1 | — | — |
| **Player Hurtbox** | 6 | none | OFF | ON |
| **Enemy Hurtbox** | 7 | none | OFF | ON |
| **Player Hitbox (Melee)** | 4 | 7 | ON | OFF |
| **Enemy Hitbox (Melee)** | 5 | 6 | ON | OFF |

---

## Node Groups

Registered in `project.godot` under `[global_group]`:

| Group | Used By |
| :--- | :--- |
| `character` | Base character nodes |
| `player` | Player body (used by enemy detection zone to acquire target) |
| `enemy` | Enemy bodies (used by projectile/hitbox hit detection, targeting) |
| `warrior` | Warrior-specific nodes |
| `archer` | Archer-specific nodes |
| `goblin` | Goblin-specific nodes |
| `BoneScrappy` | BoneScrappy enemy variant |
| `enemies_spawner` | `EnemiesSpawner` nodes (used by `GameManager.drop_item()`) |
| `pickable` | `DropItem` Area2D nodes (used by player's `PickableDetection`) |

---

## Resource Schemas

### `CharacterClass` (`character_classes.gd`)
```gdscript
class_name CharacterClass
extends Resource

enum PlayerType { TANK, WARRIOR, ARCHER, MAGE, PRIEST, ALL }

@export var player_type: PlayerType = PlayerType.WARRIOR
@export var avatar_texture: Texture2D
@export var speed: float = 300.0
@export var attack_range: float = 300.0
@export var combo_chain: Array[AttackData] = []
@export var base_stats: CharacterStats

func set_class_stats(stats: CharacterStats) -> void
func get_class_stats() -> CharacterStats
func get_class_stats_instance() -> CharacterStats
```

### `CharacterStats` (`character_stats.gd`)
```gdscript
class_name CharacterStats
extends Resource

# Base stats (allocated points are written back here by StatsData.sync_allocated_to_base)
@export var STR: int = 0
@export var REC: int = 0
@export var INT: int = 0
@export var DEX: int = 0
@export var WIS: int = 0
@export var LUC: int = 0
@export var CURRENT_HEALTH: float = 0.0   # Tracks live HP
@export var CURRENT_MANA: float = 0.0     # Tracks live MP

@export var __bonus_stats: Dictionary  # max_health, max_mana, STR, REC, INT, WIS, DEX, LUC, weapon_power, armor_defense, armor_resist

# Core lifecycle
func get_instance() -> CharacterStats                  # duplicate()
func update_current_health_and_mana() -> void          # resets CURRENT_HEALTH/MANA to max

# Stat formulas (all computed on the resource itself)
func get_max_hp() -> float      # 100 + (REC + bonus_REC) * 5 + bonus_max_health
func get_max_mp() -> float      # 50 + (WIS * 5) + bonus_max_mana
func get_current_hp() -> float
func get_current_mp() -> float
func set_current_hp(value: float) -> void   # clamped 0..get_max_hp()
func set_current_mp(value: float) -> void   # clamped 0..get_max_mp()
func get_physical_defense() -> float         # REC + bonus_armor_defense
func get_resist() -> float      # WIS + bonus_armor_resist
func get_melee_atk() -> float   # floor(total("STR")×1.3) + floor(total("DEX")×0.25) + total("weapon_power")
func get_ranged_atk() -> float  # floor(total("STR")×1.3) + floor(total("LUC")×0.3) + floor(total("DEX")×0.2) + total("weapon_power")
func get_magic_atk() -> float   # floor(total("INT")×1.3) + floor(total("WIS")×0.2) + total("weapon_power")
func get_crit_chance() -> float # floor(total("LUC") × 0.2) — percent
func get_crit_damage() -> float # 1.5 + floor(total("LUC") × 0.0075) — multiplier

# Allocation helpers
func get_allocated_stats() -> Dictionary         # {STR, REC, INT, WIS, DEX, LUC}
func get_base_stats_value(key: String) -> int
func from_dict_to_base_stats(stats: Dictionary) -> void  # writes dict into STR/REC/… fields
func get_total(key: String) -> int               # base + bonus

# Bonus management
func add_stat_bonus(stat: String, value: int) -> void
func remove_stat_bonus(stat: String, value: int) -> void
func add_stat_bonuses(bonuses: Dictionary) -> void
func remove_stat_bonuses(bonuses: Dictionary) -> void
func get_stats_bonus_dict() -> Dictionary
func get_primary_stats_breakdown() -> Dictionary
func get_secondary_stats_breakdown() -> Dictionary
```

### `AttackData` (`attack_data.gd`)
```gdscript
class_name AttackData
extends Resource

@export var anim_name: String = ""
@export var damage: float = 10.0
@export var combo_window: float = 1.2  # seconds to chain next hit
```

### `EnemyParams` (`enemy_params.gd`)
```gdscript
class_name EnemyParams
extends Resource

@export var enemy_name: String = "Enemy"
@export var enemy_avatar: Texture2D
@export var max_health: float = 100.0
@export var speed: float = 100.0
@export var attack_damage: float = 10.0
@export var attack_range: float = 70.0
@export var attack_cooldown: float = 2.2
@export var defense: float = 0.0
@export var resistance: float = 0.0
@export var xp_reward: int = 25
@export var custom_db_item_objects: Array[DataItem] = []
```

### Item System (`resources/items/`)
Inheritance chain:
```
DataItem
├── EquipableItem        # equipment_type: WEAPON / ARMOR / ACCESSORY
├── ConsumableItem       # potion / poison
└── QuestItem

Legacy chain (DEPRECATED): Item → Equipable (Weapon, Armor) / Consumable (Potion)
Gem extends the legacy Item base class.
```

#### `DataItem` (base — `data_item.gd`)
```gdscript
class_name DataItem
extends Resource

@export var item_id: String = ""
@export var item_name: String = ""
@export var price: int = 0
@export var max_stack: int = 1
@export var grid_coordinate: Vector2 = Vector2.ZERO
@export var cell_size: Vector2 = Vector2(64, 64)

var id: String  # Backward compatibility alias for item_id

func get_item_texture() -> AtlasTexture
```

#### `EquipableItem` (`equipable_item.gd`)
```gdscript
class_name EquipableItem
extends DataItem

enum EquipmentCategory { WEAPON, ARMOR, ACCESSORY }
enum ArmorType { SHIELD, CHEST, HEAD, LEGS_FEET, FEET, RING, NECKLACE }
enum WeaponType { DAGGER, SWORD, TWO_HANDED_SWORD, MELEE, TOOL_MELEE, AXE, TOOL_AXE, TWO_HANDED_AXE, MACE, TWO_HANDED_MACE, BOW, CROSSBOW, THROWING, POLEARM, STAFF, WAND }

@export var equipment_type: String = ""
@export var player_class: String = "ALL"
@export var required_level: int = 1
@export var base_damage: int = 0
@export var base_defense: int = 0
@export var upgrade_level: int = 0
@export var tradable: bool = true
@export var gems_slots_count: int = 0
@export var gems: Array[Gem] = []
@export var stat_bonus: Dictionary

const WEAPONS_ATLAS_PATH = "res://assets/sprites/items/weapons.png"
const ARMORS_ATLAS_PATH = "res://assets/sprites/items/armors.png"

func is_armor() -> bool
func get_item_texture() -> AtlasTexture
func get_gems() -> Array[Gem]
func get_effective_stats_breakdown() -> Dictionary
func get_gems_stats_bonus() -> Dictionary
```

#### `ConsumableItem` (`consumable_item.gd`)
```gdscript
class_name ConsumableItem
extends DataItem

enum ConsumableType { POTION, POISON }

@export var heal_amount: int = 0
@export var potion_type: String = "HEALTH"
```

#### `Gem` (`gem.gd`)
```gdscript
class_name Gem
extends Item  # Legacy inheritance

enum GemType { RUBY, SAPPHIRE, EMERALD, TOPAZ, AMETHYST, DIAMOND }

@export var gem_type: GemType
@export var gem_level: int = 1           # 1–3
@export var DEX: Array[float] = []
@export var STR: Array[float] = []
@export var LUC: Array[float] = []
@export var INT: Array[float] = []
@export var WIS: Array[float] = []
@export var REC: Array[float] = []

func get_dex_bonus() -> float
func get_str_bonus() -> float
func get_luc_bonus() -> float
func get_int_bonus() -> float
func get_wis_bonus() -> float
func get_rec_bonus() -> float
```

---

## HUD / UI Architecture (`in_game_ui.gd`, `stats_ui.gd`)

`InGameUI` has `process_mode = Node.PROCESS_MODE_ALWAYS` — UI stays active even when the game tree is paused.

**Tabs in HUD Panel (`TabContainer`):**
| Tab | Scene Node | Contents |
| :--- | :--- | :--- |
| **Stats** | `StatsPanel` | `StatContainer` rows (one per stat in `STAT_NAMES_NO_FLT`), points label, Save/Cancel buttons — managed by `StatsUI` |
| **Inventory** | `InventoryPanel` | 35 `InventorySlot` instances in a `GridContainer` |
| **Equipements** | `EquipementsPanel` | 9 wired `EquipementSlot` nodes |

**Potions Section (`$PotionsContainer`):**
Contains `health_potion_slot` and `mana_potion_slot` (`PotionSlot` instances).

**HUD toggle:** `PanelButton` (TextureButton) toggles `hud.visible`. Uses `openTexture` / `closeTexture` exports.

**Lootable items panel** (`$Control/LootableItemsTable`): Separate overlay. Contains a `GridContainer` with 20 `LootableItemSlot` instances. Pick All, Pick Selected, Cancel buttons.

**Popup tooltips:** Instantiated under `$Popups (Node2D)`. Only one tooltip active at a time (guarded by `item_table_details_instance` reference check).

### `StatsUI` (`stats_ui.gd`, `class_name StatsUI`, extends `Control`)
Dedicated UI controller for all stats-related display. Owned by `InGameUI`, which passes node references in via `setup_ui_references()`.

**Responsibilities:**
- Manages Hero HUD bars: `hp_bar`, `mana_bar`, `level_progress_bar`, `hp_label`, `mana_label`, `level_label`, `hero_avatar`.
- Manages Stats Panel: `stats_container` (VBoxContainer), `stats_points_label`, `save_stats_button`, `cancel_stats_button`.
- **Smooth tweening:** HP, MP, and XP bar updates animate with `Tween` (0.2s TRANS_SINE/EASE_OUT for HP/MP, 0.3s for XP).

**Signal connections (wired in `setup_ui_references()`):**
| Signal | Handler |
| :--- | :--- |
| `EventBus.stats_updated(stats_data)` | `update_stats(stats_data)` → updates panel + hero HUD |
| `EventBus.hero_hp_changed(current, max)` | `_on_hero_hp_changed` → smooth HP bar + label |
| `EventBus.hero_mp_changed(current, max)` | `_on_hero_mp_changed` → smooth MP bar + label |
| `EventBus.hero_xp_changed(current, total)` | `_on_hero_xp_changed` → smooth XP bar |
| `EventBus.stat_points_available_changed(n)` | `_on_stat_points_available_changed` → `update_stats_panel()` |
| `EventBus.level_up` | `_on_level_up` → updates level label and XP bar max |
| `EventBus.update_hero_avatar_texture` | `on_hero_avatar_texture` |

---

## Game Execution Flow

### Boot
1. Godot instantiates the autoloads in the order listed above.
2. `GameManager._ready()` calls `_initialize_managers()` (creates `LootManager`, `EquipmentManager`, `TargetingManager`, `InputManager` and adds them as children), then `connect_global_events()`, then `input_manager.initialize_cursors()`.
3. `world.tscn` loads: landscape/zone, `PlayerInstancier`, `EnemiesSpawner`, `InGameUI`, `Merchant`.

### Player creation
1. `PlayerInstancier._ready()` returns immediately when `Engine.is_editor_hint()` is true.
2. In-game it instantiates the selected class scene (`warrior.tscn`, `archer.tscn`, `mage.tscn`, or `tank.tscn`), adds it at `instance_position` (or its own position), and snaps the camera.
3. The class script calls `super._ready()`, loads its `resources/classes/<class>.tres`, assigns `combo_chain`, and calls `GameManager.register_player(self)`.
4. `GameManager.register_player()` stores `player_ref`, calls `stats_manager.initialize(...)` and `skills_manager.initialize(...)`, and adds both managers as children.
5. `StatsData.initialize_from_character_stats()` duplicates the class stats and refills HP/MP; `stats_updated` and `stat_points_available_changed` refresh the HUD.

### Per-frame
- `Character._process()` updates the debug state label; `StateMachine._process()` / `_physics_process()` delegate to the current state.
- Movement states poll input and call `_move()`, `_idle()`, `_chase_target()`, or `_move_to_ground_target()`, then `move_and_slide()`.
- `EnemiesSpawner` has no per-frame logic beyond timers; `Merchant._physics_process()` wanders between waypoints; `DropItem` counts down its despawn timer.

### Attack sequence (player)
1. The attack action reaches the player state / `_on_attack_pressed()`.
2. `_attack()` starts a combo or queues the next hit if inside the active window.
3. `_execute_attack()` sets the attack timescale, travels the `basic_attack` animation, and starts `ComboAttackCD`.
4. The animation track enables the melee `Hitbox`, or the projectile-spawn callback fires at the release frame.
5. Hits call `take_damage`; the combo timer advances or ends the chain via `attack_ended`.

### Skill sequence
1. `SkillSlot` click checks `can_cast_skill()` and emits `skill_slot_clicked`.
2. `GameManager.execute_skill()` applies buff skills or puts the player into the skill-attack flow.
3. Attack skills spawn their `active_scene_path` scene and run their own hit/CC logic.
4. Cooldowns run on `CDTimer`; buff lifetimes run on `BuffSkillDuration`, whose timeout emits `buff_skill_duration_ended`.

### Damage, death, loot, XP
1. Attacker rolls hit/crit, builds `hit_data`, calls `target.take_damage(hit_data)`.
2. Target subtracts absorption and defense (floor `1.0`), writes HP, flashes, updates UI.
3. At 0 HP the actor enters its dead state.
4. `EnemyDeadState` emits `EventBus.enemy_died`; `GameManager` grants XP, spawns drops, and the spawner queues a respawn after `respawn_cd`.
5. Crossing the XP threshold calls `level_up()`: level +1, stat/skill points, new XP target, refill HP/MP, emit `level_up`.

### Save / load
`SaveManager.save_game()` and `load_game()` operate on `user://save_game.json` as described in the autoload section. No menu wiring was found.

### Pause / HUD

`InGameUI` runs with `PROCESS_MODE_ALWAYS`, so HUD panels remain interactive while the tree is paused. `PanelButton` toggles `hud.visible` and swaps its texture.

---

## Coding Conventions

The project enforces the official GDScript file structure across all `.gd` scripts with `##` doc comments. Order:
`extends` → `class_name` → `signals` → `constants` → `exports` → `public/onready vars` → `built-in overrides` → `public methods` → `virtual methods` → `private methods` → `signal handlers`.

Section headers use the pattern: `# ─── Section Name ───...`.

All entities use a **Virtual Functions Override Pattern** to keep state machine code decoupled from concrete class logic:

| Function | Override Location | Base Class | Purpose |
| :--- | :--- | :--- | :--- |
| `_move()` | `Player.gd`, `Enemy.gd` | `Character.gd` | Physics movement (`velocity = dir * speed`) + travel run animation |
| `_idle()` | `Player.gd`, `Enemy.gd` | `Character.gd` | Zero velocity + travel idle animation |
| `_move_to_position(max_distance)` | `Player.gd` | N/A | Navigates using NavigationAgent2D toward current target |
| `_chase_target()` | `Player.gd` | N/A | Updates NavigationAgent to track enemy target, moves within attack range |
| `_move_to_ground_target()` | `Player.gd` | N/A | Moves toward ground position target, stops within 5 pixels |
| `_play_movement_animation()` | `Player.gd`, concrete enemies | `Character.gd` | Sets `parameters/run/blend_position` on the AnimationTree |
| `_play_idle_animation()` | `Player.gd`, concrete enemies | `Character.gd` | Sets `parameters/idle/blend_position` on the AnimationTree |
| `_attack()` | `Player.gd`, `Enemy.gd` | `Combatant.gd` | Start combo or trigger attack cooldown timer |
| `_die()` | `Player.gd`, `Enemy.gd` | `Combatant.gd` | `queue_free()` |
| `_on_damage_received()` | `Player.gd`, `Enemy.gd` | `Combatant.gd` | Hit flash, UI update, transition to DeadState |
| `_get_attack_damage()` | `Player.gd`, `Enemy.gd` | `Combatant.gd` | Returns current attack damage (stat-based for player, `attack_damage` for enemy) |
| `_get_physical_defense` | `Player.gd`, `Enemy.gd` | `Combatant.gd` | `StatsData.get_physical_defense()` for player; `enemy_params.defense` for enemy |
| `_play_attack_animation()` | `Player.gd`, concrete enemies | `Combatant.gd` / `Enemy.gd` | Sets attack blend position, travels to attack node |
| `_interact()` | Custom NPCs | `NPC.gd` | Virtual method for non-combat NPC interaction |

`take_damage(amount)` in `Combatant.gd` applies defense reduction: `reduced = max(1.0, amount - _get_physical_defense)`.

---

## Development Guidelines for AI Agents

1.  **Await Safely:** Always check `is_instance_valid(actor)` after any `await get_tree().create_timer(...).timeout` inside state scripts or character methods. The actor may be freed while the timer runs (e.g., enemy killed during attack cooldown).
2.  **Top-Level Projectiles:** `set_as_top_level(true)` must be called on projectile instances before positioning them. This detaches them from the shooter's transform hierarchy so they fly straight regardless of shooter movement.
3.  **State Machine Transitions:** Use lowercase string keys (e.g., `transitioned.emit("enemychasestate")`). The `StateMachine` calls `.to_lower()` on all lookups. Do not use enums for state transitions.
4.  **Hitbox Toggling:** Enable/disable `CollisionShape2D` nodes on Hitboxes exclusively from AnimationPlayer timeline tracks. Never enable hitboxes in persistent `_process`/`_physics_process` scripts.
5.  **Scene Inheritance:** All subclass scenes (Warrior, Archer, Mage, enemy variants) must be **Inherited Scenes** from their parent template (`Player.tscn` or `Enemy.tscn`) to preserve node configurations.
6.  **Item Drop-back:** Use `GameManager.drop_item(item)` to re-spawn items. Do not add `drop.tscn` instances directly to the scene tree from UI scripts.
7.  **Equipment Validation:** Always validate `player_class` and `required_level` via `GameManager._on_equip_item()` (triggered by `EventBus.equip_item`). Never equip items directly from UI scripts.
8.  **Equipment Keys:** `PlayerData.__equipable_items` uses string keys: `equipment_type.to_upper()` for most items. These must match exactly: `HELMET`, `CHEST`, `BOOTS`, `SHIELD`, `RING`, `AMULET`, `CLOAK`, `WEAPON`, `PET`.
9.  **Class Stats are Duplicated:** `CharacterClass.get_class_stats()` returns `base_stats` — `StatsData.initialize_from_character_stats()` duplicates this instance. After any equipment change, call `player_ref.character_class.set_class_stats(StatsData)` to persist back to the class resource.
10. **StateMachine awaits owner.ready:** State nodes access `actor` and `state_machine` via `@onready`. This works because `StateMachine._ready()` itself `await owner.ready` before entering any states. Do not reference `actor` in state `_init()` or before the state machine is ready.
11. **Character debug Label:** `Character.gd` has an `@onready var label: Label = $Label` that updates each `_process` frame to display the current state name. This is a development aid — keep the `Label` node in all character scenes.
12. **Stats Access Pattern:** Always read live stats through `StatsData` (returns the `CharacterStats` resource). Never hold a long-lived reference to the `CharacterStats` instance across frames — it could be replaced on re-initialization.
13. **StatsManager is NOT an autoload:** `StatsManager` is a plain `Node` class instantiated at `GameManager.stats_manager`. Do not reference it as a global. Call `StatsManager` methods only from `GameManager` signal handlers or via `EventBus` signals.
14. **HP/MP Signal Flow:** When player takes damage, emit `EventBus.hero_hp_changed(current_hp, max_hp)` — **not** `stats_updated`. `hero_hp_changed` triggers the smooth tween animation in `StatsUI`. `stats_updated` is for full stat panel refreshes (allocation, equipment changes, level up). Mixing them causes animation glitches.
15. **Targeting System:** Use the enum-based targeting system (`TargetType.ENEMY`, `TargetType.POSITION`, `TargetType.NONE`) for all player movement and combat decisions. Always check `is_targeting_enemy()` or `is_targeting_position()` before accessing target data. Clear targets via `clear_target()` when targets are destroyed or deselected.
16. **Enemy Selection:** Only one enemy can be selected at a time. Selection is managed via `GameManager.is_enemy_selected` and `GameManager.selected_enemy`. Use `EventBus.select_enemy(enemy)` and `EventBus.unselect_enemy()` to manage selection state. The `SelectionBox` node visibility indicates selection status.
17. **NavigationAgent2D Usage:** Both Player and Enemy use NavigationAgent2D. Always update `nav_agent.target_position` before calling navigation methods. Check `nav_agent.is_navigation_finished()` or distance checks to determine arrival.
18. **Enemy Spawner Drop Zone:** All item drops must be parented to the spawner's `DropZone` node, accessed via `enemy.get_parent().get_drop_zone()`. This ensures proper cleanup when items are picked up.
19. **Progression Manager:** Use `ProgressionManager.get_required_xp_for_level(level, scaler)` for all XP calculations. Do not hardcode XP values.
20. **Legacy Code:** The codebase contains deprecated item classes (`Item`, `Equipable`, `Consumable`, `Potion`) that are being replaced by `DataItem` hierarchy. New code should use `DataItem` → `EquipableItem` / `ConsumableItem` / `QuestItem`. `Gem` still extends legacy `Item` for backward compatibility.

---

## Known Issues & Technical Debt

Severity reflects impact on correctness/maintainability, not gameplay balance.

### High
| Issue | Evidence / Impact |
| :--- | :--- |
| `SkillData` getter/setter recursion | `get_skill_disabled()` calls `check_skill_requirements()`, which assigns `skill_disabled` — the setter path re-enters the getter. Risk of infinite recursion / editor hang. (`scripts/resources/skill_data.gd`, lines 33–36 and 44) |
| `required_player_level[level]` off-by-one | The array is indexed with the live player level (1-based) instead of `level - 1`. At max level the index equals `size()` → out-of-bounds. Entry 0 is never used. (`skill_data.gd`, line 44) |
| Dual item hierarchies | `DataItem` → `EquipableItem` / `ConsumableItem` / `QuestItem` coexists with legacy `Item` → `Equipable` / `Consumable` / `Potion`. `Gem` still extends the legacy `Item`, so a change to one chain silently skips the other. |
| Duplicate item databases | `data/data_items.json` and `data/items_data.json` are both 3,632 lines with the same top-level shape. The addon prefers `data_items.json` and falls back to `items_data.json`, so edits to only one file diverge silently. Byte equality was not verified. |
| Duplicated class stats | `CharacterClass.base_stats` and the live `StatsData` copy must be kept in sync via `set_class_stats()` after every equipment/save change. A missed call leaves stale max HP/MP and damage. |

### Medium
| Issue | Evidence / Impact |
| :--- | :--- |
| Hard-coded UI capacities | 35 inventory slots, 20 loot slots, 8 skill slots per row, 9 wired equipment slots (vs 10 `PlayerData` keys — no `GLOVES` slot). Layout changes require script edits. |
| Duplicated projectile logic | `arrow.gd`, `water_bullet.gd`, and `enemy_water_bullet.gd` re-implement travel, distance culling, and hit emission with small variations. |
| `Use` action is a stub | `inventory_slot.gd` prints `"use item"`; only the potion-slot `Consume` path applies effects. |
| `clear_slot()` sets `is_empty = false` | In the equipment-slot script the cleared state appears inverted; verify before depending on `is_empty`. |
| Debug print typo | `printerr("assing a collisation shape")` (misspelled) fires from collision setup code. |
| No automated tests | No test framework or CI config was found; `scripts/utils/verify_item_system.gd` is the only validation utility. |
| Save/load not wired to UI | `SaveManager` is fully implemented, but no menu button or autosave hook calls it in the inspected scripts. |

### Low
| Issue | Evidence / Impact |
| :--- | :--- |
| Identifier typos | `toggle_hud_visiblity`, `udpate_available_gold`, `switch_equipements`, `EquipementSlot`, `RegenrationBuffSkill`. Renaming touches many signal connections. |
| Deprecated code kept around | Legacy item scripts and the `switch_equipements` signal are unused/reserved; they add surface area for new contributors. |
| Reserved folders | `scenes/components/`, `resources/items/mage/`, `resources/items/warrior/armors/` are placeholders. |

### Not Verified
- Exact per-node collision layer/mask values in every `.tscn`.
- Byte equality of `data_items.json` vs `items_data.json`.
- Runtime call sites of `save_game()` / `load_game()` outside the manager itself.
- Balance intent behind the stat/XP formulas.

---

## Build & Development Workflow

### Requirements
- Godot **4.6** (the project was authored with 4.6; older 4.x versions may not open it).
- Windows with DirectX 12 for the configured mobile renderer. No external dependency manager or package step.

### Open / run
```bash
# Open the editor (first run imports assets)
godot --editor --path .

# Run the game directly (uses the main scene from project.godot)
godot --path .
```

### Editor addon
Enable `res://addons/item_db_selector/plugin.cfg` under **Project Settings → Plugins**. It registers an **Item DB Manager** main-screen panel and an inspector plugin. The panel reads/writes `res://data/data_items.json` (`DB_PATH`), falling back to `res://data/items_data.json` (`ALT_DB_PATH`).

### Validation utility
```bash
godot --headless --script res://scripts/utils/verify_item_system.gd
```
Run with the project as the working directory; exact exit codes/output were not verified.

### Save data
Saves live at `user://save_game.json` (on Windows: `%APPDATA%\Godot\app_userdata\<project name>\save_game.json`). Deleting the file is the reset path; no in-game reset was found.

### Not present
- No export presets, CI configuration, or automated test runner were verified in this repository.
- No build step beyond Godot's own import/export pipeline.

---

## Glossary

| Term | Meaning |
| :--- | :--- |
| **Actor** | The `Character` that owns a `StateMachine`; states reach it via `actor`. |
| **Autoload** | Godot singleton registered in `project.godot`; always available by name. |
| **`AttackData`** | Resource describing one combo step: animation name, damage, combo window. |
| **`CharacterClass`** | Resource holding class type, avatar, speed, attack range, combo chain, base stats. |
| **`CharacterStats`** | Resource holding base/current/bonus stats and all derived formulas (HP, MP, attacks, crit). |
| **`Combatant`** | Base class adding HP/defense/damage, hit flashing, and virtual combat hooks. |
| **`DataItem`** | Base item resource (`item_id`, `item_name`, price, stack, atlas grid, icon texture). |
| **`DropItem`** | `Area2D` world pickup for a `DataItem`; `pickable` group, despawns on a timer. |
| **`EnemyParams`** | Resource with enemy stats, attack config, XP reward, and possible drops. |
| **`EnemyRank`** | Difficulty tier enum (`NORMAL`, `CAPTAIN`, `BOSS`) driving XP and damage multipliers. |
| **`EquipableItem`** | Equipment resource with category, armor/weapon type, requirements, damage/defense, gems. |
| **Hitbox** | `Area2D` that deals damage; enabled only by AnimationPlayer tracks. |
| **Hurtbox** | `Area2D` that receives damage; usually not monitoring. |
| **`InGameUI`** | HUD root scene: hero bars, stats/inventory/equipment tabs, loot table, popups. |
| **Lootable item** | Pickup presentation layer (world drop + loot slot + inventory slot). |
| **`NavigationAgent2D`** | Pathfinding helper used by player click-to-move and enemy chase/patrol. |
| **`PlayerData`** | Autoload for level/XP, inventory, equipment dictionary, and potion lists. |
| **`ProgressionManager`** | Autoload computing XP thresholds and rank multipliers. |
| **`SaveManager`** | Autoload persisting/restoring progress as JSON. |
| **`SelectionBox`** | Visual node shown on the currently selected enemy. |
| **`Skill`** | Base skill resource; concrete `AttackSkill`, `BuffSkill`, `PassiveSkill`. |
| **`SkillsData`** | Autoload storing learned skills and skill points. |
| **`SkillsManager`** | Logic layer mutating `SkillsData` and emitting signals; not an autoload. |
| **`State`** | Abstract node implementing `enter/exit/update/physics_update/handle_input`. |
| **`StateMachine`** | Node registering child states and delegating callbacks to the current one. |
| **`StatsData`** | Autoload owning the live `CharacterStats` and allocation working/temp copies. |
| **`StatsManager`** | Plain `Node` inside `GameManager` that mutates `StatsData` and emits stat signals. |
| **`StatsUI`** | UI controller for hero bars and the stats panel, with tweened updates. |
| **`take_damage`** | Damage entry point: applies absorption/defense, updates HP/UI, may transition to dead. |

