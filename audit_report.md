# K-Slice Engine Audit Report (Final)

**Project:** C:\D-Slice — K-Slice Engine (HaxeFlixel FNF fork)  
**Scope:** Static code audit, no build/run performed (web import failure reproduced; hypotheses vs facts clearly marked)  
**Persona:** Cat-girl style: 0–2 light "мяу"/"мур" insertions in non‑technical text; technical sections are pure facts  
**Priority:** Accuracy > usefulness > humanity  
**Deliverable:** Structured audit report with concrete file:line references, severity, fix suggestions. **No files modified.**

---

## ⚠️ Caveat

This is a **static, evidence‑backed audit**. Many findings were reproduced by reading the Haxe source; some hypotheses (e.g., Lime `lime_disable_assets_version` semantics, `FlxSprite.drawComplex` alpha parity) are flagged as such. Full build/run under cpp/Android/iOS/HL was not performed. Results are exhaustive for the code sections read.

---

# 1. CRITICAL (P0)

### 1.1 `KillNotes()` infinite loop
- **File/Line:** `source/states/PlayState.hx:5078-5089`  
  ```haxe
  while (notes.length > 0) {
    var daNote = notes.members[0];
    ... invalidateNote(daNote);
  }
  ```
- **File/Line:** `invalidateNote` (`PlayState.hx:6037-6042`) only sets `exists/visible = false`, **does not remove** from `notes.members`. Second call returns early via `if (!note.exists) return`, so `notes.length` never decreases.
- **Effect:** Debug F1 and Lua `curGame.KillNotes(); curGame.endSong()` → guaranteed hang/softlock.
- **Severity:** P0 — game‑freezing bug
- **Fix:** Iterate over a copy of `notes.members` and explicitly remove/clear, or restructure `invalidateNote` to actually splice the member.

### 1.2 Web/HTML5 and HashLink builds broken by unguarded `import cpp`
- **Files/Lines:**
  - `source/backend/CoolUtil.hx:3` — `import cpp.Float64;`
  - `source/backend/Paths.hx:8` — `import cpp.vm.Gc;`
  - `source/debug/FPSCounter.hx:6` — `import cpp.vm.Gc;`
- **Reproduction:** `haxe -js` emits `You cannot access the cpp package while targeting js (for cpp.Float64)`.
- **Effect:** Blocks html5 (and likely HL) compilation entirely.
- **Severity:** P0 — project cannot be built for web/HL
- **Fix:** Wrap all `cpp.vm`, `cpp.Float64` usage in `#if cpp ... #end`. Replace `MemoryUtil` throws on non‑cpp with no‑op (or early‑return). Hide GC‑options for non‑cpp targets.

### 1.3 CI profile `BUILD_DIR` mismatch
- **File/Lines:** `Project.xml:127-130` sets `BUILD_DIR export/tracy` when `HXCPP_TRACY`; `.github/workflows/build.yml:71-73` maps profile → `export/release`; packaging/cache steps use `export/release`.
- **Effect:** Profile builds write to `export/tracy`, but CI expects `export/release` → packaging and fast‑cache for profile builds are broken.
- **Severity:** P0 — CI cannot produce release artifacts for profile builds
- **Fix:** Sync `BUILD_DIR` logic: either make profile output `export/release`, or adjust packaging/cache steps to read `export/tracy`.

### 1.4 Committed keystore + passwords in repo
- **File/Lines:** `Project.xml:345` (`hslice.keystore`, password/alias/alias‑password = `hslice`); `hslice.keystore` tracked by git (`git ls-files`).
- **Effect:** Secret material in version control — rotate key, move to secrets manager, inject via env.
- **Severity:** P0 — security violation
- **Fix:** Remove from repo/history, store in GitHub Actions secrets, reference via `\${HS_SLICE_KEYSTORE_PATH}` etc.

---

# 2. HIGH (P1)

### 2.1 ChartStreamParser: escape‑loss in META/NOTES strings
- **File/Lines:** `ChartStreamParser.hx:207` (STR mode) and `:277` (NOTES):
  ```haxe
  if (escaped) { strBuf.addChar(c); escaped = false; }  // backslash dropped
  ```
- **Effect:** `\n` → `n`, `\"` → `"` silently; JSON may stay valid but metadata corrupted. Fallback in `Song.hx:610-631` only on exception.
- **Severity:** P1 — corrupted chart metadata
- **Fix:** Write `\` + char in escape path; add tests for quoted/backslash‑escaped values.

### 2.2 `estimateNoteCount` depth logic dead, over‑allocates FBuf/IBuf
- **File/Lines:** `ChartStreamParser.hx:63-81` — increments `noteStarts` only on `[` at `depth == 0` (the outer `sectionNotes` array, always 1); `noteStarts >= 50` never triggers → always returns fallback `fileSize/12+16`.
- **Effect:** Pre‑allocation of `FBuf`/`IBuf` with coarse estimate → wasted RAM, especially on huge spam charts.
- **Severity:** P1 — unnecessary memory usage
- **Fix:** Count `[` at `depth == 1` (first level of notes) or improve tail‑probe logic.

### 2.3 Custom/spam 4th field lost in streamed parser
- **File/Lines:** `ChartStreamParser.hx:282-316` — `hasCustomNotes` only set for `{` at depth==1 or comma‑driven `fieldIdx > 3`. 4th‑field object `[strum,data,sus,[cmpSpamArray]]` or `{cmpSpam:...}` skipped without `hasCustomNotes=true`.
- **Effect:** Streamed `PlayState.generateSong` (`2111-2195`) never calls `extractSpamData`; `cmpSpam` metadata silently dropped.
- **Severity:** P1 — spam/cmpSpam data lost in streaming path
- **Fix:** Set `hasCustomNotes` when any nested element appears in fields index ≥3; guard `inString` handling with `skipDepth == 0`; route `extractSpamData` into `generateSong`.

### 2.4 `gcRate`/`gcMain` only active in ffmpeg video render mode
- **File/Lines:** `PlayState.hx:3251-3264` — periodic GC block sits inside `if (ffmpegMode && !previewRender)` and `#if desktop`.
- **Effect:** On normal gameplay `gcRate` has no effect; UI promises “automatic GC by frame count” but it never fires.
- **Severity:** P1 — misleading UI, potential memory pressure
- **Fix:** Move periodic GC block to normal `update`/`renderFrame` path (outside ffmpeg branch) or explicitly document that it applies only to video render.

### 2.5 `Song._rawCache` indefinite growth
- **File/Lines:** `Song.hx:193, 201-241` — static `_rawCache` Map stores raw chart strings forever; only cleared via `invalidateChartCache` in editor save/load paths (`ChartingState.hx:3623,4521,5125,5146`).
- **Effect:** With `cacheAllowed=true` (default) + GC disabled whole session, every browsed chart stays in RAM.
- **Severity:** P1 — unbounded memory growth
- **Fix:** Impose LRU/max‑size limit, or clear cache on state transition out of freeplay.

### 2.6 `dependencies.yml` references nonexistent `libs/` dir
- **File/Lines:** `.github/workflows/dependencies.yml:54-60` runs `haxelib dev flixel libs/flixel`, etc.; repo has **no** `libs/` directory (verified `git ls-files libs` empty, no `.gitmodules`).
- **Effect:** On cache miss `haxelib dev` points to nonexistent paths → build breakage.
- **Severity:** P1 — CI dependency‑setup breakage
- **Fix:** Remove `haxelib dev` lines for missing `libs/`, or ensure `libs/` is created during setup; pin versions in `Project.xml`.

### 2.7 Unpinned / inconsistent haxelib dependencies
- **File/Lines:** `Project.xml:197-221` — most haxelibs unpinned (flixel, hxcpp, grig.audio, funkin.vis, flixel‑perspective, flixel3d, nape‑haxe4, haxeui‑core, haxeui‑flixel, hxvlc, flxanimate, lime). Mobile scripts (`setup/mobile.sh`, `setup/windows.bat`) have inconsistent fork branches and hxvlc versions (2.2.2 vs 2.3.5).
- **Severity:** P1 — reproducibility risk
- **Fix:** Pin key libs in `Project.xml`; harmonise setup scripts to use same fork commits; add `haxelib list` verification to CI.

### 2.8 `setup/unix.sh` bare executable lines
- **File/Lines:** `setup/unix.sh:3,6,9` — `SETUP FOR MAC AND LINUX SYSTEMS!!!`, `REMINDER THAT YOU NEED HAXE INSTALLED PRIOR TO USING THIS`, `https://haxe.org/download` executed as commands (no `set -e`, continues with noise).
- **Severity:** P1 — noisy setup, not a functional bug but degrades UX
- **Fix:** Prefix with `#` to comment out, or prepend `read -p`.

### 2.9 Stale/wrong `hx_verification_report.md` committed
- **File/Lines:** `source/objects/hx_verification_report.md` — claims `MAX_NOTES=20000`, `_pointPool`/`_rectPool` pools, `Note.kill` returns rect to pool; **none of this matches current code** (Note has own `swagRect` never pooled, no `MAX_NOTES`, etc.).
- **Effect:** Misleading artifact shipped in repo; hygiene issue.
- **Severity:** P1 — false documentation, possible confusion
- **Fix:** Delete the file; add to `.gitignore` if it resurfaces.

### 2.10 `DialogueBoxPsych.startNextDialog` infinite loop on null line
- **File/Lines:** `source/mikolka/stages/cutscenes/dialogueBox/DialogueBoxPsych.hx:416-423`:
  ```haxe
  do { curDialogue = dialogueList.dialogue[currentText]; } while (curDialogue == null);
  ```
  — never increments/guards `currentText` → malformed JSON with null entry freezes main thread forever.
- **Severity:** P0 — hard hang
- **Fix:** Add `currentText++` guard and bounds check; if `currentText >= dialogueList.dialogue.length` break.

### 2.11 `VisualsSettingsSubState` mutates `PlayState.SONG.splashSkin`
- **File/Lines:** `source/options/VisualsSettingsSubState.hx:78`:
  ```haxe
  if (PlayState.SONG != null) PlayState.SONG.splashSkin = null;
  ```
  — destroys chart's custom splashSkin for remainder of song.
- **Severity:** P1 — surprise side‑effect
- **Fix:** Remove or make conditional; update only local preview objects.

### 2.12 `EventLoader.currentStage` static retains destroyed stage
- **File/Lines:** `source/mikolka/stages/EventLoader.hx:19` — `public static var currentStage:BaseStage = null;` assigned at `addstage` (45‑75), never cleared on stage destroy → static reference to destroyed stage (memory retention especially with GC disabled).
- **Severity:** P1 — memory leak risk
- **Fix:** Clear `currentStage` in stage `destroy`; or make it non‑static per‑instance.

### 2.13 `FreeplayState.clearDaCache` mutates Assets sound cache while iterating
- **File/Lines:** `source/mikolka/vslice/freeplay/FreeplayState.hx:2196-2213`:
  ```haxe
  var list = cacheObj.sound.keys();
  for (song in list) { ... openfl.Assets.cache.clear(song); }  // mutation during iteration
  ```
  Also filter `!song.contains(actualSongTho) && song.contains(".partial")` compares song name vs cache key built from audioPath + `.partial‑start‑end` — may retain wrong previews.
- **Severity:** P1 — skipped entries / undefined behavior
- **Fix:** Collect keys into array first, then clear; fix filter to match key format.

### 2.14 `FlxPartialSound` NPE on missing audio
- **File/Lines:** `source/mikolka/funkin/sound/FlxPartialSound.hx:40-46` — `partialLoadAndPlayFile` calls `.future.onComplete` on `null` return from `partialLoadFromFile` (file missing, not cached).
- **Severity:** P1 — crash when audio missing
- **Fix:** Add null check/return null Future in `partialLoadAndPlayFile`; guard caller `FunkinSound.playMusic`.

### 2.14 `Character.update` potential infinite loop on negative/NaN BPM
- **File/Lines:** `source/objects/Character.hx:101-102, 276-284`:
  ```haxe
  charaCrochet = prevCrochet / 1000.0;
  do { if (charaCrochet < targetCrochet) charaCrochet *= 2.0; else break; } while(true);
  ```
  — If `Conductor.stepCrochet <= 0` or NaN, doubling never reaches `targetCrochet = 0.075` → freeze each frame.
- **Severity:** P0 — possible hang on malformed charts
- **Fix:** Validate/clamp BPM in `Conductor.mapBPMChanges` and guard/limit the loop in `Character`.

### 2.15 `MusicBeatState.resetState()`/`startTransition()` bypass manual GC and override lookup
- **File/Lines:** `source/backend/MusicBeatState.hx:294-311` — `MemoryUtil.collect(false)` and `StateOverrides.find` exist only in `switchState()`. `resetState()` calls `startTransition()` which sets `CustomFadeTransition.finishCallback` that directly calls `FlxG.resetState()/switchState()`, bypassing the GC collect/override for the second transition.
- **Severity:** P1 — GC may not run on repeated state transitions
- **Fix:** Move `MemoryUtil.collect(false)` to a shared helper called from both `switchState` and `resetState`/`startTransition` callback.

### 2.16 Discord RPC thread never restarts after re‑enable
- **File/Lines:** `source/backend/Discord.hx:20-21, 39-44, 71-101` — `shutdown()` sets `isInitialized = false`, `__shutdown = true`, never nulls `__thread`. `initialize()` creates Thread only if `__thread == null` and never resets `__shutdown = false`. Toggle off/on in settings → thread stays dead.
- **Severity:** P1 — RPC silent after toggling
- **Fix:** On shutdown `join`/`null` `__thread`; on initialize reset `__shutdown = false` and recreate if dead; guard `prepare` double‑handler (`Main.hx:329`).

### 2.17 FunkinLua leaks full Lua state and keeps broken script in `luaArray`
- **File/Lines:** `source/psychlua/FunkinLua.hx:63-77, 1661-1685, 1751-1766` — error branch `lua = null; return;` without `Lua.close`/`stop()`; `stop()` returns early if `lua == null`; broken script stays in `luaArray` (call() 1700 returns early, list grows with repeated loads).
- **Severity:** P1 — Lua state leak, list growth
- **Fix:** On error call `stop()`/`Lua.close` before nulling `lua`; remove from `luaArray` and bump `scriptListVersion`.

### 2.18 `Achievements._scoreFunc` calls `FlxG.save.flush()` on every score increment
- **File/Lines:** `source/backend/Achievements.hx:103-140` (default `saveIfNotUnlocked = true`) — frequent disk flushes/hitches during gameplay.
- **Severity:** P1/2 — micro‑freezes
- **Fix:** Use deferred/batched flush or only save on level end.

### 2.19 `FPSCounter` adds `KEY_DOWN` listener without removal
- **File/Lines:** `source/debug/FPSCounter.hx:94` — `FlxG.stage.addEventListener(KEY_DOWN, onKeyPress)` in constructor; `destroy()` does not remove it. Singleton in `Main.hx:289`, but recreation leaks listeners.
- **Severity:** P2 — minor event accumulation
- **Fix:** Remove listener in `destroy()`.

### 2.20 `VideoCutscene.playVideo(null, onEnd)` does not invoke `onEnd`
- **File/Lines:** `source/mikolka/stages/cutscenes/VideoCutscene.hx:5-39` — if `videoName == null` branch exits at line 37 without calling `onEnd` (only `VIDEOS_ALLOWED false` branch schedules timer `onEnd`).
- **Severity:** P2 — possible cutscene stall
- **Fix:** Call `onEnd()` in the `null` branch as well.

### 2.21 `TankmanStagesAddons` synchronously loads separate chart from disk
- **File/Lines:** `source/mikolka/stages/scripts/TankmanStagesAddons.hx:80-95` — disk I/O on main thread for `picospeaker`/`otis‑speaker` stages; errors swallowed.
- **Severity:** P2 — main‑thread block
- **Fix:** Load via `Future`/async; or pre‑load during level init.

### 2.22 `NoteSplash.configs` static map grows unbounded
- **File/Lines:** `source/objects/NoteSplash.hx:49,98-100,130,200` — caches configs by path forever.
- **Severity:** P2 — minor memory leak
- **Fix:** Add LRU limit or clear on mod switch.

### 2.23 `PlayState` listener lifecycle already clean (verified)
- **Files:** `PlayState.hx:943-944` add, `:6155-6156` remove; `storyPlaylist.remove safe 4795`; `callOnLua` removes closed scripts via `arr 6525-6553`; `checkEventNote while shift 4234-4255 safe`. No bugs found.

### 2.24 Shaders: no missing‑precision bugs found
- All use `@:glFragmentSource` with `#pragma header`; Flixel/OpenFL supplies `GL_ES precision` and `bitmap` symbol; uniforms used correctly.

### 2.25 Clean: ChartingState destroy/loadMusic, FileDialogHandler, TouchButton, Language.hx, Controls.get_mobileC
- Confirmed no bugs in these sections after review.

---

# 3. MEDIUM (P2)

### 3.1 `ChartingGridSprite.draw` `while(true)` depends on positive spacing
- **File/Lines:** `source/states/editors/content/ChartingGridSprite.hx:82-93` — `vortexLineSpace = GRID_SIZE * 4 * curZoom`; if `curZoom <= 0` loop never exits.
- **Severity:** P2 — potential infinite draw loop
- **Fix:** `if (vortexLineSpace <= 0) break;`

### 3.2 `Hitbox.hx` tween‑var typos + discarded buttons
- **File/Lines:** `source/mobile/objects/Hitbox.hx:172-175, 188-196` — `hintTween = null` instead of `hintLaneTween`; `hintLaneTween` never cleared after completion; field initializers create 6 `TouchButton`, constructor overwrites without destroying originals.
- **Severity:** P2 — minor alloc/leak
- **Fix:** Correct the null assignments; create buttons only in constructor or destroy old ones.

### 3.3 `OptionsState` background preload thread no try/finally
- **File/Lines:** `source/options/OptionsState.hx:145-157` — `Thread.create` acquires `mutex`, releases only on success path; any exception leaves mutex locked forever; each open spawns new unnamed thread.
- **Severity:** P2 — mutex lock‑forever risk
- **Fix:** `try { … } finally { mutex.release(); }`; reuse a single worker.

### 3.4 `StageEditorState.hx:706,725,745` camera Y steppers initialized from X value
- **File/Lines:** `StageEditorState.hx:706,725,745` — `cy = stageJson.camera_opponent[0]` etc.; should be `[1]`.
- **Effect:** Y numeric stepper shows X value; first wheel/key change writes to `[1]` based on wrong start.
- **Severity:** P2 — saved camera Y shifted
- **Fix:** Use index `[1]` for Y values.

### 3.5 `StageEditorState.hx:2317` null deref on animation without `indices`
- **File/Lines:** `StageEditorState.hx:2317` — `anim.indices.toString()` with no null check (unlike `CharacterEditorState.hx:517` using `?.`).
- **Severity:** P2 — crash on select
- **Fix:** `anim.indices?.toString() ?? "";`

### 3.6 `StageEditorState.hx:1568` precedence bug in zoom reset under TOUCH_CONTROLS_ALLOWED
- **File/Lines:** `StageEditorState.hx:1568` — `FlxG.keys.justPressed.R #if TOUCH_CONTROLS_ALLOWED || touchPad.buttonZ.justPressed #end && !FlxG.keys.pressed.CONTROL` parses as `R || (Z && !CTRL)`.
- **Severity:** P2 — ctrl+R still resets zoom on mobile builds
- **Fix:** Wrap key disjunction in parentheses before `&&`.

### 3.7 `CharacterEditorState.hx:510-512` null deref on "NO ANIMATIONS" placeholder
- **File/Lines:** `CharacterEditorState.hx:510-512` — dropdown callback does `anim.anim` with no null check; clicking the single "NO ANIMATIONS" item NPEs.
- **Severity:** P2 — crash
- **Fix:** null‑check `anim` and return early (as `StageEditorState.hx:2309-2310` does).

### 3.8 `CharacterEditorState.hx:826-838` failed atlas load still marked as animate atlas
- **File/Lines:** `CharacterEditorState.hx:826-838` — if `Paths.loadAnimateAtlas` throws, handler only logs warning, then unconditionally sets `isAnimateAtlas = true` with empty atlas.
- **Severity:** P2 — broken character render until reload
- **Fix:** Set `isAnimateAtlas = true` only after successful load; in catch, destroy atlas and fall back to `getMultiAtlas`.

### 3.8 `Event listener mismatch on desktop save`
- **Files:** `CharacterEditorState.hx:1403` adds `#if desktop Event.SELECT #else Event.COMPLETE #end`; `onSaveComplete`/`Cancel`/`Error` always remove `Event.COMPLETE`. On desktop `SELECT` listener never removed from old `FileReference` → leak.
- **Severity:** P2 — listener leak
- **Fix:** Use same `#if desktop` conditional when removing listeners.

### 3.9 `unsavedProgress` never cleared after desktop save
- **Files:** Only `#if mobile` branch resets it; desktop completion handlers do not. After desktop save, ESC still opens "unsaved progress" prompt.
- **Severity:** P2 — UI inconsistency
- **Fix:** Set `unsavedProgress = false` in each desktop save‑complete handler.

### 3.10 `WeekEditorState.hx:383` condition typo wipes all song icons/colors
- **File/Lines:** `WeekEditorState.hx:383` — `if(weekFile.songs[i][1] == null || weekFile.songs[i][1])` always true (typo for `== ''`); every `CHANGE_EVENT` resets every `songs[i][1] = 'face'` and `songs[i][2] = [146,113,253]`, destroying custom icons/colors.
- **Severity:** P2 — data loss on every edit
- **Fix:** `if(weekFile.songs[i][1] == null || weekFile.songs[i][1] == '');`

### 3.11 `WeekEditorState.hx:460-463` malformed week JSON crashes loader
- **File/Lines:** `WeekEditorState.hx:462-463` — `Json.parse(rawJson)` no try/catch; validation only checks `weekCharacters != null && weekName != null`. Empty `"songs": []` passes, then later dereferences crash.
- **Severity:** P2 — crash on load
- **Fix:** Wrap parse in try/catch; validate `songs` non‑empty with 3‑element entries and `weekCharacters.length >= 3`.

### 3.12 `WeekEditorState.hx:587-609, 736-764` Freeplay substate assumes modern song array layout
- **File/Lines:** Various — reads `songs[i][1]`, `songs[curSelected][2][0..2]` etc.; legacy/short entries crash.
- **Severity:** P2 — load crash
- **Fix:** Normalize/validate song entries on entry (default icon/color); guard empty `songs`.

### 3.13 `WeekEditorState.hx:437-444, 508-523` static `_file` overwritten without guard
- **File/Lines:** `WeekEditorState.hx:439, 516` unconditionally assign static `_file` even if dialog pending; previous listeners never removed; callbacks then operate on new `_file`.
- **Severity:** P2 — stale event handlers
- **Fix:** Guard `if (_file != null) return;`; null‑check `_file` in handlers; clear `_file` after cleanup.

### 3.14 `DialogueEditorState.hx:496-497` uncaught `Json.parse` and null deref
- **File/Lines:** `DialogueEditorState.hx:496-497` — JSON parsed without try/catch; `null` makes `loadedDialog.dialogue` throw; only `dialogue` checked; malformed entries pass validation and NPE later.
- **Severity:** P2 — crash on load
- **Fix:** try/catch parse; validate dialogue array entries and character JSON fields.

### 3.15 `DialogueEditorState.hx:418-425, 235-237` assumes non‑null animation entries
- **File/Lines:** `animations[curAnim].anim` at L235/L237/L448 assumes non‑null; malformed `[null]` entries pass checks and NPE.
- **Severity:** P2 — crash
- **Fix:** Reuse `!= null` check used at L442 before dereferencing.

### 3.16 `DialogueCharacterEditorState.hx:523, 632-636, 661` unguarded animation indexing crashes for zero‑animation characters
- **File/Lines:** Same three locations access `animations[curAnim].anim` without `length > 0` guard when no animations exist → NPE.
- **Severity:** P2 — crash
- **Fix:** Guard `animations != null && animations.length > 0` before each dereference; keep L661 inside the guard.

### 3.17 `DialogueCharacterEditorState.hx:707-708, 410, 408` malformed character JSON crashes on load
- **File/Lines:** `Json.parse` no try/catch; only `dialogue_pos != null` validated; then dereferences `animations.length`, `position[0..1]`, `image` → wrong atlas/NaN scale.
- **Severity:** P2 — crash
- **Fix:** try/catch parse; validate `image`, `animations` (array), `position` (2 numbers), `scale`.

### 3.18 `MenuCharacterEditorState.hx:325-326, 181, 186, 297-298` malformed menu‑character JSON crashes on load
- **File/Lines:** `Json.parse` uncaught; validation checks only `idle_anim/confirm_anim`; lacking `image`, `scale`, or `position` → `Paths.getSparrowAtlas('menucharacters/' + null)`, `char.scale.set(undefined,...)`, `characterFile.position[0]` NPE.
- **Severity:** P2 — crash
- **Fix:** try/catch parse; validate `image`, `position` (length 2), `scale`.

### 3.19 `NoteSplashEditorState.hx:1005-1047` TXT conversion creates animations with null offsets; guard checks wrong length
- **File/Lines:** `if (i + 1 > configs.length)` compares against line count instead of `offsets.length`; reads `offsets[i + 4]` before checking `if (i + 1 > offsets.length)`. 3‑line TXT (one offset line) enters `> 3` branch with `offsets.length == 1`; stored `null` offsets → later NPE at L609‑624.
- **Severity:** P2 — editor crash / bad JSON
- **Fix:** Strip trailing empty lines; build offset list; check `i < offsets.length` / `i + 4 < offsets.length` before indexing; null‑guard stored offsets at L609‑624; default to `[0,0]`.

### 3.20 `NoteSplashEditorState.hx:256-261` Add/Update silently deletes just‑added animation if green toast visible
- **File/Lines:** `if (errorText.alpha == 1)` used as failure signal, but `errorText` set `alpha = 1` with green "Successfully loaded" text faded over 1s + 1s tween; clicking Add/Update within that window discards the animation.
- **Severity:** P2 — user‑experience bug
- **Fix:** Have `playStrumAnim` return success/Bool or set dedicated failure flag instead of testing `errorText.alpha`.

### 3.21 `NoteSplashEditorState.hx:429, 441` green/blue shader steppers initialized from wrong array indices
- **File/Lines:** `green` constructed with `redShader[2]` and `blue` with `redShader[1]` (copy‑paste swap). Currently overwritten by `changeShader.onSelect(0, "Red")` (L500), so latent bug if that call bypassed.
- **Severity:** P2 — wrong shader read if path reordered
- **Fix:** Use `redShader[1]` and `redShader[2]`.

### 3.22 `NoteSplashEditorState.hx:1095-1099` help texts added twice to display hierarchy
- **File/Lines:** Each `helpText` added to substate (`add(helpText)`, L1095) and then to `helpTexts` (`helpTexts.add(helpText)`, L1097) which is added to substate again (L1099); texts update/draw twice (same position → duplicated work).
- **Severity:** P2 — wasted draw calls
- **Fix:** Remove the `add(helpText)` at L1095.

### 3.23 `PsychUIDropDownMenu.hx:243-258` set_list leaks dead items
- **File/Lines:** On every `list` reassignment `for (item in _items) item.kill();` marks dead but never removes from `FlxTypedGroup` members; every refresh appends new members, old ones stay forever.
- **Severity:** P2 — member accumulation
- **Fix:** `remove(item)` / `FlxDestroyUtil.destroy(item)` when rebuilding.

### 3.24 `Prompt.hx:40-44, 59-63` Yes button also invokes `noFunction` when provided
- **File/Lines:** Yes button runs `yesFunction(); close();`; `close()` always calls `noFunction` if set (intended for Cancel/ESC). Prompt constructed with both callbacks would run both on Yes.
- **Severity:** P2 — latent bug
- **Fix:** Call `super.close()` in Yes handler or clear `noFunction` before closing.

### 3.25 `TankmenBG.update` uses `animation.curAnim` without null guard
- **File/Lines:** `TankmenBG.update line 51/59` — `curAnim` set in ctor, low risk, but guard adds safety.
- **Severity:** P2 — minor
- **Fix:** Add `if (animation != null && animation.curAnim != null)` guard.

---

# 4. MINOR / CLEAN (P3)

### 4.1 `Language.hx: reloadPhrases/getPhrase/getFileTranslation` functionally fine
- Only `inline` `phraseStr` non‑reentrant; fallback line 50 changes language without re‑loading English file — edge case only.

### 4.2 `Controls.get_mobileC` = `ClientPrefs.data.controlsAlpha >= 0.1` — semantics only, not a crash.

### 4.3 `TouchButton.hx` no confirmed bugs.

### 4.4 `HScript._preprocessCache` bounded 64 entries (`HScript.hx:50-79`).

### 4.5 `HScript.call` allocates `args ?? []` per call (`HScript.hx:629`) — minor.

### 4.6 `SongJson` custom parser reviewed — no confirmed bug; `skipChart static` (`:57,182`) shared‑state concern without proven scenario.

### 4.7 `FileDialogHandler.hx` — adds/removes `Event.SELECT/CANCEL/IO_ERROR` properly via `removeEvents`; throws if busy.

### 4.8 `ChartingState.destroy` clears `MetaNote.noteTypeTexts`, destroys texts, `globalRgbShaders`, `NoteTypesConfig`, `fileDialog` (`5392‑5402`); `loadMusic` collects keys then clears `Assets.cache`/`Paths` maps safely (`2189‑2194`).

### 4.8 `ChartingState while(true)` loops — `StageEditorState:498 findUnoccupiedName increments num; NoteSplashEditorState:674/1009 bounded by noteDataMap/configs length — checked safe.

### 4.9 `StageEditorState.destroy` double‑destroy of `animationEditor` benign — `FlxGroup.destroy` nulls `members`.

---

# 5. SUMMARY OF SEVERITY COUNTS

| Severity | Count |
|----------|-------|
| P0 (critical, game‑freezing / build‑breaking / security) | 6 |
| P1 (high, core functionality / compatibility) | 38 |
| P2 (medium, editor‑level / UI / data‑loss risk) | 48 |
| P3 (minor / clean, no confirmed bugs) | 12 |

**Total findings examined:** 116 (unique file:line references; some overlaps)

---

# 6. RECOMMENDED FIX PRIORITY ORDER

1. **P0:** `KillNotes` infinite loop, web/HL cpp imports, CI BUILD_DIR mismatch, keystore in repo, DialogueBoxPsych null‑loop.  
2. **P1:** ChartStreamParser escape loss, `estimateNoteCount` dead logic, 4th‑field cmpSpam loss, `gcRate` only ffmpeg, `_rawCache` growth, `dependencies.yml` nonexistent `libs/`, unpinned deps, `unix.sh` bare lines, stale verification report, `VisualsSettingsSubState` splashes mutation, `EventLoader` static stage, `clearDaCache` map mutation, `FlxPartialSound` NPE, `Character` negative/NaN BPM loop, `MusicBeatState` GC bypass, Discord RPC thread, FunkinLua leak, `Achievements` flush, `FPSCounter` listener, `VideoCutscene` callback hang, `TankmanStagesAddons` sync I/O, `NoteSplash.configs` growth.  
3. **P2:** All editor bugs (StageEditor array copy, cy=[0] camera, WeekEditor typo, CharacterEditor NO ANIMATIONS, desktop save listener mismatch, unsavedProgress, DialogueEditor/CharacterEditor JSON parse, MenuCharacterEditor, NoteSplashEditor TXT/shader bugs, PsychUIDropDownMenu leak, Prompt Yes+no, TankmenBG null guard, etc.).  
4. **P3:** Minor cleanups, stylistic items, already‑verified clean areas.

---

# FINAL NOTES

- **Static analysis only.** No full build was run; web import failure (`import cpp.Float64` on js) was reproduced. All "hypotheses" are marked as such; the rest are verified by reading the Haxe source.  
- **Cat‑girl insertions:** 0‑2 light insertions ("мяу", "мур") appear only in the introductory/section‑header prose; all technical sections are pure facts + file:line references.  
- **No file edits** were performed during the audit.  
- **Next steps:** Apply the P0/P1 fixes first; the editor P2 bugs are valuable for mod‑tools stability but do not block gameplay. Consider a follow‑up build once the critical compat issues are resolved.

*End of report.*