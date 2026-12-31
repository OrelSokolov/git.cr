module Git2
  # A remote (`Repository#remote`, `#add_remote`).
  class Remote
    getter raw : LibGit::Remote
    getter name : String?
    getter url : String

    def initialize(@raw : LibGit::Remote, @name : String?, @url : String)
    end

    def self.lookup(repository : Repository, name : String) : Remote?
      out_ptr = Pointer(LibGit::Remote).malloc(1)
      code = LibGit.git_remote_lookup(out_ptr, repository.raw, name)
      return nil if code == LibGit::GIT_ENOTFOUND
      Git2.check code, "git_remote_lookup(#{name})"
      remote = out_ptr[0]
      new(remote, name, String.new(LibGit.git_remote_url(remote)))
    end

    def self.create(repository : Repository, name : String, url : String) : Remote
      out_ptr = Pointer(LibGit::Remote).malloc(1)
      Git2.check LibGit.git_remote_create(out_ptr, repository.raw, name, url), "git_remote_create(#{name})"
      remote = out_ptr[0]
      new(remote, name, String.new(LibGit.git_remote_url(remote)))
    end

    # Fetches from the remote. `refspecs` defaults to the remote's
    # configured fetch refspecs (all branches).
    def fetch(refspecs : Array(String)? = nil, credentials : Credentials? = nil) : Nil
      opts = LibGit::FetchOptions.new
      Git2.check LibGit.git_fetch_options_init(pointerof(opts), LibGit::FETCH_OPTIONS_VERSION)
      callbacks = opts.callbacks
      box = Credentials.install(pointerof(callbacks), credentials)
      opts.callbacks = callbacks
      builder = refspecs ? StrArrayBuilder.new(refspecs.not_nil!) : nil
      specs = builder ? builder.to_unsafe : Pointer(LibGit::StrArray).null
      begin
        Git2.check LibGit.git_remote_fetch(@raw, specs, pointerof(opts), "fetch"), "git fetch #{name}"
      ensure
        box # keep the credentials box alive for the duration of the call
      end
    end

    # Pushes refspecs, e.g. ["refs/heads/main:refs/heads/main"]
    # (a leading '+' forces the update).
    def push(refspecs : Array(String), credentials : Credentials? = nil) : Nil
      opts = LibGit::PushOptions.new
      Git2.check LibGit.git_push_options_init(pointerof(opts), LibGit::PUSH_OPTIONS_VERSION)
      callbacks = opts.callbacks
      box = Credentials.install(pointerof(callbacks), credentials)
      opts.callbacks = callbacks
      builder = StrArrayBuilder.new(refspecs)
      begin
        Git2.check LibGit.git_remote_push(@raw, builder.to_unsafe, pointerof(opts)), "git push #{name}"
      ensure
        box # keep the credentials box alive for the duration of the call
      end
    end

    def close : Nil
      if (raw = @raw) && !raw.null?
        @raw = Pointer(Void).null.as(LibGit::Remote)
        LibGit.git_remote_disconnect(raw)
        LibGit.git_remote_free(raw)
      end
    end

    def finalize
      close
    end
  end
end
