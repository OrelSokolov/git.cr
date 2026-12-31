require "./spec_helper"

describe Git2 do
  it "reports the linked libgit2 version" do
    Git2.libgit2_version.should match(/^\d+\.\d+\.\d+$/)
  end
end

describe Git2::Oid do
  it "parses, formats and compares" do
    oid = Git2::Oid.parse("0123456789012345678901234567890123456789")
    oid.to_s.should eq("0123456789012345678901234567890123456789")
    oid.should eq(Git2::Oid.parse("0123456789012345678901234567890123456789"))
    oid.should_not eq(Git2::Oid.parse("9876543210987654321098765432109876543210"))
    Git2::Oid.zero.zero?.should be_true

    expect_raises(Git2::Error) do
      Git2::Oid.parse("nope")
    end
  end
end

describe Git2::Repository do
  it "inits, commits, reads status and log" do
    with_repository do |repo, path, _|
      File.exists?(File.join(path, ".git")).should be_true
      repo.bare?.should be_false
      repo.head_unborn?.should be_true
      repo.head_oid.should be_nil
      repo.clean?.should be_true

      write_file(repo, "a.txt", "one\n")
      entry = repo.status.first
      entry.path.should eq("a.txt")
      entry.untracked?.should be_true

      repo.add("a.txt")
      repo.status.first.staged_new?.should be_true

      commit = repo.commit("first commit", author: TEST_SIG)
      commit.oid.to_s.size.should eq(40)
      commit.message.should eq("first commit")
      commit.summary.should eq("first commit")
      commit.author.name.should eq("Test Author")
      commit.author.email.should eq("author@example.com")
      commit.parent_count.should eq(0)

      repo.head_unborn?.should be_false
      repo.head_oid.should eq(commit.oid)
      repo.head_commit.not_nil!.oid.should eq(commit.oid)
      repo.clean?.should be_true
      repo.current_branch.should_not be_nil

      write_file(repo, "a.txt", "two\n")
      repo.status.first.unstaged_modified?.should be_true

      make_commit(repo, {"a.txt" => "two\n"}, "second")
      repo.commits.size.should eq(2)
      repo.commits.map(&.message).should eq(["second", "first commit"])
      limited = [] of String
      repo.each_commit(1) { |c| limited << c.message.not_nil! }
      limited.should eq(["second"])
      repo.clean?.should be_true
    end
  end

  it "stages all with add_all and removes files" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")

      write_file(repo, "b.txt", "b\n")
      write_file(repo, "c.txt", "c\n")
      repo.add_all
      repo.status.paths.sort.should eq(["b.txt", "c.txt"])
      repo.status.all?(&.staged_new?).should be_true

      make_commit(repo, {"b.txt" => "b\n", "c.txt" => "c\n"}, "second")
      repo.clean?.should be_true

      # remove is index-only (like `git rm --cached`)
      repo.remove("b.txt")
      repo.status.first.staged_deleted?.should be_true
      File.delete(File.join(repo.workdir.not_nil!, "b.txt"))
      repo.commit("remove b", author: TEST_SIG)
      File.exists?(File.join(repo.workdir.not_nil!, "b.txt")).should be_false
    end
  end

  it "raises a useful error for missing repositories" do
    expect_raises(Git2::Error, /failed to resolve path/) do
      Git2::Repository.open("/definitely/not/a/repo")
    end
  end
end
