module Git2
  # :nodoc:
  # Builds a `git_strarray` and keeps the backing memory alive while a
  # libgit2 call runs.
  class StrArrayBuilder
    getter strarray : LibGit::StrArray

    @strings : Array(String)
    @ptrs : Array(UInt8*)

    def initialize(strings : Array(String))
      @strings = strings
      @ptrs = strings.map &.to_unsafe
      @strarray = LibGit::StrArray.new
      @strarray.strings = @ptrs.to_unsafe
      @strarray.count = @ptrs.size
    end

    def to_unsafe : LibGit::StrArray*
      pointerof(@strarray)
    end
  end

  # The staging index of a repository (`Repository#index`).
  class Index
    getter raw : LibGit::Index

    def initialize(@raw : LibGit::Index, @owned = true)
    end

    # Adds a single file (like `git add path`).
    def add(path : String) : Nil
      Git2.check LibGit.git_index_add_bypath(@raw, path), "git_index_add_bypath(#{path})"
    end

    def add(paths : Array(String)) : Nil
      paths.each { |path| add(path) }
    end

    # Adds all changes (like `git add .`), optionally limited to
    # pathspec patterns.
    def add_all(paths : Array(String)? = nil) : Nil
      builder = paths ? StrArrayBuilder.new(paths.not_nil!) : nil
      ptr = builder ? builder.to_unsafe : Pointer(LibGit::StrArray).null
      Git2.check LibGit.git_index_add_all(@raw, ptr, 0, nil, nil), "git_index_add_all"
    end

    def remove(path : String) : Nil
      Git2.check LibGit.git_index_remove_bypath(@raw, path), "git_index_remove_bypath(#{path})"
    end

    # Writes the in-memory index back to disk (`.git/index`).
    def write : Nil
      Git2.check LibGit.git_index_write(@raw), "git_index_write"
    end

    # Writes the index content as a tree object and returns its oid.
    # The index must belong to a repository.
    def write_tree : Oid
      oid = LibGit::Oid.new
      Git2.check LibGit.git_index_write_tree(pointerof(oid), @raw), "git_index_write_tree"
      Oid.new(oid)
    end

    def has_conflicts? : Bool
      LibGit.git_index_has_conflicts(@raw) == 1
    end

    # Paths that have conflicted (unmerged) entries in the index.
    def conflict_paths : Array(String)
      paths = [] of String
      iter_out = Pointer(LibGit::ConflictIterator).malloc(1)
      Git2.check LibGit.git_index_conflict_iterator_new(iter_out, @raw), "git_index_conflict_iterator_new"
      iter = iter_out[0]
      begin
        ancestor = Pointer(LibGit::IndexEntry).null
        ours = Pointer(LibGit::IndexEntry).null
        theirs = Pointer(LibGit::IndexEntry).null
        while LibGit.git_index_conflict_next(pointerof(ancestor), pointerof(ours), pointerof(theirs), iter) == LibGit::GIT_OK
          entry = ours
          entry = ancestor if entry.null?
          entry = theirs if entry.null?
          paths << String.new(entry.value.path) if !entry.null? && !entry.value.path.null?
        end
      ensure
        LibGit.git_index_conflict_iterator_free(iter)
      end
      paths.uniq
    end

    # Drops all conflict (unmerged) entries from the index.
    def clear_conflicts : Nil
      Git2.check LibGit.git_index_conflict_cleanup(@raw), "git_index_conflict_cleanup"
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Index)
        LibGit.git_index_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
