//! Star-system & collision export format for Godot 4.x, actionable validation
//! diagnostics, version pinning, and reference sector loader.

use std::collections::BTreeSet;

use serde::{Deserialize, Serialize};

pub const PINNED_PLUGIN_VERSION: &str = "0.1.0";
pub const PINNED_RUNTIME_VERSION: &str = "0.1.0";
pub const PINNED_SECTOR_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SectorExport {
    pub schema_version: u32,
    pub plugin_version: String,
    pub runtime_version: String,
    pub sector_name: String,
    pub systems: Vec<StarSystemExport>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct StarSystemExport {
    pub id: String,
    pub display_name: String,
    pub safe_zone_radius: f32,
    pub stations: Vec<StationExport>,
    pub gates: Vec<JumpGateExport>,
    pub asteroid_fields: Vec<AsteroidFieldExport>,
    pub respawn_points: Vec<RespawnPointExport>,
    pub colliders: Vec<ColliderExport>,
    /// Presentation-only event hooks (VFX/SFX/UI); cannot alter authoritative state.
    #[serde(default)]
    pub presentation_hooks: Vec<PresentationHook>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct StationExport {
    pub node_path: String,
    pub position: [f32; 3],
    pub docking_radius: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct JumpGateExport {
    pub node_path: String,
    pub position: [f32; 3],
    pub trigger_radius: f32,
    pub target_system_id: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AsteroidFieldExport {
    pub node_path: String,
    pub center: [f32; 3],
    pub radius: f32,
    pub density: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RespawnPointExport {
    pub node_path: String,
    pub position: [f32; 3],
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ColliderExport {
    pub node_path: String,
    pub position: [f32; 3],
    pub shape: ColliderShape,
}

/// Supported authoritative collision shapes (primitives + convex hulls).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum ColliderShape {
    Sphere {
        radius: f32,
    },
    Box {
        half_extents: [f32; 3],
    },
    Capsule {
        radius: f32,
        height: f32,
    },
    ConvexHull {
        vertices: Vec<[f32; 3]>,
    },
    /// Explicitly captured during Godot scene export so validation returns an actionable diagnostic.
    Unsupported {
        godot_class: String,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PresentationHook {
    pub event: String,
    pub vfx_resource: String,
    pub sfx_resource: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExportDiagnostic {
    pub node_path: String,
    pub code: &'static str,
    pub message: String,
    pub suggestion: String,
}

impl SectorExport {
    pub fn from_toml(src: &str) -> Result<Self, toml::de::Error> {
        toml::from_str(src)
    }

    pub fn to_toml(&self) -> Result<String, toml::ser::Error> {
        toml::to_string_pretty(self)
    }
}

fn is_finite_vec3(v: [f32; 3]) -> bool {
    v.iter().all(|c| c.is_finite())
}

/// Validate a Godot star-system export and return actionable diagnostics for any
/// unsupported shapes, dangling gates, missing respawn points, or version mismatches.
pub fn validate_sector(sector: &SectorExport) -> Result<(), Vec<ExportDiagnostic>> {
    let mut diags = Vec::new();

    if sector.schema_version != PINNED_SECTOR_SCHEMA_VERSION {
        diags.push(ExportDiagnostic {
            node_path: "/".into(),
            code: "SCHEMA_VERSION_MISMATCH",
            message: format!(
                "sector schema_version {} does not match pinned {}",
                sector.schema_version, PINNED_SECTOR_SCHEMA_VERSION
            ),
            suggestion: format!(
                "Re-export the sector with PopGun Godot plugin {PINNED_PLUGIN_VERSION}."
            ),
        });
    }
    if sector.runtime_version != PINNED_RUNTIME_VERSION {
        diags.push(ExportDiagnostic {
            node_path: "/".into(),
            code: "RUNTIME_VERSION_MISMATCH",
            message: format!(
                "runtime_version '{}' does not match pinned '{}'",
                sector.runtime_version, PINNED_RUNTIME_VERSION
            ),
            suggestion: format!("Pin runtime_version to '{PINNED_RUNTIME_VERSION}'."),
        });
    }
    if sector.systems.is_empty() {
        diags.push(ExportDiagnostic {
            node_path: "/".into(),
            code: "EMPTY_SECTOR",
            message: "sector contains no star systems".into(),
            suggestion: "Add at least one StarSystem root node before exporting.".into(),
        });
    }

    let mut system_ids = BTreeSet::new();
    for sys in &sector.systems {
        if !system_ids.insert(sys.id.as_str()) {
            diags.push(ExportDiagnostic {
                node_path: format!("/{}", sys.id),
                code: "DUPLICATE_SYSTEM_ID",
                message: format!("duplicate star system id '{}'", sys.id),
                suggestion: "Give each StarSystem a unique id.".into(),
            });
        }
    }

    for sys in &sector.systems {
        if sys.respawn_points.is_empty() {
            diags.push(ExportDiagnostic {
                node_path: format!("/{}", sys.id),
                code: "MISSING_RESPAWN_POINT",
                message: format!("system '{}' has no respawn_points", sys.id),
                suggestion: "Place at least one Marker3D in group 'popgun_respawn'.".into(),
            });
        }
        for gate in &sys.gates {
            if !system_ids.contains(gate.target_system_id.as_str()) {
                diags.push(ExportDiagnostic {
                    node_path: gate.node_path.clone(),
                    code: "DANGLING_GATE_TARGET",
                    message: format!(
                        "jump gate targets unknown system '{}'",
                        gate.target_system_id
                    ),
                    suggestion: "Set target_system_id to an exported star system id.".into(),
                });
            }
            if gate.trigger_radius <= 0.0 || !gate.trigger_radius.is_finite() {
                diags.push(ExportDiagnostic {
                    node_path: gate.node_path.clone(),
                    code: "INVALID_GATE_RADIUS",
                    message: "jump gate trigger_radius must be finite and > 0".into(),
                    suggestion: "Set a positive SphereShape3D radius on the jump gate.".into(),
                });
            }
        }
        for col in &sys.colliders {
            if !is_finite_vec3(col.position) {
                diags.push(ExportDiagnostic {
                    node_path: col.node_path.clone(),
                    code: "NON_FINITE_TRANSFORM",
                    message: "collider position contains NaN or Inf".into(),
                    suggestion: "Reset the node's global_position in Godot.".into(),
                });
            }
            match &col.shape {
                ColliderShape::Sphere { radius } if !radius.is_finite() || *radius <= 0.0 => {
                    diags.push(ExportDiagnostic {
                        node_path: col.node_path.clone(),
                        code: "INVALID_COLLIDER_SHAPE",
                        message: "SphereShape3D radius must be finite and > 0".into(),
                        suggestion: "Increase the sphere radius above 0.".into(),
                    });
                }
                ColliderShape::Box { half_extents }
                    if !is_finite_vec3(*half_extents) || half_extents.iter().any(|&e| e <= 0.0) =>
                {
                    diags.push(ExportDiagnostic {
                        node_path: col.node_path.clone(),
                        code: "INVALID_COLLIDER_SHAPE",
                        message: "BoxShape3D half_extents must be finite and > 0".into(),
                        suggestion: "Ensure all box dimensions are positive.".into(),
                    });
                }
                ColliderShape::Capsule { radius, height }
                    if !radius.is_finite()
                        || !height.is_finite()
                        || *radius <= 0.0
                        || *height <= 0.0 =>
                {
                    diags.push(ExportDiagnostic {
                        node_path: col.node_path.clone(),
                        code: "INVALID_COLLIDER_SHAPE",
                        message: "CapsuleShape3D radius and height must be > 0".into(),
                        suggestion: "Set positive radius and height on CapsuleShape3D.".into(),
                    });
                }
                ColliderShape::ConvexHull { vertices }
                    if vertices.len() < 4 || vertices.iter().any(|&v| !is_finite_vec3(v)) =>
                {
                    diags.push(ExportDiagnostic {
                        node_path: col.node_path.clone(),
                        code: "INVALID_CONVEX_HULL",
                        message: "ConvexPolygonShape3D needs at least 4 finite vertices".into(),
                        suggestion: "Regenerate a valid convex hull or use a primitive shape."
                            .into(),
                    });
                }
                ColliderShape::Unsupported { godot_class } => {
                    diags.push(ExportDiagnostic {
                        node_path: col.node_path.clone(),
                        code: "UNSUPPORTED_COLLIDER_SHAPE",
                        message: format!(
                            "collider shape '{godot_class}' is not supported by the authoritative runtime"
                        ),
                        suggestion:
                            "Replace with SphereShape3D, BoxShape3D, CapsuleShape3D, or ConvexPolygonShape3D."
                                .into(),
                    });
                }
                _ => {}
            }
        }
    }

    if diags.is_empty() { Ok(()) } else { Err(diags) }
}

#[cfg(test)]
mod tests {
    use super::*;

    const REFERENCE_SECTOR_TOML: &str = include_str!("../fixtures/sector.toml");

    #[test]
    fn reference_sector_parses_and_validates_with_connected_gates() {
        let sector = SectorExport::from_toml(REFERENCE_SECTOR_TOML).expect("valid reference TOML");
        assert!(
            (3..=5).contains(&sector.systems.len()),
            "reference sector should have 3-5 systems"
        );
        validate_sector(&sector).expect("reference sector must validate cleanly");
    }

    #[test]
    fn unsupported_shape_and_dangling_gate_produce_actionable_diagnostics() {
        let mut sector = SectorExport::from_toml(REFERENCE_SECTOR_TOML).unwrap();
        sector.systems[0].colliders.push(ColliderExport {
            node_path: "/SolPrime/AsteroidMesh/ConcaveCollider".into(),
            position: [0.0, 0.0, 0.0],
            shape: ColliderShape::Unsupported {
                godot_class: "ConcavePolygonShape3D".into(),
            },
        });
        sector.systems[0].gates.push(JumpGateExport {
            node_path: "/SolPrime/BrokenGate".into(),
            position: [100.0, 0.0, 0.0],
            trigger_radius: 25.0,
            target_system_id: "nonexistent-sys".into(),
        });

        let errs = validate_sector(&sector).unwrap_err();
        assert!(errs.iter().any(|d| d.code == "UNSUPPORTED_COLLIDER_SHAPE"));
        assert!(errs.iter().any(|d| d.code == "DANGLING_GATE_TARGET"));
    }
}
