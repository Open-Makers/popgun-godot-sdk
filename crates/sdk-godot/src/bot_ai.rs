//! 6DoF tactical space-dogfighting AI for local demo bots.
//!
//! Models classic Basic Fighter Maneuvers (BFM) over `rules-space` physics:
//! - Stateful finite-state machine (`Patrol`, `Intercept`, `TailChase`,
//!   `BreakOff`, `Evade`) with dwell timers, range hysteresis, and evade cooldown.
//! - Lead-pursuit intercept and stern-conversion ("get on six") attack runs.
//! - 3D Boids separation so squads fan out and flank instead of clumping.
//! - Direct velocity-to-thrust mapping calibrated to `rules-space` FreeSpace 2 flight.

use crate::genre::BasicInput as DotInput;

const BUTTON_FIRE: u8 = 1 << 0;
const BUTTON_BOOST: u8 = 1 << 1;

const MAX_EST_SPEED: f32 = 400.0;
const TELEPORT_SPEED_FACTOR: f32 = 1.6;
const RULE_MAX_SPEED: f32 = 250.0;
const SEPARATION_RADIUS: f32 = 30.0;
const ARENA_SOFT_RADIUS: f32 = 420.0;
const ARENA_SOFT_ALTITUDE: f32 = 150.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BotDifficulty {
    Easy = 0,
    Normal = 1,
    Hard = 2,
}

impl BotDifficulty {
    pub fn from_i32(v: i32) -> Self {
        match v {
            0 => Self::Easy,
            2 => Self::Hard,
            _ => Self::Normal,
        }
    }
}

/// Snapshot view of one ship for bot tactical decisions.
#[derive(Clone, Copy, Debug)]
pub struct EntityView {
    pub owner: u32,
    pub pos: [f32; 3],
    pub hp: u8,
    pub shield: f32,
    pub alive: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BotManeuver {
    Patrol,
    Intercept,
    TailChase,
    BreakOff,
    Evade,
}

#[derive(Clone, Copy, Debug)]
struct DifficultyProfile {
    cruise_speed: f32,
    attack_speed: f32,
    evade_speed: f32,
    desired_range: f32,
    lead_factor: f32,
    use_boost: bool,
    evade_cooldown: f32,
    fire_cadence: u64,
    fire_range: f32,
    fire_min_cos: f32,
    burst_shots: u8,
    burst_cooldown: f32,
}

impl DifficultyProfile {
    fn for_difficulty(d: BotDifficulty) -> Self {
        match d {
            BotDifficulty::Easy => Self {
                cruise_speed: 112.0,
                attack_speed: 165.0,
                evade_speed: 195.0,
                desired_range: 96.0,
                lead_factor: 0.45,
                use_boost: false,
                evade_cooldown: 5.0,
                fire_cadence: 24,
                fire_range: 210.0,
                fire_min_cos: 0.68,
                burst_shots: 3,
                burst_cooldown: 2.8,
            },
            BotDifficulty::Normal => Self {
                cruise_speed: 138.0,
                attack_speed: 205.0,
                evade_speed: 235.0,
                desired_range: 84.0,
                lead_factor: 0.80,
                use_boost: true,
                evade_cooldown: 3.5,
                fire_cadence: 14,
                fire_range: 265.0,
                fire_min_cos: 0.60,
                burst_shots: 4,
                burst_cooldown: 2.6,
            },
            BotDifficulty::Hard => Self {
                cruise_speed: 158.0,
                attack_speed: 235.0,
                evade_speed: 250.0,
                desired_range: 76.0,
                lead_factor: 1.0,
                use_boost: true,
                evade_cooldown: 2.6,
                fire_cadence: 9,
                fire_range: 310.0,
                fire_min_cos: 0.52,
                burst_shots: 5,
                burst_cooldown: 2.4,
            },
        }
    }
}

/// Per-bot stateful 6DoF tactical dogfighting controller.
#[derive(Clone, Debug)]
pub struct SpaceBotAi {
    seed: u64,
    orbit_sign: f32,
    alt_bias: f32,
    speed_scale: f32,
    range_scale: f32,

    maneuver: BotManeuver,
    state_timer: f32,
    evade_cooldown: f32,
    burst_cooldown: f32,
    burst_fired: u8,
    clock_secs: f32,
    break_dir: [f32; 3],

    last_snap_tick: Option<u32>,
    prev_alive: bool,
    prev_pos: Option<[f32; 3]>,
    vel: [f32; 3],
    prev_hp: u8,
    prev_shield: f32,

    tracked_target: Option<u32>,
    last_target_tick: Option<u32>,
    prev_target_pos: Option<[f32; 3]>,
    target_vel: [f32; 3],
    last_target_dir: [f32; 3],
}

impl SpaceBotAi {
    pub fn new(seed: u64) -> Self {
        let orbit_sign = if seed.is_multiple_of(2) { 1.0 } else { -1.0 };
        let h1 = ((seed.wrapping_mul(6364136223846793005).wrapping_add(1)) >> 33) as f32
            / (u32::MAX as f32 * 0.5);
        let h2 = ((seed.wrapping_mul(1442695040888963407).wrapping_add(7)) >> 33) as f32
            / (u32::MAX as f32 * 0.5);
        let alt_bias = (h1 - 0.5) * 2.0; // -1.0 .. 1.0
        let speed_scale = 0.90 + h1.clamp(0.0, 1.0) * 0.22; // 0.90 .. 1.12
        let range_scale = 0.92 + h2.clamp(0.0, 1.0) * 0.18; // 0.92 .. 1.10

        Self {
            seed,
            orbit_sign,
            alt_bias,
            speed_scale,
            range_scale,
            maneuver: BotManeuver::Patrol,
            state_timer: 0.0,
            evade_cooldown: 0.0,
            burst_cooldown: 0.0,
            burst_fired: 0,
            clock_secs: (seed % 97) as f32 * 0.37,
            break_dir: [orbit_sign, 0.35 * orbit_sign, 0.0],
            last_snap_tick: None,
            prev_alive: false,
            prev_pos: None,
            vel: [0.0; 3],
            prev_hp: 100,
            prev_shield: 100.0,
            tracked_target: None,
            last_target_tick: None,
            prev_target_pos: None,
            target_vel: [0.0; 3],
            last_target_dir: [0.0, 0.0, -1.0],
        }
    }

    pub fn maneuver(&self) -> BotManeuver {
        self.maneuver
    }

    pub fn estimated_vel(&self) -> [f32; 3] {
        self.vel
    }

    /// Advances the bot's tactical AI and returns `(DotInput, thrust_y_i8)` for `rules-space`.
    #[allow(clippy::too_many_arguments)]
    pub fn step(
        &mut self,
        me: EntityView,
        own_player_id: Option<u32>,
        entities: &[EntityView],
        difficulty: BotDifficulty,
        snapshot_tick: u32,
        tick_hz: u16,
        bot_tick: u32,
        dt: f32,
    ) -> (DotInput, i8) {
        let dt = dt.clamp(0.001, 0.25);
        self.clock_secs += dt;
        self.state_timer = (self.state_timer - dt).max(0.0);
        self.evade_cooldown = (self.evade_cooldown - dt).max(0.0);
        self.burst_cooldown = (self.burst_cooldown - dt).max(0.0);

        if !me.alive {
            self.reset_kinematics();
            return (DotInput::default(), 0);
        }

        let profile = DifficultyProfile::for_difficulty(difficulty);
        let took_damage = self.update_self_kinematics(me, snapshot_tick, tick_hz);
        let target = self.pick_target(me, own_player_id, entities);

        if let Some(t) = target {
            self.update_target_kinematics(t, snapshot_tick, tick_hz);
        } else {
            self.tracked_target = None;
            self.last_target_tick = None;
            self.prev_target_pos = None;
            self.target_vel = [0.0; 3];
        }

        // Advance tactical BFM state machine.
        self.update_maneuver(me, target, took_damage, profile);

        // Compute desired world-space velocity from current maneuver + steering forces.
        let (mut desired_vel, want_boost) = self.compute_desired_velocity(me, target, profile);

        // Boids separation from nearby ships so squads fan out and flank in 3D.
        let sep = compute_separation(me, entities);
        let sep_weight = if self.maneuver == BotManeuver::TailChase {
            42.0
        } else {
            58.0
        };
        desired_vel = v_add(desired_vel, v_scale(sep, sep_weight));

        // Soft arena boundary pull so dogfights stay in the playable volume.
        let bound = compute_arena_pull(me.pos);
        desired_vel = v_add(desired_vel, v_scale(bound, 95.0));

        let boost_active = want_boost && profile.use_boost;
        let max_v = profile.evade_speed * self.speed_scale * if boost_active { 1.45 } else { 1.0 };
        desired_vel = v_clamp_len(desired_vel, max_v);

        let thrust_vel = if boost_active {
            v_scale(desired_vel, 1.0 / 1.6)
        } else {
            desired_vel
        };
        let (tx, ty, tz) = velocity_to_thrust(self.vel, thrust_vel);

        // Note: `rules-space` maps `(thrust_x, thrust_y, -thrust_z)` to world `(x, y, z)`,
        // and `DotInput` maps `move_x = thrust_x`, `move_y = thrust_z` (`-world_z`).
        let mut input = DotInput {
            move_x: tx,
            move_y: tz,
            aim_x: 0,
            aim_y: 0,
            buttons: 0,
        };
        if boost_active {
            input.buttons |= BUTTON_BOOST;
        }

        if let Some(t) = target {
            let to_t = v_sub(t.pos, me.pos);
            let dist = v_len(to_t);
            if dist > 0.1 {
                let dir = v_scale(to_t, 1.0 / dist);
                input.aim_x = axis_to_i8(dir[0]);
                input.aim_y = axis_to_i8(-dir[2]);
                let my_spd = v_len(self.vel);
                let nose_aligned = if my_spd > 15.0 {
                    v_dot(v_scale(self.vel, 1.0 / my_spd), dir) >= profile.fire_min_cos
                } else {
                    true
                };
                let offensive = matches!(
                    self.maneuver,
                    BotManeuver::TailChase | BotManeuver::Intercept
                );
                if offensive
                    && nose_aligned
                    && dist <= profile.fire_range
                    && self.burst_cooldown <= 0.0
                    && (u64::from(bot_tick) + self.seed).is_multiple_of(profile.fire_cadence)
                {
                    input.buttons |= BUTTON_FIRE;
                    self.burst_fired += 1;
                    if self.burst_fired >= profile.burst_shots {
                        self.burst_fired = 0;
                        self.burst_cooldown = profile.burst_cooldown;
                    }
                }
            }
        }

        (input, ty)
    }

    fn reset_kinematics(&mut self) {
        self.prev_alive = false;
        self.prev_pos = None;
        self.vel = [0.0; 3];
        self.last_snap_tick = None;
        self.last_target_tick = None;
        self.maneuver = BotManeuver::Patrol;
        self.state_timer = 0.0;
        self.burst_cooldown = 0.0;
        self.burst_fired = 0;
    }

    /// Updates self velocity only when a newer server snapshot arrives. Returns `true` if damaged.
    fn update_self_kinematics(&mut self, me: EntityView, snapshot_tick: u32, tick_hz: u16) -> bool {
        let respawned = !self.prev_alive && me.alive;
        if respawned {
            self.prev_alive = true;
            self.prev_pos = Some(me.pos);
            self.vel = [0.0; 3];
            self.prev_hp = me.hp;
            self.prev_shield = me.shield;
            self.last_snap_tick = Some(snapshot_tick);
            return false;
        }

        let took_damage = me.shield + 0.5 < self.prev_shield || me.hp < self.prev_hp;
        self.prev_hp = me.hp;
        self.prev_shield = me.shield;
        self.prev_alive = true;

        let snap_dt = match self.last_snap_tick {
            Some(prev) if snapshot_tick > prev => {
                (snapshot_tick - prev) as f32 / f32::from(tick_hz.max(1))
            }
            None => {
                self.last_snap_tick = Some(snapshot_tick);
                self.prev_pos = Some(me.pos);
                return took_damage;
            }
            _ => return took_damage,
        };
        self.last_snap_tick = Some(snapshot_tick);

        if let Some(prev) = self.prev_pos {
            let delta = v_sub(me.pos, prev);
            let max_jump = RULE_MAX_SPEED * TELEPORT_SPEED_FACTOR * snap_dt.max(0.05);
            if v_len(delta) > max_jump {
                self.vel = [0.0; 3];
            } else {
                let inst = v_clamp_len(v_scale(delta, 1.0 / snap_dt.max(0.01)), MAX_EST_SPEED);
                // Smooth lightly (alpha = 0.55) to stay responsive while rejecting jitter.
                self.vel = v_lerp(self.vel, inst, 0.55);
            }
        }
        self.prev_pos = Some(me.pos);
        took_damage
    }

    fn update_target_kinematics(&mut self, target: EntityView, snapshot_tick: u32, tick_hz: u16) {
        if self.tracked_target != Some(target.owner) {
            self.tracked_target = Some(target.owner);
            self.last_target_tick = Some(snapshot_tick);
            self.prev_target_pos = Some(target.pos);
            self.target_vel = [0.0; 3];
            return;
        }
        let snap_dt = match self.last_target_tick {
            Some(prev) if snapshot_tick > prev => {
                (snapshot_tick - prev) as f32 / f32::from(tick_hz.max(1))
            }
            None => {
                self.last_target_tick = Some(snapshot_tick);
                self.prev_target_pos = Some(target.pos);
                return;
            }
            _ => return,
        };
        self.last_target_tick = Some(snapshot_tick);

        let Some(prev) = self.prev_target_pos else {
            self.prev_target_pos = Some(target.pos);
            return;
        };
        let delta = v_sub(target.pos, prev);
        let d = v_len(delta);
        if d > 1e-3 {
            let max_jump = RULE_MAX_SPEED * TELEPORT_SPEED_FACTOR * snap_dt.max(0.05) * 4.0;
            if d > max_jump {
                self.target_vel = [0.0; 3];
            } else {
                let inst = v_clamp_len(v_scale(delta, 1.0 / snap_dt.max(0.01)), MAX_EST_SPEED);
                self.target_vel = v_lerp(self.target_vel, inst, 0.35);
                if v_len(self.target_vel) > 15.0 {
                    self.last_target_dir = v_norm(self.target_vel);
                }
            }
            self.prev_target_pos = Some(target.pos);
        } else {
            self.target_vel = v_scale(self.target_vel, 0.92);
        }
    }

    fn pick_target(
        &self,
        me: EntityView,
        own_player_id: Option<u32>,
        entities: &[EntityView],
    ) -> Option<EntityView> {
        let rival_count = entities
            .iter()
            .filter(|e| e.alive && e.owner != me.owner)
            .count();
        let primary_hunter = (self.seed % 4) != 3 || rival_count <= 3;

        let mut best: Option<(f32, EntityView)> = None;
        for &e in entities {
            if !e.alive || e.owner == me.owner {
                continue;
            }
            let dist = v_len(v_sub(e.pos, me.pos));
            let is_human = Some(e.owner) == own_player_id;
            let mut score = if is_human {
                if primary_hunter {
                    dist * 0.22
                } else {
                    dist * 0.65
                }
            } else if primary_hunter && own_player_id.is_some() {
                dist + 240.0
            } else {
                dist + 45.0
            };
            if self.tracked_target == Some(e.owner) {
                score -= 25.0;
            }
            if best.is_none_or(|(bs, _)| score < bs) {
                best = Some((score, e));
            }
        }
        best.map(|(_, e)| e)
    }

    fn target_heading(&self) -> ([f32; 3], f32) {
        let t_spd = v_len(self.target_vel);
        let heading = if t_spd > 15.0 {
            v_scale(self.target_vel, 1.0 / t_spd)
        } else {
            self.last_target_dir
        };
        (heading, t_spd)
    }

    fn update_maneuver(
        &mut self,
        me: EntityView,
        target: Option<EntityView>,
        took_damage: bool,
        profile: DifficultyProfile,
    ) {
        let Some(t) = target else {
            self.maneuver = BotManeuver::Patrol;
            self.state_timer = 0.0;
            return;
        };

        let to_t = v_sub(t.pos, me.pos);
        let dist = v_len(to_t);
        let (t_heading, t_spd) = self.target_heading();
        let aspect_dot = if dist > 0.1 {
            v_dot(v_scale(to_t, -1.0 / dist), t_heading)
        } else {
            1.0
        };

        // 1. Damage reaction -> immediate corkscrew Evade (gated by cooldown to avoid stun-lock).
        if took_damage && self.evade_cooldown <= 0.0 && self.maneuver != BotManeuver::Evade {
            self.enter_evade(me.pos, t.pos, profile);
            return;
        }

        // 2. Check if opponent is closing on our six while we're moving.
        let my_spd = v_len(self.vel);
        if self.evade_cooldown <= 0.0
            && self.maneuver != BotManeuver::Evade
            && self.maneuver != BotManeuver::BreakOff
            && dist < 120.0
            && my_spd > 20.0
        {
            let my_fwd = v_scale(self.vel, 1.0 / my_spd);
            let dir_to_t = v_norm(to_t);
            let t_closing = t_spd > 20.0
                && v_dot(
                    v_scale(self.target_vel, 1.0 / t_spd),
                    v_scale(dir_to_t, -1.0),
                ) > 0.72;
            if v_dot(my_fwd, dir_to_t) < -0.55 && t_closing {
                self.enter_evade(me.pos, t.pos, profile);
                return;
            }
        }

        // 3. Overshoot protection: allow TailChase to hold stern range cleanly down to 34 m.
        match self.maneuver {
            BotManeuver::Intercept if dist < 48.0 => {
                self.enter_break_off(me.pos, t.pos);
                return;
            }
            BotManeuver::TailChase if dist < 34.0 || (dist < 56.0 && aspect_dot > 0.35) => {
                self.enter_break_off(me.pos, t.pos);
                return;
            }
            _ => {}
        }

        // 4. Respect minimum dwell timer for active maneuvers.
        if self.state_timer > 0.0 {
            return;
        }

        // 5. Hysteresis transitions between Patrol / Intercept / TailChase.
        match self.maneuver {
            BotManeuver::Patrol => {
                self.maneuver = if dist > 260.0 {
                    BotManeuver::Intercept
                } else {
                    BotManeuver::TailChase
                };
                self.state_timer = 2.0;
            }
            BotManeuver::Intercept => {
                if dist < 260.0 {
                    self.maneuver = BotManeuver::TailChase;
                    self.state_timer = 3.8;
                } else {
                    self.state_timer = 0.6;
                }
            }
            BotManeuver::TailChase => {
                if dist > 320.0 {
                    self.maneuver = BotManeuver::Intercept;
                    self.state_timer = 1.4;
                } else if aspect_dot > 0.45 && dist < 135.0 {
                    self.enter_break_off(me.pos, t.pos);
                } else {
                    self.state_timer = 3.2;
                }
            }
            BotManeuver::BreakOff | BotManeuver::Evade => {
                if ((self.clock_secs * 10.0) as u64 + self.seed).is_multiple_of(3) {
                    self.orbit_sign = -self.orbit_sign;
                }
                self.maneuver = if dist > 260.0 {
                    BotManeuver::Intercept
                } else {
                    BotManeuver::TailChase
                };
                self.state_timer = 3.0;
            }
        }
    }

    fn enter_break_off(&mut self, my_pos: [f32; 3], target_pos: [f32; 3]) {
        let away = v_norm(v_sub(my_pos, target_pos));
        let side = v_norm(v_cross(away, [0.0, 1.0, 0.0]));
        let climb = if self.alt_bias >= 0.0 { 0.65 } else { -0.65 };
        self.alt_bias = -self.alt_bias; // Alternate climb/dive on next break!
        self.break_dir = v_norm(v_add(
            v_add(v_scale(away, 0.55), v_scale(side, 0.85 * self.orbit_sign)),
            [0.0, climb, 0.0],
        ));
        self.maneuver = BotManeuver::BreakOff;
        self.state_timer = 1.75;
    }

    fn enter_evade(&mut self, my_pos: [f32; 3], target_pos: [f32; 3], profile: DifficultyProfile) {
        let away = v_norm(v_sub(my_pos, target_pos));
        let side = v_norm(v_cross(away, [0.0, 1.0, 0.0]));
        self.break_dir = v_norm(v_add(
            v_scale(away, 0.45),
            v_scale(side, 0.90 * self.orbit_sign),
        ));
        self.maneuver = BotManeuver::Evade;
        self.state_timer = 1.85;
        self.evade_cooldown = profile.evade_cooldown + 1.85;
    }

    fn compute_desired_velocity(
        &self,
        me: EntityView,
        target: Option<EntityView>,
        profile: DifficultyProfile,
    ) -> ([f32; 3], bool) {
        let cruise = profile.cruise_speed * self.speed_scale;
        let attack = profile.attack_speed * self.speed_scale;
        let evade = profile.evade_speed * self.speed_scale;
        let desired_range = (profile.desired_range * self.range_scale).max(80.0);

        let Some(t) = target else {
            // Smooth 3D figure-8 patrol loop around arena center.
            let a = self.clock_secs * 0.35 * self.orbit_sign;
            let goal = [
                a.cos() * 190.0,
                (a * 1.4).sin() * 45.0,
                (a * 2.0).sin() * 140.0,
            ];
            let dir = v_norm(v_sub(goal, me.pos));
            return (v_scale(dir, cruise * 0.8), false);
        };

        let to_t = v_sub(t.pos, me.pos);
        let dist = v_len(to_t).max(0.1);
        let los = v_scale(to_t, 1.0 / dist);
        let lead_time = (dist / 240.0).min(1.6) * profile.lead_factor;
        let lead_point = v_add(t.pos, v_scale(self.target_vel, lead_time));

        match self.maneuver {
            BotManeuver::Patrol => {
                let a = self.clock_secs * 0.4 * self.orbit_sign;
                let goal = [a.cos() * 180.0, (a * 1.3).sin() * 40.0, a.sin() * 180.0];
                (v_scale(v_norm(v_sub(goal, me.pos)), cruise * 0.85), false)
            }
            BotManeuver::Intercept => {
                let (t_heading, _) = self.target_heading();
                let up_ref = if t_heading[1].abs() > 0.9 {
                    [1.0, 0.0, 0.0]
                } else {
                    [0.0, 1.0, 0.0]
                };
                let side = v_norm(v_cross(t_heading, up_ref));
                let stern_entry = v_add(
                    v_sub(lead_point, v_scale(t_heading, desired_range * 0.85)),
                    v_add(
                        v_scale(side, 46.0 * self.orbit_sign),
                        [0.0, 22.0 * self.alt_bias, 0.0],
                    ),
                );
                let dir = v_norm(v_sub(stern_entry, me.pos));
                let boost = dist > 210.0;
                (
                    v_scale(dir, attack * if boost { 1.25 } else { 1.05 }),
                    boost,
                )
            }
            BotManeuver::TailChase => {
                let (t_heading, t_spd) = self.target_heading();
                let up_ref = if t_heading[1].abs() > 0.9 {
                    [1.0, 0.0, 0.0]
                } else {
                    [0.0, 1.0, 0.0]
                };
                let side = v_norm(v_cross(t_heading, up_ref));
                let stern_dist = desired_range.clamp(68.0, 115.0);
                let aspect_dot = v_dot(v_scale(los, -1.0), t_heading);

                if aspect_dot > -0.22 {
                    let entry_pt = v_add(
                        v_sub(t.pos, v_scale(t_heading, stern_dist * 0.80)),
                        v_add(
                            v_scale(side, stern_dist * 1.15 * self.orbit_sign),
                            [0.0, 20.0 * self.alt_bias, 0.0],
                        ),
                    );
                    let dir = v_norm(v_sub(entry_pt, me.pos));
                    let boost = dist > 165.0 || t_spd > attack * 0.78;
                    let vel = v_add(
                        v_scale(self.target_vel, 0.80),
                        v_scale(dir, attack * if boost { 1.15 } else { 0.95 }),
                    );
                    (vel, boost)
                } else {
                    let six_point = v_add(
                        v_sub(t.pos, v_scale(t_heading, stern_dist)),
                        v_add(
                            v_scale(side, 22.0 * self.orbit_sign),
                            [0.0, 14.0 * self.alt_bias, 0.0],
                        ),
                    );
                    let to_six = v_sub(six_point, me.pos);
                    let six_dist = v_len(to_six);
                    let aim_dir = v_norm(v_sub(lead_point, me.pos));

                    if six_dist > 42.0 || dist > stern_dist + 34.0 {
                        let boost = dist > stern_dist + 50.0
                            || (t_spd > attack * 0.75 && dist > stern_dist + 18.0);
                        let close_spd =
                            (six_dist * 1.65).clamp(42.0, attack * if boost { 1.15 } else { 0.88 });
                        let slot_dir = v_norm(v_add(to_six, v_scale(aim_dir, 22.0)));
                        let vel = v_add(self.target_vel, v_scale(slot_dir, close_spd));
                        (vel, boost)
                    } else {
                        let range_err = (dist - stern_dist).clamp(-24.0, 55.0);
                        let raw_pursuit = t_spd + range_err * 1.45;
                        let boost = raw_pursuit > RULE_MAX_SPEED * 0.92;
                        let max_pursuit = if boost {
                            RULE_MAX_SPEED * 1.50
                        } else {
                            RULE_MAX_SPEED
                        };
                        let pursuit_spd = raw_pursuit.clamp(0.0, max_pursuit);
                        let trim = v_scale(to_six, 0.55);
                        (v_add(v_scale(aim_dir, pursuit_spd), trim), boost)
                    }
                }
            }
            BotManeuver::BreakOff => {
                // Hard 3D climbing/diving break turn perpendicular to target.
                let boost = dist < 65.0;
                (v_scale(self.break_dir, evade), boost)
            }
            BotManeuver::Evade => {
                // 3D helical corkscrew around escape axis!
                let axis = v_norm(self.break_dir);
                let up_ref = if axis[1].abs() > 0.85 {
                    [1.0, 0.0, 0.0]
                } else {
                    [0.0, 1.0, 0.0]
                };
                let u = v_norm(v_cross(axis, up_ref));
                let v = v_norm(v_cross(axis, u));
                let spin = self.clock_secs * 3.8 * self.orbit_sign;
                let helix = v_add(v_scale(u, spin.cos() * 0.65), v_scale(v, spin.sin() * 0.65));
                let dir = v_norm(v_add(axis, helix));
                (v_scale(dir, evade), true)
            }
        }
    }
}

/// Converts `desired_vel` into quantized `rules-space` FreeSpace 2 thrust `(tx, ty, tz)`.
///
/// In `rules-space`, `target_vel = local_thrust * max_speed * boost`, so mapping
/// `desired_vel / max_speed` directly yields smooth, oscillation-free tracking.
pub fn velocity_to_thrust(_current_vel: [f32; 3], desired_vel: [f32; 3]) -> (i8, i8, i8) {
    let cmd = v_clamp_len(v_scale(desired_vel, 1.0 / RULE_MAX_SPEED), 1.0);
    (axis_to_i8(cmd[0]), axis_to_i8(cmd[1]), axis_to_i8(-cmd[2]))
}

fn compute_separation(me: EntityView, entities: &[EntityView]) -> [f32; 3] {
    let mut push = [0.0_f32; 3];
    for &other in entities {
        if !other.alive || other.owner == me.owner {
            continue;
        }
        let away = v_sub(me.pos, other.pos);
        let d = v_len(away);
        if d > 0.01 && d < SEPARATION_RADIUS {
            let weight = (SEPARATION_RADIUS - d) / SEPARATION_RADIUS;
            push = v_add(push, v_scale(away, weight / d));
        }
    }
    v_clamp_len(push, 1.5)
}

fn compute_arena_pull(pos: [f32; 3]) -> [f32; 3] {
    let mut pull = [0.0_f32; 3];
    let horiz = pos[0].hypot(pos[2]);
    if horiz > ARENA_SOFT_RADIUS {
        let excess = ((horiz - ARENA_SOFT_RADIUS) / 160.0).min(1.5);
        pull[0] -= (pos[0] / horiz) * excess;
        pull[2] -= (pos[2] / horiz) * excess;
    }
    if pos[1].abs() > ARENA_SOFT_ALTITUDE {
        let excess = ((pos[1].abs() - ARENA_SOFT_ALTITUDE) / 90.0).min(1.5);
        pull[1] -= pos[1].signum() * excess;
    }
    pull
}

fn axis_to_i8(v: f32) -> i8 {
    (v.clamp(-1.0, 1.0) * 127.0).round() as i8
}

fn v_add(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

fn v_sub(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

fn v_scale(a: [f32; 3], s: f32) -> [f32; 3] {
    [a[0] * s, a[1] * s, a[2] * s]
}

fn v_dot(a: [f32; 3], b: [f32; 3]) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn v_cross(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

fn v_len(a: [f32; 3]) -> f32 {
    v_dot(a, a).sqrt()
}

fn v_norm(a: [f32; 3]) -> [f32; 3] {
    let l = v_len(a);
    if l < 1e-5 {
        [0.0, 0.0, -1.0]
    } else {
        v_scale(a, 1.0 / l)
    }
}

fn v_clamp_len(a: [f32; 3], max_len: f32) -> [f32; 3] {
    let l = v_len(a);
    if l > max_len && l > 1e-5 {
        v_scale(a, max_len / l)
    } else {
        a
    }
}

fn v_lerp(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    [
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Local copy of `rules-space` FreeSpace 2 velocity tracking (dt = 1/30, max_speed = 250, damping = 2.5).
    fn sim_space_step(pos: &mut [f32; 3], vel: &mut [f32; 3], tx: i8, ty: i8, tz: i8, dt: f32) {
        let local = v_clamp_len(
            [
                f32::from(tx.max(-127)) / 127.0,
                f32::from(ty.max(-127)) / 127.0,
                -f32::from(tz.max(-127)) / 127.0,
            ],
            1.0,
        );
        let target_vel = v_scale(local, RULE_MAX_SPEED);
        let response = if v_dot(local, local) < 1e-4 {
            2.5 * 1.6
        } else {
            2.5 * 2.4
        };
        *vel = v_lerp(*vel, target_vel, (response * dt).min(1.0));
        *vel = v_clamp_len(*vel, RULE_MAX_SPEED);
        *pos = v_add(*pos, v_scale(*vel, dt));
    }

    #[test]
    fn velocity_controller_converges_smoothly_without_damping_bounce() {
        let mut pos = [0.0; 3];
        let mut vel = [0.0; 3];
        let desired = [100.0, 20.0, -40.0];
        let target_spd = v_len(desired);
        let dt = 1.0 / 30.0;

        for _ in 0..90 {
            let (tx, ty, tz) = velocity_to_thrust(vel, desired);
            sim_space_step(&mut pos, &mut vel, tx, ty, tz, dt);
        }
        let steady_spd = v_len(vel);
        assert!(
            (steady_spd - target_spd).abs() < 6.0,
            "expected steady speed near {target_spd:.1}, got {steady_spd:.1}"
        );
        // Verify speed stays flat over the next 30 ticks (no damping sawtooth).
        let mut min_spd = steady_spd;
        let mut max_spd = steady_spd;
        for _ in 0..30 {
            let (tx, ty, tz) = velocity_to_thrust(vel, desired);
            sim_space_step(&mut pos, &mut vel, tx, ty, tz, dt);
            let s = v_len(vel);
            min_spd = min_spd.min(s);
            max_spd = max_spd.max(s);
        }
        assert!(
            max_spd - min_spd < 4.0,
            "speed bounced too much: min={min_spd:.1}, max={max_spd:.1}"
        );
    }

    #[test]
    fn shield_hit_triggers_evade_and_cooldown_prevents_evade_lock() {
        let mut ai = SpaceBotAi::new(7);
        let mut me = EntityView {
            owner: 2,
            pos: [0.0, 0.0, -110.0],
            hp: 100,
            shield: 100.0,
            alive: true,
        };
        let player = EntityView {
            owner: 1,
            pos: [0.0, 0.0, 0.0],
            hp: 100,
            shield: 100.0,
            alive: true,
        };
        let dt = 1.0 / 30.0;
        ai.step(
            me,
            Some(1),
            &[me, player],
            BotDifficulty::Normal,
            1,
            30,
            1,
            dt,
        );

        // Shield takes damage (hull still 100) -> must enter Evade!
        me.shield = 75.0;
        ai.step(
            me,
            Some(1),
            &[me, player],
            BotDifficulty::Normal,
            2,
            30,
            2,
            dt,
        );
        assert_eq!(ai.maneuver(), BotManeuver::Evade);

        // Keep chipping shield every tick for 3 seconds: bot MUST exit Evade after dwell timer
        // because evade_cooldown prevents infinite re-triggering.
        let mut exited_evade = false;
        for tick in 3..120_u32 {
            me.shield = (me.shield - 0.8).max(0.0);
            ai.step(
                me,
                Some(1),
                &[me, player],
                BotDifficulty::Normal,
                tick,
                30,
                tick,
                dt,
            );
            if ai.maneuver() != BotManeuver::Evade {
                exited_evade = true;
                break;
            }
        }
        assert!(
            exited_evade,
            "bot remained stuck in Evade under continuous fire"
        );
    }

    #[test]
    fn respawn_and_teleport_do_not_spike_velocity_estimate() {
        let mut ai = SpaceBotAi::new(3);
        let mut me = EntityView {
            owner: 2,
            pos: [200.0, 50.0, -300.0],
            hp: 100,
            shield: 100.0,
            alive: true,
        };
        let dt = 1.0 / 30.0;
        ai.step(me, Some(1), &[me], BotDifficulty::Normal, 1, 30, 1, dt);

        // Die and respawn far away at origin.
        me.alive = false;
        ai.step(me, Some(1), &[me], BotDifficulty::Normal, 2, 30, 2, dt);
        me.alive = true;
        me.pos = [0.0, 0.0, 0.0];
        ai.step(me, Some(1), &[me], BotDifficulty::Normal, 3, 30, 3, dt);
        assert!(
            v_len(ai.estimated_vel()) < 1.0,
            "respawn spiked velocity estimate: {:?}",
            ai.estimated_vel()
        );
    }

    #[test]
    fn boids_separation_pushes_overlapping_bots_apart() {
        let a = EntityView {
            owner: 2,
            pos: [0.0, 0.0, 0.0],
            hp: 100,
            shield: 100.0,
            alive: true,
        };
        let b = EntityView {
            owner: 3,
            pos: [10.0, 0.0, 0.0],
            hp: 100,
            shield: 100.0,
            alive: true,
        };
        let push = compute_separation(a, &[a, b]);
        assert!(
            push[0] < -0.5,
            "expected negative X repulsion, got {push:?}"
        );
    }

    #[test]
    fn bot_converts_onto_moving_players_six_and_holds_stationary_six() {
        let mut ai = SpaceBotAi::new(1);
        let dt = 1.0 / 30.0;
        let mut player_pos = [0.0_f32, 0.0, 0.0];
        let player_vel = [0.0_f32, 0.0, -135.0];
        let mut bot_pos = [15.0_f32, 0.0, -220.0];
        let mut bot_vel = [0.0_f32; 3];

        for tick in 1..=210_u32 {
            player_pos = v_add(player_pos, v_scale(player_vel, dt));
            let me = EntityView {
                owner: 2,
                pos: bot_pos,
                hp: 100,
                shield: 100.0,
                alive: true,
            };
            let player = EntityView {
                owner: 1,
                pos: player_pos,
                hp: 100,
                shield: 100.0,
                alive: true,
            };
            let decoy = EntityView {
                owner: 5,
                pos: v_add(bot_pos, [38.0, 10.0, -15.0]),
                hp: 100,
                shield: 100.0,
                alive: true,
            };
            let (inp, vert) = ai.step(
                me,
                Some(1),
                &[me, player, decoy],
                BotDifficulty::Normal,
                tick,
                30,
                tick,
                dt,
            );
            let local = v_clamp_len(
                [
                    f32::from(inp.move_x.max(-127)) / 127.0,
                    f32::from(vert.max(-127)) / 127.0,
                    -f32::from(inp.move_y.max(-127)) / 127.0,
                ],
                1.0,
            );
            let boost = if inp.buttons & BUTTON_BOOST != 0 {
                1.6
            } else {
                1.0
            };
            let target_vel = v_scale(local, RULE_MAX_SPEED * boost);
            bot_vel = v_lerp(bot_vel, target_vel, (6.0 * dt).min(1.0));
            bot_pos = v_add(bot_pos, v_scale(bot_vel, dt));
        }

        let from_player = v_sub(bot_pos, player_pos);
        let dist = v_len(from_player);
        let aspect = v_dot(v_scale(from_player, 1.0 / dist), [0.0, 0.0, -1.0]);
        assert!(
            aspect < -0.30,
            "expected bot in player's rear 6-o'clock cone, got aspect {aspect:.2} at {dist:.1}m"
        );
    }

    #[test]
    fn bot_fires_salvo_bursts_with_cooling_window_for_shield_regen() {
        let mut ai = SpaceBotAi::new(2);
        let dt = 1.0 / 30.0;
        let mut player_pos = [0.0_f32, 0.0, 0.0];
        let player_vel = [0.0_f32, 0.0, -90.0];
        let mut bot_pos = [0.0_f32, 0.0, 90.0];
        let mut bot_vel = [0.0_f32, 0.0, -90.0];

        let mut shots = 0_u32;
        let mut saw_first_shot = false;
        let mut quiet_streak = 0_u32;
        let mut max_quiet_after_shot = 0_u32;

        for tick in 1..=210_u32 {
            player_pos = v_add(player_pos, v_scale(player_vel, dt));
            bot_pos = v_add(bot_pos, v_scale(bot_vel, dt));
            let me = EntityView {
                owner: 2,
                pos: bot_pos,
                hp: 100,
                shield: 100.0,
                alive: true,
            };
            let player = EntityView {
                owner: 1,
                pos: player_pos,
                hp: 100,
                shield: 100.0,
                alive: true,
            };
            let (inp, vert) = ai.step(
                me,
                Some(1),
                &[me, player],
                BotDifficulty::Normal,
                tick,
                30,
                tick,
                dt,
            );
            if inp.buttons & BUTTON_FIRE != 0 {
                shots += 1;
                saw_first_shot = true;
                quiet_streak = 0;
            } else if saw_first_shot {
                quiet_streak += 1;
                max_quiet_after_shot = max_quiet_after_shot.max(quiet_streak);
            }
            let local = v_clamp_len(
                [
                    f32::from(inp.move_x.max(-127)) / 127.0,
                    f32::from(vert.max(-127)) / 127.0,
                    -f32::from(inp.move_y.max(-127)) / 127.0,
                ],
                1.0,
            );
            bot_vel = v_lerp(bot_vel, v_scale(local, RULE_MAX_SPEED), (6.0 * dt).min(1.0));
        }

        assert!(shots >= 4, "expected at least one full salvo, got {shots}");
        assert!(
            max_quiet_after_shot >= 65,
            "expected >=65 quiet ticks (>2.1s) between salvos for shield regen, got {max_quiet_after_shot}"
        );
    }
}
