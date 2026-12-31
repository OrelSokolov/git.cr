# :nodoc:
#
# Low-level C bindings to libgit2 2.x.
#
# Struct layouts mirror the libgit2 2.0 headers byte-for-byte
# (`git_oid` is 33 bytes in 2.x, not 20 as in 1.x; `git_buf` field
# order is ptr/reserved/size; `git_time` has a `sign` field, …).
# Only the subset needed by the `Git2` wrappers is bound — prefer
# those over calling into this lib directly.
@[Link("git2", pkg_config: "libgit2")]
lib LibGit
  alias SizeT = LibC::SizeT

  # ------------------------------------------------------------------
  # Opaque handles
  # ------------------------------------------------------------------
  type Repository = Void*
  type Object = Void*
  type Commit = Void*
  type Tree = Void*
  type Index = Void*
  type Reference = Void*
  type BranchIterator = Void*
  type ConflictIterator = Void*
  type Remote = Void*
  type AnnotatedCommit = Void*
  type Revwalk = Void*
  type Diff = Void*
  type Patch = Void*
  type DiffStats = Void*
  type Status = Void*
  type Credential = Void*

  # ------------------------------------------------------------------
  # Version constants for options structs
  # ------------------------------------------------------------------
  CLONE_OPTIONS_VERSION    = 1
  CHECKOUT_OPTIONS_VERSION = 1
  FETCH_OPTIONS_VERSION    = 1
  PUSH_OPTIONS_VERSION     = 1
  MERGE_OPTIONS_VERSION    = 1
  STATUS_OPTIONS_VERSION   = 1
  DIFF_OPTIONS_VERSION     = 1
  APPLY_OPTIONS_VERSION    = 1
  REMOTE_CALLBACKS_VERSION = 1
  PROXY_OPTIONS_VERSION    = 1

  # ------------------------------------------------------------------
  # Error codes
  # ------------------------------------------------------------------
  GIT_OK              =   0
  GIT_ERROR           =  -1
  GIT_ENOTFOUND       =  -3
  GIT_EEXISTS         =  -4
  GIT_EUNBORNBRANCH   =  -9
  GIT_EUNMERGED       = -10
  GIT_ENONFASTFORWARD = -11
  GIT_ECONFLICT       = -13
  GIT_EAUTH           = -16
  GIT_EMERGECONFLICT  = -24
  GIT_ITEROVER        = -31

  # ------------------------------------------------------------------
  # Basic structs
  # ------------------------------------------------------------------
  struct Oid
    oid_type : UInt8 # C field name is `type`
    id : UInt8[32]
  end

  struct Time
    time : Int64
    offset : Int32
    sign : Int8
  end

  struct Signature
    name : UInt8*
    email : UInt8*
    when_time : Time # C field name is `when`
  end

  struct Error
    message : UInt8*
    klass : Int32
  end

  struct StrArray
    strings : UInt8**
    count : SizeT
  end

  struct Buf
    ptr : UInt8*
    reserved : SizeT
    size : SizeT
  end

  struct IndexTime
    seconds : Int32
    nanoseconds : UInt32
  end

  struct IndexEntry
    ctime : IndexTime
    mtime : IndexTime
    dev : UInt32
    ino : UInt32
    mode : UInt32
    uid : UInt32
    gid : UInt32
    file_size : UInt32
    id : Oid
    flags : UInt16
    flags_extended : UInt16
    path : UInt8*
  end

  enum DeltaT
    UNMODIFIED =  0
    ADDED      =  1
    DELETED    =  2
    MODIFIED   =  3
    RENAMED    =  4
    COPIED     =  5
    IGNORED    =  6
    UNTRACKED  =  7
    TYPECHANGE =  8
    UNREADABLE =  9
    CONFLICTED = 10
  end

  struct DiffFile
    id : Oid
    path : UInt8*
    size : UInt64
    flags : UInt32
    mode : UInt16
    id_abbrev : UInt16
  end

  struct DiffDelta
    status : DeltaT
    flags : UInt32
    similarity : UInt16
    nfiles : UInt16
    old_file : DiffFile
    new_file : DiffFile
  end

  # git_status_t flags (bitmask, declared as constants)
  STATUS_CURRENT            = 0
  STATUS_INDEX_NEW          = 1 << 0
  STATUS_INDEX_MODIFIED     = 1 << 1
  STATUS_INDEX_DELETED      = 1 << 2
  STATUS_INDEX_RENAMED      = 1 << 3
  STATUS_INDEX_TYPECHANGE   = 1 << 4
  STATUS_INDEX_COPIED       = 1 << 5
  STATUS_WORKDIR_NEW        = 1 << 7
  STATUS_WORKDIR_MODIFIED   = 1 << 8
  STATUS_WORKDIR_DELETED    = 1 << 9
  STATUS_WORKDIR_TYPECHANGE = 1 << 10
  STATUS_WORKDIR_RENAMED    = 1 << 11
  STATUS_WORKDIR_UNREADABLE = 1 << 12
  STATUS_WORKDIR_COPIED     = 1 << 13
  STATUS_IGNORED            = 1 << 14
  STATUS_CONFLICTED         = 1 << 15

  struct StatusEntry
    status : UInt32
    head_to_index : DiffDelta*
    index_to_workdir : DiffDelta*
  end

  # ------------------------------------------------------------------
  # Callbacks
  # ------------------------------------------------------------------
  alias CredentialAcquireCb = (Credential*, UInt8*, UInt8*, UInt32, Void*) -> Int32
  alias MergeheadForeachCb = (Oid*, Void*) -> Int32

  struct RemoteCallbacks
    version : UInt32
    sideband_progress : Void*
    completion : Void*
    credentials : CredentialAcquireCb
    certificate_check : Void*
    transfer_progress : Void*
    update_tips : Void*
    pack_progress : Void*
    push_transfer_progress : Void*
    push_update_reference : Void*
    push_negotiation : Void*
    transport : Void*
    remote_ready : Void*
    payload : Void*
    resolve_url : Void*
    update_refs : Void*
  end

  struct ProxyOptions
    version : UInt32
    proxy_type : Int32 # C field name is `type`
    url : UInt8*
    credentials : CredentialAcquireCb
    certificate_check : Void*
    payload : Void*
  end

  enum FetchPruneT
    UNSPECIFIED = 0
    PRUNE       = 1
    NO_PRUNE    = 2
  end

  enum AutotagT
    UNSPECIFIED = 0
    AUTO        = 1
    NONE        = 2
    ALL         = 3
  end

  struct FetchOptions
    version : Int32 # C declares `int version` here
    callbacks : RemoteCallbacks
    prune : FetchPruneT
    update_fetchhead : UInt32
    download_tags : AutotagT
    proxy_opts : ProxyOptions
    depth : Int32
    follow_redirects : Int32
    custom_headers : StrArray
  end

  struct PushOptions
    version : UInt32
    pb_parallelism : UInt32
    callbacks : RemoteCallbacks
    proxy_opts : ProxyOptions
    follow_redirects : Int32
    custom_headers : StrArray
    remote_push_options : StrArray
  end

  struct CheckoutOptions
    version : UInt32
    checkout_strategy : UInt32
    disable_filters : Int32
    dir_mode : UInt32
    file_mode : UInt32
    file_open_flags : Int32
    notify_flags : UInt32
    notify_cb : Void*
    progress_cb : Void*
    paths : StrArray
    baseline : Tree
    baseline_index : Index
    target_directory : UInt8*
    ancestor_label : UInt8*
    our_label : UInt8*
    their_label : UInt8*
    perfdata_cb : Void*
    notify_payload : Void*
    progress_payload : Void*
    perfdata_payload : Void*
    payload : Void*
  end

  struct CloneOptions
    version : UInt32
    checkout_opts : CheckoutOptions
    fetch_opts : FetchOptions
    bare : Int32
    local : Int32
    checkout_branch : UInt8*
    repository_cb : Void*
    remote_cb : Void*
    repository_cb_payload : Void*
    remote_cb_payload : Void*
    payload : Void*
  end

  enum MergeFileFavorT
    NORMAL = 0
    OURS   = 1
    THEIRS = 2
    UNION  = 3
  end

  struct MergeOptions
    version : UInt32
    flags : UInt32
    rename_threshold : UInt32
    target_limit : UInt32
    metric : Void*
    recursion_limit : UInt32
    default_driver : UInt8*
    file_favor : MergeFileFavorT
    file_flags : UInt32
  end

  struct StatusOptions
    version : UInt32
    show : Int32
    flags : UInt32
    update_index : Int32
    renames : Int32
    rename_threshold : UInt16
    pathspec : StrArray
    baseline : Tree
  end

  struct DiffOptions
    version : UInt32
    flags : UInt32
    ignore_submodules : Int32
    pathspec : StrArray
    notify_cb : Void*
    progress_cb : Void*
    payload : Void*
    context_lines : UInt32
    interhunk_lines : UInt32
    oid_type : Int32
    id_abbrev : UInt16
    max_size : Int64
    old_prefix : UInt8*
    new_prefix : UInt8*
    update_index : Int32
  end

  struct ApplyOptions
    version : UInt32
    delta_cb : Void*
    hunk_cb : Void*
    payload : Void*
    flags : UInt32
  end

  # ------------------------------------------------------------------
  # Enums / flag constants
  # ------------------------------------------------------------------
  enum ObjectT
    ANY     = -2
    INVALID = -1
    COMMIT  =  1
    TREE    =  2
    BLOB    =  3
    TAG     =  4
  end

  enum ReferenceT
    INVALID  = 0
    DIRECT   = 1
    SYMBOLIC = 2
    ALL      = 3
  end

  enum BranchT
    LOCAL  = 1
    REMOTE = 2
    ALL    = 3
  end

  # checkout strategy bits (git_checkout_strategy_t)
  CHECKOUT_SAFE             = 0u32
  CHECKOUT_FORCE            = 1u32 << 1
  CHECKOUT_RECREATE_MISSING = 1u32 << 2
  CHECKOUT_ALLOW_CONFLICTS  = 1u32 << 4
  CHECKOUT_NONE             = 1u32 << 30

  # merge analysis
  MERGE_ANALYSIS_NORMAL      = 1
  MERGE_ANALYSIS_UP_TO_DATE  = 2
  MERGE_ANALYSIS_FASTFORWARD = 4
  MERGE_ANALYSIS_UNBORN      = 8

  # apply location
  APPLY_LOCATION_WORKDIR = 0
  APPLY_LOCATION_INDEX   = 1
  APPLY_LOCATION_BOTH    = 2

  # revwalk sorting
  SORT_TOPOLOGICAL = 1
  SORT_TIME        = 2
  SORT_REVERSE     = 4

  # diff flags / formats
  DIFF_INCLUDE_UNTRACKED      = 1u32 << 3
  DIFF_RECURSE_UNTRACKED_DIRS = 1u32 << 4
  DIFF_SHOW_UNTRACKED_CONTENT = 1u32 << 25
  DIFF_FORMAT_PATCH           = 1u32
  DIFF_STATS_FULL             = 1u32
  DIFF_STATS_SHORT            = 1u32 << 1
  DIFF_STATS_NUMBER           = 1u32 << 2
  DIFF_STATS_INCLUDE_SUMMARY  = 1u32 << 3

  # status options flags (git_status_opt_t)
  STATUS_OPT_INCLUDE_UNTRACKED      = 1u32 << 0
  STATUS_OPT_INCLUDE_IGNORED        = 1u32 << 1
  STATUS_OPT_RECURSE_UNTRACKED_DIRS = 1u32 << 4

  # repository state
  REPOSITORY_STATE_NONE  = 0
  REPOSITORY_STATE_MERGE = 1

  # ------------------------------------------------------------------
  # global / errors
  # ------------------------------------------------------------------
  fun git_libgit2_init : Int32
  fun git_libgit2_version(major : Int32*, minor : Int32*, rev : Int32*)
  fun git_error_last : Error*

  fun git_buf_dispose(buffer : Buf*)
  fun git_strarray_dispose(array : StrArray*)

  # ------------------------------------------------------------------
  # oid / signature
  # ------------------------------------------------------------------
  fun git_oid_fromstr(out_ptr : Oid*, str : UInt8*) : Int32
  fun git_oid_tostr(out_ptr : UInt8*, n : SizeT, id : Oid*) : UInt8*
  fun git_oid_equal(a : Oid*, b : Oid*) : Int32
  fun git_oid_is_zero(id : Oid*) : Int32

  fun git_signature_new(out_ptr : Signature**, name : UInt8*, email : UInt8*, time : Int64, offset : Int32) : Int32
  fun git_signature_now(out_ptr : Signature**, name : UInt8*, email : UInt8*) : Int32
  fun git_signature_default(out_ptr : Signature**, repo : Repository) : Int32
  fun git_signature_free(sig : Signature*)

  # ------------------------------------------------------------------
  # repository
  # ------------------------------------------------------------------
  fun git_repository_open(out_ptr : Repository*, path : UInt8*) : Int32
  fun git_repository_init(out_ptr : Repository*, path : UInt8*, is_bare : UInt32) : Int32
  fun git_repository_free(repo : Repository)
  fun git_repository_path(repo : Repository) : UInt8*
  fun git_repository_workdir(repo : Repository) : UInt8*
  fun git_repository_is_bare(repo : Repository) : Int32
  fun git_repository_head(out_ptr : Reference*, repo : Repository) : Int32
  fun git_repository_head_detached(repo : Repository) : Int32
  fun git_repository_head_unborn(repo : Repository) : Int32
  fun git_repository_index(out_ptr : Index*, repo : Repository) : Int32
  fun git_repository_state(repo : Repository) : Int32
  fun git_repository_state_cleanup(repo : Repository) : Int32
  fun git_repository_set_head(repo : Repository, refname : UInt8*) : Int32
  fun git_repository_set_head_detached(repo : Repository, committish : Oid*) : Int32
  fun git_repository_message(out_ptr : Buf*, repo : Repository) : Int32
  fun git_repository_message_remove(repo : Repository) : Int32
  fun git_repository_mergehead_foreach(repo : Repository, cb : MergeheadForeachCb, payload : Void*) : Int32

  # ------------------------------------------------------------------
  # index
  # ------------------------------------------------------------------
  fun git_index_free(index : Index)
  fun git_index_add_bypath(index : Index, path : UInt8*) : Int32
  fun git_index_add_all(index : Index, pathspec : StrArray*, flags : UInt32, cb : Void*, payload : Void*) : Int32
  fun git_index_remove_bypath(index : Index, path : UInt8*) : Int32
  fun git_index_write(index : Index) : Int32
  fun git_index_write_tree(out_ptr : Oid*, index : Index) : Int32
  fun git_index_has_conflicts(index : Index) : Int32
  fun git_index_conflict_cleanup(index : Index) : Int32
  fun git_index_conflict_iterator_new(out_ptr : ConflictIterator*, index : Index) : Int32
  fun git_index_conflict_next(ancestor : IndexEntry**, ours : IndexEntry**, theirs : IndexEntry**, iter : ConflictIterator) : Int32
  fun git_index_conflict_iterator_free(iter : ConflictIterator)

  # ------------------------------------------------------------------
  # commit / tree / revwalk
  # ------------------------------------------------------------------
  fun git_commit_lookup(out_ptr : Commit*, repo : Repository, id : Oid*) : Int32
  fun git_commit_free(commit : Commit)
  fun git_commit_id(commit : Commit) : Oid*
  fun git_commit_message(commit : Commit) : UInt8*
  fun git_commit_summary(commit : Commit) : UInt8*
  fun git_commit_time(commit : Commit) : Int64
  fun git_commit_time_offset(commit : Commit) : Int32
  fun git_commit_author(commit : Commit) : Signature*
  fun git_commit_committer(commit : Commit) : Signature*
  fun git_commit_parentcount(commit : Commit) : UInt32
  fun git_commit_parent(out_ptr : Commit*, commit : Commit, n : UInt32) : Int32
  fun git_commit_tree(out_ptr : Tree*, commit : Commit) : Int32
  fun git_commit_create(id : Oid*, repo : Repository, update_ref : UInt8*,
                        author : Signature*, committer : Signature*, message_encoding : UInt8*,
                        message : UInt8*, tree : Tree, parent_count : SizeT, parents : Commit*) : Int32

  fun git_tree_lookup(out_ptr : Tree*, repo : Repository, id : Oid*) : Int32
  fun git_tree_id(tree : Tree) : Oid*
  fun git_tree_free(tree : Tree)

  fun git_revwalk_new(out_ptr : Revwalk*, repo : Repository) : Int32
  fun git_revwalk_free(walk : Revwalk)
  fun git_revwalk_push_head(walk : Revwalk) : Int32
  fun git_revwalk_sorting(walk : Revwalk, sort_mode : UInt32) : Int32
  fun git_revwalk_next(out_ptr : Oid*, walk : Revwalk) : Int32

  # ------------------------------------------------------------------
  # branch / reference
  # ------------------------------------------------------------------
  fun git_branch_lookup(out_ptr : Reference*, repo : Repository, branch_name : UInt8*, branch_type : BranchT) : Int32
  fun git_branch_create(out_ptr : Reference*, repo : Repository, branch_name : UInt8*, target : Commit, force : Int32) : Int32
  fun git_branch_delete(branch : Reference) : Int32
  fun git_branch_iterator_new(out_ptr : BranchIterator*, repo : Repository, list_flags : BranchT) : Int32
  fun git_branch_next(out_ptr : Reference*, out_type : BranchT*, iter : BranchIterator) : Int32
  fun git_branch_iterator_free(iter : BranchIterator)
  fun git_branch_is_head(branch : Reference) : Int32

  fun git_reference_lookup(out_ptr : Reference*, repo : Repository, name : UInt8*) : Int32
  fun git_reference_dwim(out_ptr : Reference*, repo : Repository, shorthand : UInt8*) : Int32
  fun git_reference_name_to_id(out_ptr : Oid*, repo : Repository, name : UInt8*) : Int32
  fun git_reference_target(ref : Reference) : Oid*
  fun git_reference_symbolic_target(ref : Reference) : UInt8*
  fun git_reference_type(ref : Reference) : ReferenceT
  fun git_reference_name(ref : Reference) : UInt8*
  fun git_reference_shorthand(ref : Reference) : UInt8*
  fun git_reference_resolve(out_ptr : Reference*, ref : Reference) : Int32
  fun git_reference_set_target(out_ptr : Reference*, ref : Reference, id : Oid*, sig : Signature*, log_message : UInt8*) : Int32
  fun git_reference_create(out_ptr : Reference*, repo : Repository, name : UInt8*, id : Oid*, force : Int32, sig : Signature*, log_message : UInt8*) : Int32
  fun git_reference_free(ref : Reference)

  # ------------------------------------------------------------------
  # checkout
  # ------------------------------------------------------------------
  fun git_checkout_options_init(opts : CheckoutOptions*, version : UInt32) : Int32
  fun git_checkout_tree(repo : Repository, treeish : Object, opts : CheckoutOptions*) : Int32
  fun git_checkout_head(repo : Repository, opts : CheckoutOptions*) : Int32

  # ------------------------------------------------------------------
  # status
  # ------------------------------------------------------------------
  fun git_status_options_init(opts : StatusOptions*, version : UInt32) : Int32
  fun git_status_workdir(out_ptr : Status*, repo : Repository, opts : StatusOptions*) : Int32
  fun git_status_byindex(status : Status, idx : SizeT) : StatusEntry*
  fun git_status_entrycount(status : Status) : SizeT
  fun git_status_free(status : Status)

  # ------------------------------------------------------------------
  # diff / patch
  # ------------------------------------------------------------------
  fun git_diff_options_init(opts : DiffOptions*, version : UInt32) : Int32
  fun git_diff_tree_to_index(diff : Diff*, repo : Repository, old_tree : Tree, index : Index, opts : DiffOptions*) : Int32
  fun git_diff_index_to_workdir(diff : Diff*, repo : Repository, index : Index, opts : DiffOptions*) : Int32
  fun git_diff_tree_to_workdir_with_index(diff : Diff*, repo : Repository, old_tree : Tree, opts : DiffOptions*) : Int32
  fun git_diff_from_buffer(diff : Diff*, content : UInt8*, content_len : SizeT) : Int32
  fun git_diff_num_deltas(diff : Diff) : SizeT
  fun git_diff_get_delta(diff : Diff, idx : SizeT) : DiffDelta*
  fun git_diff_to_buf(out_ptr : Buf*, diff : Diff, format : UInt32) : Int32
  fun git_diff_get_stats(out_ptr : DiffStats*, diff : Diff) : Int32
  fun git_diff_stats_to_buf(out_ptr : Buf*, stats : DiffStats, format : UInt32, width : SizeT) : Int32
  fun git_diff_stats_free(stats : DiffStats)
  fun git_diff_free(diff : Diff)

  fun git_patch_from_diff(out_ptr : Patch*, diff : Diff, idx : SizeT) : Int32
  fun git_patch_to_buf(out_ptr : Buf*, patch : Patch) : Int32
  fun git_patch_free(patch : Patch)

  # ------------------------------------------------------------------
  # merge
  # ------------------------------------------------------------------
  fun git_merge_options_init(opts : MergeOptions*, version : UInt32) : Int32
  fun git_merge_analysis(analysis_out : Int32*, preference_out : Int32*, repo : Repository,
                         their_heads : AnnotatedCommit*, their_heads_len : SizeT) : Int32
  fun git_merge(repo : Repository, their_heads : AnnotatedCommit*, their_heads_len : SizeT,
                merge_opts : MergeOptions*, checkout_opts : CheckoutOptions*) : Int32
  fun git_annotated_commit_from_ref(out_ptr : AnnotatedCommit*, repo : Repository, ref : Reference) : Int32
  fun git_annotated_commit_lookup(out_ptr : AnnotatedCommit*, repo : Repository, id : Oid*) : Int32
  fun git_annotated_commit_id(commit : AnnotatedCommit) : Oid*
  fun git_annotated_commit_free(commit : AnnotatedCommit)

  # ------------------------------------------------------------------
  # remote / clone / fetch / push
  # ------------------------------------------------------------------
  fun git_remote_lookup(out_ptr : Remote*, repo : Repository, name : UInt8*) : Int32
  fun git_remote_create(out_ptr : Remote*, repo : Repository, name : UInt8*, url : UInt8*) : Int32
  fun git_remote_list(out_ptr : StrArray*, repo : Repository) : Int32
  fun git_remote_name(remote : Remote) : UInt8*
  fun git_remote_url(remote : Remote) : UInt8*
  fun git_remote_free(remote : Remote)
  fun git_remote_disconnect(remote : Remote)
  fun git_remote_init_callbacks(callbacks : RemoteCallbacks*, version : UInt32) : Int32
  fun git_remote_fetch(remote : Remote, refspecs : StrArray*, opts : FetchOptions*, reflog_message : UInt8*) : Int32
  fun git_remote_push(remote : Remote, refspecs : StrArray*, opts : PushOptions*) : Int32

  fun git_fetch_options_init(opts : FetchOptions*, version : UInt32) : Int32
  fun git_push_options_init(opts : PushOptions*, version : UInt32) : Int32

  fun git_clone(out_ptr : Repository*, url : UInt8*, local_path : UInt8*, options : CloneOptions*) : Int32
  fun git_clone_options_init(opts : CloneOptions*, version : UInt32) : Int32

  # ------------------------------------------------------------------
  # apply
  # ------------------------------------------------------------------
  fun git_apply(repo : Repository, diff : Diff, location : Int32, options : ApplyOptions*) : Int32
  fun git_apply_options_init(opts : ApplyOptions*, version : UInt32) : Int32

  # ------------------------------------------------------------------
  # credentials
  # ------------------------------------------------------------------
  fun git_credential_userpass_plaintext_new(out_ptr : Credential*, username : UInt8*, password : UInt8*) : Int32
  fun git_credential_ssh_key_from_agent(out_ptr : Credential*, username : UInt8*) : Int32
  fun git_credential_default_new(out_ptr : Credential*) : Int32
  fun git_credential_free(cred : Credential)
end
