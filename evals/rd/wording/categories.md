5. **Flag leaks:** an unreleased or experimental feature that a change turns on
   for everyone: a feature flag whose default is on, a switch wired backwards,
   a flag committed as true while a comment says it ships dark.
6. **Dev setup:** local-only settings committed into the shipped path: debug
   enabled, localhost URLs with no override, throwaway credentials or tokens
   used as fallbacks, test endpoints. Report them when production would run
   with them; a default that is off, or a value read from the environment
   with a safe fallback, is fine.
