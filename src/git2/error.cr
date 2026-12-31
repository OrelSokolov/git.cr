module Git2
  # Error raised for any failing libgit2 call.
  class Error < Exception
    getter code : Int32

    def initialize(@code : Int32, message : String)
      super(message)
    end
  end

  # Raised by `Repository#merge` / `#pull` when the merge leaves conflicts
  # in the index. Resolve the files, `Repository#add` them and commit.
  class MergeConflictError < Error
    getter paths : Array(String)

    def initialize(@paths : Array(String))
      super(LibGit::GIT_EMERGECONFLICT, "merge produced conflicts in: #{paths.join(", ")}")
    end
  end

  # Raises `Error` unless `code` is a libgit2 success code (>= 0).
  def self.check(code : Int32, context : String? = nil) : Int32
    if code < 0
      raw = LibGit.git_error_last
      message = if raw && !raw.value.message.null?
                  String.new(raw.value.message)
                else
                  "libgit2 error #{code}"
                end
      message = "#{context}: #{message}" if context
      raise Error.new(code, message)
    end
    code
  end
end
