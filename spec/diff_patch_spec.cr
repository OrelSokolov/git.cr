require "./spec_helper"

describe "diff" do
  it "separates workdir, index and head scopes" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n", "b.txt" => "keep\n"}, "first")

      write_file(repo, "a.txt", "two\n")
      write_file(repo, "new.txt", "new\n")

      workdir = repo.diff(:workdir)
      workdir.size.should eq(1) # tracked changes only
      workdir.deltas.first.status.should eq(:modified)
      workdir.deltas.first.path.should eq("a.txt")

      repo.add("a.txt")
      staged = repo.diff(:index)
      staged.size.should eq(1)
      staged.deltas.first.status.should eq(:modified)

      head = repo.diff(:head) # all changes incl. untracked
      head.size.should eq(2)
      head.deltas.map { |d| d.path.not_nil! }.sort.should eq(["a.txt", "new.txt"])
      head.deltas.find { |d| d.path == "new.txt" }.not_nil!.status.should eq(:untracked)

      head.patch_text(0).should contain("a/a.txt")
      head.patch_texts.size.should eq(2)
      head.stats_text.should contain("2 files changed")
    end
  end
end

describe "patches" do
  it "saves a patch file and applies it to a clean workdir" do
    with_repository do |repo, _, dir|
      make_commit(repo, {"a.txt" => "one\n", "b.txt" => "keep\n"}, "first")

      write_file(repo, "a.txt", "two\n")
      write_file(repo, "new.txt", "brand new\n")

      patch_path = File.join(dir, "changes.patch")
      repo.diff(:head).save(patch_path)

      patch = File.read(patch_path)
      patch.should contain("diff --git a/a.txt b/a.txt")
      patch.should contain("+++ b/a.txt")
      patch.should contain("b/new.txt")
      patch.should contain("brand new")

      # go back to the pristine state and re-apply the patch
      repo.reset_hard
      File.delete(File.join(repo.workdir.not_nil!, "new.txt"))
      repo.clean?.should be_true

      repo.apply_patch(patch_path)
      read_file(repo, "a.txt").should eq("two\n")
      read_file(repo, "new.txt").should eq("brand new\n")
      read_file(repo, "b.txt").should eq("keep\n")

      status = repo.status
      status.paths.sort.should eq(["a.txt", "new.txt"])
      status.find(&.path.==("a.txt")).not_nil!.unstaged_modified?.should be_true
      status.find(&.path.==("new.txt")).not_nil!.untracked?.should be_true
    end
  end

  it "applies a patch string directly" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      write_file(repo, "a.txt", "two\n")
      patch = repo.diff(:workdir).patch_text
      patch.should contain("-one")

      repo.reset_hard
      read_file(repo, "a.txt").should eq("one\n")

      repo.apply_patch_data(patch)
      read_file(repo, "a.txt").should eq("two\n")
    end
  end

  it "applies to the index as well" do
    with_repository do |repo, _, _|
      make_commit(repo, {"a.txt" => "one\n"}, "first")
      write_file(repo, "a.txt", "two\n")
      patch = repo.diff(:workdir).patch_text

      repo.reset_hard
      repo.apply_patch_data(patch, location: :index)
      read_file(repo, "a.txt").should eq("one\n") # workdir untouched
      repo.diff(:index).deltas.first.path.should eq("a.txt")
    end
  end
end
