module Git2
  # One changed file in a diff.
  struct Delta
    # One of :unmodified, :added, :deleted, :modified, :renamed, :copied,
    # :ignored, :untracked, :typechange, :unreadable, :conflicted.
    getter status : Symbol
    getter old_path : String?
    getter new_path : String?
    getter similarity : UInt16

    def initialize(@status : Symbol, @old_path : String?, @new_path : String?, @similarity : UInt16)
    end

    def path : String?
      new_path || old_path
    end

    def self.from_raw(raw : LibGit::DiffDelta) : Delta
      status = case raw.status
               when .added?      then :added
               when .deleted?    then :deleted
               when .modified?   then :modified
               when .renamed?    then :renamed
               when .copied?     then :copied
               when .ignored?    then :ignored
               when .untracked?  then :untracked
               when .typechange? then :typechange
               when .unreadable? then :unreadable
               when .conflicted? then :conflicted
               else                   :unmodified
               end
      old_path = raw.old_file.path.null? ? nil : String.new(raw.old_file.path)
      new_path = raw.new_file.path.null? ? nil : String.new(raw.new_file.path)
      new(status, old_path, new_path, raw.similarity)
    end

    def to_s(io : IO) : Nil
      io << status << " " << (path || "?")
    end
  end

  # A diff between trees / index / working directory (`Repository#diff`).
  class Diff
    getter raw : LibGit::Diff

    def initialize(@raw : LibGit::Diff)
    end

    def size : Int32
      LibGit.git_diff_num_deltas(@raw).to_i32
    end

    def empty? : Bool
      size == 0
    end

    def each_delta(& : Delta ->) : Nil
      size.times do |i|
        delta = LibGit.git_diff_get_delta(@raw, i)
        next if delta.null?
        yield Delta.from_raw(delta.value)
      end
    end

    def deltas : Array(Delta)
      array = [] of Delta
      each_delta { |delta| array << delta }
      array
    end

    # Full unified-diff text of all deltas (like `git diff` output).
    def patch_text : String
      to_buf { |buf| LibGit.git_diff_to_buf(buf, @raw, LibGit::DIFF_FORMAT_PATCH) }
    end

    # Unified-diff text of a single delta (one file), like
    # `git diff -- <file>`.
    def patch_text(index : Int32) : String
      out_ptr = Pointer(LibGit::Patch).malloc(1)
      Git2.check LibGit.git_patch_from_diff(out_ptr, @raw, index), "git_patch_from_diff"
      patch = out_ptr[0]
      begin
        to_buf { |buf| LibGit.git_patch_to_buf(buf, patch) }
      ensure
        LibGit.git_patch_free(patch)
      end
    end

    # Yields the patch text of each changed file separately.
    def each_patch(& : String ->) : Nil
      size.times { |i| yield patch_text(i) }
    end

    # Patch text of each changed file, collected into an Array.
    def patch_texts : Array(String)
      array = [] of String
      each_patch { |text| array << text }
      array
    end

    # Writes the full patch text to `path` (a plain `.patch`/`.diff` file,
    # apply later with `Repository#apply_patch`).
    def save(path : String) : Nil
      File.write(path, patch_text)
    end

    # Diffstat text (like `git diff --stat`, plus summary).
    def stats_text(width : Int32 = 80) : String
      out_ptr = Pointer(LibGit::DiffStats).malloc(1)
      Git2.check LibGit.git_diff_get_stats(out_ptr, @raw), "git_diff_get_stats"
      stats = out_ptr[0]
      begin
        to_buf { |buf| LibGit.git_diff_stats_to_buf(buf, stats, LibGit::DIFF_STATS_FULL | LibGit::DIFF_STATS_INCLUDE_SUMMARY, width) }
      ensure
        LibGit.git_diff_stats_free(stats)
      end
    end

    # Applies this diff to the repository.
    # `location`: :workdir (default), :index, :both.
    def apply(repository : Repository, location : Symbol = :workdir) : Nil
      loc = case location
            when :workdir then LibGit::APPLY_LOCATION_WORKDIR
            when :index   then LibGit::APPLY_LOCATION_INDEX
            when :both    then LibGit::APPLY_LOCATION_BOTH
            else
              raise ArgumentError.new("expected :workdir, :index or :both, got #{location}")
            end
      opts = LibGit::ApplyOptions.new
      Git2.check LibGit.git_apply_options_init(pointerof(opts), LibGit::APPLY_OPTIONS_VERSION)
      Git2.check LibGit.git_apply(repository.raw, @raw, loc, pointerof(opts)), "git_apply"
    end

    private def to_buf(& : LibGit::Buf* -> Int32) : String
      buf = LibGit::Buf.new
      begin
        Git2.check yield(pointerof(buf)), "diff buffer"
        buf.size == 0 ? "" : String.new(buf.ptr, buf.size)
      ensure
        LibGit.git_buf_dispose(pointerof(buf))
      end
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Diff)
        LibGit.git_diff_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
