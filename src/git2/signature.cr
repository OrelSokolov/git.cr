module Git2
  # An actor signature (author/committer).
  class Signature
    getter raw : LibGit::Signature*

    def initialize(@raw : LibGit::Signature*, @owned = true)
    end

    # Signature with the current time (like `git commit` defaults).
    def self.now(name : String, email : String) : Signature
      out_ptr = Pointer(Pointer(LibGit::Signature)).malloc(1)
      Git2.check LibGit.git_signature_now(out_ptr, name, email), "git_signature_now"
      new(out_ptr[0])
    end

    # Signature with an explicit time (epoch seconds, UTC by default).
    def initialize(name : String, email : String, time : Time? = nil, offset_minutes : Int32? = nil)
      t = time || Time.utc
      offset = offset_minutes || (time ? t.offset.total_minutes.to_i : 0)
      out_ptr = Pointer(Pointer(LibGit::Signature)).malloc(1)
      Git2.check LibGit.git_signature_new(out_ptr, name, email, t.to_unix, offset), "git_signature_new"
      @raw = out_ptr[0]
      @owned = true
    end

    # Signature from the repository's `user.name` / `user.email` config,
    # or `nil` when it is not configured.
    def self.default(repository : Repository) : Signature?
      out_ptr = Pointer(Pointer(LibGit::Signature)).malloc(1)
      code = LibGit.git_signature_default(out_ptr, repository.raw)
      return nil if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_signature_default"
      new(out_ptr[0])
    end

    def name : String
      String.new(@raw.value.name)
    end

    def email : String
      String.new(@raw.value.email)
    end

    # Commit time (UTC).
    def time : Time
      Time.unix(@raw.value.when_time.time)
    end

    # Timezone offset in minutes as stored in the signature.
    def time_offset : Int32
      @raw.value.when_time.offset
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(LibGit::Signature).null
        LibGit.git_signature_free(raw) if @owned
      end
    end

    def finalize
      close
    end
  end
end
