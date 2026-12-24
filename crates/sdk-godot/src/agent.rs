//! Machine-readable SDK capabilities, version compatibility checks, and stable
//! structured errors for coding agents (`Open-Makers/game-server-engines#23`).

use protocol::CORE_VERSION;
use thiserror::Error;

pub const GODOT_MIN_MAJOR: u16 = 4;
pub const GODOT_MIN_MINOR: u16 = 5;
pub const SUPPORTED_RULES: &[&str] = &["space", "fps", "moba", "survival", "test"];
pub const UNSUPPORTED_MECHANICS: &[&str] = &[
    "custom_server_code",
    "peer_to_peer_host",
    "client_authoritative_damage",
    "raw_sql_from_client",
];

/// Stable structured error returned to agents when setup, version, or mechanic checks fail.
#[derive(Clone, Debug, PartialEq, Eq, Error)]
#[error("{code} ({field}): {message} — recovery: {recovery}")]
pub struct AgentError {
    pub code: &'static str,
    pub field: &'static str,
    pub retryable: bool,
    pub message: String,
    pub recovery: &'static str,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Capabilities {
    pub sdk_version: &'static str,
    pub godot_min_major: u16,
    pub godot_min_minor: u16,
    pub protocol_core_version: u16,
    pub default_port: u16,
    pub supported_rules: &'static [&'static str],
    pub unsupported_mechanics: &'static [&'static str],
}

impl Capabilities {
    pub const fn current() -> Self {
        Self {
            sdk_version: env!("CARGO_PKG_VERSION"),
            godot_min_major: GODOT_MIN_MAJOR,
            godot_min_minor: GODOT_MIN_MINOR,
            protocol_core_version: CORE_VERSION,
            default_port: 7777,
            supported_rules: SUPPORTED_RULES,
            unsupported_mechanics: UNSUPPORTED_MECHANICS,
        }
    }

    /// Validates client/runtime compatibility and rejects unsupported mechanics explicitly.
    pub fn validate_target(
        &self,
        godot_major: u16,
        godot_minor: u16,
        protocol_core_version: u16,
        rules: &str,
        mechanic: Option<&str>,
    ) -> Result<(), AgentError> {
        if (godot_major, godot_minor) < (self.godot_min_major, self.godot_min_minor) {
            return Err(AgentError {
                code: "INCOMPATIBLE_GODOT_VERSION",
                field: "godot_version",
                retryable: false,
                message: format!(
                    "Godot {godot_major}.{godot_minor} is below minimum {}.{}",
                    self.godot_min_major, self.godot_min_minor
                ),
                recovery: "Upgrade Godot to 4.5+ and reinstall addons/popgun from the matching release.",
            });
        }
        if protocol_core_version != self.protocol_core_version {
            return Err(AgentError {
                code: "INCOMPATIBLE_PROTOCOL_VERSION",
                field: "protocol_core_version",
                retryable: false,
                message: format!(
                    "server protocol core v{protocol_core_version} does not match SDK v{}",
                    self.protocol_core_version
                ),
                recovery: "Pin the PopGun server image and popgun-godot-sdk release to the same version tag.",
            });
        }
        if !self.supported_rules.contains(&rules) {
            return Err(AgentError {
                code: "UNSUPPORTED_RULESET",
                field: "rules",
                retryable: false,
                message: format!("ruleset '{rules}' is not supported by this SDK"),
                recovery: "Select one of the supported_rules listed in addons/popgun/capabilities.json.",
            });
        }
        if let Some(m) = mechanic
            && self.unsupported_mechanics.contains(&m)
        {
            return Err(AgentError {
                code: "UNSUPPORTED_MECHANIC",
                field: "mechanic",
                retryable: false,
                message: format!("mechanic '{m}' is not supported by the managed SDK contract"),
                recovery: "Use authoritative server tuning/config via PopGun MCP instead of unsupported client/server hooks.",
            });
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_compatible_target_and_rejects_bad_versions_and_mechanics() {
        let caps = Capabilities::current();
        assert!(
            caps.validate_target(4, 5, CORE_VERSION, "space", None)
                .is_ok()
        );

        let err = caps
            .validate_target(4, 3, CORE_VERSION, "space", None)
            .unwrap_err();
        assert_eq!(err.code, "INCOMPATIBLE_GODOT_VERSION");
        assert_eq!(err.field, "godot_version");
        assert!(!err.retryable);
        assert!(!err.recovery.is_empty());

        let err = caps
            .validate_target(4, 5, CORE_VERSION + 1, "space", None)
            .unwrap_err();
        assert_eq!(err.code, "INCOMPATIBLE_PROTOCOL_VERSION");

        assert!(
            caps.validate_target(4, 5, CORE_VERSION, "fps", None)
                .is_ok()
        );
        assert!(
            caps.validate_target(4, 5, CORE_VERSION, "moba", None)
                .is_ok()
        );
        assert!(
            caps.validate_target(4, 5, CORE_VERSION, "survival", None)
                .is_ok()
        );

        let err = caps
            .validate_target(4, 5, CORE_VERSION, "rts", None)
            .unwrap_err();
        assert_eq!(err.code, "UNSUPPORTED_RULESET");

        let err = caps
            .validate_target(4, 5, CORE_VERSION, "space", Some("custom_server_code"))
            .unwrap_err();
        assert_eq!(err.code, "UNSUPPORTED_MECHANIC");
        assert_eq!(err.field, "mechanic");
    }

    #[test]
    fn capabilities_json_matches_compiled_sdk_contract() {
        let raw = include_str!("../../../godot/addons/popgun/capabilities.json");
        let caps = Capabilities::current();
        assert!(raw.contains(&format!("\"sdk_version\": \"{}\"", caps.sdk_version)));
        assert!(raw.contains(&format!(
            "\"protocol_core_version\": {}",
            caps.protocol_core_version
        )));
        assert!(raw.contains("\"godot_min_version\": \"4.5\""));
        for rule in caps.supported_rules {
            assert!(raw.contains(&format!("\"{rule}\"")));
        }
        for mechanic in caps.unsupported_mechanics {
            assert!(raw.contains(&format!("\"{mechanic}\"")));
        }
    }
}
