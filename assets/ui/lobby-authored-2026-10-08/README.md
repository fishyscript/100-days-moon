# Authored lobby UI snapshots

These native Roblox model backups preserve the artist's fonts, colors, images,
and layout. They contain no implementation scripts.

- `OriginalLobbyUIs.rbxm`: both original StarterGui roots before integration,
  including all four sample roster rows (14,041 bytes).
- `IntegratedLobbyUIs.rbxm`: disabled `LobbyPlayerList` with one hidden
  `PlayerTemplate`, and `LobbyUITemplates` containing the disabled
  `PlayerBestDayTag` (13,678 bytes).

To restore the integrated artwork, import the model, place `LobbyPlayerList`
under `StarterGui`, and place `LobbyUITemplates` under `ReplicatedStorage`.
Replace existing copies instead of retaining duplicate roots. The runtime
scripts remain under `src/lobby/client`; Rojo preserves authored descendants.
Do not map the snapshot over the live UI: subsequent Studio artwork edits
should continue to survive synchronization.

SHA-256:

```text
OriginalLobbyUIs.rbxm    6786C2314E464B69A3949C9254D58B0765B6A6B882A3D1AD1124452CDA4E51A3
IntegratedLobbyUIs.rbxm  5408B8BBCA0E70642AB17214855B30925B0E44A0461038DBF9773F6C797C0B9A
```

The integrated instances were verified in the lobby's edit mode after Play
testing. These snapshots are local recovery assets; they do not publish the
place or replace a saved full Studio place file.
