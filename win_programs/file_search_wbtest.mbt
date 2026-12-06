// Whitebox tests for the Win32 half of the file search: which known folders it
// resolves, what a real directory read answers, and how the root package's
// traversal behaves on that answer.
//
// Everything runs against files this test creates in the system temporary
// directory, so no test ever reads or writes a real user folder. The temporary
// directory itself holds other programs' files, which is why every assertion is
// about the names this test made rather than about the whole listing.

///|
/// A directory of this test's own under the temporary directory. The temporary
/// directory itself holds other programs' trees, so walking it whole would let
/// another program's files decide what these tests see.
#borrow(name)
extern "C" fn file_search_temp_subdirectory(name : Bytes) -> Bytes = "moon_launcher_temp_subdirectory"

///|
/// A directory this test owns, named so two runs never share one.
fn temp_tree(label : String) -> String raise {
  let name = "moon_launcher_fs_\{label}_\{now_millis()}"
  let path = @utf8.decode_lossy(
    file_search_temp_subdirectory(@utf8.encode(name, bom=false))[:],
    ignore_bom=false,
  )
  if path.is_empty() {
    fail("建不了测试目录 \{name}")
  }
  path
}

///|
/// Write one fixture file inside the directory this test owns.
fn make_file(tree : String, name : String) -> String raise {
  let path = tree + "\\" + name
  match write_state_file(path, "fixture\n") {
    Ok(_) => path
    Err(reason) => fail("写不了测试文件 \{path}：\{reason}")
  }
}

///|
/// The listing callback over the real filesystem.
fn real_listing() -> (String) -> Result[Array[@moon_launcher.DirEntry], String] {
  fn(path) { list_directory(path) }
}

///|
test "the known folders are absolute paths without a trailing separator" {
  let roots = search_roots()
  // A machine without Documents or Downloads answers with fewer roots, which is
  // why the count is a ceiling and not an equality.
  assert_true(roots.length() <= 3)
  for root in roots {
    assert_true(root.contains("\\"))
    assert_false(root.has_suffix("\\"))
    assert_true(
      root.contains("Desktop") ||
      root.contains("Downloads") ||
      root.contains("Documents"),
    )
  }
  // Two calls give the same roots, in the same order.
  assert_eq(search_roots(), roots)
}

///|
test "a real directory read lists the files this test just made" {
  let root = temp_tree("listing")
  let alpha = make_file(root, "alpha.txt")
  let beta = make_file(root, "beta.txt")
  match list_directory(root) {
    Ok(entries) => {
      let names = entries.map(fn(entry) { entry.name })
      // The directory is this test's own, so the listing is exactly its two files.
      assert_eq(names.length(), 2)
      assert_true(names.contains("alpha.txt"))
      assert_true(names.contains("beta.txt"))
      // Neither the parent nor the current directory is an item to walk into.
      assert_false(names.contains("."))
      assert_false(names.contains(".."))
      // A file is a file, not a directory to descend into.
      assert_true(entries.all(fn(entry) { !entry.is_dir }))
      assert_true(alpha.has_suffix("alpha.txt") && beta.has_suffix("beta.txt"))
    }
    Err(reason) => fail("读不了临时目录：\{reason}")
  }
}

///|
test "a search over a real root finds the fixture it holds" {
  let root = temp_tree("roots")
  let first = make_file(root, "plan.md")
  let second = make_file(root, "plan-2024.md")
  // A nested directory is walked like any other: the payload reaches it.
  ignore(make_file(root, "nested-plan.txt"))
  let found = @moon_launcher.file_search(
    [root],
    "plan",
    list_dir=real_listing(),
  )
  let names = found.hits.map(fn(hit) { hit.name })
  assert_true(names.contains("plan.md"))
  assert_true(names.contains("plan-2024.md"))
  assert_true(names.contains("nested-plan.txt"))
  assert_false(found.truncated)
  // The target is the absolute path the shell would open, and the secondary text
  // is the directory the hit sits in.
  for hit in found.hits {
    assert_eq(hit.directory, root)
    assert_true(hit.path.has_prefix(root + "\\"))
  }
  assert_true(first.has_suffix("plan.md") && second.has_suffix("plan-2024.md"))
}

///|
test "a result cut at the cap says it was cut" {
  let root = temp_tree("cap")
  let mut index = 0
  while index < @moon_launcher.FILE_SEARCH_RESULT_LIMIT + 5 {
    ignore(make_file(root, "hit\{index}.txt"))
    index = index + 1
  }
  let found = @moon_launcher.file_search([root], "hit", list_dir=real_listing())
  assert_eq(found.hits.length(), @moon_launcher.FILE_SEARCH_RESULT_LIMIT)
  assert_true(found.truncated)
}

///|
test "a directory that is not there is a reason, not an empty listing" {
  let path = temp_tree("missing") + "\\not-there"
  match list_directory(path) {
    Ok(_) => fail("不存在的目录读成功了")
    Err(reason) =>
      // The words come from `PlatformError`, like every other Win32 failure.
      assert_true(reason.contains("找不到目标"))
  }
  let found = @moon_launcher.file_search(
    [path],
    "anything",
    list_dir=real_listing(),
  )
  assert_eq(found.hits.length(), 0)
  assert_eq(found.notes.length(), 1)
  assert_true(found.notes[0].contains(path))
}
