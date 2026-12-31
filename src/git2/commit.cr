module Git2
  # A commit object.
  class Commit
    getter raw : LibGit::Commit

    def initialize(@raw : LibGit::Commit)
    end

    def self.lookup(repository : Repository, oid : Oid) : Commit
      raw = oid.raw
      out_ptr = Pointer(LibGit::Commit).malloc(1)
      Git2.check LibGit.git_commit_lookup(out_ptr, repository.raw, pointerof(raw)), "git_commit_lookup"
      new(out_ptr[0])
    end

    def oid : Oid
      Oid.new(LibGit.git_commit_id(@raw).value)
    end

    # Full commit message with the trailing newline stripped.
    def message : String?
      ptr = LibGit.git_commit_message(@raw)
      ptr.null? ? nil : String.new(ptr).chomp
    end

    # First line of the commit message.
    def summary : String?
      ptr = LibGit.git_commit_summary(@raw)
      ptr.null? ? nil : String.new(ptr)
    end

    def time : Time
      Time.unix(LibGit.git_commit_time(@raw))
    end

    def time_offset : Int32
      LibGit.git_commit_time_offset(@raw)
    end

    def author : Signature
      Signature.new(LibGit.git_commit_author(@raw), owned: false)
    end

    def committer : Signature
      Signature.new(LibGit.git_commit_committer(@raw), owned: false)
    end

    def parent_count : Int32
      LibGit.git_commit_parentcount(@raw).to_i32
    end

    def parent(index : Int32) : Commit
      out_ptr = Pointer(LibGit::Commit).malloc(1)
      Git2.check LibGit.git_commit_parent(out_ptr, @raw, index), "git_commit_parent"
      new(out_ptr[0])
    end

    def parents : Array(Commit)
      Array.new(parent_count) { |i| parent(i) }
    end

    def tree : Tree
      out_ptr = Pointer(LibGit::Tree).malloc(1)
      Git2.check LibGit.git_commit_tree(out_ptr, @raw), "git_commit_tree"
      Tree.new(out_ptr[0])
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Commit)
        LibGit.git_commit_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
