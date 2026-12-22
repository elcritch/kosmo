version       = "1.1.0"
author        = "Jaremy Creechley"
description   = "Desktop code editor built with Merenda and Moe"
license       = "GPL-3.0"
srcDir        = "src"
bin           = @["kosmo"]

requires "nim >= 2.4.4"
requires "gh:elcritch/merenda == 0.39.0 [terminal, chronos, mermaid]"
requires "gh:fox0430/moe#195dcd8946705eb6a7445bebfc3a18b075576aab"
requires "gh:elcritch/ACPort#devel"
requires "gh:elcritch/dmon-nim >= 0.5.2"
requires "faststreams >= 0.5.1"
