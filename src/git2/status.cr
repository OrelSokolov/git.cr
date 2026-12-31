module Git2
  # One file status entry (`Repository#status`).
  struct StatusEntry
    getter path : String
    # Raw `git_status_t` bitmask — compare with `Git2::STATUS_*` constants.
    getter flags : Int32

    def initialize(@path : String, @flags : Int32)
    end

    def staged_new? : Bool
      (flags & LibGit::STATUS_INDEX_NEW) != 0
    end

    def staged_modified? : Bool
      (flags & LibGit::STATUS_INDEX_MODIFIED) != 0
    end

    def staged_deleted? : Bool
      (flags & LibGit::STATUS_INDEX_DELETED) != 0
    end

    def staged_renamed? : Bool
      (flags & LibGit::STATUS_INDEX_RENAMED) != 0
    end

    def unstaged_modified? : Bool
      (flags & LibGit::STATUS_WORKDIR_MODIFIED) != 0
    end

    def unstaged_deleted? : Bool
      (flags & LibGit::STATUS_WORKDIR_DELETED) != 0
    end

    # File exists in the working directory only (not tracked).
    def untracked? : Bool
      (flags & LibGit::STATUS_WORKDIR_NEW) != 0
    end

    def conflicted? : Bool
      (flags & LibGit::STATUS_CONFLICTED) != 0
    end

    def ignored? : Bool
      (flags & LibGit::STATUS_IGNORED) != 0
    end

    def to_s(io : IO) : Nil
      io << path << " ("
      first = true
      {% for pair in {
                       {"staged_new?", "new in index"}, {"staged_modified?", "modified in index"},
                       {"staged_deleted?", "deleted in index"}, {"staged_renamed?", "renamed in index"},
                       {"unstaged_modified?", "modified"}, {"unstaged_deleted?", "deleted"},
                       {"untracked?", "untracked"}, {"conflicted?", "conflicted"}, {"ignored?", "ignored"},
                     } %}
        if {{pair[0].id}}
          io << ", " unless first
          first = false
          io << {{pair[1]}}
        end
      {% end %}
      io << ")"
    end
  end

  # Working directory status (`Repository#status`) — like `git status --porcelain`.
  class Status
    include Enumerable(StatusEntry)

    getter raw : LibGit::Status

    def initialize(@raw : LibGit::Status)
    end

    def self.workdir(repository : Repository, include_ignored = false) : Status
      opts = LibGit::StatusOptions.new
      Git2.check LibGit.git_status_options_init(pointerof(opts), LibGit::STATUS_OPTIONS_VERSION)
      opts.flags = LibGit::STATUS_OPT_INCLUDE_UNTRACKED | LibGit::STATUS_OPT_RECURSE_UNTRACKED_DIRS
      opts.flags |= LibGit::STATUS_OPT_INCLUDE_IGNORED if include_ignored
      out_ptr = Pointer(LibGit::Status).malloc(1)
      Git2.check LibGit.git_status_workdir(out_ptr, repository.raw, pointerof(opts)), "git_status_workdir"
      new(out_ptr[0])
    end

    def each(& : StatusEntry ->) : Nil
      count = LibGit.git_status_entrycount(@raw)
      count.times do |i|
        entry = LibGit.git_status_byindex(@raw, i)
        next if entry.null?
        path = entry_path(entry.value)
        next unless path
        yield StatusEntry.new(path, entry.value.status.to_i32)
      end
    end

    def paths : Array(String)
      map(&.path)
    end

    def clean? : Bool
      LibGit.git_status_entrycount(@raw) == 0
    end

    private def entry_path(entry : LibGit::StatusEntry) : String?
      {% for field in %w(index_to_workdir head_to_index) %}
        if (delta = entry.{{field.id}}) && !delta.null?
          {% for side in %w(new_file old_file) %}
            if (p = delta.value.{{side.id}}.path) && !p.null?
              return String.new(p)
            end
          {% end %}
        end
      {% end %}
      nil
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Status)
        LibGit.git_status_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
