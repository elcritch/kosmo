version       = "1.3.5"
author        = "Jaremy Creechley"
description   = "Desktop code editor built with Merenda and Moe"
license       = "GPL-3.0"
srcDir        = "src"
bin           = @["kosmo"]

requires "nim >= 2.4.4"
requires "gh:elcritch/merenda#fix/release-native-closed-windows [terminal, chronos, mermaid]"
# Pin a tested commit from Moe's develop branch. Atlas 0.17.3 keeps an existing
# checkout on the branch tip it first cloned, which may not match Kosmo's sources.
requires "gh:fox0430/moe#226306d5263c4374fe7714c01c585943210c63ab"
requires "gh:elcritch/ACPort#devel"
requires "gh:elcritch/dmon-nim >= 0.5.2"
requires "faststreams >= 0.5.1"
