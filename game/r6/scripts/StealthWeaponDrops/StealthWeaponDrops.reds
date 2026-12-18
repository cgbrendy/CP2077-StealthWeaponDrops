// =============================================================================
// Stealth Weapon Drops - core logic and game hooks
// =============================================================================
//
// PROBLEM
//   Vanilla only drops the weapon an NPC is holding when it goes down. An unalerted
//   NPC usually holds nothing, and in testing it didn't have its primary weapon in
//   its inventory either, so there is nothing to loot.
//
//   Two vanilla paths drop a held weapon:
//     - Grapples: the Grappled status effect has the DropHeldItems tag, which calls
//       ScriptedPuppet.DropHeldItems and sets m_droppedWeapons.
//     - Ordinary kills: no script for this was found, so it is probably native code.
//       In testing the weapon ended up on the ground without m_droppedWeapons set.
//
// APPROACH
//   Vanilla equips living NPCs with an AI task (AddWeapon, aiCoreTasks.script):
//     if !HasEquipment(x) && !IsDead() { AddRecordEquipment(x, powerLevel); }
//   It refuses to run on dead NPCs, so about a second after an NPC goes down we
//   call the same two functions ourselves:
//
//     1. Did it drop its weapon? (SWDSystem.DroppedWeapon)        yes -> stop
//     2. Does it have its primary weapon? (HasEquipment)          yes -> stop
//     3. Give it its primary weapon (AddRecordEquipment)
//
//   The game picks the weapon (seeded by the NPC's EntityID, so it is the one the
//   NPC would have drawn) and creates it. We never choose or build an item.
//
// SAFETY CHECKS
//   - DropsWeaponOnDeath = false on the Character record -> do nothing. Vanilla
//     never drops a weapon for that NPC, even in combat.
//   - AddRecordEquipment gives the whole primary set, so we look at the set first
//     and skip the NPC if it holds something that must not be looted, or an
//     iconic the player already owns (SWDSystem.CanGivePrimary).
//
// REFERENCES (github.com/CDPR-Modding-Documentation/Cyberpunk-Scripts)
//   scripts/cyberpunk/ai/Tasks/aiCoreTasks.script   AddWeapon
//   scripts/cyberpunk/puppet/scriptedPuppet.script  HasEquipment, AddRecordEquipment,
//                                                   DropHeldItems, DropItemFromSlot,
//                                                   DropWeaponFromSlot
//   scripts/core/systems/transactionSystem.script   CalculateEquipmentItems
//   scripts/cyberpunk/NPC/NPCPuppet.script          OnIncapacitated
//
// Related files: SWDConfig.reds (settings), SWDLog.reds (diagnostic log).
// =============================================================================
module StealthWeaponDrops

// What the NPC held the instant it went down, taken before vanilla's
// OnIncapacitated runs, so we can later ask whether it ended up on the ground.
public class SWDSnapshot {
  public let rightItem: wref<ItemObject>;
  public let leftItem: wref<ItemObject>;
  // Relaxed / Alerted / Combat ... Only used in the log.
  public let highLevelState: gamedataNPCHighLevelState;

  public static func Take(npc: ref<NPCPuppet>) -> ref<SWDSnapshot> {
    let s = new SWDSnapshot();
    let ts = GameInstance.GetTransactionSystem(npc.GetGame());
    s.rightItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponRight");
    s.leftItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponLeft");
    s.highLevelState = npc.GetHighLevelStateFromBlackboard();
    return s;
  }

  // True if either held item has become a pickup on the ground.
  public func HeldItemWasDropped() -> Bool {
    return (IsDefined(this.rightItem) && IsDefined(this.rightItem.GetConnectedItemDrop()))
      || (IsDefined(this.leftItem) && IsDefined(this.leftItem.GetConnectedItemDrop()));
  }
}

// Runs SWDSystem.Resolve after the delay. The NPC is held weakly: if the body
// despawned in the meantime, nothing happens.
public class SWDResolveCallback extends DelayCallback {
  public let npc: wref<NPCPuppet>;
  public let snap: ref<SWDSnapshot>;

  public func Call() -> Void {
    if IsDefined(this.npc) {
      SWDSystem.Resolve(this.npc, this.snap);
    }
  }
}

// Decision logic. All static: state lives on the NPC (@addField below) and in the
// snapshot. Nothing is global and nothing is written to the save.
public abstract class SWDSystem {

  // Runs Resolve after SWD.Config.resolveDelay seconds, so vanilla's own drop and
  // loot generation happen first.
  public static func Schedule(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let cb = new SWDResolveCallback();
    cb.npc = npc;
    cb.snap = snap;
    GameInstance.GetDelaySystem(npc.GetGame()).DelayCallback(cb, SWDConfig.ResolveDelay(), false);
  }

  // Items that must never end up in loot: quest items, grenades, fists and arm
  // cyberware (Gorilla Arms, Mantis Blades, Monowire, Projectile Launch System).
  public static func IsForbidden(rec: wref<Item_Record>) -> Bool {
    let tags = rec.Tags();
    if ArrayContains(tags, n"Quest") || ArrayContains(tags, n"UnequipBlocked")
      || ArrayContains(tags, n"Grenade") || ArrayContains(tags, n"Cyberware") {
      return true;
    }
    if !IsDefined(rec.ItemType()) { return false; }
    let t = rec.ItemType().Type();
    return Equals(t, gamedataItemType.Wea_Fists) || Equals(t, gamedataItemType.Cyb_StrongArms)
      || Equals(t, gamedataItemType.Cyb_MantisBlades) || Equals(t, gamedataItemType.Cyb_NanoWires)
      || Equals(t, gamedataItemType.Cyb_Launcher);
  }

  // A weapon the player can see and loot. A valid DropObject is vanilla's own rule
  // for whether a held item drops (ScriptedPuppet.DropHeldItems).
  public static func IsLootableWeapon(rec: wref<Item_Record>) -> Bool {
    return IsDefined(rec)
      && IsDefined(rec.ItemCategory()) && Equals(rec.ItemCategory().Type(), gamedataItemCategory.Weapon)
      && IsNameValid(rec.DropObject())
      && !ArrayContains(rec.Tags(), n"HideInUI")
      && !SWDSystem.IsForbidden(rec);
  }

  // Did this NPC drop or lose its weapon? `why` is for the log.
  public static func DroppedWeapon(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>, out why: String) -> Bool {
    if npc.SWD_DroppedWeapons() { why = "vanilla DropHeldItems, e.g. a grapple"; return true; }
    if snap.HeldItemWasDropped() { why = "the weapon it was holding is on the ground"; return true; }
    if npc.m_swdLostWeapon { why = "lost its weapon before going down"; return true; }
    return false;
  }

  // Is the NPC's whole primary set safe to give? It needs at least one lootable
  // weapon, nothing forbidden, and no iconic the player already owns.
  // Hidden items are allowed: dual wielders carry a hidden left-hand copy of their
  // gun next to the normal one. `names` lists the set for the log.
  public static func CanGivePrimary(npc: ref<NPCPuppet>, out names: String, out why: String) -> Bool {
    let items: array<wref<NPCEquipmentItem_Record>>;
    let ts = GameInstance.GetTransactionSystem(npc.GetGame());
    let player = GetPlayer(npc.GetGame());
    let lootable = false;
    AIActionTransactionSystem.CalculateEquipmentItems(npc, npc.GetRecord().PrimaryEquipment(), items, -1);
    for entry in items {
      let rec = entry.Item();
      if IsDefined(rec) {
        let name = SWDLog.Rec(rec.GetID());
        names += (StrLen(names) > 0 ? ", " : "") + name;
        if SWDSystem.IsForbidden(rec) {
          why = name + " must not be looted";
          return false;
        }
        if ArrayContains(rec.Tags(), n"IconicWeapon") && IsDefined(player) && ts.HasItem(player, ItemID.CreateQuery(rec.GetID())) {
          why = "player already owns iconic " + name;
          return false;
        }
        if SWDSystem.IsLootableWeapon(rec) { lootable = true; }
      }
    }
    if !lootable { why = "no lootable primary weapon"; }
    return lootable;
  }

  // Runs once per downed NPC. Logs one block: header, hands, decision.
  public static func Resolve(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let rec = npc.GetRecord();
    if !IsDefined(rec) { return; }
    let recID = npc.GetRecordID();
    let isDead = npc.IsDead();   // false = knocked out

    SWDLog.D("==== NPC down: " + SWDLog.Rec(recID)
      + " | " + (isDead ? "KILLED" : "NON-LETHAL")
      + " | stateAtDown=" + SWDLog.State(snap.highLevelState)
      + " | DropsWeaponOnDeath=" + ToString(rec.DropsWeaponOnDeath()));
    SWDLog.D("  hands at down: R=" + SWDLog.Item(snap.rightItem) + " L=" + SWDLog.Item(snap.leftItem));

    if !SWDConfig.Enabled() { SWDLog.D("  DECISION: skip (mod disabled)"); return; }
    if !isDead && !SWDConfig.IncludeNonLethal() { SWDLog.D("  DECISION: skip (non-lethal disabled)"); return; }
    if SWDConfig.IsDenied(recID) { SWDLog.D("  DECISION: skip (on deny list)"); return; }
    if !rec.DropsWeaponOnDeath() { SWDLog.D("  DECISION: skip (DropsWeaponOnDeath=false)"); return; }

    let why: String;
    if SWDSystem.DroppedWeapon(npc, snap, why) {
      SWDLog.D("  DECISION: skip (dropped: " + why + ")");
      return;
    }

    let names: String;
    if !SWDSystem.CanGivePrimary(npc, names, why) {
      SWDLog.D("  DECISION: skip (" + why + ")");
      return;
    }
    if npc.HasEquipment(EquipmentPriority.Primary) {
      SWDLog.D("  DECISION: skip (already has " + names + ")");
      return;
    }

    // Pass the NPC's PowerLevel, as vanilla's AddWeapon task does. It decides which
    // level-gated weapons can be picked; leaving it out would mean level 0.
    let power = GameInstance.GetStatsSystem(npc.GetGame()).GetStatValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatType.PowerLevel);
    npc.AddRecordEquipment(EquipmentPriority.Primary, Cast<Int32>(power));
    // Refresh the body's loot highlight for the new item.
    ScriptedPuppet.EvaluateLootQuality(npc);
    SWDLog.D("  DECISION: " + (npc.HasEquipment(EquipmentPriority.Primary) ? "gave " : "FAILED to give ") + names);
  }
}

// =============================================================================
// Hooks into game classes
// =============================================================================

// Set once a resolve is scheduled, so we never act twice on the same NPC.
@addField(NPCPuppet)
public let m_swdQueued: Bool;

// Set when the NPC loses its weapon before going down (broken or dropped).
@addField(ScriptedPuppet)
public let m_swdLostWeapon: Bool;

// Accessor for the private flag vanilla sets when DropHeldItems (grapples) dropped
// a weapon. Ordinary kills don't set it; SWDSnapshot.HeldItemWasDropped covers those.
@addMethod(ScriptedPuppet)
public func SWD_DroppedWeapons() -> Bool {
  return this.m_droppedWeapons;
}

// Marks `obj` as having lost its weapon if `slot` holds a lootable one. Call it
// before the vanilla drop function, while the item is still in the slot.
public func SWD_MarkLostWeapon(obj: wref<GameObject>, slot: TweakDBID) -> Void {
  let puppet = obj as ScriptedPuppet;
  if !IsDefined(puppet) { return; }
  let item = GameInstance.GetTransactionSystem(puppet.GetGame()).GetItemInSlot(puppet, slot);
  if IsDefined(item) && SWDSystem.IsLootableWeapon(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item.GetItemID()))) {
    puppet.m_swdLostWeapon = true;
  }
}

// The two vanilla functions that take a weapon out of a living NPC's hand. We only
// record the loss; vanilla behaviour is unchanged.
@wrapMethod(ScriptedPuppet)
public static func DropItemFromSlot(obj: wref<GameObject>, slot: TweakDBID) -> Void {
  SWD_MarkLostWeapon(obj, slot);
  wrappedMethod(obj, slot);
}

@wrapMethod(ScriptedPuppet)
public static func DropWeaponFromSlot(obj: wref<GameObject>, slot: TweakDBID) -> Void {
  SWD_MarkLostWeapon(obj, slot);
  wrappedMethod(obj, slot);
}

// Entry point: an NPC was killed or knocked out. IsIncapacitated() is still false
// on the first call because vanilla sets it inside this function. Only humans and
// androids that aren't crowd NPCs are tracked.
@wrapMethod(NPCPuppet)
protected func OnIncapacitated() -> Void {
  let track = !this.IsIncapacitated() && !this.m_swdQueued && !this.IsCrowd()
    && (Equals(this.GetNPCType(), gamedataNPCType.Human) || Equals(this.GetNPCType(), gamedataNPCType.Android));
  let snap: ref<SWDSnapshot>;
  if track {
    snap = SWDSnapshot.Take(this);
  }
  wrappedMethod();
  if track {
    this.m_swdQueued = true;
    SWDSystem.Schedule(this, snap);
  }
}
