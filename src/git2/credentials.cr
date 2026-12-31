module Git2
  # Credentials for authenticated remote operations (https/ssh).
  #
  # ```
  # repo.pull("origin", "main", credentials: Git2::Credentials.userpass("user", "token"))
  # ```
  class Credentials
    private enum Kind
      Userpass
      SshAgent
      Default
    end

    private def initialize(@kind : Kind, @username : String?, @password : String?)
    end

    # Basic-auth / token credentials (https remotes).
    def self.userpass(username : String, password : String) : Credentials
      new(Kind::Userpass, username, password)
    end

    # ssh-agent based key authentication (ssh remotes).
    def self.ssh_agent(username : String = "git") : Credentials
      new(Kind::SshAgent, username, nil)
    end

    # Let libgit2 use its default authentication mechanisms.
    def self.default : Credentials
      new(Kind::Default, nil, nil)
    end

    # :nodoc:
    def acquire(cred : LibGit::Credential*, username_from_url : UInt8*, allowed_types : UInt32) : Int32
      username = @username || (username_from_url.null? ? nil : String.new(username_from_url))
      case @kind
      when .userpass?
        LibGit.git_credential_userpass_plaintext_new(cred, username || "", @password.not_nil!)
      when .ssh_agent?
        LibGit.git_credential_ssh_key_from_agent(cred, username || "git")
      else
        LibGit.git_credential_default_new(cred)
      end
    end

    # :nodoc:
    # Installs the credential acquire callback into `callbacks`; returns
    # the payload box that the caller must keep in a local variable for
    # the duration of the C call (so the GC cannot collect it).
    def self.install(callbacks : LibGit::RemoteCallbacks*, credentials : Credentials?) : Void*?
      return nil unless credentials
      callbacks.value.credentials = ->(cred : LibGit::Credential*, url : UInt8*, username : UInt8*, allowed : UInt32, payload : Void*) do
        Box(Credentials).unbox(payload).acquire(cred, username, allowed)
      end
      box = Box.box(credentials)
      callbacks.value.payload = box
      box
    end
  end
end
