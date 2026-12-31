require "./spec_helper"

describe "remotes" do
  it "pushes, clones and pulls through a local bare remote" do
    with_tmpdir do |dir|
      src_path = File.join(dir, "src")
      bare_path = File.join(dir, "remote.git")

      src = Git2::Repository.init(src_path)
      begin
        make_commit(src, {"a.txt" => "one\n"}, "first")
        main_branch = src.current_branch.not_nil!

        bare = Git2::Repository.init(bare_path, bare: true)
        begin
          bare.bare?.should be_true
          bare.workdir.should be_nil

          src.add_remote("origin", bare_path)
          src.remotes.should contain("origin")
          src.remote("origin").not_nil!.url.should eq(bare_path)
          src.remote("missing").should be_nil
          src.push(main_branch, "origin")

          clone1 = Git2::Repository.clone(bare_path, File.join(dir, "clone1"))
          begin
            clone2 = Git2::Repository.clone(bare_path, File.join(dir, "clone2"))
            begin
              clone1.commits.size.should eq(1)
              read_file(clone1, "a.txt").should eq("one\n")
              clone1.remotes.should contain("origin")

              # clone2 advances the branch and pushes
              make_commit(clone2, {"a.txt" => "two\n", "b.txt" => "b\n"}, "second")
              clone2.push(main_branch, "origin")

              # clone1 is behind: pull fast-forwards it
              clone1.pull("origin", main_branch, author: TEST_SIG).should eq(:fast_forward)
              clone1.commits.size.should eq(2)
              read_file(clone1, "a.txt").should eq("two\n")
              read_file(clone1, "b.txt").should eq("b\n")

              # and is up to date afterwards
              clone1.pull("origin", main_branch, author: TEST_SIG).should eq(:up_to_date)

              # a fresh clone sees both commits
              clone3 = Git2::Repository.clone(bare_path, File.join(dir, "clone3"))
              begin
                clone3.commits.size.should eq(2)
                read_file(clone3, "b.txt").should eq("b\n")
              ensure
                clone3.close
              end
            ensure
              clone2.close
            end
          ensure
            clone1.close
          end
        ensure
          bare.close
        end
      ensure
        src.close
      end
    end
  end

  it "pulls into an empty (unborn) clone" do
    with_tmpdir do |dir|
      bare_path = File.join(dir, "empty.git")
      bare = Git2::Repository.init(bare_path, bare: true)
      begin
        # clone the empty remote — HEAD is unborn
        unborn = Git2::Repository.clone(bare_path, File.join(dir, "unborn"))
        begin
          unborn.head_unborn?.should be_true
          unborn.commits.size.should eq(0)
          branch = unborn.current_branch.not_nil!

          # another clone seeds the remote
          worker = Git2::Repository.clone(bare_path, File.join(dir, "worker"))
          begin
            make_commit(worker, {"x.txt" => "1\n"}, "seed")
            worker.push(branch, "origin")
          ensure
            worker.close
          end

          unborn.pull("origin", branch, author: TEST_SIG).should eq(:fast_forward)
          unborn.head_unborn?.should be_false
          unborn.commits.size.should eq(1)
          read_file(unborn, "x.txt").should eq("1\n")
          unborn.current_branch.should eq(branch)
        ensure
          unborn.close
        end
      ensure
        bare.close
      end
    end
  end
end
