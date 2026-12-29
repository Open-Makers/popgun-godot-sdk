//! Genre-blind codec registry for `sdk-godot`.
//!
//! Core `sdk-godot` (`--no-default-features`) depends on zero `rules-*` crates.
//! Each genre registers its codec only when its `genre-*` Cargo feature is enabled,
//! delegating entity decoding to the authoritative `rules_*::read_entity(&mut sim::FieldReader)`.

#[cfg(any(
    feature = "genre-space",
    feature = "genre-fps",
    feature = "genre-moba",
    feature = "genre-survival",
    feature = "genre-test"
))]
use protocol::INPUT_REDUNDANCY;
use protocol::Tick;
#[cfg(any(
    feature = "genre-space",
    feature = "genre-fps",
    feature = "genre-moba",
    feature = "genre-survival",
    feature = "genre-test"
))]
use sim::FieldReader;

pub const BTN_FIRE: u8 = 1 << 0;
pub const BTN_BOOST: u8 = 1 << 1;
pub const BTN_DRIFT: u8 = 1 << 2;
pub const BTN_FIRE_MISSILE: u8 = 1 << 3;

pub const FPS_FLAG_FIRE: u8 = 1 << 0;
pub const FPS_FLAG_JUMP: u8 = 1 << 1;
pub const FPS_FLAG_SPRINT: u8 = 1 << 2;
pub const FPS_FLAG_CROUCH: u8 = 1 << 3;

/// Genre-agnostic 2D/3D movement + button frame produced by keyboard/GDScript/bot AI.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct BasicInput {
    pub move_x: i8,
    pub move_y: i8,
    pub aim_x: i8,
    pub aim_y: i8,
    pub buttons: u8,
}

/// Genre-agnostic FPS input frame (yaw/pitch in milliradians, button bitmask).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct FpsControlInput {
    pub move_forward: i8,
    pub move_right: i8,
    pub yaw_mrad: i16,
    pub pitch_mrad: i16,
    pub buttons: u8,
    pub client_tick: Option<u32>,
    /// `0` = keep current, `1..=3` = `WeaponKind + 1`.
    pub weapon: u8,
    /// `0` = keep current, `1..=6` = `character + 1`.
    pub character: u8,
}

/// Unified entity view exposed to GDScript regardless of compiled genre.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct DecodedEntity {
    pub id: u64,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub yaw: f32,
    pub pitch: f32,
    pub owner: u32,
    pub team: u8,
    pub hp: u8,
    pub shield: f32,
    pub alive: bool,
    pub crouched: bool,
    pub carcass: bool,
    pub shot_seq: u8,
    pub weapon: u8,
    pub character: u8,
}

/// Stateful per-session input ring buffer that encodes redundant `protocol::Input<T>` frames.
pub trait InputBuffer: Send {
    fn push_basic(&mut self, tick: Tick, ack: Tick, input: BasicInput, vertical: i8) -> Vec<u8>;

    fn push_fps(&mut self, _tick: Tick, _ack: Tick, _input: FpsControlInput) -> Option<Vec<u8>> {
        None
    }

    #[cfg(feature = "genre-survival")]
    fn push_survival(
        &mut self,
        _tick: Tick,
        _ack: Tick,
        _input: BasicInput,
        _action_seq: u16,
        _action: rules_survival::SurvivalAction,
    ) -> Option<Vec<u8>> {
        None
    }
}

/// Per-genre wire codec compiled behind a `genre-*` Cargo feature.
pub trait GenreCodec: Send + Sync {
    fn name(&self) -> &'static str;
    fn rules_version(&self) -> u16;
    fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity>;
    fn make_input_buffer(&self) -> Box<dyn InputBuffer>;
    fn is_fps(&self) -> bool {
        false
    }
    fn is_space(&self) -> bool {
        false
    }
    fn is_survival(&self) -> bool {
        false
    }
}

#[cfg(any(
    feature = "genre-space",
    feature = "genre-fps",
    feature = "genre-moba",
    feature = "genre-survival",
    feature = "genre-test"
))]
fn push_capped<T>(buf: &mut Vec<T>, item: T) {
    buf.push(item);
    if buf.len() > INPUT_REDUNDANCY {
        buf.remove(0);
    }
}

#[cfg(feature = "genre-space")]
mod space {
    use super::*;
    use rules_space::{
        BTN_BOOST as SPACE_BTN_BOOST, BTN_FIRE_LASER as SPACE_BTN_FIRE_LASER,
        BTN_FIRE_MISSILE as SPACE_BTN_FIRE_MISSILE,
        BTN_FLIGHT_ASSIST_OFF as SPACE_BTN_FLIGHT_ASSIST_OFF, SpaceInput,
    };

    pub struct SpaceCodec;
    struct SpaceBuf(Vec<SpaceInput>);

    fn to_space_input(input: BasicInput, thrust_y: i8, client_tick: u32) -> SpaceInput {
        let mut buttons = 0;
        if (input.buttons & BTN_FIRE) != 0 {
            buttons |= SPACE_BTN_FIRE_LASER;
        }
        if (input.buttons & BTN_FIRE_MISSILE) != 0 {
            buttons |= SPACE_BTN_FIRE_MISSILE;
        }
        if (input.buttons & BTN_BOOST) != 0 {
            buttons |= SPACE_BTN_BOOST;
        }
        if (input.buttons & BTN_DRIFT) != 0 {
            buttons |= SPACE_BTN_FLIGHT_ASSIST_OFF;
        }
        SpaceInput {
            thrust_x: input.move_x,
            thrust_y,
            thrust_z: input.move_y,
            pitch: 0,
            yaw: 0,
            roll: 0,
            buttons,
            client_tick,
            ..SpaceInput::default()
        }
    }

    impl InputBuffer for SpaceBuf {
        fn push_basic(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            vertical: i8,
        ) -> Vec<u8> {
            push_capped(&mut self.0, to_space_input(input, vertical, ack));
            protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            })
        }
    }

    impl GenreCodec for SpaceCodec {
        fn name(&self) -> &'static str {
            "space"
        }

        fn rules_version(&self) -> u16 {
            rules_space::RULES_VERSION
        }

        fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity> {
            let f = rules_space::read_entity(&mut FieldReader::new(data))?;
            Some(DecodedEntity {
                id,
                x: f.x,
                y: f.y,
                z: f.z,
                yaw: f.yaw,
                pitch: 0.0,
                owner: f.owner,
                team: f.team,
                hp: f.hull.clamp(0.0, 255.0).round() as u8,
                shield: f.shield,
                alive: f.alive,
                crouched: false,
                carcass: false,
                shot_seq: 0,
                weapon: 0,
                character: f.kind,
            })
        }

        fn make_input_buffer(&self) -> Box<dyn InputBuffer> {
            Box::new(SpaceBuf(Vec::new()))
        }

        fn is_space(&self) -> bool {
            true
        }
    }
}

#[cfg(feature = "genre-fps")]
mod fps {
    use super::*;
    use rules_fps::{
        BTN_CROUCH as FPS_BTN_CROUCH, BTN_FIRE as FPS_BTN_FIRE, BTN_JUMP as FPS_BTN_JUMP,
        BTN_SPRINT as FPS_BTN_SPRINT, FpsInput,
    };

    pub struct FpsCodec;
    struct FpsBuf(Vec<FpsInput>);

    fn translate_buttons(flags: u8) -> u8 {
        let mut buttons = 0;
        if (flags & FPS_FLAG_FIRE) != 0 {
            buttons |= FPS_BTN_FIRE;
        }
        if (flags & FPS_FLAG_JUMP) != 0 {
            buttons |= FPS_BTN_JUMP;
        }
        if (flags & FPS_FLAG_SPRINT) != 0 {
            buttons |= FPS_BTN_SPRINT;
        }
        if (flags & FPS_FLAG_CROUCH) != 0 {
            buttons |= FPS_BTN_CROUCH;
        }
        buttons
    }

    impl InputBuffer for FpsBuf {
        fn push_basic(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            _vertical: i8,
        ) -> Vec<u8> {
            push_capped(
                &mut self.0,
                FpsInput {
                    move_forward: input.move_y,
                    move_right: input.move_x,
                    yaw_mrad: 0,
                    pitch_mrad: 0,
                    buttons: if (input.buttons & BTN_FIRE) != 0 {
                        FPS_BTN_FIRE
                    } else {
                        0
                    },
                    client_tick: Some(ack),
                    weapon: 0,
                    character: 0,
                },
            );
            protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            })
        }

        fn push_fps(&mut self, tick: Tick, ack: Tick, input: FpsControlInput) -> Option<Vec<u8>> {
            push_capped(
                &mut self.0,
                FpsInput {
                    move_forward: input.move_forward,
                    move_right: input.move_right,
                    yaw_mrad: input.yaw_mrad,
                    pitch_mrad: input.pitch_mrad,
                    buttons: translate_buttons(input.buttons),
                    client_tick: input.client_tick,
                    weapon: input.weapon,
                    character: input.character,
                },
            );
            Some(protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            }))
        }
    }

    impl GenreCodec for FpsCodec {
        fn name(&self) -> &'static str {
            "fps"
        }

        fn rules_version(&self) -> u16 {
            rules_fps::RULES_VERSION
        }

        fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity> {
            let f = rules_fps::read_entity(&mut FieldReader::new(data))?;
            Some(DecodedEntity {
                id,
                x: f.x,
                y: f.y,
                z: f.z,
                // Server forward is (sin y, 0, -cos y); Godot rotation.y faces (-sin y, 0, -cos y).
                yaw: -f.yaw,
                pitch: f.pitch,
                owner: f.player_id,
                team: f.team,
                hp: f.health,
                shield: f32::from(f.armor),
                alive: f.alive,
                crouched: f.crouched,
                carcass: false,
                shot_seq: f.shot_seq,
                weapon: f.weapon,
                character: f.character,
            })
        }

        fn make_input_buffer(&self) -> Box<dyn InputBuffer> {
            Box::new(FpsBuf(Vec::new()))
        }

        fn is_fps(&self) -> bool {
            true
        }
    }
}

#[cfg(feature = "genre-moba")]
mod moba {
    use super::*;
    use rules_moba::{MobaCommand, MobaInput};

    pub struct MobaCodec;
    struct MobaBuf(Vec<MobaInput>);

    impl InputBuffer for MobaBuf {
        fn push_basic(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            _vertical: i8,
        ) -> Vec<u8> {
            let command = if input.move_x == 0 && input.move_y == 0 {
                MobaCommand::Idle
            } else {
                MobaCommand::MoveTo {
                    x_dm: i32::from(input.move_x),
                    z_dm: -i32::from(input.move_y),
                }
            };
            push_capped(
                &mut self.0,
                MobaInput {
                    cmd_seq: 0,
                    command,
                },
            );
            protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            })
        }
    }

    impl GenreCodec for MobaCodec {
        fn name(&self) -> &'static str {
            "moba"
        }

        fn rules_version(&self) -> u16 {
            rules_moba::RULES_VERSION
        }

        fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity> {
            let f = rules_moba::read_entity(&mut FieldReader::new(data))?;
            Some(DecodedEntity {
                id,
                x: f.x,
                y: 0.0,
                z: f.z,
                yaw: f.yaw,
                pitch: 0.0,
                owner: f.owner,
                team: f.team,
                hp: f.hp.min(255) as u8,
                shield: f.mana,
                alive: f.hp > 0,
                crouched: false,
                carcass: false,
                shot_seq: f.cast_seq,
                weapon: f.status_flags,
                character: (f.kind & 0x03) | (f.level.min(63) << 2),
            })
        }

        fn make_input_buffer(&self) -> Box<dyn InputBuffer> {
            Box::new(MobaBuf(Vec::new()))
        }
    }
}

#[cfg(feature = "genre-survival")]
mod survival_genre {
    use super::*;
    use rules_survival::{BTN_JUMP as SURVIVAL_BTN_JUMP, SurvivalAction, SurvivalInput};

    pub struct SurvivalCodec;
    struct SurvivalBuf(Vec<SurvivalInput>);

    fn to_survival_input(
        input: BasicInput,
        action_seq: u16,
        action: SurvivalAction,
    ) -> SurvivalInput {
        SurvivalInput {
            move_x: input.move_x,
            move_z: -input.move_y,
            buttons: if (input.buttons & BTN_FIRE) != 0 {
                SURVIVAL_BTN_JUMP
            } else {
                0
            },
            action_seq,
            action,
        }
    }

    impl InputBuffer for SurvivalBuf {
        fn push_basic(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            _vertical: i8,
        ) -> Vec<u8> {
            push_capped(
                &mut self.0,
                to_survival_input(input, 0, SurvivalAction::None),
            );
            protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            })
        }

        fn push_survival(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            action_seq: u16,
            action: SurvivalAction,
        ) -> Option<Vec<u8>> {
            push_capped(&mut self.0, to_survival_input(input, action_seq, action));
            Some(protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            }))
        }
    }

    impl GenreCodec for SurvivalCodec {
        fn name(&self) -> &'static str {
            "survival"
        }

        fn rules_version(&self) -> u16 {
            rules_survival::RULES_VERSION
        }

        fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity> {
            let f = rules_survival::read_entity(&mut FieldReader::new(data))?;
            Some(DecodedEntity {
                id,
                x: f.x,
                y: f.y,
                z: f.z,
                yaw: -f.yaw,
                pitch: 0.0,
                owner: f.owner,
                team: f.team,
                hp: f.hp.clamp(0.0, 255.0).round() as u8,
                shield: f.stamina,
                alive: f.alive,
                crouched: f.sheltered,
                carcass: f.carcass,
                shot_seq: f.shot_seq,
                weapon: f.weapon,
                character: f.kind,
            })
        }

        fn make_input_buffer(&self) -> Box<dyn InputBuffer> {
            Box::new(SurvivalBuf(Vec::new()))
        }

        fn is_survival(&self) -> bool {
            true
        }
    }
}

#[cfg(feature = "genre-test")]
mod test_genre {
    use super::*;
    use rules_test::DotInput;

    pub struct TestCodec;
    struct TestBuf(Vec<DotInput>);

    impl InputBuffer for TestBuf {
        fn push_basic(
            &mut self,
            tick: Tick,
            ack: Tick,
            input: BasicInput,
            _vertical: i8,
        ) -> Vec<u8> {
            push_capped(
                &mut self.0,
                DotInput {
                    move_x: input.move_x,
                    move_y: input.move_y,
                    aim_x: input.aim_x,
                    aim_y: input.aim_y,
                    buttons: input.buttons,
                },
            );
            protocol::encode(&protocol::Input {
                tick,
                ack_snapshot_tick: ack,
                inputs: self.0.clone(),
            })
        }
    }

    impl GenreCodec for TestCodec {
        fn name(&self) -> &'static str {
            "test"
        }

        fn rules_version(&self) -> u16 {
            rules_test::RULES_VERSION
        }

        fn decode_entity(&self, id: u64, data: &[u8]) -> Option<DecodedEntity> {
            let f = rules_test::read_entity(&mut FieldReader::new(data))?;
            Some(DecodedEntity {
                id,
                x: f.x,
                y: 0.0,
                z: f.z,
                yaw: 0.0,
                pitch: 0.0,
                owner: f.owner,
                team: 0,
                hp: f.hp,
                shield: 0.0,
                alive: f.alive,
                crouched: false,
                carcass: false,
                shot_seq: 0,
                weapon: 0,
                character: 0,
            })
        }

        fn make_input_buffer(&self) -> Box<dyn InputBuffer> {
            Box::new(TestBuf(Vec::new()))
        }
    }
}

/// All genre codecs compiled into this `sdk-godot` binary.
pub fn compiled_genres() -> &'static [&'static dyn GenreCodec] {
    &[
        #[cfg(feature = "genre-space")]
        &space::SpaceCodec,
        #[cfg(feature = "genre-fps")]
        &fps::FpsCodec,
        #[cfg(feature = "genre-moba")]
        &moba::MobaCodec,
        #[cfg(feature = "genre-survival")]
        &survival_genre::SurvivalCodec,
        #[cfg(feature = "genre-test")]
        &test_genre::TestCodec,
    ]
}

/// Looks up a compiled genre codec by ruleset name.
pub fn lookup_genre(name: &str) -> Result<&'static dyn GenreCodec, String> {
    let trimmed = name.trim();
    for codec in compiled_genres() {
        if codec.name() == trimmed {
            return Ok(*codec);
        }
    }
    let available: Vec<&str> = compiled_genres().iter().map(|c| c.name()).collect();
    Err(format!(
        "rules '{trimmed}' is not compiled into this sdk-godot build (compiled genres: [{}])",
        available.join(", ")
    ))
}
