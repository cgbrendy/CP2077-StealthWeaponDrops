// Stealth Weapon Drops - config accessors.
// Values come from r6/tweaks/StealthWeaponDrops/config.yaml (TweakXL).
// Defaults here apply if the yaml is missing.
module StealthWeaponDrops

public abstract class SWDConfig {

  public static func Debug() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.debug", false);
  }

  public static func Enabled() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.enabled", true);
  }

  public static func IncludeNonLethal() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.includeNonLethal", true);
  }

  public static func ResolveDelay() -> Float {
    return TweakDBInterface.GetFloat(t"SWD.Config.resolveDelay", 1.0);
  }

  public static func NearbyDropRadius() -> Float {
    return TweakDBInterface.GetFloat(t"SWD.Config.nearbyDropRadius", 6.0);
  }

  public static func IsDenied(characterID: TweakDBID) -> Bool {
    let names: array<String> = TweakDBInterface.GetStringArray(t"SWD.Config.denyCharacters");
    for name in names {
      if TDBID.Create(name) == characterID {
        return true;
      }
    }
    return false;
  }
}
