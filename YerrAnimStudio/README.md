# YerAnimStudio

Python + PyQt6 desktop tool for editing IW4X `.iw4xAnim` binary animations and CoD `.XANIM_EXPORT` source files.

## Features

- **v3 `.iw4xAnim` binary reader/writer** — byte-perfect round-trip
- **Full synchronized trim** — properly trims all bone types (rotations, translations, static data) using the Greyhound decoder logic
- **Asset rename** — safely renames animations for use in your mod
- **Notetrack frame editor** — double-click to edit notetrack positions
- **Timeline widget** — scrubber with trim range handles and notetrack markers
- **`.XANIM_EXPORT` full support** — parse, trim frames, fix scale (cm→inches), zero view bones, save
- **Format auto-detect** — by extension or magic bytes

## Installation

```bash
pip install PyQt6
python yer_anim_studio.py
```

## Files

- `yer_anim_studio.py` — main PyQt6 application
- `iw4xanim_v3.py` — v3 binary reader/writer
- `trim_new.py` — **the working full trim** (create-new approach)
- `trim_full.py` — stage-aware trim (in-place approach)
- `trim_v3.py` — legacy partial trim
- `parser.py` — file dispatcher (v3 vs source format)
- `xanim_parser.py` — .XANIM_EXPORT parser
- `cast_parser.py` — .cast file parser  
- `timeline_widget.py` — timeline UI widget
- `IW4XANIM_FORMAT.md` — complete format specification

## The Trim Approach

The `create-new` trim (`trim_new.py`) builds a fresh v3 animation containing only
the trimmed portion, rather than modifying the source. Key steps:

1. Decode source into per-bone per-frame data (translations as floats, rotations as int16 quats)
2. Filter each bone's keyframes to `[start_frame, end_frame]`
3. **ENSURE every bone has a keyframe at frame 0** (critical engine requirement)
4. Re-quantize translations with fresh min/size ranges calibrated to the trimmed data
5. Preserve static rotations/translations unchanged
6. Rebuild all 5 data buffers in Greyhound's stage order
7. Recalculate `frequency = framerate / num_frames`
8. Filter notetracks to trim range + always keep 'end' at new last frame

## Format Discovery

See `IW4XANIM_FORMAT.md` for the complete v3 format specification, discovered
by reverse-engineering the Greyhound decoder (Scobalula/Greyhound on GitHub,
GPL 3.0) which implements the actual game engine's read logic.

## Credits

- Greyhound (Scobalula) — the actual decoder logic used
- IW4X team — the runtime and asset system
- PyCoD — reference for related CoD asset formats

Built by Luca ("Yerr by Maj") with Claude.
