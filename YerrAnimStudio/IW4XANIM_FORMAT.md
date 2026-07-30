# IW4X .iw4xAnim v3 Binary Format — COMPLETE DECODER SPEC

**Source of truth:** Greyhound `src/WraithXCOD/WraithXCOD/CoDXAnimTranslator.cpp` (function `TranslateXAnim`) at github.com/Scobalula/Greyhound, licensed GPL 3.0.

## Bone Groups (from `bone_count[10]` array)

| Index | Our Name | Greyhound Name | Meaning |
|-------|----------|-----------------|---------|
| 0 | no_quat | NoneRotated | No rotation (identity) |
| 1 | half_quat | TwoDRotated | 2D rotation (2 int16/kf, ZW only) |
| 2 | full_quat | NormalRotated | Full 3D rotation (4 int16/kf) |
| 3 | half_quat_no_size | TwoDStaticRotated | 2D rotation, no keyframes (1 constant) |
| 4 | full_quat_no_size | NormalStaticRotated | Full rotation, no keyframes (1 constant) |
| 5 | small_trans | NormalTranslated | Translation w/ min-size quantization (int8) |
| 6 | trans | PreciseTranslated | Translation w/ min-size quantization (int16) |
| 7 | trans_no_size | StaticTranslated | Single translation vec3 |
| 8 | no_trans | NoneTranslated | No translation (identity) |
| 9 | ALL | TotalBoneCount | Total (= sum of 0..4 = sum of 5..8) |

## The Nine Stages

All pointers ADVANCE through the same shared buffers (dataByte, dataShort, dataInt, randomDataByte, randomDataShort).

### Stage 0: NoneRotated - 0 bytes
### Stage 1: TwoDRotated - per bone:
- FrameCount from dataShort (uint16)
- (FC+1)*4 bytes from randomDataShort (2 int16/kf: Z,W)  
- FC+1 bytes from dataByte (frame indices)

### Stage 2: NormalRotated (full_quat) - per bone:
- FrameCount from dataShort (uint16)
- (FC+1)*8 bytes from randomDataShort (4 int16/kf: X,Y,Z,W)
- FC+1 bytes from dataByte (frame indices)

### Stage 3: TwoDStaticRotated - 4 bytes/bone from dataShort
### Stage 4: NormalStaticRotated (fqns) - 8 bytes/bone from dataShort

### Stage 5: NormalTranslated (small_trans) - per bone:
- bone_id (1 byte) from dataByte
- FrameCount from dataShort (uint16)
- 24 bytes (MinVec3+SizeVec3 float32) from dataInt
- (FC+1)*3 bytes from randomDataByte (uint8 xyz)
- FC+1 bytes from dataByte (frame indices)

### Stage 6: PreciseTranslated (trans) - per bone:
- bone_id from dataByte
- FrameCount from dataShort
- 24 bytes MinVec+SizeVec from dataInt
- (FC+1)*6 bytes from randomDataShort (3 uint16 xyz)
- FC+1 bytes from dataByte

### Stage 7: StaticTranslated - 12 bytes/bone from dataInt + 1 byte from dataByte
### Stage 8: NoneTranslated - 1 byte/bone from dataByte

## Encoding

- Rotation: `component = int16 / 32768.0`
- Translation: `x = SizeVec.x * key[0] + MinVec.x`

## CRITICAL PLAYBACK REQUIREMENT (Discovered by trial)

**Every bone with keyframes MUST have a keyframe at frame 0.** This is not documented
anywhere but the engine assumes each bone has a starting pose defined at frame 0.

When trimming, if a bone's keyframes originally started AFTER the trim start_frame:
- The trimmed bone will have no keyframe at frame 0
- Engine crashes/freezes when animation is triggered

Fix: for each bone with keyframes, always insert a keyframe at frame 0 using the
pose from the closest original frame at or before start_frame.

Reference working file: `pullout.iw4xAnim` (47 frames) - every bone in every stage
starts with `indices[0] == 0`.

## Sentinel Marker

Each keyframe list ends with a SENTINEL: `indices[-1] == numframes` (the value equal
to num_frames, NOT numframes - 1). The value stored for this sentinel position in
the value arrays is unused by the engine but should equal the FIRST keyframe's value
to match the original file pattern.

FC (FrameCount) stored in dataShort = count of REAL keyframes = `len(indices) - 1`.

## Frequency Field

`frequency = framerate / num_frames`. Must be recalculated when num_frames changes.

## Notetrack Layout

- Filter notetracks to only those originally in [start_frame, end_frame]
- Remap frame numbers by subtracting start_frame  
- 'end' notetrack: always move to new last frame (numframes - 1), time = 1.0
- All notetrack times = frame / (num_frames - 1)

Piling up unrelated notetracks at frame 0 (e.g. clip-insert sounds during a recock
trim) can trigger engine issues even without crashing outright.
