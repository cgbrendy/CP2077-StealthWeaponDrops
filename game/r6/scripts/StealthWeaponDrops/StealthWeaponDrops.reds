// =============================================================================
// Stealth Weapon Drops - core logic and game hooks
// =============================================================================
//
// PROBLEM
//   Vanilla only drops the weapon an NPC is holding when it goes down:
//   ScriptedPuppet.DropHeldItems() looks at the WeaponRight/WeaponLeft slots and
//   calls native DropWeapons(). An unalerted NPC killed or knocked out from
//   stealth never drew its weapon, so nothing drops and the weapon can't be
//   looted. Bosses one-shot before they draw are affected the same way.
//
// APPROACH
//   About a second after an NPC goes down, we ask the NPC two questions:
//
//     1. Did it drop its weapon?
//          - m_droppedWeapons: vanilla's own flag, set by DropHeldItems
//            (the normal death/knockout drop).
//          - The item it was holding when it went down is now a pickup on the
//            ground (ItemObject.GetConnectedItemDrop). This catches any
//            native drop path, because it inspects the item, not the code path.
//          - It lost a weapon earlier (broken or jammed) through
//            ScriptedPuppet.DropItemFromSlot / DropWeaponFromSlot, which we
//            wrap to set a flag on the NPC.
//     2. Is ITS OWN weapon in its inventory? "Its own" means a weapon from its
//        computed loadout, primary or secondary. Hand slots are part of the
//        inventory, so this also covers "still holding it".
//        Any other weapon is ignored: bodies can hold a random weapon unrelated
//        to the NPC (seen in testing: a Fanged Axe on a pistol grunt). It is
//        left in place, so such a body ends up with two weapons.
//
//   If both answers are "no", we give the body the weapon it would have drawn.
//   An NPC's loadout is deterministic:
//   AIActionTransactionSystem.CalculateEquipmentItems() picks it from the
//   Character record's Primary/SecondaryEquipment, seeded with the NPC's EntityID
//   hash, so calling it after death returns the weapon it would have used in
//   combat. We add it with TransactionSystem.GiveItem, the same way vanilla adds
//   loot to a body after death (ScriptedPuppet.ProcessLootMinigame).
//
// RULES THAT ALWAYS APPLY
//   - DropsWeaponOnDeath = false on the Character record -> do nothing. Vanilla
//     never drops a weapon for that NPC, even in combat.
//   - Never recreate quest, grenade, cyberware, fist or UI-hidden items
//     (SWDSystem.IsDroppableWeaponRecord).
//   - Never recreate an iconic the player already owns. Bosses often hand theirs
//     out through quest scripts.
//
// REFERENCES (CDPR script dump: github.com/CDPR-Modding-Documentation/Cyberpunk-Scripts)
//   scripts/core/systems/transactionSystem.script   CalculateEquipmentItems, seeded loadout
//   scripts/cyberpunk/puppet/scriptedPuppet.script  DropHeldItems, DropItemFromSlot,
//                                                   DropWeaponFromSlot, m_droppedWeapons
//   scripts/cyberpunk/NPC/NPCPuppet.script          OnIncapacitated, IsIncapacitated
//   scripts/cyberpunk/items/item.script             ItemObject.GetConnectedItemDrop
//
// Related files: SWDConfig.reds (settings from config.yaml),
//                SWDLog.reds (diagnostic log output).
// =============================================================================
module StealthWeaponDrops

// -----------------------------------------------------------------------------
// SWDSnapshot
//   Captured the instant an NPC is incapacitated, before vanilla's
//   OnIncapacitated runs. It holds weak refs to whatever was in the hand slots,
//   so Resolve can later ask whether those exact items ended up on the ground.
// -----------------------------------------------------------------------------
public class SWDSnapshot {
  public let rightItem: wref<ItemObject>;
  public let leftItem: wref<ItemObject>;
  // AI state when it went down (Relaxed / Alerted / Combat ...). Used only in the log.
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

// -----------------------------------------------------------------------------
// SWDResolveCallback
//   DelaySystem callback that runs SWDSystem.Resolve once resolveDelay has
//   passed. The NPC is held weakly: if the body streamed out or despawned in the
//   meantime, nothing happens.
// -----------------------------------------------------------------------------
public class SWDResolveCallback extends DelayCallback {
  public let npc: wref<NPCPuppet>;
  public let snap: ref<SWDSnapshot>;

  public func Call() -> Void {
    if IsDefined(this.npc) {
      SWDSystem.Resolve(this.npc, this.snap);
    } else {
      SWDLog.D("resolve: NPC gone before the delay ended (streamed out or despawned); nothing done");
    }
  }
}

// -----------------------------------------------------------------------------
// SWDSystem
//   Stateless decision logic, all static. Per-NPC state lives on the NPC itself
//   (the @addField fields at the bottom of this file) and in the snapshot carried
//   by the callback. Nothing is global and nothing is written to the save file.
// -----------------------------------------------------------------------------
public abstract class SWDSystem {

  // Runs Resolve for `npc` after SWD.Config.resolveDelay seconds of sim time,
  // giving vanilla's death drop and loot generation (ProcessLoot) time to happen first.
  public static func Schedule(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let cb = new SWDResolveCallback();
    cb.npc = npc;
    cb.snap = snap;
    GameInstance.GetDelaySystem(npc.GetGame()).DelayCallback(cb, SWDConfig.ResolveDelay(), false);
  }

  // Can we recreate this weapon record and put it in the loot? `why` explains
  // the answer and is logged.
  //   - It must be in the Weapon item category.
  //   - It needs a valid DropObject. That is vanilla's own rule for whether a
  //     held item drops (ScriptedPuppet.DropHeldItems).
  //   - CanDrop() is NOT required: vanilla ignores it for NPC drops. It is
  //     logged by PickWeapons for reference.
  //   - Excluded tags and types: Quest, UnequipBlocked, Grenade, Cyberware,
  //     HideInUI/HideInBackpackUI, NPC fists, and arm cyberware (Gorilla Arms,
  //     Mantis Blades, Monowire, Projectile Launch System).
  public static func IsDroppableWeaponRecord(rec: wref<Item_Record>, out why: String) -> Bool {
    if !IsDefined(rec) { why = "no item record"; return false; }
    if !IsDefined(rec.ItemCategory()) || NotEquals(rec.ItemCategory().Type(), gamedataItemCategory.Weapon) {
      why = "not a weapon"; return false;
    }
    if !IsNameValid(rec.DropObject()) { why = "no DropObject (vanilla would not drop it)"; return false; }
    let tags = rec.Tags();
    if ArrayContains(tags, n"Quest") { why = "Quest tag"; return false; }
    if ArrayContains(tags, n"UnequipBlocked") { why = "UnequipBlocked tag"; return false; }
    if ArrayContains(tags, n"Grenade") { why = "Grenade tag"; return false; }
    if ArrayContains(tags, n"Cyberware") { why = "Cyberware tag"; return false; }
    if ArrayContains(tags, n"HideInUI") || ArrayContains(tags, n"HideInBackpackUI") { why = "hidden-in-UI tag"; return false; }
    if IsDefined(rec.ItemType()) {
      let t = rec.ItemType().Type();
      if Equals(t, gamedataItemType.Wea_Fists) || Equals(t, gamedataItemType.Cyb_StrongArms)
        || Equals(t, gamedataItemType.Cyb_MantisBlades) || Equals(t, gamedataItemType.Cyb_NanoWires)
        || Equals(t, gamedataItemType.Cyb_Launcher) {
        why = "fists/cyberware weapon type"; return false;
      }
    }
    why = "ok";
    return true;
  }

  // Same check for an item instance (TweakDBID of its record).
  public static func IsDroppableWeapon(id: TweakDBID) -> Bool {
    if !TDBID.IsValid(id) { return false; }
    let why: String;
    return SWDSystem.IsDroppableWeaponRecord(TweakDBInterface.GetItemRecord(id), why);
  }

  // Is this record an iconic weapon? Iconics get the "player already owns it" check.
  public static func IsIconicRecord(rec: wref<Item_Record>) -> Bool {
    if !IsDefined(rec) { return false; }
    let tags = rec.Tags();
    return ArrayContains(tags, n"IconicWeapon") || ArrayContains(tags, n"Iconic");
  }

  // Question 1: did this NPC drop (or lose) its weapon? Returns the reason in
  // `why`, or "" if it didn't.
  public static func DroppedWeapon(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>, out why: String) -> Bool {
    if npc.SWD_DroppedWeapons() { why = "vanilla death/knockout drop (m_droppedWeapons)"; return true; }
    if snap.HeldItemWasDropped() { why = "the weapon it was holding is now on the ground"; return true; }
    if npc.m_swdLostWeapon { why = "lost its weapon before going down (broken/dropped via DropItemFromSlot/DropWeaponFromSlot)"; return true; }
    why = "";
    return false;
  }

  // Question 2: is one of the NPC's own weapons (`own`, from its computed loadout)
  // in its inventory? Logs every weapon it finds, with own=true/false. Returns the
  // first match in `found`. Weapons not in `own` never count.
  public static func OwnWeaponInInventory(npc: ref<NPCPuppet>, own: array<wref<Item_Record>>, out found: TweakDBID) -> Bool {
    let ts = GameInstance.GetTransactionSystem(npc.GetGame());
    let inv: array<wref<gameItemData>>;
    let has = false;
    ts.GetItemList(npc, inv);
    for data in inv {
      if IsDefined(data) && RPGManager.IsItemWeapon(data.GetID()) {
        let id = ItemID.GetTDBID(data.GetID());
        let isOwn = SWDSystem.ContainsRecord(own, id);
        SWDLog.D("  inventory weapon: " + SWDLog.ItemData(data) + " own=" + ToString(isOwn));
        if isOwn && !has {
          has = true;
          found = id;
        }
      }
    }
    return has;
  }

  // True if `records` contains the record with this ID.
  public static func ContainsRecord(records: array<wref<Item_Record>>, id: TweakDBID) -> Bool {
    for rec in records {
      if IsDefined(rec) && rec.GetID() == id { return true; }
    }
    return false;
  }

  // From one equipment group's computed entries, picks the weapon(s) the NPC
  // would have drawn and appends them to `picked`: the first droppable weapon for
  // the right hand (WeaponRight, or no slot given), plus a left-hand weapon only
  // if an entry explicitly targets WeaponLeft (dual wield). Every entry is logged
  // with its verdict. `label` ("primary"/"secondary") is only for the log.
  // (This redscript version has no `continue`, hence the nested ifs.)
  public static func PickWeapons(items: array<wref<NPCEquipmentItem_Record>>, label: String, out picked: array<wref<Item_Record>>) -> Void {
    let haveRight = false;
    let haveLeft = false;
    for entry in items {
      if IsDefined(entry) {
        let rec = entry.Item();
        let slot: TweakDBID;
        if IsDefined(entry.EquipSlot()) { slot = entry.EquipSlot().GetID(); }
        let why: String;
        let ok = SWDSystem.IsDroppableWeaponRecord(rec, why);
        SWDLog.D("  " + label + ": " + (IsDefined(rec) ? SWDLog.Rec(rec.GetID()) : "<null>")
          + " equipSlot=" + SWDLog.Rec(slot)
          + " onBody=" + (IsDefined(entry.OnBodySlot()) ? SWDLog.Rec(entry.OnBodySlot().GetID()) : "-")
          + " canDrop=" + (IsDefined(rec) ? ToString(rec.CanDrop()) : "-")
          + " tags=" + (IsDefined(rec) ? SWDLog.Tags(rec.Tags()) : "[]")
          + " -> " + why);
        if ok {
          if slot == t"AttachmentSlots.WeaponLeft" {
            if !haveLeft { ArrayPush(picked, rec); haveLeft = true; }
          } else {
            if !haveRight { ArrayPush(picked, rec); haveRight = true; }
          }
        }
      }
    }
  }

  // Gives weapon `w` to the body unless it's an iconic the player already owns.
  // ItemID.FromTDBID creates a new item instance, with quality and level set by
  // the game's normal item-creation rules. The log line shows the result so it
  // can be compared with vanilla drops. Returns true if given.
  public static func Give(npc: ref<NPCPuppet>, w: wref<Item_Record>) -> Bool {
    let game = npc.GetGame();
    let ts = GameInstance.GetTransactionSystem(game);
    let tdbid = w.GetID();
    let iconic = SWDSystem.IsIconicRecord(w);
    let player = GetPlayer(game);
    if iconic && IsDefined(player) && ts.HasItem(player, ItemID.CreateQuery(tdbid)) {
      SWDLog.D("  " + SWDLog.Rec(tdbid) + ": skip (iconic, player already owns it)");
      return false;
    }
    let itemID = ItemID.FromTDBID(tdbid);
    if ts.GiveItem(npc, itemID, 1) {
      SWDLog.D("  " + SWDLog.Rec(tdbid) + ": GIVEN to body loot -> " + SWDLog.ItemData(ts.GetItemData(npc, itemID)) + (iconic ? " [iconic]" : ""));
      return true;
    }
    SWDLog.D("  " + SWDLog.Rec(tdbid) + ": GiveItem FAILED");
    return false;
  }

  // Runs once per incapacitated NPC, resolveDelay seconds after it went down.
  // Everything is logged under one "==== NPC down" header:
  //   rules -> question 1 -> compute loadout -> question 2 -> give.
  public static func Resolve(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let game = npc.GetGame();
    let rec = npc.GetRecord();
    let recID = npc.GetRecordID();
    let isDead = npc.IsDead();   // false = defeated/unconscious (non-lethal)
    let power = GameInstance.GetStatsSystem(game).GetStatValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatType.PowerLevel);

    SWDLog.D("==== NPC down: " + SWDLog.Rec(recID)
      + " | type=" + SWDLog.NPCType(npc.GetNPCType())
      + " rarity=" + SWDLog.Rarity(npc.GetNPCRarity())
      + " power=" + FloatToStringPrec(power, 1)
      + " | " + (isDead ? "KILLED" : "NON-LETHAL")
      + " | stateAtDown=" + SWDLog.State(snap.highLevelState)
      + " | DropsWeaponOnDeath=" + (IsDefined(rec) ? ToString(rec.DropsWeaponOnDeath()) : "?"));
    SWDLog.D("  hands at down: R=" + SWDLog.Item(snap.rightItem) + " L=" + SWDLog.Item(snap.leftItem));

    // ---- rules ----
    if !SWDConfig.Enabled() { SWDLog.D("  DECISION: skip (mod disabled)"); return; }
    if !IsDefined(rec) { SWDLog.D("  DECISION: skip (no Character record)"); return; }
    if !isDead && !SWDConfig.IncludeNonLethal() { SWDLog.D("  DECISION: skip (non-lethal disabled in config)"); return; }
    if SWDConfig.IsDenied(recID) { SWDLog.D("  DECISION: skip (character on deny list)"); return; }
    if !rec.DropsWeaponOnDeath() { SWDLog.D("  DECISION: skip (DropsWeaponOnDeath=false: vanilla never drops for this NPC)"); return; }

    // ---- question 1: did it drop its weapon? ----
    let why: String;
    if SWDSystem.DroppedWeapon(npc, snap, why) {
      SWDLog.D("  DECISION: skip (dropped: " + why + ")");
      return;
    }

    // ---- compute the loadout ----
    // powerLevel -1 = use the NPC's own PowerLevel stat, which is what vanilla
    // passes, so level-gated pool entries resolve exactly as they would in combat.
    let primary: array<wref<NPCEquipmentItem_Record>>;
    let secondary: array<wref<NPCEquipmentItem_Record>>;
    let primaryWeapons: array<wref<Item_Record>>;
    let secondaryWeapons: array<wref<Item_Record>>;
    AIActionTransactionSystem.CalculateEquipmentItems(npc, rec.PrimaryEquipment(), primary, -1);
    AIActionTransactionSystem.CalculateEquipmentItems(npc, rec.SecondaryEquipment(), secondary, -1);
    SWDSystem.PickWeapons(primary, "primary", primaryWeapons);
    SWDSystem.PickWeapons(secondary, "secondary", secondaryWeapons);

    // ---- question 2: is its own weapon (either group) in its inventory? ----
    let found: TweakDBID;
    let own = primaryWeapons;
    for w in secondaryWeapons { ArrayPush(own, w); }
    if SWDSystem.OwnWeaponInInventory(npc, own, found) {
      SWDLog.D("  DECISION: skip (its own weapon is already in inventory: " + SWDLog.Rec(found) + ")");
      return;
    }

    // ---- neither: give the primary weapon, or the secondary if there is no
    // droppable primary ----
    let picked = ArraySize(primaryWeapons) > 0 ? primaryWeapons : secondaryWeapons;
    if ArraySize(picked) == 0 {
      SWDLog.D("  DECISION: skip (no droppable weapon in Primary/Secondary equipment)");
      return;
    }

    let given = 0;
    for w in picked {
      if SWDSystem.Give(npc, w) { given += 1; }
    }
    if given > 0 {
      // Refresh the body's loot highlight/icon to account for the new item.
      ScriptedPuppet.EvaluateLootQuality(npc);
      SWDLog.D("  DECISION: gave " + ToString(given) + " weapon(s)");
    } else {
      SWDLog.D("  DECISION: nothing given");
    }
  }
}

// =============================================================================
// Hooks into game classes
// =============================================================================

// Per-NPC: set once a resolve has been scheduled, so we never act twice on the
// same NPC. Not saved; after a reload, vanilla's persistent IsIncapacitated()
// already stops a second run.
@addField(NPCPuppet)
public let m_swdQueued: Bool;

// Per-NPC: set when the NPC loses a weapon from a hand slot before going down
// (broken, jammed or dropped). See the DropItemFromSlot/DropWeaponFromSlot wrappers.
@addField(ScriptedPuppet)
public let m_swdLostWeapon: Bool;

// Read-only accessor for ScriptedPuppet's private m_droppedWeapons. It is set
// only by vanilla's DropHeldItems() when it actually dropped a weapon.
@addMethod(ScriptedPuppet)
public func SWD_DroppedWeapons() -> Bool {
  return this.m_droppedWeapons;
}

// Marks `obj` as having lost its weapon if `slot` holds a droppable weapon. Must be
// called before the vanilla drop function runs, while the item is still in the slot.
public func SWD_MarkLostWeapon(obj: wref<GameObject>, slot: TweakDBID) -> Void {
  let puppet = obj as ScriptedPuppet;
  if !IsDefined(puppet) { return; }
  let item = GameInstance.GetTransactionSystem(puppet.GetGame()).GetItemInSlot(puppet, slot);
  if IsDefined(item) && SWDSystem.IsDroppableWeapon(ItemID.GetTDBID(item.GetItemID())) {
    puppet.m_swdLostWeapon = true;
  }
}

// Vanilla script entry points that take a weapon out of an NPC's hand before
// death: broken weapons, jams and similar status effects. Both end in native
// DropWeapons() (or BreakItem). We only record the loss; vanilla behaviour is
// unchanged.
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

// Entry point. Vanilla calls OnIncapacitated when an NPC is killed, defeated or
// knocked unconscious. IsIncapacitated() is still false on the first call because
// vanilla sets it inside this function.
// Only combat-capable people are tracked: humans and androids that aren't crowd
// NPCs. Mechs, drones and crowd puppets are ignored. Civilians who get through
// are stopped by DropsWeaponOnDeath=false.
// The snapshot is taken BEFORE wrappedMethod(), while the hands still hold
// whatever the NPC had.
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
