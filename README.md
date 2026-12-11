Introduction

Welcome to K-Slice , a Friday Night Funkin' engine heavily optimized for loading and playing massive charts (millions of notes) efficiently with minimal RAM usage and stable FPS.
This engine builds upon H-Slice + JS Engine, A-Slice, and P-Slice, combining extreme spam-chart optimizations with V-Slice visuals and quality-of-life features.
I use an AI assistant for coding and low-level optimizations, and I review and test everything myself.

K-Slice Highlights & Optimizations

• Streaming Chart Parser (FBuf / IBuf): Parses massive charts directly into flat typed buffers without object boxing, cutting RAM usage by 4–5x and preventing out-of-memory crashes.
• Archive Chart Loading: Load charts directly from .zip, .7z, and .tar* archives without manual extraction.
• Spam & Render Culling: Note compression (cmpSpam), overlapped note hiding, configurable per-frame spawn time budgets (0–50 ms), and binary-search bulk note skipping.
• Zero-Allocation Hot Paths: Object pooling (NoteGroup, PopupGroup), cached HUD updates, and manual GC control during gameplay.
• Multi-Threaded Video Renderer: Asynchronous FFmpeg frame piping (F9) for smooth 60/120+ FPS renders without freezing the main thread.
• Localization Support: Built-in full Russian localization (ru-RU) with custom Cyrillic font atlas support alongside standard P-Slice languages.

Getting Started

Nightly / automated builds can be downloaded from GitHub Actions (requires a GitHub account) or from the Releases page.
If you want to compile the engine yourself, follow the instructions below.

Building


Dependencies

• Git
• Haxe (4.3.6)
• (Windows-only) Microsoft Visual Studio Community
• (Linux-only) VLC (libvlc-dev, libvlccore-dev)
(Windows) After installing Git, it is recommended to install the MSVC C++ build tools via Command Prompt:
sh
curl -# -O https://download.visualstudio.microsoft.com/download/pr/3105fcfe-e771-41d6-9a1c-fc971e7d03a7/8eb13958dc429a6e6f7e0d6704d43a55f18d02a253608351b6bf6723ffdaf24e/vs_Community.exe
vs_Community.exe --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows10SDK.19041 -p
Используйте код с осторожностью.

Setup & Compilation

1. Navigate to the setup folder in the root directory and run the setup script for your OS:
	• Windows.bat for Windows
	• Unix.sh for Linux / macOS
2. Link the custom modified libraries located in the libs/ directory:sh
haxelib dev flixel libs/flixel
haxelib dev flxanimate libs/flxanimate
haxelib dev funkin.vis libs/funkin.vis
haxelib dev grig.audio libs/grig.audio
Используйте код с осторожностью.
3. Compile and run the game:sh
lime test <platform> -release
Используйте код с осторожностью.
(Replace <platform> with windows, linux, or mac).

Branches

• main — Main stable branch of K-Slice.
• main-dev — Active development branch with the latest optimizations and automated Windows builds.

License

Distributed under the Apache License 2.0. See LICENSE for more information.
