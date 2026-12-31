# Crystal bindings to libgit2 2.x — git operations as pure API calls
# (no git CLI, no shelling out).
#
# ```
# repo = Git2::Repository.clone("https://github.com/user/repo", "repo")
# repo.pull("origin", "main")
# repo.diff(:head).save("work.patch")
# repo.push("main")
# ```
require "./git2/lib_git"
require "./git2/error"
require "./git2/oid"
require "./git2/signature"
require "./git2/credentials"
require "./git2/index"
require "./git2/tree"
require "./git2/commit"
require "./git2/branch"
require "./git2/status"
require "./git2/diff"
require "./git2/remote"
require "./git2/repository"

# libgit2 2.x requires git_libgit2_init() before any API call
# (including constant initializers of user code).
LibGit.git_libgit2_init

module Git2
  VERSION = "0.1.0"

  # Linked libgit2 version, e.g. "2.0.0".
  def self.libgit2_version : String
    major = 0
    minor = 0
    rev = 0
    LibGit.git_libgit2_version(pointerof(major), pointerof(minor), pointerof(rev))
    "#{major}.#{minor}.#{rev}"
  end
end
