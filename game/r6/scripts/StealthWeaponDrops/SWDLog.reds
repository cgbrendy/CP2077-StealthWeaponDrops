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
// ONE BLOCK PER NPC THAT GOES DOWN (written by SWDSystem.Resolve)
//   ==== NPC down: <Character record> | KILLED|NON-LETHAL | stateAtDown= | DropsWeaponOnDeath=
//     hands at down: R=<item> L=<item>
//     DECISION: gave <items> | skip (<reason>)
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

  // Enum value -> name. In this redscript version EnumValueToString takes an Int64.
  public static func State(s: gamedataNPCHighLevelState) -> String {
    return EnumValueToString("gamedataNPCHighLevelState", Cast<Int64>(EnumInt(s)));
  }
}
