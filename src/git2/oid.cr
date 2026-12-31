module Git2
  # A git object id (SHA-1 hex string in regular repos).
  struct Oid
    getter raw : LibGit::Oid

    def initialize(@raw : LibGit::Oid)
    end

    # Parses a hex oid (40 characters in SHA-1 repositories).
    def self.parse(hex : String) : Oid
      raw = LibGit::Oid.new
      Git2.check LibGit.git_oid_fromstr(pointerof(raw), hex), "invalid oid #{hex.inspect}"
      new(raw)
    end

    def self.zero : Oid
      new(LibGit::Oid.new)
    end

    def to_s(io : IO) : Nil
      buf = uninitialized UInt8[65]
      ptr = LibGit.git_oid_tostr(buf, 65, pointerof(@raw))
      io << String.new(ptr) unless ptr.null?
    end

    def to_s : String
      String.build { |io| to_s(io) }
    end

    def ==(other : Oid) : Bool
      b = other.raw
      LibGit.git_oid_equal(pointerof(@raw), pointerof(b)) == 1
    end

    def hash : Int32
      to_s.hash
    end

    def zero? : Bool
      LibGit.git_oid_is_zero(pointerof(@raw)) == 1
    end
  end
end
