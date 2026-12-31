# git.cr

[![CI](https://github.com/OrelSokolov/git.cr/actions/workflows/ci.yml/badge.svg)](https://github.com/OrelSokolov/git.cr/actions/workflows/ci.yml)
[![Release](https://github.com/OrelSokolov/git.cr/actions/workflows/release.yml/badge.svg)](https://github.com/OrelSokolov/git.cr/actions/workflows/release.yml)

Crystal bindings to **libgit2 2.x**: repositories, commits, branches, merges,
diffs and patch files, fetch/pull/push — as pure C API calls. No git CLI,
no shelling out: everything happens inside your binary through libgit2.

> ⚠️ Targets the libgit2 **2.0 ABI** (a git `git_oid` layout change makes it
> incompatible with 1.x builds). Not production-hardened yet.

## Requirements

- Crystal >= 1.10
- libgit2 >= 2.0:
  - macOS: `brew install libgit2`
  - Linux: build libgit2 2.x (distro packages are usually 1.x — see below)
  - Windows (msvc targets): build a static `git2.lib` with cmake and pass
    `--link-flags "/LIBPATH:<dir>"` — the pkg-config hint in the `Link`
    annotation is ignored on Windows, `cl.exe` links plain `git2.lib`

The library calls `git_libgit2_init` at require time, so no manual
initialization is needed. CI runs the full spec suite on Linux, macOS and
Windows.

## Installation

```yaml
dependencies:
  git2:
    github: OrelSokolov/git.cr
```

```sh
shards install
```

## Quick tour

```crystal
require "git2"

sig = Git2::Signature.now("Oleg", "oleg@example.com")

# create / open / clone
repo = Git2::Repository.init("/tmp/demo")
repo = Git2::Repository.open("/tmp/demo")
repo = Git2::Repository.clone("https://github.com/user/repo.git", "/tmp/repo")

# status & commit
repo.status.each { |entry| puts entry }          # like `git status`
File.write("#{repo.workdir}/a.txt", "one\n")
repo.add("a.txt")                                # or repo.add_all
commit = repo.commit("first", author: sig)       # => Git2::Commit
puts commit.oid, commit.message, commit.time

# history & branches
repo.commits.map(&.message)                      # like `git log`
repo.create_branch("feature")
repo.checkout("feature")
repo.current_branch                              # => "feature"
repo.branches(:all).map(&.name)

# merge (returns :up_to_date / :fast_forward / :merged)
result = repo.merge("feature", author: sig)
begin
  repo.pull("origin", "main", author: sig)       # fetch + merge
rescue ex : Git2::MergeConflictError
  ex.paths.each { |path| fix_conflicts_in(path) } # or repo.abort_merge
  repo.add(ex.paths)
  repo.commit("resolve conflicts", author: sig)   # merge parents picked up
end
repo.push("main", "origin")

# diffs & patch files — no console git needed
diff = repo.diff(:workdir)   # unstaged; also :index (staged) and :head (all)
puts diff.patch_text         # unified diff
diff.save("changes.patch")   # plain file, valid git format
repo.apply_patch("changes.patch")               # like `git apply`
```

## Patches from your changes

`diff(:head)` includes untracked files and their content, so a saved patch
covers new files too. Apply it anywhere — in the same repo, a fresh clone,
or another machine — with `Repository#apply_patch` / `#apply_patch_data`
(`:workdir` by default, `:index` / `:both` also supported).

## Authentication

```crystal
creds = Git2::Credentials.userpass("user", "token")   # https / basic auth
creds = Git2::Credentials.ssh_agent("git")            # ssh via agent
repo = Git2::Repository.clone(url, path, credentials: creds)
repo.pull("origin", "main", credentials: creds)
repo.push("main", "origin", credentials: creds)
```

## Static linking (git inside the binary)

The default link is dynamic (`libgit2.dylib`/`.so` via pkg-config). Static
linking works too — **verified on macOS/arm64 with libgit2 2.0.0** — but the
naive `LIBRARY_PATH=… crystal build` fails, for two reasons:

- macOS `ld` searches for `libgit2.dylib` in **all** paths before any `.a`
  (default `search_dylibs_first`), so the Homebrew dylib always wins;
- libgit2's amalgamated build can't mix builtin SHA headers with OpenSSL's
  (symbol redefinitions), and its GSSAPI (Negotiate) code pulls in Heimdal
  symbols that a plain link can't resolve.

The fix is to hand the linker the archive by absolute path through a
pkg-config shim:

```sh
# 1) local-transport-only build (file:// and paths; zero external deps)
curl -sL https://github.com/libgit2/libgit2/archive/refs/tags/v2.0.0.tar.gz | tar xz
cmake -S libgit2-2.0.0 -B lg2-static -DCMAKE_BUILD_TYPE=Release \
      -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTS=OFF \
      -DUSE_SSH=OFF -DUSE_HTTP=OFF -DUSE_SHA256=Builtin
cmake --build lg2-static --parallel

# 2) pkg-config shim — absolute .a path bypasses the dylib-first search
mkdir pc
cat > pc/libgit2.pc <<EOF
libdir=$PWD/lg2-static
Name: libgit2
Description: libgit2 (static)
Version: 2.0.0
Libs: \${libdir}/libgit2.a -lz -liconv
EOF

# 3) build
PKG_CONFIG_LIBDIR=$PWD/pc crystal build app.cr -o app
```

The result has **no libgit2 dependency** (`otool -L` shows only system
`libz`/`libiconv` plus Crystal's own `libgc`) — the git engine is inside
the binary, and the git CLI is never needed.

To keep the network transports, build with
`-DUSE_SSH=libssh2 -DUSE_HTTPS=OpenSSL -DUSE_AUTH_NEGOTIATE=OFF` and add
`-lssh2 -lssl -lcrypto` to `Libs:`. Git still lives inside the binary;
TLS/SSH come from the usual shared libraries (verified with a live
https clone of a GitHub repo). A 100% self-contained binary with network
support would also require static libssh2/OpenSSL — impractical on macOS.

## API surface

| Area | Methods |
|------|---------|
| Repository | `init`, `open`, `clone`, `path`, `workdir`, `bare?`, `close` |
| History | `commits`, `each_commit`, `lookup`, `head_commit`, `head_oid` |
| Staging | `add`, `add_all`, `remove` (index-only, like `git rm --cached`), `index` |
| Status | `status` (Enumerable), `StatusEntry#untracked?/staged_new?/...` |
| Branches | `branches`, `branch`, `create_branch`, `delete_branch`, `checkout`, `current_branch` |
| Merge | `merge`, `pull`, `abort_merge`, `state_cleanup`, `reset_hard` |
| Diff/Patch | `diff(:workdir/:index/:head)`, `Diff#patch_text`, `#save`, `#stats_text`, `#apply` |
| Apply | `apply_patch(path)`, `apply_patch_data(string)` |
| Remotes | `remotes`, `remote`, `add_remote`, `fetch`, `pull`, `push(force:)` |
| Errors | `Git2::Error` (code + libgit2 message), `Git2::MergeConflictError` |

## Not covered yet

SHA-256 repositories, submodules, rebase/stash/cherry-pick, worktrees,
config editing, credentials callbacks beyond the built-in helpers. The raw
`LibGit` lib is available for anything else — struct layouts are
ABI-verified against the libgit2 2.0 headers.

## License

MIT
