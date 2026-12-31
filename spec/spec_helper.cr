require "spec"
require "file_utils"
require "../src/git2"

TEST_SIG = Git2::Signature.now("Test Author", "author@example.com")

def with_tmpdir(& : String ->)
  dir = File.join(Dir.tempdir, "git2_spec_#{Random::Secure.hex(8)}")
  Dir.mkdir(dir)
  begin
    yield dir
  ensure
    FileUtils.rm_r(dir)
  end
end

def with_repository(name = "repo", & : Git2::Repository, String, String ->)
  with_tmpdir do |dir|
    path = File.join(dir, name)
    repo = Git2::Repository.init(path)
    begin
      yield repo, path, dir
    ensure
      repo.close
    end
  end
end

def write_file(repo : Git2::Repository, name : String, content : String) : Nil
  full = File.join(repo.workdir.not_nil!, name)
  File.delete(full) if File.exists?(full)
  File.write(full, content)
end

def read_file(repo : Git2::Repository, name : String) : String
  # Windows runners come with core.autocrlf=true (Git for Windows system
  # config), so files written by libgit2 checkout use CRLF. Normalize for
  # the assertions — the specs test git operations, not EOL bytes.
  File.read(File.join(repo.workdir.not_nil!, name)).gsub("\r\n", "\n")
end

def make_commit(repo : Git2::Repository, files : Hash(String, String), message : String) : Git2::Commit
  files.each { |name, content| write_file(repo, name, content) }
  repo.add(files.keys)
  repo.commit(message, author: TEST_SIG)
end
