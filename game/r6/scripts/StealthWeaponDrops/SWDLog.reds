// =============================================================================
// Stealth Weapon Drops - diagnostic logging
// =============================================================================
//
// OUTPUT
//   <game>/r6/logs/redscript_rCURRENT.log, lines tagged [SWD]. Written only when
//   SWD.Config.debug is true; release builds write nothing.
//   ModLog is a native of the redscript runtime, declared in Codeware's scripts,
//   so Codeware is a required dependency.
//
// ONE BLOCK PER NPC THAT GOES DOWN (written by SWDSystem.Resolve)
//   ==== NPC down: <Character record> | type= rarity= power= | KILLED|NON-LETHAL | stateAtDown= | DropsWeaponOnDeath=
//     hands at down: R=<item> L=<item>
//     primary|secondary: <record> equipSlot= onBody= canDrop= tags=[..] -> <verdict>
//     inventory weapon: <record> q= lvl= tier= iconic= own=   (one per weapon found;
//                       own=true means it is in the NPC's computed loadout)
//     <record>: GIVEN to body loot -> <record> q= lvl= tier= iconic=
//     DECISION: <gave N weapon(s) | skip (<reason>)>
//
// The formatters below only build strings; none of them changes game state.
// =============================================================================
module StealthWeaponDrops

public abstract class SWDLog {

  // Writes `msg` to the redscript log when SWD.Config.debug is true.
  public static func D(msg: String) -> Void {
    if SWDConfig.Debug() {
      ModLog(n"SWD", msg);
    }
  }

  // A TweakDBID as text, e.g. "Items.Preset_Lexington_Default". TweakXL registers
  // record names, so names print rather than hashes.
  public static func Rec(id: TweakDBID) -> String {
    return TDBID.ToStringDEBUG(id);
  }

  // An item object (e.g. one in a hand slot): its record, plus "(on ground)" if
  // it has become a world pickup. Prints "-" for an empty slot.
  public static func Item(item: wref<ItemObject>) -> String {
    if !IsDefined(item) {
      return "-";
    }
    return SWDLog.Rec(ItemID.GetTDBID(item.GetItemID()))
      + (IsDefined(item.GetConnectedItemDrop()) ? " (on ground)" : "");
  }

  // One item instance: record, quality, item level, effective tier and iconic flag.
  // Used to compare the quality of weapons we give with vanilla drops.
  public static func ItemData(data: wref<gameItemData>) -> String {
    if !IsDefined(data) {
      return "<none>";
    }
    return SWDLog.Rec(ItemID.GetTDBID(data.GetID()))
      + " q=" + SWDLog.Quality(RPGManager.GetItemDataQuality(data))
      + " lvl=" + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.ItemLevel), 0)
      + " tier=" + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.EffectiveTier), 2)
      + " iconic=" + ToString(RPGManager.IsItemIconic(data));
  }

  // A tag list as "[TagA,TagB]".
  public static func Tags(tags: array<CName>) -> String {
    let s: String = "";
    for t in tags {
      s += (StrLen(s) > 0 ? "," : "") + NameToString(t);
    }
    return "[" + s + "]";
  }

  // Enum value -> name. In this redscript version EnumValueToString takes an Int64.
  public static func Quality(q: gamedataQuality) -> String {
    return EnumValueToString("gamedataQuality", Cast<Int64>(EnumInt(q)));
  }

  public static func Rarity(r: gamedataNPCRarity) -> String {
    return EnumValueToString("gamedataNPCRarity", Cast<Int64>(EnumInt(r)));
  }

  public static func State(s: gamedataNPCHighLevelState) -> String {
    return EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(s)));
  }

  public static func NPCType(t: gamedataNPCType) -> String {
    return EnumValueToString("gamedataNPCType", Cast<Int64>(EnumInt(t)));
  }
}
