//! Godot 4.x "Test Online" workflow (`#13`):
//! - GDExtension boundary: pure-Rust state machine (`OnlineTestWorkflow`) + thin GDScript bridge (`PopgunOnlineTest`).
//! - Project/preset selection with schema-driven controls (`config::Schema`, units, defaults, validation).
//! - Hosted match lifecycle: authenticate (dev-only), create/join/leave, invite code, heartbeat, reconnect.
//! - Live patch tracking (`Pending` / `Accepted` / `Rejected`), effective revision, session health & telemetry.
//! - Undo, restore-from-saved, and diff-vs-saved routed through the exact same `ConfigPatch` mechanism.

use std::collections::{BTreeMap, BTreeSet};

use config::{
    ConfigError, ConfigPatch, ConfigSnapshot, ConfigStore, EditorScope, FieldSpec, Role, Schema,
    Value,
};
use godot::classes::{INode, Node};
use godot::prelude::*;
use thiserror::Error;

#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum OnlineError {
    #[error("not authenticated")]
    Unauthenticated,
    #[error("development Test Online sessions cannot target production environment '{0}'")]
    ProductionEnvironmentForbidden(String),
    #[error("unknown preset '{0}'")]
    UnknownPreset(String),
    #[error("no active hosted match")]
    NoActiveMatch,
    #[error("invalid join code")]
    InvalidJoinCode,
    #[error("nothing to undo")]
    NothingToUndo,
    #[error("no saved configuration snapshot")]
    NoSavedSnapshot,
    #[error("config patch rejected: {0}")]
    PatchRejected(#[from] ConfigError),
}

/// Authenticated developer session bound to a non-production environment.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthSession {
    pub account: String,
    pub project: String,
    pub environment: String,
    pub token: String,
}

/// Selectable game/match preset with schema-driven tuning controls.
#[derive(Debug, Clone, PartialEq)]
pub struct ProjectPreset {
    pub id: String,
    pub display_name: String,
    pub schema: Schema,
}

/// Schema-driven UI control descriptor exposed to the Godot editor panel.
#[derive(Debug, Clone, PartialEq)]
pub struct ControlDescriptor {
    pub key: String,
    pub label: String,
    pub unit: Option<String>,
    pub default: Value,
    pub active: Value,
}

/// Shareable invitation data allowing a second client to join the hosted test match.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InviteInfo {
    pub match_id: String,
    pub join_code: String,
    pub endpoint: String,
    pub preset_id: String,
    pub environment: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SessionHealth {
    Disconnected,
    Healthy,
    Degraded,
}

#[derive(Debug, Clone, PartialEq)]
pub struct SessionTelemetry {
    pub health: SessionHealth,
    pub rtt_ms: f32,
    pub packet_loss_pct: f32,
    pub tick_p95_ms: f32,
    pub connected_clients: usize,
    pub reconnects: u32,
}

impl Default for SessionTelemetry {
    fn default() -> Self {
        Self {
            health: SessionHealth::Disconnected,
            rtt_ms: 0.0,
            packet_loss_pct: 0.0,
            tick_p95_ms: 0.0,
            connected_clients: 0,
            reconnects: 0,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PatchState {
    Pending,
    Accepted { revision: u64, effective_tick: u32 },
    Rejected { reason: String },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PatchRecord {
    pub patch_id: u64,
    pub state: PatchState,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum WorkflowEvent {
    Authenticated {
        account: String,
        environment: String,
    },
    MatchCreated {
        match_id: String,
        join_code: String,
    },
    ClientJoined {
        client_id: String,
    },
    ClientLeft {
        client_id: String,
    },
    Heartbeat {
        health: SessionHealth,
    },
    Reconnected {
        attempt: u32,
    },
    PatchUpdated(PatchRecord),
}

struct HostedMatch {
    invite: InviteInfo,
    scope: EditorScope,
    store: ConfigStore,
    clients: BTreeSet<String>,
    current_tick: u32,
    next_patch_id: u64,
    /// Server-confirmed snapshots for undo (most recent previous accepted state at top).
    undo_stack: Vec<BTreeMap<String, Value>>,
    /// Saved baseline snapshot used for diff comparison and restore.
    saved: ConfigSnapshot,
}

/// Authoritative client-side coordinator for the Godot "Test Online" editor workflow.
pub struct OnlineTestWorkflow {
    auth: Option<AuthSession>,
    presets: BTreeMap<String, ProjectPreset>,
    active_match: Option<HostedMatch>,
    telemetry: SessionTelemetry,
    patch_history: Vec<PatchRecord>,
    events: Vec<WorkflowEvent>,
}

impl Default for OnlineTestWorkflow {
    fn default() -> Self {
        Self::new()
    }
}

impl OnlineTestWorkflow {
    pub fn new() -> Self {
        Self {
            auth: None,
            presets: BTreeMap::new(),
            active_match: None,
            telemetry: SessionTelemetry::default(),
            patch_history: Vec::new(),
            events: Vec::new(),
        }
    }

    pub fn register_preset(&mut self, preset: ProjectPreset) {
        self.presets.insert(preset.id.clone(), preset);
    }

    pub fn presets(&self) -> Vec<&ProjectPreset> {
        self.presets.values().collect()
    }

    /// Authenticates a developer session. Rejects production environments so Test Online
    /// never mutates live production configuration.
    pub fn authenticate(
        &mut self,
        account: impl Into<String>,
        project: impl Into<String>,
        environment: impl Into<String>,
        token: impl Into<String>,
    ) -> Result<&AuthSession, OnlineError> {
        let env = environment.into();
        let lower = env.to_ascii_lowercase();
        if lower == "prod" || lower == "production" || lower.starts_with("prod-") {
            return Err(OnlineError::ProductionEnvironmentForbidden(env));
        }
        let account = account.into();
        self.auth = Some(AuthSession {
            account: account.clone(),
            project: project.into(),
            environment: env.clone(),
            token: token.into(),
        });
        self.events.push(WorkflowEvent::Authenticated {
            account,
            environment: env,
        });
        Ok(self.auth.as_ref().expect("just set"))
    }

    /// Starts a hosted online test match for the chosen preset without needing a local server binary.
    pub fn create_match(
        &mut self,
        preset_id: &str,
        endpoint: impl Into<String>,
    ) -> Result<InviteInfo, OnlineError> {
        let auth = self.auth.as_ref().ok_or(OnlineError::Unauthenticated)?;
        let preset = self
            .presets
            .get(preset_id)
            .ok_or_else(|| OnlineError::UnknownPreset(preset_id.to_owned()))?;

        let match_id = format!("match-{}-{}", auth.project, preset.id);
        let join_code = format!("PG-{}", preset.id.to_ascii_uppercase());
        let scope = EditorScope {
            account: auth.account.clone(),
            project: auth.project.clone(),
            environment: auth.environment.clone(),
            session: match_id.clone(),
        };
        let store = ConfigStore::new(preset.schema.clone())?.with_scope(scope.clone());
        let saved = store.snapshot(0);
        let invite = InviteInfo {
            match_id: match_id.clone(),
            join_code: join_code.clone(),
            endpoint: endpoint.into(),
            preset_id: preset.id.clone(),
            environment: auth.environment.clone(),
        };
        let mut clients = BTreeSet::new();
        clients.insert(auth.account.clone());

        self.active_match = Some(HostedMatch {
            invite: invite.clone(),
            scope,
            store,
            clients,
            current_tick: 0,
            next_patch_id: 1,
            undo_stack: Vec::new(),
            saved,
        });
        self.telemetry = SessionTelemetry {
            health: SessionHealth::Healthy,
            connected_clients: 1,
            ..SessionTelemetry::default()
        };
        self.events.push(WorkflowEvent::MatchCreated {
            match_id,
            join_code,
        });
        Ok(invite)
    }

    pub fn join_match(&mut self, join_code: &str, client_id: &str) -> Result<usize, OnlineError> {
        let m = self
            .active_match
            .as_mut()
            .ok_or(OnlineError::NoActiveMatch)?;
        if m.invite.join_code != join_code {
            return Err(OnlineError::InvalidJoinCode);
        }
        m.clients.insert(client_id.to_owned());
        self.telemetry.connected_clients = m.clients.len();
        self.events.push(WorkflowEvent::ClientJoined {
            client_id: client_id.to_owned(),
        });
        Ok(m.clients.len())
    }

    pub fn leave_match(&mut self, client_id: &str) -> Result<usize, OnlineError> {
        let m = self
            .active_match
            .as_mut()
            .ok_or(OnlineError::NoActiveMatch)?;
        m.clients.remove(client_id);
        self.telemetry.connected_clients = m.clients.len();
        self.events.push(WorkflowEvent::ClientLeft {
            client_id: client_id.to_owned(),
        });
        Ok(m.clients.len())
    }

    pub fn heartbeat(
        &mut self,
        rtt_ms: f32,
        packet_loss_pct: f32,
        tick_p95_ms: f32,
    ) -> Result<SessionHealth, OnlineError> {
        let m = self
            .active_match
            .as_mut()
            .ok_or(OnlineError::NoActiveMatch)?;
        m.current_tick = m.current_tick.saturating_add(1);
        m.store.advance_to_tick(m.current_tick);
        let health = if packet_loss_pct > 5.0 || rtt_ms > 250.0 || tick_p95_ms > 45.0 {
            SessionHealth::Degraded
        } else {
            SessionHealth::Healthy
        };
        self.telemetry.rtt_ms = rtt_ms;
        self.telemetry.packet_loss_pct = packet_loss_pct;
        self.telemetry.tick_p95_ms = tick_p95_ms;
        self.telemetry.health = health;
        self.events.push(WorkflowEvent::Heartbeat { health });
        Ok(health)
    }

    pub fn reconnect(&mut self) -> Result<u32, OnlineError> {
        if self.active_match.is_none() {
            return Err(OnlineError::NoActiveMatch);
        }
        self.telemetry.reconnects = self.telemetry.reconnects.saturating_add(1);
        self.telemetry.health = SessionHealth::Healthy;
        self.events.push(WorkflowEvent::Reconnected {
            attempt: self.telemetry.reconnects,
        });
        Ok(self.telemetry.reconnects)
    }

    /// Schema-driven editor controls showing units, defaults, and server-accepted active values.
    pub fn controls(&self) -> Result<Vec<ControlDescriptor>, OnlineError> {
        let m = self
            .active_match
            .as_ref()
            .ok_or(OnlineError::NoActiveMatch)?;
        let preset = self
            .presets
            .get(&m.invite.preset_id)
            .ok_or_else(|| OnlineError::UnknownPreset(m.invite.preset_id.clone()))?;
        let active = m.store.snapshot(m.current_tick).values;
        Ok(preset
            .schema
            .fields
            .values()
            .map(|f: &FieldSpec| ControlDescriptor {
                key: f.key.clone(),
                label: f.label.clone(),
                unit: f.unit.clone(),
                default: f.default.clone(),
                active: active
                    .get(&f.key)
                    .cloned()
                    .unwrap_or_else(|| f.default.clone()),
            })
            .collect())
    }

    /// Submits a live tuning patch and records `Pending -> Accepted | Rejected`.
    /// Rejected edits never mutate active state or effective revision.
    pub fn submit_patch(
        &mut self,
        changes: BTreeMap<String, Value>,
    ) -> Result<PatchRecord, OnlineError> {
        self.submit_patch_inner(changes, true)
    }

    fn submit_patch_inner(
        &mut self,
        changes: BTreeMap<String, Value>,
        record_undo: bool,
    ) -> Result<PatchRecord, OnlineError> {
        let auth = self.auth.as_ref().ok_or(OnlineError::Unauthenticated)?;
        let m = self
            .active_match
            .as_mut()
            .ok_or(OnlineError::NoActiveMatch)?;

        let patch_id = m.next_patch_id;
        m.next_patch_id += 1;

        let pending = PatchRecord {
            patch_id,
            state: PatchState::Pending,
        };
        self.events.push(WorkflowEvent::PatchUpdated(pending));

        let prev_values = m.store.snapshot(m.current_tick).values;
        let patch = ConfigPatch {
            patch_id,
            expected_revision: m.store.revision(),
            effective_tick: m.current_tick,
            changes,
        };

        match m.store.apply_patch_scoped(
            Role::Editor,
            &auth.account,
            &m.scope,
            m.current_tick,
            patch,
        ) {
            Ok(receipt) => {
                m.store.advance_to_tick(m.current_tick);
                if record_undo {
                    m.undo_stack.push(prev_values);
                }
                let rec = PatchRecord {
                    patch_id,
                    state: PatchState::Accepted {
                        revision: receipt.revision,
                        effective_tick: receipt.effective_tick,
                    },
                };
                self.patch_history.push(rec.clone());
                self.events.push(WorkflowEvent::PatchUpdated(rec.clone()));
                Ok(rec)
            }
            Err(err) => {
                let rec = PatchRecord {
                    patch_id,
                    state: PatchState::Rejected {
                        reason: err.to_string(),
                    },
                };
                self.patch_history.push(rec.clone());
                self.events.push(WorkflowEvent::PatchUpdated(rec));
                Err(OnlineError::PatchRejected(err))
            }
        }
    }

    /// Reverts the last accepted edit by submitting an inverse patch through `ConfigStore`.
    pub fn undo(&mut self) -> Result<PatchRecord, OnlineError> {
        let target = {
            let m = self
                .active_match
                .as_mut()
                .ok_or(OnlineError::NoActiveMatch)?;
            m.undo_stack.pop().ok_or(OnlineError::NothingToUndo)?
        };
        let changes = {
            let m = self
                .active_match
                .as_ref()
                .ok_or(OnlineError::NoActiveMatch)?;
            let current = m.store.snapshot(m.current_tick).values;
            diff_values(&current, &target)
        };
        self.submit_patch_inner(changes, false)
    }

    /// Saves the current server-confirmed configuration as the comparison/restore baseline.
    pub fn save_snapshot(&mut self) -> Result<ConfigSnapshot, OnlineError> {
        let m = self
            .active_match
            .as_mut()
            .ok_or(OnlineError::NoActiveMatch)?;
        let snap = m.store.snapshot(m.current_tick);
        m.saved = snap.clone();
        Ok(snap)
    }

    /// Restores the saved configuration through the same authoritative patch mechanism.
    pub fn restore_saved(&mut self) -> Result<PatchRecord, OnlineError> {
        let changes = {
            let m = self
                .active_match
                .as_ref()
                .ok_or(OnlineError::NoActiveMatch)?;
            let current = m.store.snapshot(m.current_tick).values;
            diff_values(&current, &m.saved.values)
        };
        if changes.is_empty() {
            return Err(OnlineError::PatchRejected(ConfigError::EmptyPatch));
        }
        self.submit_patch_inner(changes, true)
    }

    /// Compares current server-accepted values against the saved configuration (`key -> (saved, active)`).
    pub fn compare_to_saved(&self) -> Result<BTreeMap<String, (Value, Value)>, OnlineError> {
        let m = self
            .active_match
            .as_ref()
            .ok_or(OnlineError::NoActiveMatch)?;
        let mut diffs = BTreeMap::new();
        for (k, active_val) in m.store.snapshot(m.current_tick).values {
            if let Some(saved_val) = m.saved.values.get(&k)
                && saved_val != &active_val
            {
                diffs.insert(k, (saved_val.clone(), active_val));
            }
        }
        Ok(diffs)
    }

    pub fn effective_revision(&self) -> Option<u64> {
        self.active_match.as_ref().map(|m| m.store.revision())
    }

    pub fn active_value(&self, key: &str) -> Option<&Value> {
        self.active_match.as_ref()?.store.get(key)
    }

    pub fn telemetry(&self) -> &SessionTelemetry {
        &self.telemetry
    }

    pub fn patch_history(&self) -> &[PatchRecord] {
        &self.patch_history
    }

    pub fn drain_events(&mut self) -> Vec<WorkflowEvent> {
        std::mem::take(&mut self.events)
    }
}

fn diff_values(
    current: &BTreeMap<String, Value>,
    target: &BTreeMap<String, Value>,
) -> BTreeMap<String, Value> {
    target
        .iter()
        .filter(|(k, v)| current.get(*k) != Some(*v))
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect()
}

/// Thin GDScript-facing GDExtension bridge exposing the online test workflow to Godot 4.x editors.
#[derive(GodotClass)]
#[class(base = Node)]
pub struct PopgunOnlineTest {
    base: Base<Node>,
    workflow: OnlineTestWorkflow,
    last_error: String,
}

#[godot_api]
impl INode for PopgunOnlineTest {
    fn init(base: Base<Node>) -> Self {
        Self {
            base,
            workflow: OnlineTestWorkflow::new(),
            last_error: String::new(),
        }
    }
}

#[godot_api]
impl PopgunOnlineTest {
    #[func]
    fn authenticate(
        &mut self,
        account: GString,
        project: GString,
        environment: GString,
        token: GString,
    ) -> bool {
        match self.workflow.authenticate(
            account.to_string(),
            project.to_string(),
            environment.to_string(),
            token.to_string(),
        ) {
            Ok(_) => {
                self.last_error.clear();
                true
            }
            Err(e) => {
                self.last_error = e.to_string();
                false
            }
        }
    }

    #[func]
    fn effective_revision(&self) -> i64 {
        self.workflow.effective_revision().map_or(-1, |r| r as i64)
    }

    #[func]
    fn connected_clients(&self) -> i32 {
        self.workflow.telemetry().connected_clients as i32
    }

    #[func]
    fn last_error(&self) -> GString {
        GString::from(self.last_error.as_str())
    }
}

#[cfg(test)]
mod tests {
    use config::{FieldSpec, Range, TransitionPolicy};

    use super::*;

    fn space_preset() -> ProjectPreset {
        let mut fields = BTreeMap::new();
        fields.insert(
            "max_speed".into(),
            FieldSpec {
                key: "max_speed".into(),
                label: "Max Cruise Speed".into(),
                unit: Some("m/s".into()),
                default: Value::Float(120.0),
                range: Some(Range::Float {
                    min: 20.0,
                    max: 400.0,
                }),
                transition: TransitionPolicy::ClampActive,
            },
        );
        fields.insert(
            "respawn_seconds".into(),
            FieldSpec {
                key: "respawn_seconds".into(),
                label: "Respawn Delay".into(),
                unit: Some("s".into()),
                default: Value::Int(5),
                range: Some(Range::Int { min: 1, max: 60 }),
                transition: TransitionPolicy::Immediate,
            },
        );
        ProjectPreset {
            id: "space-mmo".into(),
            display_name: "Space MMO".into(),
            schema: Schema {
                name: "space".into(),
                version: 1,
                fields,
            },
        }
    }

    #[test]
    fn dev_online_workflow_supports_two_clients_live_tuning_undo_restore_and_rejects_bad_edits() {
        let mut wf = OnlineTestWorkflow::new();
        wf.register_preset(space_preset());

        // Production environment must be kept strictly separate from Test Online.
        assert!(matches!(
            wf.authenticate("dev1", "starfall", "production", "tok"),
            Err(OnlineError::ProductionEnvironmentForbidden(_))
        ));
        wf.authenticate("dev1", "starfall", "dev", "tok").unwrap();

        // Start a hosted match and invite a second client without any local server executable.
        let invite = wf
            .create_match("space-mmo", "test.popgun.dev:7777")
            .unwrap();
        assert_eq!(invite.environment, "dev");
        assert_eq!(wf.join_match(&invite.join_code, "tester2").unwrap(), 2);
        assert_eq!(wf.telemetry().connected_clients, 2);

        // Schema-driven controls expose units and defaults.
        let controls = wf.controls().unwrap();
        assert_eq!(controls.len(), 2);
        assert_eq!(controls[0].unit.as_deref(), Some("m/s"));

        // Heartbeat & reconnect update health/telemetry.
        assert_eq!(
            wf.heartbeat(32.0, 0.2, 12.0).unwrap(),
            SessionHealth::Healthy
        );
        assert_eq!(
            wf.heartbeat(310.0, 8.0, 50.0).unwrap(),
            SessionHealth::Degraded
        );
        assert_eq!(wf.reconnect().unwrap(), 1);
        assert_eq!(wf.telemetry().health, SessionHealth::Healthy);

        // Valid edit is accepted and bumps revision.
        let rec = wf
            .submit_patch(BTreeMap::from([("max_speed".into(), Value::Float(180.0))]))
            .unwrap();
        assert!(matches!(
            rec.state,
            PatchState::Accepted { revision: 1, .. }
        ));
        assert_eq!(wf.effective_revision(), Some(1));
        assert_eq!(wf.active_value("max_speed"), Some(&Value::Float(180.0)));

        // Out-of-range edit is rejected and NEVER appears active or bumps revision.
        let err = wf
            .submit_patch(BTreeMap::from([("max_speed".into(), Value::Float(9999.0))]))
            .unwrap_err();
        assert!(matches!(
            err,
            OnlineError::PatchRejected(ConfigError::OutOfRange { .. })
        ));
        assert_eq!(wf.effective_revision(), Some(1));
        assert_eq!(wf.active_value("max_speed"), Some(&Value::Float(180.0)));
        assert!(matches!(
            wf.patch_history().last().unwrap().state,
            PatchState::Rejected { .. }
        ));

        // Compare to saved shows the single changed key; undo reverts via patch mechanism.
        let diffs = wf.compare_to_saved().unwrap();
        assert_eq!(
            diffs.get("max_speed"),
            Some(&(Value::Float(120.0), Value::Float(180.0)))
        );
        let undo = wf.undo().unwrap();
        assert!(matches!(
            undo.state,
            PatchState::Accepted { revision: 2, .. }
        ));
        assert_eq!(wf.active_value("max_speed"), Some(&Value::Float(120.0)));

        // Apply another edit, then restore_saved reverts it via the same patch mechanism.
        wf.submit_patch(BTreeMap::from([("respawn_seconds".into(), Value::Int(12))]))
            .unwrap();
        assert_eq!(wf.active_value("respawn_seconds"), Some(&Value::Int(12)));
        let restored = wf.restore_saved().unwrap();
        assert!(matches!(
            restored.state,
            PatchState::Accepted { revision: 4, .. }
        ));
        assert!(wf.compare_to_saved().unwrap().is_empty());

        // Second client leaves cleanly.
        assert_eq!(wf.leave_match("tester2").unwrap(), 1);
    }
}
