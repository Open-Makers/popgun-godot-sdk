//! Client-side survival voxel world cache, inventory, and reliable action queue.

use std::collections::{BTreeMap, BTreeSet, VecDeque};

use rules_survival::SurvivalAction;
use rules_survival::chunks::{ChunkCoord, ChunkWorld, WorldMsg, world_to_chunk};

const MAX_PENDING_ACTIONS: usize = 64;

/// Replicated Caribbean island weather, wind, shelter, day/night cycle, and Second Nassau state.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct IslandStateSnapshot {
    pub weather: u8,
    pub wind_pct: u8,
    pub settlement_tier: u8,
    pub ships_anchored: u8,
    pub harbor_pts: u16,
    pub shipyard_pts: u16,
    pub town_pts: u16,
    pub sheltered: bool,
    pub time_permille: u16,
    pub debris_seq: u8,
}

/// Latest authoritative contents of the chest this client has open.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ChestView {
    pub pos: (i32, i32, i32),
    pub rev: u32,
    pub items: BTreeMap<u8, u32>,
}

/// Holds the client's replicated voxel chunks, authoritative inventory, and
/// action resend queue (resent on unreliable inputs until `WorldMsg::ActionAck`).
#[derive(Debug)]
pub struct SurvivalClientState {
    world: ChunkWorld,
    dirty_chunks: BTreeSet<ChunkCoord>,
    inventory: BTreeMap<u8, u32>,
    island_state: IslandStateSnapshot,
    pending_actions: VecDeque<(u16, SurvivalAction)>,
    next_action_seq: u16,
    /// Block and tool currently held with LMB; swung with a fresh seq on every send.
    held_break: Option<(i32, i32, i32, u8)>,
    /// Chest (position, ticket) the player asked to open; syncs and closes of any other
    /// request are stale and ignored.
    chest_target: Option<((i32, i32, i32), u16)>,
    next_chest_ticket: u16,
    chest: Option<ChestView>,
    /// Chests any player currently has open (lid state only), for visual animation.
    open_lids: BTreeSet<(i32, i32, i32)>,
    /// Id of the current hold; incremented per new press so the server never merges two holds.
    hold_id: u16,
}

impl Default for SurvivalClientState {
    fn default() -> Self {
        Self::new()
    }
}

impl SurvivalClientState {
    pub fn new() -> Self {
        Self {
            world: ChunkWorld::empty(0),
            dirty_chunks: BTreeSet::new(),
            inventory: BTreeMap::new(),
            island_state: IslandStateSnapshot::default(),
            pending_actions: VecDeque::new(),
            next_action_seq: 1,
            held_break: None,
            chest_target: None,
            next_chest_ticket: 0,
            chest: None,
            open_lids: BTreeSet::new(),
            hold_id: 0,
        }
    }

    pub fn reset(&mut self) {
        self.world = ChunkWorld::empty(0);
        self.dirty_chunks.clear();
        self.inventory.clear();
        self.island_state = IslandStateSnapshot::default();
        self.pending_actions.clear();
        self.next_action_seq = 1;
        self.held_break = None;
        self.chest_target = None;
        self.chest = None;
        self.open_lids.clear();
    }

    /// Requests opening the chest at `pos`; its contents arrive via `ChestSync`.
    pub fn open_chest(&mut self, pos: (i32, i32, i32)) -> bool {
        let ticket = self.next_chest_ticket.wrapping_add(1);
        let queued = self.queue_action(SurvivalAction::OpenChest {
            wx: pos.0,
            wy: pos.1,
            wz: pos.2,
            ticket,
        });
        if queued {
            self.next_chest_ticket = ticket;
            self.chest_target = Some((pos, ticket));
        }
        queued
    }

    /// Closes the chest view at once and tells the server (idempotent, nothing is looted).
    pub fn close_chest(&mut self) -> bool {
        self.chest_target = None;
        self.chest = None;
        self.queue_action(SurvivalAction::CloseChest)
    }

    /// Queues a transfer against the open chest using the revision the player is looking at.
    pub fn chest_transfer(&mut self, item: u8, qty: u32, to_chest: bool) -> bool {
        let Some(view) = &self.chest else {
            return false;
        };
        let (wx, wy, wz) = view.pos;
        let rev = view.rev;
        qty > 0
            && self.queue_action(SurvivalAction::ChestTransfer {
                wx,
                wy,
                wz,
                item,
                qty,
                to_chest,
                rev,
            })
    }

    pub fn chest(&self) -> Option<&ChestView> {
        self.chest.as_ref()
    }

    /// Positions of chests currently open by anyone nearby.
    pub fn open_chest_positions(&self) -> impl Iterator<Item = (i32, i32, i32)> + '_ {
        self.open_lids.iter().copied()
    }

    /// Sets or clears (`None`) the held break target. Releasing is immediate: nothing further is
    /// sent, so the server drops the progress after its jitter window.
    pub fn set_held_break(&mut self, target: Option<(i32, i32, i32, u8)>) {
        if target.is_some() && target != self.held_break {
            self.hold_id = self.hold_id.wrapping_add(1).max(1);
        }
        self.held_break = target;
    }

    fn alloc_seq(&mut self) -> u16 {
        let seq = self.next_action_seq;
        self.next_action_seq = self.next_action_seq.wrapping_add(1);
        if self.next_action_seq == 0 {
            self.next_action_seq = 1;
        }
        seq
    }

    /// Queues a player survival action (place/break/craft) for reliable delivery via `ActionAck`.
    /// Returns `false` if the pending queue is full or the action is `None` or `BreakBlock`
    /// (swings are never acked; use `set_held_break`).
    pub fn queue_action(&mut self, action: SurvivalAction) -> bool {
        if matches!(
            action,
            SurvivalAction::None | SurvivalAction::BreakBlock { .. }
        ) || self.pending_actions.len() >= MAX_PENDING_ACTIONS
        {
            return false;
        }
        let seq = self.alloc_seq();
        self.pending_actions.push_back((seq, action));
        true
    }

    /// Returns the head pending action to attach to the next unreliable `SurvivalInput`.
    /// The same `(seq, action)` is resent until the server acknowledges `seq`. With nothing
    /// pending, a held break yields one swing with a fresh, never-acked seq per call.
    pub fn current_action(&mut self) -> (u16, SurvivalAction) {
        if let Some(front) = self.pending_actions.front() {
            return *front;
        }
        match self.held_break {
            Some((wx, wy, wz, tool)) => (
                self.alloc_seq(),
                SurvivalAction::BreakBlock {
                    wx,
                    wy,
                    wz,
                    tool,
                    hold: self.hold_id,
                },
            ),
            None => (0, SurvivalAction::None),
        }
    }

    pub fn pending_action_count(&self) -> usize {
        self.pending_actions.len()
    }

    /// Decodes and applies one `Control::RulesData` payload emitted by `rules-survival`.
    pub fn apply_rules_data(&mut self, payload: &[u8]) -> Result<(), String> {
        let msg = WorldMsg::decode(payload).map_err(|e| e.to_string())?;
        match msg {
            WorldMsg::InventorySync { items } => {
                self.inventory.clear();
                for (item_id, qty) in items {
                    if qty > 0 {
                        self.inventory.insert(item_id, qty);
                    }
                }
            }
            WorldMsg::ChestSync {
                pos,
                rev,
                ticket,
                items,
            } => {
                if self.chest_target == Some((pos, ticket)) {
                    self.chest = Some(ChestView {
                        pos,
                        rev,
                        items: items.into_iter().filter(|&(_, q)| q > 0).collect(),
                    });
                }
            }
            WorldMsg::ChestClosed { ticket } => {
                if self.chest_target.is_some_and(|(_, t)| t == ticket) {
                    self.chest_target = None;
                    self.chest = None;
                }
            }
            WorldMsg::ChestLid { pos, open } => {
                if open {
                    self.open_lids.insert(pos);
                } else {
                    self.open_lids.remove(&pos);
                }
            }
            WorldMsg::ActionAck { seq } => {
                if let Some(pos) = self.pending_actions.iter().position(|(s, _)| *s == seq) {
                    self.pending_actions.drain(..=pos);
                }
            }
            WorldMsg::IslandState {
                weather,
                wind_pct,
                settlement_tier,
                ships_anchored,
                harbor_pts,
                shipyard_pts,
                town_pts,
                sheltered,
                time_permille,
                debris_seq,
            } => {
                self.island_state = IslandStateSnapshot {
                    weather,
                    wind_pct,
                    settlement_tier,
                    ships_anchored,
                    harbor_pts,
                    shipyard_pts,
                    town_pts,
                    sheltered,
                    time_permille,
                    debris_seq,
                };
            }
            other => {
                let is_snapshot = matches!(other, WorldMsg::ChunkSnapshot { .. });
                if let Some(coord) = self.world.apply_msg(other).map_err(|e| e.to_string())? {
                    // A fresh snapshot is followed by the lids still open in it.
                    if is_snapshot {
                        self.open_lids
                            .retain(|p| world_to_chunk(p.0, p.1, p.2).map(|c| c.0) != Some(coord));
                    }
                    self.dirty_chunks.insert(coord);
                }
            }
        }
        Ok(())
    }

    pub fn get_block(&self, x: i32, y: i32, z: i32) -> u8 {
        self.world.get_block(x, y, z).0
    }

    pub fn get_chunk_blocks(&self, cx: i32, cz: i32) -> Option<&[u8]> {
        self.world.chunk_blocks(ChunkCoord { cx, cz })
    }

    pub fn take_dirty_chunks(&mut self) -> Vec<ChunkCoord> {
        std::mem::take(&mut self.dirty_chunks).into_iter().collect()
    }

    pub fn inventory(&self) -> &BTreeMap<u8, u32> {
        &self.inventory
    }

    pub fn island_state(&self) -> IslandStateSnapshot {
        self.island_state
    }
}

#[cfg(test)]
mod tests {
    use rules_survival::chunks::{BlockId, CHUNK_VOLUME};

    use super::*;

    #[test]
    fn action_queue_resends_until_ack_and_advances() {
        let mut st = SurvivalClientState::new();
        assert_eq!(st.current_action(), (0, SurvivalAction::None));

        assert!(!st.queue_action(SurvivalAction::BreakBlock {
            wx: 1,
            wy: 15,
            wz: 2,
            tool: 0,
            hold: 1,
        }));
        assert!(st.queue_action(SurvivalAction::PlaceBlock {
            wx: 1,
            wy: 15,
            wz: 2,
            block: 3,
        }));
        assert!(st.queue_action(SurvivalAction::Craft { recipe_id: 2 }));
        assert_eq!(st.pending_action_count(), 2);

        // Resends seq=1 until acked.
        assert_eq!(
            st.current_action(),
            (
                1,
                SurvivalAction::PlaceBlock {
                    wx: 1,
                    wy: 15,
                    wz: 2,
                    block: 3,
                }
            )
        );
        assert_eq!(
            st.current_action(),
            (
                1,
                SurvivalAction::PlaceBlock {
                    wx: 1,
                    wy: 15,
                    wz: 2,
                    block: 3,
                }
            )
        );

        let ack1 = WorldMsg::ActionAck { seq: 1 }.encode();
        st.apply_rules_data(&ack1).expect("apply ack1");
        assert_eq!(
            st.current_action(),
            (2, SurvivalAction::Craft { recipe_id: 2 })
        );

        let ack2 = WorldMsg::ActionAck { seq: 2 }.encode();
        st.apply_rules_data(&ack2).expect("apply ack2");
        assert_eq!(st.current_action(), (0, SurvivalAction::None));
        assert_eq!(st.pending_action_count(), 0);
    }

    #[test]
    fn chest_view_follows_target_rev_and_close() {
        let mut st = SurvivalClientState::new();
        let sync = |pos, rev| {
            WorldMsg::ChestSync {
                pos,
                rev,
                ticket: 1,
                items: vec![(3, 2), (4, 0)],
            }
            .encode()
        };
        assert!(!st.chest_transfer(3, 1, false), "no chest open yet");
        assert!(st.open_chest((1, 2, 3)));
        st.apply_rules_data(&sync((9, 9, 9), 5)).expect("stale pos");
        assert!(st.chest().is_none());
        st.apply_rules_data(&sync((1, 2, 3), 5)).expect("sync");
        assert_eq!(st.chest().map(|c| (c.rev, c.items.len())), Some((5, 1)));

        st.apply_rules_data(&WorldMsg::ActionAck { seq: 1 }.encode())
            .expect("ack");
        assert!(st.chest_transfer(3, 1, false));
        assert_eq!(
            st.current_action().1,
            SurvivalAction::ChestTransfer {
                wx: 1,
                wy: 2,
                wz: 3,
                item: 3,
                qty: 1,
                to_chest: false,
                rev: 5,
            }
        );
        assert!(st.close_chest());
        assert!(st.chest().is_none());
        st.apply_rules_data(&sync((1, 2, 3), 6)).expect("late sync");
        assert!(st.chest().is_none(), "late sync after close is ignored");
    }

    #[test]
    fn late_close_of_an_older_session_keeps_the_reopened_chest() {
        let mut st = SurvivalClientState::new();
        assert!(st.open_chest((1, 2, 3))); // ticket 1
        assert!(st.close_chest());
        assert!(st.open_chest((1, 2, 3))); // ticket 2
        let closed = |ticket| WorldMsg::ChestClosed { ticket }.encode();
        let sync = |ticket| {
            WorldMsg::ChestSync {
                pos: (1, 2, 3),
                rev: 0,
                ticket,
                items: vec![],
            }
            .encode()
        };
        st.apply_rules_data(&closed(1)).expect("old close");
        st.apply_rules_data(&sync(1)).expect("old sync");
        assert!(st.chest().is_none());
        st.apply_rules_data(&sync(2)).expect("new sync");
        assert!(st.chest().is_some());
        st.apply_rules_data(&closed(1)).expect("stale close");
        assert!(st.chest().is_some());
        st.apply_rules_data(&closed(2)).expect("server close");
        assert!(st.chest().is_none());
    }

    #[test]
    fn lid_state_tracks_two_viewers_and_resets() {
        let mut st = SurvivalClientState::new();
        let lid = |pos, open| WorldMsg::ChestLid { pos, open }.encode();
        st.apply_rules_data(&lid((1, 2, 3), true)).expect("open");
        st.apply_rules_data(&lid((9, 2, 3), true)).expect("open b");
        assert_eq!(st.open_chest_positions().count(), 2);
        st.apply_rules_data(&lid((1, 2, 3), false)).expect("close");
        assert_eq!(st.open_chest_positions().collect::<Vec<_>>(), [(9, 2, 3)]);
        st.reset();
        assert_eq!(st.open_chest_positions().count(), 0);
    }

    #[test]
    fn held_break_sends_fresh_seq_only_without_pending_and_stops_on_release() {
        let mut st = SurvivalClientState::new();
        st.set_held_break(Some((1, 2, 3, 105)));
        let swing = SurvivalAction::BreakBlock {
            wx: 1,
            wy: 2,
            wz: 3,
            tool: 105,
            hold: 1,
        };
        assert_eq!(st.current_action(), (1, swing));
        assert_eq!(st.current_action(), (2, swing));

        assert!(st.queue_action(SurvivalAction::Craft { recipe_id: 2 }));
        let craft = (3, SurvivalAction::Craft { recipe_id: 2 });
        assert_eq!(st.current_action(), craft);
        assert_eq!(st.current_action(), craft);

        st.apply_rules_data(&WorldMsg::ActionAck { seq: 3 }.encode())
            .expect("ack");
        assert_eq!(st.current_action(), (4, swing));
        st.set_held_break(Some((1, 2, 3, 105)));
        assert_eq!(st.current_action(), (5, swing));
        st.set_held_break(None);
        assert_eq!(st.current_action(), (0, SurvivalAction::None));
        // Re-press of the same target without any send in between is a new hold.
        st.set_held_break(Some((1, 2, 3, 105)));
        let (_, SurvivalAction::BreakBlock { hold, .. }) = st.current_action() else {
            panic!("expected swing");
        };
        assert_eq!(hold, 2);
    }

    #[test]
    fn snapshot_delta_and_inventory_sync_update_state() {
        let mut st = SurvivalClientState::new();
        let coord = ChunkCoord { cx: 0, cz: 0 };
        let snap = WorldMsg::ChunkSnapshot {
            coord,
            revision: 0,
            rle_blocks: rules_survival::chunks::encode_rle(&vec![BlockId::DIRT.0; CHUNK_VOLUME]),
        };
        st.apply_rules_data(&snap.encode()).expect("apply snapshot");

        assert_eq!(st.take_dirty_chunks(), vec![coord]);
        assert!(st.take_dirty_chunks().is_empty());
        assert_eq!(
            st.get_chunk_blocks(0, 0).map(<[u8]>::len),
            Some(CHUNK_VOLUME)
        );

        let delta = WorldMsg::BlockDelta {
            wx: 3,
            wy: 25,
            wz: 4,
            block: BlockId::PLANKS.0,
            revision: 1,
        };
        st.apply_rules_data(&delta.encode()).expect("apply delta");
        assert_eq!(st.get_block(3, 25, 4), BlockId::PLANKS.0);
        assert_eq!(st.take_dirty_chunks(), vec![coord]);

        let inv = WorldMsg::InventorySync {
            items: vec![(BlockId::WOOD.0, 5), (BlockId::STONE.0, 2)],
        };
        st.apply_rules_data(&inv.encode()).expect("apply inv");
        assert_eq!(st.inventory().get(&BlockId::WOOD.0), Some(&5));
        assert_eq!(st.inventory().get(&BlockId::STONE.0), Some(&2));

        let island = WorldMsg::IslandState {
            weather: 2,
            wind_pct: 95,
            settlement_tier: 3,
            ships_anchored: 2,
            harbor_pts: 12,
            shipyard_pts: 6,
            town_pts: 16,
            sheltered: true,
            time_permille: 790,
            debris_seq: 4,
        };
        st.apply_rules_data(&island.encode())
            .expect("apply island_state");
        assert_eq!(
            st.island_state(),
            IslandStateSnapshot {
                weather: 2,
                wind_pct: 95,
                settlement_tier: 3,
                ships_anchored: 2,
                harbor_pts: 12,
                shipyard_pts: 6,
                town_pts: 16,
                sheltered: true,
                time_permille: 790,
                debris_seq: 4,
            }
        );
    }
}
