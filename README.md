# ccpm

A package manager for [ComputerCraft](https://tweaked.cc) computers in Minecraft. Install programs and libraries with one command, with versions and dependencies handled for you.

```
> ccpm update
package list updated, 3 packages
> ccpm install chestview
  args 1.1.0  (needed by another package)
  chestview 1.0.0
install? [y/N] y
done
> chestview --search iron
```

## Install

On a computer in game (the server needs the http api turned on):

```
wget run https://raw.githubusercontent.com/triagesouth/ccpm/main/install.lua
```

That puts `ccpm` in `/bin` and adds `/bin` to the shell path in `startup.lua`.

## Commands

| | |
| --- | --- |
| `ccpm update` | download the package list |
| `ccpm search [word]` | find packages |
| `ccpm info <package>` | versions and what they need |
| `ccpm install <pkg>[@range]` | install, e.g. `ccpm install args@^1.0` |
| `ccpm upgrade` | update everything you installed (within the range you asked for) |
| `ccpm remove <package>` | remove it, plus dependencies nothing needs anymore |
| `ccpm list` | what's installed |

`-y` skips the question, `--force` removes a package even if another one needs it.

## How it works

- **Versions** follow semver. Ranges work like in npm: `^1.2`, `~1.2.3`, `>=1.0 <2.0`, `1.x || 2.x`. Prereleases are only picked if you ask for them.
- **Dependencies** are solved with backtracking: it tries the newest versions first and steps back when a choice leads to a conflict. If nothing works it tells you which package and which ranges clash.
- **Downloads** are checked against the size and an Adler-32 checksum from the package list. Everything is downloaded before anything is written, so a failed download leaves the old version alone.
- Packages go to `/lib/<name>/`, programs get a small launcher in `/bin`. What's installed is kept in `/.ccpm/state.json`.

ComputerCraft has no json parser that works everywhere and no hash functions, so ccpm brings its own (`src/ccpm/json.lua`, `src/ccpm/checksum.lua`).

## Packages

| | |
| --- | --- |
| `args` | argument parsing for programs (1.0.0, 1.1.0) |
| `log` | logging to screen and file with levels and rotation |
| `chestview` | shows what's in a chest next to the computer |

Libraries are loaded with `require` after adding `/lib` to the path:

```lua
package.path = "/lib/?.lua;/lib/?/init.lua;" .. package.path
local args = require("args")
```

### Adding a package

Put the files in `packages/<name>/<version>/`, list the version in `packages/<name>/package.json`, add the name to `PACKAGES` in `build.lua` and run the build. It fills in sizes, checksums and download links.

## Development

```
lua build.lua        # writes dist/ccpm.lua and registry/index.json
lua tests/run.lua    # 41 tests, runs on lua 5.2, 5.3 and 5.4
```

The tests run outside of Minecraft: everything that touches files or the internet goes through a small platform object (`src/ccpm/platform_cc.lua` in game, `tests/fake_platform.lua` in the tests). One test loads the built `dist/ccpm.lua` with fake ComputerCraft apis and installs packages from the real registry.

## License

MIT
