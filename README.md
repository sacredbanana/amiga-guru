# Amiga Guru

A skill for Amiga software development in the [ChatGPT desktop app](https://learn.chatgpt.com/docs/build-skills), Codex and [Claude](https://claude.com). It gives your assistant a precise library of references and build guidance for AmigaOS 3 (m68k), AmigaOS 4 (PPC), MorphOS (PPC) and other Amiga-like systems.

## What it does

- **Up-to-date API reference**: keeps a local sparse clone of [sacredbanana/AmigaSDK-gcc](https://github.com/sacredbanana/AmigaSDK-gcc) (autodocs, AmigaGuide manuals, examples and SDK headers for OS3, OS4 and MorphOS, no binaries) and, when Docker is available, a copy of every header in the `sacredbanana/amiga-compiler` toolchain images (including the OS3 NDK 3.2, which the SDK repo does not carry). It searches them directly for function signatures, structs, constants and examples, and links every file it cites.
- **Classic books**: recommends the best manual from the [retro-commodore.eu](https://www.retro-commodore.eu/amiga-development/) catalog (ROM Kernel Reference Manuals, Hardware Reference Manual, Intuition Reference Manual, Abacus titles, ARexx...) with direct download links.
- **Real-time 3D graphics**: points to Andrew Tyler's [Amiga Real-Time 3D Graphics](https://amigasourcecodepreservation.gitlab.io/amiga-real-time-3d-graphics) (full book and 68000 sources, CC BY-SA 4.0), Michael Watson's [Frontier: Elite II renderer write-up](http://watsonmw.com/fintro/) and its C source [fe2-intro](https://github.com/watsonmw/fe2-intro) for 3D engines, fixed-point maths, depth sorting and palette tricks.
- **Building and cross-compiling**: verified toolchain settings, Docker images (`sacredbanana/amiga-compiler:m68k-amigaos`, `ppc-amigaos`, `ppc-morphos`), Makefile patterns, native Bebbo GCC setup, and known gotchas such as `-fbaserel` with MUI/BOOPSI and the libnix `errno` link error.

For the full set of headers and to let the assistant build your projects, also [install Docker](#docker-recommended); it takes a few minutes and needs no Amiga toolchain setup.

Once installed and enabled, the assistant can select the skill automatically for Amiga library/API questions, requests for book recommendations or download links, and questions about compiling, Makefiles or linker errors for Amiga targets.

## Installation

### ChatGPT desktop app and Codex

Clone into the shared user skills directory for local use:

```bash
mkdir -p ~/.agents/skills
git clone https://github.com/sacredbanana/amiga-guru.git ~/.agents/skills/amiga-guru
```

For a single Codex project, clone into `.agents/skills/amiga-guru` inside that project instead.

In the ChatGPT desktop app, open **Skills** in the sidebar and look for **Amiga Guru**. Select it with `@` in a prompt, for example: “Use Amiga Guru to explain AllocMem on AmigaOS 3.” In Codex, use `$amiga-guru`. If it does not appear after installation, restart the app.

These are local skill installation instructions; they do not install the skill into ChatGPT on the web or mobile. See OpenAI's [skill guide](https://learn.chatgpt.com/docs/build-skills) for supported locations and [plugin distribution](https://developers.openai.com/plugins/build/plugins).

Already using it in Claude Code? The ChatGPT desktop app can also import skills through **Settings → Import** (or **General → Import other agent setup**). See the [official import guide](https://learn.chatgpt.com/docs/import). Choose one installation method to avoid duplicate entries.

### Claude Code

Clone the repository into your skills directory:

```bash
# For all your projects
git clone https://github.com/sacredbanana/amiga-guru.git ~/.claude/skills/amiga-guru

# Or for a single project
git clone https://github.com/sacredbanana/amiga-guru.git .claude/skills/amiga-guru
```

### Claude.ai

Create a ZIP containing only the committed skill files, then upload it under **Settings → Capabilities → Skills**:

```bash
git archive --format=zip --prefix=amiga-guru/ --output=amiga-guru.zip master
```

Run this from a checkout of this repository. Do not zip a working folder containing `.git/` or the downloaded SDK cache.

## Docker (recommended)

Amiga Guru works without Docker, but it is much more useful with it. Docker runs small, self-contained Linux environments called *containers* from ready-made *images*. The `sacredbanana/amiga-compiler` images hold complete Amiga cross-compilers: GCC, the system headers and libraries, and the SDKs from [AmigaSDK-gcc](https://github.com/sacredbanana/AmigaSDK-gcc), all set up and tested together. You never have to install or configure a toolchain yourself.

With Docker available, the assistant can:

- **Read every header your compiler sees.** The OS3 system headers (NDK 3.2: `exec/`, `dos/`, `intuition/`, `graphics/`, `proto/`...) exist only in the toolchain, not in the SDK repo. Without Docker, OS3 answers rely on the autodocs alone, and the assistant tells you it could not check the headers.
- **Tell you which header a build actually uses.** It records each compiler's include search order for every C runtime (libnix, clib2, ixemul, newlib, clib4), so it can explain why a definition is missing or comes from the wrong file.
- **Build and test your project.** It can compile for AmigaOS 3, AmigaOS 4 and MorphOS and fix the errors itself, with the same toolchain on macOS (Intel or Apple Silicon), Windows and Linux.

If Docker isn't installed, isn't running, or your user isn't allowed to use it, the assistant tells you once, offers to walk you through fixing it, and keeps helping without it in the meantime.

The skill handles the images itself: it downloads only the ones a question needs, checks for updates once a day, and copies just their headers into its cache (33–61 MB per target). Each image takes 1.6–3.3 GB of disk space, and the first download takes a few minutes.

### Installing Docker

**macOS and Windows:** install [Docker Desktop](https://docs.docker.com/get-docker/).

1. Download the installer for your system. On a Mac, choose **Apple Silicon** (M1 and later) or **Intel** to match yours (Apple menu → **About This Mac**).
2. Run it and follow the prompts. On Windows, accept the default of using WSL 2; the installer sets it up.
3. Start Docker Desktop and wait until it says Docker is running. It has to be running whenever the assistant uses Docker; you can set it to start when you log in (**Settings → General**).

Docker Desktop is free for personal use, education and small businesses; larger companies need a paid subscription (see Docker's terms).

**Linux:** install Docker Engine, which is free and needs no desktop app. On Debian or Ubuntu:

```bash
sudo apt install docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
```

Then log out and back in, so you can run `docker` without `sudo`. For other distributions, follow [Docker's instructions](https://docs.docker.com/engine/install/).

**Check that it works:**

```bash
docker run --rm hello-world
```

You should see "Hello from Docker!". You don't need to do anything else: the skill downloads the Amiga images the first time it needs them. To fetch one in advance, for example before going offline:

```bash
docker pull sacredbanana/amiga-compiler:m68k-amigaos    # AmigaOS 3 (also ppc-amigaos, ppc-morphos)
```

## Requirements

- Shell access, `git`, `bash` and a writable skill directory for the SDK cache (without them the skill uses the host's web tools to browse GitHub file by file)
- Network access to GitHub, GitLab, retro-commodore.eu and watsonmw.com
- [Docker](#docker-recommended), recommended: for the complete header cache (the OS3 system headers come only from the toolchain) and for building Amiga projects

The skill uses whichever shell, file-reading and web tools its host provides. A chat with web access alone can provide reference guidance; building requires a local execution environment with the relevant toolchain. It does not assume access to your other chats or project files.

## Repository layout

| Path | Purpose |
|------|---------|
| `SKILL.md` | The skill itself: instructions, build reference and source-matching rules |
| `agents/openai.yaml` | ChatGPT/Codex display metadata; Claude uses the same `SKILL.md` |
| `scripts/sync-cache.sh` | Keeps a shallow, sparse, partial clone of AmigaSDK-gcc in `cache/amigasdk-gcc` (docs, examples and headers only, about 35 MB of git data plus 130 MB of files), rebuilds it when the repo changes, and prints its path |
| `scripts/sync-toolchain-headers.sh` | Pulls the `sacredbanana/amiga-compiler` images if needed (with a daily update check) and copies their headers (and `fd`/`sfd` files) into `cache/toolchain/<target>`, with each compiler's include search order, and prints the path |
| `cache/` | Created on first use; git-ignored, never commit it |

To refresh the caches by hand:

```bash
bash scripts/sync-cache.sh
bash scripts/sync-toolchain-headers.sh m68k-amigaos    # pulls the image if needed (1.5-3.5 GB each)
PULL=never bash scripts/sync-toolchain-headers.sh      # use only images already pulled
```

## License

[MIT](LICENSE) © 2026 Cameron Armstrong (Nightfox)
