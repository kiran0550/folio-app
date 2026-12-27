# Folio

Folio is a native Mac app for asking questions about local documents. It runs Qwen3 4B with llama.cpp on the CPU. The model runs inside Folio. No API key, Ollama installation or separate server is required.

## Run the installed app with live logs

If Folio is already open, finish your session and quit with Command-Q. Quitting clears your chat. Open Terminal and run these commands on this Mac.

```bash
cd "$HOME/Documents/Code/host-llm-locally"
bash run.sh
```

On another Mac, change the first line to the folder containing this README. Keep Terminal open while you use Folio. Double-clicking Folio.app in Finder also launches the app, but you won't see its output in Terminal.

1. Click **Add documents** and choose files stored outside cloud folders.
2. Ask a complete question or choose a suggested prompt. The first question loads the model. Later questions reuse it.
3. Expand **View excerpts** to compare citations with the original passages.
4. Use **Clear chat** to keep documents loaded or **Clear session** to remove them too. Changing the file set clears the chat.
5. Quit with Command-Q to release the model and return to the shell.

### Read the logs

Look for lines marked `[Folio]`. Timestamps are in UTC. Here is part of a successful test run.

```text
2026-12-27T02:53:23Z [Folio] Extracting PDF pages=1
2026-12-27T02:53:23Z [Folio] Document ready passages=1
2026-12-27T02:53:23Z [Folio] Selected excerpts=1 available=1
2026-12-27T02:53:23Z [Folio] Loading Qwen3 4B on CPU
2026-12-27T02:53:23Z [Folio] Processing prompt tokens=138
2026-12-27T02:53:24Z [Folio] Generation complete tokens=16
2026-12-27T02:53:24Z [Folio] Answer ready elapsed=1.60s
```

`available` counts all passages across loaded files. The selected excerpts go into the prompt along with instructions and the question. Generation progress updates every 64 output tokens. Elapsed time covers retrieval through answer completion, including any model load.

Folio writes these events to standard error and creates no log file. The events omit file names, paths, document text, questions and answers. Terminal scrollback can retain activity metadata. macOS may print its own diagnostics separately. For import or question failures, see the app window for details.

## Install the LLM and build from source

Skip this section if Folio.app is already built. A fresh installation requires an Apple silicon Mac, macOS 14 or later, Xcode Command Line Tools, internet access for downloads and several GB of free space.

1. Run `xcode-select -p` in Terminal. If it reports missing tools, run `xcode-select --install` and finish the installer.
2. Change to the project directory containing `setup.sh`. Run the following commands.

```bash
bash setup.sh
bash run.sh --self-test
bash run.sh
```

Setup downloads the llama.cpp b6000 arm64 binaries and headers from GitHub and Qwen3-4B-Q4_K_M.gguf (about 2.5 GB) from Hugging Face. It checks SHA-256 hashes, caches the downloads under `runtime/`, compiles the app and signs it locally. The weights live at `runtime/model.gguf` and are bundled into `Folio.app/Contents/Resources/model.gguf`. You can disconnect from the internet after setup.

The self-test creates a temporary synthetic PDF, extracts text, asks the local model a question and checks the answer and citation. It should end with `[Folio] Self-test passed` and exit. The final command opens the interactive app.

## Rebuild and troubleshoot

- **Source changes** — Quit Folio, run `bash build.sh` for an offline rebuild, then `bash run.sh --self-test`. If the runtime directory is missing, run `bash setup.sh` instead.
- **Checksum failure** — Move the named failed download out of `runtime/` and rerun setup. Do not bypass verification.
- **No live logs** — Launch with `bash run.sh` in a fresh Terminal window. A Terminal session cannot attach to an existing Finder launch.
- **No selectable text** — Use a text-based PDF or run OCR locally before importing.
- **Too much text** — Shorten the question or split large inputs. The model context is 8,192 tokens with up to 768 reserved for output.
- **Verify the build** — Run `codesign --verify --deep Folio.app` and inspect permissions with `codesign -d --entitlements - Folio.app`.

## Privacy

The native app runs Qwen3 4B Q4_K_M in process through llama.cpp on the CPU. It needs no account, server, browser or internet connection. The signed macOS App Sandbox permits read-only access to user-selected files and has no client or server network entitlement. Folio does not save a chat database, extracted text or prompts. The app cannot control macOS services, other software, backups or sync folders. Keep sensitive files outside cloud storage and disconnect networking for device-wide isolation.

## Scope

- Text PDFs, UTF-8 TXT, Markdown and CSV up to 50 MB per file and 2,500 passages each. Image-only pages are skipped. No OCR or spreadsheet calculations.
- Each question is independent. The app splits text into overlapping passages and selects up to eight by keyword relevance. Summary requests starting with “Summar” sample across longer inputs. Some files or details may be missed. Ask about one file at a time for better coverage.
- Answers can contain mistakes. Check excerpts and original files before relying on them.
