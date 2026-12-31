module Git2
  # A git repository — the entry point for every operation.
  #
  # ```
  # repo = Git2::Repository.open("/path/to/repo")
  # repo.status.each { |entry| puts entry }
  # ```
  class Repository
    getter raw : LibGit::Repository

    @index : Index?
    @index_written = false

    def initialize(@raw : LibGit::Repository)
      LibGit.git_libgit2_init
    end

    # Opens an existing repository (workdir or bare path).
    def self.open(path : String) : Repository
      LibGit.git_libgit2_init
      out_ptr = Pointer(LibGit::Repository).malloc(1)
      Git2.check LibGit.git_repository_open(out_ptr, path), "git_repository_open(#{path})"
      new(out_ptr[0])
    end

    # Creates a new repository (like `git init [path]`).
    def self.init(path : String, bare = false) : Repository
      LibGit.git_libgit2_init
      out_ptr = Pointer(LibGit::Repository).malloc(1)
      Git2.check LibGit.git_repository_init(out_ptr, path, bare ? 1u32 : 0u32), "git_repository_init(#{path})"
      new(out_ptr[0])
    end

    # Clones a remote repository (like `git clone url path`).
    # `credentials` are used when the remote requires authentication.
    def self.clone(url : String, path : String, credentials : Credentials? = nil,
                   bare = false, branch : String? = nil) : Repository
      LibGit.git_libgit2_init
      opts = LibGit::CloneOptions.new
      Git2.check LibGit.git_clone_options_init(pointerof(opts), LibGit::CLONE_OPTIONS_VERSION)
      opts.bare = bare ? 1 : 0
      if b = branch
        opts.checkout_branch = b
      end
      fetch_opts = opts.fetch_opts
      callbacks = fetch_opts.callbacks
      box = Credentials.install(pointerof(callbacks), credentials)
      fetch_opts.callbacks = callbacks
      opts.fetch_opts = fetch_opts
      out_ptr = Pointer(LibGit::Repository).malloc(1)
      begin
        Git2.check LibGit.git_clone(out_ptr, url, path, pointerof(opts)), "git_clone(#{url})"
      ensure
        box # keep the credentials box alive for the duration of the call
      end
      new(out_ptr[0])
    end

    # Path of the `.git` directory.
    def path : String
      String.new(LibGit.git_repository_path(@raw))
    end

    # Working directory path, or nil for bare repositories.
    def workdir : String?
      ptr = LibGit.git_repository_workdir(@raw)
      ptr.null? ? nil : String.new(ptr)
    end

    def bare? : Bool
      LibGit.git_repository_is_bare(@raw) == 1
    end

    def close : Nil
      return if @raw.null?
      @index.try &.close
      @index = nil
      raw = @raw
      @raw = Pointer(Void).null.as(LibGit::Repository)
      LibGit.git_repository_free(raw)
    end

    def finalize
      close
    end

    # ----------------------------------------------------------------
    # HEAD / commit history
    # ----------------------------------------------------------------

    def head_unborn? : Bool
      LibGit.git_repository_head_unborn(@raw) == 1
    end

    def head_detached? : Bool
      LibGit.git_repository_head_detached(@raw) == 1
    end

    # Name of the currently checked-out branch, or nil when detached.
    def current_branch : String?
      return nil if head_detached?
      target = head_symbolic_target
      return nil unless target
      target.starts_with?("refs/heads/") ? target["refs/heads/".size..] : nil
    end

    # Commit id HEAD resolves to, or nil when HEAD is unborn.
    def head_oid : Oid?
      return nil if head_unborn?
      oid = LibGit::Oid.new
      code = LibGit.git_reference_name_to_id(pointerof(oid), @raw, "HEAD")
      return nil if code == LibGit::GIT_EUNBORNBRANCH
      Git2.check code, "resolve HEAD"
      Oid.new(oid)
    end

    def head_commit : Commit?
      oid = head_oid
      oid ? Commit.lookup(self, oid.not_nil!) : nil
    end

    def lookup(oid : Oid) : Commit
      Commit.lookup(self, oid)
    end

    # Commits reachable from HEAD, newest first (like `git log`).
    def commits(limit : Int32? = nil) : Array(Commit)
      array = [] of Commit
      each_commit(limit) { |commit| array << commit }
      array
    end

    def each_commit(limit : Int32? = nil, & : Commit ->) : Nil
      return if head_unborn?
      walk_out = Pointer(LibGit::Revwalk).malloc(1)
      Git2.check LibGit.git_revwalk_new(walk_out, @raw), "git_revwalk_new"
      walk = walk_out[0]
      begin
        Git2.check LibGit.git_revwalk_push_head(walk), "git_revwalk_push_head"
        LibGit.git_revwalk_sorting(walk, LibGit::SORT_TIME)
        count = 0
        oid = LibGit::Oid.new
        while LibGit.git_revwalk_next(pointerof(oid), walk) == LibGit::GIT_OK
          yield Commit.lookup(self, Oid.new(oid))
          count += 1
          break if limit && count >= limit
        end
      ensure
        LibGit.git_revwalk_free(walk)
      end
    end

    # ----------------------------------------------------------------
    # Staging (index)
    # ----------------------------------------------------------------

    def index : Index
      @index ||= begin
        out_ptr = Pointer(LibGit::Index).malloc(1)
        Git2.check LibGit.git_repository_index(out_ptr, @raw), "git_repository_index"
        Index.new(out_ptr[0])
      end
    end

    # Stages files (like `git add`).
    def add(path : String | Array(String)) : Nil
      index.add(path)
      index.write
    end

    # Stages all changes (like `git add .`), optionally limited to
    # pathspec patterns.
    def add_all(paths : Array(String)? = nil) : Nil
      index.add_all(paths)
      index.write
    end

    def remove(path : String) : Nil
      index.remove(path)
      index.write
    end

    # Creates a commit from the staged index (like `git commit`).
    # When a merge is in progress, merge parents are picked up
    # automatically. Returns the new commit.
    def commit(message : String, author : Signature? = nil, committer : Signature? = nil) : Commit
      author = author || Signature.default(self)
      raise Error.new(LibGit::GIT_ERROR, "no signature: pass author: or configure user.name / user.email") unless author
      committer = committer || author
      author = author.not_nil!
      committer = committer.not_nil!
      message = message.ends_with?('\n') ? message : "#{message}\n"

      index.write
      tree_oid = index.write_tree
      tree_raw = tree_oid.raw
      tree_out = Pointer(LibGit::Tree).malloc(1)
      Git2.check LibGit.git_tree_lookup(tree_out, @raw, pointerof(tree_raw)), "git_tree_lookup"
      tree = tree_out[0]

      merge_state = LibGit.git_repository_state(@raw) == LibGit::REPOSITORY_STATE_MERGE
      parent_objects = [] of Commit
      if head = head_commit
        parent_objects << head
      end
      if merge_state
        merge_heads.each { |oid| parent_objects << Commit.lookup(self, oid) }
      end
      parent_ptrs = parent_objects.map &.raw

      new_oid = LibGit::Oid.new
      begin
        Git2.check LibGit.git_commit_create(
          pointerof(new_oid), @raw, "HEAD",
          author.raw, committer.raw, nil, message,
          tree, parent_ptrs.size, parent_ptrs.to_unsafe), "git_commit_create"
      ensure
        LibGit.git_tree_free(tree)
      end
      LibGit.git_repository_state_cleanup(@raw) if merge_state
      Commit.lookup(self, Oid.new(new_oid))
    end

    # Commit ids listed in MERGE_HEAD (merge parents of the in-progress
    # merge), empty when no merge is in progress.
    def merge_heads : Array(Oid)
      oids = [] of Oid
      box = Box.box(oids)
      cb = ->(oid : LibGit::Oid*, payload : Void*) do
        Box(typeof(oids)).unbox(payload) << Oid.new(oid.value)
        0
      end
      code = LibGit.git_repository_mergehead_foreach(@raw, cb, box)
      return [] of Oid if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_repository_mergehead_foreach"
      oids
    end

    def merge_in_progress? : Bool
      LibGit.git_repository_state(@raw) == LibGit::REPOSITORY_STATE_MERGE
    end

    # Drops merge/revert state files (MERGE_HEAD, MERGE_MSG, ...).
    def state_cleanup : Nil
      index.clear_conflicts if index.has_conflicts?
      Git2.check LibGit.git_repository_state_cleanup(@raw), "git_repository_state_cleanup"
    end

    # Aborts an in-progress merge (like `git merge --abort`): drops
    # conflict state and resets index/workdir to HEAD.
    def abort_merge : Nil
      index.clear_conflicts if index.has_conflicts?
      Git2.check LibGit.git_repository_state_cleanup(@raw), "git_repository_state_cleanup"
      reset_hard
    end

    # Resets tracked files and the index to HEAD (like `git reset --hard`;
    # untracked files are left alone).
    def reset_hard : Nil
      opts = LibGit::CheckoutOptions.new
      Git2.check LibGit.git_checkout_options_init(pointerof(opts), LibGit::CHECKOUT_OPTIONS_VERSION)
      opts.checkout_strategy = LibGit::CHECKOUT_FORCE
      Git2.check LibGit.git_checkout_head(@raw, pointerof(opts)), "git_checkout_head"
    end

    # ----------------------------------------------------------------
    # Status
    # ----------------------------------------------------------------

    def status : Status
      Status.workdir(self)
    end

    def clean? : Bool
      status.clean?
    end

    # ----------------------------------------------------------------
    # Branches
    # ----------------------------------------------------------------

    # Lists branches: :local (default), :remote or :all.
    def branches(branch_type : Symbol = :local) : Array(Branch)
      flag = case branch_type
             when :local  then LibGit::BranchT::LOCAL
             when :remote then LibGit::BranchT::REMOTE
             when :all    then LibGit::BranchT::ALL
             else
               raise ArgumentError.new("expected :local, :remote or :all, got #{branch_type}")
             end
      iter_out = Pointer(LibGit::BranchIterator).malloc(1)
      Git2.check LibGit.git_branch_iterator_new(iter_out, @raw, flag), "git_branch_iterator_new"
      iter = iter_out[0]
      result = [] of Branch
      begin
        ref_out = Pointer(LibGit::Reference).malloc(1)
        type_out = Pointer(LibGit::BranchT).malloc(1)
        while LibGit.git_branch_next(ref_out, type_out, iter) == LibGit::GIT_OK
          result << Branch.new(ref_out[0], BranchType.new(type_out[0].value))
        end
      ensure
        LibGit.git_branch_iterator_free(iter)
      end
      result
    end

    def branch(name : String) : Branch?
      out_ptr = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_branch_lookup(out_ptr, @raw, name, LibGit::BranchT::LOCAL)
      return nil if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_branch_lookup(#{name})"
      Branch.new(out_ptr[0], BranchType::Local)
    end

    # Creates a branch at the given commit (default: HEAD).
    def create_branch(name : String, from : Commit? = nil) : Branch
      target = from || head_commit
      raise Error.new(LibGit::GIT_EUNBORNBRANCH, "cannot create branch: HEAD has no commits") unless target
      out_ptr = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_branch_create(out_ptr, @raw, name, target.not_nil!.raw, 0)
      raise Error.new(code, "branch '#{name}' already exists") if code == LibGit::GIT_EEXISTS
      Git2.check code, "git_branch_create(#{name})"
      Branch.new(out_ptr[0], BranchType::Local)
    end

    def delete_branch(name : String) : Nil
      b = branch(name)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no local branch '#{name}'") unless b
      begin
        Git2.check LibGit.git_branch_delete(b.not_nil!.raw), "git_branch_delete(#{name})"
      ensure
        b.not_nil!.close
      end
    end

    # Switches the working tree to a local branch (like `git checkout`).
    def checkout(branch_name : String) : Nil
      out_ptr = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_branch_lookup(out_ptr, @raw, branch_name, LibGit::BranchT::LOCAL)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no local branch '#{branch_name}'") if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_branch_lookup(#{branch_name})"
      ref = out_ptr[0]
      begin
        target = LibGit.git_reference_target(ref)
        raise Error.new(LibGit::GIT_ERROR, "branch '#{branch_name}' has no target") if target.null?
        checkout_tree(target.value, "refs/heads/#{branch_name}")
      ensure
        LibGit.git_reference_free(ref)
      end
    end

    # ----------------------------------------------------------------
    # Diff / patches
    # ----------------------------------------------------------------

    # Builds a diff:
    # - :workdir (default) — index vs working directory (unstaged changes)
    # - :index / :staged   — HEAD vs index (staged changes)
    # - :head              — HEAD vs working directory incl. untracked files
    #   (all current changes; use it to build full patch files)
    def diff(scope : Symbol = :workdir) : Diff
      opts = LibGit::DiffOptions.new
      Git2.check LibGit.git_diff_options_init(pointerof(opts), LibGit::DIFF_OPTIONS_VERSION)
      out_ptr = Pointer(LibGit::Diff).malloc(1)

      case scope
      when :workdir
        Git2.check LibGit.git_diff_index_to_workdir(out_ptr, @raw, index.raw, pointerof(opts)), "git_diff_index_to_workdir"
      when :index, :staged
        tree = head_tree
        begin
          tree_ptr = tree ? tree.not_nil!.raw : Pointer(Void).null.as(LibGit::Tree)
          Git2.check LibGit.git_diff_tree_to_index(out_ptr, @raw, tree_ptr, index.raw, pointerof(opts)), "git_diff_tree_to_index"
        ensure
          tree.close if tree
        end
      when :head
        # include untracked files and their content so the patch text
        # covers new files as well
        opts.flags = LibGit::DIFF_INCLUDE_UNTRACKED | LibGit::DIFF_RECURSE_UNTRACKED_DIRS | LibGit::DIFF_SHOW_UNTRACKED_CONTENT
        tree = head_tree
        begin
          tree_ptr = tree ? tree.not_nil!.raw : Pointer(Void).null.as(LibGit::Tree)
          Git2.check LibGit.git_diff_tree_to_workdir_with_index(out_ptr, @raw, tree_ptr, pointerof(opts)), "git_diff_tree_to_workdir_with_index"
        ensure
          tree.close if tree
        end
      else
        raise ArgumentError.new("expected :workdir, :index or :head, got #{scope}")
      end
      Diff.new(out_ptr[0])
    end

    # Applies a patch file (unified diff, as produced by `Diff#save`)
    # to the repository. `location`: :workdir (default), :index, :both.
    def apply_patch(path : String, location : Symbol = :workdir) : Nil
      apply_patch_data(File.read(path), location)
    end

    # Applies a unified diff string (like `git apply`).
    def apply_patch_data(content : String, location : Symbol = :workdir) : Nil
      out_ptr = Pointer(LibGit::Diff).malloc(1)
      Git2.check LibGit.git_diff_from_buffer(out_ptr, content, content.bytesize), "git_diff_from_buffer"
      diff = Diff.new(out_ptr[0])
      diff.apply(self, location)
    end

    # ----------------------------------------------------------------
    # Merge
    # ----------------------------------------------------------------

    # Merges a branch into the current branch (like `git merge`).
    #
    # Returns :up_to_date, :fast_forward or :merged (a merge commit was
    # created; pass `author:` or configure user.name/user.email).
    # Raises MergeConflictError on conflicts — resolve the files,
    # `add` them and `commit` (merge parents are picked up
    # automatically), or `abort_merge`.
    def merge(branch_name : String, author : Signature? = nil, message : String? = nil) : Symbol
      ref_out = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_reference_dwim(ref_out, @raw, branch_name)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no branch '#{branch_name}'") if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_reference_dwim(#{branch_name})"
      ref = ref_out[0]
      begin
        theirs = Pointer(LibGit::AnnotatedCommit).malloc(1)
        Git2.check LibGit.git_annotated_commit_from_ref(theirs, @raw, ref), "git_annotated_commit_from_ref"
        merge_annotated(theirs[0], branch_name, author, message)
      ensure
        LibGit.git_reference_free(ref)
      end
    end

    # ----------------------------------------------------------------
    # Remotes: fetch / pull / push
    # ----------------------------------------------------------------

    # Names of configured remotes.
    def remotes : Array(String)
      array = LibGit::StrArray.new
      Git2.check LibGit.git_remote_list(pointerof(array), @raw), "git_remote_list"
      names = Array.new(array.count.to_i32) { |i| String.new(array.strings[i]) }
      LibGit.git_strarray_dispose(pointerof(array))
      names
    end

    def remote(name : String) : Remote?
      Remote.lookup(self, name)
    end

    # Adds a remote (like `git remote add name url`).
    def add_remote(name : String, url : String) : Remote
      Remote.create(self, name, url)
    end

    # Fetches from a remote using its configured refspecs.
    def fetch(remote_name : String = "origin", credentials : Credentials? = nil) : Nil
      r = remote(remote_name)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no remote '#{remote_name}' (see add_remote)") unless r
      begin
        r.not_nil!.fetch(nil, credentials)
      ensure
        r.not_nil!.close
      end
    end

    # Fetches and merges a remote branch into the current branch
    # (like `git pull remote branch`). Return value is the same as
    # `merge` (:up_to_date / :fast_forward / :merged).
    def pull(remote_name : String = "origin", branch : String? = nil,
             credentials : Credentials? = nil, author : Signature? = nil) : Symbol
      branch ||= current_branch
      raise Error.new(LibGit::GIT_EUNBORNBRANCH, "no current branch; pass branch: explicitly") unless branch
      branch = branch.not_nil!
      r = remote(remote_name)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no remote '#{remote_name}' (see add_remote)") unless r
      begin
        r.not_nil!.fetch(["+refs/heads/#{branch}:refs/remotes/#{remote_name}/#{branch}"], credentials)
      ensure
        r.not_nil!.close
      end

      tracking = "refs/remotes/#{remote_name}/#{branch}"
      oid = LibGit::Oid.new
      code = LibGit.git_reference_name_to_id(pointerof(oid), @raw, tracking)
      raise Error.new(LibGit::GIT_ENOTFOUND, "remote branch not found after fetch: #{tracking}") if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_reference_name_to_id(#{tracking})"

      if head_unborn?
        unborn_ff(Oid.new(oid), branch, author)
        return :fast_forward
      end

      theirs = Pointer(LibGit::AnnotatedCommit).malloc(1)
      raw = Oid.new(oid).raw
      Git2.check LibGit.git_annotated_commit_lookup(theirs, @raw, pointerof(raw)), "git_annotated_commit_lookup"
      merge_annotated(theirs[0], "#{remote_name}/#{branch}", author, "Merge branch '#{branch}' of #{remote_name}")
    end

    # Pushes local branches to a remote (like `git push [remote] [branch]`).
    # Defaults to the current branch and the "origin" remote.
    def push(branches : String | Array(String)? = nil, remote_name : String = "origin",
             credentials : Credentials? = nil, force = false) : Nil
      names = case branches
              when String        then [branches]
              when Array(String) then branches
              when nil
                current = current_branch
                raise Error.new(LibGit::GIT_EUNBORNBRANCH, "no current branch; pass branch names explicitly") unless current
                [current.not_nil!]
              else
                raise ArgumentError.new("branches must be a String, Array(String) or nil")
              end
      raise Error.new(LibGit::GIT_ERROR, "no branch to push") if names.empty?
      r = remote(remote_name)
      raise Error.new(LibGit::GIT_ENOTFOUND, "no remote '#{remote_name}' (see add_remote)") unless r
      begin
        prefix = force ? "+" : ""
        specs = names.map { |b| "#{prefix}refs/heads/#{b}:refs/heads/#{b}" }
        r.not_nil!.push(specs, credentials)
      ensure
        r.not_nil!.close
      end
    end

    # ----------------------------------------------------------------
    # internals
    # ----------------------------------------------------------------

    private def head_symbolic_target : String?
      out_ptr = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_reference_lookup(out_ptr, @raw, "HEAD")
      return nil unless code == LibGit::GIT_OK
      ref = out_ptr[0]
      begin
        target = LibGit.git_reference_symbolic_target(ref)
        target.null? ? nil : String.new(target)
      ensure
        LibGit.git_reference_free(ref)
      end
    end

    private def head_tree : Tree?
      return nil if head_unborn?
      head = head_commit
      return nil unless head
      begin
        head.not_nil!.tree
      ensure
        head.not_nil!.close
      end
    end

    private def checkout_tree(oid : LibGit::Oid, set_head_to : String?) : Nil
      raw = oid
      commit_out = Pointer(LibGit::Commit).malloc(1)
      Git2.check LibGit.git_commit_lookup(commit_out, @raw, pointerof(raw)), "git_commit_lookup"
      commit = commit_out[0]
      begin
        opts = LibGit::CheckoutOptions.new
        Git2.check LibGit.git_checkout_options_init(pointerof(opts), LibGit::CHECKOUT_OPTIONS_VERSION)
        opts.checkout_strategy = LibGit::CHECKOUT_SAFE | LibGit::CHECKOUT_RECREATE_MISSING
        Git2.check LibGit.git_checkout_tree(@raw, commit.as(LibGit::Object), pointerof(opts)), "git_checkout_tree"
        if set_head_to
          Git2.check LibGit.git_repository_set_head(@raw, set_head_to), "git_repository_set_head(#{set_head_to})"
        end
      ensure
        LibGit.git_commit_free(commit)
      end
    end

    private def signature_or_default(author : Signature?, what : String) : Signature
      author || Signature.default(self) || raise Error.new(
        LibGit::GIT_ERROR, "#{what}: no signature: pass author: or configure user.name / user.email")
    end

    private def merge_annotated(theirs : LibGit::AnnotatedCommit, label : String,
                                author : Signature?, message : String?) : Symbol
      heads = Pointer(LibGit::AnnotatedCommit).malloc(1)
      heads[0] = theirs
      analysis = 0
      preference = 0
      Git2.check LibGit.git_merge_analysis(pointerof(analysis), pointerof(preference), @raw, heads, 1), "git_merge_analysis"

      if analysis & LibGit::MERGE_ANALYSIS_UP_TO_DATE != 0
        LibGit.git_annotated_commit_free(theirs)
        return :up_to_date
      end

      if analysis & LibGit::MERGE_ANALYSIS_UNBORN != 0
        begin
          unborn_ff(Oid.new(LibGit.git_annotated_commit_id(theirs).value),
            current_branch || label, signature_or_default(author, "merge"))
        ensure
          LibGit.git_annotated_commit_free(theirs)
        end
        return :fast_forward
      end

      if analysis & LibGit::MERGE_ANALYSIS_FASTFORWARD != 0
        begin
          fast_forward_to(Oid.new(LibGit.git_annotated_commit_id(theirs).value),
            signature_or_default(author, "merge"))
        ensure
          LibGit.git_annotated_commit_free(theirs)
        end
        return :fast_forward
      end

      begin
        merge_opts = LibGit::MergeOptions.new
        Git2.check LibGit.git_merge_options_init(pointerof(merge_opts), LibGit::MERGE_OPTIONS_VERSION)
        checkout_opts = LibGit::CheckoutOptions.new
        Git2.check LibGit.git_checkout_options_init(pointerof(checkout_opts), LibGit::CHECKOUT_OPTIONS_VERSION)
        checkout_opts.checkout_strategy = LibGit::CHECKOUT_SAFE | LibGit::CHECKOUT_RECREATE_MISSING
        Git2.check LibGit.git_merge(@raw, heads, 1, pointerof(merge_opts), pointerof(checkout_opts)), "git_merge"

        if index.has_conflicts?
          raise MergeConflictError.new(index.conflict_paths)
        end

        sig = author || Signature.default(self)
        unless sig
          # everything merged cleanly but there is no signature to create
          # the merge commit with — leave it staged (state: MERGE).
          return :staged
        end

        msg = message || prepared_merge_message || "Merge branch '#{label}'"
        commit(msg, author: sig.not_nil!)
        :merged
      ensure
        LibGit.git_annotated_commit_free(theirs)
      end
    end

    private def prepared_merge_message : String?
      buf = LibGit::Buf.new
      code = LibGit.git_repository_message(pointerof(buf), @raw)
      return nil unless code == LibGit::GIT_OK
      text = buf.size == 0 ? nil : String.new(buf.ptr, buf.size).chomp
      LibGit.git_buf_dispose(pointerof(buf))
      text
    end

    private def fast_forward_to(oid : Oid, sig : Signature) : Nil
      raw = oid.raw
      if branch_name = current_branch
        # checkout first (while HEAD still resolves to the old tree),
        # then move the branch ref — like git does on a fast-forward
        checkout_tree(raw, nil)
        ref_out = Pointer(LibGit::Reference).malloc(1)
        Git2.check LibGit.git_reference_lookup(ref_out, @raw, "refs/heads/#{branch_name}"), "git_reference_lookup(#{branch_name})"
        ref = ref_out[0]
        begin
          new_out = Pointer(LibGit::Reference).malloc(1)
          Git2.check LibGit.git_reference_set_target(new_out, ref, pointerof(raw), sig.raw, "merge: Fast-forward"), "git_reference_set_target"
          LibGit.git_reference_free(new_out[0])
        ensure
          LibGit.git_reference_free(ref)
        end
      else
        # detached HEAD: just move it
        checkout_tree(raw, nil)
        Git2.check LibGit.git_repository_set_head_detached(@raw, pointerof(raw)), "git_repository_set_head_detached"
      end
    end

    # Fresh repository pulling its first commits (or unborn HEAD):
    # check out the target tree against the empty unborn baseline, then
    # create the local branch at it and point HEAD to the branch.
    private def unborn_ff(oid : Oid, branch_name : String, author : Signature?) : Nil
      raw = oid.raw
      sig = signature_or_default(author, "merge")
      checkout_tree(raw, nil)
      ref_out = Pointer(LibGit::Reference).malloc(1)
      code = LibGit.git_reference_create(ref_out, @raw, "refs/heads/#{branch_name}", pointerof(raw), 0, sig.not_nil!.raw, "merge: Fast-forward")
      if code == LibGit::GIT_EEXISTS
        Git2.check LibGit.git_reference_set_target(ref_out, ref_out[0], pointerof(raw), sig.not_nil!.raw, "merge: Fast-forward"), "git_reference_set_target"
      else
        Git2.check code, "git_reference_create(#{branch_name})"
      end
      LibGit.git_reference_free(ref_out[0])
      Git2.check LibGit.git_repository_set_head(@raw, "refs/heads/#{branch_name}"), "git_repository_set_head"
    end
  end
end
