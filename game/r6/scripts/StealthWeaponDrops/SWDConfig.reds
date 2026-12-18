// =============================================================================
// Stealth Weapon Drops - configuration accessors
// =============================================================================
//
// Each setting is a TweakDB "flat" defined by TweakXL in
//   r6/tweaks/StealthWeaponDrops/config.yaml
// so behaviour can be changed by editing the yaml and restarting the game, with
// no recompile. Each accessor has a built-in default, used if the yaml is missing
// or a key is deleted. Values are read on use; they're only needed when an NPC
// goes down, so caching would gain nothing.
// =============================================================================
module StealthWeaponDrops

public abstract class SWDConfig {

  // SWD.Config.debug (default false): write a diagnostic block per NPC to the
  // redscript log (see SWDLog.reds).
  public static func Debug() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.debug", false);
  }

  // SWD.Config.enabled (default true): master switch. When false nothing is
  // given, but NPCs are still logged if debug is on.
  public static func Enabled() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.enabled", true);
  }

  // SWD.Config.includeNonLethal (default true): also handle defeated or
  // unconscious NPCs, not only kills.
  public static func IncludeNonLethal() -> Bool {
    return TweakDBInterface.GetBool(t"SWD.Config.includeNonLethal", true);
  }

  // SWD.Config.resolveDelay (default 1.0 s of sim time): wait between the NPC
  // going down and the decision, so vanilla's drop and loot generation happen first.
  public static func ResolveDelay() -> Float {
    return TweakDBInterface.GetFloat(t"SWD.Config.resolveDelay", 1.0);
  }

  // SWD.Config.denyCharacters (default empty): Character record names, e.g.
  // "Character.foo", that never get a weapon. Use it for quest-sensitive NPCs.
  // Each name is turned into a TweakDBID and compared with the NPC's record ID.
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
