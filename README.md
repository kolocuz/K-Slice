Introduction

Welcome to K-Slice (a fork of H-Slice + JS Engine and D-Slice, built on P-Slice / Psych Engine), a Friday Night Funkin' engine heavily optimized for loading and playing massive charts (millions of notes) with minimal RAM usage and stable FPS.
Note: An AI assistant is used for low-level optimizations and refactoring, with all changes manually reviewed and tested.

Key Optimizations

• Streaming Chart Parser (FBuf / IBuf): Parses charts directly into flat typed buffers without boxing, reducing RAM usage by 4–5x on massive files.
• Spam & Render Culling: Note compression (cmpSpam), overlapped note hiding, per-frame spawn time budgets, and bulk note skipping.
• Zero-Allocation Hot Paths: Object pooling (NoteGroup, PopupGroup), cached UI updates, and manual GC control during gameplay.
• Multi-Threaded Offline Renderer: Built-in asynchronous FFmpeg frame piping for smooth 60/120+ FPS video renders on any hardware.

Building


Dependencies

• Git
• Haxe 4.3.6
• (Windows) Microsoft Visual Studio Community (with VC.Tools.x86.x64 and Windows10SDK)
• (Linux) VLC (libvlc-dev, libvlccore-dev)

Setup & Compile

1. Run the setup script from the setup/ folder:
	• setup/Windows.bat (Windows)
	• setup/Unix.sh (Linux / macOS)
2. Link the custom libraries from the libs/ directory:sh
haxelib dev flixel libs/flixel
haxelib dev flxanimate libs/flxanimate
haxelib dev funkin.vis libs/funkin.vis
haxelib dev grig.audio libs/grig.audio
Используйте код с осторожностью.
3. Build the game:sh
lime test windows -release
Используйте код с осторожностью.

License

Distributed under the Apache License 2.0. See LICENSE for more information.