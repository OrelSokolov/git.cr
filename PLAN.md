# git.cr (шарда «git2») — биндинги к libgit2 2.x

> ✅ v0.1 готов: init/open/clone, status, add/commit, log, ветки,
> merge (FF / merge-commit / конфликты / abort), diff, патчи
> (сохранение/применение), fetch/pull/push с авторизацией.
> 18 спеков зелёные, ABI сверен с заголовками.

## Контекст

Нужны «просто связки к гиту»: компилируем бинарник, внутри — libgit2,
никаких вызовов консольного git. Операции: push / pull / merge / diffs /
патчи из изменений как файлы + применение патчей чистыми вызовами API.

## Решения

- **libgit2 2.0** (brew, pkg-config `libgit2`) — C-библиотека самого git;
  ABI 2.0 несовместим с 1.x (`git_oid` стал 33 байта: `type` + `id[32]`,
  `git_buf` = ptr/reserved/size, у `git_time` появилось поле `sign`,
  у `git_remote_callbacks` 16 полей). Поэтому **требование: libgit2 >= 2.0**
  (дистрибутивные пакеты Linux — почти всегда 1.x, в CI собираем из исходников).
- Биндинги (`src/git2/lib_git.cr`) — только нужное подмножество; структура
  за структурой снята с `/opt/homebrew/include/git2/*.h`, все 19 sizeof
  сверены с C-программой (см. `spec` — компиляция + тесты гоняют всё).
- Обёртки — тонкие: `Repository` как входная точка, объекты освобождаются
  в `finalize`/`close`. `git_libgit2_init` вызывается на `require`
  (в 2.0 обязателен до первого вызова, включая константы).
- Кредиты/колбэки: callback через `Box`-паттерн (payload), box держится
  живым локальной переменной на время C-вызова.

## Сценарий патчей

- `diff(:head)` → `GIT_DIFF_INCLUDE_UNTRACKED | SHOW_UNTRACKED_CONTENT` —
  патч покрывает и новые файлы (аналог `git add -N`).
- `Diff#save` пишет обычный unified-diff файл; `Repository#apply_patch`
  читает файл → `git_diff_from_buffer` → `git_apply` (:workdir/:index/:both).

## Merge-семантика

- analysis (`git_merge_analysis`) → `:up_to_date` / `:fast_forward` /
  `:merged`; FF делается вручную: checkout дерева **до** обновления ref
  (иначе SAFE-checkout считает workdir «грязным» относительно нового HEAD
  и не пишет файлы — проверено спекой remote_spec).
- конфликты → `MergeConflictError(paths)`; решение: правим файлы →
  `add` → `commit` (родичи из MERGE_HEAD подхватываются автоматически) →
  state cleanup. Откат: `abort_merge`.

## CI/CD

- **CI** (push/PR): кросс-типчек `--no-codegen` на 6 таргетах (linux ×2,
  darwin ×2, windows-msvc ×2) + полные спеки на Linux (crystal latest и
  1.10), macOS и Windows.
- **CD**: `release.yml` — тег `v*` → spec-гейт на трёх ОС → GitHub Release
  с автогенерируемыми нотами (библиотека бинарники не шлёт, как у net_ssh.cr).
- libgit2 2.0.0 везде собирается из тарбола (дистрибутивные пакеты 1.x,
  у macOS-образа закэширован brew-тап без 2.x бутылки).
- Windows: pkg_config в `@[Link]` игнорируется для msvc-таргетов —
  компилятор линкует просто `git2.lib` через `cl.exe` (проверено
  `--cross-compile`); в джобе собирается статический git2.lib и
  передаётся `/LIBPATH` через `--link-flags`.

## Статическая компоновка — проверено (macOS/arm64, libgit2 2.0.0)

- **Локальный вариант** (`-DUSE_SSH=OFF -DUSE_HTTP=OFF -DUSE_SHA256=Builtin`):
  `libgit2.a` внутри бинаря, в зависимостях только системные libz/libiconv
  и libgc (рантайм Crystal). Полный цикл (push/clone/pull через file://)
  прогнан.
- **Сетевой вариант** (`-DUSE_SSH=libssh2 -DUSE_HTTPS=OpenSSL
  -DUSE_AUTH_NEGOTIATE=OFF`): git внутри, libssh2/libssl/libcrypto —
  динамически; https-клон с GitHub работает.
- Грабли (решены в README-рецепте): ld64 `search_dylibs_first` — dylib из
  brew выигрывает у `.a`, поэтому архив передаётся линкеру абсолютным путём
  через pkg-config-шим (`PKG_CONFIG_LIBDIR`); builtin-SHA + OpenSSL-заголовки
  конфликтуют в амальгамной сборке (SHA от провайдера HTTPS); GSSAPI/Negotiate
  отключается ( Heimdal-символы не резолвятся).

## Дальше (не вошло)

SHA-256 репозитории, submodules, rebase/stash/cherry-pick, worktrees,
конфиг-редактирование, произвольные credential-колбэки, blame/notes/tags.
Сырой `LibGit` доступен для самостоятельного расширения.
