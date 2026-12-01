# quds_game_flutter

Dedicated Flutter 3D Game Runtime for pure `.quds` games powered by:
- `quds:engine3d` -> rendered at 60 FPS by `QudsGame3DCanvas` with UV-mapped image textures (`QudsTextureCache`)
- `quds:ui` -> rendered declaratively via `QudsSduiRenderer` (`quds_codepush_flutter`)
- `QudsCodePushGameApp` & `launchQudsCodePushGame(...)` -> persistent Ed25519-signed `.qbc` CodePush A/B slots, Delta Patching, Auto-Rollback, and native SFX/BGM audio.

Kept strictly separate from `quds_codepush_flutter` so standard business/SDUI Flutter apps stay lean without 3D game rendering code.
