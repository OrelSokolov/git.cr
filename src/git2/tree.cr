module Git2
  # A tree object (`Commit#tree`).
  class Tree
    getter raw : LibGit::Tree

    def initialize(@raw : LibGit::Tree, @owned = true)
    end

    def self.lookup(repository : Repository, oid : Oid) : Tree
      raw = oid.raw
      out_ptr = Pointer(LibGit::Tree).malloc(1)
      Git2.check LibGit.git_tree_lookup(out_ptr, repository.raw, pointerof(raw)), "git_tree_lookup"
      new(out_ptr[0])
    end

    def oid : Oid
      Oid.new(LibGit.git_tree_id(@raw).value)
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Tree)
        LibGit.git_tree_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
