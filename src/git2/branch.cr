module Git2
  enum BranchType
    Local  = 1
    Remote = 2
  end

  # A branch (local or remote-tracking).
  class Branch
    getter raw : LibGit::Reference
    getter type : BranchType
    # Short branch name ("main", or "origin/main" for remote-tracking).
    getter name : String

    def initialize(@raw : LibGit::Reference, @type : BranchType)
      @name = String.new(LibGit.git_reference_shorthand(@raw))
    end

    # Commit id the branch points at.
    def target : Oid
      Oid.new(LibGit.git_reference_target(@raw).value)
    end

    # Is this branch currently checked out?
    def head? : Bool
      LibGit.git_branch_is_head(@raw) == 1
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Reference)
        LibGit.git_reference_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
