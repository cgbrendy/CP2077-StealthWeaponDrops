// Stealth Weapon Drops
//
// Vanilla only drops the weapon an NPC is *holding* when it goes down
// (ScriptedPuppet.DropHeldItems -> native DropWeapons). Unalerted NPCs killed or
// knocked out from stealth never drew a weapon, so nothing is lootable.
//
// This mod recomputes the weapon the NPC would have drawn. Its loadout is
// deterministic: AIActionTransactionSystem.CalculateEquipmentItems seeds from the
// NPC's EntityID hash. The mod puts that weapon into the body's loot, but only
// when vanilla would have dropped one (DropsWeaponOnDeath) and nothing was
// dropped already by any path.
module StealthWeaponDrops

// ---------------------------------------------------------------------------
// State captured the moment the NPC is incapacitated (before vanilla runs).
// ---------------------------------------------------------------------------
public class SWDSnapshot {
  public let rightItem: wref<ItemObject>;
  public let leftItem: wref<ItemObject>;
  public let rightTDBID: TweakDBID;
  public let leftTDBID: TweakDBID;
  public let highLevelState: gamedataNPCHighLevelState;
  public let position: Vector4;
  public let time: Float;

  public static func Take(npc: ref<NPCPuppet>, now: Float) -> ref<SWDSnapshot> {
    let s = new SWDSnapshot();
    let ts = GameInstance.GetTransactionSystem(npc.GetGame());
    s.rightItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponRight");
    s.leftItem = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponLeft");
    if IsDefined(s.rightItem) { s.rightTDBID = ItemID.GetTDBID(s.rightItem.GetItemID()); }
    if IsDefined(s.leftItem) { s.leftTDBID = ItemID.GetTDBID(s.leftItem.GetItemID()); }
    s.highLevelState = npc.GetHighLevelStateFromBlackboard();
    s.position = npc.GetWorldPosition();
    s.time = now;
    return s;
  }
}

// A world item drop seen recently (any source: NPC death drop, disarm, boss component, quest).
public class SWDDropRecord {
  public let tdbid: TweakDBID;
  public let position: Vector4;
  public let time: Float;
}

public class SWDResolveCallback extends DelayCallback {
  public let npc: wref<NPCPuppet>;
  public let snap: ref<SWDSnapshot>;

  public func Call() -> Void {
    if IsDefined(this.npc) {
      SWDSystem.Get(this.npc.GetGame()).Resolve(this.npc, this.snap);
    } else {
      SWDLog.D("resolve: NPC entity gone before the delay ended (streamed out or despawned); nothing done");
    }
  }
}

// ---------------------------------------------------------------------------
// System: recent-drop registry + the decision logic.
// ---------------------------------------------------------------------------
public class SWDSystem extends ScriptableSystem {
  private let m_drops: array<ref<SWDDropRecord>>;

  public static func Get(game: GameInstance) -> ref<SWDSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"StealthWeaponDrops.SWDSystem") as SWDSystem;
  }

  public func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
  }

  // --- drop registry -------------------------------------------------------

  public func OnItemDropAttached(drop: ref<gameItemDropObject>) -> Void {
    let ts = GameInstance.GetTransactionSystem(this.GetGameInstance());
    let pos = drop.GetWorldPosition();
    let seen: array<TweakDBID>;
    let items: array<wref<gameItemData>>;
    ts.GetItemList(drop, items);
    for data in items {
      if IsDefined(data) && RPGManager.IsItemWeapon(data.GetID()) {
        ArrayPush(seen, ItemID.GetTDBID(data.GetID()));
      }
    }
    let obj = drop.GetItemObject();
    if IsDefined(obj) && RPGManager.IsItemWeapon(obj.GetItemID()) {
      let id = ItemID.GetTDBID(obj.GetItemID());
      if !ArrayContains(seen, id) {
        ArrayPush(seen, id);
      }
    }
    if ArraySize(seen) == 0 {
      return;
    }
    this.PruneDrops();
    let now = this.Now();
    for id in seen {
      let r = new SWDDropRecord();
      r.tdbid = id;
      r.position = pos;
      r.time = now;
      ArrayPush(this.m_drops, r);
      SWDLog.D("drop-registry: weapon drop attached " + SWDLog.Rec(id) + " at " + SWDLog.Pos(pos) + " t=" + FloatToStringPrec(now, 1));
    }
  }

  private func PruneDrops() -> Void {
    let now = this.Now();
    let keep: array<ref<SWDDropRecord>>;
    for r in this.m_drops {
      if now - r.time < 30.0 {
        ArrayPush(keep, r);
      }
    }
    this.m_drops = keep;
  }

  private func FindRecentDropNear(tdbid: TweakDBID, pos: Vector4, since: Float) -> ref<SWDDropRecord> {
    let radius = SWDConfig.NearbyDropRadius();
    for r in this.m_drops {
      if r.tdbid == tdbid && r.time >= since && Vector4.Distance(r.position, pos) <= radius {
        return r;
      }
    }
    return null;
  }

  // --- scheduling ----------------------------------------------------------

  public func Schedule(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let cb = new SWDResolveCallback();
    cb.npc = npc;
    cb.snap = snap;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, SWDConfig.ResolveDelay(), false);
  }

  // --- helpers -------------------------------------------------------------

  // Vanilla's rule for "this held item would drop" (ScriptedPuppet.DropHeldItems) is a valid
  // DropObject. On top of that we exclude things that must never be duplicated or are not
  // real lootable guns/blades.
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

  public static func IsIconicRecord(rec: wref<Item_Record>) -> Bool {
    if !IsDefined(rec) { return false; }
    let tags = rec.Tags();
    return ArrayContains(tags, n"IconicWeapon") || ArrayContains(tags, n"Iconic");
  }

  private func HeldDroppableWeapon(id: TweakDBID) -> Bool {
    if !TDBID.IsValid(id) { return false; }
    let why: String;
    return SWDSystem.IsDroppableWeaponRecord(TweakDBInterface.GetItemRecord(id), why);
  }

  // Picks the weapon(s) the NPC would draw: first weapon for the right hand, plus a
  // left-hand weapon only if the record explicitly puts one in WeaponLeft (dual wield).
  private func PickWeapons(npc: ref<NPCPuppet>, items: array<wref<NPCEquipmentItem_Record>>, label: String, out picked: array<wref<Item_Record>>) -> Void {
    let haveRight = false;
    let haveLeft = false;
    for entry in items {
      if IsDefined(entry) {
        let rec = entry.Item();
        let slot: TweakDBID;
        if IsDefined(entry.EquipSlot()) { slot = entry.EquipSlot().GetID(); }
        let why: String;
        let ok = SWDSystem.IsDroppableWeaponRecord(rec, why);
        let recName = IsDefined(rec) ? SWDLog.Rec(rec.GetID()) : "<null>";
        let canDropStr = IsDefined(rec) ? ToString(rec.CanDrop()) : "-";
        let tagsStr = IsDefined(rec) ? SWDLog.Tags(rec.Tags()) : "[]";
        SWDLog.D("  " + label + ": " + recName + " equipSlot=" + SWDLog.Rec(slot)
          + " onBody=" + (IsDefined(entry.OnBodySlot()) ? SWDLog.Rec(entry.OnBodySlot().GetID()) : "-")
          + " canDrop=" + canDropStr + " tags=" + tagsStr + " -> " + why);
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

  // Dedupe one candidate and give it to the body. Returns true if given.
  private func TryGive(npc: ref<NPCPuppet>, w: wref<Item_Record>, snap: ref<SWDSnapshot>) -> Bool {
    let game = npc.GetGame();
    let ts = GameInstance.GetTransactionSystem(game);
    let player = GetPlayer(game);
    let tdbid = w.GetID();
    let iconic = SWDSystem.IsIconicRecord(w);
    if ts.HasItem(npc, ItemID.CreateQuery(tdbid)) {
      SWDLog.D("  " + SWDLog.Rec(tdbid) + ": skip (body inventory already has this record)");
      return false;
    }
    let near = this.FindRecentDropNear(tdbid, snap.position, snap.time - 1.0);
    if IsDefined(near) {
      SWDLog.D("  " + SWDLog.Rec(tdbid) + ": skip (same weapon dropped on the ground " + FloatToStringPrec(Vector4.Distance(near.position, snap.position), 1) + " m away)");
      return false;
    }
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

  // --- main decision -------------------------------------------------------

  public func Resolve(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    let game = npc.GetGame();
    let ts = GameInstance.GetTransactionSystem(game);
    let rec = npc.GetRecord();
    let recID = npc.GetRecordID();
    let isDead = npc.IsDead();
    let power = GameInstance.GetStatsSystem(game).GetStatValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatType.PowerLevel);

    SWDLog.D("==== NPC down: " + SWDLog.Rec(recID)
      + " | type=" + SWDLog.NPCType(npc.GetNPCType())
      + " rarity=" + SWDLog.Rarity(npc.GetNPCRarity())
      + " power=" + FloatToStringPrec(power, 1)
      + " | " + (isDead ? "KILLED" : "NON-LETHAL")
      + " | stateAtDown=" + SWDLog.State(snap.highLevelState)
      + " | DropsWeaponOnDeath=" + (IsDefined(rec) ? ToString(rec.DropsWeaponOnDeath()) : "?")
      + " | pos=" + SWDLog.Pos(snap.position));

    // Hand snapshot + what happened to those items.
    let rightDrop: wref<gameItemDropObject>;
    let leftDrop: wref<gameItemDropObject>;
    if IsDefined(snap.rightItem) { rightDrop = snap.rightItem.GetConnectedItemDrop(); }
    if IsDefined(snap.leftItem) { leftDrop = snap.leftItem.GetConnectedItemDrop(); }
    SWDLog.D("  hands at down: R=" + SWDLog.Rec(snap.rightTDBID) + (IsDefined(rightDrop) ? " (now on ground)" : "")
      + " L=" + SWDLog.Rec(snap.leftTDBID) + (IsDefined(leftDrop) ? " (now on ground)" : "")
      + " | m_droppedWeapons=" + ToString(npc.SWD_DroppedWeapons()));

    // Inventory weapons (answers: do unalerted NPCs already carry the gun?).
    let inv: array<wref<gameItemData>>;
    ts.GetItemList(npc, inv);
    for data in inv {
      if IsDefined(data) && RPGManager.IsItemWeapon(data.GetID()) {
        SWDLog.D("  inventory weapon: " + SWDLog.ItemData(data));
      }
    }

    // ---- gates: nothing to do ----
    if !SWDConfig.Enabled() { SWDLog.D("  DECISION: skip (mod disabled)"); return; }
    if !IsDefined(rec) { SWDLog.D("  DECISION: skip (no Character record)"); return; }
    if !isDead && !SWDConfig.IncludeNonLethal() { SWDLog.D("  DECISION: skip (non-lethal disabled in config)"); return; }
    if SWDConfig.IsDenied(recID) { SWDLog.D("  DECISION: skip (character on deny list)"); return; }
    if !rec.DropsWeaponOnDeath() { SWDLog.D("  DECISION: skip (DropsWeaponOnDeath=false: vanilla never drops for this NPC)"); return; }
    if npc.SWD_DroppedWeapons() { SWDLog.D("  DECISION: skip (vanilla DropHeldItems already dropped)"); return; }
    if this.HeldDroppableWeapon(snap.rightTDBID) || this.HeldDroppableWeapon(snap.leftTDBID) {
      SWDLog.D("  DECISION: skip (had a droppable weapon in hand when it went down; vanilla drop path owns it)");
      return;
    }
    let nowR = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponRight");
    let nowL = ts.GetItemInSlot(npc, t"AttachmentSlots.WeaponLeft");
    if (IsDefined(nowR) && this.HeldDroppableWeapon(ItemID.GetTDBID(nowR.GetItemID())))
      || (IsDefined(nowL) && this.HeldDroppableWeapon(ItemID.GetTDBID(nowL.GetItemID()))) {
      SWDLog.D("  DECISION: skip (droppable weapon still in hand after delay)");
      return;
    }

    // ---- compute the loadout ----
    let primary: array<wref<NPCEquipmentItem_Record>>;
    AIActionTransactionSystem.CalculateEquipmentItems(npc, rec.PrimaryEquipment(), primary, -1);
    let picked: array<wref<Item_Record>>;
    this.PickWeapons(npc, primary, "primary", picked);
    if ArraySize(picked) == 0 {
      let secondary: array<wref<NPCEquipmentItem_Record>>;
      AIActionTransactionSystem.CalculateEquipmentItems(npc, rec.SecondaryEquipment(), secondary, -1);
      this.PickWeapons(npc, secondary, "secondary", picked);
    }
    if ArraySize(picked) == 0 {
      SWDLog.D("  DECISION: skip (no droppable weapon in Primary/Secondary equipment)");
      return;
    }

    // ---- dedupe + deliver ----
    let given = 0;
    for w in picked {
      if this.TryGive(npc, w, snap) {
        given += 1;
      }
    }
    if given > 0 {
      ScriptedPuppet.EvaluateLootQuality(npc);
      SWDLog.D("  DECISION: gave " + ToString(given) + " weapon(s)");
    } else {
      SWDLog.D("  DECISION: nothing given (all candidates deduped)");
    }
  }
}

// ---------------------------------------------------------------------------
// Hooks
// ---------------------------------------------------------------------------

@addField(NPCPuppet)
public let m_swdQueued: Bool;

@addMethod(ScriptedPuppet)
public func SWD_DroppedWeapons() -> Bool {
  return this.m_droppedWeapons;
}

// Fires once when an NPC is killed, defeated or knocked unconscious.
@wrapMethod(NPCPuppet)
protected func OnIncapacitated() -> Void {
  let first = !this.IsIncapacitated() && !this.m_swdQueued;
  let snap: ref<SWDSnapshot>;
  let sys: ref<SWDSystem>;
  if first && !this.IsCrowd() && (Equals(this.GetNPCType(), gamedataNPCType.Human) || Equals(this.GetNPCType(), gamedataNPCType.Android)) {
    sys = SWDSystem.Get(this.GetGame());
    if IsDefined(sys) {
      snap = SWDSnapshot.Take(this, sys.Now());
    }
  }
  wrappedMethod();
  if IsDefined(snap) {
    this.m_swdQueued = true;
    sys.Schedule(this, snap);
  }
}

// Every world item drop passes through here. Weapons are recorded so a body is not
// given a weapon that was already dropped next to it by any path. That covers vanilla
// death drops, disarms, boss components and quest scripts, including native DropWeapons
// calls that redscript cannot hook directly.
@wrapMethod(gameItemDropObject)
protected cb func OnGameAttached() -> Bool {
  let r = wrappedMethod();
  let sys = SWDSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnItemDropAttached(this);
  }
  return r;
}
