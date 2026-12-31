# Full feature cycle of git2.cr — everything through libgit2, no git CLI:
# init → commit → branch → merge (fast-forward, real merge, conflict) →
# diff → patch file → apply patch → bare remote → push / clone / pull.
#
# Run: crystal run examples/full_cycle.cr

require "../src/git2"

sig = Git2::Signature.now("Demo Author", "demo@example.com")
base = File.join(Dir.tempdir, "git2_full_cycle_#{Random::Secure.hex(4)}")
Dir.mkdir(base)

# --- 1. init + status + commit ----------------------------------------
repo = Git2::Repository.init(File.join(base, "work"))
File.write(File.join(repo.workdir.not_nil!, "a.txt"), "one\n")
File.write(File.join(repo.workdir.not_nil!, "b.txt"), "hello\n")

puts "== status (nothing committed yet) =="
repo.status.each { |entry| puts "  #{entry}" }

repo.add_all
first = repo.commit("first commit", author: sig)
main = repo.current_branch.not_nil!
puts "\ncommitted #{first.oid} (#{first.summary})"

# --- 2. branch + fast-forward merge -----------------------------------
repo.create_branch("feature")
repo.checkout("feature")
File.write(File.join(repo.workdir.not_nil!, "c.txt"), "from feature\n")
repo.add("c.txt")
tip = repo.commit("feature work", author: sig)
repo.checkout(main)

result = repo.merge("feature", author: sig)
puts "merge result: #{result} (HEAD == feature tip: #{repo.head_oid == tip.oid})"

# --- 3. conflicting merge + resolve -----------------------------------
repo.create_branch("conflicter")
repo.checkout("conflicter")
File.write(File.join(repo.workdir.not_nil!, "a.txt"), "theirs\n")
repo.add("a.txt")
repo.commit("their change", author: sig)
repo.checkout(main)
File.write(File.join(repo.workdir.not_nil!, "a.txt"), "ours\n")
repo.add("a.txt")
repo.commit("our change", author: sig)

begin
  repo.merge("conflicter", author: sig)
rescue ex : Git2::MergeConflictError
  puts "\nconflict in #{ex.paths} — resolving"
  File.write(File.join(repo.workdir.not_nil!, "a.txt"), "resolved\n")
  repo.add("a.txt")
  merge_commit = repo.commit("resolve conflicts", author: sig)
  puts "merge commit #{merge_commit.oid} has #{merge_commit.parent_count} parents"
end

# --- 4. diff → patch file → apply -------------------------------------
File.write(File.join(repo.workdir.not_nil!, "b.txt"), "hello world\n")
File.write(File.join(repo.workdir.not_nil!, "new.txt"), "brand new\n")

patch_path = File.join(base, "changes.patch")
diff = repo.diff(:head)
diff.save(patch_path)
puts "\npatch saved (#{diff.size} deltas):"
puts patch_text = File.read(patch_path)

repo.reset_hard
File.delete(File.join(repo.workdir.not_nil!, "new.txt"))
puts "workdir reset to HEAD: #{repo.clean?}"

repo.apply_patch(patch_path)
puts "patch applied: a/b modified, new.txt created"
puts "  b.txt = #{File.read(File.join(repo.workdir.not_nil!, "b.txt")).chomp.inspect}"
puts "  status: #{repo.status.map(&.to_s)}"
repo.add_all
repo.commit("apply patch work", author: sig)

# --- 5. bare remote: push / clone / pull ------------------------------
bare_path = File.join(base, "remote.git")
bare = Git2::Repository.init(bare_path, bare: true)
repo.add_remote("origin", bare_path)
repo.push(main, "origin")
puts "\npushed to bare remote"

other = Git2::Repository.clone(bare_path, File.join(base, "other"))
puts "cloned: #{other.commits.size} commits, HEAD message: #{other.head_commit.not_nil!.summary}"

File.write(File.join(other.workdir.not_nil!, "d.txt"), "from the other clone\n")
other.add("d.txt")
other.commit("remote work", author: sig)
other.push(main, "origin")

puts "pull into the first repo: #{repo.pull("origin", main, author: sig)}"
puts "pulled d.txt = #{File.read(File.join(repo.workdir.not_nil!, "d.txt")).chomp.inspect}"

# --- 6. history --------------------------------------------------------
puts "\nlog:"
repo.commits.each { |c| puts "  #{c.oid.to_s[0, 7]} #{c.summary} (#{c.parent_count} parents)" }
puts "branches: #{repo.branches(:all).map(&.name).sort.join(", ")}"
puts "libgit2 #{Git2.libgit2_version}"

repo.close
bare.close
other.close
puts "\ndone: #{base}"
