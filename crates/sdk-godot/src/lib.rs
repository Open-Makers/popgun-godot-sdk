//! GDExtension client: connects to a popgun node, optionally manages local demo bots,
//! and exposes replicated entities to GDScript (plus optional default cube rendering).

pub mod agent;
pub mod bot_ai;
pub mod genre;
mod macos_url;
pub mod online;
pub mod sector;
#[cfg(feature = "genre-survival")]
pub mod survival;

use crate::bot_ai::{BotDifficulty, EntityView, SpaceBotAi};
use crate::genre::{
    BTN_BOOST as BUTTON_BOOST, BTN_DRIFT as BUTTON_DRIFT, BTN_FIRE as BUTTON_FIRE,
    BTN_FIRE_MISSILE as BUTTON_FIRE_MISSILE, BasicInput as DotInput, DecodedEntity,
    FPS_FLAG_CROUCH as FPS_BTN_CROUCH, FPS_FLAG_FIRE as FPS_BTN_FIRE,
    FPS_FLAG_JUMP as FPS_BTN_JUMP, FPS_FLAG_SPRINT as FPS_BTN_SPRINT, FpsControlInput as FpsInput,
    GenreCodec, InputBuffer, lookup_genre,
};

use std::collections::{HashMap, HashSet};
use std::f32::consts::TAU;
use std::net::{SocketAddr, ToSocketAddrs};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use godot::classes::{BoxMesh, INode, Input, MeshInstance3D, Node, StandardMaterial3D};
use godot::global::Key;
use godot::prelude::*;
use net::{Channel, DEV_PRIVATE_KEY, DEV_PROTOCOL_ID, LinkStats, NetClient};
use protocol::{CORE_VERSION, Control, FullSnapshot, Hello, MapFile, MapFileError, Tick};

const DEFAULT_RULES_NAME: &str = "space";
const DEFAULT_PORT: u16 = 7777;
const ARENA_HALF_EXTENT: f32 = 50.0;
const MAX_LOCAL_BOTS: usize = 24;
const BOT_RETRY_COOLDOWN: Duration = Duration::from_secs(1);
const TELEMETRY_WINDOW: Duration = Duration::from_millis(250);
const TELEMETRY_EMA_ALPHA: f64 = 0.35;
const OWN_COLOR: Color = Color::from_rgb(0.15, 0.9, 0.3);
const OTHER_COLOR: Color = Color::from_rgb(0.85, 0.85, 0.85);

static NEXT_CLIENT_SEQ: AtomicU64 = AtomicU64::new(1);

struct PopgunExtension;

#[gdextension]
unsafe impl ExtensionLibrary for PopgunExtension {
    fn min_level() -> InitLevel {
        InitLevel::Core
    }

    fn on_stage_init(stage: InitStage) {
        if stage == InitStage::Core {
            macos_url::install_url_handler();
        }
    }
}

fn next_client_id() -> u64 {
    let base = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(1, |d| d.as_nanos() as u64);
    let seq = NEXT_CLIENT_SEQ.fetch_add(1, Ordering::Relaxed);
    base.wrapping_mul(6364136223846793005).wrapping_add(seq)
}

/// Converts Godot camera angles (`rotation.y` yaw, `rotation.x` pitch) and analog axes
/// into an authoritative [`FpsInput`].
///
/// Godot's `+rotation.y` turns counter-clockwise (facing `(-sin y, 0, -cos y)`), whereas
/// `rules-fps` uses clockwise yaw (`(sin y, 0, -cos y)`), so yaw is negated here.
fn godot_fps_to_input(
    move_forward: f32,
    move_right: f32,
    godot_yaw_rad: f32,
    pitch_rad: f32,
    buttons: u8,
    client_tick: u32,
) -> FpsInput {
    let server_yaw = (-godot_yaw_rad).rem_euclid(TAU);
    let yaw_mrad = (server_yaw * 1000.0).round().clamp(0.0, 6283.0) as i16;
    let pitch_mrad = (pitch_rad.clamp(-1.55, 1.55) * 1000.0).round() as i16;
    FpsInput {
        move_forward: axis_to_i8(move_forward),
        move_right: axis_to_i8(move_right),
        yaw_mrad,
        pitch_mrad,
        buttons,
        client_tick: Some(client_tick),
        weapon: 0,
        character: 0,
    }
}

fn dot_to_fps_input(dot: DotInput, client_tick: u32) -> FpsInput {
    FpsInput {
        move_forward: dot.move_y,
        move_right: dot.move_x,
        yaw_mrad: 0,
        pitch_mrad: 0,
        buttons: if (dot.buttons & BUTTON_FIRE) != 0 {
            FPS_BTN_FIRE
        } else {
            0
        },
        client_tick: Some(client_tick),
        weapon: 0,
        character: 0,
    }
}

fn axis_to_i8(v: f32) -> i8 {
    (v.clamp(-1.0, 1.0) * 127.0).round() as i8
}

/// Shortest signed delta from `from` to `to` on a `[-half, half]` wrap-around axis.
fn wrap_delta(to: f32, from: f32, half: f32) -> f32 {
    (to - from + half).rem_euclid(2.0 * half) - half
}

/// Applies the crouch override flag to an [`FpsInput`], ensuring crouch always suppresses sprint.
fn apply_fps_crouch(mut fps: FpsInput, crouch: bool) -> FpsInput {
    if crouch {
        fps.buttons = (fps.buttons | FPS_BTN_CROUCH) & !FPS_BTN_SPRINT;
    }
    fps
}

/// Deterministic SplitMix64 mixer for bot strafe bout durations and tactical crouch timing.
fn bot_hash(tick: u32, seed: u64, salt: u64) -> u64 {
    let mut x = u64::from(tick).wrapping_mul(0x9e37_79b9_7f4a_7c15)
        ^ seed.wrapping_mul(0xbf58_476d_1ce4_e5b9)
        ^ salt;
    x ^= x >> 30;
    x = x.wrapping_mul(0xbf58_476d_1ce4_e5b9);
    x ^= x >> 27;
    x = x.wrapping_mul(0x94d0_49bb_1331_11eb);
    x ^ (x >> 31)
}

/// Shortest signed angular delta in `[-PI, PI]` from `from` to `to` (both in radians).
fn shortest_angle_delta(from: f32, to: f32) -> f32 {
    (to - from + std::f32::consts::PI).rem_euclid(TAU) - std::f32::consts::PI
}

/// Computes authoritative [`FpsInput`] for a local FPS bot using plain (non-toroidal)
/// arena coordinates, respecting team membership, smooth aim slew, and organic strafing.
#[cfg(test)]
fn compute_fps_bot_input(
    me: DecodedEntity,
    entities: &[DecodedEntity],
    difficulty: BotDifficulty,
    tick: Tick,
    seed: u64,
    client_tick: u32,
) -> FpsInput {
    let mut state = FpsBotState::default();
    state.step(me, entities, difficulty, tick, seed, client_tick, 60)
}

#[allow(clippy::too_many_arguments)]
fn compute_fps_bot_input_stateful(
    state: &mut FpsBotState,
    me: DecodedEntity,
    entities: &[DecodedEntity],
    difficulty: BotDifficulty,
    tick: Tick,
    seed: u64,
    client_tick: u32,
    dt_ticks: u32,
    dt_sec: f32,
) -> FpsInput {
    let mut best: Option<(f32, f32, DecodedEntity)> = None;
    for &e in entities {
        if !e.alive || e.owner == me.owner {
            continue;
        }
        if me.team != 0 && e.team == me.team {
            continue;
        }
        let dx = e.x - me.x;
        let feet_dy = e.y - me.y;
        let dz = e.z - me.z;
        let dist_3d = (dx * dx + feet_dy * feet_dy + dz * dz).sqrt();
        // Strongly prefer enemies on the same deck over enemies one deck above/below.
        let score_dist_sq = dx * dx + dz * dz + (feet_dy * 4.5) * (feet_dy * 4.5);
        if best.is_none_or(|(s, _, _)| score_dist_sq < s) {
            best = Some((score_dist_sq, dist_3d, e));
        }
    }

    let (aim_weave, yaw_rate, fire_cadence) = match difficulty {
        BotDifficulty::Easy => (0.032_f32, 4.2_f32, 48_u64),
        BotDifficulty::Normal => (0.018_f32, 6.2_f32, 26_u64),
        BotDifficulty::Hard => (0.008_f32, 8.8_f32, 16_u64),
    };

    let bot_character = ((seed % 6) as u8) + 1;
    let phase = (tick as f32) * 0.03 + ((seed % 1000) as f32) * 0.00628;
    let dt_u16 = dt_ticks.min(u32::from(u16::MAX)) as u16;

    if state.strafe_dir == 0.0 {
        state.strafe_dir = if seed.is_multiple_of(2) { 1.0 } else { -1.0 };
        state.strafe_ticks_left = 45 + (bot_hash(tick, seed, 1) % 96) as u16;
    } else if dt_u16 > 0 {
        state.strafe_ticks_left = state.strafe_ticks_left.saturating_sub(dt_u16);
        if state.strafe_ticks_left == 0 {
            state.strafe_dir = -state.strafe_dir;
            state.strafe_ticks_left = 45 + (bot_hash(tick, seed, 2) % 96) as u16;
        }
    }
    if dt_u16 > 0 {
        state.crouch_ticks_left = state.crouch_ticks_left.saturating_sub(dt_u16);
        state.crouch_cooldown = state.crouch_cooldown.saturating_sub(dt_u16);
    }

    let Some((_, dist_3d, target)) = best else {
        let patrol_yaw = (phase * 0.5).rem_euclid(TAU);
        return FpsInput {
            move_forward: axis_to_i8(0.6),
            move_right: axis_to_i8(0.3 * state.strafe_dir),
            yaw_mrad: (patrol_yaw * 1000.0).round().clamp(0.0, 6283.0) as i16,
            pitch_mrad: 0,
            buttons: 0,
            client_tick: Some(client_tick),
            weapon: 1,
            character: bot_character,
        };
    };

    let dx = target.x - me.x;
    let dz = target.z - me.z;
    let horiz = dx.hypot(dz);
    let target_center_y = if target.crouched { 0.85 } else { 1.15 };
    let my_eye_y = if me.crouched { 1.05 } else { 1.60 };
    let dy = (target.y + target_center_y) - (me.y + my_eye_y);
    let feet_dy = target.y - me.y;
    let same_deck = feet_dy.abs() < 1.8;

    let weave_yaw = (phase * 2.1).sin() * aim_weave;
    let weave_pitch = (phase * 1.7).cos() * (aim_weave * 0.5);
    // Server forward is (sin y, 0, -cos y) -> yaw = atan2(dx, -dz).
    let raw_desired_yaw = if same_deck {
        dx.atan2(-dz)
    } else {
        // Steer longitudinally along the ship deck toward companionways instead of crab-walking.
        let z_dir = if dz.abs() > 0.5 {
            dz.signum()
        } else {
            state.strafe_dir
        };
        (0.25 * dx.signum()).atan2(-z_dir)
    };
    let desired_yaw = (raw_desired_yaw + weave_yaw).rem_euclid(TAU);
    let desired_pitch = (dy.atan2(horiz.max(0.1)) + weave_pitch).clamp(-1.4, 1.4);

    let first_aim = !state.aim_initialized;
    let yaw_err = if first_aim {
        state.smoothed_yaw = desired_yaw;
        state.smoothed_pitch = desired_pitch;
        state.aim_initialized = true;
        0.0
    } else if dt_sec > 0.0 {
        let yaw_delta = shortest_angle_delta(state.smoothed_yaw, desired_yaw);
        let max_yaw_step = yaw_rate * dt_sec;
        state.smoothed_yaw =
            (state.smoothed_yaw + yaw_delta.clamp(-max_yaw_step, max_yaw_step)).rem_euclid(TAU);
        let pitch_delta = desired_pitch - state.smoothed_pitch;
        let max_pitch_step = 3.8 * dt_sec;
        state.smoothed_pitch = (state.smoothed_pitch
            + pitch_delta.clamp(-max_pitch_step, max_pitch_step))
        .clamp(-1.4, 1.4);
        shortest_angle_delta(state.smoothed_yaw, desired_yaw)
    } else {
        shortest_angle_delta(state.smoothed_yaw, desired_yaw)
    };

    let server_yaw = state.smoothed_yaw;
    let pitch = state.smoothed_pitch;

    // Wire encoding: 1 = Flintlock, 2 = Cutlass, 3 = Blunderbuss.
    let weapon = if same_deck && dist_3d < 3.4 {
        2
    } else if same_deck && dist_3d < 13.0 && seed.is_multiple_of(3) {
        3
    } else {
        1
    };

    let (base_forward, base_strafe) = if !same_deck {
        (0.85, 0.25 * state.strafe_dir * (phase * 0.7).sin())
    } else if weapon == 2 {
        let fwd = if dist_3d < 1.05 {
            -0.30
        } else if dist_3d <= 1.45 {
            0.0
        } else {
            1.0
        };
        let strf = if dist_3d > 1.45 {
            0.45 * state.strafe_dir
        } else {
            0.30 * state.strafe_dir
        };
        (fwd, strf)
    } else {
        // Ranged engagement band hysteresis: advance above 10.0m, hold duel weave in 4.8..10.0m, backpedal < 4.2m.
        if dist_3d > 10.0 {
            state.prefer_advance = true;
        } else if dist_3d < 7.8 {
            state.prefer_advance = false;
        }
        let fwd = if dist_3d < 4.2 {
            -0.75
        } else if state.prefer_advance {
            0.85
        } else {
            0.25 * (phase * 0.9).sin()
        };
        let strf = 0.72 * state.strafe_dir;
        (fwd, strf)
    };

    // Personal-space horizontal repulsion from nearby alive actors (excluding current target).
    let mut rep_x = 0.0_f32;
    let mut rep_z = 0.0_f32;
    for &other in entities {
        if !other.alive || other.owner == me.owner || other.id == target.id {
            continue;
        }
        if (other.y - me.y).abs() >= 1.8 {
            continue;
        }
        let ox = me.x - other.x;
        let oz = me.z - other.z;
        let d = ox.hypot(oz);
        if d < 2.4 {
            let weight = (2.4 - d) / 2.4;
            let (nx, nz) = if d > 1e-4 {
                (ox / d, oz / d)
            } else {
                (1.0, 0.0)
            };
            rep_x += nx * weight;
            rep_z += nz * weight;
        }
    }
    let fwd_x = server_yaw.sin();
    let fwd_z = -server_yaw.cos();
    let right_x = server_yaw.cos();
    let right_z = server_yaw.sin();
    let sep_fwd = (rep_x * fwd_x + rep_z * fwd_z).clamp(-0.65, 0.65);
    let sep_right = (rep_x * right_x + rep_z * right_z).clamp(-0.65, 0.65);
    let desired_fwd = (base_forward + sep_fwd).clamp(-1.0, 1.0);
    let desired_right = (base_strafe + sep_right).clamp(-1.0, 1.0);

    if first_aim || (state.vel_fwd == 0.0 && state.vel_right == 0.0) {
        state.vel_fwd = desired_fwd;
        state.vel_right = desired_right;
    } else if dt_sec > 0.0 {
        let alpha = (dt_sec * 9.0).clamp(0.0, 1.0);
        state.vel_fwd += (desired_fwd - state.vel_fwd) * alpha;
        state.vel_right += (desired_right - state.vel_right) * alpha;
    }

    let mut buttons = 0u8;
    if dist_3d > 14.0 || (same_deck && weapon == 2 && dist_3d > 1.8) {
        buttons |= FPS_BTN_SPRINT;
    }
    let effective_range_ok = match weapon {
        2 => dist_3d < 2.6,
        3 => dist_3d < 16.0,
        _ => dist_3d < 55.0,
    };
    let fire_cone = if weapon == 2 { 0.48 } else { 0.24 };
    let can_fire = feet_dy.abs() < 1.65 && effective_range_ok && yaw_err.abs() <= fire_cone;
    let fired = can_fire && (u64::from(tick) + seed).is_multiple_of(fire_cadence);
    if fired {
        buttons |= FPS_BTN_FIRE;
        if same_deck
            && weapon != 2
            && (5.0..=18.0).contains(&dist_3d)
            && state.crouch_ticks_left == 0
            && state.crouch_cooldown == 0
            && bot_hash(tick, seed, 3).is_multiple_of(3)
        {
            state.crouch_ticks_left = 24 + (bot_hash(tick, seed, 4) % 32) as u16;
            state.crouch_cooldown = 160;
        }
    }
    if state.crouch_ticks_left > 0 {
        buttons = (buttons | FPS_BTN_CROUCH) & !FPS_BTN_SPRINT;
    }

    FpsInput {
        move_forward: axis_to_i8(state.vel_fwd),
        move_right: axis_to_i8(state.vel_right),
        yaw_mrad: (server_yaw * 1000.0).round().clamp(0.0, 6283.0) as i16,
        pitch_mrad: (pitch * 1000.0).round() as i16,
        buttons,
        client_tick: Some(client_tick),
        weapon,
        character: bot_character,
    }
}

/// Rolling-window stuck detector, wall-bypass steering, smooth aim slew, and tactical
/// locomotion state for FPS bots.
///
/// Map-blind and genre-crate-free: state advances solely on authoritative snapshot ticks
/// (never on render `delta` or wall-clock time), so steering is deterministic.
#[derive(Default)]
struct FpsBotState {
    last_bot_tick: Option<Tick>,
    last_snapshot_tick: Option<Tick>,
    anchor: Option<(f32, f32)>,
    window_ticks: u32,
    moving_ticks: u32,
    last_moving: bool,
    unstick_ticks_remaining: u32,
    ticks_since_unstick: u32,
    lateral_sign: f32,
    aim_initialized: bool,
    smoothed_yaw: f32,
    smoothed_pitch: f32,
    vel_fwd: f32,
    vel_right: f32,
    strafe_dir: f32,
    strafe_ticks_left: u16,
    crouch_ticks_left: u16,
    crouch_cooldown: u16,
    hop_cooldown: u16,
    prefer_advance: bool,
}

/// Net horizontal travel below this over a window while pushing horizontally means "blocked".
const FPS_BOT_STUCK_DISTANCE: f32 = 0.12;
const FPS_BOT_TELEPORT_DISTANCE: f32 = 5.0;

impl FpsBotState {
    fn reset(&mut self) {
        *self = Self::default();
    }

    #[allow(clippy::too_many_arguments)]
    fn step(
        &mut self,
        me: DecodedEntity,
        entities: &[DecodedEntity],
        difficulty: BotDifficulty,
        tick: Tick,
        seed: u64,
        snapshot_tick: Tick,
        tick_hz: u16,
    ) -> FpsInput {
        if !me.alive {
            self.reset();
            return FpsInput {
                client_tick: Some(snapshot_tick),
                ..FpsInput::default()
            };
        }
        let snap_dt_ticks = self
            .last_bot_tick
            .map_or(1, |prev| snapshot_tick.saturating_sub(prev));
        self.last_bot_tick = Some(snapshot_tick);
        let dt_sec = if snap_dt_ticks > 0 {
            (snap_dt_ticks as f32 / f32::from(tick_hz.max(1))).min(0.25)
        } else {
            0.0
        };
        let pursuit = compute_fps_bot_input_stateful(
            self,
            me,
            entities,
            difficulty,
            tick,
            seed,
            snapshot_tick,
            snap_dt_ticks,
            dt_sec,
        );
        self.steer(me, snapshot_tick, tick_hz, pursuit)
    }

    fn window_len(tick_hz: u16) -> u32 {
        (u32::from(tick_hz.max(1)) * 55).div_ceil(100).max(1)
    }

    fn unstick_len(tick_hz: u16) -> u32 {
        (u32::from(tick_hz.max(1)) * 115).div_ceil(100).max(1)
    }

    fn restart_window(&mut self, me: DecodedEntity) {
        self.anchor = Some((me.x, me.z));
        self.window_ticks = 0;
        self.moving_ticks = 0;
    }

    fn advance(&mut self, me: DecodedEntity, snap_dt_ticks: u32, tick_hz: u16) {
        let max_dt = u32::from(tick_hz.max(1)).saturating_mul(10);
        if snap_dt_ticks > max_dt {
            self.reset();
            self.restart_window(me);
            return;
        }
        self.hop_cooldown = self
            .hop_cooldown
            .saturating_sub(snap_dt_ticks.min(u32::from(u16::MAX)) as u16);
        let Some((ax, az)) = self.anchor else {
            self.restart_window(me);
            return;
        };
        if (me.x - ax).hypot(me.z - az) > FPS_BOT_TELEPORT_DISTANCE {
            self.reset();
            self.restart_window(me);
            return;
        }
        if self.unstick_ticks_remaining > 0 {
            let prev_rem = self.unstick_ticks_remaining;
            self.unstick_ticks_remaining =
                self.unstick_ticks_remaining.saturating_sub(snap_dt_ticks);
            let hop_end = Self::unstick_len(tick_hz).saturating_sub(6);
            if self.hop_cooldown == 0
                && prev_rem > hop_end
                && self.unstick_ticks_remaining <= hop_end
            {
                self.hop_cooldown = 110;
            }
            if self.unstick_ticks_remaining == 0 {
                self.ticks_since_unstick = 0;
                self.restart_window(me);
            }
            return;
        }
        self.ticks_since_unstick = self.ticks_since_unstick.saturating_add(snap_dt_ticks);
        self.window_ticks = self.window_ticks.saturating_add(snap_dt_ticks);
        if self.last_moving {
            self.moving_ticks = self.moving_ticks.saturating_add(snap_dt_ticks);
        }
        let window = Self::window_len(tick_hz);
        if self.window_ticks < window {
            return;
        }
        let moved = (me.x - ax).hypot(me.z - az);
        if moved < FPS_BOT_STUCK_DISTANCE && self.moving_ticks * 2 >= self.window_ticks {
            // Back-to-back triggers mean the previous side was also blocked: swap sides.
            let consecutive = self.ticks_since_unstick <= window * 2 && self.lateral_sign != 0.0;
            self.lateral_sign = if consecutive { -self.lateral_sign } else { 1.0 };
            self.unstick_ticks_remaining = Self::unstick_len(tick_hz);
        } else {
            self.restart_window(me);
        }
    }

    /// Post-processes pursuit input: while bypassing a wall it strafes laterally,
    /// keeps a ranged weapon (never cutlass), and suppresses blind fire into walls.
    fn steer(
        &mut self,
        me: DecodedEntity,
        snapshot_tick: Tick,
        tick_hz: u16,
        mut input: FpsInput,
    ) -> FpsInput {
        if !me.alive {
            self.reset();
            return input;
        }
        let snap_dt_ticks = self
            .last_snapshot_tick
            .map_or(0, |prev| snapshot_tick.wrapping_sub(prev));
        self.last_snapshot_tick = Some(snapshot_tick);
        if snap_dt_ticks > 0 || self.anchor.is_none() {
            self.advance(me, snap_dt_ticks, tick_hz);
        }
        if self.unstick_ticks_remaining > 0 {
            input.move_right = axis_to_i8(0.9 * self.lateral_sign);
            input.move_forward = axis_to_i8(-0.2);
            // Keep ranged weapon (1 = Flintlock, 3 = Blunderbuss); never cutlass (2).
            if input.weapon == 2 || input.weapon == 0 {
                input.weapon = 1;
            }
            input.buttons &= !(FPS_BTN_FIRE | FPS_BTN_CROUCH);
            let unstick_len = Self::unstick_len(tick_hz);
            if self.hop_cooldown == 0
                && self.unstick_ticks_remaining > unstick_len.saturating_sub(6)
            {
                input.buttons |= FPS_BTN_JUMP;
            }
        }
        self.last_moving =
            input.move_forward.unsigned_abs() > 32 || input.move_right.unsigned_abs() > 32;
        input
    }
}

/// Computes bot movement input hunting and lining up nose-on attack runs toward a target.
/// Note: `rules-test` maps input to world velocity as `(move_x, 0, -move_y)`.
fn compute_bot_input(
    my_x: f32,
    my_z: f32,
    target: Option<(f32, f32)>,
    difficulty: BotDifficulty,
    tick: Tick,
    seed: u64,
) -> DotInput {
    let phase = (tick as f32) * 0.05 + ((seed % 360) as f32).to_radians();
    let orbit_sign = if seed.is_multiple_of(2) { 1.0 } else { -1.0 };

    // (throttle, detect_range, desired_range, chase_strafe, close_strafe, fire_range, fire_cos, cadence)
    let (
        throttle,
        detect_range,
        desired_range,
        chase_strafe,
        close_strafe,
        fire_range,
        fire_cos,
        cadence,
    ) = match difficulty {
        BotDifficulty::Easy => (
            0.58_f32, 26.0_f32, 14.0_f32, 0.25_f32, 0.45_f32, 24.0_f32, 0.78_f32, 45_u64,
        ),
        BotDifficulty::Normal => (
            0.86_f32, 42.0_f32, 10.0_f32, 0.12_f32, 0.30_f32, 28.0_f32, 0.85_f32, 26_u64,
        ),
        BotDifficulty::Hard => (
            1.0_f32, 999.0_f32, 7.0_f32, 0.05_f32, 0.20_f32, 32.0_f32, 0.88_f32, 15_u64,
        ),
    };

    let (wx, wz, target_dir_and_dist) = match target {
        Some((tx, tz)) => {
            let dx = wrap_delta(tx, my_x, ARENA_HALF_EXTENT);
            let dz = wrap_delta(tz, my_z, ARENA_HALF_EXTENT);
            let dist = dx.hypot(dz);
            if dist < 0.01 {
                (phase.cos(), phase.sin(), None)
            } else if dist > detect_range {
                // Outside detection range: patrol the arena until picking up the player.
                let patrol_x = phase.cos() + (dx / dist) * 0.25;
                let patrol_z = (phase * 0.7).sin() + (dz / dist) * 0.25;
                (patrol_x, patrol_z, Some((dx / dist, dz / dist, dist)))
            } else {
                let nx = dx / dist;
                let nz = dz / dist;
                let px = -nz * orbit_sign;
                let pz = nx * orbit_sign;
                // Actively pursue nose-first when far; weave gently at attack range.
                let (radial, strafe) = if dist > desired_range {
                    (1.0_f32, chase_strafe)
                } else if dist < desired_range * 0.45 {
                    // Peel off briefly when too close to avoid sitting on top of the player.
                    (-0.4_f32, close_strafe * 1.4)
                } else {
                    // Periodic straight attack run mixed with light lateral weave.
                    let attack_wave = (phase * 1.3).sin();
                    (0.85_f32, close_strafe * attack_wave)
                };
                (
                    nx * radial + px * strafe,
                    nz * radial + pz * strafe,
                    Some((nx, nz, dist)),
                )
            }
        }
        None => (phase.cos(), (phase * 0.6).sin(), None),
    };

    let len = wx.hypot(wz).max(1e-4);
    let dir_x = wx / len;
    let dir_z = wz / len;
    let world_x = dir_x * throttle;
    let world_z = dir_z * throttle;

    let mut input = world_vector_to_input(world_x, world_z);
    if let Some((nx, nz, dist)) = target_dir_and_dist {
        // Only fire forward when the ship's nose is actually lined up with the target.
        let nose_dot = dir_x * nx + dir_z * nz;
        if dist < fire_range
            && nose_dot >= fire_cos
            && (u64::from(tick) + seed).is_multiple_of(cadence)
        {
            input.buttons |= BUTTON_FIRE;
        }
    }
    input
}

fn world_vector_to_input(world_x: f32, world_z: f32) -> DotInput {
    DotInput {
        move_x: axis_to_i8(world_x),
        // `rules-test` moves along `-move_y` on the Z axis.
        move_y: axis_to_i8(-world_z),
        aim_x: 0,
        aim_y: 0,
        buttons: 0,
    }
}

/// Rolling-window network & snapshot telemetry tracker for a single [`Session`].
///
/// Uses monotonic wall-clock [`Instant`] intervals and `saturating_sub` so
/// reconnects, `Engine.time_scale`, or paused scenes never spike or underflow.
struct NetTelemetry {
    window_start: Instant,
    prev_bytes_sent: u64,
    prev_bytes_received: u64,
    baseline_tick: Option<Tick>,
    snapshots_in_window: u64,
    inputs_in_window: u64,
    initialized: bool,
    kb_in_per_sec: f64,
    kb_out_per_sec: f64,
    snapshots_per_sec: f64,
    inputs_per_sec: f64,
    snapshot_rate_hz: f64,
}

impl NetTelemetry {
    fn new(now: Instant) -> Self {
        Self {
            window_start: now,
            prev_bytes_sent: 0,
            prev_bytes_received: 0,
            baseline_tick: None,
            snapshots_in_window: 0,
            inputs_in_window: 0,
            initialized: false,
            kb_in_per_sec: 0.0,
            kb_out_per_sec: 0.0,
            snapshots_per_sec: 0.0,
            inputs_per_sec: 0.0,
            snapshot_rate_hz: 0.0,
        }
    }

    fn record_snapshots(&mut self, count: u64, latest_tick: Option<Tick>) {
        self.snapshots_in_window = self.snapshots_in_window.saturating_add(count);
        if self.baseline_tick.is_none()
            && let Some(t) = latest_tick
        {
            self.baseline_tick = Some(t);
        }
    }

    fn record_input(&mut self) {
        self.inputs_in_window = self.inputs_in_window.saturating_add(1);
    }

    fn sample(&mut self, now: Instant, link: LinkStats, latest_tick: Tick) {
        let elapsed = now.saturating_duration_since(self.window_start);
        if elapsed < TELEMETRY_WINDOW {
            return;
        }
        let secs = elapsed.as_secs_f64();
        let bytes_in = link.bytes_received.saturating_sub(self.prev_bytes_received);
        let bytes_out = link.bytes_sent.saturating_sub(self.prev_bytes_sent);
        let raw_kb_in = (bytes_in as f64) / 1024.0 / secs;
        let raw_kb_out = (bytes_out as f64) / 1024.0 / secs;
        let raw_snaps = (self.snapshots_in_window as f64) / secs;
        let raw_inputs = (self.inputs_in_window as f64) / secs;
        let raw_tick_hz = match self.baseline_tick {
            Some(base) => (latest_tick.saturating_sub(base) as f64) / secs,
            None => 0.0,
        };

        if !self.initialized {
            self.kb_in_per_sec = raw_kb_in;
            self.kb_out_per_sec = raw_kb_out;
            self.snapshots_per_sec = raw_snaps;
            self.inputs_per_sec = raw_inputs;
            self.snapshot_rate_hz = raw_tick_hz;
            self.initialized = true;
        } else {
            let a = TELEMETRY_EMA_ALPHA;
            self.kb_in_per_sec = self.kb_in_per_sec * (1.0 - a) + raw_kb_in * a;
            self.kb_out_per_sec = self.kb_out_per_sec * (1.0 - a) + raw_kb_out * a;
            self.snapshots_per_sec = self.snapshots_per_sec * (1.0 - a) + raw_snaps * a;
            self.inputs_per_sec = self.inputs_per_sec * (1.0 - a) + raw_inputs * a;
            self.snapshot_rate_hz = self.snapshot_rate_hz * (1.0 - a) + raw_tick_hz * a;
        }

        self.window_start = now;
        self.prev_bytes_sent = link.bytes_sent;
        self.prev_bytes_received = link.bytes_received;
        if self.baseline_tick.is_some() {
            self.baseline_tick = Some(latest_tick);
        }
        self.snapshots_in_window = 0;
        self.inputs_in_window = 0;
    }
}

const MAX_FPS_INPUTS_PER_FRAME: usize = 4;

#[derive(Clone, Debug, PartialEq, Eq)]
struct MapIdentity {
    name: String,
    hash: u64,
    epoch: u16,
}

fn format_map_hash(hash: u64) -> String {
    format!("{hash:016x}")
}

fn format_sha256_hex(hash: &[u8; 32]) -> String {
    use std::fmt::Write;
    let mut s = String::with_capacity(64);
    for b in hash {
        let _ = write!(&mut s, "{b:02x}");
    }
    s
}

fn verify_map_file_bytes(map_file: Option<&MapFile>, bytes: &[u8]) -> i64 {
    let Some(file) = map_file else {
        return 1;
    };
    match file.verify(bytes) {
        Ok(()) => 0,
        Err(MapFileError::SizeMismatch) => 2,
        Err(MapFileError::HashMismatch) => 3,
        Err(MapFileError::BadUrl | MapFileError::BadSize) => 1,
    }
}

fn snapshot_matches_epoch(snapshot: &FullSnapshot, current_epoch: u16) -> bool {
    snapshot.map_epoch == current_epoch
}

struct Session {
    net: NetClient,
    rules_name: String,
    player_name: String,
    codec: &'static dyn GenreCodec,
    hello_sent: bool,
    welcomed: bool,
    rejected: Option<String>,
    player_id: Option<u32>,
    tick_hz: u16,
    tick: Tick,
    last_snapshot_tick: Tick,
    map_name: String,
    map_hash: u64,
    map_epoch: u16,
    pending_map_change: Option<MapIdentity>,
    map_file: Option<MapFile>,
    pending_map_file: Option<MapFile>,
    recent_inputs: Box<dyn InputBuffer>,
    send_accumulator: f64,
    last_fps_yaw_mrad: i16,
    last_fps_pitch_mrad: i16,
    telemetry: NetTelemetry,
}

impl Session {
    fn connect(addr: SocketAddr, rules_name: &str, player_name: &str) -> Result<Self, String> {
        let trimmed = rules_name.trim();
        let resolved_name = if trimmed.is_empty() {
            DEFAULT_RULES_NAME
        } else {
            trimmed
        };
        let codec = lookup_genre(resolved_name)?;
        let client_id = next_client_id();
        let net = NetClient::connect_dev(addr, DEV_PROTOCOL_ID, client_id, &DEV_PRIVATE_KEY)
            .map_err(|e| e.to_string())?;
        Ok(Self {
            net,
            rules_name: resolved_name.to_owned(),
            player_name: player_name.trim().to_owned(),
            codec,
            hello_sent: false,
            welcomed: false,
            rejected: None,
            player_id: None,
            tick_hz: 30,
            tick: 0,
            last_snapshot_tick: 0,
            map_name: String::new(),
            map_hash: 0,
            map_epoch: 0,
            pending_map_change: None,
            map_file: None,
            pending_map_file: None,
            recent_inputs: codec.make_input_buffer(),
            send_accumulator: 0.0,
            last_fps_yaw_mrad: 0,
            last_fps_pitch_mrad: 0,
            telemetry: NetTelemetry::new(Instant::now()),
        })
    }

    fn disconnect(&mut self) {
        if self.hello_sent {
            self.send_control(&Control::Leave);
            let _ = self.net.flush();
        }
        self.net.disconnect();
        let _ = self.net.flush();
    }

    fn send_control(&mut self, message: &Control) {
        self.net
            .send(Channel::ReliableOrdered, protocol::encode(message));
    }

    fn send_hello(&mut self) {
        if !self.player_name.is_empty() {
            self.send_control(&Control::SetPlayerName {
                name: self.player_name.clone(),
            });
        }
        self.send_control(&Control::Hello(Hello {
            core_version: CORE_VERSION,
            rules_name: self.rules_name.clone(),
            rules_version: self.codec.rules_version(),
        }));
    }

    fn handle_controls(&mut self, log_welcome: bool) -> Vec<Vec<u8>> {
        let mut rules_payloads = Vec::new();
        while let Some(bytes) = self.net.receive(Channel::ReliableOrdered) {
            match protocol::decode::<Control>(&bytes) {
                Ok(Control::Welcome(w)) => {
                    if log_welcome {
                        godot_print!(
                            "popgun: welcomed as player {} (map='{}' hash={:016x} epoch={})",
                            w.player_id,
                            w.map_name,
                            w.map_hash,
                            w.map_epoch,
                        );
                    }
                    self.welcomed = true;
                    self.player_id = Some(w.player_id);
                    self.tick_hz = w.tick_hz.max(1);
                    self.tick = w.server_tick;
                    self.map_name = w.map_name.clone();
                    self.map_hash = w.map_hash;
                    self.map_epoch = w.map_epoch;
                    self.pending_map_change = Some(MapIdentity {
                        name: w.map_name,
                        hash: w.map_hash,
                        epoch: w.map_epoch,
                    });
                    self.map_file = None;
                    self.pending_map_file = None;
                }
                Ok(Control::MapChange {
                    map_name,
                    map_hash,
                    map_epoch,
                    start_tick,
                }) => {
                    if log_welcome {
                        godot_print!(
                            "popgun: map changed to '{}' (hash={:016x} epoch={} start_tick={})",
                            map_name,
                            map_hash,
                            map_epoch,
                            start_tick,
                        );
                    }
                    self.map_name = map_name.clone();
                    self.map_hash = map_hash;
                    self.map_epoch = map_epoch;
                    self.tick = start_tick;
                    self.last_snapshot_tick = start_tick;
                    self.recent_inputs = self.codec.make_input_buffer();
                    self.pending_map_change = Some(MapIdentity {
                        name: map_name,
                        hash: map_hash,
                        epoch: map_epoch,
                    });
                    self.map_file = None;
                    self.pending_map_file = None;
                }
                Ok(Control::MapFile(file)) => {
                    if file.validate().is_ok() {
                        self.map_file = Some(file.clone());
                        self.pending_map_file = Some(file);
                    } else {
                        godot_error!("popgun: ignoring invalid map_file declaration");
                        self.map_file = None;
                        self.pending_map_file = None;
                    }
                }
                Ok(Control::Reject { reason }) => {
                    let msg = format!("{reason:?}");
                    godot_error!("popgun: rejected: {msg}");
                    self.rejected = Some(msg);
                }
                Ok(Control::RulesData(payload)) => {
                    rules_payloads.push(payload);
                }
                Ok(_) => {}
                Err(e) => {
                    godot_error!("popgun: bad control message: {e}");
                }
            }
        }
        rules_payloads
    }

    fn latest_snapshot(&mut self) -> Option<FullSnapshot> {
        let mut latest: Option<FullSnapshot> = None;
        let mut received_count = 0u64;
        while let Some(bytes) = self.net.receive(Channel::Unreliable) {
            match protocol::decode::<FullSnapshot>(&bytes) {
                Ok(s) => {
                    if !snapshot_matches_epoch(&s, self.map_epoch) {
                        continue;
                    }
                    received_count += 1;
                    if latest.as_ref().is_none_or(|l| s.tick > l.tick) {
                        latest = Some(s);
                    }
                }
                Err(e) => {
                    godot_error!("popgun: bad snapshot: {e}");
                }
            }
        }
        let fresh = latest.filter(|s| s.tick >= self.last_snapshot_tick);
        if received_count > 0 {
            self.telemetry
                .record_snapshots(received_count, fresh.as_ref().map(|s| s.tick));
        }
        fresh
    }

    fn drain_snapshots(&mut self) {
        while self.net.receive(Channel::Unreliable).is_some() {}
    }

    /// Sends one input per server tick period, carrying the newest `INPUT_REDUNDANCY` inputs.
    /// Returns `true` when an input tick was transmitted.
    fn send_input(&mut self, delta: f64, input: DotInput, vertical: i8) -> bool {
        self.send_accumulator += delta;
        let period = 1.0 / f64::from(self.tick_hz);
        if self.send_accumulator < period {
            return false;
        }
        self.send_accumulator %= period;
        self.tick += 1;
        let payload =
            self.recent_inputs
                .push_basic(self.tick, self.last_snapshot_tick, input, vertical);
        self.net.send(Channel::Unreliable, payload);
        self.telemetry.record_input();
        true
    }

    /// Sends one survival input per server tick period, carrying any pending reliable action.
    #[cfg(feature = "genre-survival")]
    fn send_survival_input(
        &mut self,
        delta: f64,
        input: DotInput,
        action_seq: u16,
        action: rules_survival::SurvivalAction,
    ) -> bool {
        self.send_accumulator += delta;
        let period = 1.0 / f64::from(self.tick_hz);
        if self.send_accumulator < period {
            return false;
        }
        self.send_accumulator %= period;
        self.tick += 1;
        if let Some(payload) = self.recent_inputs.push_survival(
            self.tick,
            self.last_snapshot_tick,
            input,
            action_seq,
            action,
        ) {
            self.net.send(Channel::Unreliable, payload);
            self.telemetry.record_input();
            return true;
        }
        false
    }

    /// Sends one or more FPS inputs per frame (capped at [`MAX_FPS_INPUTS_PER_FRAME`]) so a
    /// 60 fps Godot client keeps a 128 Hz server input queue fed without stalling.
    fn send_fps_input(&mut self, delta: f64, input: FpsInput) -> bool {
        self.send_accumulator += delta;
        let period = 1.0 / f64::from(self.tick_hz);
        if self.send_accumulator < period {
            return false;
        }
        let mut sent = false;
        let mut steps = 0usize;
        while self.send_accumulator >= period && steps < MAX_FPS_INPUTS_PER_FRAME {
            self.send_accumulator -= period;
            self.tick += 1;
            self.last_fps_yaw_mrad = input.yaw_mrad;
            self.last_fps_pitch_mrad = input.pitch_mrad;
            if let Some(payload) =
                self.recent_inputs
                    .push_fps(self.tick, self.last_snapshot_tick, input)
            {
                self.net.send(Channel::Unreliable, payload);
                self.telemetry.record_input();
                sent = true;
            }
            steps += 1;
        }
        if self.send_accumulator >= period {
            self.send_accumulator %= period;
        }
        sent
    }
}

struct BotSession {
    seed: u64,
    ai: SpaceBotAi,
    fps: FpsBotState,
    session: Session,
}

/// Authoritative UDP multiplayer client node for PopGun game servers.
///
/// Add `PopgunClient` to your scene tree to connect to a `popgun-node` server,
/// stream redundant player inputs at the negotiated server tick rate, receive
/// authoritative entity snapshots via [`get_entities`], spawn local stress-test
/// bots via [`configure_bots`], and read live link telemetry via [`get_net_stats`].
///
/// Quick start in GDScript:
/// ```gdscript
/// var client := PopgunClient.new()
/// client.auto_connect = false
/// client.render_default_cubes = false
/// add_child(client)
/// client.connect_to("127.0.0.1:7777")
/// ```
#[derive(GodotClass)]
#[class(base=Node)]
struct PopgunClient {
    /// Server address as `"host:port"` or `"ip:port"` (port defaults to `7777` if omitted).
    #[export]
    server_addr: GString,
    /// Genre ruleset name sent in `Hello` (`"space"`, `"fps"`, `"moba"`, or `"test"`).
    #[export]
    rules_name: GString,
    /// Optional player display name sent to the server via `Control::SetPlayerName`.
    player_name: String,
    /// When `true`, automatically calls [`connect_to`] with [`server_addr`] in `_ready()`.
    #[export]
    auto_connect: bool,
    /// When `true`, automatically spawns simple debug cubes for each replicated entity.
    /// Set to `false` when rendering your own 3D/2D nodes from [`get_entities`].
    #[export]
    render_default_cubes: bool,
    /// Enables or disables sending local player inputs to the server.
    #[export]
    input_enabled: bool,
    move_override: Option<(f32, f32, f32)>,
    aim_override: Option<(f32, f32)>,
    fire_override: bool,
    fire_latched: bool,
    missile_override: bool,
    missile_latched: bool,
    boost_override: bool,
    drift_override: bool,
    fps_input_override: Option<FpsInput>,
    fps_crouch_override: bool,
    fps_fire_latched: bool,
    fps_jump_latched: bool,
    fps_weapon: u8,
    fps_character: u8,
    connected_addr: Option<SocketAddr>,
    session: Option<Session>,
    session_epoch: u64,
    status_text: String,
    entities: Vec<DecodedEntity>,
    cubes: HashMap<u64, Gd<MeshInstance3D>>,
    #[cfg(feature = "genre-survival")]
    survival: survival::SurvivalClientState,
    bots_enabled: bool,
    desired_bot_count: usize,
    bot_difficulty: BotDifficulty,
    bot_retry_at: Option<Instant>,
    bots: Vec<BotSession>,
    base: Base<Node>,
}

#[godot_api]
impl INode for PopgunClient {
    fn init(base: Base<Node>) -> Self {
        Self {
            server_addr: "127.0.0.1:7777".into(),
            rules_name: DEFAULT_RULES_NAME.into(),
            player_name: String::new(),
            auto_connect: true,
            render_default_cubes: true,
            input_enabled: true,
            move_override: None,
            aim_override: None,
            fire_override: false,
            fire_latched: false,
            missile_override: false,
            missile_latched: false,
            boost_override: false,
            drift_override: false,
            fps_input_override: None,
            fps_crouch_override: false,
            fps_fire_latched: false,
            fps_jump_latched: false,
            fps_weapon: 0,
            fps_character: 0,
            connected_addr: None,
            session: None,
            session_epoch: 0,
            status_text: "Disconnected".into(),
            entities: Vec::new(),
            cubes: HashMap::new(),
            #[cfg(feature = "genre-survival")]
            survival: survival::SurvivalClientState::new(),
            bots_enabled: false,
            desired_bot_count: 0,
            bot_difficulty: BotDifficulty::Normal,
            bot_retry_at: None,
            bots: Vec::new(),
            base,
        }
    }

    fn ready(&mut self) {
        if self.auto_connect {
            let addr = self.server_addr.clone();
            self.connect_to(addr);
        }
    }

    fn exit_tree(&mut self) {
        self.shutdown_all("Disconnected");
    }

    fn process(&mut self, delta: f64) {
        let Some(session) = self.session.as_mut() else {
            return;
        };
        let dt = Duration::from_secs_f64(delta);
        if let Err(e) = session.net.update(dt) {
            let msg = format!("Network error: {e}");
            godot_error!("popgun: {msg}");
            self.shutdown_all(&msg);
            return;
        }
        if session.net.is_disconnected() {
            godot_error!("popgun: disconnected");
            self.shutdown_all("Disconnected");
            return;
        }
        if !session.net.is_connected() {
            return;
        }
        if !session.hello_sent {
            session.send_hello();
            session.hello_sent = true;
        }
        let rules_payloads = session.handle_controls(true);
        #[cfg(feature = "genre-survival")]
        if session.codec.is_survival() {
            for payload in rules_payloads {
                if let Err(err) = self.survival.apply_rules_data(&payload) {
                    godot_error!("popgun: bad survival world message: {err}");
                }
            }
        }
        #[cfg(not(feature = "genre-survival"))]
        let _ = rules_payloads;
        if let Some(reason) = session.rejected.clone() {
            self.shutdown_all(&format!("Rejected: {reason}"));
            return;
        }
        let pending_map = session.pending_map_change.take();
        let pending_map_file = session.pending_map_file.take();
        let was_welcomed = session.welcomed;
        if let Some(pid) = session.player_id {
            self.status_text = format!("Connected (Player #{pid})");
        }
        let snapshot = session.latest_snapshot();
        if was_welcomed {
            if session.codec.is_fps() {
                let mut fps_input = if !self.input_enabled {
                    FpsInput {
                        move_forward: 0,
                        move_right: 0,
                        yaw_mrad: session.last_fps_yaw_mrad,
                        pitch_mrad: session.last_fps_pitch_mrad,
                        buttons: 0,
                        client_tick: Some(session.last_snapshot_tick),
                        weapon: 0,
                        character: 0,
                    }
                } else if let Some(mut fps) = self.fps_input_override {
                    if self.fps_fire_latched {
                        fps.buttons |= FPS_BTN_FIRE;
                    }
                    if self.fps_jump_latched {
                        fps.buttons |= FPS_BTN_JUMP;
                    }
                    fps = apply_fps_crouch(fps, self.fps_crouch_override);
                    fps.client_tick = Some(session.last_snapshot_tick);
                    fps
                } else {
                    let mut fps = dot_to_fps_input(read_input(), session.last_snapshot_tick);
                    let input = Input::singleton();
                    let crouch = input.is_key_pressed(Key::CTRL)
                        || input.is_key_pressed(Key::C)
                        || self.fps_crouch_override;
                    fps = apply_fps_crouch(fps, crouch);
                    fps.yaw_mrad = session.last_fps_yaw_mrad;
                    fps.pitch_mrad = session.last_fps_pitch_mrad;
                    fps
                };
                // Always attach selected loadout (even while menu is open) using 1-based wire encoding.
                fps_input.weapon = self.fps_weapon + 1;
                fps_input.character = self.fps_character + 1;
                if session.send_fps_input(delta, fps_input) {
                    self.fps_fire_latched = false;
                    self.fps_jump_latched = false;
                }
            } else {
                let (mut input, vertical) = if !self.input_enabled {
                    (DotInput::default(), 0_i8)
                } else if let Some((wx, wy, wz)) = self.move_override {
                    (world_vector_to_input(wx, wz), axis_to_i8(wy))
                } else {
                    (read_input(), 0_i8)
                };
                if self.input_enabled
                    && let Some((ax, az)) = self.aim_override
                {
                    input.aim_x = axis_to_i8(ax);
                    input.aim_y = axis_to_i8(-az);
                }
                if self.input_enabled && (self.fire_override || self.fire_latched) {
                    input.buttons |= BUTTON_FIRE;
                }
                if self.input_enabled && (self.missile_override || self.missile_latched) {
                    input.buttons |= BUTTON_FIRE_MISSILE;
                }
                if self.input_enabled && self.boost_override {
                    input.buttons |= BUTTON_BOOST;
                }
                if self.input_enabled && self.drift_override {
                    input.buttons |= BUTTON_DRIFT;
                }
                let sent = {
                    #[cfg(feature = "genre-survival")]
                    {
                        if session.codec.is_survival() {
                            if !self.input_enabled {
                                self.survival.set_held_break(None);
                            }
                            let (action_seq, action) = self.survival.current_action();
                            session.send_survival_input(delta, input, action_seq, action)
                        } else {
                            session.send_input(delta, input, vertical)
                        }
                    }
                    #[cfg(not(feature = "genre-survival"))]
                    {
                        session.send_input(delta, input, vertical)
                    }
                };
                if sent {
                    self.fire_latched = false;
                    self.missile_latched = false;
                }
            }
        }
        if let Err(e) = session.net.flush() {
            godot_error!("popgun: flush failed: {e}");
        }
        let link = session.net.link_stats();
        let latest_tick = snapshot
            .as_ref()
            .map_or(session.last_snapshot_tick, |s| s.tick);
        session.telemetry.sample(Instant::now(), link, latest_tick);
        if let Some(map) = pending_map {
            self.entities.clear();
            for (_, mut cube) in self.cubes.drain() {
                cube.queue_free();
            }
            let name = GString::from(&map.name);
            let hash = GString::from(&format_map_hash(map.hash));
            let epoch = i64::from(map.epoch);
            self.base_mut().emit_signal(
                "map_changed",
                &[name.to_variant(), hash.to_variant(), epoch.to_variant()],
            );
        }
        if let Some(mf) = pending_map_file {
            let url = GString::from(&mf.url);
            let sha = GString::from(&format_sha256_hex(&mf.sha256));
            let size = i64::from(mf.size);
            self.base_mut().emit_signal(
                "map_file_ready",
                &[url.to_variant(), sha.to_variant(), size.to_variant()],
            );
        }
        if let Some(snapshot) = snapshot {
            self.ingest_snapshot(&snapshot);
        }
        if was_welcomed {
            self.reconcile_bots();
            self.step_bots(delta);
        }
    }
}

fn resolve_server_addr(addr: &str) -> Result<SocketAddr, String> {
    let trimmed = addr.trim();
    if trimmed.is_empty() {
        return Err("Address is empty (expected host[:port] or ip[:port])".into());
    }
    let with_port = if trimmed.contains(':') {
        trimmed.to_owned()
    } else {
        format!("{trimmed}:{DEFAULT_PORT}")
    };
    if let Ok(sock) = with_port.parse::<SocketAddr>() {
        return match sock {
            SocketAddr::V4(_) => Ok(sock),
            SocketAddr::V6(_) => Err(format!(
                "IPv6 address '{trimmed}' is not supported (use IPv4 or a hostname with an A record)"
            )),
        };
    }
    let resolved = with_port
        .to_socket_addrs()
        .map_err(|e| format!("Failed to resolve '{trimmed}' (expected host[:port]): {e}"))?;
    let mut saw_v6 = false;
    for sock in resolved {
        if sock.is_ipv4() {
            return Ok(sock);
        }
        saw_v6 = true;
    }
    if saw_v6 {
        Err(format!(
            "Host '{trimmed}' resolved only to IPv6, but client requires IPv4"
        ))
    } else {
        Err(format!("No addresses resolved for '{trimmed}'"))
    }
}

#[godot_api]
impl PopgunClient {
    /// Connects to a `popgun-node` UDP endpoint (`"host:port"` or `"ip:port"`, IPv4).
    ///
    /// Uses the development netcode key (`DEV_PRIVATE_KEY`) and closes any active session first.
    /// Returns `true` when the UDP socket was created and the handshake started.
    #[func]
    fn connect_to(&mut self, addr: GString) -> bool {
        self.shutdown_all("Disconnected");
        self.server_addr = addr.clone();
        let addr_text = addr.to_string();
        let parsed: SocketAddr = match resolve_server_addr(&addr_text) {
            Ok(a) => a,
            Err(msg) => {
                godot_error!("popgun: {msg}");
                self.status_text = msg;
                return false;
            }
        };
        let rules_name = self.rules_name.to_string();
        let player_name = self.player_name.clone();
        match Session::connect(parsed, &rules_name, &player_name) {
            Ok(session) => {
                let display = addr_text.trim();
                godot_print!("popgun: connecting to {display} ({parsed})");
                self.session_epoch = self.session_epoch.wrapping_add(1);
                self.connected_addr = Some(parsed);
                self.session = Some(session);
                self.status_text = format!("Connecting to {display}...");
                true
            }
            Err(e) => {
                let msg = format!("Connect failed: {e}");
                godot_error!("popgun: {msg}");
                self.status_text = msg;
                false
            }
        }
    }

    /// Sets the display name sent to the server on connect (and immediately if already connected).
    #[func]
    fn set_player_name(&mut self, name: GString) {
        let trimmed = name.to_string().trim().to_owned();
        self.player_name = trimmed.clone();
        if let Some(session) = self.session.as_mut() {
            session.player_name = trimmed.clone();
            if session.hello_sent && !trimmed.is_empty() {
                session.send_control(&Control::SetPlayerName { name: trimmed });
            }
        }
    }

    /// Gracefully disconnects the main session and all local demo bots.
    #[func]
    fn disconnect_from_server(&mut self) {
        self.shutdown_all("Disconnected");
    }

    /// Overrides keyboard movement with an analog world-space `(x, z)` vector (e.g. mouse steering).
    #[func]
    fn set_move_override(&mut self, world_x: f32, world_z: f32) {
        self.move_override = Some((world_x, 0.0, world_z));
    }

    /// Overrides keyboard movement with an analog 3D world-space `(x, y, z)` vector (e.g. 6DOF space flight).
    #[func]
    fn set_move_override_3d(&mut self, world_x: f32, world_y: f32, world_z: f32) {
        self.move_override = Some((world_x, world_y, world_z));
    }

    /// Restores default WASD / arrow-key movement.
    #[func]
    fn clear_move_override(&mut self) {
        self.move_override = None;
    }

    /// Overrides ship aim direction with a unit world-space `(x, z)` vector.
    #[func]
    fn set_aim_override(&mut self, world_x: f32, world_z: f32) {
        self.aim_override = Some((world_x, world_z));
    }

    /// Restores default aim (follows ship velocity).
    #[func]
    fn clear_aim_override(&mut self) {
        self.aim_override = None;
    }

    /// Sets whether the fire button bit is held for the next server input tick.
    #[func]
    fn set_fire_input(&mut self, firing: bool) {
        self.fire_override = firing;
        if firing {
            self.fire_latched = true;
        }
    }

    /// Sets whether the homing missile launch button bit is held (`rules-space`).
    #[func]
    fn set_missile_input(&mut self, firing: bool) {
        self.missile_override = firing;
        if firing {
            self.missile_latched = true;
        }
    }

    /// Sets whether the afterburner boost button bit is held (`rules-space`).
    #[func]
    fn set_boost_input(&mut self, boosting: bool) {
        self.boost_override = boosting;
    }

    /// Sets whether Flight Assist Off (Newtonian space drift) is active (`rules-space`).
    #[func]
    fn set_drift_input(&mut self, drifting: bool) {
        self.drift_override = drifting;
    }

    /// Sets first-person shooter input for `rules-fps`.
    ///
    /// - `move_forward` / `move_right`: analog movement in `[-1.0, 1.0]` (`+1` = forward / right).
    /// - `yaw_rad`: Godot `Node3D.rotation.y` in radians (`+` turns left); converted to server yaw internally.
    /// - `pitch_rad`: Godot `Camera3D.rotation.x` in radians (`+` looks up, clamped to `±1.55`).
    /// - `fire` / `jump` / `sprint`: action flags (`fire` and `jump` latch until the next transmitted tick).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn set_fps_input(
        &mut self,
        move_forward: f32,
        move_right: f32,
        yaw_rad: f32,
        pitch_rad: f32,
        fire: bool,
        jump: bool,
        sprint: bool,
    ) {
        let mut buttons = 0u8;
        if fire {
            buttons |= FPS_BTN_FIRE;
            self.fps_fire_latched = true;
        }
        if jump {
            buttons |= FPS_BTN_JUMP;
            self.fps_jump_latched = true;
        }
        if sprint && !self.fps_crouch_override {
            buttons |= FPS_BTN_SPRINT;
        }
        if self.fps_crouch_override {
            buttons |= FPS_BTN_CROUCH;
        }
        let ack = self.session.as_ref().map_or(0, |s| s.last_snapshot_tick);
        self.fps_input_override = Some(godot_fps_to_input(
            move_forward,
            move_right,
            yaw_rad,
            pitch_rad,
            buttons,
            ack,
        ));
    }

    /// Sets the authoritative FPS crouch override for subsequent [`set_fps_input`] and keyboard ticks.
    #[func]
    fn set_fps_crouch(&mut self, crouch: bool) {
        self.fps_crouch_override = crouch;
    }

    /// Clears the FPS input override set by [`set_fps_input`].
    #[func]
    fn clear_fps_input(&mut self) {
        self.fps_input_override = None;
        self.fps_crouch_override = false;
        self.fps_fire_latched = false;
        self.fps_jump_latched = false;
    }

    /// Sets the active FPS weapon slot (`0` = Flintlock, `1` = Cutlass, `2` = Blunderbuss)
    /// and pirate character index (`0..=5`). Pass a negative value to leave either field unchanged.
    #[func]
    fn set_fps_loadout(&mut self, weapon: i32, character: i32) {
        if weapon >= 0 {
            self.fps_weapon = weapon.clamp(0, 2) as u8;
        }
        if character >= 0 {
            self.fps_character = character.clamp(0, 5) as u8;
        }
    }

    /// Emitted when the server announces its active map on `Welcome` or `Control::MapChange`.
    #[signal]
    fn map_changed(map_name: GString, map_hash: GString, map_epoch: i64);

    /// Emitted when the server announces a downloadable map file via `Control::MapFile`.
    #[signal]
    fn map_file_ready(url: GString, sha256_hex: GString, size: i64);

    /// Returns the server's active map name (empty if not connected or map-less genre).
    #[func]
    fn get_map_name(&self) -> GString {
        let name = self.session.as_ref().map_or("", |s| s.map_name.as_str());
        GString::from(name)
    }

    /// Returns the server's active 64-bit map content hash as a 16-char lowercase hex string.
    #[func]
    fn get_map_hash(&self) -> GString {
        let hash = self.session.as_ref().map_or(0, |s| s.map_hash);
        GString::from(&format_map_hash(hash))
    }

    /// Returns the server's monotonic map epoch (`0` for the initial map, incremented on `changelevel`).
    #[func]
    fn get_map_epoch(&self) -> i64 {
        self.session.as_ref().map_or(0, |s| i64::from(s.map_epoch))
    }

    /// Returns the server's announced downloadable map file URL (empty when none).
    #[func]
    fn get_map_file_url(&self) -> GString {
        let url = self
            .session
            .as_ref()
            .and_then(|s| s.map_file.as_ref())
            .map_or("", |f| f.url.as_str());
        GString::from(url)
    }

    /// Returns the server's announced map file SHA-256 as 64 lowercase hex characters (empty when none).
    #[func]
    fn get_map_file_sha256(&self) -> GString {
        match self.session.as_ref().and_then(|s| s.map_file.as_ref()) {
            Some(f) => GString::from(&format_sha256_hex(&f.sha256)),
            None => GString::new(),
        }
    }

    /// Returns the server's announced map file size in bytes (`0` when none).
    #[func]
    fn get_map_file_size(&self) -> i64 {
        self.session
            .as_ref()
            .and_then(|s| s.map_file.as_ref())
            .map_or(0, |f| i64::from(f.size))
    }

    /// Verifies downloaded map bytes against the server's active `MapFile` declaration.
    ///
    /// Returns: `0` ok, `1` no map file, `2` size mismatch, `3` hash mismatch.
    #[func]
    fn verify_map_file(&self, bytes: PackedByteArray) -> i64 {
        let map_file = self.session.as_ref().and_then(|s| s.map_file.as_ref());
        verify_map_file_bytes(map_file, bytes.as_slice())
    }

    /// Encodes 3D collision mesh geometry and spawn points into the binary `.pgmap` format (`PGM1`).
    ///
    /// Requires the `genre-fps` feature (enabled in default SDK builds). Returns an empty
    /// `PackedByteArray` and logs an error if validation fails or `genre-fps` is disabled.
    #[func]
    fn encode_pgmap(
        map_name: GString,
        half_extent: f32,
        vertices: PackedVector3Array,
        indices: PackedInt32Array,
        spawn_positions: PackedVector3Array,
        spawn_teams: PackedInt32Array,
    ) -> PackedByteArray {
        #[cfg(feature = "genre-fps")]
        {
            let verts: Vec<[f32; 3]> = vertices
                .as_slice()
                .iter()
                .map(|v| [v.x, v.y, v.z])
                .collect();
            let mut idx_u32 = Vec::with_capacity(indices.len());
            for &i in indices.as_slice() {
                if i < 0 {
                    godot_error!("popgun: encode_pgmap negative triangle index {i}");
                    return PackedByteArray::new();
                }
                idx_u32.push(i as u32);
            }
            let mut spawns = Vec::with_capacity(spawn_positions.len());
            let teams = spawn_teams.as_slice();
            for (i, pos) in spawn_positions.as_slice().iter().enumerate() {
                let team = teams.get(i).copied().unwrap_or(0).clamp(0, 2) as u8;
                spawns.push(rules_fps::SpawnPoint {
                    position: [pos.x, pos.y, pos.z],
                    team,
                });
            }
            match encode_pgmap_raw(map_name.to_string(), half_extent, verts, idx_u32, spawns) {
                Ok(bytes) => PackedByteArray::from(bytes.as_slice()),
                Err(err) => {
                    godot_error!("popgun: encode_pgmap failed: {err}");
                    PackedByteArray::new()
                }
            }
        }
        #[cfg(not(feature = "genre-fps"))]
        {
            let _ = (
                map_name,
                half_extent,
                vertices,
                indices,
                spawn_positions,
                spawn_teams,
            );
            godot_error!("popgun: encode_pgmap requires sdk-godot built with feature 'genre-fps'");
            PackedByteArray::new()
        }
    }

    /// Computes the 16-char lowercase hex content hash of a binary `.pgmap` buffer.
    ///
    /// Returns an empty string if the buffer is invalid or `genre-fps` is disabled.
    #[func]
    fn hash_pgmap_bytes(bytes: PackedByteArray) -> GString {
        #[cfg(feature = "genre-fps")]
        {
            match rules_fps::pgmap::PgMap::decode(bytes.as_slice()) {
                Ok(map) => GString::from(&format_map_hash(map.content_hash())),
                Err(err) => {
                    godot_error!("popgun: hash_pgmap_bytes failed: {err}");
                    GString::new()
                }
            }
        }
        #[cfg(not(feature = "genre-fps"))]
        {
            let _ = bytes;
            godot_error!(
                "popgun: hash_pgmap_bytes requires sdk-godot built with feature 'genre-fps'"
            );
            GString::new()
        }
    }

    /// Returns `true` after the server has accepted `Hello` and sent `Welcome`.
    #[func]
    fn is_connected_to_server(&self) -> bool {
        self.session.as_ref().is_some_and(|s| s.welcomed)
    }

    /// Returns `true` while a UDP session is attempting the netcode + `Hello` handshake.
    #[func]
    fn is_connecting(&self) -> bool {
        self.session.as_ref().is_some_and(|s| !s.welcomed)
    }

    /// Returns a human-readable connection status string (e.g. `"Connected (Player #1)"`).
    #[func]
    fn get_status_text(&self) -> GString {
        GString::from(&self.status_text)
    }

    /// Returns the server-assigned player ID, or `-1` when not yet welcomed.
    #[func]
    fn get_player_id(&self) -> i64 {
        self.session
            .as_ref()
            .and_then(|s| s.player_id)
            .map_or(-1, i64::from)
    }

    /// Returns the server simulation tick of the latest ingested snapshot (`0` before first snapshot).
    #[func]
    fn get_snapshot_tick(&self) -> i64 {
        self.session
            .as_ref()
            .map_or(0, |s| s.last_snapshot_tick as i64)
    }

    /// Returns live transport and snapshot telemetry for HUDs and diagnostics.
    ///
    /// Always returns the same dictionary keys (zeroed when disconnected):
    /// - `connected` (`bool`): `true` when welcomed by the server.
    /// - `session_epoch` (`int`): increments on each [`connect_to`] call (use to reset HUD graphs).
    /// - `rtt_ms` (`float`): smoothed round-trip time in milliseconds.
    /// - `packet_loss` (`float`): packet loss fraction in `[0.0, 1.0]`.
    /// - `bytes_sent` / `bytes_received` (`int`): cumulative message payload bytes (excludes UDP/netcode headers).
    /// - `kb_in_per_sec` / `kb_out_per_sec` (`float`): smoothed message payload throughput in KB/s.
    /// - `snapshots_per_sec` (`float`): received snapshot packets per second (before per-frame dedup).
    /// - `inputs_per_sec` (`float`): transmitted client input packets per second.
    /// - `server_tick_hz` (`int`): negotiated server tick rate from `Welcome`.
    /// - `snapshot_rate_hz` (`float`): observed authoritative snapshot tick advance per second.
    /// - `snapshot_rate_ratio` (`float`): `snapshot_rate_hz / server_tick_hz` (`1.0` = nominal pace).
    /// - `snapshot_tick` (`int`): latest authoritative server tick.
    /// - `entity_count` (`int`): number of replicated entities in the latest snapshot.
    /// - `bot_count` (`int`): active local demo bots currently connected/connecting.
    /// - `desired_bot_count` (`int`): requested local demo bot count from [`configure_bots`].
    #[func]
    fn get_net_stats(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let desired_bots = if self.bots_enabled {
            self.desired_bot_count as i64
        } else {
            0
        };
        d.set("session_epoch", self.session_epoch as i64);
        d.set("entity_count", self.entities.len() as i64);
        d.set("bot_count", self.bots.len() as i64);
        d.set("desired_bot_count", desired_bots);

        if let Some(session) = self.session.as_ref() {
            let link = session.net.link_stats();
            let tick_hz = f64::from(session.tick_hz.max(1));
            let snap_hz = session.telemetry.snapshot_rate_hz;
            d.set("connected", session.welcomed);
            d.set("rtt_ms", link.rtt.as_secs_f64() * 1000.0);
            d.set("packet_loss", link.packet_loss);
            d.set("bytes_sent", link.bytes_sent as i64);
            d.set("bytes_received", link.bytes_received as i64);
            d.set("kb_in_per_sec", session.telemetry.kb_in_per_sec);
            d.set("kb_out_per_sec", session.telemetry.kb_out_per_sec);
            d.set("snapshots_per_sec", session.telemetry.snapshots_per_sec);
            d.set("inputs_per_sec", session.telemetry.inputs_per_sec);
            d.set("server_tick_hz", i64::from(session.tick_hz));
            d.set("snapshot_rate_hz", snap_hz);
            d.set("snapshot_rate_ratio", snap_hz / tick_hz);
            d.set("snapshot_tick", session.last_snapshot_tick as i64);
            d.set("map_name", session.map_name.as_str());
            d.set("map_hash", format_map_hash(session.map_hash).as_str());
            d.set("map_epoch", i64::from(session.map_epoch));
        } else {
            d.set("connected", false);
            d.set("rtt_ms", 0.0_f64);
            d.set("packet_loss", 0.0_f64);
            d.set("bytes_sent", 0_i64);
            d.set("bytes_received", 0_i64);
            d.set("kb_in_per_sec", 0.0_f64);
            d.set("kb_out_per_sec", 0.0_f64);
            d.set("snapshots_per_sec", 0.0_f64);
            d.set("inputs_per_sec", 0.0_f64);
            d.set("server_tick_hz", 0_i64);
            d.set("snapshot_rate_hz", 0.0_f64);
            d.set("snapshot_rate_ratio", 0.0_f64);
            d.set("snapshot_tick", 0_i64);
            d.set("map_name", "");
            d.set("map_hash", "0000000000000000");
            d.set("map_epoch", 0_i64);
        }
        d
    }

    /// Returns the latest authoritative entity list as an `Array` of `Dictionary` items.
    ///
    /// Each dictionary contains: `id` (`int`), `x` (`float`), `y` (`float`), `z` (`float`),
    /// `yaw` (`float`, Godot `rotation.y` radians for `rules-fps`), `pitch` (`float`, radians),
    /// `owner` (`int`), `team` (`int`), `is_own` (`bool`), `is_bot` (`bool`), `hp` (`int`),
    /// `shield` (`float`, armor for `rules-fps`), `alive` (`bool`), `crouched` (`bool`),
    /// `shot_seq` (`int`), `weapon` (`int`), and `character` (`int`).
    #[func]
    fn get_entities(&self) -> Array<VarDictionary> {
        let own_player_id = self.session.as_ref().and_then(|s| s.player_id);
        let bot_ids: HashSet<u32> = self
            .bots
            .iter()
            .filter_map(|b| b.session.player_id)
            .collect();
        let mut out = Array::new();
        for entity in &self.entities {
            let mut d = VarDictionary::new();
            d.set("id", entity.id as i64);
            d.set("x", entity.x);
            d.set("y", entity.y);
            d.set("z", entity.z);
            d.set("yaw", entity.yaw);
            d.set("pitch", entity.pitch);
            d.set("owner", i64::from(entity.owner));
            d.set("team", i64::from(entity.team));
            d.set("is_own", self.is_own_entity(entity, own_player_id));
            d.set("is_bot", bot_ids.contains(&entity.owner));
            d.set("hp", i64::from(entity.hp));
            d.set("shield", entity.shield);
            d.set("alive", entity.alive);
            d.set("crouched", entity.crouched);
            d.set("carcass", entity.carcass);
            d.set("shot_seq", i64::from(entity.shot_seq));
            d.set("weapon", i64::from(entity.weapon));
            d.set("character", i64::from(entity.character));
            out.push(&d);
        }
        out
    }

    /// Configures local stress-test bots connecting as separate UDP clients to the same server.
    ///
    /// `count` is clamped to `0..=24`. `difficulty`: `0` = Easy, `1` = Normal, `2` = Hard.
    #[func]
    fn configure_bots(&mut self, enabled: bool, count: i32, difficulty: i32) {
        self.bots_enabled = enabled;
        self.desired_bot_count = count.clamp(0, MAX_LOCAL_BOTS as i32) as usize;
        self.bot_difficulty = BotDifficulty::from_i32(difficulty);
        self.bot_retry_at = None;
        if self.session.as_ref().is_some_and(|s| s.welcomed) {
            self.reconcile_bots();
        } else if !enabled {
            self.shutdown_bots();
        }
    }

    /// Returns the number of currently active local demo bots.
    #[func]
    fn get_bot_count(&self) -> i32 {
        self.bots.len() as i32
    }

    /// Returns and clears the latest `popgun://` URL received from the OS (macOS Apple Event).
    #[func]
    fn take_pending_launch_url(&self) -> GString {
        GString::from(macos_url::take_pending_launch_url().as_str())
    }

    /// Queues a survival block placement at world voxel `(x, y, z)`.
    /// Resent automatically until the server acknowledges it via `WorldMsg::ActionAck`.
    #[func]
    fn place_block(&mut self, x: i32, y: i32, z: i32, block_id: u8) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            self.survival
                .queue_action(rules_survival::SurvivalAction::PlaceBlock {
                    wx: x,
                    wy: y,
                    wz: z,
                    block: block_id,
                })
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (x, y, z, block_id);
            false
        }
    }

    /// Holds LMB on voxel `(x, y, z)` with `tool` (`0` = hands): one swing is sent per input tick
    /// until `release_break`. The server alone decides when the block breaks.
    #[func]
    fn hold_break(&mut self, x: i32, y: i32, z: i32, tool: i32) {
        #[cfg(feature = "genre-survival")]
        if let Ok(tool) = u8::try_from(tool) {
            self.survival.set_held_break(Some((x, y, z, tool)));
        }
        #[cfg(not(feature = "genre-survival"))]
        let _ = (x, y, z, tool);
    }

    /// Stops the held break immediately (button release, menu, focus loss, retarget).
    #[func]
    fn release_break(&mut self) {
        #[cfg(feature = "genre-survival")]
        self.survival.set_held_break(None);
    }

    /// Authoritative seconds to break `block_id` with `tool`, for the client progress bar.
    #[func]
    fn break_seconds(&self, block_id: i32, tool: i32) -> f32 {
        #[cfg(feature = "genre-survival")]
        {
            let (Ok(block), Ok(tool)) = (u8::try_from(block_id), u8::try_from(tool)) else {
                return 0.0;
            };
            rules_survival::break_seconds(rules_survival::chunks::BlockId(block), tool)
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (block_id, tool);
            0.0
        }
    }

    /// Queues a survival crafting recipe request by `recipe_id`.
    #[func]
    fn craft_recipe(&mut self, recipe_id: i32) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            let Ok(recipe_id) = u16::try_from(recipe_id) else {
                return false;
            };
            self.survival
                .queue_action(rules_survival::SurvivalAction::Craft { recipe_id })
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = recipe_id;
            false
        }
    }

    /// Requests opening the shared chest at `(x, y, z)`; contents arrive in `get_chest`.
    #[func]
    fn open_chest(&mut self, x: i32, y: i32, z: i32) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            self.survival.open_chest((x, y, z))
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (x, y, z);
            false
        }
    }

    /// Closes the open chest view immediately and tells the server.
    #[func]
    fn close_chest(&mut self) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            self.survival.close_chest()
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            false
        }
    }

    /// Moves `qty` of `item_id` into (`to_chest`) or out of the open chest.
    #[func]
    fn chest_transfer(&mut self, item_id: i32, qty: i32, to_chest: bool) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            let (Ok(item), Ok(qty)) = (u8::try_from(item_id), u32::try_from(qty)) else {
                return false;
            };
            self.survival.chest_transfer(item, qty, to_chest)
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (item_id, qty, to_chest);
            false
        }
    }

    /// Open chest as `{x, y, z, rev, items: {item_id: count}}`, or empty when none is open.
    #[func]
    fn get_chest(&self) -> VarDictionary {
        #[allow(unused_mut)]
        let mut dict = VarDictionary::new();
        #[cfg(feature = "genre-survival")]
        if let Some(chest) = self.survival.chest() {
            let mut items = VarDictionary::new();
            for (&item_id, &qty) in &chest.items {
                let _ = items.insert(i64::from(item_id), i64::from(qty));
            }
            let _ = dict.insert("x", i64::from(chest.pos.0));
            let _ = dict.insert("y", i64::from(chest.pos.1));
            let _ = dict.insert("z", i64::from(chest.pos.2));
            let _ = dict.insert("rev", i64::from(chest.rev));
            let _ = dict.insert("items", &items);
        }
        dict
    }

    /// Positions of chests currently open by anyone nearby, as an array of `Vector3i`.
    #[func]
    fn get_open_chests(&self) -> VarArray {
        #[allow(unused_mut)]
        let mut out = VarArray::new();
        #[cfg(feature = "genre-survival")]
        for (x, y, z) in self.survival.open_chest_positions() {
            out.push(&Vector3i::new(x, y, z).to_variant());
        }
        out
    }

    /// Number of queued actions the server has not yet acknowledged.
    #[func]
    fn pending_action_count(&self) -> i32 {
        #[cfg(feature = "genre-survival")]
        {
            self.survival.pending_action_count() as i32
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            0
        }
    }

    /// Queues a directional melee or flintlock attack along Godot camera `(yaw_rad, pitch_rad)`.
    #[func]
    fn attack_aim(&mut self, weapon: u8, yaw_rad: f32, pitch_rad: f32) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            if !yaw_rad.is_finite() || !pitch_rad.is_finite() {
                return false;
            }
            let wrapped_server_yaw = (-yaw_rad + std::f32::consts::PI)
                .rem_euclid(std::f32::consts::TAU)
                - std::f32::consts::PI;
            let yaw_mrad = (wrapped_server_yaw * 1000.0).clamp(-3142.0, 3142.0).round() as i16;
            let pitch_mrad = (pitch_rad * 1000.0).clamp(-1570.0, 1570.0).round() as i16;
            self.survival
                .queue_action(rules_survival::SurvivalAction::Attack {
                    weapon,
                    yaw_mrad,
                    pitch_mrad,
                })
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (weapon, yaw_rad, pitch_rad);
            false
        }
    }

    /// Queues consuming an edible item (`14` Coconut or `104` Provisions) to restore HP & stamina.
    #[func]
    fn consume_item(&mut self, item_id: u8) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            self.survival
                .queue_action(rules_survival::SurvivalAction::ConsumeItem { item_id })
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = item_id;
            false
        }
    }

    /// Queues harvesting meat/materials from a nearby downed wildlife carcass.
    #[func]
    fn harvest_carcass(&mut self, yaw_rad: f32, pitch_rad: f32) -> bool {
        #[cfg(feature = "genre-survival")]
        {
            if !yaw_rad.is_finite() || !pitch_rad.is_finite() {
                return false;
            }
            let wrapped_server_yaw = (-yaw_rad + std::f32::consts::PI)
                .rem_euclid(std::f32::consts::TAU)
                - std::f32::consts::PI;
            let yaw_mrad = (wrapped_server_yaw * 1000.0).clamp(-3142.0, 3142.0).round() as i16;
            let pitch_mrad = (pitch_rad * 1000.0).clamp(-1570.0, 1570.0).round() as i16;
            self.survival
                .queue_action(rules_survival::SurvivalAction::HarvestCarcass {
                    yaw_mrad,
                    pitch_mrad,
                })
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (yaw_rad, pitch_rad);
            false
        }
    }

    /// Returns the replicated Caribbean island weather, wind, shelter, day/night, and Second Nassau tier.
    #[func]
    fn get_island_state(&self) -> VarDictionary {
        #[allow(unused_mut)]
        let mut dict = VarDictionary::new();
        #[cfg(feature = "genre-survival")]
        {
            let st = self.survival.island_state();
            let _ = dict.insert("weather", i64::from(st.weather));
            let _ = dict.insert("wind_pct", i64::from(st.wind_pct));
            let _ = dict.insert("settlement_tier", i64::from(st.settlement_tier));
            let _ = dict.insert("ships_anchored", i64::from(st.ships_anchored));
            let _ = dict.insert("harbor_pts", i64::from(st.harbor_pts));
            let _ = dict.insert("shipyard_pts", i64::from(st.shipyard_pts));
            let _ = dict.insert("town_pts", i64::from(st.town_pts));
            let _ = dict.insert("sheltered", st.sheltered);
            let _ = dict.insert("time_permille", i64::from(st.time_permille));
            let _ = dict.insert("debris_seq", i64::from(st.debris_seq));
        }
        dict
    }

    /// Returns the replicated survival block id at world voxel `(x, y, z)` (`0` = Air or unloaded).
    #[func]
    fn get_block(&self, x: i32, y: i32, z: i32) -> i32 {
        #[cfg(feature = "genre-survival")]
        {
            i32::from(self.survival.get_block(x, y, z))
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (x, y, z);
            0
        }
    }

    /// Returns the authoritative survival inventory as a `Dictionary` (`item_id -> count`).
    #[func]
    fn get_inventory(&self) -> VarDictionary {
        #[allow(unused_mut)]
        let mut dict = VarDictionary::new();
        #[cfg(feature = "genre-survival")]
        for (&item_id, &qty) in self.survival.inventory() {
            let _ = dict.insert(i64::from(item_id), i64::from(qty));
        }
        dict
    }

    /// Returns and clears the chunk coordinates `(cx, cz)` modified since the last call.
    #[func]
    fn take_dirty_chunks(&mut self) -> Array<Vector2i> {
        #[allow(unused_mut)]
        let mut out = Array::new();
        #[cfg(feature = "genre-survival")]
        for coord in self.survival.take_dirty_chunks() {
            out.push(Vector2i::new(coord.cx, coord.cz));
        }
        out
    }

    /// Returns the flat 16×64×16 (`16_384` bytes, `y` major) block array for chunk `(cx, cz)`,
    /// or an empty `PackedByteArray` if that chunk has not been streamed yet.
    #[func]
    fn get_chunk_blocks(&self, cx: i32, cz: i32) -> PackedByteArray {
        #[cfg(feature = "genre-survival")]
        {
            match self.survival.get_chunk_blocks(cx, cz) {
                Some(blocks) => PackedByteArray::from(blocks),
                None => PackedByteArray::new(),
            }
        }
        #[cfg(not(feature = "genre-survival"))]
        {
            let _ = (cx, cz);
            PackedByteArray::new()
        }
    }
}

impl PopgunClient {
    fn shutdown_all(&mut self, status: &str) {
        self.shutdown_bots();
        if let Some(mut session) = self.session.take() {
            session.disconnect();
        }
        self.connected_addr = None;
        self.fps_crouch_override = false;
        self.entities.clear();
        #[cfg(feature = "genre-survival")]
        self.survival.reset();
        for (_, mut cube) in self.cubes.drain() {
            cube.queue_free();
        }
        self.status_text = status.into();
    }

    fn shutdown_bots(&mut self) {
        for mut bot in self.bots.drain(..) {
            bot.session.disconnect();
        }
    }

    fn reconcile_bots(&mut self) {
        let target_count = if self.bots_enabled {
            self.desired_bot_count
        } else {
            0
        };
        while self.bots.len() > target_count {
            if let Some(mut bot) = self.bots.pop() {
                bot.session.disconnect();
            }
        }
        if self.bots.len() >= target_count {
            return;
        }
        if self.bot_retry_at.is_some_and(|t| Instant::now() < t) {
            return;
        }
        let Some(addr) = self.connected_addr else {
            return;
        };
        let rules_name = self.rules_name.to_string();
        while self.bots.len() < target_count {
            let bot_name = format!("Bot-{}", self.bots.len() + 1);
            match Session::connect(addr, &rules_name, &bot_name) {
                Ok(session) => {
                    let seed = next_client_id();
                    self.bots.push(BotSession {
                        seed,
                        ai: SpaceBotAi::new(seed),
                        fps: FpsBotState::default(),
                        session,
                    });
                }
                Err(e) => {
                    godot_error!("popgun: failed to spawn local bot: {e}");
                    self.bot_retry_at = Some(Instant::now() + BOT_RETRY_COOLDOWN);
                    break;
                }
            }
        }
    }

    fn step_bots(&mut self, delta: f64) {
        let dt = Duration::from_secs_f64(delta);
        let own_player_id = self.session.as_ref().and_then(|s| s.player_id);
        let main_snapshot_tick = self.session.as_ref().map_or(0, |s| s.last_snapshot_tick);
        let difficulty = self.bot_difficulty;
        let entities = &self.entities;
        let entity_views: Vec<EntityView> = entities
            .iter()
            .map(|e| EntityView {
                owner: e.owner,
                pos: [e.x, e.y, e.z],
                hp: e.hp,
                shield: e.shield,
                alive: e.alive,
            })
            .collect();

        let mut dropped = false;
        let mut alive = Vec::with_capacity(self.bots.len());
        for mut bot in self.bots.drain(..) {
            if bot.session.net.update(dt).is_err() || bot.session.net.is_disconnected() {
                bot.session.disconnect();
                dropped = true;
                continue;
            }
            if !bot.session.net.is_connected() {
                alive.push(bot);
                continue;
            }
            if !bot.session.hello_sent {
                bot.session.send_hello();
                bot.session.hello_sent = true;
            }
            bot.session.handle_controls(false);
            if bot.session.rejected.is_some() {
                bot.session.disconnect();
                dropped = true;
                continue;
            }
            bot.session.drain_snapshots();
            bot.session.last_snapshot_tick = main_snapshot_tick;
            if bot.session.welcomed {
                let bot_pid = bot.session.player_id;
                if bot.session.codec.is_fps() {
                    let fps_input = if let Some(me) =
                        bot_pid.and_then(|pid| entities.iter().find(|e| e.owner == pid).copied())
                    {
                        bot.fps.step(
                            me,
                            entities,
                            difficulty,
                            bot.session.tick,
                            bot.seed,
                            main_snapshot_tick,
                            bot.session.tick_hz,
                        )
                    } else {
                        bot.fps.reset();
                        FpsInput {
                            client_tick: Some(main_snapshot_tick),
                            ..FpsInput::default()
                        }
                    };
                    bot.session.send_fps_input(delta, fps_input);
                } else {
                    let my_view = bot_pid
                        .and_then(|pid| entity_views.iter().find(|e| e.owner == pid).copied());
                    let (input, vertical) = if bot.session.codec.is_space() {
                        if let Some(me) = my_view {
                            bot.ai.step(
                                me,
                                own_player_id,
                                &entity_views,
                                difficulty,
                                main_snapshot_tick,
                                bot.session.tick_hz,
                                bot.session.tick,
                                delta as f32,
                            )
                        } else {
                            (DotInput::default(), 0)
                        }
                    } else if let Some(me) = my_view {
                        let target =
                            pick_bot_target(me.pos[0], me.pos[2], bot_pid, own_player_id, entities);
                        (
                            compute_bot_input(
                                me.pos[0],
                                me.pos[2],
                                target,
                                difficulty,
                                bot.session.tick,
                                bot.seed,
                            ),
                            0,
                        )
                    } else {
                        (
                            compute_bot_input(
                                0.0,
                                0.0,
                                None,
                                difficulty,
                                bot.session.tick,
                                bot.seed,
                            ),
                            0,
                        )
                    };
                    bot.session.send_input(delta, input, vertical);
                }
            }
            if bot.session.net.flush().is_err() {
                bot.session.disconnect();
                dropped = true;
                continue;
            }
            alive.push(bot);
        }
        self.bots = alive;
        if dropped {
            self.bot_retry_at = Some(Instant::now() + BOT_RETRY_COOLDOWN);
        }
    }

    fn ingest_snapshot(&mut self, snapshot: &FullSnapshot) {
        let codec = if let Some(session) = self.session.as_mut() {
            session.last_snapshot_tick = snapshot.tick;
            session.codec
        } else {
            let Ok(c) = lookup_genre(&self.rules_name.to_string()) else {
                return;
            };
            c
        };
        self.entities.clear();
        for entity in &snapshot.entities {
            let Some(decoded) = codec.decode_entity(entity.id, &entity.data) else {
                godot_error!("popgun: entity {} has malformed state", entity.id);
                continue;
            };
            self.entities.push(decoded);
        }
        if self.render_default_cubes {
            self.sync_default_cubes();
        }
    }

    fn sync_default_cubes(&mut self) {
        let present: HashSet<u64> = self.entities.iter().map(|e| e.id).collect();
        let gone: Vec<u64> = self
            .cubes
            .keys()
            .copied()
            .filter(|id| !present.contains(id))
            .collect();
        for id in gone {
            if let Some(mut cube) = self.cubes.remove(&id) {
                cube.queue_free();
            }
        }
        let own_player_id = self.session.as_ref().and_then(|s| s.player_id);
        let snapshot_entities = self.entities.clone();
        for entity in &snapshot_entities {
            let is_own = self.is_own_entity(entity, own_player_id);
            let mut cube = match self.cubes.get(&entity.id) {
                Some(cube) => cube.clone(),
                None => {
                    let cube = self.spawn_cube(is_own);
                    self.cubes.insert(entity.id, cube.clone());
                    cube
                }
            };
            cube.set_position(Vector3::new(entity.x, 0.0, entity.z));
        }
    }

    /// Own entity that the player flies; `space` also replicates non-ship kinds (`kind > 1`).
    fn is_own_entity(&self, entity: &DecodedEntity, own_player_id: Option<u32>) -> bool {
        let space = self
            .session
            .as_ref()
            .is_some_and(|s| s.rules_name == "space");
        entity.owner != 0
            && own_player_id == Some(entity.owner)
            && (!space || entity.character <= 1)
    }

    fn spawn_cube(&mut self, is_own: bool) -> Gd<MeshInstance3D> {
        let mut cube = MeshInstance3D::new_alloc();
        cube.set_mesh(&BoxMesh::new_gd());
        let mut mat = StandardMaterial3D::new_gd();
        mat.set_albedo(if is_own { OWN_COLOR } else { OTHER_COLOR });
        cube.set_material_override(&mat);
        self.base_mut().add_child(&cube);
        cube
    }
}

impl Drop for PopgunClient {
    fn drop(&mut self) {
        for mut bot in self.bots.drain(..) {
            bot.session.disconnect();
        }
        if let Some(mut session) = self.session.take() {
            session.disconnect();
        }
    }
}

fn pick_bot_target(
    mx: f32,
    mz: f32,
    bot_pid: Option<u32>,
    own_player_id: Option<u32>,
    entities: &[DecodedEntity],
) -> Option<(f32, f32)> {
    // Prefer the human player when close enough, otherwise nearest other ship.
    let mut best: Option<(f32, (f32, f32))> = None;
    for e in entities {
        if !e.alive || e.owner == 0 || Some(e.owner) == bot_pid {
            continue;
        }
        let dx = wrap_delta(e.x, mx, ARENA_HALF_EXTENT);
        let dz = wrap_delta(e.z, mz, ARENA_HALF_EXTENT);
        let mut score = dx.hypot(dz);
        if Some(e.owner) == own_player_id {
            score *= 0.65;
        }
        if best.is_none_or(|(best_score, _)| score < best_score) {
            best = Some((score, (e.x, e.z)));
        }
    }
    best.map(|(_, pos)| pos)
}

fn read_input() -> DotInput {
    let input = Input::singleton();
    let mut move_x = input.get_axis("ui_left", "ui_right");
    let mut move_y = input.get_axis("ui_down", "ui_up");
    if input.is_physical_key_pressed(Key::A) {
        move_x -= 1.0;
    }
    if input.is_physical_key_pressed(Key::D) {
        move_x += 1.0;
    }
    if input.is_physical_key_pressed(Key::W) {
        move_y += 1.0;
    }
    if input.is_physical_key_pressed(Key::S) {
        move_y -= 1.0;
    }
    let buttons = u8::from(input.is_physical_key_pressed(Key::SPACE));
    DotInput {
        move_x: axis_to_i8(move_x),
        move_y: axis_to_i8(move_y),
        aim_x: 0,
        aim_y: 0,
        buttons,
    }
}

#[cfg(feature = "genre-fps")]
fn encode_pgmap_raw(
    name: String,
    half_extent: f32,
    vertices: Vec<[f32; 3]>,
    indices: Vec<u32>,
    spawns: Vec<rules_fps::SpawnPoint>,
) -> Result<Vec<u8>, String> {
    let (chunks, remainder) = indices.as_chunks::<3>();
    if !remainder.is_empty() {
        return Err(format!(
            "triangle index count {} is not divisible by 3",
            indices.len()
        ));
    }
    let map = rules_fps::pgmap::PgMap {
        name,
        half_extent,
        vertices,
        indices: chunks.to_vec(),
        spawns,
        triggers: Vec::new(),
    };
    map.encode().map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn snapshot_epoch_filter_rejects_stale_map_epochs() {
        let old_snap = FullSnapshot {
            tick: 100,
            map_epoch: 0,
            entities: Vec::new(),
        };
        let new_snap = FullSnapshot {
            tick: 101,
            map_epoch: 1,
            entities: Vec::new(),
        };
        assert!(!snapshot_matches_epoch(&old_snap, 1));
        assert!(snapshot_matches_epoch(&new_snap, 1));
        assert_eq!(format_map_hash(0x00ab_cdef), "0000000000abcdef");
    }

    #[test]
    fn map_file_helpers_format_and_verify() {
        let file = MapFile::new(
            "https://fastdl.example.com/maps/blacktide.pgmap".into(),
            b"hello map",
        )
        .expect("valid map file");
        let hex = format_sha256_hex(&file.sha256);
        assert_eq!(hex.len(), 64);
        assert!(hex.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f')));
        assert_eq!(verify_map_file_bytes(None, b"hello map"), 1);
        assert_eq!(verify_map_file_bytes(Some(&file), b"hello map"), 0);
        assert_eq!(verify_map_file_bytes(Some(&file), b"hello"), 2);
        assert_eq!(verify_map_file_bytes(Some(&file), b"hello ma!"), 3);
    }

    #[cfg(feature = "genre-fps")]
    #[test]
    fn encode_pgmap_raw_produces_valid_decodable_pgmap() {
        let bytes = encode_pgmap_raw(
            "sdk_arena".into(),
            20.0,
            vec![[-5.0, 0.0, -5.0], [5.0, 0.0, -5.0], [5.0, 0.0, 5.0]],
            vec![0, 1, 2],
            vec![rules_fps::SpawnPoint {
                position: [0.0, 0.0, 0.0],
                team: 0,
            }],
        )
        .expect("pgmap encode");
        let decoded = rules_fps::pgmap::PgMap::decode(&bytes).expect("pgmap decode");
        assert_eq!(decoded.name, "sdk_arena");
        assert_eq!(decoded.indices.len(), 1);
        assert_ne!(decoded.content_hash(), 0);
    }

    #[cfg(all(
        feature = "genre-test",
        feature = "genre-space",
        feature = "genre-survival"
    ))]
    #[test]
    fn decodes_rules_test_and_space_entity_layouts() {
        let test_codec = lookup_genre("test").unwrap();
        let space_codec = lookup_genre("space").unwrap();
        let survival_codec = lookup_genre("survival").unwrap();

        let mut data = [
            1.5f32.to_le_bytes(),
            (-2.0f32).to_le_bytes(),
            7u32.to_le_bytes(),
        ]
        .concat();
        data.push(100);
        data.push(1);
        assert_eq!(
            test_codec.decode_entity(1, &data),
            Some(DecodedEntity {
                id: 1,
                x: 1.5,
                y: 0.0,
                z: -2.0,
                yaw: 0.0,
                pitch: 0.0,
                owner: 7,
                team: 0,
                hp: 100,
                shield: 0.0,
                alive: true,
                crouched: false,
                carcass: false,
                shot_seq: 0,
                weapon: 0,
                character: 0,
            })
        );
        assert_eq!(test_codec.decode_entity(1, &data[..7]), None);

        data[12] = 60;
        data[13] = 0;
        assert_eq!(
            test_codec.decode_entity(1, &data),
            Some(DecodedEntity {
                id: 1,
                x: 1.5,
                y: 0.0,
                z: -2.0,
                yaw: 0.0,
                pitch: 0.0,
                owner: 7,
                team: 0,
                hp: 60,
                shield: 0.0,
                alive: false,
                crouched: false,
                carcass: false,
                shot_seq: 0,
                weapon: 0,
                character: 0,
            })
        );

        let mut space = Vec::new();
        space.extend_from_slice(&12.5f32.to_le_bytes());
        space.extend_from_slice(&(-3.0f32).to_le_bytes());
        space.extend_from_slice(&44.0f32.to_le_bytes());
        space.extend_from_slice(&9u32.to_le_bytes());
        space.extend_from_slice(&82.4f32.to_le_bytes());
        space.extend_from_slice(&50.0f32.to_le_bytes());
        space.push(1);
        space.extend_from_slice(&[2, 1]);
        space.extend_from_slice(&0.5f32.to_le_bytes());
        space.extend_from_slice(&[0; 5]);
        assert_eq!(
            space_codec.decode_entity(2, &space),
            Some(DecodedEntity {
                id: 2,
                x: 12.5,
                y: -3.0,
                z: 44.0,
                yaw: 0.5,
                pitch: 0.0,
                owner: 9,
                team: 2,
                hp: 82,
                shield: 50.0,
                alive: true,
                crouched: false,
                carcass: false,
                shot_seq: 0,
                weapon: 0,
                character: 1,
            })
        );
        assert_eq!(space_codec.decode_entity(2, &space[..23]), None);

        let mut surv = Vec::new();
        surv.extend_from_slice(&12.5f32.to_le_bytes());
        surv.extend_from_slice(&(-3.0f32).to_le_bytes());
        surv.extend_from_slice(&44.0f32.to_le_bytes());
        surv.extend_from_slice(&9u32.to_le_bytes());
        surv.extend_from_slice(&[82, 50, 0b111, 6, 64, 101, 3, 2]);
        let decoded_surv = survival_codec.decode_entity(2, &surv).expect("decode surv");
        assert_eq!(decoded_surv.x, 12.5);
        assert_eq!(decoded_surv.y, -3.0);
        assert_eq!(decoded_surv.z, 44.0);
        assert_eq!(decoded_surv.owner, 9);
        assert_eq!(decoded_surv.hp, 82);
        assert_eq!(decoded_surv.shield, 50.0);
        assert!(decoded_surv.alive);
        assert!(decoded_surv.crouched);
        assert!(decoded_surv.carcass);
        assert_eq!(decoded_surv.character, 6);
        assert_eq!(decoded_surv.weapon, 101);
        assert_eq!(decoded_surv.shot_seq, 3);
        assert_eq!(decoded_surv.team, 2);
        assert!((decoded_surv.yaw + std::f32::consts::FRAC_PI_2).abs() < 1e-4);
        assert_eq!(survival_codec.decode_entity(2, &surv[..23]), None);
    }

    #[cfg(feature = "genre-fps")]
    #[test]
    fn decodes_rules_fps_entity_with_godot_yaw_and_team() {
        let fps_codec = lookup_genre("fps").unwrap();
        let mut fps = Vec::new();
        fps.extend_from_slice(&3.5f32.to_le_bytes());
        fps.extend_from_slice(&1.25f32.to_le_bytes());
        fps.extend_from_slice(&(-8.0f32).to_le_bytes());
        fps.extend_from_slice(&1.2f32.to_le_bytes()); // server_yaw
        fps.extend_from_slice(&(-0.3f32).to_le_bytes()); // pitch
        fps.extend_from_slice(&42u32.to_le_bytes()); // player_id
        fps.push(2); // team
        fps.push(85); // hp
        fps.push(40); // armor
        fps.push(3); // alive (bit 0) + crouched (bit 1)
        fps.push(17); // shot_seq
        fps.push(2); // weapon (Blunderbuss)
        fps.push(4); // character (31-byte layout)
        assert_eq!(
            fps_codec.decode_entity(9, &fps),
            Some(DecodedEntity {
                id: 9,
                x: 3.5,
                y: 1.25,
                z: -8.0,
                yaw: -1.2,
                pitch: -0.3,
                owner: 42,
                team: 2,
                hp: 85,
                shield: 40.0,
                alive: true,
                crouched: true,
                carcass: false,
                shot_seq: 17,
                weapon: 2,
                character: 4,
            })
        );
    }

    #[test]
    fn godot_yaw_matches_rules_fps_forward_direction() {
        // Godot rotation.y = +PI/2 turns 90 deg left (facing -X).
        // Server forward vector is (sin(yaw), 0, -cos(yaw)), so server yaw must be 3*PI/2 (~4.712 rad).
        let input = godot_fps_to_input(
            1.0,
            0.0,
            std::f32::consts::FRAC_PI_2,
            0.25,
            FPS_BTN_FIRE | FPS_BTN_JUMP,
            100,
        );
        let server_yaw = f32::from(input.yaw_mrad) * 0.001;
        let fwd_x = server_yaw.sin();
        let fwd_z = -server_yaw.cos();
        assert!(
            (fwd_x + 1.0).abs() < 0.01 && fwd_z.abs() < 0.01,
            "expected forward (-1, 0, 0), got ({fwd_x}, 0, {fwd_z}) from yaw_mrad={}",
            input.yaw_mrad
        );
        assert_eq!(input.pitch_mrad, 250);
        assert_eq!(input.move_forward, 127);
        assert_ne!(input.buttons & FPS_BTN_FIRE, 0);
        assert_ne!(input.buttons & FPS_BTN_JUMP, 0);
        assert_eq!(input.client_tick, Some(100));
    }

    #[test]
    fn fps_bot_aims_at_enemy_team_only() {
        let me = DecodedEntity {
            id: 1,
            x: 0.0,
            y: 0.0,
            z: 0.0,
            yaw: 0.0,
            pitch: 0.0,
            owner: 1,
            team: 1,
            hp: 100,
            shield: 50.0,
            alive: true,
            crouched: false,
            carcass: false,
            shot_seq: 0,
            weapon: 0,
            character: 0,
        };
        let teammate = DecodedEntity {
            id: 2,
            x: 2.0,
            y: 0.0,
            z: 0.0,
            yaw: 0.0,
            pitch: 0.0,
            owner: 2,
            team: 1,
            hp: 100,
            shield: 50.0,
            alive: true,
            crouched: false,
            carcass: false,
            shot_seq: 0,
            weapon: 0,
            character: 1,
        };
        // Enemy directly to +X (server yaw = +PI/2 ~ 1571 mrad).
        let enemy = DecodedEntity {
            id: 3,
            x: 12.0,
            y: 0.0,
            z: 0.0,
            yaw: 0.0,
            pitch: 0.0,
            owner: 3,
            team: 2,
            hp: 100,
            shield: 50.0,
            alive: true,
            crouched: false,
            carcass: false,
            shot_seq: 0,
            weapon: 0,
            character: 2,
        };
        let inp = compute_fps_bot_input(me, &[me, teammate, enemy], BotDifficulty::Hard, 16, 0, 50);
        let server_yaw = f32::from(inp.yaw_mrad) * 0.001;
        assert!(
            (server_yaw - std::f32::consts::FRAC_PI_2).abs() < 0.05,
            "expected bot to aim toward +X enemy (~1.57 rad), got {server_yaw}"
        );
        assert_ne!(
            inp.buttons & FPS_BTN_FIRE,
            0,
            "hard bot on cadence tick should fire at enemy in range"
        );
    }

    fn make_fps_entity(id: u64, owner: u32, team: u8, x: f32, y: f32, z: f32) -> DecodedEntity {
        DecodedEntity {
            id,
            x,
            y,
            z,
            yaw: 0.0,
            pitch: 0.0,
            owner,
            team,
            hp: 100,
            shield: 50.0,
            alive: true,
            crouched: false,
            carcass: false,
            shot_seq: 0,
            weapon: 1,
            character: 1,
        }
    }

    #[test]
    fn fps_bot_unstick_triggers_lateral_bypass_and_suppresses_fire_and_cutlass() {
        let tick_hz = 60_u16;
        let mut state = FpsBotState::default();
        let me = make_fps_entity(1, 1, 1, 0.0, 3.5, 0.0);
        // Close enemy behind a bulkhead: pursuit wants cutlass (weapon 2) + fire + forward.
        let pursuit = FpsInput {
            move_forward: axis_to_i8(0.95),
            move_right: 0,
            yaw_mrad: 0,
            pitch_mrad: 0,
            buttons: FPS_BTN_FIRE,
            client_tick: Some(1),
            weapon: 2,
            character: 1,
        };

        // Advance past 0.55 s (33 ticks at 60 Hz) without horizontal displacement.
        let mut last = pursuit;
        for tick in 1..=35 {
            last = state.steer(me, tick, tick_hz, pursuit);
        }
        assert!(
            state.unstick_ticks_remaining > 0,
            "stuck bot should enter lateral bypass after >0.55 s"
        );
        assert!(
            last.move_right > 80,
            "expected positive lateral strafe on first unstick, got {}",
            last.move_right
        );
        assert_eq!(
            last.buttons & FPS_BTN_FIRE,
            0,
            "blind fire into wall must be suppressed during unstick"
        );
        assert_ne!(
            last.weapon, 2,
            "bot must not keep cutlass equipped while unstucking against a wall"
        );
    }

    #[test]
    fn fps_bot_unstick_alternates_direction_and_recovers_on_progress() {
        let tick_hz = 60_u16;
        let mut state = FpsBotState::default();
        let mut me = make_fps_entity(1, 1, 1, 0.0, 3.5, 0.0);
        let pursuit = FpsInput {
            move_forward: axis_to_i8(0.95),
            move_right: 0,
            yaw_mrad: 0,
            pitch_mrad: 0,
            buttons: FPS_BTN_FIRE,
            client_tick: Some(1),
            weapon: 1,
            character: 1,
        };

        // First stuck trigger (>0.55 s = 33 ticks).
        let mut tick = 1_u32;
        let mut first_strafe = 0_i8;
        for _ in 0..36 {
            let out = state.steer(me, tick, tick_hz, pursuit);
            if state.unstick_ticks_remaining > 0 && first_strafe == 0 {
                first_strafe = out.move_right;
            }
            tick += 1;
        }
        assert!(first_strafe > 0, "first unstick should strafe right (+)");

        // Finish 1.15 s unstick (69 ticks) still blocked, then wait another 0.55 s window.
        let mut second_strafe = 0_i8;
        let mut exited_first = false;
        for _ in 0..120 {
            let out = state.steer(me, tick, tick_hz, pursuit);
            if state.unstick_ticks_remaining == 0 {
                exited_first = true;
            } else if exited_first && second_strafe == 0 {
                second_strafe = out.move_right;
            }
            tick += 1;
        }
        assert!(
            second_strafe < 0,
            "second consecutive unstick must flip direction (-), got {second_strafe}"
        );

        // Drain second unstick, then resume steady horizontal progress (>0.12 m per window).
        while state.unstick_ticks_remaining > 0 {
            state.steer(me, tick, tick_hz, pursuit);
            tick += 1;
        }
        let mut recovered = pursuit;
        for step in 0..40 {
            me.z -= 0.05;
            recovered = state.steer(me, tick + step, tick_hz, pursuit);
        }
        assert_eq!(
            state.unstick_ticks_remaining, 0,
            "bot making horizontal progress must stay recovered"
        );
        assert_ne!(
            recovered.buttons & FPS_BTN_FIRE,
            0,
            "recovered bot should resume normal fire"
        );
    }

    #[test]
    fn fps_bot_across_decks_keeps_ranged_weapon_and_holds_fire() {
        let me = make_fps_entity(1, 1, 1, 0.0, 0.0, 0.0);
        // Enemy 3.0 m above on another deck, very close horizontally (would be cutlass range on same deck).
        let enemy_above = make_fps_entity(2, 2, 2, 0.5, 3.0, 0.5);
        let inp = compute_fps_bot_input(me, &[me, enemy_above], BotDifficulty::Hard, 16, 0, 50);
        assert_ne!(
            inp.weapon, 2,
            "bot must not equip cutlass for an enemy on another deck"
        );
        assert_eq!(
            inp.buttons & FPS_BTN_FIRE,
            0,
            "bot must not blindly fire through decks/ceilings"
        );
    }

    #[test]
    fn fps_bot_has_no_periodic_jump_spam_and_holds_arm_length_with_cutlass() {
        let me = make_fps_entity(1, 1, 1, 0.0, 0.0, 0.0);
        let enemy_ranged = make_fps_entity(2, 2, 2, 0.0, 0.0, -8.0);
        // Previously tick 180 with seed 0 triggered periodic jump spam.
        let duel = compute_fps_bot_input(me, &[me, enemy_ranged], BotDifficulty::Hard, 180, 0, 50);
        assert_eq!(
            duel.buttons & FPS_BTN_JUMP,
            0,
            "bot must not bunny-hop periodically in an open duel"
        );

        let enemy_close = make_fps_entity(3, 3, 2, 0.0, 0.0, -1.25);
        let cutlass = compute_fps_bot_input(me, &[me, enemy_close], BotDifficulty::Hard, 16, 0, 50);
        assert_eq!(cutlass.weapon, 2);
        assert_eq!(
            cutlass.move_forward, 0,
            "cutlass bot should hold arm's-length spacing between 1.05m and 1.45m"
        );
    }

    #[test]
    fn fps_bot_yaw_slews_smoothly_across_wraparound_and_gates_fire() {
        let mut state = FpsBotState::default();
        let me = make_fps_entity(1, 1, 1, 0.0, 0.0, 0.0);
        // Initial target near yaw = 0 (+0.01 rad).
        let enemy_north = make_fps_entity(2, 2, 2, 0.1, 0.0, -10.0);
        let init = state.step(me, &[me, enemy_north], BotDifficulty::Hard, 1, 0, 1, 60);
        assert!(
            f32::from(init.yaw_mrad) * 0.001 < 0.08,
            "initial lock should seed near 0 rad, got {}",
            init.yaw_mrad
        );

        // Teleport enemy 90 degrees left (-X -> desired yaw ~ 3*PI/2 = 4.71 rad).
        // Shortest path crosses 0 -> TAU backwards (NOT increasing through +PI/2).
        let enemy_west = make_fps_entity(2, 2, 2, -10.0, 0.0, -0.1);
        let step1 = state.step(me, &[me, enemy_west], BotDifficulty::Hard, 16, 0, 2, 60);
        let yaw1 = f32::from(step1.yaw_mrad) * 0.001;
        assert!(
            yaw1 > 6.0,
            "yaw should wrap backwards across 0 -> TAU, got {yaw1}"
        );
        assert_eq!(
            step1.buttons & FPS_BTN_FIRE,
            0,
            "bot must suppress fire while slewing off-target even on a cadence tick"
        );

        let mut fired_after_lock = false;
        for step in 3..=40_u32 {
            let tick = step * 16; // always hits Hard fire_cadence = 16
            let out = state.step(
                me,
                &[me, enemy_west],
                BotDifficulty::Hard,
                tick,
                0,
                step,
                60,
            );
            if (out.buttons & FPS_BTN_FIRE) != 0 {
                fired_after_lock = true;
            }
        }
        let target_yaw = 3.0 * std::f32::consts::FRAC_PI_2;
        assert!(
            shortest_angle_delta(state.smoothed_yaw, target_yaw).abs() < 0.1,
            "bot yaw should converge to 3*PI/2, got {}",
            state.smoothed_yaw
        );
        assert!(
            fired_after_lock,
            "bot should fire once aim converges inside the fire cone"
        );
    }

    #[test]
    fn fps_bot_strafe_transitions_smoothly_without_square_wave_snapping() {
        let mut state = FpsBotState::default();
        let mut me = make_fps_entity(1, 1, 1, 0.0, 0.0, 0.0);
        let enemy = make_fps_entity(2, 2, 2, 0.0, 0.0, -7.0);
        let mut prev_right: Option<i8> = None;
        let mut saw_positive = false;
        let mut saw_negative = false;
        let mut max_step_delta = 0_i32;

        for tick in 1..=250_u32 {
            // Slide gently so the stuck detector stays idle while testing strafe transitions.
            me.x = (tick as f32) * 0.02;
            let out = state.step(me, &[me, enemy], BotDifficulty::Normal, tick, 7, tick, 60);
            if out.move_right > 10 {
                saw_positive = true;
            }
            if out.move_right < -10 {
                saw_negative = true;
            }
            if let Some(prev) = prev_right {
                let delta = (i32::from(out.move_right) - i32::from(prev)).abs();
                max_step_delta = max_step_delta.max(delta);
            }
            prev_right = Some(out.move_right);
        }
        assert!(
            saw_positive && saw_negative,
            "bot should alternate strafe direction across bouts"
        );
        assert!(
            max_step_delta < 60,
            "strafe velocity should interpolate smoothly without square-wave jumps, max delta={max_step_delta}"
        );
    }

    #[test]
    fn apply_fps_crouch_sets_crouch_and_clears_sprint_in_either_order() {
        // Crouch enabled before set_fps_input(..., sprint=true):
        let crouch_first = godot_fps_to_input(1.0, 0.0, 0.0, 0.0, FPS_BTN_CROUCH, 10);
        let after_override = apply_fps_crouch(crouch_first, true);
        assert_ne!(after_override.buttons & FPS_BTN_CROUCH, 0);
        assert_eq!(after_override.buttons & FPS_BTN_SPRINT, 0);

        // set_fps_input(..., sprint=true) followed by set_fps_crouch(true) before process():
        let sprint_first = godot_fps_to_input(1.0, 0.0, 0.0, 0.0, FPS_BTN_SPRINT, 10);
        let crouched_later = apply_fps_crouch(sprint_first, true);
        assert_ne!(crouched_later.buttons & FPS_BTN_CROUCH, 0);
        assert_eq!(crouched_later.buttons & FPS_BTN_SPRINT, 0);

        // With crouch disabled, sprint is preserved:
        let standing = apply_fps_crouch(sprint_first, false);
        assert_eq!(standing.buttons & FPS_BTN_CROUCH, 0);
        assert_ne!(standing.buttons & FPS_BTN_SPRINT, 0);
    }

    #[test]
    fn fps_bot_unstick_holds_jump_across_subtick_render_frames() {
        let tick_hz = 60_u16;
        let mut state = FpsBotState::default();
        let me = make_fps_entity(1, 1, 1, 0.0, 3.5, 0.0);
        let pursuit = FpsInput {
            move_forward: axis_to_i8(0.95),
            move_right: 0,
            yaw_mrad: 0,
            pitch_mrad: 0,
            buttons: 0,
            client_tick: Some(1),
            weapon: 1,
            character: 1,
        };

        // Trigger unstick (>33 ticks without progress), calling steer 3x per snapshot tick (180 FPS).
        let mut jump_frames = 0_u32;
        for tick in 1..=36_u32 {
            for _subframe in 0..3 {
                let out = state.steer(me, tick, tick_hz, pursuit);
                if state.unstick_ticks_remaining > 0 && (out.buttons & FPS_BTN_JUMP) != 0 {
                    jump_frames += 1;
                }
            }
        }
        assert!(
            jump_frames >= 6,
            "unstick jump must stay asserted across sub-tick render frames, got {jump_frames}"
        );

        // Advance past the 6-tick hop window and verify hop_cooldown arms and clears jump.
        let mut cleared_out = pursuit;
        for tick in 37..=45_u32 {
            cleared_out = state.steer(me, tick, tick_hz, pursuit);
        }
        assert_eq!(cleared_out.buttons & FPS_BTN_JUMP, 0);
        assert!(state.hop_cooldown > 0);
    }

    #[cfg(all(
        feature = "genre-space",
        feature = "genre-fps",
        feature = "genre-moba",
        feature = "genre-survival",
        feature = "genre-test"
    ))]
    #[test]
    fn supported_rules_round_trip_without_space_fallback() {
        for &rule in agent::SUPPORTED_RULES {
            let codec =
                lookup_genre(rule).unwrap_or_else(|e| panic!("missing codec for {rule}: {e}"));
            assert_eq!(codec.name(), rule);
        }
    }

    #[cfg(feature = "genre-space")]
    #[test]
    fn dot_to_space_maps_boost_drift_and_vertical_thrust() {
        let codec = lookup_genre("space").unwrap();
        let mut buf = codec.make_input_buffer();
        let dot = DotInput {
            move_x: 127,
            move_y: 0,
            aim_x: 0,
            aim_y: 0,
            buttons: BUTTON_FIRE | BUTTON_BOOST | BUTTON_DRIFT,
        };
        let bytes = buf.push_basic(1, 42, dot, -64);
        let decoded: protocol::Input<rules_space::SpaceInput> = protocol::decode(&bytes).unwrap();
        let space = decoded.inputs[0];
        assert_eq!(space.thrust_y, -64);
        assert_ne!(space.buttons & rules_space::BTN_FIRE_LASER, 0);
        assert_ne!(space.buttons & rules_space::BTN_BOOST, 0);
        assert_ne!(space.buttons & rules_space::BTN_FLIGHT_ASSIST_OFF, 0);
        assert_eq!(
            space.buttons & rules_space::BTN_FIRE_MISSILE,
            0,
            "BTN_DRIFT must not bleed into rules_space::BTN_FIRE_MISSILE"
        );
    }

    #[cfg(feature = "genre-space")]
    #[test]
    fn dot_to_space_maps_missile_without_triggering_drift() {
        let codec = lookup_genre("space").unwrap();
        let mut buf = codec.make_input_buffer();
        let dot = DotInput {
            move_x: 0,
            move_y: 0,
            aim_x: 0,
            aim_y: 0,
            buttons: BUTTON_FIRE_MISSILE,
        };
        let bytes = buf.push_basic(1, 43, dot, 0);
        let decoded: protocol::Input<rules_space::SpaceInput> = protocol::decode(&bytes).unwrap();
        let space = decoded.inputs[0];
        assert_ne!(space.buttons & rules_space::BTN_FIRE_MISSILE, 0);
        assert_eq!(
            space.buttons & rules_space::BTN_FLIGHT_ASSIST_OFF,
            0,
            "BTN_FIRE_MISSILE must not bleed into BTN_FLIGHT_ASSIST_OFF"
        );
        assert_eq!(space.buttons & rules_space::BTN_FIRE_LASER, 0);
    }

    #[test]
    fn axis_maps_to_i8_range() {
        assert_eq!(axis_to_i8(1.0), 127);
        assert_eq!(axis_to_i8(-1.0), -127);
        assert_eq!(axis_to_i8(0.0), 0);
    }

    #[test]
    fn world_vector_inverts_z_axis_for_rules_test() {
        let inp = world_vector_to_input(0.5, -1.0);
        assert_eq!(inp.move_x, 64);
        assert_eq!(inp.move_y, 127);
        assert_eq!(inp.buttons, 0);
    }

    #[test]
    fn wrap_delta_takes_shortest_path_across_seam() {
        let d = wrap_delta(-48.0, 48.0, 50.0);
        assert!((d - 4.0).abs() < 1e-4, "expected +4 across seam, got {d}");
        let d_back = wrap_delta(48.0, -48.0, 50.0);
        assert!(
            (d_back + 4.0).abs() < 1e-4,
            "expected -4 across seam, got {d_back}"
        );
    }

    #[test]
    fn bot_steers_toward_target_with_inverted_z_axis() {
        // Target is at +Z (south); rules-test moves along -move_y, so move_y must be negative.
        let south = compute_bot_input(0.0, 0.0, Some((0.0, 30.0)), BotDifficulty::Hard, 0, 2);
        assert!(
            south.move_y < -40,
            "expected negative move_y toward +Z, got {south:?}"
        );

        // Target is at -Z (north); move_y must be positive.
        let north = compute_bot_input(0.0, 0.0, Some((0.0, -30.0)), BotDifficulty::Hard, 0, 2);
        assert!(
            north.move_y > 40,
            "expected positive move_y toward -Z, got {north:?}"
        );

        // Target is at +X (east); move_x must be positive.
        let east = compute_bot_input(0.0, 0.0, Some((30.0, 0.0)), BotDifficulty::Hard, 0, 2);
        assert!(
            east.move_x > 40,
            "expected positive move_x toward +X, got {east:?}"
        );
    }

    #[test]
    fn bot_only_fires_forward_when_lined_up_with_target() {
        // Hard bot at medium range chases nose-first and fires on its cadence tick.
        let aligned = compute_bot_input(0.0, 0.0, Some((18.0, 0.0)), BotDifficulty::Hard, 15, 0);
        assert_ne!(
            aligned.buttons & BUTTON_FIRE,
            0,
            "aligned chasing bot should fire forward"
        );

        // When too close (< desired_range * 0.45), bot peels away and must NOT fire backwards.
        let peeling = compute_bot_input(0.0, 0.0, Some((2.0, 0.0)), BotDifficulty::Hard, 15, 0);
        assert_eq!(
            peeling.buttons & BUTTON_FIRE,
            0,
            "bot peeling away from target must not fire backwards"
        );
    }

    #[test]
    fn resolves_ipv4_and_hostnames() {
        assert_eq!(
            resolve_server_addr(" 46.4.29.245:7782 ").unwrap(),
            "46.4.29.245:7782".parse().unwrap()
        );
        assert_eq!(
            resolve_server_addr("46.4.29.245").unwrap(),
            "46.4.29.245:7777".parse().unwrap()
        );
        let local = resolve_server_addr("localhost:7782").unwrap();
        assert!(local.is_ipv4());
        assert_eq!(local.port(), 7782);

        let local_default = resolve_server_addr("localhost").unwrap();
        assert!(local_default.is_ipv4());
        assert_eq!(local_default.port(), DEFAULT_PORT);

        assert!(resolve_server_addr("").is_err());
        assert!(resolve_server_addr("[::1]:7782").is_err());
    }

    #[test]
    fn telemetry_baselines_first_snapshot_and_handles_counter_reset() {
        let t0 = Instant::now();
        let mut tel = NetTelemetry::new(t0);

        // First snapshot arrives at a large server tick (e.g. server running for hours):
        // baseline must anchor at 50_000 so snapshot_rate_hz does not spike.
        tel.record_snapshots(1, Some(50_000));
        tel.record_input();
        let link1 = LinkStats {
            rtt: Duration::from_millis(24),
            packet_loss: 0.0,
            bytes_sent: 1024,
            bytes_received: 2048,
        };
        tel.sample(t0 + Duration::from_millis(500), link1, 50_000);
        assert!(
            tel.snapshot_rate_hz.abs() < 1e-6,
            "first window must not spike on large initial tick: {}",
            tel.snapshot_rate_hz
        );
        assert!((tel.kb_in_per_sec - 4.0).abs() < 0.01);
        assert!((tel.kb_out_per_sec - 2.0).abs() < 0.01);

        // Second window: 15 ticks in 0.5s => 30 Hz nominal, EMA blends from 0 -> 10.5.
        tel.record_snapshots(15, Some(50_015));
        let link2 = LinkStats {
            rtt: Duration::from_millis(24),
            packet_loss: 0.0,
            bytes_sent: 2048,
            bytes_received: 4096,
        };
        tel.sample(t0 + Duration::from_secs(1), link2, 50_015);
        assert!(tel.snapshot_rate_hz > 10.0 && tel.snapshot_rate_hz < 11.0);

        // Counter rollback (e.g. reconnect / lower values) must never underflow or panic.
        let link_reset = LinkStats {
            rtt: Duration::from_millis(10),
            packet_loss: 0.0,
            bytes_sent: 100,
            bytes_received: 200,
        };
        tel.sample(t0 + Duration::from_millis(1500), link_reset, 10);
        assert!(tel.kb_in_per_sec >= 0.0 && tel.kb_out_per_sec >= 0.0);
    }
}
