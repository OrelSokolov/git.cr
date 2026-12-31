require "./spec_helper"

describe "branches" do
  it "creates, lists, checks out and deletes" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      main_branch = repo.current_branch.not_nil!

      repo.create_branch("feature")
      repo.branches.map(&.name).sort.should eq(["feature", main_branch].sort)
      repo.branches.all?(&.type.local?).should be_true
      repo.branch("feature").not_nil!.target.should eq(repo.head_oid)
      repo.branch("missing").should be_nil

      repo.checkout("feature")
      repo.current_branch.should eq("feature")
      make_commit(repo, {"b.txt" => "on feature\n"}, "on feature")
      File.exists?(File.join(repo.workdir.not_nil!, "b.txt")).should be_true

      repo.checkout(main_branch)
      repo.current_branch.should eq(main_branch)
      File.exists?(File.join(repo.workdir.not_nil!, "b.txt")).should be_false

      repo.checkout("feature")
      File.exists?(File.join(repo.workdir.not_nil!, "b.txt")).should be_true

      repo.checkout(main_branch)
      repo.delete_branch("feature")
      repo.branch("feature").should be_nil
      expect_raises(Git2::Error, /exists/) { repo.create_branch(main_branch) }
    end
  end
end

describe "merge" do
  it "fast-forwards when possible" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      main_branch = repo.current_branch.not_nil!
      repo.create_branch("feature")
      repo.checkout("feature")
      tip = make_commit(repo, {"a.txt" => "two\n", "b.txt" => "new\n"}, "second")
      repo.checkout(main_branch) # back to the base branch

      repo.head_oid.should_not eq(tip.oid)
      repo.merge("feature", author: TEST_SIG).should eq(:fast_forward)
      repo.head_oid.should eq(tip.oid)
      read_file(repo, "a.txt").should eq("two\n")
      read_file(repo, "b.txt").should eq("new\n")
      repo.commits.size.should eq(2) # no merge commit on fast-forward
      repo.merge_in_progress?.should be_false
      repo.clean?.should be_true
    end
  end

  it "reports up-to-date merges" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      repo.create_branch("feature")
      repo.merge("feature", author: TEST_SIG).should eq(:up_to_date)
      repo.commits.size.should eq(1)
    end
  end

  it "creates a merge commit for diverged branches" do
    with_repository do |repo, _, _|
      main_branch = repo.current_branch.not_nil!
      make_commit(repo, {"a.txt" => "base\n"}, "base")

      repo.create_branch("feature")
      repo.checkout("feature")
      make_commit(repo, {"b.txt" => "feature work\n"}, "feature work")

      repo.checkout(main_branch)
      make_commit(repo, {"c.txt" => "main work\n"}, "main work")

      repo.merge("feature", author: TEST_SIG, message: "integrate feature").should eq(:merged)

      head = repo.head_commit.not_nil!
      head.parent_count.should eq(2)
      head.message.should eq("integrate feature")
      read_file(repo, "b.txt").should eq("feature work\n")
      read_file(repo, "c.txt").should eq("main work\n")
      repo.merge_in_progress?.should be_false
      repo.clean?.should be_true
      repo.commits.size.should eq(4) # base + feature + main + merge
    end
  end

  it "raises MergeConflictError and supports resolving" do
    with_repository do |repo, _, _|
      main_branch = repo.current_branch.not_nil!
      make_commit(repo, {"f.txt" => "base\n"}, "base")

      repo.create_branch("feature")
      repo.checkout("feature")
      make_commit(repo, {"f.txt" => "theirs\n"}, "theirs")

      repo.checkout(main_branch)
      make_commit(repo, {"f.txt" => "ours\n"}, "ours")

      expect_raises(Git2::MergeConflictError, "f.txt") do
        repo.merge("feature", author: TEST_SIG)
      end
      repo.merge_in_progress?.should be_true
      repo.merge_heads.size.should eq(1)
      repo.index.has_conflicts?.should be_true
      repo.index.conflict_paths.should contain("f.txt")
      repo.status.select(&.conflicted?).map(&.path).should eq(["f.txt"])

      write_file(repo, "f.txt", "resolved\n")
      repo.add("f.txt")
      repo.commit("resolve conflicts", author: TEST_SIG)

      read_file(repo, "f.txt").should eq("resolved\n")
      repo.merge_in_progress?.should be_false
      repo.head_commit.not_nil!.parent_count.should eq(2)
      repo.clean?.should be_true
    end
  end

  it "aborts a conflicted merge" do
    with_repository do |repo, _, _|
      main_branch = repo.current_branch.not_nil!
      make_commit(repo, {"f.txt" => "base\n"}, "base")

      repo.create_branch("feature")
      repo.checkout("feature")
      make_commit(repo, {"f.txt" => "theirs\n"}, "theirs")

      repo.checkout(main_branch)
      make_commit(repo, {"f.txt" => "ours\n"}, "ours")

      expect_raises(Git2::MergeConflictError) do
        repo.merge("feature", author: TEST_SIG)
      end

      repo.abort_merge
      repo.merge_in_progress?.should be_false
      repo.index.has_conflicts?.should be_false
      read_file(repo, "f.txt").should eq("ours\n")
      repo.clean?.should be_true
    end
  end

  it "resets tracked files with reset_hard" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      write_file(repo, "a.txt", "junk\n")
      repo.add("a.txt")
      repo.reset_hard
      read_file(repo, "a.txt").should eq("one\n")
      repo.clean?.should be_true
    end
  end
end
