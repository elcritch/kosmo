## Keep test windows in the background on Merenda versions that support it.
## Set `MERENDA_BACKGROUND=0` to let them activate.
import std/os

const MerendaBackgroundEnv = "MERENDA_BACKGROUND"
if not existsEnv(MerendaBackgroundEnv):
  putEnv(MerendaBackgroundEnv, "1")
