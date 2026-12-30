// =============================================================================
// Stealth Weapon Drops - core logic and game hooks
// =============================================================================
//
// PROBLEM
//   Vanilla only drops the weapon an NPC is holding when it goes down. An unalerted
//   NPC usually holds nothing: it either has no weapon yet, or has put it away. When
//   the NPC goes down, vanilla builds the body's loot and deletes any weapon it had
//   put away, so there is nothing to loot.
//
//   Two vanilla paths drop a held weapon:
//     - Grapples: the Grappled status effect has the DropHeldItems tag, which calls
//       ScriptedPuppet.DropHeldItems and sets m_droppedWeapons.
//     - Ordinary takedowns: native code, called from OnIncapacitated.
//
// APPROACH
//   Listeners only: no timers and no polling. Everything happens inside vanilla's
//   OnIncapacitated, which runs when an NPC is killed or knocked out:
//
//     Before vanilla's code (SWDSnapshot.Take): was the NPC unalerted, was it holding
//     a weapon, and had it already lost one?
//     Vanilla's code runs. It drops a held weapon and builds the body's loot. In
//     testing the loot was complete by the time it returned.
//     After vanilla's code (SWDSystem.Resolve):
//       1. Not unalerted                                         -> stop
//       2. Dropped or lost its weapon                            -> stop
//       3. Body already has its primary weapon (HasEquipment)    -> stop
//       4. Give it its primary weapon (AddRecordEquipment)
//       5. Roll the weapon's rarity (RetroRescaleNonIconicWeapons)
//
//   Steps 3 and 4 are what vanilla's AddWeapon AI task does for living NPCs. The game
//   picks the weapon (seeded by the NPC's EntityID, so it is the one the NPC would
//   have drawn) and creates it. We never choose or build an item.
//
//   Step 5 is needed because a weapon created this way has no LootLevel, so it turns
//   Common when the player picks it up. RetroRescaleNonIconicWeapons is the game's own
//   fix for such weapons: a random share of the player's level, then a rarity roll.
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
//   scripts/cyberpunk/player/player.script          RetroRescaleNonIconicWeapons
//   scripts/core/systems/transactionSystem.script   CalculateEquipmentItems
//   scripts/cyberpunk/NPC/NPCPuppet.script          OnIncapacitated
//
// Related files: SWDConfig.reds (settings), SWDLog.reds (diagnostic log).
// =============================================================================
module StealthWeaponDrops

// What we need to know about an NPC from before vanilla's OnIncapacitated runs, because
// that function drops or deletes its weapons.
public class SWDSnapshot {
  public let rightItem: wref<ItemObject>;
  public let leftItem: wref<ItemObject>;
  // Relaxed / Alerted / Combat ... Relaxed means unalerted.
  public let highLevelState: gamedataNPCHighLevelState;
  // Holding a lootable weapon. Vanilla drops it.
  public let holdingWeapon: Bool;
  // Held a weapon earlier that is no longer in its inventory, so it was dropped. A
  // weapon that was only put away is still in the inventory at this point.
  public let heldWeaponGone: Bool;

  public static func Take(npc: ref<NPCPuppet>) -> ref<SWDSnapshot> {
    let s = new SWDSnapshot();
    let ts = GameInstance.GetTransactionSystem(npc.GetGame());
    s.rightItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponRight");
    s.leftItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponLeft");
    s.highLevelState = npc.GetHighLevelStateFromBlackboard();
    s.holdingWeapon = SWDSystem.IsLootableItem(s.rightItem) || SWDSystem.IsLootableItem(s.leftItem);
    s.heldWeaponGone = ItemID.IsValid(npc.m_swdHeldWeapon) && !ts.HasItem(npc, npc.m_swdHeldWeapon);
    return s;
  }
}

// Decision logic. All static: state lives on the NPC (@addField below) and in the
// snapshot. Nothing is global. A weapon's rarity is saved with it, as in vanilla.
public abstract class SWDSystem {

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

  // The same check for an item in an NPC's hand. False for an empty hand.
  public static func IsLootableItem(item: wref<ItemObject>) -> Bool {
    return IsDefined(item)
      && SWDSystem.IsLootableWeapon(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item.GetItemID())));
  }

  // Did this NPC drop or lose its weapon? `why` is for the log.
  public static func DroppedWeapon(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>, out why: String) -> Bool {
    if npc.SWD_DroppedWeapons() { why = "vanilla DropHeldItems, e.g. a grapple"; return true; }
    if snap.holdingWeapon { why = "was holding a weapon, which vanilla drops"; return true; }
    if npc.m_swdLostWeapon { why = "lost its weapon before going down"; return true; }
    if snap.heldWeaponGone { why = "dropped the weapon it held earlier"; return true; }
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

  // Rolls the rarity of the weapon(s) we just gave, using the function vanilla uses for
  // weapons without a LootLevel. Like vanilla's own loop (PlayerPuppet.
  // OnRescaleNonIconicWeaponsEvent), it is called for every non-iconic weapon. The
  // function itself skips those that already have a level, such as random loot.
  public static func RollRarity(npc: ref<NPCPuppet>) -> Void {
    let items: array<wref<gameItemData>>;
    let player = GetPlayer(npc.GetGame());
    if !IsDefined(player) { return; }
    GameInstance.GetTransactionSystem(npc.GetGame()).GetItemList(npc, items);
    for data in items {
      if IsDefined(data) && !RPGManager.IsItemIconic(data) && RPGManager.IsItemWeapon(data.GetID()) {
        player.RetroRescaleNonIconicWeapons(data);
      }
    }
  }

  // Runs once per downed NPC, right after vanilla's takedown code.
  public static func Resolve(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let rec = npc.GetRecord();
    if !IsDefined(rec) { return; }
    let recID = npc.GetRecordID();
    let isDead = npc.IsDead();   // false = knocked out

    if !SWDConfig.Enabled() { SWDLog.D("  DECISION: skip (mod disabled)"); return; }
    if !isDead && !SWDConfig.IncludeNonLethal() { SWDLog.D("  DECISION: skip (non-lethal disabled)"); return; }
    if SWDConfig.IsDenied(recID) { SWDLog.D("  DECISION: skip (on deny list)"); return; }
    if !rec.DropsWeaponOnDeath() { SWDLog.D("  DECISION: skip (DropsWeaponOnDeath=false)"); return; }

    if NotEquals(snap.highLevelState, gamedataNPCHighLevelState.Relaxed) {
      SWDLog.D("  DECISION: skip (not unalerted: " + SWDLog.State(snap.highLevelState) + ")");
      return;
    }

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
    SWDSystem.RollRarity(npc);
    // Refresh the body's loot highlight for the new item.
    ScriptedPuppet.EvaluateLootQuality(npc);
    SWDLog.D("  DECISION: " + (npc.HasEquipment(EquipmentPriority.Primary) ? "gave " : "FAILED to give ") + names);
    SWDLog.Contents(npc, "body after mod", true);
  }
}

// =============================================================================
// Hooks into game classes
// =============================================================================

// Set when an NPC goes down, so we never act twice on the same one.
@addField(NPCPuppet)
public let m_swdHandled: Bool;

// Set when the NPC loses its weapon before going down (broken or dropped).
@addField(ScriptedPuppet)
public let m_swdLostWeapon: Bool;

// The last lootable weapon this NPC held in either hand.
@addField(NPCPuppet)
public let m_swdHeldWeapon: ItemID;

// Accessor for the private flag vanilla sets when DropHeldItems (grapples) dropped
// a weapon. Ordinary kills don't set it; SWDSnapshot.holdingWeapon covers those.
@addMethod(ScriptedPuppet)
public func SWD_DroppedWeapons() -> Bool {
  return this.m_droppedWeapons;
}

// Marks `obj` as having lost its weapon if `slot` holds a lootable one. Call it
// before the vanilla drop function, while the item is still in the slot.
public func SWD_MarkLostWeapon(obj: wref<GameObject>, slot: TweakDBID) -> Void {
  let puppet = obj as ScriptedPuppet;
  if !IsDefined(puppet) { return; }
  if SWDSystem.IsLootableItem(GameInstance.GetTransactionSystem(puppet.GetGame()).GetItemInSlot(puppet, slot)) {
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

// Remembers the weapon an NPC draws or spawns with. Vanilla behaviour is unchanged.
@wrapMethod(NPCPuppet)
protected cb func OnItemAddedToSlot(evt: ref<ItemAddedToSlot>) -> Bool {
  let slot = evt.GetSlotID();
  if (slot == t"AttachmentSlots.WeaponRight" || slot == t"AttachmentSlots.WeaponLeft")
    && SWDSystem.IsLootableWeapon(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(evt.GetItemID()))) {
    this.m_swdHeldWeapon = evt.GetItemID();
  }
  return wrappedMethod(evt);
}

// Entry point: an NPC was killed or knocked out. IsIncapacitated() is still false on
// the first call because vanilla sets it inside this function; for bodies loaded from a
// save it is already true. Only humans and androids that aren't crowd NPCs are tracked,
// and corpses that were placed in the world are ignored.
@wrapMethod(NPCPuppet)
protected func OnIncapacitated() -> Void {
  let track = !this.IsIncapacitated() && !this.WasIncapacitatedOnAttach() && !this.m_swdHandled && !this.IsCrowd()
    && (Equals(this.GetNPCType(), gamedataNPCType.Human) || Equals(this.GetNPCType(), gamedataNPCType.Android));
  if !track {
    wrappedMethod();
    return;
  }
  this.m_swdHandled = true;
  let snap = SWDSnapshot.Take(this);
  SWDLog.Before(this, snap);
  wrappedMethod();
  SWDLog.After(this, snap);
  SWDSystem.Resolve(this, snap);
}
