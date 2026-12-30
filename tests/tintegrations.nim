import support/backgroundwindows
import std/exitprocs
import integrations/fixtures/atomicsavefailure
import integrations/fixtures/githubcli
import integrations/fixtures/agentcli
when defined(posix):
  import integrations/fixtures/remotehelper
import integrations/fixtures/kosmolspexec
import integrations/fixtures/moefrontendexec
import integrations/processdescriptors
import integrations/compactsymbols
import integrations/gitprocesslifecycle
import integrations/atomicsaves
import integrations/kosmolsp
import integrations/kosmoupdater
import integrations/githubviewer
import integrations/agentchat
import integrations/kosmoprocesses
import integrations/moefrontendwork
import integrations/kosmocliopen
import integrations/kosmoterminalenvironment
import integrations/kosmotmux
import integrations/kosmoterminalinput
import integrations/nativewindowactivation
import integrations/nativekosmokeys
import integrations/nativewindowlifecycle
import integrations/resourcelifetimes

when isMainModule:
  if getProgramResult() != 0:
    quit(getProgramResult())
