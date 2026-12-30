// =============================================================================
// Stealth Weapon Drops - diagnostic logging
// =============================================================================
//
// OUTPUT
//   Lines tagged [SWD], written only when SWD.Config.debug is true. With Cyber
//   Engine Tweaks installed they go to
//     <game>/bin/x64/plugins/cyber_engine_tweaks/gamelog.log
//   ModLog is declared in Codeware's scripts, so Codeware is a required dependency.
//
// ONE BLOCK PER NPC THAT GOES DOWN (written while vanilla's OnIncapacitated runs)
//   ==== NPC down: <Character record> | id= | mod=ON|OFF | KILLED|NON-LETHAL | stateAtDown=
//        | DropsWeaponOnDeath= | rank= power= lootLevel= | playerLevel=
//     own set: primary=<items> secondary=<items>
//     hands at down: R=<item> L=<item>
//     last held: <item> | still in inventory=true|false    or "-" if it never held one
//     body at down: <item details>      one per item, before vanilla's takedown code
//     ground: <item details>            one per item in the pickup of a held weapon, if
//                                       vanilla has already created it
//     body after game: <item details>   one per item, after vanilla's takedown code
//     DECISION: gave <items> | skip (<reason>)
//     body after mod: <item details>    one per weapon, only if the mod gave something
//   `id` identifies the individual NPC, to match the same enemy after a reload.
//
// ONE LINE PER WEAPON THE PLAYER RECEIVES
//   PICKED UP: <item details>
//
// ITEM DETAILS
//   [weapon|other] <record> rarity= quality= plus= itemLevel= lootLevel= broken= iconic= qty=
//   quality is the raw stat: 0 Common (Tier 1), 1 Uncommon, 2 Rare, 3 Epic, 4 Legendary.
// =============================================================================
module StealthWeaponDrops

public abstract class SWDLog {

  // Writes `msg` to the log when SWD.Config.debug is true.
  public static func D(msg: String) -> Void {
    if SWDConfig.Debug() {
      ModLog(n"SWD", msg);
    }
  }

  // A TweakDBID as text, e.g. "Items.Preset_Lexington_Default".
  public static func Rec(id: TweakDBID) -> String {
    return TDBID.ToStringDEBUG(id);
  }

  // An item object: its record, plus "(on ground)" if it has become a pickup.
  // "-" for an empty slot.
  public static func Item(item: wref<ItemObject>) -> String {
    if !IsDefined(item) {
      return "-";
    }
    return SWDLog.Rec(ItemID.GetTDBID(item.GetItemID()))
      + (IsDefined(item.GetConnectedItemDrop()) ? " (on ground)" : "");
  }

  // Everything needed to compare two items' rarity. See ITEM DETAILS above.
  public static func ItemData(data: wref<gameItemData>) -> String {
    if !IsDefined(data) { return "<none>"; }
    return (RPGManager.IsItemWeapon(data.GetID()) ? "[weapon] " : "[other] ")
      + SWDLog.Rec(ItemID.GetTDBID(data.GetID()))
      + " rarity=" + EnumValueToString("gamedataQuality", Cast<Int64>(EnumInt(RPGManager.GetItemDataQuality(data))))
      + " quality=" + SWDLog.Stat(data, gamedataStatType.Quality)
      + " plus=" + SWDLog.Stat(data, gamedataStatType.IsItemPlus)
      + " itemLevel=" + SWDLog.Stat(data, gamedataStatType.ItemLevel)
      + " lootLevel=" + SWDLog.Stat(data, gamedataStatType.LootLevel)
      + " broken=" + ToString(RPGManager.IsItemBroken(data))
      + " iconic=" + ToString(RPGManager.IsItemIconic(data))
      + " qty=" + ToString(data.GetQuantity());
  }

  private static func Stat(data: wref<gameItemData>, stat: gamedataStatType) -> String {
    return FloatToStringPrec(data.GetStatValueByType(stat), 2);
  }

  // One line per item held by `obj`: an NPC's body or a pickup on the ground.
  public static func Contents(obj: wref<GameObject>, label: String, weaponsOnly: Bool) -> Void {
    if !SWDConfig.Debug() || !IsDefined(obj) { return; }
    let items: array<wref<gameItemData>>;
    let count = 0;
    GameInstance.GetTransactionSystem(obj.GetGame()).GetItemList(obj, items);
    for data in items {
      if IsDefined(data) && (!weaponsOnly || RPGManager.IsItemWeapon(data.GetID())) {
        SWDLog.D("  " + label + ": " + SWDLog.ItemData(data));
        count += 1;
      }
    }
    if count == 0 { SWDLog.D("  " + label + ": <empty>"); }
  }

  // Contents of the pickup that a held item turned into, if it did.
  public static func Ground(item: wref<ItemObject>) -> Void {
    if IsDefined(item) && IsDefined(item.GetConnectedItemDrop()) {
      SWDLog.Contents(item.GetConnectedItemDrop(), "ground", false);
    }
  }

  // The items one of the NPC's equipment groups resolves to, e.g. "Items.A, Items.B".
  public static func EquipmentSet(npc: ref<NPCPuppet>, group: wref<NPCEquipmentGroup_Record>) -> String {
    let items: array<wref<NPCEquipmentItem_Record>>;
    let names: String;
    if !IsDefined(group) { return "-"; }
    AIActionTransactionSystem.CalculateEquipmentItems(npc, group, items, -1);
    for entry in items {
      if IsDefined(entry.Item()) {
        names += (StrLen(names) > 0 ? ", " : "") + SWDLog.Rec(entry.Item().GetID());
      }
    }
    return StrLen(names) > 0 ? names : "-";
  }

  // Before and After are written for every NPC, whether the mod is on, off or skips it.
  // Before: the NPC's state just before vanilla's takedown code.
  public static func Before(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    if !SWDConfig.Debug() { return; }
    let rec = npc.GetRecord();
    let stats = GameInstance.GetStatsSystem(npc.GetGame());
    let id = Cast<StatsObjectID>(npc.GetEntityID());
    let player = GetPlayer(npc.GetGame());
    let playerLevel = IsDefined(player)
      ? stats.GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.Level) : -1.0;

    SWDLog.D("==== NPC down: " + SWDLog.Rec(npc.GetRecordID())
      + " | id=" + ToString(EntityID.GetHash(npc.GetEntityID()))
      + " | mod=" + (SWDConfig.Enabled() ? "ON" : "OFF")
      + " | " + (npc.IsDead() ? "KILLED" : "NON-LETHAL")
      + " | stateAtDown=" + SWDLog.State(snap.highLevelState)
      + " | DropsWeaponOnDeath=" + ToString(rec.DropsWeaponOnDeath())
      + " | rank=" + EnumValueToString("gamedataNPCRarity", Cast<Int64>(EnumInt(npc.GetNPCRarity())))
      + " power=" + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.PowerLevel), 1)
      + " lootLevel=" + FloatToStringPrec(stats.GetStatValue(id, gamedataStatType.LootLevel), 1)
      + " | playerLevel=" + FloatToStringPrec(playerLevel, 0));
    SWDLog.D("  own set: primary=" + SWDLog.EquipmentSet(npc, rec.PrimaryEquipment())
      + " secondary=" + SWDLog.EquipmentSet(npc, rec.SecondaryEquipment()));
    SWDLog.D("  hands at down: R=" + SWDLog.Item(snap.rightItem) + " L=" + SWDLog.Item(snap.leftItem));
    SWDLog.D("  last held: " + (ItemID.IsValid(npc.m_swdHeldWeapon)
      ? SWDLog.Rec(ItemID.GetTDBID(npc.m_swdHeldWeapon)) + " | still in inventory="
        + ToString(GameInstance.GetTransactionSystem(npc.GetGame()).HasItem(npc, npc.m_swdHeldWeapon))
      : "-"));
    SWDLog.Contents(npc, "body at down", false);
  }

  // After: what vanilla's takedown code dropped and left on the body.
  public static func After(npc: ref<NPCPuppet>, snap: ref<SWDSnapshot>) -> Void {
    if !SWDConfig.Debug() { return; }
    SWDLog.Ground(snap.rightItem);
    SWDLog.Ground(snap.leftItem);
    SWDLog.Contents(npc, "body after game", false);
  }

  // Enum value -> name. In this redscript version EnumValueToString takes an Int64.
  public static func State(s: gamedataNPCHighLevelState) -> String {
    return EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(s)));
  }
}

// Logs every weapon the player receives, so the log shows what was really looted and
// at what rarity. Logged before vanilla runs, which scraps broken weapons right away.
@wrapMethod(PlayerPuppet)
protected cb func OnItemAddedToInventory(evt: ref<ItemAddedEvent>) -> Bool {
  if SWDConfig.Debug() && RPGManager.IsItemWeapon(evt.itemID) {
    SWDLog.D("PICKED UP: " + SWDLog.ItemData(evt.itemData));
  }
  return wrappedMethod(evt);
}
