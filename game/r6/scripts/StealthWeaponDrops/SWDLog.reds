// Stealth Weapon Drops - logging helpers.
// Output goes to the redscript log (r6/logs/redscript_rCURRENT.log), lines prefixed [SWD].
// ModLog is declared by Codeware / the redscript runtime.
module StealthWeaponDrops

public abstract class SWDLog {

  // Verbose diagnostics, only when SWD.Config.debug is true.
  public static func D(msg: String) -> Void {
    if SWDConfig.Debug() {
      ModLog(n"SWD", msg);
    }
  }

  public static func Rec(id: TweakDBID) -> String {
    return TDBID.ToStringDEBUG(id);
  }

  public static func Pos(v: Vector4) -> String {
    return "(" + FloatToStringPrec(v.X, 1) + ", " + FloatToStringPrec(v.Y, 1) + ", " + FloatToStringPrec(v.Z, 1) + ")";
  }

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

  public static func Tags(tags: array<CName>) -> String {
    let s: String = "";
    for t in tags {
      s += (StrLen(s) > 0 ? "," : "") + NameToString(t);
    }
    return "[" + s + "]";
  }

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
}
